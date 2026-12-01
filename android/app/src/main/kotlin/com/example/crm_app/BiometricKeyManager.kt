package com.vtindex.crm

import android.os.Build
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyInfo
import android.security.keystore.KeyProperties
import android.util.Base64
import androidx.biometric.BiometricManager
import androidx.biometric.BiometricPrompt
import androidx.core.content.ContextCompat
import androidx.fragment.app.FragmentActivity
import io.flutter.plugin.common.MethodChannel
import java.security.KeyPairGenerator
import java.security.KeyStore
import java.security.Signature
import java.security.spec.ECGenParameterSpec
import java.security.interfaces.ECPublicKey
import java.security.PrivateKey
import java.security.KeyFactory

/**
 * Per-use biometric protected P-256 signing key.
 *
 * The private key is generated in AndroidKeyStore and is never exported.
 * Devices that cannot prove the key is inside secure hardware are rejected.
 */
class BiometricKeyManager(private val activity: FragmentActivity) {
    companion object {
        private const val KEY_ALIAS = "vtindex.biometric.signing.v1"
    }

    private fun keyStore(): KeyStore = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }

    fun isKeyAvailable(): Boolean {
        return try {
            val store = keyStore()
            val key = store.getKey(KEY_ALIAS, null) as? PrivateKey ?: return false
            isHardwareBacked(key)
        } catch (_: Exception) {
            false
        }
    }

    fun createKey(): String {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.N) {
            throw IllegalStateException("Android 7.0 or later is required for biometric key invalidation.")
        }
        val biometricStatus = BiometricManager.from(activity).canAuthenticate(
            BiometricManager.Authenticators.BIOMETRIC_STRONG
        )
        if (biometricStatus != BiometricManager.BIOMETRIC_SUCCESS) {
            throw IllegalStateException("A strong biometric authenticator is required on this device.")
        }
        val store = keyStore()
        if (store.containsAlias(KEY_ALIAS)) {
            try {
                val existing = store.getCertificate(KEY_ALIAS)?.publicKey as? ECPublicKey
                val privateKey = store.getKey(KEY_ALIAS, null) as? PrivateKey
                if (existing != null && privateKey != null && isHardwareBacked(privateKey)) {
                    return Base64.encodeToString(existing.encoded, Base64.NO_WRAP)
                }
            } catch (_: Exception) {
                // Enrollment changes can invalidate the old key; discard it and re-enroll.
            }
            store.deleteEntry(KEY_ALIAS)
        }

        val generator = KeyPairGenerator.getInstance(
            KeyProperties.KEY_ALGORITHM_EC,
            "AndroidKeyStore"
        )
        val builder = KeyGenParameterSpec.Builder(
            KEY_ALIAS,
            KeyProperties.PURPOSE_SIGN or KeyProperties.PURPOSE_VERIFY
        )
            .setAlgorithmParameterSpec(ECGenParameterSpec("secp256r1"))
            .setDigests(KeyProperties.DIGEST_SHA256)
            .setUserAuthenticationRequired(true)

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            builder.setInvalidatedByBiometricEnrollment(true)
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            builder.setUserAuthenticationParameters(
                0,
                KeyProperties.AUTH_BIOMETRIC_STRONG
            )
        } else {
            @Suppress("DEPRECATION")
            builder.setUserAuthenticationValidityDurationSeconds(-1)
        }

        // Prefer StrongBox where available. A TEE-backed key is acceptable;
        // software-backed keys are rejected by isHardwareBacked().
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            try {
                generator.initialize(builder.setIsStrongBoxBacked(true).build())
                generator.generateKeyPair()
            } catch (_: Exception) {
                generator.initialize(builder.setIsStrongBoxBacked(false).build())
                generator.generateKeyPair()
            }
        } else {
            generator.initialize(builder.build())
            generator.generateKeyPair()
        }

        val privateKey = store.getKey(KEY_ALIAS, null) as? PrivateKey
            ?: throw IllegalStateException("Biometric signing key was not created.")
        if (!isHardwareBacked(privateKey)) {
            store.deleteEntry(KEY_ALIAS)
            throw IllegalStateException("This device does not provide hardware-backed key storage.")
        }
        val publicKey = store.getCertificate(KEY_ALIAS)?.publicKey
            ?: throw IllegalStateException("Biometric public key is unavailable.")
        return Base64.encodeToString(publicKey.encoded, Base64.NO_WRAP)
    }

    private fun isHardwareBacked(privateKey: PrivateKey): Boolean {
        return try {
            val factory = KeyFactory.getInstance(privateKey.algorithm, "AndroidKeyStore")
            val info = factory.getKeySpec(privateKey, KeyInfo::class.java)
            info.isInsideSecureHardware
        } catch (_: Exception) {
            false
        }
    }

    fun sign(message: String, result: MethodChannel.Result) {
        try {
            val store = keyStore()
            val privateKey = store.getKey(KEY_ALIAS, null) as? PrivateKey
                ?: throw IllegalStateException("No biometric signing key is registered.")
            if (!isHardwareBacked(privateKey)) {
                throw IllegalStateException("The signing key is not hardware-backed.")
            }
            val signature = Signature.getInstance("SHA256withECDSA")
            signature.initSign(privateKey)
            val prompt = BiometricPrompt(
                activity,
                ContextCompat.getMainExecutor(activity),
                object : BiometricPrompt.AuthenticationCallback() {
                    override fun onAuthenticationSucceeded(
                        authenticationResult: BiometricPrompt.AuthenticationResult
                    ) {
                        try {
                            val authorizedSignature = authenticationResult.cryptoObject?.signature
                                ?: throw IllegalStateException("Biometric authorization did not unlock the signing key.")
                            authorizedSignature.update(message.toByteArray(Charsets.UTF_8))
                            result.success(Base64.encodeToString(authorizedSignature.sign(), Base64.NO_WRAP))
                        } catch (error: Exception) {
                            result.error("BIOMETRIC_SIGN_FAILED", error.message, null)
                        }
                    }

                    override fun onAuthenticationError(errorCode: Int, errString: CharSequence) {
                        result.error("BIOMETRIC_AUTH_FAILED", errString.toString(), errorCode)
                    }

                    override fun onAuthenticationFailed() {
                        // Keep the prompt active; the system allows another biometric attempt.
                    }
                }
            )
            val promptInfo = BiometricPrompt.PromptInfo.Builder()
                .setTitle("Verify your identity")
                .setSubtitle("Authorize VTIndex secure sign-in")
                .setNegativeButtonText("Cancel")
                .setAllowedAuthenticators(androidx.biometric.BiometricManager.Authenticators.BIOMETRIC_STRONG)
                .build()
            prompt.authenticate(promptInfo, BiometricPrompt.CryptoObject(signature))
        } catch (error: Exception) {
            result.error("BIOMETRIC_SIGN_FAILED", error.message, null)
        }
    }

    fun deleteKey() {
        try {
            keyStore().deleteEntry(KEY_ALIAS)
        } catch (_: Exception) {
            // Idempotent deletion.
        }
    }
}
