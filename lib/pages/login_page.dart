part of '../main.dart';

// Light Glassmorphism Theme with Blue, Gold & White
const _loginCardGlassBg = Color(0xD9FFFFFF);
const _loginGoldRim = Color(0xFFECC868);
const _loginGoldBorder = Color(0x99D4AF37);
const _loginRoyalBlue = Color(0xFF1E70E8);
const _loginDarkBlueText = Color(0xFF0D1B3E);
const _loginMutedBlueText = Color(0xFF5A718F);
const _loginPlaceholderText = Color(0xFF7E92A8);
const _loginErrorColor = Color(0xFFE53935);

Future<void>? _googleSignInInitialization;

Future<void> _ensureGoogleSignInInitialized() {
  const serverClientId = String.fromEnvironment(
    'GOOGLE_SERVER_CLIENT_ID',
    defaultValue: '240178505448-5a07860jqdludkcfe7riival6018cgv6.apps.googleusercontent.com',
  );
  return _googleSignInInitialization ??= GoogleSignIn.instance.initialize(
    serverClientId: serverClientId.isEmpty ? null : serverClientId,
  );
}

class LoginPage extends StatefulWidget {
  const LoginPage({
    super.key,
    this.onLogin,
    this.initialSignUp = false,
    this.biometricSignIn,
    @visibleForTesting this.credentialLogin,
  });

  final VoidCallback? onLogin;
  final bool initialSignUp;
  final BiometricSignIn? biometricSignIn;
  final Future<Map<String, dynamic>> Function({
    required String identifier,
    required String password,
    required bool rememberMe,
  })?
  credentialLogin;

  @override
  State<LoginPage> createState() => _LoginPageState();
}

final RegExp _emailValidationRegex = RegExp(
  r'^[A-Za-z0-9._%+\-]+@(?:[A-Za-z0-9\-]+\.)+[A-Za-z]{2,}$',
);

bool _isValidEmailAddress(String email) =>
    _emailValidationRegex.hasMatch(email);

class _LoginPageState extends State<LoginPage> {
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _referralController = TextEditingController();
  final _passwordController = TextEditingController();
  final _signUpEmailController = TextEditingController();
  final _signUpPasswordController = TextEditingController();

  late bool _isSignUp = widget.initialSignUp;
  bool _emailVerified = false;
  bool _passwordVisible = false;
  bool _signUpPasswordVisible = false;
  bool _acceptedTerms = false;
  bool _rememberMe = true;

  // Inline validation error messages
  String? _loginEmailError;
  String? _loginPasswordError;
  String? _signUpNameError;
  String? _signUpEmailError;
  String? _signUpPasswordError;
  String? _signUpTermsError;

  bool _biometricEnabled = false;
  bool _biometricAvailable = false;
  bool _biometricBusy = false;
  bool _loginBusy = false;
  bool _signUpBusy = false;
  bool _googleBusy = false;

  Map<String, dynamic>? _captchaConfig;
  bool _captchaEnabled = false;
  bool _captchaConfigUnavailable = false;

  BiometricSignIn get _biometricService =>
      widget.biometricSignIn ?? BiometricSignIn.instance;

  @override
  void initState() {
    super.initState();
    unawaited(_restoreSessionThenBiometrics());
    unawaited(_loadCaptchaConfig());
  }

  Future<void> _loadCaptchaConfig() async {
    try {
      final raw = await AuthApi.instance.getCaptchaConfig();
      if (!mounted) return;
      final config = _flattenAuthResponse(raw);
      setState(() {
        _captchaConfig = config;
        _captchaEnabled = _readCaptchaEnabled(config);
        _captchaConfigUnavailable = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _captchaConfigUnavailable = true;
      });
    }
  }

  bool _readCaptchaEnabled(Map<String, dynamic> config) {
    for (final key in const [
      'enabled',
      'captcha_enabled',
      'required',
      'captcha_required',
      'is_enabled',
      'require_captcha_at_login',
    ]) {
      final value = config[key];
      if (value == true || value == 1 || value == 'true') {
        return true;
      }
    }
    return false;
  }

  Future<void> _restoreSessionThenBiometrics() async {
    // Load the remembered identifier before attempting biometric sign-in.
    // These operations must be sequential; racing them can leave the email
    // field empty when the automatic biometric flow starts.
    await _loadRememberedLogin();
    if (!mounted) return;

    await _loadBiometricSignIn();
    if (!mounted) return;

    // If biometric sign-in is enabled, it is the required authentication
    // step after app restart. Do not fall through to cookie auto-login when
    // the native prompt is cancelled, dismissed, or verification fails.
    if (_biometricEnabled) {
      await _signInWithBiometrics();
      return;
    }

    // Cookie-session restoration is allowed only when biometric sign-in is
    // not enabled for this device.
    if (await AuthApi.instance.tryCookieAutoLogin()) {
      if (mounted) widget.onLogin?.call();
    }
  }

