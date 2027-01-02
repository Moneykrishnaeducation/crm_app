package com.vtindex.crm

import android.content.Context
import android.content.pm.ApplicationInfo
import android.content.pm.PackageManager
import android.os.Build
import android.os.Debug
import java.io.File
import java.net.InetSocketAddress
import java.net.Socket
import java.security.MessageDigest

/**
 * Runtime anti-tampering and anti-hooking checks for release builds.
 * Debug builds allow local development/emulators while still reporting status.
 */
object AppIntegrityGuard {
    data class IntegrityResult(
        val ok: Boolean,
        val reasons: List<String>,
    )

    private const val EXPECTED_PACKAGE_NAME = "com.vtindex.crm"
    private val HOOK_MARKERS = listOf(
        "frida",
        "gum-js-loop",
        "xposed",
        "lsposed",
        "edxposed",
        "substrate",
    )

    fun assess(context: Context): IntegrityResult {
        val reasons = mutableListOf<String>()

        if (context.packageName != EXPECTED_PACKAGE_NAME) {
            reasons.add("package_tampered")
        }

        val isDebuggableFlag = (context.applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE) != 0
        if (!BuildConfig.DEBUG && isDebuggableFlag) {
            reasons.add("debuggable_release_apk")
        }

        if (!BuildConfig.DEBUG) {
            if (Debug.isDebuggerConnected() || Debug.waitingForDebugger()) {
                reasons.add("debugger_attached")
            }
            val expectedCerts = BuildConfig.EXPECTED_SIGNING_CERT_SHA256
                .split(",", ";", " ")
                .map { it.replace(":", "").trim().lowercase() }
                .filter { it.isNotEmpty() }
            if (expectedCerts.isNotEmpty() && !hasExpectedSignature(context, expectedCerts)) {
                reasons.add("signature_mismatch")
            }
            if (hasHookArtifacts() || isFridaPortOpen()) {
                reasons.add("hooking_detected")
            }
        }

        return IntegrityResult(ok = reasons.isEmpty(), reasons = reasons)
    }

    private fun hasExpectedSignature(context: Context, expectedSha256s: List<String>): Boolean {
        return try {
            val pm = context.packageManager
            val digests = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                val info = pm.getPackageInfo(
                    context.packageName,
                    PackageManager.GET_SIGNING_CERTIFICATES,
                )
                val signingInfo = info.signingInfo ?: return false
                val signers = if (signingInfo.hasMultipleSigners()) {
                    signingInfo.apkContentsSigners
                } else {
                    signingInfo.signingCertificateHistory
                }
                signers.map { sha256Hex(it.toByteArray()) }
            } else {
                @Suppress("DEPRECATION")
                val info = pm.getPackageInfo(
                    context.packageName,
                    PackageManager.GET_SIGNATURES,
                )
                @Suppress("DEPRECATION")
                (info.signatures ?: emptyArray()).map { sha256Hex(it.toByteArray()) }
            }
            digests.any { digest -> expectedSha256s.any { expected -> digest.equals(expected, ignoreCase = true) } }
        } catch (_: Exception) {
            false
        }
    }

    private fun sha256Hex(bytes: ByteArray): String {
        val digest = MessageDigest.getInstance("SHA-256").digest(bytes)
        return digest.joinToString("") { "%02x".format(it) }
    }

    private fun hasHookArtifacts(): Boolean {
        return try {
            val mapsFile = File("/proc/self/maps")
            if (!mapsFile.canRead()) return false
            mapsFile.useLines { lines ->
                lines.any { line ->
                    val lower = line.lowercase()
                    HOOK_MARKERS.any { marker -> lower.contains(marker) }
                }
            }
        } catch (_: Exception) {
            false
        }
    }

    private fun isFridaPortOpen(): Boolean {
        return try {
            Socket().use { socket ->
                socket.connect(InetSocketAddress("127.0.0.1", 27042), 50)
                true
            }
        } catch (_: Exception) {
            false
        }
    }
}
