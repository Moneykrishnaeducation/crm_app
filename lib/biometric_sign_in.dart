import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Retained as a source-compatible type for older test doubles. Production
/// biometric sign-in never reads or persists account credentials.
typedef BiometricCredentials = ({String identifier, String password});

class BiometricSignIn {
  BiometricSignIn({
    LocalAuthentication? localAuth,
    FlutterSecureStorage? secureStorage,
  })  : _localAuth = localAuth ?? LocalAuthentication(),
        _secureStorage = secureStorage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(resetOnError: true),
              iOptions: IOSOptions(
                accessibility: KeychainAccessibility.unlocked_this_device,
              ),
            );

  static final BiometricSignIn instance = BiometricSignIn();
  static const MethodChannel _keyChannel = MethodChannel('com.vtindex.crm/biometric_keys');
  static const enabledPreferenceKey = 'vtindex_biometric_sign_in_enabled';
  static const _legacyIdentifierStorageKey = 'vtindex_biometric_identifier';
  static const _legacyPasswordStorageKey = 'vtindex_biometric_password';

  final LocalAuthentication _localAuth;
  final FlutterSecureStorage _secureStorage;

  Future<bool> isEnabled() async {
    final preferences = await SharedPreferences.getInstance();
    return preferences.getBool(enabledPreferenceKey) ?? false;
  }

  /// Enables biometric gating for an existing server-issued device session.
  /// No account password or reusable authentication secret is stored.
  Future<void> setEnabled(bool enabled) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool(enabledPreferenceKey, enabled);
    // Also purge credentials written by previous app versions.
    await clearCredentials();
  }

  /// Legacy compatibility method. Credentials are deliberately not retained.
  @Deprecated('Biometric sign-in no longer stores account passwords.')
  Future<void> rememberSessionCredentials({
    required String identifier,
    required String password,
  }) async {
    await clearCredentials();
  }

  /// Legacy compatibility method; no in-memory password is retained.
  void clearSessionCredentials() {}

  /// Legacy compatibility method. It intentionally stores nothing.
  @Deprecated('Biometric sign-in no longer stores account passwords.')
  Future<void> saveCredentials({
    required String identifier,
    required String password,
  }) async {
    await clearCredentials();
  }

  /// Always returns null: biometric authentication cannot retrieve passwords.
  @Deprecated('Biometric sign-in now unlocks a server-issued device session.')
  Future<BiometricCredentials?> readCredentials() async => null;

  /// Always false because there are no locally stored biometric credentials.
  @Deprecated('Biometric sign-in now unlocks a server-issued device session.')
  Future<bool> hasStoredCredentials() async => false;

  /// Removes legacy password material created by earlier app versions.
  Future<void> clearCredentials() async {
    try {
      await _secureStorage.delete(key: _legacyIdentifierStorageKey);
      await _secureStorage.delete(key: _legacyPasswordStorageKey);
    } catch (_) {
      // Best-effort migration cleanup; sign-in remains password-capable.
    }
  }

  /// Creates a per-use biometric-protected signing key in Android Keystore
  /// or the iOS Secure Enclave. Returns the DER SubjectPublicKeyInfo as base64.
  Future<String> createSigningKey() async {
    final publicKey = await _keyChannel.invokeMethod<String>('createKey');
    if (publicKey == null || publicKey.isEmpty) {
      throw PlatformException(
        code: 'BIOMETRIC_KEY_CREATE_FAILED',
        message: 'The device did not return a biometric public key.',
      );
    }
    return publicKey;
  }

  /// Signs a server-issued challenge. The native key store presents the
  /// biometric prompt and releases signing capability for this operation only.
  Future<String> signMessage(String message) async {
    if (message.isEmpty) throw ArgumentError.value(message, 'message');
    final signature = await _keyChannel.invokeMethod<String>(
      'sign',
      <String, dynamic>{'message': message},
    );
    if (signature == null || signature.isEmpty) {
      throw PlatformException(
        code: 'BIOMETRIC_SIGN_FAILED',
        message: 'The biometric signature was not returned.',
      );
    }
    return signature;
  }

  Future<bool> isSigningKeyAvailable() async {
    try {
      return await _keyChannel.invokeMethod<bool>('isKeyAvailable') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<void> deleteSigningKey() async {
    try {
      await _keyChannel.invokeMethod<bool>('deleteKey');
    } on PlatformException {
      // Continue local disable even if a stale native key cannot be removed.
    } on MissingPluginException {
      // Native plugin is unavailable on unsupported platforms.
    }
  }

  /// Clears a stale local enrollment after the server confirms that this
  /// device/key is no longer authorized. Ordinary logout must not call this.
  Future<void> clearEnrollment() async {
    await deleteSigningKey();
    await setEnabled(false);
  }

  Future<bool> isAvailable({TargetPlatform? platform}) async {
    final currentPlatform = platform ?? defaultTargetPlatform;
    if (kIsWeb ||
        (currentPlatform != TargetPlatform.android &&
            currentPlatform != TargetPlatform.iOS)) {
      return false;
    }

    try {
      if (!await _localAuth.isDeviceSupported()) return false;
      if (!await _localAuth.canCheckBiometrics) return false;
      return (await _localAuth.getAvailableBiometrics()).isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  Future<bool> authenticate({required String localizedReason}) {
    return _localAuth.authenticate(
      localizedReason: localizedReason,
      options: const AuthenticationOptions(
        biometricOnly: true,
        stickyAuth: true,
      ),
    );
  }
}