  Future<void> _loadRememberedLogin() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      final remembered = preferences.getBool('vtindex_remember_login') ?? true;
      final identifier =
          preferences.getString('vtindex_login_identifier') ?? '';
      if (!mounted) return;
      setState(() {
        _rememberMe = remembered;
        if (remembered && identifier.isNotEmpty) {
          _emailController.text = identifier;
        }
      });
    } catch (_) {}
  }

  Future<void> _saveRememberedLogin() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      await preferences.setBool('vtindex_remember_login', _rememberMe);
      if (_rememberMe) {
        await preferences.setString(
          'vtindex_login_identifier',
          _emailController.text.trim(),
        );
      } else {
        await preferences.remove('vtindex_login_identifier');
      }
    } catch (_) {}
  }

  Future<void> _loadBiometricSignIn() async {
    var enabled = false;
    try {
      // Remove credentials written by older app versions. Password-based
      // biometric fallback is intentionally no longer supported.
      await _biometricService.clearCredentials();
      enabled = await _biometricService.isEnabled();
      if (!mounted) return;
      final available =
          enabled &&
          await _biometricService.isAvailable(
            platform: Theme.of(context).platform,
          ) &&
          await _biometricService.isSigningKeyAvailable();
      if (!mounted) return;
      setState(() {
        _biometricEnabled = enabled;
        _biometricAvailable = available;
      });
    } on PlatformException {
      if (mounted) {
        setState(() {
          _biometricEnabled = enabled;
          _biometricAvailable = false;
        });
      }
    } on MissingPluginException {
      if (mounted) {
        setState(() {
          _biometricEnabled = enabled;
          _biometricAvailable = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _biometricEnabled = enabled;
          _biometricAvailable = false;
        });
      }
    }
  }

  Future<void> _signInWithBiometrics() async {
    if (_biometricBusy || _loginBusy) return;
    AppHaptics.mediumImpact();

    if (!_biometricEnabled || !_biometricAvailable) {
      showAppMessage(
        'Biometric sign-in is not enabled or is unavailable. Use your login ID and password.',
      );
      return;
    }

    final identifier = _emailController.text.trim();
    if (identifier.isEmpty) {
      showAppMessage(
        'Enter your email address before using biometric sign-in.',
      );
      return;
    }

    setState(() => _biometricBusy = true);
    try {
      // A biometric signature is the login credential for this enrolled device.
      // The API obtains a fresh challenge without sending any previous session.
      await AuthApi.instance.biometricLogin(
        identifier: identifier,
        signMessage: _biometricService.signMessage,
      );
      await AuthApi.instance.getProfile();
      if (!mounted) return;
      AppHaptics.selectionClick();
      widget.onLogin?.call();
    } on AuthApiException catch (error) {
      if (error.statusCode == 401 || error.statusCode == 403) {
        // A definitive server rejection means this local key is stale,
        // revoked, or no longer registered. Clear the unusable local toggle
        // and require password sign-in before the user enrolls again.
        try {
          await _biometricService.clearEnrollment();
        } catch (_) {}
        if (mounted) {
          setState(() {
            _biometricEnabled = false;
            _biometricAvailable = false;
          });
          showAppMessage(
            'This device biometric enrollment is no longer valid. Sign in with your password and enable biometrics again in Security Center.',
          );
        }
      } else if (mounted) {
        showAppMessage('Biometric sign-in failed. ${error.message}');
      }
    } on PlatformException {
      if (mounted) {
        showAppMessage(
          'Biometric verification failed. Use your login ID and password instead.',
        );
      }
    } on MissingPluginException {
      if (mounted) {
        showAppMessage(
          'Biometric sign-in is unavailable. Use your login ID and password instead.',
        );
      }
    } catch (_) {
      if (mounted) {
        showAppMessage(
          'Unable to complete biometric sign-in. Check your connection or use your password.',
        );
      }
    } finally {
      if (mounted) setState(() => _biometricBusy = false);
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _referralController.dispose();
    _passwordController.dispose();
    _signUpEmailController.dispose();
    _signUpPasswordController.dispose();
    super.dispose();
  }

  Future<void> _startGoogleAuth() async {
    if (_googleBusy || _loginBusy || _signUpBusy || _biometricBusy) return;
    final isSigningUp = _isSignUp;
    if (isSigningUp && !_acceptedTerms) {
      setState(
        () => _signUpTermsError =
            'Please accept the Terms & Conditions and Privacy Policy.',
      );
      showAppMessage(
        'Please accept the Terms & Conditions and Privacy Policy to continue.',
      );
      return;
    }

    FocusScope.of(context).unfocus();
    setState(() {
      _googleBusy = true;
      if (isSigningUp) {
        _signUpBusy = true;
      } else {
        _loginBusy = true;
      }
    });

    try {
      if (kIsWeb) {
        final authUrl = await AuthApi.instance.startGoogleOAuth(
          isSigningUp ? 'signup' : 'login',
        );
        final uri = Uri.tryParse(authUrl);
        if (uri == null || !uri.hasScheme || !uri.hasAuthority) {
          throw const AuthApiException(
            'The Google authorization URL is invalid.',
          );
        }
        await launchUrl(uri, mode: LaunchMode.platformDefault);
        return;
      }

      await _ensureGoogleSignInInitialized();
      final google = GoogleSignIn.instance;
      if (!google.supportsAuthenticate()) {
        throw const AuthApiException(
          'Google sign-in is not supported on this device. Use email and password instead.',
        );
      }

      final account = await google.authenticate();
      final idToken = account.authentication.idToken;
      if (idToken == null || idToken.isEmpty) {
        throw const AuthApiException(
          'Google did not provide an identity token. Check the Google OAuth client configuration.',
        );
      }

      final response = await AuthApi.instance.googleOAuth(
        idToken: idToken,
        referralCode: isSigningUp ? _referralController.text.trim() : null,
      );
      final maps = _responseMaps(response);
      if (maps.any(
        (map) => map['success'] == false || map['authenticated'] == false,
      )) {
        throw AuthApiException(_apiResponseMessage(response));
      }
      if (!AuthApi.instance.hasToken ||
          !await AuthApi.instance.isAuthenticated()) {
        throw const AuthApiException(
          'Google sign-in completed, but the server did not confirm the app session.',
        );
      }

      if (account.email.isNotEmpty) {
        _emailController.text = account.email;
        await _saveRememberedLogin();
      }
      if (!mounted) return;
      AppHaptics.selectionClick();
      widget.onLogin?.call();
    } catch (error) {
      debugPrint('[GoogleAuth] Sign-in error: $error');
      final message = error.toString().toLowerCase();
      final cancelled =
          message.contains('cancelled') ||
          message.contains('canceled') ||
          message.contains('sign_in_canceled') ||
          message.contains('user_cancelled');
      if (!cancelled && mounted) {
        final detail = error is GoogleSignInException
            ? 'Google sign-in failed (${error.code.name}): ${error.description ?? 'check Firebase SHA-1 / OAuth client config.'}'
            : 'Google sign-in failed. Check your Google OAuth configuration and try again.';
        showAppMessage(error is AuthApiException ? error.message : detail);
      }
    } finally {
      if (mounted) {
        setState(() {
          _googleBusy = false;
          _loginBusy = false;
          _signUpBusy = false;
        });
      }
    }
  }

  Future<void> _submit() async {
    if (_loginBusy || _biometricBusy) return;
    FocusScope.of(context).unfocus();
    final email = _emailController.text.trim();
    final password = _passwordController.text;

    String? emailErr;
    String? passErr;
    if (email.isEmpty) {
      emailErr = 'Please enter your username or email.';
    }
    if (password.isEmpty) {
      passErr = 'Please enter your password.';
    }

    if (emailErr != null || passErr != null) {
      setState(() {
        _loginEmailError = emailErr;
        _loginPasswordError = passErr;
      });
      AppHaptics.mediumImpact();
      return;
    }

    setState(() {
      _loginEmailError = null;
      _loginPasswordError = null;
    });

    AppHaptics.selectionClick();
    setState(() => _loginBusy = true);
    try {
      // Ensure security configuration is available before deciding whether
      // this login requires a GeeTest challenge.
      if (_captchaConfig == null) {
        // Retry a previous configuration fetch failure on the next user
        // attempt instead of permanently locking login until app restart.
        await _loadCaptchaConfig();
      }
      if (_captchaConfigUnavailable) {
        showAppMessage(
          'Could not load login security settings. Check your connection and try again.',
        );
        return;
      }

      Map<String, dynamic>? captcha;
      if (_captchaEnabled) {
        final config = _captchaConfig ?? const <String, dynamic>{};
        final captchaId = (config['captcha_id'] ?? '').toString().trim();
        final configured =
            config['configured'] == true ||
            config['captcha_configured'] == true;
        if (captchaId.isEmpty || !configured) {
          showAppMessage(
            'Login security verification is unavailable. Please try again later.',
          );
          return;
        }
        if (widget.credentialLogin != null) {
          showAppMessage(
            'This login method does not support the required security challenge.',
          );
          return;
        }
        if (!mounted) return;
        final result = await showModalBottomSheet<Map<String, dynamic>>(
          context: context,
          isScrollControlled: true,
          backgroundColor: Colors.transparent,
          barrierColor: Colors.black.withValues(alpha: 0.55),
          builder: (sheetContext) =>
              _SignupCaptchaBottomSheet(captchaId: captchaId),
        );
        if (!mounted || result == null) return;
        captcha = result;
      }
      await _authenticateWithCredentials(
        identifier: email,
        password: password,
        captcha: captcha,
      );
    } finally {
      if (mounted) setState(() => _loginBusy = false);
    }
  }

  List<Map<String, dynamic>> _responseMaps(Map<String, dynamic> response) {
    final nested = response['data'];
    return <Map<String, dynamic>>[
      response,
      if (nested is Map) nested.cast<String, dynamic>(),
    ];
  }

  Map<String, dynamic> _flattenAuthResponse(Map<String, dynamic> response) {
    final nested = response['data'];
    if (nested is Map) {
      return <String, dynamic>{...nested.cast<String, dynamic>(), ...response};
    }
    return response;
  }

  bool _responseHasToken(Map<String, dynamic> response) {
    for (final map in _responseMaps(response)) {
      for (final key in const ['access', 'access_token', 'token']) {
        final value = map[key];
        if (value is String && value.isNotEmpty) return true;
        if (value != null && value is! String) return true;
      }
    }
    return false;
  }

  String _captchaRequiredMessage(Map<String, dynamic> response) {
    for (final map in _responseMaps(response)) {
      final msg = map['message'];
      if (msg is String && msg.trim().isNotEmpty) return msg;
    }
    if (_captchaConfigUnavailable ||
        (_captchaEnabled && _captchaConfig == null)) {
      return 'CAPTCHA verification is required, and CAPTCHA configuration is currently unavailable in this app. Please verify via the web portal or disable Login CAPTCHA in Security Settings.';
    }
    return 'CAPTCHA verification is required. Please verify via the web portal or disable Login CAPTCHA in Security Settings.';
  }

  Future<void> _authenticateWithCredentials({
    required String identifier,
    required String password,
    Map<String, dynamic>? captcha,
  }) async {
    try {
      var response = widget.credentialLogin != null
          ? await widget.credentialLogin!(
              identifier: identifier,
              password: password,
              rememberMe: _rememberMe,
            )
          : await AuthApi.instance.login(
              identifier: identifier,
              password: password,
              rememberMe: _rememberMe,
              captcha: captcha,
            );
      if (_responseMaps(response).any((m) => m['captcha_required'] == true) &&
          captcha == null &&
          widget.credentialLogin == null) {
        // Some server configurations may require CAPTCHA even when the
        // public config response does not advertise it. Recover by prompting
        // once and retrying with the validated challenge.
        final rawConfig = await AuthApi.instance.getCaptchaConfig();
        final config = _flattenAuthResponse(rawConfig);
        final captchaId = (config['captcha_id'] ?? '').toString().trim();
        final configured =
            config['configured'] == true ||
            config['captcha_configured'] == true;
        if (captchaId.isEmpty || !configured) {
          throw AuthApiException(_captchaRequiredMessage(response));
        }
        if (!mounted) return;
        final result = await showModalBottomSheet<Map<String, dynamic>>(
          context: context,
          isScrollControlled: true,
          backgroundColor: Colors.transparent,
          barrierColor: Colors.black.withValues(alpha: 0.55),
          builder: (sheetContext) =>
              _SignupCaptchaBottomSheet(captchaId: captchaId),
        );
        if (result == null || !mounted) return;
        response = await AuthApi.instance.login(
          identifier: identifier,
          password: password,
          rememberMe: _rememberMe,
          captcha: result,
        );
      }
      if (_requiresLoginOtp(response)) {
        final otp = await _requestLoginOtp(identifier);
        if (otp == null || !mounted) return;
        response = await AuthApi.instance.verifyOtp(
          email: identifier,
          otp: otp,
        );
      }
      if (_requiresLoginOtp(response)) {
        throw const AuthApiException(
          'The server still requires a login verification code.',
        );
      }
      final maps = _responseMaps(response);
      if (maps.any((m) => m['captcha_required'] == true)) {
        throw AuthApiException(_captchaRequiredMessage(response));
      }
      if (maps.any(
        (m) => m['success'] == false || m['authenticated'] == false,
      )) {
        throw AuthApiException(_apiResponseMessage(response));
      }
      final responseAuthenticated = maps.any((m) => m['authenticated'] == true);
      final skipRemoteStatusCheck =
          widget.credentialLogin != null &&
          responseAuthenticated &&
          (_responseHasToken(response) || AuthApi.instance.hasToken);
      if (!skipRemoteStatusCheck && !await AuthApi.instance.isAuthenticated()) {
        if (!AuthApi.instance.hasToken) {
          throw const AuthApiException(
            'The server did not confirm an authenticated session.',
          );
        }
      }
      // Store only the identifier, and only after successful authentication.
      if (!mounted) return;
      await _saveRememberedLogin();
      if (!mounted) return;
      AppHaptics.selectionClick();
      widget.onLogin?.call();
    } on AuthApiException catch (error) {
      if (mounted) showAppMessage(error.message);
    } catch (error) {
      if (mounted) {
        showAppMessage(
          'Could not connect to the login server. Check the API host and try again.',
        );
      }
    }
  }

  bool _requiresLoginOtp(Map<String, dynamic> response) {
    for (final map in _responseMaps(response)) {
      for (final key in const [
        'verification_required',
        'requires_verification',
        'otp_required',
        'requires_otp',
        'email_verification_required',
        'otp',
      ]) {
        if (map[key] == true) return true;
      }
      final status = (map['status'] ?? map['state'] ?? '')
          .toString()
          .toLowerCase();
      if (status.contains('otp') || status.contains('verification_required')) {
        return true;
      }
      final message = (map['message'] ?? '').toString().toLowerCase();
      if (message.contains('verification code') ||
          message.contains('verify to continue')) {
        return true;
      }
    }
    return false;
  }

  String _apiResponseMessage(Map<String, dynamic> response) {
    for (final map in _responseMaps(response)) {
      for (final key in const ['message', 'error', 'detail']) {
        final value = map[key];
        if (value is String && value.isNotEmpty) return value;
      }
    }
    return 'Login could not be completed. Please try again.';
  }

  Future<String?> _requestLoginOtp(String email) async {
    unawaited(
      AuthApi.instance
          .loginOtpStatus(email)
          .catchError((_) => <String, dynamic>{}),
    );
    if (!mounted) return null;
    return showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => _LoginOtpDialog(email: email),
    );
  }

  Future<void> _submitSignUp() async {
    if (_signUpBusy) return;
    FocusScope.of(context).unfocus();
    final name = _nameController.text.trim();
    final email = _signUpEmailController.text.trim();
    final password = _signUpPasswordController.text;

    String? nameErr;
    String? emailErr;
    String? passErr;
    String? termsErr;

    if (name.isEmpty) {
      nameErr = 'Please enter your full name.';
    }
    if (email.isEmpty) {
      emailErr = 'Please enter your email address.';
    } else if (!_isValidEmailAddress(email)) {
      emailErr = 'Please enter a valid email address.';
    }
    if (password.isEmpty) {
      passErr = 'Please create a password.';
    } else if (password.length < 8) {
      passErr = 'Password must be at least 8 characters long.';
    }
    if (!_acceptedTerms) {
      termsErr = 'Please accept the Terms & Conditions and Privacy Policy.';
    }

    if (!_emailVerified && emailErr == null) {
      emailErr = 'Please verify your email address to continue.';
    }

    if (nameErr != null ||
        emailErr != null ||
        passErr != null ||
        termsErr != null) {
      setState(() {
        _signUpNameError = nameErr;
        _signUpEmailError = emailErr;
        _signUpPasswordError = passErr;
        _signUpTermsError = termsErr;
      });
      if (emailErr != null &&
          nameErr == null &&
          passErr == null &&
          termsErr == null &&
          !_emailVerified &&
          email.isNotEmpty &&
          _isValidEmailAddress(email)) {
        _showSignUpEmailVerificationModal(
          isDark: Theme.of(context).brightness == Brightness.dark,
        );
      }
      return;
    }

    setState(() {
      _signUpNameError = null;
      _signUpEmailError = null;
      _signUpPasswordError = null;
      _signUpTermsError = null;
      _signUpBusy = true;
    });

    try {
      final deviceInfo = await AuthApi.instance.getDeviceInfo();
      final isNativeMobileApp =
          !kIsWeb &&
          deviceInfo['client_type'] == 'app' &&
          deviceInfo['device_type'] == 'mobile';

      // CAPTCHA remains required for web and desktop clients. The native
      // Android/iOS app uses the explicit mobile-app signup marker instead.
      Map<String, dynamic> captcha = const {};
      if (!isNativeMobileApp) {
        final rawConfig = await AuthApi.instance.getCaptchaConfig();
        final captchaConfig = _flattenAuthResponse(rawConfig);
        final captchaId = (captchaConfig['captcha_id'] ?? '').toString().trim();
        final configured =
            captchaConfig['configured'] == true ||
            captchaConfig['captcha_configured'] == true;
        if (captchaId.isEmpty || !configured) {
          showAppMessage(
            'Signup security verification is temporarily unavailable. Please try again later.',
          );
          return;
        }

        if (!mounted) return;
        final captchaResult = await showModalBottomSheet<Map<String, dynamic>>(
          context: context,
          isScrollControlled: true,
          backgroundColor: Colors.transparent,
          barrierColor: Colors.black.withValues(alpha: 0.55),
          builder: (sheetContext) =>
              _SignupCaptchaBottomSheet(captchaId: captchaId),
        );
        if (!mounted || captchaResult == null) return;
        captcha = captchaResult;
      }
      if (!mounted) return;
      await _createAccount(
        name,
        email,
        password,
        captcha,
        isNativeMobileApp: isNativeMobileApp,
      );
    } on AuthApiException catch (error) {
      if (mounted) showAppMessage(error.message);
    } catch (_) {
      if (mounted) {
        showAppMessage(
          'Could not load the security verification. Please try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _signUpBusy = false);
    }
  }

  Future<void> _createAccount(
    String name,
    String email,
    String password,
    Map<String, dynamic> captcha, {
    required bool isNativeMobileApp,
  }) async {
    if (!_signUpBusy) {
      setState(() => _signUpBusy = true);
    }
    var signupAccepted = false;
    try {
      final encryptedPassword = await AuthApi.instance
          .encryptPasswordForPasswordFlow(password);
      final deviceInfo = await AuthApi.instance.getDeviceInfo();
      final signupPayload = <String, dynamic>{
        'name': name,
        'email': email,
        'password': encryptedPassword,
        'referral_code': _referralController.text.trim(),
        ...deviceInfo,
        if (isNativeMobileApp) 'mobile_app_signup': true,
        if (captcha.isNotEmpty) 'captcha': captcha,
      };
      await AuthApi.instance.signup(signupPayload);
      signupAccepted = true;

      // Signup sets the authenticated access/refresh cookies. Confirm that
      // the newly issued session can access the protected profile endpoint
      // before replacing the signup/login screen with the dashboard.
      await AuthApi.instance.getProfile();
      if (!mounted) return;
      AppHaptics.selectionClick();
      widget.onLogin?.call();
    } on AuthApiException catch (error) {
      if (!mounted) return;
      if (!signupAccepted) {
        showAppMessage(error.message);
        return;
      }
      setState(() {
        _isSignUp = false;
        _emailController.text = email;
      });
      showAppMessage(
        'Your account was created, but automatic sign-in could not be confirmed. Please sign in.',
      );
    } catch (_) {
      if (!mounted) return;
      if (!signupAccepted) {
        showAppMessage('Account creation failed. Please check your details and try again.');
        return;
      }
      setState(() {
        _isSignUp = false;
        _emailController.text = email;
      });
      showAppMessage(
        'Your account may have been created, but automatic sign-in could not be confirmed. Please sign in.',
      );
    } finally {
      if (mounted) setState(() => _signUpBusy = false);
    }
  }

  void _showSignUpEmailVerificationModal({required bool isDark}) {
    FocusScope.of(context).unfocus();
    final email = _signUpEmailController.text.trim();
    if (email.isEmpty || !_isValidEmailAddress(email)) {
      setState(
        () => _signUpEmailError = 'Please enter a valid email address first.',
      );
      return;
    }
    setState(() => _signUpEmailError = null);

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.55),
      builder: (sheetContext) => _SignUpEmailVerificationModal(
        email: email,
        isDark: isDark,
        onVerified: () {
          setState(() {
            _emailVerified = true;
            _signUpEmailError = null;
          });
        },
      ),
    );
  }

  void _showHelpModal() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => _ForgotPasswordFlowModal(
        initialEmail: _emailController.text.trim(),
        isDark: isDark,
        onPasswordResetCompleted: (newEmail, newPassword) {
          setState(() {
            _emailController.text = newEmail;
            _passwordController.text = newPassword;
            _loginEmailError = null;
            _loginPasswordError = null;
          });
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      resizeToAvoidBottomInset: true,
      backgroundColor: isDark
          ? const Color(0xFF18191E)
          : const Color(0xFFEAF1FB),
      body: GestureDetector(
        onTap: () => FocusScope.of(context).unfocus(),
        behavior: HitTestBehavior.opaque,
        child: Stack(
          children: [
            // 1. Full-screen decorative background graphic painter
            Positioned.fill(
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: _LoginBackgroundPainter(isDark: isDark),
                ),
              ),
            ),

            // 2. Main floating glass card (stays anchored without jumping up on keyboard open)
            SafeArea(
              child: Center(
                child: SingleChildScrollView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 20,
                  ),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 440),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(38),
                          child: BackdropFilter(
                            // A smaller blur preserves the glass treatment while
                            // substantially reducing the GPU sampling workload.
                            filter: ImageFilter.blur(sigmaX: 4, sigmaY: 4),
                            child: Container(
                              decoration: BoxDecoration(
                                color: isDark
                                    ? const Color(0xFF25262D)
                                    : _loginCardGlassBg,
                                borderRadius: BorderRadius.circular(38),
                                border: Border.all(
                                  color: isDark
                                      ? const Color(0x33FFFFFF)
                                      : _loginGoldBorder,
                                  width: 1.5,
                                ),
                                boxShadow: [
                                  if (isDark) ...[
                                    const BoxShadow(
                                      color: Color(0x990A0B0E),
                                      offset: Offset(0, 18),
                                      blurRadius: 36,
                                    ),
                                    const BoxShadow(
                                      color: Color(0x1AFFFFFF),
                                      offset: Offset(0, -1),
                                      blurRadius: 6,
                                    ),
                                  ] else ...[
                                    const BoxShadow(
                                      color: Color(0x261E70E8),
                                      offset: Offset(0, 16),
                                      blurRadius: 36,
                                    ),
                                    const BoxShadow(
                                      color: Color(0x33D4AF37),
                                      offset: Offset(0, 0),
                                      blurRadius: 10,
                                    ),
                                  ],
                                ],
                              ),
                              padding: const EdgeInsets.fromLTRB(
                                22,
                                28,
                                22,
                                28,
                              ),
                              child: _isSignUp
                                  ? _buildSignUpContent(isDark: isDark)
                                  : _buildLoginContent(isDark: isDark),
                            ),
                          ),
                        ),
                        const SizedBox(height: 18),

                        // Slogan outside the card
                        Text(
                          'PLAY  •  COMPETE  •  GROW TOGETHER',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: isDark
                                ? const Color(0xFF888F9F)
                                : const Color(0xFF4B5E7D),
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 2.2,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLogoEmblem({required bool isDark}) {
    return Center(
      child: Container(
        width: 122,
        height: 122,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: isDark
              ? const RadialGradient(
                  colors: [Color(0xFF33353E), Color(0xFF222329)],
                )
              : const RadialGradient(colors: [Colors.white, Color(0xFFF3F7FD)]),
          border: Border.all(
            color: isDark ? const Color(0x44FFFFFF) : _loginGoldRim,
            width: 2.8,
          ),
          boxShadow: [
            if (isDark)
              const BoxShadow(
                color: Color(0x800A0B0E),
                offset: Offset(0, 10),
                blurRadius: 20,
              )
            else ...[
              const BoxShadow(
                color: Color(0x2E1E70E8),
                offset: Offset(0, 10),
                blurRadius: 22,
              ),
              const BoxShadow(
                color: Color(0x4DECC868),
                offset: Offset(0, 0),
                blurRadius: 10,
              ),
            ],
          ],
        ),
        padding: const EdgeInsets.all(6),
        child: Container(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: isDark
                ? const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0xFF2A2B33), Color(0xFF1B1C22)],
                  )
                : const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.white, Color(0xFFE8F1FC)],
                  ),
            border: Border.all(
              color: isDark ? const Color(0x22FFFFFF) : const Color(0x66D4AF37),
              width: 1.0,
            ),
          ),
          child: ClipOval(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Image.asset(
                'assets/images/vtindex_app_icon_source.png',
                fit: BoxFit.contain,
                cacheWidth: 144,
                cacheHeight: 144,
                errorBuilder: (context, error, stackTrace) => Image.asset(
                  'assets/images/vtindex_logo_img.png',
                  fit: BoxFit.contain,
                  cacheWidth: 144,
                  cacheHeight: 144,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFieldFeedback({required String? errorText}) {
    if (errorText == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(left: 18, top: 6, bottom: 2),
      child: Row(
        children: [
          const Icon(
            LucideIcons.alertCircle,
            size: 13,
            color: _loginErrorColor,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              errorText,
              style: const TextStyle(
                color: _loginErrorColor,
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLoginContent({required bool isDark}) {
    final titleColor = isDark ? Colors.white : _loginDarkBlueText;
    final subtitleColor = isDark
        ? const Color(0xFF9CA2B2)
        : _loginMutedBlueText;
    final dividerColor = isDark
        ? const Color(0xFF383B47)
        : const Color(0xFFD4E2F2);
    final inputBg = isDark ? const Color(0xFF1C1D23) : const Color(0xFFF4F8FD);
    final inputBorder = isDark ? const Color(0x2EFFFFFF) : _loginGoldBorder;
    final inputTextColor = isDark ? Colors.white : _loginDarkBlueText;
    final placeholderColor = isDark
        ? const Color(0xFF757989)
        : _loginPlaceholderText;
    final prefixIconColor = isDark ? const Color(0xFF8A90A2) : _loginRoyalBlue;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildLogoEmblem(isDark: isDark),
        const SizedBox(height: 20),

        // "Welcome Back"
        Text(
          'Welcome Back',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: titleColor,
            fontSize: 28,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.4,
          ),
        ),
        const SizedBox(height: 8),

        // "— Sign in to continue —"
        Row(
          children: [
            Expanded(
              child: Container(
                height: 1,
                color: dividerColor,
                margin: const EdgeInsets.only(left: 14, right: 12),
              ),
            ),
            Text(
              'Sign in to continue',
              style: TextStyle(
                color: subtitleColor,
                fontSize: 13,
                fontWeight: FontWeight.w500,
                letterSpacing: 0.3,
              ),
            ),
            Expanded(
              child: Container(
                height: 1,
                color: dividerColor,
                margin: const EdgeInsets.only(left: 12, right: 14),
              ),
            ),
          ],
        ),
        const SizedBox(height: 28),

        // Field 1: Username or Email
        Container(
          height: 58,
          decoration: BoxDecoration(
            color: inputBg,
            borderRadius: BorderRadius.circular(30),
            border: Border.all(
              color: _loginEmailError != null ? _loginErrorColor : inputBorder,
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: isDark
                    ? const Color(0x40000000)
                    : const Color(0x0F0D47A1),
                offset: const Offset(0, 3),
                blurRadius: 8,
              ),
            ],
          ),
          child: Center(
            child: TextFormField(
              controller: _emailController,
              textAlignVertical: TextAlignVertical.center,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              cursorColor: isDark ? const Color(0xFF6DA2F5) : _loginRoyalBlue,
              style: TextStyle(
                color: inputTextColor,
                fontSize: 15,
                fontWeight: FontWeight.w600,
                height: 1.25,
              ),
              onChanged: (_) {
                if (_loginEmailError != null) {
                  setState(() => _loginEmailError = null);
                }
              },
              decoration: InputDecoration(
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                disabledBorder: InputBorder.none,
                errorBorder: InputBorder.none,
                focusedErrorBorder: InputBorder.none,
                filled: false,
                fillColor: Colors.transparent,
                isDense: true,
                hintText: 'Username or Email',
                hintStyle: TextStyle(
                  color: placeholderColor,
                  fontSize: 14.5,
                  fontWeight: FontWeight.w500,
                  letterSpacing: 0,
                  height: 1.25,
                ),
                prefixIcon: Padding(
                  padding: const EdgeInsets.only(left: 18, right: 12),
                  child: Icon(
                    LucideIcons.user,
                    color: _loginEmailError != null
                        ? _loginErrorColor
                        : prefixIconColor,
                    size: 21,
                  ),
                ),
                prefixIconConstraints: const BoxConstraints(
                  minWidth: 50,
                  minHeight: 24,
                ),
                contentPadding: const EdgeInsets.only(right: 20),
              ),
            ),
          ),
        ),
        _buildFieldFeedback(errorText: _loginEmailError),
        const SizedBox(height: 14),

        // Field 2: Password
        Container(
          height: 58,
          decoration: BoxDecoration(
            color: inputBg,
            borderRadius: BorderRadius.circular(30),
            border: Border.all(
              color: _loginPasswordError != null
                  ? _loginErrorColor
                  : inputBorder,
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: isDark
                    ? const Color(0x40000000)
                    : const Color(0x0F0D47A1),
                offset: const Offset(0, 3),
                blurRadius: 8,
              ),
            ],
          ),
          child: Center(
            child: TextFormField(
              controller: _passwordController,
              textAlignVertical: TextAlignVertical.center,
              obscureText: !_passwordVisible,
              obscuringCharacter: '•',
              textInputAction: TextInputAction.done,
              onFieldSubmitted: (_) => _submit(),
              cursorColor: isDark ? const Color(0xFF6DA2F5) : _loginRoyalBlue,
              style: TextStyle(
                color: inputTextColor,
                fontSize: 15,
                fontWeight: FontWeight.w600,
                letterSpacing:
                    (_passwordVisible || _passwordController.text.isEmpty)
                    ? 0
                    : 2.5,
                height: 1.25,
              ),
              onChanged: (_) {
                if (_loginPasswordError != null) {
                  setState(() => _loginPasswordError = null);
                }
              },
              decoration: InputDecoration(
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                disabledBorder: InputBorder.none,
                errorBorder: InputBorder.none,
                focusedErrorBorder: InputBorder.none,
                filled: false,
                fillColor: Colors.transparent,
                isDense: true,
                hintText: 'Password',
                hintStyle: TextStyle(
                  color: placeholderColor,
                  fontSize: 14.5,
                  fontWeight: FontWeight.w500,
                  letterSpacing: 0,
                  height: 1.25,
                ),
                prefixIcon: Padding(
                  padding: const EdgeInsets.only(left: 18, right: 12),
                  child: Icon(
                    LucideIcons.lock,
                    color: _loginPasswordError != null
                        ? _loginErrorColor
                        : prefixIconColor,
                    size: 21,
                  ),
                ),
                prefixIconConstraints: const BoxConstraints(
                  minWidth: 50,
                  minHeight: 24,
                ),
                suffixIconConstraints: const BoxConstraints(
                  minWidth: 44,
                  minHeight: 24,
                ),
                suffixIcon: Padding(
                  padding: const EdgeInsets.only(right: 14),
                  child: GestureDetector(
                    onTap: () =>
                        setState(() => _passwordVisible = !_passwordVisible),
                    behavior: HitTestBehavior.opaque,
                    child: Icon(
                      _passwordVisible ? LucideIcons.eye : LucideIcons.eyeOff,
                      color: placeholderColor,
                      size: 20,
                    ),
                  ),
                ),
                contentPadding: const EdgeInsets.only(right: 8),
              ),
            ),
          ),
        ),
        _buildFieldFeedback(errorText: _loginPasswordError),
        const SizedBox(height: 14),

        // Remember Me & Forgot Password? row
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: InkWell(
                onTap: () => setState(() => _rememberMe = !_rememberMe),
                borderRadius: BorderRadius.circular(6),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 2,
                    vertical: 4,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 18,
                        height: 18,
                        decoration: BoxDecoration(
                          color: _rememberMe
                              ? (isDark
                                    ? const Color(0xFF2575FC)
                                    : _loginRoyalBlue)
                              : (isDark
                                    ? const Color(0xFF1E1F24)
                                    : Colors.white),
                          borderRadius: BorderRadius.circular(5),
                          border: Border.all(
                            color: _rememberMe
                                ? (isDark
                                      ? const Color(0xFF2575FC)
                                      : _loginRoyalBlue)
                                : (isDark
                                      ? const Color(0xFF454958)
                                      : const Color(0xFFBACADB)),
                            width: 1.5,
                          ),
                          boxShadow: [
                            if (_rememberMe)
                              BoxShadow(
                                color:
                                    (isDark
                                            ? const Color(0xFF2575FC)
                                            : const Color(0xFF1E70E8))
                                        .withValues(alpha: 0.35),
                                offset: const Offset(0, 2),
                                blurRadius: 4,
                              ),
                          ],
                        ),
                        child: _rememberMe
                            ? const Icon(
                                Icons.check,
                                size: 13,
                                color: Colors.white,
                              )
                            : null,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'Remember Me',
                        style: TextStyle(
                          color: titleColor,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Semantics(
              button: true,
              child: GestureDetector(
                onTap: _showHelpModal,
                behavior: HitTestBehavior.opaque,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 8,
                  ),
                  child: Text(
                    'Forgot Password?',
                    style: TextStyle(
                      color: isDark
                          ? const Color(0xFF6DA2F5)
                          : const Color(0xFF134282),
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 26),

        // Login button (Royal blue gradient pill with gold rim & arrow)
        _buildRaisedButton(
          label: _loginBusy ? 'Connecting…' : 'Slide to Login',
          onPressed: _submit,
          onSlideSubmit: _submit,
          isDark: isDark,
          busy: _loginBusy || _biometricBusy,
          slideToSubmit: true,
        ),
        Align(
          alignment: Alignment.center,
          child: TextButton(
            onPressed: (_loginBusy || _biometricBusy) ? null : _submit,
            child: const Text('Tap to login instead'),
          ),
        ),
        const SizedBox(height: 12),
        _buildGoogleContinueSection(
          isDark: isDark,
          subtitleColor: subtitleColor,
        ),
        const SizedBox(height: 18),

        // Sign up link
        Center(
          child: InkWell(
            onTap: () => setState(() {
              _isSignUp = true;
              _loginEmailError = null;
              _loginPasswordError = null;
            }),
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: Text.rich(
                TextSpan(
                  text: "Don't have an account? ",
                  style: TextStyle(
                    color: subtitleColor,
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                  children: [
                    TextSpan(
                      text: 'Sign up',
                      style: TextStyle(
                        color: isDark
                            ? const Color(0xFF6DA2F5)
                            : _loginRoyalBlue,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ),

        if (_biometricEnabled && !_biometricAvailable) ...[
          const SizedBox(height: 12),
          Center(
            child: Text(
              'Biometric sign-in unavailable. Use your login ID and password.',
              textAlign: TextAlign.center,
              style: TextStyle(color: subtitleColor, fontSize: 11),
            ),
          ),
        ],

        if (_biometricEnabled && _biometricAvailable) ...[
          const SizedBox(height: 24),
          Center(child: _buildFingerprintButton(isDark: isDark)),
        ],
      ],
    );
  }

  Widget _buildSignUpContent({required bool isDark}) {
    final titleColor = isDark ? Colors.white : _loginDarkBlueText;
    final subtitleColor = isDark
        ? const Color(0xFF9CA2B2)
        : _loginMutedBlueText;
    final inputBg = isDark ? const Color(0xFF1C1D23) : const Color(0xFFF4F8FD);
    final inputBorder = isDark ? const Color(0x2EFFFFFF) : _loginGoldBorder;
    final inputTextColor = isDark ? Colors.white : _loginDarkBlueText;
    final placeholderColor = isDark
        ? const Color(0xFF757989)
        : _loginPlaceholderText;
    final prefixIconColor = isDark ? const Color(0xFF8A90A2) : _loginRoyalBlue;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildLogoEmblem(isDark: isDark),
        const SizedBox(height: 20),

        Center(
          child: Text(
            'Create Account',
            style: TextStyle(
              color: titleColor,
              fontSize: 26,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.4,
            ),
          ),
        ),
        const SizedBox(height: 6),
        Center(
          child: Text(
            'Start your trading journey with VT Index',
            style: TextStyle(color: subtitleColor, fontSize: 13),
          ),
        ),
        const SizedBox(height: 24),

        // Full Name
        Container(
          height: 56,
          decoration: BoxDecoration(
            color: inputBg,
            borderRadius: BorderRadius.circular(30),
            border: Border.all(
              color: _signUpNameError != null ? _loginErrorColor : inputBorder,
              width: 1.2,
            ),
          ),
          child: Center(
            child: TextFormField(
              controller: _nameController,
              textAlignVertical: TextAlignVertical.center,
              cursorColor: isDark ? const Color(0xFF6DA2F5) : _loginRoyalBlue,
              style: TextStyle(
                color: inputTextColor,
                fontSize: 15,
                fontWeight: FontWeight.w600,
                height: 1.25,
              ),
              onChanged: (_) {
                if (_signUpNameError != null) {
                  setState(() => _signUpNameError = null);
                }
              },
              decoration: InputDecoration(
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                disabledBorder: InputBorder.none,
                errorBorder: InputBorder.none,
                focusedErrorBorder: InputBorder.none,
                filled: false,
                fillColor: Colors.transparent,
                isDense: true,
                hintText: 'Full Name',
                hintStyle: TextStyle(
                  color: placeholderColor,
                  fontSize: 14.5,
                  height: 1.25,
                ),
                prefixIcon: Padding(
                  padding: const EdgeInsets.only(left: 18, right: 12),
                  child: Icon(
                    LucideIcons.user,
                    color: _signUpNameError != null
                        ? _loginErrorColor
                        : prefixIconColor,
                    size: 20,
                  ),
                ),
                prefixIconConstraints: const BoxConstraints(
                  minWidth: 50,
                  minHeight: 24,
                ),
                contentPadding: const EdgeInsets.only(right: 20),
              ),
            ),
          ),
        ),
        _buildFieldFeedback(errorText: _signUpNameError),
        const SizedBox(height: 14),

        // Email Address
        Container(
          height: 56,
          decoration: BoxDecoration(
            color: inputBg,
            borderRadius: BorderRadius.circular(30),
            border: Border.all(
              color: _signUpEmailError != null ? _loginErrorColor : inputBorder,
              width: 1.2,
            ),
          ),
          child: Center(
            child: Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _signUpEmailController,
                    textAlignVertical: TextAlignVertical.center,
                    keyboardType: TextInputType.emailAddress,
                    cursorColor: isDark
                        ? const Color(0xFF6DA2F5)
                        : _loginRoyalBlue,
                    style: TextStyle(
                      color: inputTextColor,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      height: 1.25,
                    ),
                    onChanged: (_) {
                      if (_emailVerified) {
                        setState(() => _emailVerified = false);
                      }
                      if (_signUpEmailError != null) {
                        setState(() => _signUpEmailError = null);
                      }
                    },
                    decoration: InputDecoration(
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      disabledBorder: InputBorder.none,
                      errorBorder: InputBorder.none,
                      focusedErrorBorder: InputBorder.none,
                      filled: false,
                      fillColor: Colors.transparent,
                      isDense: true,
                      hintText: 'Email Address',
                      hintStyle: TextStyle(
                        color: placeholderColor,
                        fontSize: 14.5,
                        height: 1.25,
                      ),
                      prefixIcon: Padding(
                        padding: const EdgeInsets.only(left: 18, right: 12),
                        child: Icon(
                          LucideIcons.mail,
                          color: _signUpEmailError != null
                              ? _loginErrorColor
                              : prefixIconColor,
                          size: 20,
                        ),
                      ),
                      prefixIconConstraints: const BoxConstraints(
                        minWidth: 50,
                        minHeight: 24,
                      ),
                      contentPadding: const EdgeInsets.only(right: 12),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(right: 10),
                  child: FilledButton(
                    onPressed: _emailVerified
                        ? null
                        : () =>
                              _showSignUpEmailVerificationModal(isDark: isDark),
                    style: FilledButton.styleFrom(
                      backgroundColor: _emailVerified
                          ? const Color(0xFF2E7D32)
                          : _loginRoyalBlue,
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: const Color(0xFF2E7D32),
                      disabledForegroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      minimumSize: const Size(0, 36),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (_emailVerified) ...[
                          const Icon(
                            Icons.check_rounded,
                            size: 14,
                            color: Colors.white,
                          ),
                          const SizedBox(width: 4),
                        ],
                        Text(
                          _emailVerified ? 'Verified' : 'Verify',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        _buildFieldFeedback(errorText: _signUpEmailError),
        const SizedBox(height: 14),

        // IB Referral Code (Optional)
        Container(
          height: 56,
          decoration: BoxDecoration(
            color: inputBg,
            borderRadius: BorderRadius.circular(30),
            border: Border.all(color: inputBorder, width: 1.2),
          ),
          child: Center(
            child: TextFormField(
              controller: _referralController,
              textAlignVertical: TextAlignVertical.center,
              cursorColor: isDark ? const Color(0xFF6DA2F5) : _loginRoyalBlue,
              style: TextStyle(
                color: inputTextColor,
                fontSize: 15,
                fontWeight: FontWeight.w600,
                height: 1.25,
              ),
              decoration: InputDecoration(
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                disabledBorder: InputBorder.none,
                errorBorder: InputBorder.none,
                focusedErrorBorder: InputBorder.none,
                filled: false,
                fillColor: Colors.transparent,
                isDense: true,
                hintText: 'IB Referral Code (Optional)',
                hintStyle: TextStyle(
                  color: placeholderColor,
                  fontSize: 14.5,
                  height: 1.25,
                ),
                prefixIcon: Padding(
                  padding: const EdgeInsets.only(left: 18, right: 12),
                  child: Icon(
                    LucideIcons.tag,
                    color: prefixIconColor,
                    size: 20,
                  ),
                ),
                prefixIconConstraints: const BoxConstraints(
                  minWidth: 50,
                  minHeight: 24,
                ),
                contentPadding: const EdgeInsets.only(right: 20),
              ),
            ),
          ),
        ),
        const SizedBox(height: 14),

        // Password
        Container(
          height: 56,
          decoration: BoxDecoration(
            color: inputBg,
            borderRadius: BorderRadius.circular(30),
            border: Border.all(
              color: _signUpPasswordError != null
                  ? _loginErrorColor
                  : inputBorder,
              width: 1.2,
            ),
          ),
          child: Center(
            child: TextFormField(
              controller: _signUpPasswordController,
              textAlignVertical: TextAlignVertical.center,
              obscureText: !_signUpPasswordVisible,
              obscuringCharacter: '•',
              cursorColor: isDark ? const Color(0xFF6DA2F5) : _loginRoyalBlue,
              style: TextStyle(
                color: inputTextColor,
                fontSize: 15,
                fontWeight: FontWeight.w600,
                letterSpacing:
                    (_signUpPasswordVisible ||
                        _signUpPasswordController.text.isEmpty)
                    ? 0
                    : 2.5,
                height: 1.25,
              ),
              onChanged: (_) {
                if (_signUpPasswordError != null) {
                  setState(() => _signUpPasswordError = null);
                }
              },
              decoration: InputDecoration(
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                disabledBorder: InputBorder.none,
                errorBorder: InputBorder.none,
                focusedErrorBorder: InputBorder.none,
                filled: false,
                fillColor: Colors.transparent,
                isDense: true,
                hintText: 'Password (min. 8 characters)',
                hintStyle: TextStyle(
                  color: placeholderColor,
                  fontSize: 14.5,
                  letterSpacing: 0,
                  height: 1.25,
                ),
                prefixIcon: Padding(
                  padding: const EdgeInsets.only(left: 18, right: 12),
                  child: Icon(
                    LucideIcons.lock,
                    color: _signUpPasswordError != null
                        ? _loginErrorColor
                        : prefixIconColor,
                    size: 20,
                  ),
                ),
                prefixIconConstraints: const BoxConstraints(
                  minWidth: 50,
                  minHeight: 24,
                ),
                suffixIconConstraints: const BoxConstraints(
                  minWidth: 44,
                  minHeight: 24,
                ),
                suffixIcon: Padding(
                  padding: const EdgeInsets.only(right: 14),
                  child: GestureDetector(
                    onTap: () => setState(
                      () => _signUpPasswordVisible = !_signUpPasswordVisible,
                    ),
                    behavior: HitTestBehavior.opaque,
                    child: Icon(
                      _signUpPasswordVisible
                          ? LucideIcons.eye
                          : LucideIcons.eyeOff,
                      color: placeholderColor,
                      size: 20,
                    ),
                  ),
                ),
                contentPadding: const EdgeInsets.only(right: 8),
              ),
            ),
          ),
        ),
        _buildFieldFeedback(errorText: _signUpPasswordError),
        const SizedBox(height: 16),

        // Terms Checkbox
        Row(
          children: [
            Checkbox(
              value: _acceptedTerms,
              onChanged: (v) => setState(() {
                _acceptedTerms = v ?? false;
                if (_signUpTermsError != null) _signUpTermsError = null;
              }),
              activeColor: isDark ? const Color(0xFF2575FC) : _loginRoyalBlue,
              checkColor: Colors.white,
              side: BorderSide(
                color: _signUpTermsError != null
                    ? _loginErrorColor
                    : (isDark
                          ? const Color(0xFF454958)
                          : const Color(0xFFBACADB)),
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            Expanded(
              child: GestureDetector(
                onTap: () => setState(() {
                  _acceptedTerms = !_acceptedTerms;
                  if (_signUpTermsError != null) _signUpTermsError = null;
                }),
                child: Text.rich(
                  TextSpan(
                    text: 'I agree to the ',
                    style: TextStyle(color: subtitleColor, fontSize: 12.5),
                    children: [
                      TextSpan(
                        text: 'Terms & Conditions',
                        style: TextStyle(
                          color: isDark
                              ? const Color(0xFF6DA2F5)
                              : _loginRoyalBlue,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const TextSpan(text: ' and '),
                      TextSpan(
                        text: 'Privacy Policy',
                        style: TextStyle(
                          color: isDark
                              ? const Color(0xFF6DA2F5)
                              : _loginRoyalBlue,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
        _buildFieldFeedback(errorText: _signUpTermsError),
        const SizedBox(height: 22),

        _buildRaisedButton(
          label: _signUpBusy ? 'Creating Account…' : 'Create Account',
          onPressed: _signUpBusy ? null : _submitSignUp,
          isDark: isDark,
          busy: _signUpBusy,
        ),
        const SizedBox(height: 20),
        _buildGoogleContinueSection(
          isDark: isDark,
          subtitleColor: subtitleColor,
        ),
        const SizedBox(height: 16),

        Center(
          child: InkWell(
            onTap: () => setState(() {
              _isSignUp = false;
              _signUpNameError = null;
              _signUpEmailError = null;
              _signUpPasswordError = null;
              _signUpTermsError = null;
            }),
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              child: Text.rich(
                TextSpan(
                  text: 'Already have an account? ',
                  style: TextStyle(color: subtitleColor, fontSize: 13),
                  children: [
                    TextSpan(
                      text: 'Login',
                      style: TextStyle(
                        color: isDark
                            ? const Color(0xFF6DA2F5)
                            : _loginRoyalBlue,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildGoogleContinueSection({
    required bool isDark,
    required Color subtitleColor,
  }) {
    final buttonText = isDark ? Colors.white : const Color(0xFF24364B);
    final borderColor = isDark
        ? const Color(0x55D6B65C)
        : const Color(0x99D7B64F);
    final surfaceTop = isDark
        ? const Color(0xFF1D2D45)
        : const Color(0xFFF4F8FF);
    final surfaceBottom = isDark
        ? const Color(0xFF172338)
        : const Color(0xFFE5EEFC);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Divider(
                color: isDark
                    ? const Color(0x35FFFFFF)
                    : const Color(0xFFD9E2ED),
                thickness: 1,
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Text(
                'OR CONTINUE WITH',
                style: TextStyle(
                  color: subtitleColor,
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.25,
                ),
              ),
            ),
            Expanded(
              child: Divider(
                color: isDark
                    ? const Color(0x35FFFFFF)
                    : const Color(0xFFD9E2ED),
                thickness: 1,
              ),
            ),
          ],
        ),
        const SizedBox(height: 15),
        Container(
          height: 56,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [surfaceTop, surfaceBottom],
            ),
            border: Border.all(color: borderColor, width: 1),
            boxShadow: isDark
                ? const []
                : [
                    BoxShadow(
                      color: const Color(0xFF174A82).withValues(alpha: 0.12),
                      blurRadius: 16,
                      offset: const Offset(0, 5),
                    ),
                    BoxShadow(
                      color: const Color(0xFFFFC857).withValues(alpha: 0.16),
                      blurRadius: 7,
                      offset: const Offset(0, 1),
                    ),
                  ],
          ),
          child: OutlinedButton(
            onPressed: _googleBusy ? null : _startGoogleAuth,
            style: OutlinedButton.styleFrom(
              backgroundColor: Colors.transparent,
              foregroundColor: buttonText,
              side: BorderSide.none,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(28),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 20),
              overlayColor: isDark
                  ? Colors.white.withValues(alpha: 0.06)
                  : const Color(0xFF174A82).withValues(alpha: 0.04),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: const Color(0xFFE0C66D),
                      width: 1.1,
                    ),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x180D3973),
                        blurRadius: 4,
                        offset: Offset(0, 1),
                      ),
                    ],
                  ),
                  alignment: Alignment.center,
                  child: const Text(
                    'G',
                    style: TextStyle(
                      color: Color(0xFF4285F4),
                      fontSize: 21,
                      fontWeight: FontWeight.w800,
                      fontFamily: 'Arial',
                      height: 1,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                _googleBusy
                    ? SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          valueColor: AlwaysStoppedAnimation<Color>(buttonText),
                        ),
                      )
                    : Text(
                        'Continue with Google',
                        style: TextStyle(
                          color: buttonText,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.05,
                        ),
                      ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildRaisedButton({
    required String label,
    required VoidCallback? onPressed,
    required bool isDark,
    bool busy = false,
    bool slideToSubmit = false,
    Future<void> Function()? onSlideSubmit,
  }) {
    if (slideToSubmit) {
      return _SlideToSubmitButton(
        label: label,
        onSubmit: onSlideSubmit,
        isDark: isDark,
        busy: busy,
      );
    }

    return FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: Colors.transparent,
        disabledBackgroundColor: Colors.transparent,
        shadowColor: Colors.transparent,
        padding: EdgeInsets.zero,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
      ),
      child: Ink(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(30),
          gradient: isDark
              ? const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFF353740), Color(0xFF24252C)],
                )
              : const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFF267DFF), Color(0xFF0B52C7)],
                ),
          border: Border.all(
            color: isDark ? const Color(0x44FFFFFF) : _loginGoldRim,
            width: 1.5,
          ),
        ),
        child: SizedBox(
          height: 58,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Center(
                child: Text(
                  label,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.3,
                  ),
                ),
              ),
              if (busy)
                const Positioned(
                  right: 14,
                  child: SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  ),
                )
              else
                const Positioned(
                  right: 8,
                  child: SizedBox(
                    width: 42,
                    height: 42,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Color(0x38FFFFFF),
                      ),
                      child: Icon(
                        Icons.arrow_forward_rounded,
                        color: Colors.white,
                        size: 20,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFingerprintButton({required bool isDark}) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: _signInWithBiometrics,
        borderRadius: BorderRadius.circular(42),
        splashColor: isDark ? const Color(0x33FFFFFF) : const Color(0x331E70E8),
        child: Container(
          width: 76,
          height: 76,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: isDark ? const Color(0xFF292A32) : Colors.white,
            border: Border.all(
              color: isDark ? const Color(0x44FFFFFF) : _loginGoldRim,
              width: 2.2,
            ),
            boxShadow: [
              if (isDark)
                const BoxShadow(
                  color: Color(0x80000000),
                  offset: Offset(0, 6),
                  blurRadius: 14,
                )
              else ...[
                const BoxShadow(
                  color: Color(0x261E70E8),
                  offset: Offset(0, 6),
                  blurRadius: 14,
                ),
                const BoxShadow(
                  color: Color(0x40D4AF37),
                  offset: Offset(0, 0),
                  blurRadius: 8,
                ),
              ],
            ],
          ),
          padding: const EdgeInsets.all(5),
          child: Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isDark ? const Color(0xFF202127) : const Color(0xFFF7FAFF),
              border: Border.all(
                color: isDark
                    ? const Color(0x22FFFFFF)
                    : const Color(0x66D4AF37),
                width: 1.0,
              ),
            ),
            child: Center(
              child: _biometricBusy
                  ? SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: isDark ? Colors.white : _loginRoyalBlue,
                      ),
                    )
                  : Icon(
                      Icons.fingerprint,
                      color: isDark ? Colors.white : _loginRoyalBlue,
                      size: 44,
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Custom painter for the ethereal blue ambient background with fluid ribbons, golden curves, and dot matrix
class _LoginBackgroundPainter extends CustomPainter {
  const _LoginBackgroundPainter({this.isDark = false});

  final bool isDark;

  static final TextPainter _moreThanAGamePainter = TextPainter(
    text: const TextSpan(
      text: 'MORE\nTHAN\nA GAME',
      style: TextStyle(
        color: Color(0xFF0F1E36),
        fontSize: 9.5,
        fontWeight: FontWeight.w800,
        letterSpacing: 2.2,
        height: 1.3,
      ),
    ),
    textAlign: TextAlign.center,
    textDirection: TextDirection.ltr,
  )..layout();

  @override
  void paint(Canvas canvas, Size size) {
    if (isDark) {
      _paintDark(canvas, size);
    } else {
      _paintLight(canvas, size);
    }
  }

  void _paintDark(Canvas canvas, Size size) {
    // 1. Charcoal neumorphic dark background
    final baseGradient = const LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [Color(0xFF1B1C21), Color(0xFF141518)],
    ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, Paint()..shader = baseGradient);

    // 2. Subtle top-left radial glow
    final topOrbPaint = Paint()
      ..shader =
          const RadialGradient(
            center: Alignment.topLeft,
            radius: 1.0,
            colors: [Color(0x333A3C46), Color(0x003A3C46)],
          ).createShader(
            Rect.fromCircle(center: const Offset(40, 70), radius: 210),
          );
    canvas.drawCircle(const Offset(40, 70), 210, topOrbPaint);

    // 3. Subtle bottom-left 4x4 matrix of dark dots
    final dotPaint = Paint()..color = const Color(0x337A7E8D);
    for (int r = 0; r < 4; r++) {
      for (int c = 0; c < 4; c++) {
        canvas.drawCircle(
          Offset(28.0 + (c * 13.0), size.height - 110.0 + (r * 13.0)),
          2.2,
          dotPaint,
        );
      }
    }
  }

  void _paintLight(Canvas canvas, Size size) {
    // 1. Soft atmospheric base gradient matching reference
    final baseGradient = const LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color(0xFFEFF5FD), Color(0xFFF8FAFE), Color(0xFFE2EDFC)],
    ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, Paint()..shader = baseGradient);

    // 2. Top-left ambient royal blue sphere with golden boundary curve
    final blueOrbPaint = Paint()
      ..shader =
          const RadialGradient(
            center: Alignment.topLeft,
            radius: 1.0,
            colors: [Color(0xFF2575FC), Color(0xFF0F52BA), Color(0x000F52BA)],
            stops: [0.0, 0.65, 1.0],
          ).createShader(
            Rect.fromCircle(center: const Offset(40, 70), radius: 210),
          );
    canvas.drawCircle(const Offset(40, 70), 210, blueOrbPaint);

    final goldRibbonPaint = Paint()
      ..color = const Color(0xFFECC868)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6;

    final pathTop = Path();
    pathTop.moveTo(0, 175);
    pathTop.cubicTo(65, 160, 145, 115, 170, 0);
    canvas.drawPath(pathTop, goldRibbonPaint);

    // 3. Right side floating blurred sphere
    final rightOrbPaint = Paint()
      ..shader =
          const RadialGradient(colors: [Color(0x7386B8F7), Color(0x0086B8F7)])
              .createShader(
                Rect.fromCircle(
                  center: Offset(size.width + 10, size.height * 0.28),
                  radius: 150,
                ),
              );
    canvas.drawCircle(
      Offset(size.width + 10, size.height * 0.28),
      150,
      rightOrbPaint,
    );

    // 4. Bottom-right sweeping fluid royal curves with gold edge
    final bottomBlueGrad =
        const RadialGradient(
          center: Alignment.bottomRight,
          radius: 1.15,
          colors: [Color(0xFF0B46A8), Color(0xFF1565C0), Color(0x001976D2)],
          stops: [0.0, 0.7, 1.0],
        ).createShader(
          Rect.fromCircle(
            center: Offset(size.width, size.height),
            radius: size.width * 0.85,
          ),
        );

    final bottomPath = Path();
    bottomPath.moveTo(size.width * 0.28, size.height);
    bottomPath.cubicTo(
      size.width * 0.48,
      size.height * 0.88,
      size.width * 0.74,
      size.height * 0.82,
      size.width,
      size.height * 0.77,
    );
    bottomPath.lineTo(size.width, size.height);
    bottomPath.close();
    canvas.drawPath(bottomPath, Paint()..shader = bottomBlueGrad);

    final goldBottomPath = Path();
    goldBottomPath.moveTo(size.width * 0.28, size.height);
    goldBottomPath.cubicTo(
      size.width * 0.48,
      size.height * 0.88,
      size.width * 0.74,
      size.height * 0.82,
      size.width,
      size.height * 0.77,
    );
    canvas.drawPath(goldBottomPath, goldRibbonPaint);

    // 5. Bottom-left 4x4 matrix of subtle light blue dots
    final dotPaint = Paint()..color = const Color(0x999EBCE8);
    for (int r = 0; r < 4; r++) {
      for (int c = 0; c < 4; c++) {
        canvas.drawCircle(
          Offset(28.0 + (c * 13.0), size.height - 110.0 + (r * 13.0)),
          2.2,
          dotPaint,
        );
      }
    }

    // 6. Bottom-right text: "MORE THAN A GAME" with gold horizontal line
    final textPainter = _moreThanAGamePainter;
    final textX = size.width - textPainter.width - 24;
    final textY = size.height - textPainter.height - 30;
    if (textX > 0 && textY > 0) {
      textPainter.paint(canvas, Offset(textX, textY));
      final barPaint = Paint()
        ..color = const Color(0xFFECC868)
        ..style = PaintingStyle.fill;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(
            textX + (textPainter.width - 22) / 2,
            textY + textPainter.height + 6,
            22,
            2.5,
          ),
          const Radius.circular(2),
        ),
        barPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _LoginBackgroundPainter oldDelegate) =>
      oldDelegate.isDark != isDark;
}

/// 5-Step interactive Forgot Password bottom modal flow
class _ForgotPasswordFlowModal extends StatefulWidget {
  const _ForgotPasswordFlowModal({
    required this.initialEmail,
    required this.isDark,
    required this.onPasswordResetCompleted,
  });

  final String initialEmail;
  final bool isDark;
  final void Function(String email, String newPassword)
  onPasswordResetCompleted;

  @override
  State<_ForgotPasswordFlowModal> createState() =>
      _ForgotPasswordFlowModalState();
}

class _ForgotPasswordFlowModalState extends State<_ForgotPasswordFlowModal> {
  int _currentStep =
      1; // 1: Email, 2: OTP, 3: New & Confirm Password, 4: Success

  late final TextEditingController _emailController;
  final TextEditingController _otpController = TextEditingController();
  final FocusNode _otpFocusNode = FocusNode();
  final TextEditingController _newPasswordController = TextEditingController();
  final TextEditingController _confirmPasswordController =
      TextEditingController();

  bool _newPasswordVisible = false;
  bool _confirmPasswordVisible = false;
  bool _submitting = false;
  bool _resending = false;

  String? _stepError;
  String? _resetToken;
  int _resendCountdown = 0;
  Timer? _countdownTimer;

  @override
  void initState() {
    super.initState();
    _emailController = TextEditingController(text: widget.initialEmail);
    _otpFocusNode.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    _emailController.dispose();
    _otpController.dispose();
    _otpFocusNode.dispose();
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  void _startTimer({int seconds = 45}) {
    _countdownTimer?.cancel();
    final duration = seconds.clamp(1, 3600);
    setState(() => _resendCountdown = duration);
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      if (_resendCountdown > 1) {
        setState(() => _resendCountdown--);
      } else {
        timer.cancel();
        setState(() => _resendCountdown = 0);
      }
    });
  }

  int? _retryAfterSeconds(AuthApiException error) {
    final data = error.data;
    final raw = data?['retry_after'];
    if (raw is num) return raw.toInt();
    if (raw is String) return int.tryParse(raw);
    return null;
  }

  String _formatCooldown(int seconds) {
    final minutes = seconds ~/ 60;
    final remainder = seconds % 60;
    if (minutes > 0) {
      return '${minutes}m ${remainder.toString().padLeft(2, '0')}s';
    }
    return '${seconds}s';
  }

  Future<void> _resendResetOtp() async {
    if (_resending || _submitting) return;
    setState(() {
      _resending = true;
      _otpController.clear();
      _stepError = null;
    });
    _otpFocusNode.requestFocus();
    try {
      await AuthApi.instance.sendResetOtp(_emailController.text.trim());
      if (mounted) _startTimer();
    } on AuthApiException catch (error) {
      if (mounted) {
        final retryAfter = error.statusCode == 429
            ? _retryAfterSeconds(error)
            : null;
        setState(() {
          _stepError = retryAfter != null
              ? 'Too many requests. Please wait ${_formatCooldown(retryAfter)} before requesting another code.'
              : error.message;
        });
        if (retryAfter != null) _startTimer(seconds: retryAfter);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _stepError = 'Could not resend the reset code.');
      }
    } finally {
      if (mounted) setState(() => _resending = false);
    }
  }

  // --- Step 1: Send OTP to Email ---
  Future<void> _submitStep1() async {
    if (_submitting) return;
    FocusScope.of(context).unfocus();
    final email = _emailController.text.trim();
    if (email.isEmpty) {
      setState(
        () => _stepError = 'Please enter your registered email address.',
      );
      return;
    }
    if (!_isValidEmailAddress(email)) {
      setState(() => _stepError = 'Please enter a valid email address.');
      return;
    }
    setState(() {
      _submitting = true;
      _stepError = null;
    });
    try {
      await AuthApi.instance.sendResetOtp(email);
      if (!mounted) return;
      _otpController.clear();
      setState(() {
        _stepError = null;
        _currentStep = 2;
      });
      _startTimer();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _otpFocusNode.requestFocus();
      });
    } on AuthApiException catch (error) {
      if (mounted) {
        final retryAfter = error.statusCode == 429
            ? _retryAfterSeconds(error)
            : null;
        setState(() {
          _stepError = retryAfter != null
              ? 'Too many requests. Please wait ${_formatCooldown(retryAfter)} before requesting another code.'
              : error.message;
        });
        if (retryAfter != null) _startTimer(seconds: retryAfter);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _stepError = 'Could not send the reset code.');
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  // --- Step 2: Verify OTP ---
  Future<void> _submitStep2() async {
    if (_submitting) return;
    FocusScope.of(context).unfocus();
    final otp = _otpController.text.trim();
    if (otp.isEmpty) {
      setState(() => _stepError = 'Please enter the verification code.');
      return;
    }
    if (otp.length != 6 || !RegExp(r'^\d{6}$').hasMatch(otp)) {
      setState(
        () =>
            _stepError = 'Please enter the complete 6-digit verification code.',
      );
      return;
    }
    setState(() {
      _submitting = true;
      _stepError = null;
    });
    try {
      final result = await AuthApi.instance.verifyResetOtp(
        email: _emailController.text.trim(),
        otp: otp,
      );
      final nested = result['data'];
      final resetToken =
          result['reset_token'] ??
          (nested is Map ? nested['reset_token'] : null);
      if (resetToken is! String || resetToken.isEmpty) {
        throw const AuthApiException(
          'The server did not return a password reset token.',
        );
      }
      if (!mounted) return;
      _countdownTimer?.cancel();
      setState(() {
        _stepError = null;
        _resetToken = resetToken;
        _currentStep = 3;
      });
    } on AuthApiException catch (error) {
      if (mounted) setState(() => _stepError = error.message);
    } catch (_) {
      if (mounted) {
        setState(() => _stepError = 'Could not verify the reset code.');
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  // --- Step 3: Set New Password & Confirm Password (in same window one by one) ---
  Future<void> _submitStep3() async {
    if (_submitting) return;
    FocusScope.of(context).unfocus();
    final pass = _newPasswordController.text;
    final confirm = _confirmPasswordController.text;
    if (pass.isEmpty) {
      setState(() => _stepError = 'Please enter your new password.');
      return;
    }
    if (pass.length < 8) {
      setState(
        () => _stepError = 'Password must be at least 8 characters long.',
      );
      return;
    }
    if (confirm.isEmpty) {
      setState(() => _stepError = 'Please confirm your new password.');
      return;
    }
    if (confirm != pass) {
      setState(() => _stepError = 'Passwords do not match. Please re-enter.');
      return;
    }
    setState(() {
      _submitting = true;
      _stepError = null;
    });
    try {
      final encryptedPassword = await AuthApi.instance
          .encryptPasswordForPasswordFlow(_newPasswordController.text);
      await AuthApi.instance.confirmPasswordReset({
        'email': _emailController.text.trim(),
        'new_password': encryptedPassword,
        'reset_token': _resetToken,
      });
      if (!mounted) return;
      setState(() {
        _stepError = null;
        _currentStep = 4;
      });
      widget.onPasswordResetCompleted(
        _emailController.text.trim(),
        _newPasswordController.text,
      );
    } on AuthApiException catch (error) {
      if (mounted) setState(() => _stepError = error.message);
    } catch (_) {
      if (mounted) {
        setState(() => _stepError = 'Could not reset your password.');
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  // --- Step 4: Finish & Back to Login ---
  void _submitStep4() {
    Navigator.pop(context);
  }

  Widget _buildStepErrorFeedback() {
    if (_stepError == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(left: 4, top: 8, bottom: 2),
      child: Row(
        children: [
          const Icon(
            LucideIcons.alertCircle,
            size: 14,
            color: _loginErrorColor,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              _stepError!,
              style: const TextStyle(
                color: _loginErrorColor,
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActionButton({
    required String label,
    required VoidCallback? onPressed,
    IconData icon = Icons.arrow_forward_rounded,
    bool busy = false,
  }) {
    return FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: Colors.transparent,
        disabledBackgroundColor: Colors.transparent,
        shadowColor: Colors.transparent,
        padding: EdgeInsets.zero,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
      ),
      child: Ink(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(30),
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF267DFF), Color(0xFF0B52C7)],
          ),
          border: Border.all(color: _loginGoldRim, width: 1.5),
          boxShadow: const [
            BoxShadow(
              color: Color(0x4D1E70E8),
              offset: Offset(0, 6),
              blurRadius: 14,
            ),
          ],
        ),
        child: SizedBox(
          height: 54,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Center(
                child: Text(
                  label,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.3,
                  ),
                ),
              ),
              Positioned(
                right: 8,
                child: busy
                    ? const Padding(
                        padding: EdgeInsets.only(right: 6),
                        child: SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        ),
                      )
                    : Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white.withValues(alpha: 0.22),
                        ),
                        child: Icon(icon, color: Colors.white, size: 19),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // --- View: Step 1 Content ---
  Widget _buildStep1Content(
    Color titleColor,
    Color subtitleColor,
    Color inputBg,
    Color inputBorder,
    Color inputTextColor,
    Color placeholderColor,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Confirm Email Address',
          style: TextStyle(
            color: titleColor,
            fontSize: 20,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Enter your registered email address to receive a one-time verification code (OTP).',
          style: TextStyle(color: subtitleColor, fontSize: 13.5, height: 1.4),
        ),
        const SizedBox(height: 22),
        Container(
          height: 56,
          decoration: BoxDecoration(
            color: inputBg,
            borderRadius: BorderRadius.circular(30),
            border: Border.all(
              color: _stepError != null ? _loginErrorColor : inputBorder,
              width: 1.2,
            ),
          ),
          child: Center(
            child: TextFormField(
              controller: _emailController,
              textAlignVertical: TextAlignVertical.center,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.done,
              onFieldSubmitted: (_) => _submitStep1(),
              cursorColor: _loginRoyalBlue,
              style: TextStyle(
                color: inputTextColor,
                fontSize: 15,
                fontWeight: FontWeight.w600,
                height: 1.25,
              ),
              onChanged: (_) {
                if (_stepError != null) setState(() => _stepError = null);
              },
              decoration: InputDecoration(
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                disabledBorder: InputBorder.none,
                errorBorder: InputBorder.none,
                focusedErrorBorder: InputBorder.none,
                filled: false,
                fillColor: Colors.transparent,
                isDense: true,
                hintText: 'Email Address',
                hintStyle: TextStyle(
                  color: placeholderColor,
                  fontSize: 14.5,
                  height: 1.25,
                ),
                prefixIcon: Padding(
                  padding: const EdgeInsets.only(left: 18, right: 12),
                  child: Icon(
                    LucideIcons.mail,
                    color: _loginRoyalBlue,
                    size: 20,
                  ),
                ),
                prefixIconConstraints: const BoxConstraints(
                  minWidth: 50,
                  minHeight: 24,
                ),
                contentPadding: const EdgeInsets.only(right: 20),
              ),
            ),
          ),
        ),
        _buildStepErrorFeedback(),
        const SizedBox(height: 24),
        _buildActionButton(
          label: _submitting
              ? 'Sending OTP…'
              : _resendCountdown > 0
              ? 'Wait ${_formatCooldown(_resendCountdown)}'
              : 'Send OTP',
          onPressed: (_submitting || _resendCountdown > 0)
              ? null
              : _submitStep1,
          busy: _submitting,
        ),
      ],
    );
  }

  // --- View: Step 2 Content (Modern 6-Cell OTP Input with Superior UX) ---
  Widget _buildStep2Content(
    Color titleColor,
    Color subtitleColor,
    Color inputBg,
    Color inputBorder,
    Color inputTextColor,
    Color placeholderColor,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Enter Verification Code',
                style: TextStyle(
                  color: titleColor,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            InkWell(
              onTap: (_submitting || _resending)
                  ? null
                  : () {
                      _countdownTimer?.cancel();
                      _otpController.clear();
                      setState(() {
                        _stepError = null;
                        _resendCountdown = 0;
                        _currentStep = 1;
                      });
                    },
              borderRadius: BorderRadius.circular(6),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                child: Text(
                  'Change',
                  style: TextStyle(
                    color: widget.isDark
                        ? const Color(0xFF6DA2F5)
                        : _loginRoyalBlue,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text.rich(
          TextSpan(
            text: 'We sent a 6-digit code to ',
            style: TextStyle(color: subtitleColor, fontSize: 13.5, height: 1.4),
            children: [
              TextSpan(
                text: _emailController.text.trim(),
                style: TextStyle(
                  color: widget.isDark ? Colors.white : _loginDarkBlueText,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),

        _SixDigitOtpInput(
          controller: _otpController,
          focusNode: _otpFocusNode,
          isDark: widget.isDark,
          hasError: _stepError != null,
          inputBg: inputBg,
          inputBorder: inputBorder,
          inputTextColor: inputTextColor,
          placeholderColor: placeholderColor,
          enabled: !_submitting,
          onChanged: () {
            if (_stepError != null) {
              setState(() => _stepError = null);
            } else {
              setState(() {});
            }
          },
          onCompleted: _submitStep2,
          onSubmitted: _submitStep2,
        ),

        _buildStepErrorFeedback(),

        const SizedBox(height: 12),

        _OtpResendCountdown(
          countdown: _resendCountdown,
          isDark: widget.isDark,
          subtitleColor: subtitleColor,
          sending: _resending,
          disabled: _submitting,
          onResend: () => unawaited(_resendResetOtp()),
        ),

        const SizedBox(height: 20),

        _buildActionButton(
          label: _submitting ? 'Verifying…' : 'Verify OTP',
          onPressed: _submitting ? null : _submitStep2,
          busy: _submitting,
        ),
      ],
    );
  }

  // --- View: Step 3 Content (New Password & Confirm Password in same window one by one) ---
  Widget _buildStep3Content(
    Color titleColor,
    Color subtitleColor,
    Color inputBg,
    Color inputBorder,
    Color inputTextColor,
    Color placeholderColor,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Create New Password',
          style: TextStyle(
            color: titleColor,
            fontSize: 20,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Choose a strong password and confirm it below.',
          style: TextStyle(color: subtitleColor, fontSize: 13.5, height: 1.4),
        ),
        const SizedBox(height: 20),

        // New Password Field
        Container(
          height: 56,
          decoration: BoxDecoration(
            color: inputBg,
            borderRadius: BorderRadius.circular(30),
            border: Border.all(
              color: _stepError != null ? _loginErrorColor : inputBorder,
              width: 1.2,
            ),
          ),
          child: Center(
            child: TextFormField(
              controller: _newPasswordController,
              textAlignVertical: TextAlignVertical.center,
              obscureText: !_newPasswordVisible,
              obscuringCharacter: '•',
              textInputAction: TextInputAction.next,
              cursorColor: _loginRoyalBlue,
              style: TextStyle(
                color: inputTextColor,
                fontSize: 15,
                fontWeight: FontWeight.w600,
                letterSpacing:
                    (_newPasswordVisible || _newPasswordController.text.isEmpty)
                    ? 0
                    : 2.5,
                height: 1.25,
              ),
              onChanged: (_) {
                if (_stepError != null) setState(() => _stepError = null);
              },
              decoration: InputDecoration(
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                disabledBorder: InputBorder.none,
                errorBorder: InputBorder.none,
                focusedErrorBorder: InputBorder.none,
                filled: false,
                fillColor: Colors.transparent,
                isDense: true,
                hintText: 'New Password (min. 8 characters)',
                hintStyle: TextStyle(
                  color: placeholderColor,
                  fontSize: 14.5,
                  letterSpacing: 0,
                  height: 1.25,
                ),
                prefixIcon: const Padding(
                  padding: EdgeInsets.only(left: 18, right: 12),
                  child: Icon(
                    LucideIcons.lock,
                    color: _loginRoyalBlue,
                    size: 20,
                  ),
                ),
                prefixIconConstraints: const BoxConstraints(
                  minWidth: 50,
                  minHeight: 24,
                ),
                suffixIconConstraints: const BoxConstraints(
                  minWidth: 44,
                  minHeight: 24,
                ),
                suffixIcon: Padding(
                  padding: const EdgeInsets.only(right: 14),
                  child: GestureDetector(
                    onTap: () => setState(
                      () => _newPasswordVisible = !_newPasswordVisible,
                    ),
                    behavior: HitTestBehavior.opaque,
                    child: Icon(
                      _newPasswordVisible
                          ? LucideIcons.eye
                          : LucideIcons.eyeOff,
                      color: placeholderColor,
                      size: 20,
                    ),
                  ),
                ),
                contentPadding: const EdgeInsets.only(right: 8),
              ),
            ),
          ),
        ),

        const SizedBox(height: 14),

        // Confirm Password Field (one by one in the same window)
        Container(
          height: 56,
          decoration: BoxDecoration(
            color: inputBg,
            borderRadius: BorderRadius.circular(30),
            border: Border.all(
              color: _stepError != null ? _loginErrorColor : inputBorder,
              width: 1.2,
            ),
          ),
          child: Center(
            child: TextFormField(
              controller: _confirmPasswordController,
              textAlignVertical: TextAlignVertical.center,
              obscureText: !_confirmPasswordVisible,
              obscuringCharacter: '•',
              textInputAction: TextInputAction.done,
              onFieldSubmitted: (_) => _submitStep3(),
              cursorColor: _loginRoyalBlue,
              style: TextStyle(
                color: inputTextColor,
                fontSize: 15,
                fontWeight: FontWeight.w600,
                letterSpacing:
                    (_confirmPasswordVisible ||
                        _confirmPasswordController.text.isEmpty)
                    ? 0
                    : 2.5,
                height: 1.25,
              ),
              onChanged: (_) {
                if (_stepError != null) setState(() => _stepError = null);
              },
              decoration: InputDecoration(
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                disabledBorder: InputBorder.none,
                errorBorder: InputBorder.none,
                focusedErrorBorder: InputBorder.none,
                filled: false,
                fillColor: Colors.transparent,
                isDense: true,
                hintText: 'Confirm New Password',
                hintStyle: TextStyle(
                  color: placeholderColor,
                  fontSize: 14.5,
                  letterSpacing: 0,
                  height: 1.25,
                ),
                prefixIcon: const Padding(
                  padding: EdgeInsets.only(left: 18, right: 12),
                  child: Icon(
                    LucideIcons.lock,
                    color: _loginRoyalBlue,
                    size: 20,
                  ),
                ),
                prefixIconConstraints: const BoxConstraints(
                  minWidth: 50,
                  minHeight: 24,
                ),
                suffixIconConstraints: const BoxConstraints(
                  minWidth: 44,
                  minHeight: 24,
                ),
                suffixIcon: Padding(
                  padding: const EdgeInsets.only(right: 14),
                  child: GestureDetector(
                    onTap: () => setState(
                      () => _confirmPasswordVisible = !_confirmPasswordVisible,
                    ),
                    behavior: HitTestBehavior.opaque,
                    child: Icon(
                      _confirmPasswordVisible
                          ? LucideIcons.eye
                          : LucideIcons.eyeOff,
                      color: placeholderColor,
                      size: 20,
                    ),
                  ),
                ),
                contentPadding: const EdgeInsets.only(right: 8),
              ),
            ),
          ),
        ),

        _buildStepErrorFeedback(),
        const SizedBox(height: 22),
        _buildActionButton(
          label: _submitting ? 'Resetting…' : 'Reset Password',
          onPressed: _submitting ? null : _submitStep3,
          icon: Icons.check_rounded,
          busy: _submitting,
        ),
      ],
    );
  }

  // --- View: Step 4 Content (Success Done) ---
  Widget _buildStep4Content(Color titleColor, Color subtitleColor) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 10),
        Center(
          child: Container(
            width: 82,
            height: 82,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: const Color(0xFFE8F5E9),
              border: Border.all(color: const Color(0xFF2E7D32), width: 2.2),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x332E7D32),
                  offset: Offset(0, 6),
                  blurRadius: 16,
                ),
              ],
            ),
            child: const Center(
              child: Icon(
                Icons.check_rounded,
                color: Color(0xFF2E7D32),
                size: 46,
              ),
            ),
          ),
        ),
        const SizedBox(height: 22),
        Text(
          'Password Reset Done!',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: titleColor,
            fontSize: 22,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Your password has been successfully updated. You can now use your new password to sign in.',
          textAlign: TextAlign.center,
          style: TextStyle(color: subtitleColor, fontSize: 13.5, height: 1.4),
        ),
        const SizedBox(height: 28),
        _buildActionButton(
          label: 'Back to Login',
          onPressed: _submitStep4,
          icon: Icons.login_rounded,
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final titleColor = widget.isDark ? Colors.white : _loginDarkBlueText;
    final subtitleColor = widget.isDark
        ? const Color(0xFF9EA3B0)
        : _loginMutedBlueText;
    final inputBg = widget.isDark
        ? const Color(0xFF191A20)
        : const Color(0xFFF4F8FD);
    final inputBorder = widget.isDark
        ? const Color(0x33FFFFFF)
        : _loginGoldBorder;
    final inputTextColor = widget.isDark ? Colors.white : _loginDarkBlueText;
    final placeholderColor = widget.isDark
        ? const Color(0xFF757885)
        : _loginPlaceholderText;

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Container(
        decoration: BoxDecoration(
          color: widget.isDark ? const Color(0xFF22232A) : Colors.white,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
          border: Border.all(
            color: widget.isDark
                ? const Color(0x33FFFFFF)
                : const Color(0x66ECC868),
            width: 1.2,
          ),
          boxShadow: const [
            BoxShadow(
              color: Color(0x40000000),
              offset: Offset(0, -6),
              blurRadius: 24,
            ),
          ],
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 14, 24, 30),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Top handle & close row
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const SizedBox(width: 32),
                    Container(
                      width: 42,
                      height: 4.5,
                      decoration: BoxDecoration(
                        color: widget.isDark
                            ? const Color(0xFF454854)
                            : const Color(0x80ECC868),
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: Icon(
                        LucideIcons.x,
                        color: widget.isDark
                            ? const Color(0xFF888F9F)
                            : _loginPlaceholderText,
                        size: 20,
                      ),
                      tooltip: 'Close',
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // Dynamic step content
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 250),
                  child: switch (_currentStep) {
                    1 => _buildStep1Content(
                      titleColor,
                      subtitleColor,
                      inputBg,
                      inputBorder,
                      inputTextColor,
                      placeholderColor,
                    ),
                    2 => _buildStep2Content(
                      titleColor,
                      subtitleColor,
                      inputBg,
                      inputBorder,
                      inputTextColor,
                      placeholderColor,
                    ),
                    3 => _buildStep3Content(
                      titleColor,
                      subtitleColor,
                      inputBg,
                      inputBorder,
                      inputTextColor,
                      placeholderColor,
                    ),
                    _ => _buildStep4Content(titleColor, subtitleColor),
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Bottom popup modal for Sign-Up email OTP verification
class _SignUpEmailVerificationModal extends StatefulWidget {
  const _SignUpEmailVerificationModal({
    required this.email,
    required this.isDark,
    required this.onVerified,
  });

  final String email;
  final bool isDark;
  final VoidCallback onVerified;

  @override
  State<_SignUpEmailVerificationModal> createState() =>
      _SignUpEmailVerificationModalState();
}

class _SignUpEmailVerificationModalState
    extends State<_SignUpEmailVerificationModal> {
  final TextEditingController _otpController = TextEditingController();
  final FocusNode _otpFocusNode = FocusNode();
  String? _error;
  int _countdown = 0;
  Timer? _timer;
  bool _sending = false;
  bool _verifying = false;
  bool _verifiedAndClosing = false;

  @override
  void initState() {
    super.initState();
    _sending = true;
    unawaited(_sendSignupOtp(fromInit: true));
    _otpFocusNode.addListener(() {
      if (mounted) setState(() {});
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _otpFocusNode.requestFocus();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _otpController.dispose();
    _otpFocusNode.dispose();
    super.dispose();
  }

  void _startTimer([int seconds = 60]) {
    _timer?.cancel();
    setState(() => _countdown = seconds.clamp(1, 3600));
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      if (_countdown > 1) {
        setState(() => _countdown--);
      } else {
        timer.cancel();
        setState(() => _countdown = 0);
      }
    });
  }

  int _retryAfterSeconds(AuthApiException error) {
    final data = error.data;
    final nested = data?['data'];
    final value =
        data?['retry_after'] ?? (nested is Map ? nested['retry_after'] : null);
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value) ?? 60;
    return 60;
  }

  Future<void> _sendSignupOtp({bool fromInit = false}) async {
    if (!fromInit) {
      if (_sending || _verifying || _verifiedAndClosing) return;
      setState(() {
        _sending = true;
        _otpController.clear();
        _error = null;
      });
      _otpFocusNode.requestFocus();
    }
    try {
      await AuthApi.instance.sendSignupOtp(widget.email);
      if (mounted) _startTimer();
    } on AuthApiException catch (error) {
      if (mounted) {
        setState(() => _error = error.message);
        if (error.statusCode == 429) {
          _startTimer(_retryAfterSeconds(error));
        }
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not send the verification code.');
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _verifyOtp() async {
    if (_verifying || _verifiedAndClosing) return;
    FocusScope.of(context).unfocus();
    final otp = _otpController.text.trim();
    if (otp.isEmpty) {
      setState(() => _error = 'Please enter the verification code.');
      return;
    }
    if (otp.length != 6 || !RegExp(r'^\d{6}$').hasMatch(otp)) {
      setState(
        () => _error = 'Please enter the complete 6-digit verification code.',
      );
      return;
    }
    setState(() {
      _verifying = true;
      _error = null;
    });
    try {
      await AuthApi.instance.verifySignupOtp(email: widget.email, otp: otp);
      if (!mounted) return;
      _verifiedAndClosing = true;
      widget.onVerified();
      Navigator.pop(context);
    } on AuthApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not verify the code.');
    } finally {
      if (mounted && !_verifiedAndClosing) {
        setState(() => _verifying = false);
      }
    }
  }

  Widget _buildActionButton() {
    return FilledButton(
      onPressed: (_verifying || _verifiedAndClosing) ? null : _verifyOtp,
      style: FilledButton.styleFrom(
        backgroundColor: Colors.transparent,
        disabledBackgroundColor: Colors.transparent,
        shadowColor: Colors.transparent,
        padding: EdgeInsets.zero,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
      ),
      child: Ink(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(30),
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF267DFF), Color(0xFF0B52C7)],
          ),
          border: Border.all(color: _loginGoldRim, width: 1.5),
          boxShadow: const [
            BoxShadow(
              color: Color(0x4D1E70E8),
              offset: Offset(0, 6),
              blurRadius: 14,
            ),
          ],
        ),
        child: SizedBox(
          height: 54,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Center(
                child: Text(
                  _verifying ? 'Verifying…' : 'Verify Email',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.3,
                  ),
                ),
              ),
              Positioned(
                right: 8,
                child: _verifying
                    ? const Padding(
                        padding: EdgeInsets.only(right: 6),
                        child: SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        ),
                      )
                    : Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white.withValues(alpha: 0.22),
                        ),
                        child: const Icon(
                          Icons.check_rounded,
                          color: Colors.white,
                          size: 20,
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final titleColor = widget.isDark ? Colors.white : _loginDarkBlueText;
    final subtitleColor = widget.isDark
        ? const Color(0xFF9EA3B0)
        : _loginMutedBlueText;
    final inputBg = widget.isDark
        ? const Color(0xFF191A20)
        : const Color(0xFFF4F8FD);
    final inputBorder = widget.isDark
        ? const Color(0x33FFFFFF)
        : _loginGoldBorder;
    final inputTextColor = widget.isDark ? Colors.white : _loginDarkBlueText;
    final placeholderColor = widget.isDark
        ? const Color(0xFF757885)
        : _loginPlaceholderText;

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Container(
        decoration: BoxDecoration(
          color: widget.isDark ? const Color(0xFF22232A) : Colors.white,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
          border: Border.all(
            color: widget.isDark
                ? const Color(0x33FFFFFF)
                : const Color(0x66ECC868),
            width: 1.2,
          ),
          boxShadow: const [
            BoxShadow(
              color: Color(0x40000000),
              offset: Offset(0, -6),
              blurRadius: 24,
            ),
          ],
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 14, 24, 30),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Top handle & close row
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const SizedBox(width: 32),
                    Container(
                      width: 42,
                      height: 4.5,
                      decoration: BoxDecoration(
                        color: widget.isDark
                            ? const Color(0xFF454854)
                            : const Color(0x80ECC868),
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: Icon(
                        LucideIcons.x,
                        color: widget.isDark
                            ? const Color(0xFF888F9F)
                            : _loginPlaceholderText,
                        size: 20,
                      ),
                      tooltip: 'Close',
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                Text(
                  'Verify Email Address',
                  style: TextStyle(
                    color: titleColor,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
                Text.rich(
                  TextSpan(
                    text: 'We sent a 6-digit verification code to\n',
                    style: TextStyle(
                      color: subtitleColor,
                      fontSize: 13.5,
                      height: 1.4,
                    ),
                    children: [
                      TextSpan(
                        text: widget.email,
                        style: TextStyle(
                          color: widget.isDark
                              ? Colors.white
                              : _loginDarkBlueText,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),

                _SixDigitOtpInput(
                  controller: _otpController,
                  focusNode: _otpFocusNode,
                  isDark: widget.isDark,
                  hasError: _error != null,
                  inputBg: inputBg,
                  inputBorder: inputBorder,
                  inputTextColor: inputTextColor,
                  placeholderColor: placeholderColor,
                  enabled: !_verifying && !_verifiedAndClosing,
                  onChanged: () {
                    if (_error != null) {
                      setState(() => _error = null);
                    } else {
                      setState(() {});
                    }
                  },
                  onCompleted: _verifyOtp,
                  onSubmitted: _verifyOtp,
                ),

                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(left: 4, top: 8, bottom: 2),
                    child: Row(
                      children: [
                        const Icon(
                          LucideIcons.alertCircle,
                          size: 14,
                          color: _loginErrorColor,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            _error!,
                            style: const TextStyle(
                              color: _loginErrorColor,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                const SizedBox(height: 12),

                _OtpResendCountdown(
                  countdown: _countdown,
                  isDark: widget.isDark,
                  subtitleColor: subtitleColor,
                  sending: _sending,
                  disabled: _verifying || _verifiedAndClosing,
                  onResend: () => unawaited(_sendSignupOtp()),
                ),

                const SizedBox(height: 20),

                _buildActionButton(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LoginOtpDialog extends StatefulWidget {
  const _LoginOtpDialog({required this.email});

  final String email;

  @override
  State<_LoginOtpDialog> createState() => _LoginOtpDialogState();
}

class _LoginOtpDialogState extends State<_LoginOtpDialog> {
  final TextEditingController _otpController = TextEditingController();
  String? _errorText;
  bool _resending = false;
  bool _submitted = false;
  int _resendCountdown = 0;
  Timer? _resendTimer;

  @override
  void initState() {
    super.initState();
    // The login attempt has already triggered the initial OTP delivery.
    // Prevent an immediate second request that commonly receives HTTP 429.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _startResendCooldown();
    });
  }

  @override
  void dispose() {
    _resendTimer?.cancel();
    _otpController.dispose();
    super.dispose();
  }

  void _startResendCooldown([int seconds = 60]) {
    _resendTimer?.cancel();
    setState(() => _resendCountdown = seconds.clamp(1, 3600).toInt());
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_resendCountdown > 1) {
        setState(() => _resendCountdown--);
      } else {
        timer.cancel();
        setState(() => _resendCountdown = 0);
      }
    });
  }

  int _retryAfterSeconds(AuthApiException error) {
    final root = error.data;
    final nested = root?['data'];
    final value =
        root?['retry_after'] ?? (nested is Map ? nested['retry_after'] : null);
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value) ?? 60;
    return 60;
  }

  void _submit() {
    if (_submitted) return;
    final code = _otpController.text.trim();
    if (code.isEmpty) {
      setState(() => _errorText = 'Please enter the verification code.');
      return;
    }
    if (!RegExp(r'^\d{4,8}$').hasMatch(code)) {
      setState(
        () => _errorText = 'Please enter a valid 4–8 digit verification code.',
      );
      return;
    }
    _submitted = true;
    Navigator.pop(context, code);
  }

  Future<void> _resendCode() async {
    if (_resending || _submitted || _resendCountdown > 0) return;
    setState(() => _resending = true);
    try {
      await AuthApi.instance.resendLoginOtp({'email': widget.email});
      if (mounted) {
        _startResendCooldown();
        showAppMessage('A new verification code was requested.');
      }
    } on AuthApiException catch (error) {
      if (mounted) {
        showAppMessage(error.message);
        if (error.statusCode == 429) {
          _startResendCooldown(_retryAfterSeconds(error));
        }
      }
    } catch (_) {
      if (mounted) {
        showAppMessage('Could not resend the verification code.');
      }
    } finally {
      if (mounted) setState(() => _resending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Verify your login'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'A verification code was sent to ${widget.email}. Please enter it below to continue.',
            style: const TextStyle(fontSize: 13),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _otpController,
            autofocus: true,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.done,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(8),
            ],
            onChanged: (_) {
              if (_errorText != null) setState(() => _errorText = null);
            },
            onSubmitted: (_) => _submit(),
            decoration: InputDecoration(
              labelText: 'Email verification code',
              hintText: 'Enter 6-digit code',
              errorText: _errorText,
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _resending || _resendCountdown > 0 ? null : _resendCode,
          child: Text(
            _resending
                ? 'Sending…'
                : _resendCountdown > 0
                ? 'Resend in ${_resendCountdown}s'
                : 'Resend code',
          ),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _submitted ? null : _submit,
          child: const Text('Verify'),
        ),
      ],
    );
  }
}

class _SixDigitOtpInput extends StatefulWidget {
  const _SixDigitOtpInput({
    required this.controller,
    required this.focusNode,
    required this.isDark,
    required this.hasError,
    required this.inputBg,
    required this.inputBorder,
    required this.inputTextColor,
    required this.placeholderColor,
    required this.enabled,
    required this.onChanged,
    required this.onCompleted,
    required this.onSubmitted,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final bool isDark;
  final bool hasError;
  final Color inputBg;
  final Color inputBorder;
  final Color inputTextColor;
  final Color placeholderColor;
  final bool enabled;
  final VoidCallback onChanged;
  final VoidCallback onCompleted;
  final VoidCallback onSubmitted;

  @override
  State<_SixDigitOtpInput> createState() => _SixDigitOtpInputState();
}

class _SixDigitOtpInputState extends State<_SixDigitOtpInput> {
  Future<void> _pasteFromClipboard() async {
    if (!widget.enabled) return;
    final data = await Clipboard.getData('text/plain');
    if (!mounted) return;
    final raw = data?.text;
    if (raw == null) return;
    final digits = raw.replaceAll(RegExp(r'\D'), '');
    if (digits.isEmpty) return;
    final code = digits.substring(0, math.min(6, digits.length));
    widget.controller.value = TextEditingValue(
      text: code,
      selection: TextSelection.collapsed(offset: code.length),
    );
    widget.onChanged();
    if (code.length == 6) {
      widget.onCompleted();
    }
  }

  @override
  Widget build(BuildContext context) {
    final actionTextColor = widget.isDark
        ? const Color(0xFF7E8B9F)
        : _loginMutedBlueText;

    return ListenableBuilder(
      listenable: Listenable.merge([widget.controller, widget.focusNode]),
      builder: (context, _) {
        final otpText = widget.controller.text;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: 62,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  IgnorePointer(
                    child: Row(
                      children: List.generate(6, (index) {
                        final hasChar = index < otpText.length;
                        final char = hasChar ? otpText[index] : '';
                        final isFocusedCell =
                            widget.focusNode.hasFocus &&
                            (index == otpText.length ||
                                (index == 5 && otpText.length == 6));

                        Color cellBorder;
                        double borderWidth;
                        List<BoxShadow> cellShadow;

                        if (widget.hasError) {
                          cellBorder = _loginErrorColor;
                          borderWidth = 1.5;
                          cellShadow = const [
                            BoxShadow(
                              color: Color(0x26E53935),
                              offset: Offset(0, 3),
                              blurRadius: 8,
                            ),
                          ];
                        } else if (isFocusedCell) {
                          cellBorder = _loginRoyalBlue;
                          borderWidth = 2.0;
                          cellShadow = [
                            BoxShadow(
                              color: _loginRoyalBlue.withValues(alpha: 0.28),
                              offset: const Offset(0, 4),
                              blurRadius: 10,
                            ),
                          ];
                        } else if (hasChar) {
                          cellBorder = widget.isDark
                              ? const Color(0xFF4C7FD8)
                              : _loginRoyalBlue.withValues(alpha: 0.65);
                          borderWidth = 1.5;
                          cellShadow = const [
                            BoxShadow(
                              color: Color(0x141E70E8),
                              offset: Offset(0, 2),
                              blurRadius: 6,
                            ),
                          ];
                        } else {
                          cellBorder = widget.inputBorder;
                          borderWidth = 1.2;
                          cellShadow = [];
                        }

                        return Expanded(
                          child: Container(
                            height: 60,
                            margin: EdgeInsets.only(
                              left: index == 0 ? 0 : 4,
                              right: index == 5 ? 0 : 4,
                            ),
                            decoration: BoxDecoration(
                              color: widget.inputBg,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: cellBorder,
                                width: borderWidth,
                              ),
                              boxShadow: cellShadow,
                            ),
                            child: Center(
                              child: hasChar
                                  ? Text(
                                      char,
                                      style: TextStyle(
                                        color: widget.inputTextColor,
                                        fontSize: 22,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    )
                                  : isFocusedCell
                                  ? Container(
                                      width: 2.2,
                                      height: 22,
                                      decoration: BoxDecoration(
                                        color: _loginRoyalBlue,
                                        borderRadius: BorderRadius.circular(1),
                                      ),
                                    )
                                  : Container(
                                      width: 8,
                                      height: 8,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: widget.placeholderColor
                                            .withValues(alpha: 0.35),
                                      ),
                                    ),
                            ),
                          ),
                        );
                      }),
                    ),
                  ),
                  // Placed on top so taps and long-press paste menus hit the TextField directly.
                  Positioned.fill(
                    child: Opacity(
                      opacity: 0.0,
                      child: TextField(
                        controller: widget.controller,
                        focusNode: widget.focusNode,
                        enabled: widget.enabled,
                        keyboardType: TextInputType.number,
                        textInputAction: TextInputAction.done,
                        autofocus: true,
                        decoration: const InputDecoration(
                          border: InputBorder.none,
                          contentPadding: EdgeInsets.symmetric(vertical: 18),
                        ),
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(6),
                        ],
                        onChanged: (val) {
                          widget.onChanged();
                          if (val.length == 6) {
                            widget.onCompleted();
                          }
                        },
                        onSubmitted: (_) => widget.onSubmitted(),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                InkWell(
                  onTap: widget.enabled ? _pasteFromClipboard : null,
                  borderRadius: BorderRadius.circular(8),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 4,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          LucideIcons.clipboardPaste,
                          size: 14,
                          color: actionTextColor,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'Paste code',
                          style: TextStyle(
                            color: actionTextColor,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (otpText.isNotEmpty)
                  InkWell(
                    onTap: widget.enabled
                        ? () {
                            widget.controller.clear();
                            widget.onChanged();
                            widget.focusNode.requestFocus();
                          }
                        : null,
                    borderRadius: BorderRadius.circular(8),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 4,
                      ),
                      child: Text(
                        'Clear',
                        style: TextStyle(
                          color: actionTextColor,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        );
      },
    );
  }
}

class _OtpResendCountdown extends StatelessWidget {
  const _OtpResendCountdown({
    required this.countdown,
    required this.isDark,
    required this.subtitleColor,
    required this.sending,
    required this.disabled,
    required this.onResend,
  });

  final int countdown;
  final bool isDark;
  final Color subtitleColor;
  final bool sending;
  final bool disabled;
  final VoidCallback onResend;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: countdown > 0
          ? Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
              decoration: BoxDecoration(
                color: isDark
                    ? const Color(0xFF1E2028)
                    : const Color(0xFFF0F5FD),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: isDark
                      ? const Color(0x22FFFFFF)
                      : const Color(0x331E70E8),
                  width: 1,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(LucideIcons.clock, size: 14, color: subtitleColor),
                  const SizedBox(width: 6),
                  Text(
                    'Resend code in 00:${countdown.toString().padLeft(2, '0')}',
                    style: TextStyle(
                      color: subtitleColor,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            )
          : TextButton.icon(
              onPressed: (sending || disabled) ? null : onResend,
              icon: const Icon(
                LucideIcons.rotateCcw,
                size: 14,
                color: _loginRoyalBlue,
              ),
              label: Text(
                sending ? 'Sending code…' : 'Resend OTP Code',
                style: const TextStyle(
                  color: _loginRoyalBlue,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
    );
  }
}

/// Standalone entry point for the account registration form.
class _SlideToSubmitButton extends StatefulWidget {
  const _SlideToSubmitButton({
    required this.label,
    required this.onSubmit,
    required this.isDark,
    required this.busy,
  });

  final String label;
  final Future<void> Function()? onSubmit;
  final bool isDark;
  final bool busy;

  @override
  State<_SlideToSubmitButton> createState() => _SlideToSubmitButtonState();
}

class _SlideToSubmitButtonState extends State<_SlideToSubmitButton> {
  double _progress = 0;
  bool _submitted = false;

  void _updateDrag(double delta, double trackWidth) {
    if (widget.onSubmit == null || widget.busy || _submitted) return;
    final thumbSize = 44.0;
    final travel = math.max(1.0, trackWidth - thumbSize - 12.0);
    setState(() {
      _progress = (_progress + delta / travel).clamp(0.0, 1.0).toDouble();
    });
    if (_progress >= 0.95) {
      setState(() {
        _progress = 1;
        _submitted = true;
      });
      AppHaptics.mediumImpact();
      final attempt = widget.onSubmit?.call();
      attempt?.whenComplete(() {
        if (!mounted) return;
        setState(() {
          _progress = 0;
          _submitted = false;
        });
      });
    }
  }

  void _reset() {
    if (_submitted || widget.busy) return;
    setState(() => _progress = 0);
  }

  @override
  void didUpdateWidget(covariant _SlideToSubmitButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.onSubmit == null) {
      _progress = 0;
      _submitted = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onSubmit != null && !widget.busy;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final thumbSize = 44.0;
        final left = 6.0 + (width - thumbSize - 12.0) * _progress;
        return Semantics(
          button: true,
          enabled: enabled,
          label: widget.label,
          hint: 'Slide right to submit. You can also use the Login button below.',
          onTap: enabled ? () => widget.onSubmit?.call() : null,
          child: GestureDetector(
          onHorizontalDragStart: enabled
              ? (_) {
                  if (_submitted) {
                    setState(() {
                      _progress = 0;
                      _submitted = false;
                    });
                  }
                }
              : null,
          onHorizontalDragUpdate: enabled
              ? (details) => _updateDrag(details.delta.dx, width)
              : null,
          onHorizontalDragEnd: (_) => _reset(),
          onHorizontalDragCancel: _reset,
          child: Container(
            height: 58,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(30),
              gradient: widget.isDark
                  ? const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0xFF353740), Color(0xFF24252C)],
                    )
                  : const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0xFF267DFF), Color(0xFF0B52C7)],
                    ),
              border: Border.all(
                color: widget.isDark ? const Color(0x44FFFFFF) : _loginGoldRim,
                width: 1.5,
              ),
              boxShadow: [
                BoxShadow(
                  color: widget.isDark
                      ? const Color(0x40000000)
                      : const Color(0x261E70E8),
                  offset: const Offset(0, 4),
                  blurRadius: 9,
                ),
              ],
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                Positioned.fill(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(28),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: FractionallySizedBox(
                        widthFactor: _progress,
                        child: Container(
                          decoration: BoxDecoration(
                            color: const Color(0xFFD4AF37)
                                .withValues(alpha: 0.32),
                            borderRadius: BorderRadius.circular(28),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Center(
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 120),
                    opacity: _progress > 0.12 ? 0.55 : 1,
                    child: Text(
                      widget.busy ? 'Signing in…' : widget.label,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.2,
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: left,
                  child: Container(
                    width: thumbSize,
                    height: thumbSize,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.white,
                      border: Border.all(
                        color: const Color(0xFFE6C65A),
                        width: 2,
                      ),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x33D4AF37),
                          blurRadius: 6,
                          offset: Offset(0, 1),
                        ),
                      ],
                    ),
                    child: widget.busy
                        ? const Padding(
                            padding: EdgeInsets.all(11),
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Color(0xFF1E70E8),
                            ),
                          )
                        : Icon(
                            Icons.arrow_forward_rounded,
                            color: Color(0xFF1E70E8),
                            size: 22,
                          ),
                  ),
                ),
              ],
            ),
          ),
          ),
        );
      },
    );
  }
}

class RegisterPage extends StatelessWidget {
  const RegisterPage({super.key});

  @override
  Widget build(BuildContext context) => const LoginPage(initialSignUp: true);
}

// GeeTest v4 is shown inside the signup bottom sheet. The WebView only
// collects the public validation payload; the backend verifies it using the
// private GeeTest key before creating the account.
class _SignupCaptchaBottomSheet extends StatefulWidget {
  const _SignupCaptchaBottomSheet({required this.captchaId});

  final String captchaId;

  @override
  State<_SignupCaptchaBottomSheet> createState() =>
      _SignupCaptchaBottomSheetState();
}

class _SignupCaptchaBottomSheetState extends State<_SignupCaptchaBottomSheet> {
  late final WebViewController _controller;
  bool _loading = true;
  bool _ready = false;
  String? _error;
  Timer? _loadTimeout;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.transparent)
      ..addJavaScriptChannel(
        'SignupCaptchaBridge',
        onMessageReceived: _onCaptchaMessage,
      )
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (_) async {
            // Keep provider/proxy infrastructure details out of the app UI.
            // Some upstream failures arrive as a successful HTML page, so
            // inspect the rendered text and replace those pages with our
            // native, user-friendly retry state.
            try {
              final pageText = (await _controller.runJavaScriptReturningResult(
                'document.body ? document.body.innerText : ""',
              )).toString().toLowerCase();
              const infrastructurePhrases = [
                'cloudflare',
                'origin web server',
                'invalid or incomplete response',
                'error 520',
                'error 521',
                'error 522',
                'error 523',
                'error 524',
                'web server is down',
              ];
              if (infrastructurePhrases.any(pageText.contains)) {
                _setError('Temporarily unavailable. Please try again.');
              }
            } catch (_) {
              // The CAPTCHA bridge remains responsible for readiness/errors.
            }
          },
          onWebResourceError: (error) {
            if (!mounted || error.isForMainFrame == false) return;
            _setError(
              'Unable to load verification. Please check your connection and try again.',
            );
          },
        ),
      );
    unawaited(_loadCaptcha());
  }

  Future<void> _loadCaptcha() async {
    _loadTimeout?.cancel();
    if (mounted) {
      setState(() {
        _loading = true;
        _ready = false;
        _error = null;
      });
    }
    _loadTimeout = Timer(const Duration(seconds: 25), () {
      if (mounted && _loading) {
        _setError('Verification is taking too long. Please reload.');
      }
    });

    final captchaIdJson = jsonEncode(widget.captchaId);
    final html =
        '''
<!DOCTYPE html>
<html>
<head>
<meta name="viewport" content="width=device-width, initial-scale=1.0, maximum-scale=1.0, user-scalable=no">
<style>
*{box-sizing:border-box}
html,body{margin:0;padding:0;width:100%;background:transparent;font-family:-apple-system,BlinkMacSystemFont,"Segoe UI",Arial,sans-serif;color:#0D1B3E}
body{min-height:180px;display:flex;align-items:center;justify-content:center;overflow:hidden}
#captcha-root{
  width:100%;
  display:flex;
  justify-content:center;
}
/* Let GeeTest manage its own scaling so drag coordinates stay aligned. */
#captcha-root iframe{max-width:100%!important}
#status{font-size:13px;line-height:1.45;color:#60738E;text-align:center;padding:16px}
</style>
<script src="https://static.geetest.com/v4/gt4.js"></script>
</head>
<body>
<div style="width:100%">
<div id="status">Preparing secure verification…</div>
<div id="captcha-root"></div>
</div>
<script>
(function(){
  function message(data){ SignupCaptchaBridge.postMessage(JSON.stringify(data)); }
  if(typeof initGeetest4 !== 'function'){
    message({type:'error',message:'CAPTCHA service could not be reached.'}); return;
  }
  initGeetest4({
    captchaId:$captchaIdJson,
    product:'float',
    language:'eng',
    protocol:'https://',
    // Use GeeTest's native scaling, not CSS transform, to preserve touch
    // coordinates while dragging the puzzle.
    rem:1.15,
    nextWidth:'320px',
    timeout:20000
  },function(captcha){
    captcha.onReady(function(){
      document.getElementById('status').style.display='none';
      message({type:'ready'});
    }).onSuccess(function(){
      var result=captcha.getValidate();
      if(result){
        message({type:'success',payload:result});
      }else{
        message({type:'error',message:'Verification did not return a result. Please try again.'});
      }
    }).onError(function(){
      message({type:'error',message:'Verification failed to load. Please retry.'});
    });
    captcha.appendTo('#captcha-root');
  });
})();
</script>
</body>
</html>
''';
    try {
      await _controller.loadHtmlString(
        html,
        // Use the actual production API origin, not a placeholder host.
        baseUrl: 'https://client.vtindex.com/',
      );
    } catch (_) {
      _setError('Unable to open verification. Please reload.');
    }
  }

  void _setError(String message) {
    _loadTimeout?.cancel();
    if (!mounted) return;
    setState(() {
      _loading = false;
      _ready = false;
      _error = message;
    });
  }

  void _onCaptchaMessage(JavaScriptMessage message) {
    try {
      final decoded = jsonDecode(message.message);
      if (decoded is! Map || !mounted) return;
      final type = decoded['type'];
      if (type == 'ready') {
        _loadTimeout?.cancel();
        setState(() {
          _loading = false;
          _ready = true;
          _error = null;
        });
      } else if (type == 'success' && decoded['payload'] is Map) {
        final payload = Map<String, dynamic>.from(decoded['payload'] as Map);
        const requiredKeys = [
          'lot_number',
          'captcha_output',
          'pass_token',
          'gen_time',
        ];
        if (!requiredKeys.every(
          (key) =>
              payload[key] != null && payload[key].toString().trim().isNotEmpty,
        )) {
          _setError('Verification data was incomplete. Reload and try again.');
          return;
        }
        _loadTimeout?.cancel();
        Navigator.of(context).pop(payload);
      } else if (type == 'error') {
        _setError(
          (decoded['message'] ?? 'Verification failed. Please retry.')
              .toString(),
        );
      }
    } catch (_) {
      _setError('Could not read the verification result. Please retry.');
    }
  }

  @override
  void dispose() {
    _loadTimeout?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return SafeArea(
      top: false,
      bottom: false,
      child: Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        // Avoid adding system-bottom and view-inset padding twice.
        padding: EdgeInsets.fromLTRB(20, 10, 20, 12 + bottomInset),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  const Spacer(),
                  Container(
                    width: 38,
                    height: 4,
                    decoration: BoxDecoration(
                      color: const Color(0xFFE7DDAF),
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded, size: 21),
                    color: _loginMutedBlueText,
                    tooltip: 'Close verification',
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Container(
                width: 54,
                height: 54,
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF9E8),
                  borderRadius: BorderRadius.circular(17),
                  border: Border.all(color: _loginGoldBorder),
                ),
                child: const Icon(
                  LucideIcons.shieldCheck,
                  size: 30,
                  color: _loginGoldRim,
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'Verify you’re human',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: _loginDarkBlueText,
                  fontSize: 21,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.35,
                ),
              ),
              const SizedBox(height: 7),
              const Text(
                'Complete this quick security check to continue creating your account.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: _loginMutedBlueText,
                  fontSize: 13,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 18),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFF7F9FC),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: const Color(0xFFE4EAF2)),
                ),
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  child: _error != null
                      ? Column(
                          key: const ValueKey('captcha-error'),
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              LucideIcons.refreshCw,
                              size: 28,
                              color: _loginRoyalBlue,
                            ),
                            const SizedBox(height: 10),
                            Text(
                              _error!,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: _loginErrorColor,
                                fontSize: 12.5,
                                height: 1.4,
                              ),
                            ),
                            const SizedBox(height: 8),
                            TextButton.icon(
                              onPressed: () => unawaited(_loadCaptcha()),
                              icon: const Icon(LucideIcons.rotateCw, size: 16),
                              label: const Text('Reload challenge'),
                              style: TextButton.styleFrom(
                                foregroundColor: _loginRoyalBlue,
                              ),
                            ),
                          ],
                        )
                      : SizedBox(
                          key: const ValueKey('captcha-challenge'),
                          height: 260,
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              WebViewWidget(controller: _controller),
                              if (_loading)
                                Container(
                                  color: const Color(0xFFF7F9FC),
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      const SizedBox(
                                        width: 30,
                                        height: 30,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 3,
                                          color: _loginRoyalBlue,
                                        ),
                                      ),
                                      const SizedBox(height: 12),
                                      Text(
                                        'Loading secure challenge…',
                                        style: TextStyle(
                                          color: _loginMutedBlueText,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    _ready ? LucideIcons.checkCircle2 : LucideIcons.lockKeyhole,
                    size: 14,
                    color: _ready
                        ? const Color(0xFF248653)
                        : _loginMutedBlueText,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    _ready
                        ? 'Secure verification ready'
                        : 'Protected signup verification',
                    style: TextStyle(
                      color: _ready
                          ? const Color(0xFF248653)
                          : _loginMutedBlueText,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: () => Navigator.of(context).pop(),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _loginDarkBlueText,
                    side: const BorderSide(color: _loginGoldBorder),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  child: const Text(
                    'Cancel',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
