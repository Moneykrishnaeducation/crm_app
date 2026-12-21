package com.vtindex.crm

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.Service
import android.content.Intent
import android.app.PendingIntent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.SystemClock
import android.util.Log
import android.util.Base64
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import java.net.URI
import java.security.KeyStore
import java.security.SecureRandom
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.Mac
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec
import javax.crypto.spec.SecretKeySpec
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.app.ServiceCompat
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.Response
import okhttp3.WebSocket
import okhttp3.WebSocketListener
import org.json.JSONArray
import org.json.JSONObject
import java.text.DecimalFormat
import java.util.Locale
import java.util.concurrent.TimeUnit
import kotlin.math.abs

/** Foreground WebSocket listener for background open-position P/L. No REST polling. */
class TradeLiveUpdateService : Service() {
    companion object {
        private const val TAG = "VTTradeLive"
        private const val NOTIFICATION_ID = 7777
        private const val CHANNEL_ID = "vt_live_updates_channel"
        private const val PREFS = "vt_trade_live_service"
        private const val APP_ID = "com.vtindex.crm"
        private val APP_SIGNING_SECRET: String
            get() = BuildConfig.VT_APP_SIGNING_SECRET

        private val secureRandom = SecureRandom()

        private fun generateNonce(): String {
            val bytes = ByteArray(16)
            secureRandom.nextBytes(bytes)
            return bytes.joinToString("") { "%02x".format(it) }
        }

        private fun computeAppSignature(
            timestamp: String,
            nonce: String,
            method: String,
            path: String,
        ): String {
            val payload = "$APP_ID:$timestamp:$nonce:${method.uppercase(Locale.US)}:$path"
            val mac = Mac.getInstance("HmacSHA256")
            mac.init(SecretKeySpec(APP_SIGNING_SECRET.toByteArray(Charsets.UTF_8), "HmacSHA256"))
            return mac.doFinal(payload.toByteArray(Charsets.UTF_8))
                .joinToString("") { "%02x".format(it) }
        }
    }

    private val prefs by lazy { getSharedPreferences(PREFS, MODE_PRIVATE) }
    private val handler = Handler(Looper.getMainLooper())
    private val client by lazy {
        OkHttpClient.Builder()
            .pingInterval(25, TimeUnit.SECONDS)
            .connectTimeout(12, TimeUnit.SECONDS)
            .readTimeout(0, TimeUnit.MILLISECONDS)
            .retryOnConnectionFailure(true)
            .build()
    }
    private var socket: WebSocket? = null
    private var wsUrl: String? = null
    @Volatile private var accessToken: String? = null
    private var reconnectAttempt = 0
    private var reconnectTask: Runnable? = null
    private var appPingTask: Runnable? = null
    private var manuallyStopped = false
    private val notificationUpdateIntervalMs = 1_200L
    private var lastNotificationUpdateAt = 0L
    private var pendingNotificationBody: String? = null
    private var pendingNotificationShort: String? = null
    private var pendingNotificationColor: Int = 0xFF10B981.toInt()
    private var pendingNotificationRunnable: Runnable? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        if (!BuildConfig.DEBUG && !AppIntegrityGuard.assess(this).ok) {
            stopSelf()
            return
        }
        ensureChannel()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        manuallyStopped = false
        var shouldConnect = false
        val url = intent?.getStringExtra("wsUrl")
        val token = intent?.getStringExtra("accessToken")
        val accountsJson = intent?.getStringExtra("accountsJson")
        if (!url.isNullOrBlank() && !token.isNullOrBlank() && !accountsJson.isNullOrBlank()) {
            val previousUrl = wsUrl
            val previousToken = accessToken
            val previousAccounts = prefs.getString("accountsJson", null)
            wsUrl = url
            accessToken = token
            prefs.edit()
                .putString("wsUrl", url)
                .putString("accountsJson", accountsJson)
                .putLong("startedAt", prefs.getLong("startedAt", System.currentTimeMillis()))
                .apply()
            storeEncryptedToken(token)
            shouldConnect = socket == null || url != previousUrl || token != previousToken || accountsJson != previousAccounts
        } else if (intent == null) {
            wsUrl = prefs.getString("wsUrl", null)
            accessToken = readEncryptedToken()
            shouldConnect = socket == null
        }

