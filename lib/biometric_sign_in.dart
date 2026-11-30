import 'package:flutter/foundation.dart';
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