        if (shouldConnect || socket == null) {
            val notification = buildNotification("Connecting to live portfolio…", "LIVE", 0xFF1658C9.toInt())
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                // Use specialUse on Android 14+ for this user-requested,
                // continuous portfolio monitor (avoids dataSync's 6-hour cap).
                val foregroundType = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE
                } else {
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC
                }
                ServiceCompat.startForeground(this, NOTIFICATION_ID, notification, foregroundType)
            } else {
                startForeground(NOTIFICATION_ID, notification)
            }
        }
        if (wsUrl.isNullOrBlank() || accessToken.isNullOrBlank() ||
            prefs.getString("accountsJson", null).isNullOrBlank()) {
            stopSelf(startId)
            return START_NOT_STICKY
        }
        if (shouldConnect) {
            closeSocket()
            connectSocket()
        }
        return START_STICKY
    }

    private fun connectSocket() {
        if (manuallyStopped) return
        val endpoint = wsUrl ?: return
        val token = accessToken ?: return
        val request = try {
            val wsPath = URI(endpoint).path?.takeIf { it.isNotBlank() } ?: "/ws/flutter/"
            val timestamp = (System.currentTimeMillis() / 1000L).toString()
            val nonce = generateNonce()
            val signature = computeAppSignature(timestamp, nonce, "WS", wsPath)
            Request.Builder()
                .url(endpoint)
                .header("Authorization", "Bearer $token")
                .header("User-Agent", "VTIndex-Mobile/bg (Android ${Build.VERSION.RELEASE} API ${Build.VERSION.SDK_INT}; $APP_ID; Background)")
                .header("X-VT-App-Id", APP_ID)
                .header("X-VT-App-Timestamp", timestamp)
                .header("X-VT-App-Nonce", nonce)
                .header("X-VT-App-Signature", signature)
                .build()
        } catch (e: Exception) {
            Log.e(TAG, "Invalid WebSocket endpoint", e)
            scheduleReconnect()
            return
        }
        socket = client.newWebSocket(request, object : WebSocketListener() {
            override fun onOpen(ws: WebSocket, response: Response) {
                if (socket !== ws || manuallyStopped) {
                    ws.close(1000, "Obsolete socket")
                    return
                }
                reconnectAttempt = 0
                startApplicationPing(ws)
                val accountRows = try { JSONArray(prefs.getString("accountsJson", "[]")) } catch (_: Exception) { JSONArray() }
                val ids = JSONArray()
                for (i in 0 until accountRows.length()) {
                    val id = accountRows.optJSONObject(i)?.optString("accountId").orEmpty()
                    if (id.isNotBlank()) ids.put(id)
                }
                val subscribeSent = ws.send(
                    JSONObject()
                        .put("type", "monitor_subscribe")
                        .put("account_ids", ids)
                        .toString()
                )
                if (subscribeSent) {
                    Log.i(TAG, "Background WebSocket authenticated; subscribe message sent for ${ids.length()} accounts")
                } else {
                    Log.w(TAG, "Could not send portfolio subscribe message")
                    scheduleReconnect()
                }
            }

            override fun onMessage(ws: WebSocket, text: String) {
                if (socket !== ws || manuallyStopped) return
                try {
                    val frame = JSONObject(text)
                    when (frame.optString("type")) {
                        "monitor_subscribed" -> Log.i(TAG, "Background portfolio subscription confirmed")
                        "monitor_error" -> Log.w(TAG, "Monitor error: ${frame.optString("message")}")
                        "open_positions_update" -> renderSnapshot(frame.optJSONArray("positions") ?: JSONArray())
                    }
                } catch (e: Exception) {
                    Log.w(TAG, "Invalid portfolio frame", e)
                }
            }

            override fun onClosed(ws: WebSocket, code: Int, reason: String) {
                if (socket === ws) {
                    socket = null
                    if (!manuallyStopped) scheduleReconnect()
                }
            }

            override fun onFailure(ws: WebSocket, error: Throwable, response: Response?) {
                if (socket === ws) {
                    socket = null
                    Log.w(TAG, "Background WebSocket disconnected", error)
                    if (!manuallyStopped) {
                        if (response?.code == 401 || response?.code == 403) {
                            updateNotification("Session expired. Open VTIndex to reconnect.", "AUTH", 0xFFEF4444.toInt())
                        }
                        scheduleReconnect()
                    }
                }
            }
        })
    }

    private fun renderSnapshot(positions: JSONArray) {
        val accountRows = try { JSONArray(prefs.getString("accountsJson", "[]")) } catch (_: Exception) { JSONArray() }
        val demoIds = mutableSetOf<String>()
        val liveIds = mutableSetOf<String>()
        val accountNames = mutableMapOf<String, String>()
        for (i in 0 until accountRows.length()) {
            val account = accountRows.optJSONObject(i) ?: continue
            val id = account.optString("accountId")
            accountNames[id] = account.optString("accountName", id)
            if (account.optBoolean("isDemo", false)) demoIds.add(id) else liveIds.add(id)
        }

        val multiAccount = accountRows.length() > 1
        var demoPnl = 0.0
        var livePnl = 0.0
        var demoCount = 0
        var liveCount = 0
        val demoLines = mutableListOf<String>()
        val liveLines = mutableListOf<String>()
        for (i in 0 until positions.length()) {
            val row = positions.optJSONObject(i) ?: continue
            val accountId = row.optString("_accountId")
            val pnl = number(row, "profit")
            val ticket = firstString(row, "ticket", "position_ticket", "position_id", "id")
            val symbol = firstString(row, "symbol").ifBlank { "Trade" }
            val side = if (firstString(row, "type", "side", "position_type").uppercase(Locale.US).contains("SELL")) "SELL" else "BUY"
            val volume = DecimalFormat("0.00").format(number(row, "volume", "lots"))
            val pnlColor = if (pnl >= 0) "#10B981" else "#EF4444"
            val acctTag = if (multiAccount) " · #$accountId" else ""
            val line = "<b>$symbol</b> $side $volume  <font color=\"$pnlColor\"><b>${money(pnl)}</b></font>  · #$ticket$acctTag"
            if (accountId in demoIds) {
                demoPnl += pnl
                demoCount++
                if (demoLines.size < 4) demoLines.add(line)
            } else if (accountId in liveIds) {
                livePnl += pnl
                liveCount++
                if (liveLines.size < 4) liveLines.add(line)
            }
        }

        if (demoCount == 0 && liveCount == 0) {
            Log.i(TAG, "No open positions; removing background live notification")
            manuallyStopped = true
            closeSocket()
            prefs.edit().clear().apply()
            ServiceCompat.stopForeground(this, ServiceCompat.STOP_FOREGROUND_REMOVE)
            NotificationManagerCompat.from(this).cancel(NOTIFICATION_ID)
            stopSelf()
            return
        }

        fun plural(count: Int, word: String) = "$count $word${if (count == 1) "" else "s"}"
        val body = buildString {
            if (demoCount > 0) {
                append("<b>DEMO</b> · ${plural(demoIds.size, "account")} · ${plural(demoCount, "position")} · <b>${money(demoPnl)}</b>")
                demoLines.forEach { append("<br/>").append(it) }
                if (demoCount > 4) append("<br/>+${demoCount - 4} more demo positions")
            }
            if (liveCount > 0) {
                if (isNotEmpty()) append("<br/>")
                append("<b>LIVE</b> · ${plural(liveIds.size, "account")} · ${plural(liveCount, "position")} · <b>${money(livePnl)}</b>")
                liveLines.forEach { append("<br/>").append(it) }
                if (liveCount > 4) append("<br/>+${liveCount - 4} more live positions")
            }
        }
        val total = demoPnl + livePnl
        val totalCount = demoCount + liveCount
        val title = "Portfolio Live · ${money(total)}"
        val summary = "${plural(totalCount, "open position")} · ${plural(accountRows.length(), "account")}"
        fun compactPnl(value: Double, withDollar: Boolean, maxLen: Int): String {
            val sign = if (value >= 0) "+" else "-"
            val absVal = abs(value)
            val prefix = if (withDollar) "$sign$" else sign
            if (absVal >= 1000.0) {
                val k = String.format(Locale.US, "%s%.1fk", prefix, absVal / 1000.0)
                if (k.length <= maxLen) return k
                return "$prefix${(absVal / 1000.0).toInt()}k"
            }
            if (absVal < 10.0) {
                val oneDec = String.format(Locale.US, "%s%.1f", prefix, absVal)
                if (oneDec.length <= maxLen) return oneDec
            }
            return "$prefix${kotlin.math.round(absVal).toInt()}"
        }
        val tag = buildString {
            if (demoCount > 0) append("D$demoCount")
            if (liveCount > 0) append("L$liveCount")
        }
        val pnlBudget = (7 - tag.length).coerceAtLeast(2)
        val withDollar = pnlBudget >= if (abs(total) >= 100.0) 5 else 4
        val short = "$tag${compactPnl(total, withDollar, pnlBudget)}"
        updateNotification(body, short, if (total >= 0) 0xFF10B981.toInt() else 0xFFEF4444.toInt(), title, summary, plural(totalCount, "OPEN POSITION").uppercase(Locale.US))
    }

    private fun firstString(row: JSONObject, vararg keys: String): String {
        for (key in keys) {
            val value = row.opt(key)
            if (value != null && value != JSONObject.NULL) return value.toString()
        }
        return ""
    }

    private fun number(row: JSONObject, vararg keys: String): Double {
        for (key in keys) {
            val value = row.opt(key)
            if (value is Number) return value.toDouble()
            if (value is String) value.replace(",", "").toDoubleOrNull()?.let { return it }
        }
        return 0.0
    }

    private fun money(value: Double): String {
        return (if (value >= 0) "+" else "-") + "$" + DecimalFormat("0.00").format(abs(value))
    }

    private fun tokenKey(): SecretKey {
        val keyStore = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        if (keyStore.containsAlias("vtindex_portfolio_ws_token")) {
            return keyStore.getKey("vtindex_portfolio_ws_token", null) as SecretKey
        }
        val generator = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore")
        generator.init(
            KeyGenParameterSpec.Builder(
                "vtindex_portfolio_ws_token",
                KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT
            )
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setRandomizedEncryptionRequired(true)
                .build()
        )
        return generator.generateKey()
    }

    private fun storeEncryptedToken(token: String) {
        try {
            val cipher = Cipher.getInstance("AES/GCM/NoPadding")
            cipher.init(Cipher.ENCRYPT_MODE, tokenKey())
            val encrypted = cipher.doFinal(token.toByteArray(Charsets.UTF_8))
            prefs.edit()
                .putString("tokenCiphertext", Base64.encodeToString(encrypted, Base64.NO_WRAP))
                .putString("tokenIv", Base64.encodeToString(cipher.iv, Base64.NO_WRAP))
                .apply()
        } catch (error: Exception) {
            Log.e(TAG, "Could not persist encrypted background session token", error)
        }
    }

    private fun readEncryptedToken(): String? {
        return try {
            val encoded = prefs.getString("tokenCiphertext", null) ?: return null
            val iv = Base64.decode(prefs.getString("tokenIv", null), Base64.NO_WRAP)
            val ciphertext = Base64.decode(encoded, Base64.NO_WRAP)
            val cipher = Cipher.getInstance("AES/GCM/NoPadding")
            cipher.init(Cipher.DECRYPT_MODE, tokenKey(), GCMParameterSpec(128, iv))
            String(cipher.doFinal(ciphertext), Charsets.UTF_8)
        } catch (error: Exception) {
            Log.e(TAG, "Could not restore encrypted background session token", error)
            null
        }
    }

    private fun scheduleReconnect() {
        if (manuallyStopped || reconnectTask != null) return
        val delay = (2_000L * (1L shl reconnectAttempt.coerceIn(0, 5))).coerceAtMost(60_000L)
        reconnectAttempt = (reconnectAttempt + 1).coerceAtMost(6)
        reconnectTask = Runnable {
            reconnectTask = null
            if (!manuallyStopped && socket == null) connectSocket()
        }
        handler.postDelayed(reconnectTask!!, delay)
    }

    private fun startApplicationPing(ws: WebSocket) {
        appPingTask?.let { handler.removeCallbacks(it) }
        appPingTask = object : Runnable {
            override fun run() {
                if (socket !== ws || manuallyStopped) return
                val sent = ws.send(JSONObject().put("type", "ping").toString())
                if (sent) {
                    handler.postDelayed(this, 25_000L)
                } else {
                    closeSocket()
                    scheduleReconnect()
                }
            }
        }
        handler.postDelayed(appPingTask!!, 25_000L)
    }

    private fun closeSocket() {
        reconnectTask?.let { handler.removeCallbacks(it) }
        reconnectTask = null
        appPingTask?.let { handler.removeCallbacks(it) }
        appPingTask = null
        val current = socket
        socket = null
        current?.close(1000, "Service stopping")
    }

    private var pendingNotificationTitle: String = "VT Index · Portfolio Live"
    private var pendingNotificationSummary: String? = null
    private var pendingNotificationSubText: String = "OPEN POSITIONS"

    private fun updateNotification(
        body: String,
        short: String,
        color: Int,
        title: String = "VT Index · Portfolio Live",
        summary: String? = null,
        subText: String = "OPEN POSITIONS",
    ) {
        val now = SystemClock.elapsedRealtime()
        val elapsed = now - lastNotificationUpdateAt
        if (lastNotificationUpdateAt == 0L || elapsed >= notificationUpdateIntervalMs) {
            pendingNotificationRunnable?.let { handler.removeCallbacks(it) }
            pendingNotificationRunnable = null
            pendingNotificationBody = null
            pendingNotificationShort = null
            lastNotificationUpdateAt = now
            postNotificationNow(body, short, color, title, summary, subText)
            return
        }

        // Keep only the latest portfolio snapshot and coalesce rapid WebSocket
        // frames into at most one notification update every 1.2 seconds.
        pendingNotificationBody = body
        pendingNotificationShort = short
        pendingNotificationColor = color
        pendingNotificationTitle = title
        pendingNotificationSummary = summary
        pendingNotificationSubText = subText
        if (pendingNotificationRunnable == null) {
            val delay = (notificationUpdateIntervalMs - elapsed).coerceAtLeast(1L)
            pendingNotificationRunnable = Runnable {
                pendingNotificationRunnable = null
                val latestBody = pendingNotificationBody
                val latestShort = pendingNotificationShort
                pendingNotificationBody = null
                pendingNotificationShort = null
                if (latestBody != null && latestShort != null && !manuallyStopped) {
                    lastNotificationUpdateAt = SystemClock.elapsedRealtime()
                    postNotificationNow(
                        latestBody,
                        latestShort,
                        pendingNotificationColor,
                        pendingNotificationTitle,
                        pendingNotificationSummary,
                        pendingNotificationSubText,
                    )
                }
            }
            handler.postDelayed(pendingNotificationRunnable!!, delay)
        }
    }

    private fun postNotificationNow(
        body: String,
        short: String,
        color: Int,
        title: String = "VT Index · Portfolio Live",
        summary: String? = null,
        subText: String = "OPEN POSITIONS",
    ) {
        val notification = buildNotification(body, short, color, title, summary, subText)
        NotificationManagerCompat.from(this).notify(NOTIFICATION_ID, notification)
    }

    private fun buildNotification(
        body: String,
        short: String,
        color: Int,
        title: String = "VT Index · Portfolio Live",
        summary: String? = null,
        subText: String = "OPEN POSITIONS",
    ): Notification {
        val intent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP
        }
        val pendingIntent = PendingIntent.getActivity(
            this, NOTIFICATION_ID, intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        val displayBody = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            android.text.Html.fromHtml(body, android.text.Html.FROM_HTML_MODE_LEGACY)
        } else {
            @Suppress("DEPRECATION")
            android.text.Html.fromHtml(body)
        }
        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_stat_live)
            .setContentIntent(pendingIntent)
            .setContentTitle(title)
            .setContentText(summary ?: displayBody)
            .setStyle(NotificationCompat.BigTextStyle().bigText(displayBody))
            .setSubText(subText)
            .setColor(color)
            .setOngoing(true)
            .setAutoCancel(false)
            .setOnlyAlertOnce(true)
            .setSilent(true)
            .setCategory(NotificationCompat.CATEGORY_STATUS)
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setRequestPromotedOngoing(true)
            .setShortCriticalText(short.trim().take(7))
            .build()
    }

    private fun ensureChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(CHANNEL_ID, "VT Index Live Updates", NotificationManager.IMPORTANCE_HIGH).apply {
                description = "Background live open-position P/L"
                enableVibration(false)
                setShowBadge(true)
            }
            getSystemService(NotificationManager::class.java).createNotificationChannel(channel)
        }
    }

    override fun onTimeout(startId: Int, fgsType: Int) {
        Log.w(TAG, "Android foreground-service time limit reached")
        stopSelf(startId)
    }

    override fun onDestroy() {
        manuallyStopped = true
        closeSocket()
        handler.removeCallbacksAndMessages(null)
        super.onDestroy()
    }
}
