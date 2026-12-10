import 'dart:async';
import 'dart:io';

import '../app_notifications.dart';
import '../biometric_sign_in.dart';
import '../services/auth_api.dart';

import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_flutter/lucide_flutter.dart';

import '../services/profile_image_storage.dart';

const _profileNavy = Color(0xFF10264A);
const _profileBlue = Color(0xFF0B2B60);
const _profileGold = Color(0xFFF4C84A);
const _profileGreen = Color(0xFF174A8B);
const _profileBlueDark = Color(0xFF0B2B60);
const _profileShadow = [
  BoxShadow(color: Color(0x0D10264A), blurRadius: 16, offset: Offset(0, 5)),
];
const _profileSheetShadow = [
  BoxShadow(color: Color(0x1A10264A), blurRadius: 24, offset: Offset(0, -5)),
];

class _ProfileColors {
  const _ProfileColors({
    required this.isDark,
    required this.text,
    required this.muted,
    required this.card,
    required this.border,
    required this.subCard,
    required this.subBorder,
    required this.blueLight,
    required this.blueBorder,
    required this.greenLight,
    required this.greenBorder,
    required this.goldLight,
    required this.goldBorder,
    required this.navy,
    required this.accentBlue,
    required this.iconBlue,
    required this.successText,
  });

  final bool isDark;
  final Color text;
  final Color muted;
  final Color card;
  final Color border;
  final Color subCard;
  final Color subBorder;
  final Color blueLight;
  final Color blueBorder;
  final Color greenLight;
  final Color greenBorder;
  final Color goldLight;
  final Color goldBorder;
  final Color navy;
  final Color accentBlue;
  final Color iconBlue;
  final Color successText;

  factory _ProfileColors.of(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return _ProfileColors(
      isDark: isDark,
      text: isDark ? const Color(0xFFF2F5FA) : const Color(0xFF10264A),
      muted: isDark ? const Color(0xFF94A3B8) : const Color(0xFF62738E),
      card: isDark ? const Color(0xFF17243A) : Colors.white,
      border: isDark ? const Color(0xFF2A3A53) : const Color(0xFFDCE5F1),
      subCard: isDark ? const Color(0xFF132238) : const Color(0xFFF8FAFC),
      subBorder: isDark ? const Color(0xFF2A3A53) : const Color(0xFFEAF1FA),
      blueLight: isDark ? const Color(0xFF1E2E48) : const Color(0xFFEAF2FC),
      blueBorder: isDark ? const Color(0xFF2A3A53) : const Color(0xFFD3E2F8),
      greenLight: isDark ? const Color(0xFF132D28) : const Color(0xFFEAF7EF),
      greenBorder: isDark ? const Color(0xFF1B4D3E) : const Color(0xFFCBE9D4),
      goldLight: isDark ? const Color(0xFF2D2619) : const Color(0xFFFFF7E3),
      goldBorder: isDark ? const Color(0xFF4A3E20) : const Color(0xFFF0DFAF),
      navy: isDark ? const Color(0xFF071B39) : const Color(0xFF0B2B60),
      accentBlue: isDark ? const Color(0xFF3B6FA8) : _profileBlue,
      iconBlue: isDark ? const Color(0xFF60A5FA) : _profileBlue,
      successText: isDark ? const Color(0xFF34D399) : _profileGreen,
    );
  }
}

typedef ProfileImagePickerCallback =
    Future<({String path, String? mimeType})?> Function({
      required ImageSource source,
      required bool isBanner,
    });

class BrokerProfilePage extends StatefulWidget {
  const BrokerProfilePage({
    super.key,
    required this.onBack,
    required this.onSelectPage,
    this.initialTabIndex = 0,
    this.pickVerificationFile,
    this.pickProfileImage,
    this.biometricSignIn,
  });

  final VoidCallback onBack;
  final ValueChanged<String> onSelectPage;
  final int initialTabIndex;
  final Future<String?> Function(String documentType)? pickVerificationFile;
  final ProfileImagePickerCallback? pickProfileImage;
  final BiometricSignIn? biometricSignIn;

  @override
  State<BrokerProfilePage> createState() => _BrokerProfilePageState();
}

class _BrokerProfilePageState extends State<BrokerProfilePage> {
  int _selectedTabIndex =
      0; // Overview, Personal Details, Verification, Payment Methods

  // Values below are populated from the authenticated Django profile endpoint.
  String _name = '—';
  String _email = '—';
  String _phone = '';
  String _location = '';
  String _dob = '';
  String _address = '';
  String _city = '';
  String _state = '';
  String _country = '';
  String _zipCode = '';

  Color _avatarBg = const Color(0xFF0B2B60);
  String _bannerTheme = 'Cosmic Landscape';
  String? _profileImagePath;
  String? _bannerImagePath;
  final ImagePicker _imagePicker = ImagePicker();
  bool _isLoadingOverview = false;
  bool _isLoadingProfile = false;
  bool _isLoadingDocuments = false;
  bool _isLoadingPayments = false;
  bool _hasLoadedOverview = false;
  bool _hasLoadedProfile = false;
  bool _hasLoadedDocuments = false;
  bool _hasLoadedPayments = false;
  Future<void>? _overviewLoadFuture;
  Future<void>? _profileLoadFuture;
  Future<void>? _documentsLoadFuture;
  Future<void>? _paymentsLoadFuture;
  bool _isUploading = false;

  String _bankName = '—';
  String _bankAccountNumber = '—';
  String _bankIfscCode = '—';
  String _bankBranch = '—';
  String _bankStatus = 'Not submitted';

  String _cryptoWalletAddress = '—';
  String _cryptoCurrency = '—';
  String _cryptoStatus = 'Not submitted';
  String _identityDocumentStatus = 'Not submitted';
  String _residenceDocumentStatus = 'Not submitted';
  String _identityDocumentReason = '';
  String _residenceDocumentReason = '';
  bool _hasIdentityDocument = false;
  bool _hasResidenceDocument = false;

  bool get _isDark => Theme.of(context).brightness == Brightness.dark;
  _ProfileColors get _c => _ProfileColors.of(context);

  void _tapWithHaptic(VoidCallback action) {
    unawaited(AppHaptics.selectionClick());
    action();
  }

  @override
  void initState() {
    super.initState();
    _selectedTabIndex = widget.initialTabIndex.clamp(0, 3).toInt();
    unawaited(_loadDataForTab(_selectedTabIndex));
  }

  bool get _isActiveTabLoading {
    switch (_selectedTabIndex) {
      case 0:
        return _isLoadingOverview && !_hasLoadedOverview;
      case 1:
        return _isLoadingProfile && !_hasLoadedProfile;
      case 2:
        return _isLoadingDocuments && !_hasLoadedDocuments;
      case 3:
        return _isLoadingPayments && !_hasLoadedPayments;
      default:
        return false;
    }
  }

  void _selectTab(int index, {bool forceRefresh = false}) {
    final target = index.clamp(0, 3).toInt();
    setState(() => _selectedTabIndex = target);
    unawaited(_loadDataForTab(target, forceRefresh: forceRefresh));
  }

  Future<void> _loadDataForTab(
    int tabIndex, {
    bool forceRefresh = false,
  }) async {
    switch (tabIndex) {
      case 0:
        await _ensureOverviewLoaded(forceRefresh: forceRefresh);
        break;
      case 1:
        await _ensureProfileLoaded(forceRefresh: forceRefresh);
        break;
      case 2:
        await _ensureDocumentsLoaded(forceRefresh: forceRefresh);
        break;
      case 3:
        await _ensurePaymentsLoaded(forceRefresh: forceRefresh);
        break;
    }
  }

  Map<String, dynamic> _profileMap(Map<String, dynamic> response) {
    dynamic value = response;
    for (var depth = 0; depth < 4 && value is Map; depth++) {
      final map = value.cast<String, dynamic>();
      if (map['user'] is Map) {
        return (map['user'] as Map).cast<String, dynamic>();
      }
      if (map['profile'] is Map) {
        return (map['profile'] as Map).cast<String, dynamic>();
      }
      if (map['data'] is Map) {
        value = map['data'];
        continue;
      }
      return map;
    }
    return <String, dynamic>{};
  }

  String _stringValue(dynamic value, {String fallback = ''}) {
    if (value == null) return fallback;
    final text = value.toString().trim();
    return text.isEmpty ? fallback : text;
  }

  String _formatDateForForm(dynamic value) {
    final raw = _stringValue(value);
    if (raw.isEmpty) return '';
    final parsed = DateTime.tryParse(raw);
    if (parsed == null) return raw;
    return '${parsed.day.toString().padLeft(2, '0')}-'
        '${parsed.month.toString().padLeft(2, '0')}-${parsed.year}';
  }

  Future<void> _loadProfileDocuments() async {
    final response = await AuthApi.instance.getProfileDocuments();
    dynamic rows =
        response['data'] ?? response['documents'] ?? response['results'];
    if (rows is Map) {
      rows = rows['documents'] ?? rows['results'] ?? rows['data'];
    }
    final documents = rows is List
        ? rows
              .whereType<Map>()
              .map((item) => item.cast<String, dynamic>())
              .toList()
        : <Map<String, dynamic>>[];
    Map<String, dynamic> findDocument(String type) {
      for (final document in documents) {
        if (_stringValue(document['document_type']) == type) return document;
      }
      return <String, dynamic>{};
    }

    final identity = findDocument('identity');
    final residence = findDocument('residence');
    if (!mounted) return;
    setState(() {
      _identityDocumentStatus = _statusLabel(
        identity['status'] ?? identity['verification_status'],
      );
      _residenceDocumentStatus = _statusLabel(
        residence['status'] ?? residence['verification_status'],
      );
      _identityDocumentReason = _stringValue(
        identity['verification_reason'] ?? identity['human_readable_reason'],
      );
      _residenceDocumentReason = _stringValue(
        residence['verification_reason'] ?? residence['human_readable_reason'],
      );
      _hasIdentityDocument = _stringValue(identity['document']).isNotEmpty;
      _hasResidenceDocument = _stringValue(residence['document']).isNotEmpty;
      _hasLoadedDocuments = true;
    });
  }

  Future<String?> _pickVerificationDocumentPath(String documentType) async {
    final customPicker = widget.pickVerificationFile;
    if (customPicker != null) {
      return customPicker(documentType);
    }
    // file_picker v12+ exposes static methods and returns a single
    // PlatformFile from pickFile().
    final picked = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: const ['pdf', 'jpg', 'jpeg', 'png', 'webp'],
    );
    return picked?.path;
  }

  Future<void> _showVerificationDocumentsSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => _VerificationDocumentsModal(
        identityStatus: _identityDocumentStatus,
        residenceStatus: _residenceDocumentStatus,
        identityReason: _identityDocumentReason,
        residenceReason: _residenceDocumentReason,
        hasIdentityDocument: _hasIdentityDocument,
        hasResidenceDocument: _hasResidenceDocument,
        onPickFile: _pickVerificationDocumentPath,
        onSave: ({String? identityPath, String? residencePath}) async {
          if (identityPath != null && identityPath.isNotEmpty) {
            await AuthApi.instance.uploadVerificationDocument(
              documentType: 'identity',
              filePath: identityPath,
            );
          }
          if (residencePath != null && residencePath.isNotEmpty) {
            await AuthApi.instance.uploadVerificationDocument(
              documentType: 'residence',
              filePath: residencePath,
            );
          }
          if (!mounted) return;
          await _loadProfileDocuments();
          if (!mounted) return;
          _showSnack(
            'Verification documents updated successfully.',
            type: AppFeedbackType.success,
          );
        },
      ),
    );
  }

  Future<void> _showEditVerificationSheet({
    required String documentType,
  }) async {
    final isIdentity = documentType == 'identity';
    final currentStatus = isIdentity
        ? _identityDocumentStatus
        : _residenceDocumentStatus;
    final currentReason = isIdentity
        ? _identityDocumentReason
        : _residenceDocumentReason;
    final hasExisting = isIdentity
        ? _hasIdentityDocument
        : _hasResidenceDocument;

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => _EditVerificationDocumentModal(
        documentType: documentType,
        currentStatus: currentStatus,
        currentReason: currentReason,
        hasExistingDocument: hasExisting,
        biometricSignIn: widget.biometricSignIn,
        onPickFile: () => _pickVerificationDocumentPath(documentType),
        onSave: (filePath) async {
          await AuthApi.instance.uploadVerificationDocument(
            documentType: documentType,
            filePath: filePath,
          );
          if (!mounted) return;
          await _loadProfileDocuments();
          if (!mounted) return;
          final updatedStatus = isIdentity
              ? _identityDocumentStatus
              : _residenceDocumentStatus;
          _showSnack(
            'Document saved. Current status: $updatedStatus.',
            type: AppFeedbackType.success,
          );
        },
      ),
    );
  }

  String _statusLabel(dynamic value) {
    final raw = _stringValue(
      value,
      fallback: 'not submitted',
    ).replaceAll('_', ' ').replaceAll('-', ' ');
    return raw
        .split(' ')
        .where((part) => part.isNotEmpty)
        .map((part) => part[0].toUpperCase() + part.substring(1).toLowerCase())
        .join(' ');
  }

  Future<String?> _cacheRemoteImage(Uint8List bytes, String fileName) async {
    if (bytes.isEmpty) return null;
    final imageDirectory = await getProfileImagesDirectory();
    final file = File('${imageDirectory.path}/$fileName');
    await FileImage(file).evict();
    await file.writeAsBytes(bytes, flush: true);
    return file.path;
  }

  Future<void> _ensureOverviewLoaded({bool forceRefresh = false}) {
    if (!forceRefresh && _hasLoadedOverview) return Future<void>.value();
    final existing = _overviewLoadFuture;
    if (existing != null) return existing;
    final future = _fetchOverviewFromApi(
      showSkeleton: !_hasLoadedOverview || forceRefresh,
    );
    _overviewLoadFuture = future;
    return future.whenComplete(() {
      if (identical(_overviewLoadFuture, future)) {
        _overviewLoadFuture = null;
      }
    });
  }

  Future<void> _ensureProfileLoaded({bool forceRefresh = false}) {
    if (!forceRefresh && _hasLoadedProfile) return Future<void>.value();
    final existing = _profileLoadFuture;
    if (existing != null) return existing;
    final future = _fetchProfileFromApi(
      showSkeleton: !_hasLoadedProfile || forceRefresh,
    );
    _profileLoadFuture = future;
    return future.whenComplete(() {
      if (identical(_profileLoadFuture, future)) {
        _profileLoadFuture = null;
      }
    });
  }

  Future<void> _ensureDocumentsLoaded({bool forceRefresh = false}) {
    if (!forceRefresh && _hasLoadedDocuments) return Future<void>.value();
    final existing = _documentsLoadFuture;
    if (existing != null) return existing;
    final future = _fetchDocumentsFromApi(
      showSkeleton: !_hasLoadedDocuments || forceRefresh,
    );
    _documentsLoadFuture = future;
    return future.whenComplete(() {
      if (identical(_documentsLoadFuture, future)) {
        _documentsLoadFuture = null;
      }
    });
  }

  Future<void> _ensurePaymentsLoaded({bool forceRefresh = false}) {
    if (!forceRefresh && _hasLoadedPayments) return Future<void>.value();
    final existing = _paymentsLoadFuture;
    if (existing != null) return existing;
    final future = _fetchPaymentsFromApi(
      showSkeleton: !_hasLoadedPayments || forceRefresh,
    );
    _paymentsLoadFuture = future;
    return future.whenComplete(() {
      if (identical(_paymentsLoadFuture, future)) {
        _paymentsLoadFuture = null;
      }
    });
  }

  Future<void> _fetchOverviewFromApi({required bool showSkeleton}) async {
    if (showSkeleton && mounted) {
      setState(() => _isLoadingOverview = true);
    }
    try {
      final response = await AuthApi.instance.getProfileOverview();
      final payload =
          response['data'] is Map
              ? (response['data'] as Map).cast<String, dynamic>()
              : response;
      final profile =
          payload['profile'] is Map
              ? (payload['profile'] as Map).cast<String, dynamic>()
              : const <String, dynamic>{};
      final statuses =
          payload['statuses'] is Map
              ? (payload['statuses'] as Map).cast<String, dynamic>()
              : const <String, dynamic>{};

      await _applyHeaderPayload(profile);
      if (!mounted) return;
      setState(() {
        _identityDocumentStatus = _statusLabel(
          statuses['identity'] ?? payload['identity_status'],
        );
        _residenceDocumentStatus = _statusLabel(
          statuses['address'] ?? payload['address_status'],
        );
        _bankStatus = _statusLabel(statuses['bank'] ?? payload['bank_status']);
        _cryptoStatus = _statusLabel(
          statuses['crypto'] ?? payload['crypto_status'],
        );
        _hasLoadedOverview = true;
      });
    } catch (error) {
      debugPrint('Profile overview API load failed: $error');
      if (mounted) {
        _showSnack(
          'Unable to load your profile overview. Please try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _isLoadingOverview = false);
    }
  }

  Future<void> _applyHeaderPayload(Map<String, dynamic> profile) async {
    String? remoteAvatarPath;
    String? remoteBannerPath;
    await Future.wait<void>([
      if (_profileImagePath == null &&
          _stringValue(profile['profile_pic']).isNotEmpty)
        () async {
          try {
            final bytes = await AuthApi.instance.getProfileImageBytes();
            remoteAvatarPath = await _cacheRemoteImage(
              bytes,
              'profile_avatar_remote.webp',
            );
          } catch (error) {
            debugPrint('Profile image fetch skipped: $error');
          }
        }(),
      if (_bannerImagePath == null)
        () async {
          try {
            final bytes = await AuthApi.instance.getProfileBannerBytes();
            remoteBannerPath = await _cacheRemoteImage(
              bytes,
              'profile_banner_remote.webp',
            );
          } catch (error) {
            // A missing banner is normal for a new profile.
            debugPrint('Profile banner not available: $error');
          }
        }(),
    ]);

    final city = _stringValue(profile['city']);
    final country = _stringValue(profile['country']);
    if (!mounted) return;
    setState(() {
      _name = _stringValue(profile['name'], fallback: '—');
      _email = _stringValue(profile['email'], fallback: '—');
      _location = [city, country].where((part) => part.isNotEmpty).join(', ');
      if (remoteAvatarPath != null) _profileImagePath = remoteAvatarPath;
      if (remoteBannerPath != null) _bannerImagePath = remoteBannerPath;
    });
  }

  Future<void> _applyProfilePayload(Map<String, dynamic> profile) async {
    await _applyHeaderPayload(profile);
    if (!mounted) return;
    setState(() {
      _phone = _stringValue(profile['phone_number'] ?? profile['phone']);
      _dob = _formatDateForForm(profile['dob']);
      _address = _stringValue(profile['address']);
      _city = _stringValue(profile['city']);
      _state = _stringValue(profile['state']);
      _country = _stringValue(profile['country']);
      _zipCode = _stringValue(profile['zip_code']);
    });
  }

  void _applyPaymentsState(
    Map<String, dynamic> bank,
    Map<String, dynamic> crypto,
  ) {
    _bankName = _stringValue(bank['bank_name'], fallback: '—');
    _bankAccountNumber = _stringValue(
      bank['account_number'],
      fallback: '—',
    );
    _bankIfscCode = _stringValue(bank['ifsc_code'], fallback: '—');
    _bankBranch = _stringValue(bank['branch_name'], fallback: '—');
    _bankStatus = _statusLabel(bank['status']);
    _cryptoWalletAddress = _stringValue(
      crypto['wallet_address'],
      fallback: '—',
    );
    _cryptoCurrency = _stringValue(crypto['currency'], fallback: '—');
    _cryptoStatus = _statusLabel(crypto['status']);
  }

  Future<void> _fetchProfileFromApi({required bool showSkeleton}) async {
    if (showSkeleton && mounted) {
      setState(() => _isLoadingProfile = true);
    }
    try {
      final profileResponse = await AuthApi.instance.getProfile();
      final profile = _profileMap(profileResponse);
      await _applyProfilePayload(profile);
      if (!mounted) return;
      setState(() => _hasLoadedProfile = true);
    } catch (error) {
      debugPrint('Profile API load failed: $error');
      if (mounted) {
        _showSnack(
          'Unable to load your latest profile details. Please try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _isLoadingProfile = false);
    }
  }

  Future<void> _fetchDocumentsFromApi({required bool showSkeleton}) async {
    if (showSkeleton && mounted) {
      setState(() => _isLoadingDocuments = true);
    }
    try {
      await _loadProfileDocuments();
      if (mounted) _hasLoadedDocuments = true;
    } catch (documentError) {
      debugPrint('Profile document status load failed: $documentError');
    } finally {
      if (mounted) setState(() => _isLoadingDocuments = false);
    }
  }

  Future<void> _fetchPaymentsFromApi({required bool showSkeleton}) async {
    if (showSkeleton && mounted) {
      setState(() => _isLoadingPayments = true);
    }
    try {
      final responses = await Future.wait<Map<String, dynamic>>([
        AuthApi.instance.getBankDetails(),
        AuthApi.instance.getCryptoDetails(),
      ]);
      final bank = _profileMap(responses[0]);
      final crypto = _profileMap(responses[1]);
      if (!mounted) return;
      setState(() {
        _applyPaymentsState(bank, crypto);
        _hasLoadedPayments = true;
      });
    } catch (error) {
      debugPrint('Profile payment methods load failed: $error');
    } finally {
      if (mounted) setState(() => _isLoadingPayments = false);
    }
  }

  ({String? mimeType, String extension}) _detectImageFormat(
    Uint8List headerBytes,
    String path, {
    String? platformMimeType,
  }) {
    if (headerBytes.length >= 3 &&
        headerBytes[0] == 0xFF &&
        headerBytes[1] == 0xD8 &&
        headerBytes[2] == 0xFF) {
      return (mimeType: 'image/jpeg', extension: 'jpg');
    }
    if (headerBytes.length >= 8 &&
        headerBytes[0] == 0x89 &&
        headerBytes[1] == 0x50 &&
        headerBytes[2] == 0x4E &&
        headerBytes[3] == 0x47) {
      return (mimeType: 'image/png', extension: 'png');
    }
    if (headerBytes.length >= 12 &&
        headerBytes[0] == 0x52 &&
        headerBytes[1] == 0x49 &&
        headerBytes[2] == 0x46 &&
        headerBytes[3] == 0x46 &&
        headerBytes[8] == 0x57 &&
        headerBytes[9] == 0x45 &&
        headerBytes[10] == 0x42 &&
        headerBytes[11] == 0x50) {
      return (mimeType: 'image/webp', extension: 'webp');
    }
    if (headerBytes.length >= 4 &&
        headerBytes[0] == 0x47 &&
        headerBytes[1] == 0x49 &&
        headerBytes[2] == 0x46 &&
        headerBytes[3] == 0x38) {
      return (mimeType: 'image/gif', extension: 'gif');
    }
    final lower = path.toLowerCase();
    if (lower.endsWith('.png')) {
      return (mimeType: 'image/png', extension: 'png');
    }
    if (lower.endsWith('.webp')) {
      return (mimeType: 'image/webp', extension: 'webp');
    }
    if (lower.endsWith('.gif')) {
      return (mimeType: 'image/gif', extension: 'gif');
    }
    if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) {
      return (mimeType: 'image/jpeg', extension: 'jpg');
    }
    final normalizedMime = platformMimeType?.trim().toLowerCase();
    return (
      mimeType: (normalizedMime != null && normalizedMime.startsWith('image/'))
          ? normalizedMime
          : null,
      extension: 'jpg',
    );
  }

  Future<({String path, String mimeType})?> _stagePickedImage({
    required ImageSource source,
    required bool isBanner,
  }) async {
    try {
      String? pickedPath;
      String? platformMimeType;

      final customPicker = widget.pickProfileImage;
      if (customPicker != null) {
        final picked = await customPicker(source: source, isBanner: isBanner);
        if (!mounted || picked == null) return null;
        pickedPath = picked.path;
        platformMimeType = picked.mimeType;
      } else {
        final pickedImage = await _imagePicker.pickImage(
          source: source,
          imageQuality: 88,
          maxWidth: isBanner ? 2200 : 1200,
          maxHeight: isBanner ? 1200 : 1200,
        );
        if (!mounted || pickedImage == null) return null;
        pickedPath = pickedImage.path;
        platformMimeType = pickedImage.mimeType;
      }

      final bytes = await File(pickedPath).readAsBytes();
      final detected = _detectImageFormat(
        bytes,
        pickedPath,
        platformMimeType: platformMimeType,
      );
      if (detected.mimeType == null) {
        _showSnack(
          'Invalid file type. Please upload a JPG, PNG, or WEBP image.',
          type: AppFeedbackType.error,
        );
        return null;
      }

      // Stage to a temporary filename with the verified extension so the preview
      // and server both see a verified image file with matching Content-Type.
      final imageFolder = await getProfileImagesDirectory();
      final imageName = isBanner ? 'profile_banner' : 'profile_avatar';
      final savedFile = File(
        '${imageFolder.path}/${imageName}_${DateTime.now().millisecondsSinceEpoch}.${detected.extension}',
      );
      await savedFile.writeAsBytes(bytes, flush: true);
      return (path: savedFile.path, mimeType: detected.mimeType!);
    } catch (error) {
      if (!mounted) return null;
      _showSnack(
        'Unable to read selected image. Please try another file.',
        type: AppFeedbackType.error,
      );
      debugPrint('Profile image stage error: $error');
      return null;
    }
  }

  Future<void> _uploadStagedImage({
    required String stagedPath,
    required String mimeType,
    required bool isBanner,
  }) async {
    if (_isUploading) return;
    setState(() => _isUploading = true);
    try {
      if (isBanner) {
        await AuthApi.instance.uploadProfileBanner(
          stagedPath,
          mimeType: mimeType,
        );
      } else {
        await AuthApi.instance.uploadProfileImage(
          stagedPath,
          mimeType: mimeType,
        );
      }
      if (!mounted) return;
      setState(() {
        if (isBanner) {
          _bannerImagePath = stagedPath;
        } else {
          _profileImagePath = stagedPath;
        }
      });
      _showSnack(
        isBanner
            ? 'Profile banner uploaded successfully'
            : 'Profile photo uploaded successfully',
        type: AppFeedbackType.success,
      );
    } catch (error) {
      if (mounted) {
        _showSnack(
          error is AuthApiException
              ? error.message
              : 'Unable to upload image. Please try again.',
          type: AppFeedbackType.error,
        );
      }
      debugPrint('Profile image upload error: $error');
      rethrow;
    } finally {
      if (mounted) setState(() => _isUploading = false);
    }
  }

  Future<void> _showMediaPreview({required bool initialIsBanner}) async {
    final action = await showGeneralDialog<String>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Close media preview',
      barrierColor: Colors.black.withValues(alpha: 0.88),
      transitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (ctx, animation, secondaryAnimation) =>
          _ProfileMediaPreviewDialog(
            initialIsBanner: initialIsBanner,
            name: _name,
            email: _email,
            avatarBg: _avatarBg,
            bannerTheme: _bannerTheme,
            profileImagePath: _profileImagePath,
            bannerImagePath: _bannerImagePath,
          ),
      transitionBuilder: (ctx, animation, secondaryAnimation, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
        );
        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.96, end: 1.0).animate(curved),
            child: child,
          ),
        );
      },
    );
    if (!mounted) return;
    if (action == 'edit_banner') {
      _showChangeBannerSheet();
    } else if (action == 'edit_photo') {
      _showChangePhotoSheet();
    }
  }

  void _showChangeBannerSheet() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => _CustomizeBannerSheet(
        name: _name,
        email: _email,
        avatarBg: _avatarBg,
        profileImagePath: _profileImagePath,
        initialBannerTheme: _bannerTheme,
        initialBannerImagePath: _bannerImagePath,
        onPickImage: (source) =>
            _stagePickedImage(source: source, isBanner: true),
        onUploadBanner: (stagedPath, mimeType) => _uploadStagedImage(
          stagedPath: stagedPath,
          mimeType: mimeType,
          isBanner: true,
        ),
        onApplyTheme: (theme) {
          if (!mounted) return;
          setState(() {
            _bannerTheme = theme;
            _bannerImagePath = null;
          });
          _showSnack('Banner updated to $theme');
        },
      ),
    );
  }

  void _showChangePhotoSheet() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => _CustomizePhotoSheet(
        name: _name,
        email: _email,
        bannerTheme: _bannerTheme,
        bannerImagePath: _bannerImagePath,
        initialAvatarBg: _avatarBg,
        initialProfileImagePath: _profileImagePath,
        onPickImage: (source) =>
            _stagePickedImage(source: source, isBanner: false),
        onUploadPhoto: (stagedPath, mimeType) => _uploadStagedImage(
          stagedPath: stagedPath,
          mimeType: mimeType,
          isBanner: false,
        ),
        onSelectColor: (color, colorName) {
          if (!mounted) return;
          setState(() => _avatarBg = color);
          _showSnack('Avatar color set to $colorName');
        },
      ),
    );
  }

  Future<void> _showEditDetailsSheet() async {
    var saved = false;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => _EditPersonalDetailsModal(
        initialName: _name,
        initialEmail: _email,
        initialPhone: _phone,
        initialDob: _dob,
        initialAddress: _address,
        initialCity: _city,
        initialState: _state,
        initialCountry: _country,
        initialZipCode: _zipCode,
        identityStatus: _identityDocumentStatus,
        residenceStatus: _residenceDocumentStatus,
        onSave:
            ({
              required String phone,
              required String dob,
              required String address,
              required String city,
              required String state,
              required String country,
              required String zipCode,
            }) async {
              final result = await AuthApi.instance.updatePersonalInfo(
                phoneNumber: phone,
                dateOfBirth: dob,
                address: address,
                city: city,
                state: state,
                country: country,
                zipCode: zipCode,
              );
              final updated = _profileMap(result);
              if (!mounted) return;
              setState(() {
                _phone = _stringValue(
                  updated['phone_number'] ?? updated['phone'],
                  fallback: phone,
                );
                _dob = _formatDateForForm(
                  _stringValue(updated['dob'], fallback: dob),
                );
                _address = _stringValue(updated['address'], fallback: address);
                _city = _stringValue(updated['city'], fallback: city);
                _state = _stringValue(updated['state'], fallback: state);
                _country = _stringValue(updated['country'], fallback: country);
                _zipCode = _stringValue(updated['zip_code'], fallback: zipCode);
                _location = [
                  _city,
                  _country,
                ].where((part) => part.isNotEmpty).join(', ');
                _hasLoadedProfile = true;
              });
              _selectTab(2);
              saved = true;
              _showSnack(
                _stringValue(
                  result['message'],
                  fallback: 'Profile information updated successfully',
                ),
                type: AppFeedbackType.success,
              );
            },
      ),
    );
    if (saved && mounted) {
      await _showVerificationDocumentsSheet();
    }
  }

  void _showSnack(
    String message, {
    AppFeedbackType type = AppFeedbackType.info,
  }) {
    if (!mounted) return;
    showAppMessage(message, type: type);
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final horizontalPadding = screenWidth < 360
        ? 12.0
        : screenWidth < 420
        ? 14.0
        : 18.0;
    return Container(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: SafeArea(
        top: false,
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 580),
            child: RefreshIndicator(
              onRefresh: () =>
                  _loadDataForTab(_selectedTabIndex, forceRefresh: true),
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(
                  parent: BouncingScrollPhysics(),
                ),
                slivers: [
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(
                      horizontalPadding,
                      12,
                      horizontalPadding,
                      132,
                    ),
                    sliver: SliverList(
                      delegate: SliverChildListDelegate([
                        AppSkeletonizer(
                          enabled: _isLoadingProfile && !_hasLoadedProfile,
                          child: _buildMobileProfileHeader(),
                        ),
                        const SizedBox(height: 18),
                        _buildProfilePageTitle(),
                        const SizedBox(height: 18),
                        _buildMobileSectionNavigation(),
                        const SizedBox(height: 20),
                        AppSkeletonizer(
                          enabled: _isActiveTabLoading,
                          child: _selectedTabIndex == 0
                              ? _buildOverviewTab()
                              : _selectedTabIndex == 1
                              ? _buildPersonalDetailsTab()
                              : _selectedTabIndex == 2
                              ? _buildVerificationTab()
                              : _buildPaymentMethodsTab(),
                        ),
                      ]),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildProfilePageTitle() {
    final compact = MediaQuery.sizeOf(context).width < 380;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'ACCOUNT SETTINGS',
                style: TextStyle(
                  color: _c.accentBlue,
                  fontSize: 9,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.8,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                'My profile',
                style: TextStyle(
                  color: _c.text,
                  fontSize: compact ? 25 : 28,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -1.1,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                'Personal details, verification and payment preferences',
                style: TextStyle(
                  color: _c.muted,
                  fontSize: compact ? 10 : 11.5,
                  height: 1.3,
                ),
              ),
            ],
          ),
        ),
        Material(
          color: _c.card,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: _c.border),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => _tapWithHaptic(_showEditDetailsSheet),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Icon(LucideIcons.pencilLine, color: _c.text, size: 18),
            ),
          ),
        ),
      ],
    );
  }

  // Minimal identity panel: no client-role labels or account-type badges.
  // Restored profile hero header without client-role labels.
  // Profile banner only: cover artwork, identity and contact details.
  // The rest of the profile page remains unchanged.
  Widget _buildMobileProfileHeader() {
    final compact = MediaQuery.sizeOf(context).width < 380;
    final avatarSize = compact ? 68.0 : 76.0;
    final coverHeight = compact ? 96.0 : 108.0;

    return Container(
      height: compact ? 224 : 236,
      decoration: BoxDecoration(
        color: _c.card,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: _c.border),
        boxShadow: _profileShadow,
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          // Cover area (tap to preview banner)
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: coverHeight,
            child: Semantics(
              button: true,
              label: 'Preview profile banner',
              excludeSemantics: true,
              child: GestureDetector(
                key: const ValueKey('profile_banner_preview_trigger'),
                behavior: HitTestBehavior.opaque,
                onTap: () => _tapWithHaptic(
                  () => _showMediaPreview(initialIsBanner: true),
                ),
                child: _ProfileBannerArtwork(
                  theme: _bannerTheme,
                  imagePath: _bannerImagePath,
                ),
              ),
            ),
          ),

          // Cover action
          Positioned(
            top: 10,
            right: 10,
            child: Material(
              color: Colors.black.withValues(alpha: .28),
              borderRadius: BorderRadius.circular(18),
              child: InkWell(
                onTap: () => _tapWithHaptic(_showChangeBannerSheet),
                borderRadius: BorderRadius.circular(18),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: .32),
                    ),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(LucideIcons.image, color: Colors.white, size: 13),
                      SizedBox(width: 6),
                      Text(
                        'Edit cover',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),

          // Profile avatar overlaps the cover and identity surface (tap to preview photo).
          Positioned(
            left: 16,
            top: coverHeight - 30,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Semantics(
                  button: true,
                  label: 'Preview profile photo',
                  excludeSemantics: true,
                  child: GestureDetector(
                    key: const ValueKey('profile_avatar_preview_trigger'),
                    onTap: () => _tapWithHaptic(
                      () => _showMediaPreview(initialIsBanner: false),
                    ),
                    child: _ProfileAvatarVisual(
                      name: _name,
                      backgroundColor: _avatarBg,
                      imagePath: _profileImagePath,
                      size: avatarSize,
                      borderColor: _c.card,
                    ),
                  ),
                ),
                Positioned(
                  right: -1,
                  bottom: 0,
                  child: Material(
                    color: _profileGold,
                    shape: const CircleBorder(),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () => _tapWithHaptic(_showChangePhotoSheet),
                      child: const SizedBox(
                        width: 27,
                        height: 27,
                        child: Icon(
                          LucideIcons.camera,
                          size: 13,
                          color: Color(0xFF10264A),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Name and email
          Positioned(
            left: avatarSize + 30,
            right: 14,
            top: coverHeight + 10,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: _c.text,
                    fontSize: compact ? 15 : 17,
                    height: 1.15,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -.25,
                  ),
                ),
                const SizedBox(height: 5),
                Row(
                  children: [
                    Icon(LucideIcons.mail, size: 11, color: _c.muted),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        _email,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: _c.muted,
                          fontSize: compact ? 9.5 : 10.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // Contact details remain part of the banner, in a compact footer.
          Positioned(
            left: 14,
            right: 14,
            bottom: 11,
            child: Row(
              children: [
                Expanded(
                  child: _profileHeroMetric(LucideIcons.phone, 'PHONE', _phone),
                ),
                Container(
                  width: 1,
                  height: 28,
                  margin: const EdgeInsets.symmetric(horizontal: 10),
                  color: _c.border,
                ),
                Expanded(
                  child: _profileHeroMetric(
                    LucideIcons.mapPin,
                    'LOCATION',
                    _location,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _profileHeroMetric(IconData icon, String label, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: _c.accentBlue, size: 15),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(
                  color: _c.muted,
                  fontSize: 9,
                  fontWeight: FontWeight.w800,
                  letterSpacing: .8,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                value.isNotEmpty ? value : 'Not provided',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: _c.text,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildMobileSectionNavigation() {
    final compact = MediaQuery.sizeOf(context).width < 380;
    final tabs = [
      (icon: LucideIcons.layoutDashboard, label: 'Overview'),
      (icon: LucideIcons.userRound, label: 'Personal'),
      (
        icon: LucideIcons.shieldCheck,
        label: compact ? 'Verify' : 'Verification',
      ),
      (icon: LucideIcons.wallet, label: 'Payments'),
    ];
    return Container(
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        color: _c.subCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _c.border),
      ),
      child: Row(
        children: [
          for (var i = 0; i < tabs.length; i++)
            Expanded(
              child: GestureDetector(
                onTap: () {
                  _tapWithHaptic(() => _selectTab(i));
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 240),
                  curve: Curves.easeOutCubic,
                  constraints: const BoxConstraints(minHeight: 54),
                  padding: EdgeInsets.symmetric(
                    vertical: compact ? 8 : 10,
                    horizontal: 1,
                  ),
                  decoration: BoxDecoration(
                    color: _selectedTabIndex == i
                        ? _c.card
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(11),
                    border: _selectedTabIndex == i
                        ? Border.all(color: _c.border)
                        : null,
                    boxShadow: _selectedTabIndex == i && !_c.isDark
                        ? _profileShadow
                        : null,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        tabs[i].icon,
                        size: 16,
                        color: _selectedTabIndex == i
                            ? _c.accentBlue
                            : _c.muted,
                      ),
                      const SizedBox(height: 5),
                      Text(
                        tabs[i].label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: compact ? 9 : 10,
                          fontWeight: FontWeight.w700,
                          color: _selectedTabIndex == i ? _c.text : _c.muted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  // ==========================================
  // TAB 1: OVERVIEW TAB
  // ==========================================
  Widget _buildOverviewTab() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Account overview',
                    style: TextStyle(
                      color: _c.text,
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -.5,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'A clear view of your account information',
                    style: TextStyle(color: _c.muted, fontSize: 10.5),
                  ),
                ],
              ),
            ),
            TextButton.icon(
              onPressed: () => _tapWithHaptic(_showEditDetailsSheet),
              icon: const Icon(LucideIcons.pencil, size: 13),
              label: const Text('Edit details'),
              style: TextButton.styleFrom(
                foregroundColor: _c.accentBlue,
                textStyle: const TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        _buildOverviewVerificationPaymentGrid(),
        const SizedBox(height: 22),
        _buildMobileCompletionSummary(),
      ],
    );
  }

  Widget _buildOverviewVerificationPaymentGrid() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 12),
        GridView.count(
          crossAxisCount: MediaQuery.sizeOf(context).width < 350 ? 1 : 2,
          crossAxisSpacing: 10,
          mainAxisSpacing: 10,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          childAspectRatio: MediaQuery.sizeOf(context).width < 350 ? 2.65 : 1.3,
          children: [
            _overviewStatusCard(
              icon: LucideIcons.idCard,
              title: 'Identity verification',
              detail: 'Identity proof',
              status: _identityDocumentStatus,
              onTap: () => _selectTab(2),
            ),
            _overviewStatusCard(
              icon: LucideIcons.house,
              title: 'Address verification',
              detail: 'Address proof',
              status: _residenceDocumentStatus,
              onTap: () => _selectTab(2),
            ),
            _overviewStatusCard(
              icon: LucideIcons.landmark,
              title: 'Bank account',
              detail: 'Bank verification',
              status: _bankStatus,
              onTap: () => _selectTab(3),
            ),
            _overviewStatusCard(
              icon: LucideIcons.wallet,
              title: 'Crypto wallet',
              detail: 'Crypto verification',
              status: _cryptoStatus,
              onTap: () => _selectTab(3),
            ),
          ],
        ),
      ],
    );
  }

  Widget _overviewStatusCard({
    required IconData icon,
    required String title,
    required String detail,
    required String status,
    required VoidCallback onTap,
  }) {
    final isApproved =
        status.toLowerCase() == 'approved' ||
        status.toLowerCase() == 'connected';
    final statusColor = isApproved ? const Color(0xFF23845B) : _c.accentBlue;
    return Material(
      color: _c.card,
      borderRadius: BorderRadius.circular(15),
      child: InkWell(
        onTap: () => _tapWithHaptic(onTap),
        borderRadius: BorderRadius.circular(15),
        child: Container(
          padding: EdgeInsets.all(
            MediaQuery.sizeOf(context).width < 380 ? 10 : 12,
          ),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(15),
            border: Border.all(color: _c.border),
            boxShadow: _c.isDark ? null : _profileShadow,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: _c.blueLight,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(icon, color: _c.accentBlue, size: 17),
                  ),
                  const Spacer(),
                  Icon(LucideIcons.chevronRight, color: _c.muted, size: 15),
                ],
              ),
              const Spacer(),
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: _c.text,
                  fontSize: MediaQuery.sizeOf(context).width < 380
                      ? 10.5
                      : 11.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                detail,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: _c.muted, fontSize: 10),
              ),
              const SizedBox(height: 7),
              Row(
                children: [
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: statusColor,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      status,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: statusColor,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMobileCompletionSummary() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
      decoration: BoxDecoration(
        color: _c.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _c.border),
        boxShadow: _c.isDark ? null : _profileShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: _c.blueLight,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  LucideIcons.contactRound,
                  color: _c.accentBlue,
                  size: 19,
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Manage your profile',
                      style: TextStyle(
                        color: _c.text,
                        fontSize: 14,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Your account settings and payment details',
                      style: TextStyle(color: _c.muted, fontSize: 10),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Divider(height: 1, color: _c.border),
          _profileOverviewLink(
            icon: LucideIcons.userRound,
            title: 'Personal information',
            subtitle: 'Contact details and personal profile',
            onTap: () => _selectTab(1),
          ),
          Divider(height: 1, color: _c.border),
          _profileOverviewLink(
            icon: LucideIcons.shieldCheck,
            title: 'Identity verification',
            subtitle: 'Review submitted verification details',
            onTap: () => _selectTab(2),
          ),
          Divider(height: 1, color: _c.border),
          _profileOverviewLink(
            icon: LucideIcons.landmark,
            title: 'Bank account',
            subtitle: 'Manage your payout bank details',
            onTap: _showBankDetailsSheet,
          ),
          Divider(height: 1, color: _c.border),
          _profileOverviewLink(
            icon: LucideIcons.wallet,
            title: 'Crypto wallet',
            subtitle: 'Manage your wallet details',
            onTap: _showCryptoWalletSheet,
          ),
          Divider(height: 1, color: _c.border),
          _profileOverviewLink(
            icon: LucideIcons.creditCard,
            title: 'Payment methods',
            subtitle: 'View all payment settings',
            onTap: () => _selectTab(3),
          ),
        ],
      ),
    );
  }

  Widget _profileOverviewLink({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: () => _tapWithHaptic(onTap),
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            Icon(icon, color: _c.accentBlue, size: 17),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      color: _c.text,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    style: TextStyle(color: _c.muted, fontSize: 9.5),
                  ),
                ],
              ),
            ),
            Icon(LucideIcons.chevronRight, color: _c.muted, size: 17),
          ],
        ),
      ),
    );
  }

  String get _maskedBankAccountNumber {
    final account = _bankAccountNumber.replaceAll(' ', '');
    if (account.isEmpty || account == '—') return account;
    if (account.length <= 4) return '**** $account';

    final lastFour = account.substring(account.length - 4);
    final maskedLength = account.length - 4;
    final firstMaskGroup = '*' * (maskedLength > 4 ? 4 : maskedLength);
    final remainingMaskLength = maskedLength - firstMaskGroup.length;
    final remainingMask = remainingMaskLength > 0
        ? ' ${'*' * remainingMaskLength}'
        : '';
    return '$firstMaskGroup$remainingMask $lastFour';
  }

  String get _shortWalletAddress => _cryptoWalletAddress.length <= 18
      ? _cryptoWalletAddress
      : '${_cryptoWalletAddress.substring(0, 8)}...${_cryptoWalletAddress.substring(_cryptoWalletAddress.length - 6)}';

  void _showBankDetailsSheet() {
    _showPaymentDestinationDetailsSheet(
      context: context,
      title: 'Bank Account Details',
      subtitle: 'Bank payout details returned by your account API',
      icon: LucideIcons.landmark,
      iconColor: Colors.white,
      iconBgColor: _profileNavy,
      status: _bankStatus,
      details: [
        _PaymentDetailItem(label: 'Bank Name', value: _bankName),
        _PaymentDetailItem(
          label: 'Account Number',
          value: _bankAccountNumber,
          copyable: true,
        ),
        _PaymentDetailItem(
          label: 'IFSC Code',
          value: _bankIfscCode,
          copyable: true,
        ),
        _PaymentDetailItem(label: 'Branch Name', value: _bankBranch),
      ],
      onEdit: () {
        Navigator.pop(context);
        _showEditBankDestinationSheet();
      },
    );
  }

  void _showCryptoWalletSheet() {
    _showPaymentDestinationDetailsSheet(
      context: context,
      title: 'Crypto Wallet Details',
      subtitle: 'Wallet details returned by your account API',
      icon: LucideIcons.wallet,
      iconColor: Colors.white,
      iconBgColor: _profileNavy,
      status: _cryptoStatus,
      details: [
        _PaymentDetailItem(
          label: 'Wallet Address',
          value: _shortWalletAddress,
          copyable: true,
        ),
        _PaymentDetailItem(label: 'Currency', value: _cryptoCurrency),
      ],
      onEdit: () {
        Navigator.pop(context);
        _showEditCryptoDestinationSheet();
      },
    );
  }

  // ==========================================
  // TAB 2: PERSONAL DETAILS TAB
  // ==========================================
  Widget _buildPersonalDetailsTab() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: _c.card,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _c.border),
        boxShadow: _isDark ? null : _profileShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Personal Information',
                      style: TextStyle(
                        color: _c.text,
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Profile information saved in your account',
                      style: TextStyle(color: _c.muted, fontSize: 11),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: _c.navy,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  elevation: 1,
                ),
                onPressed: () => _tapWithHaptic(_showEditDetailsSheet),
                icon: const Icon(
                  LucideIcons.filePenLine,
                  size: 14,
                  color: Color(0xFFFDE68A),
                ),
                label: const Text(
                  'Edit Details',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Divider(color: _c.border, thickness: 0.8),
          const SizedBox(height: 6),

          _detailCardRow(LucideIcons.user, 'Full Legal Name', _name),
          _detailCardRow(LucideIcons.calendar, 'Date of Birth', _dob),
          _detailCardRow(LucideIcons.mail, 'Email Address', _email),
          _detailCardRow(LucideIcons.phone, 'Phone Number', _phone),
          _detailCardRow(LucideIcons.home, 'Residential Address', _address),
          _detailCardRow(LucideIcons.mapPin, 'City', _city),
          _detailCardRow(LucideIcons.map, 'State', _state),
          _detailCardRow(LucideIcons.globe, 'Country', _country),
          _detailCardRow(LucideIcons.mail, 'ZIP / Postal Code', _zipCode),
        ],
      ),
    );
  }

  Widget _detailCardRow(IconData icon, String label, String value) {
    final trimmed = value.trim();
    final hasValue = trimmed.isNotEmpty && trimmed != '—';
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: _c.subCard,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _c.subBorder),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              color: _c.blueLight,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, color: _c.iconBlue, size: 16),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: TextStyle(color: _c.muted, fontSize: 11)),
                const SizedBox(height: 2),
                Text(
                  trimmed.isNotEmpty ? trimmed : 'Not provided',
                  style: TextStyle(
                    color: hasValue ? _c.text : _c.muted,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // TAB 3: VERIFICATION TAB
  // ==========================================
  Widget _buildVerificationTab() {
    return _VerificationTabView(
      identityStatus: _identityDocumentStatus,
      residenceStatus: _residenceDocumentStatus,
      identityReason: _identityDocumentReason,
      residenceReason: _residenceDocumentReason,
      hasIdentityDocument: _hasIdentityDocument,
      hasResidenceDocument: _hasResidenceDocument,
      onViewDocument: (docType) => _showDocumentViewerSheet(context, docType),
      onUploadDocument: (docType) =>
          _showEditVerificationSheet(documentType: docType),
    );
  }

  void _showDocumentViewerSheet(BuildContext context, String docType) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => _DocumentViewerModal(
        documentType: docType,
        biometricSignIn: widget.biometricSignIn,
      ),
    );
  }

  // ==========================================
  // TAB 4: PAYMENT METHODS TAB
  // ==========================================
  Widget _buildPaymentMethodsTab() {
    return _PaymentMethodsTabView(
      bankName: _bankName,
      bankAccountNumber: _maskedBankAccountNumber,
      bankIfscCode: _bankIfscCode,
      bankBranch: _bankBranch,
      bankStatus: _bankStatus,
      cryptoWalletAddress: _cryptoWalletAddress,
      cryptoCurrency: _cryptoCurrency,
      cryptoStatus: _cryptoStatus,
      onViewBankDetails: () => _showPaymentDestinationDetailsSheet(
        context: context,
        title: 'Bank Account Details',
        subtitle: 'Linked bank account for fiat payouts',
        icon: LucideIcons.landmark,
        iconColor: const Color(0xFFF7F9FC),
        iconBgColor: const Color(0xFF10264A),
        status: _bankStatus,
        details: [
          _PaymentDetailItem(label: 'Bank Name', value: _bankName),
          _PaymentDetailItem(
            label: 'Account Number',
            value: _bankAccountNumber,
            copyable: true,
          ),
          _PaymentDetailItem(
            label: 'IFSC Code',
            value: _bankIfscCode,
            copyable: true,
          ),
          _PaymentDetailItem(label: 'Branch Name', value: _bankBranch),
        ],
        onEdit: () {
          Navigator.pop(context);
          _showEditBankDestinationSheet();
        },
      ),
      onEditBankDetails: _showEditBankDestinationSheet,
      onBankMenuAction: (action) async {
        if (action == 'refresh') {
          try {
            final bank = _profileMap(await AuthApi.instance.getBankDetails());
            if (!mounted) return;
            setState(() {
              _bankName = _stringValue(bank['bank_name'], fallback: '—');
              _bankAccountNumber = _stringValue(
                bank['account_number'],
                fallback: '—',
              );
              _bankIfscCode = _stringValue(bank['ifsc_code'], fallback: '—');
              _bankBranch = _stringValue(bank['branch_name'], fallback: '—');
              _bankStatus = _statusLabel(bank['status']);
            });
            _showSnack('Bank details refreshed.');
          } catch (error) {
            if (mounted) {
              _showSnack(
                error is AuthApiException
                    ? error.message
                    : 'Unable to refresh bank details.',
              );
            }
          }
        } else if (action == 'copy') {
          unawaited(AppHaptics.lightImpact());
          await Clipboard.setData(
            ClipboardData(
              text:
                  'Bank: $_bankName\nAccount: $_bankAccountNumber\nIFSC: $_bankIfscCode\nBranch: $_bankBranch',
            ),
          );
          _showSnack('Bank details copied to clipboard.');
        }
      },
      onViewCryptoDetails: () => _showPaymentDestinationDetailsSheet(
        context: context,
        title: 'Crypto Wallet Details',
        subtitle: 'Digital asset destination for instant withdrawals',
        icon: LucideIcons.wallet,
        iconColor: const Color(0xFF6366F1),
        iconBgColor: const Color(0xFF10264A),
        status: _cryptoStatus,
        details: [
          _PaymentDetailItem(
            label: 'Wallet Address',
            value: _cryptoWalletAddress,
            copyable: true,
          ),
          _PaymentDetailItem(
            label: 'Settlement Currency',
            value: _cryptoCurrency,
          ),
        ],
        onEdit: () {
          Navigator.pop(context);
          _showEditCryptoDestinationSheet();
        },
      ),
      onEditCryptoDetails: _showEditCryptoDestinationSheet,
      onCryptoMenuAction: (action) async {
        if (action == 'refresh') {
          try {
            final crypto = _profileMap(
              await AuthApi.instance.getCryptoDetails(),
            );
            if (!mounted) return;
            setState(() {
              _cryptoWalletAddress = _stringValue(
                crypto['wallet_address'],
                fallback: '—',
              );
              _cryptoCurrency = _stringValue(crypto['currency'], fallback: '—');
              _cryptoStatus = _statusLabel(crypto['status']);
            });
            _showSnack('Crypto wallet details refreshed.');
          } catch (error) {
            if (mounted) {
              _showSnack(
                error is AuthApiException
                    ? error.message
                    : 'Unable to refresh crypto details.',
              );
            }
          }
        } else if (action == 'copy') {
          unawaited(AppHaptics.lightImpact());
          await Clipboard.setData(
            ClipboardData(
              text: 'Wallet: $_cryptoWalletAddress\nCurrency: $_cryptoCurrency',
            ),
          );
          _showSnack('Crypto wallet details copied to clipboard.');
        }
      },
    );
  }

  void _showPaymentDestinationDetailsSheet({
    required BuildContext context,
    required String title,
    required String subtitle,
    required IconData icon,
    required Color iconColor,
    required Color iconBgColor,
    required String status,
    required List<_PaymentDetailItem> details,
    required VoidCallback onEdit,
  }) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => _PaymentDestinationDetailsModal(
        title: title,
        subtitle: subtitle,
        icon: icon,
        iconColor: iconColor,
        iconBgColor: iconBgColor,
        status: status,
        details: details,
        onEdit: onEdit,
      ),
    );
  }

  void _showEditBankDestinationSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => _EditBankDestinationModal(
        currentBankName: _bankName,
        currentAccountNumber: _bankAccountNumber,
        currentIfscCode: _bankIfscCode,
        currentBranchName: _bankBranch,
        onSave: (name, accNum, ifsc, branch) async {
          final result = await AuthApi.instance.updateBankDetails(
            bankName: name,
            accountNumber: accNum,
            ifscCode: ifsc,
            branchName: branch,
          );
          if (!mounted) return;
          setState(() {
            _bankName = _stringValue(result['bank_name'], fallback: name);
            _bankAccountNumber = _stringValue(
              result['account_number'],
              fallback: accNum,
            );
            _bankIfscCode = _stringValue(result['ifsc_code'], fallback: ifsc);
            _bankBranch = _stringValue(result['branch_name'], fallback: branch);
            _bankStatus = _statusLabel(result['status'] ?? 'pending');
          });
          _showSnack('Bank details submitted. Awaiting admin approval.');
        },
      ),
    );
  }

  void _showEditCryptoDestinationSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => _EditCryptoDestinationModal(
        currentWalletAddress: _cryptoWalletAddress,
        currentCurrency: _cryptoCurrency,
        onSave: (address, currency) async {
          final result = await AuthApi.instance.updateCryptoDetails(
            walletAddress: address,
            currency: currency,
          );
          if (!mounted) return;
          setState(() {
            _cryptoWalletAddress = _stringValue(
              result['wallet_address'],
              fallback: address,
            );
            _cryptoCurrency = _stringValue(
              result['currency'],
              fallback: currency,
            );
            _cryptoStatus = _statusLabel(result['status'] ?? 'pending');
          });
          _showSnack('Crypto wallet submitted. Awaiting admin approval.');
        },
      ),
    );
  }
}

// ==========================================
// VERIFICATION TAB VIEW COMPONENT
// ==========================================
class _VerificationTabView extends StatelessWidget {
  const _VerificationTabView({
    required this.identityStatus,
    required this.residenceStatus,
    required this.identityReason,
    required this.residenceReason,
    required this.hasIdentityDocument,
    required this.hasResidenceDocument,
    required this.onViewDocument,
    required this.onUploadDocument,
  });

  final String identityStatus;
  final String residenceStatus;
  final String identityReason;
  final String residenceReason;
  final bool hasIdentityDocument;
  final bool hasResidenceDocument;
  final ValueChanged<String> onViewDocument;
  final ValueChanged<String> onUploadDocument;

  @override
  Widget build(BuildContext context) {
    final c = _ProfileColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Verification Documents',
                style: TextStyle(
                  color: c.text,
                  fontSize: 21,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.3,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Upload and track the status of your identity and residence documents.',
                style: TextStyle(color: c.muted, fontSize: 12, height: 1.35),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Column(
          children: [
            _VerificationDocCard(
              title: 'Identity Verification',
              badgeLabel: 'IDENTITY PROOF',
              subtitle: 'Aadhaar, PAN, passport or driving licence',
              icon: LucideIcons.idCard,
              iconBgColor: c.blueLight,
              iconColor: c.iconBlue,
              badgeTagColor: c.iconBlue,
              status: identityStatus,
              reason: identityReason,
              hasDocument: hasIdentityDocument,
              onViewDocument: () => onViewDocument('identity'),
              onUploadDocument: () => onUploadDocument('identity'),
            ),
            const SizedBox(height: 12),
            _VerificationDocCard(
              title: 'Address Verification',
              badgeLabel: 'ADDRESS PROOF',
              subtitle: 'Bank statement or utility bill',
              icon: LucideIcons.house,
              iconBgColor: c.goldLight,
              iconColor: c.iconBlue,
              badgeTagColor: c.iconBlue,
              status: residenceStatus,
              reason: residenceReason,
              hasDocument: hasResidenceDocument,
              onViewDocument: () => onViewDocument('residence'),
              onUploadDocument: () => onUploadDocument('residence'),
            ),
          ],
        ),
        const SizedBox(height: 16),
        _buildSecurityPrivacyFooter(context),
      ],
    );
  }

  Widget _buildSecurityPrivacyFooter(BuildContext context) {
    final c = _ProfileColors.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: c.border, width: 1.2),
        boxShadow: _profileShadow,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: c.blueLight,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(LucideIcons.lock, color: c.accentBlue, size: 18),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Your documents stay protected.',
                  style: TextStyle(
                    color: c.text,
                    fontSize: 12.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Viewing a document requires your current CRM password.',
                  style: TextStyle(color: c.muted, fontSize: 12, height: 1.4),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ==========================================
// VERIFICATION DOCUMENT CARD WIDGET
// ==========================================
class _VerificationDocCard extends StatelessWidget {
  const _VerificationDocCard({
    required this.title,
    required this.badgeLabel,
    required this.subtitle,
    required this.icon,
    required this.iconBgColor,
    required this.iconColor,
    required this.badgeTagColor,
    required this.status,
    required this.reason,
    required this.hasDocument,
    required this.onViewDocument,
    required this.onUploadDocument,
  });

  final String title;
  final String badgeLabel;
  final String subtitle;
  final IconData icon;
  final Color iconBgColor;
  final Color iconColor;
  final Color badgeTagColor;
  final String status;
  final String reason;
  final bool hasDocument;
  final VoidCallback onViewDocument;
  final VoidCallback onUploadDocument;

  @override
  Widget build(BuildContext context) {
    final c = _ProfileColors.of(context);
    final approved =
        status.toLowerCase() == 'approved' ||
        status.toLowerCase() == 'verified';
    final rejected = status.toLowerCase() == 'rejected';
    final statusColor = approved
        ? c.successText
        : (rejected ? Colors.redAccent : c.iconBlue);
    final statusBackground = approved ? c.greenLight : c.blueLight;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: c.border),
        boxShadow: c.isDark ? null : _profileShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: iconBgColor,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: iconColor, size: 18),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: c.text,
                    fontSize: 14,
                    height: 1.2,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                  color: statusBackground,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: approved ? c.greenBorder : c.blueBorder,
                  ),
                ),
                child: Text(
                  status,
                  style: TextStyle(
                    color: statusColor,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            badgeLabel,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: badgeTagColor,
              fontSize: 9,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.4,
            ),
          ),
          const SizedBox(height: 9),
          Text(
            subtitle,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: c.muted, fontSize: 11, height: 1.35),
          ),
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
            decoration: BoxDecoration(
              color: c.subCard,
              borderRadius: BorderRadius.circular(9),
              border: Border.all(color: c.border),
            ),
            child: Row(
              children: [
                Icon(LucideIcons.fileText, size: 17, color: c.iconBlue),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        hasDocument
                            ? 'Document uploaded'
                            : 'No document uploaded',
                        style: TextStyle(
                          color: c.text,
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        hasDocument
                            ? 'Stored securely on your account'
                            : 'PDF / JPG / PNG / WEBP',
                        style: TextStyle(
                          color: c.muted,
                          fontSize: 9,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  hasDocument ? LucideIcons.fileCheck : LucideIcons.filePlus,
                  color: hasDocument ? statusColor : c.muted,
                  size: 17,
                ),
              ],
            ),
          ),
          const SizedBox(height: 9),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                approved ? LucideIcons.shieldCheck : LucideIcons.info,
                color: statusColor,
                size: 14,
              ),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  reason.isNotEmpty ? reason : 'Verification status: $status',
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: c.text,
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 9),
          Row(
            children: [
              if (hasDocument) ...[
                Expanded(
                  child: OutlinedButton(
                    onPressed: () {
                      unawaited(AppHaptics.selectionClick());
                      onViewDocument();
                    },
                    style: OutlinedButton.styleFrom(
                      foregroundColor: c.iconBlue,
                      side: BorderSide(color: c.blueBorder),
                      padding: const EdgeInsets.symmetric(
                        vertical: 9,
                        horizontal: 4,
                      ),
                      minimumSize: const Size(0, 38),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(9),
                      ),
                    ),
                    child: const Text(
                      'View securely',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: ElevatedButton(
                  onPressed: () {
                    unawaited(AppHaptics.selectionClick());
                    onUploadDocument();
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: c.accentBlue,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      vertical: 9,
                      horizontal: 4,
                    ),
                    minimumSize: const Size(0, 38),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(9),
                    ),
                  ),
                  child: Text(
                    hasDocument ? 'Edit document' : 'Upload document',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _EditVerificationDocumentModal extends StatefulWidget {
  const _EditVerificationDocumentModal({
    required this.documentType,
    required this.currentStatus,
    required this.currentReason,
    required this.hasExistingDocument,
    required this.onPickFile,
    required this.onSave,
    this.biometricSignIn,
  });

  final String documentType;
  final String currentStatus;
  final String currentReason;
  final bool hasExistingDocument;
  final Future<String?> Function() onPickFile;
  final Future<void> Function(String filePath) onSave;
  final BiometricSignIn? biometricSignIn;

  @override
  State<_EditVerificationDocumentModal> createState() =>
      _EditVerificationDocumentModalState();
}

class _EditVerificationDocumentModalState
    extends State<_EditVerificationDocumentModal> {
  String? _selectedPath;
  bool _saving = false;
  bool _picking = false;
  late bool _unlocked;
  String? _error;

  bool get _isIdentity => widget.documentType == 'identity';

  @override
  void initState() {
    super.initState();
    _unlocked = !widget.hasExistingDocument;
  }

  Future<void> _verifyPasswordForEdit(String password) async {
    final response = await AuthApi.instance.verifyProfilePassword(password);
    if (response['verified'] != true) {
      final message = (response['error'] ?? response['message'] ?? '')
          .toString()
          .trim();
      throw AuthApiException(
        message.isNotEmpty ? message : 'Password verification failed.',
      );
    }
    if (!mounted) return;
    unawaited(AppHaptics.mediumImpact());
    setState(() => _unlocked = true);
  }

  Future<void> _handlePickFile() async {
    if (_saving || _picking) return;
    unawaited(AppHaptics.selectionClick());
    setState(() {
      _picking = true;
      _error = null;
    });
    try {
      final path = await widget.onPickFile();
      if (!mounted) return;
      if (path != null && path.trim().isNotEmpty) {
        setState(() => _selectedPath = path.trim());
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'Unable to select the verification document.');
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  Future<void> _handleSave() async {
    final path = _selectedPath;
    if (path == null || path.isEmpty) {
      setState(() => _error = 'Please choose a document file before saving.');
      return;
    }
    unawaited(AppHaptics.selectionClick());
    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.onSave(path);
      if (mounted) Navigator.pop(context);
    } catch (error) {
      if (!mounted) return;
      final message = error is AuthApiException
          ? error.message
          : 'Unable to upload the verification document.';
      setState(() {
        _saving = false;
        _error = message;
      });
      showAppMessage(message, type: AppFeedbackType.error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = _ProfileColors.of(context);
    final title = _isIdentity
        ? 'Edit Identity Verification'
        : 'Edit Address Verification';
    final badge = _isIdentity ? 'IDENTITY PROOF' : 'ADDRESS PROOF';
    final acceptedHint = _isIdentity
        ? 'Aadhaar, PAN, passport or driving licence (PDF, JPG, PNG, WEBP)'
        : 'Bank statement or utility bill (PDF, JPG, PNG, WEBP)';

    return PopScope(
      canPop: !_saving,
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
        ),
        child: Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.85,
          ),
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          decoration: BoxDecoration(
            color: c.card,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            border: Border(top: BorderSide(color: c.border, width: 1.5)),
            boxShadow: c.isDark ? null : _profileSheetShadow,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 44,
                    height: 4,
                    decoration: BoxDecoration(
                      color: c.muted.withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: c.blueLight,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: c.blueBorder),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        LucideIcons.shieldCheck,
                        size: 12,
                        color: c.iconBlue,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        badge,
                        style: TextStyle(
                          color: c.iconBlue,
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.9,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: _isIdentity ? c.blueLight : c.goldLight,
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: Icon(
                        _isIdentity ? LucideIcons.idCard : LucideIcons.house,
                        color: c.iconBlue,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        title,
                        style: TextStyle(
                          color: c.text,
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.2,
                        ),
                      ),
                    ),
                    Semantics(
                      label: 'Close',
                      button: true,
                      child: InkWell(
                        onTap: _saving ? null : () => Navigator.pop(context),
                        borderRadius: BorderRadius.circular(18),
                        child: Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: c.subCard,
                            shape: BoxShape.circle,
                            border: Border.all(color: c.border),
                          ),
                          child: Icon(LucideIcons.x, color: c.muted, size: 17),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (!_unlocked) ...[
                  _DocumentSecurityAuthGate(
                    biometricSignIn: widget.biometricSignIn,
                    biometricReason:
                        'Verify your identity to edit this document',
                    biometricSubtitle: 'Authenticate with your fingerprint or face ID to edit this verification document.',
                    biometricCancelledMessage: 'Biometric verification was not completed. Enter your CRM password to edit.',
                    biometricUnavailableMessage: 'Biometric verification unavailable. Enter your CRM password to edit.',
                    passwordDescription: 'Confirm your CRM password to edit this verification document.',
                    passwordButtonLabel: 'Verify password and continue',
                    onBiometricAuthenticated: () async {
                      if (!mounted) return;
                      setState(() => _unlocked = true);
                    },
                    onSubmitPassword: _verifyPasswordForEdit,
                  ),
                ] else ...[
                  Text(
                    'Select a document file and tap Save Changes to submit it for verification.',
                    style: TextStyle(color: c.muted, fontSize: 12, height: 1.4),
                  ),
                  const SizedBox(height: 14),
                  _VerificationDocumentPickerCard(
                    badge: badge,
                    title: _isIdentity
                        ? 'Identity Verification'
                        : 'Address Verification',
                    icon: _isIdentity ? LucideIcons.idCard : LucideIcons.house,
                    currentStatus: widget.currentStatus,
                    currentReason: widget.currentReason,
                    hasExistingDocument: widget.hasExistingDocument,
                    selectedPath: _selectedPath,
                    acceptedHint: acceptedHint,
                    picking: _picking,
                    enabled: !_saving,
                    onPick: _handlePickFile,
                    onClear: _selectedPath != null && !_saving
                        ? () => setState(() {
                            _selectedPath = null;
                            _error = null;
                          })
                        : null,
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.redAccent.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: Colors.redAccent.withValues(alpha: 0.4),
                        ),
                      ),
                      child: Text(
                        _error!,
                        style: const TextStyle(
                          color: Colors.redAccent,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            side: BorderSide(color: c.border),
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onPressed: _saving
                              ? null
                              : () => Navigator.pop(context),
                          child: Text(
                            'Cancel',
                            style: TextStyle(
                              color: c.text,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 2,
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: c.accentBlue,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            elevation: 1,
                          ),
                          onPressed: _saving ? null : _handleSave,
                          child: _saving
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Text(
                                  'Save Changes',
                                  style: TextStyle(fontWeight: FontWeight.bold),
                                ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _VerificationDocumentsModal extends StatefulWidget {
  const _VerificationDocumentsModal({
    required this.identityStatus,
    required this.residenceStatus,
    required this.identityReason,
    required this.residenceReason,
    required this.hasIdentityDocument,
    required this.hasResidenceDocument,
    required this.onPickFile,
    required this.onSave,
  });

  final String identityStatus;
  final String residenceStatus;
  final String identityReason;
  final String residenceReason;
  final bool hasIdentityDocument;
  final bool hasResidenceDocument;
  final Future<String?> Function(String documentType) onPickFile;
  final Future<void> Function({String? identityPath, String? residencePath})
  onSave;

  @override
  State<_VerificationDocumentsModal> createState() =>
      _VerificationDocumentsModalState();
}

class _VerificationDocumentsModalState
    extends State<_VerificationDocumentsModal> {
  String? _identityPath;
  String? _residencePath;
  bool _pickingIdentity = false;
  bool _pickingResidence = false;
  bool _saving = false;
  String? _error;

  Future<void> _pickFor(String documentType) async {
    if (_saving || _pickingIdentity || _pickingResidence) return;
    unawaited(AppHaptics.selectionClick());
    setState(() {
      if (documentType == 'identity') {
        _pickingIdentity = true;
      } else {
        _pickingResidence = true;
      }
      _error = null;
    });
    try {
      final path = await widget.onPickFile(documentType);
      if (!mounted) return;
      if (path != null && path.trim().isNotEmpty) {
        setState(() {
          if (documentType == 'identity') {
            _identityPath = path.trim();
          } else {
            _residencePath = path.trim();
          }
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'Unable to select the verification document.');
    } finally {
      if (mounted) {
        setState(() {
          _pickingIdentity = false;
          _pickingResidence = false;
        });
      }
    }
  }

  Future<void> _handleSave() async {
    if ((_identityPath == null || _identityPath!.isEmpty) &&
        (_residencePath == null || _residencePath!.isEmpty)) {
      setState(
        () =>
            _error = 'Please choose at least one document file before saving.',
      );
      return;
    }
    unawaited(AppHaptics.selectionClick());
    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.onSave(
        identityPath: _identityPath,
        residencePath: _residencePath,
      );
      if (mounted) Navigator.pop(context);
    } catch (error) {
      if (!mounted) return;
      final message = error is AuthApiException
          ? error.message
          : 'Unable to upload verification documents.';
      setState(() {
        _saving = false;
        _error = message;
      });
      showAppMessage(message, type: AppFeedbackType.error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = _ProfileColors.of(context);
    return PopScope(
      canPop: !_saving,
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
        ),
        child: Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.85,
          ),
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          decoration: BoxDecoration(
            color: c.card,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            border: Border(top: BorderSide(color: c.border, width: 1.5)),
            boxShadow: c.isDark ? null : _profileSheetShadow,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 44,
                  height: 4,
                  decoration: BoxDecoration(
                    color: c.muted.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: c.blueLight,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: c.blueBorder),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(LucideIcons.shieldCheck, size: 12, color: c.iconBlue),
                    const SizedBox(width: 5),
                    Text(
                      'KYC VERIFICATION',
                      style: TextStyle(
                        color: c.iconBlue,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.9,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Update Verification Documents',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: c.text,
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.3,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Semantics(
                    label: 'Close',
                    button: true,
                    child: InkWell(
                      onTap: _saving ? null : () => Navigator.pop(context),
                      borderRadius: BorderRadius.circular(18),
                      child: Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: c.subCard,
                          shape: BoxShape.circle,
                          border: Border.all(color: c.border),
                        ),
                        child: Icon(LucideIcons.x, color: c.muted, size: 17),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 5),
              Text(
                'Upload or replace your identity and address proof documents, then tap Save Changes.',
                style: TextStyle(color: c.muted, fontSize: 12, height: 1.4),
              ),
              const SizedBox(height: 16),
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _VerificationDocumentPickerCard(
                        badge: 'IDENTITY PROOF',
                        title: 'Identity Verification',
                        icon: LucideIcons.idCard,
                        currentStatus: widget.identityStatus,
                        currentReason: widget.identityReason,
                        hasExistingDocument: widget.hasIdentityDocument,
                        selectedPath: _identityPath,
                        acceptedHint: 'Aadhaar, PAN, passport or driving licence (PDF, JPG, PNG, WEBP)',
                        picking: _pickingIdentity,
                        enabled: !_saving,
                        onPick: () => _pickFor('identity'),
                        onClear: _identityPath != null && !_saving
                            ? () => setState(() {
                                _identityPath = null;
                                _error = null;
                              })
                            : null,
                      ),
                      const SizedBox(height: 14),
                      _VerificationDocumentPickerCard(
                        badge: 'ADDRESS PROOF',
                        title: 'Address Verification',
                        icon: LucideIcons.house,
                        currentStatus: widget.residenceStatus,
                        currentReason: widget.residenceReason,
                        hasExistingDocument: widget.hasResidenceDocument,
                        selectedPath: _residencePath,
                        acceptedHint: 'Bank statement or utility bill (PDF, JPG, PNG, WEBP)',
                        picking: _pickingResidence,
                        enabled: !_saving,
                        onPick: () => _pickFor('residence'),
                        onClear: _residencePath != null && !_saving
                            ? () => setState(() {
                                _residencePath = null;
                                _error = null;
                              })
                            : null,
                      ),
                      const SizedBox(height: 14),
                    ],
                  ),
                ),
              ),
              if (_error != null) ...[
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.redAccent.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: Colors.redAccent.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        LucideIcons.circleAlert,
                        color: Colors.redAccent,
                        size: 16,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _error!,
                          style: const TextStyle(
                            color: Colors.redAccent,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              Divider(color: c.border, height: 1),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        backgroundColor: c.subCard,
                        side: BorderSide(color: c.border),
                        minimumSize: const Size(0, 48),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: _saving ? null : () => Navigator.pop(context),
                      child: Text(
                        'Cancel',
                        style: TextStyle(
                          color: c.text,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: c.accentBlue,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(0, 48),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        elevation: 0,
                      ),
                      onPressed: _saving ? null : _handleSave,
                      child: _saving
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(LucideIcons.check, size: 16),
                                SizedBox(width: 6),
                                Text(
                                  'Save Changes',
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _VerificationDocumentPickerCard extends StatelessWidget {
  const _VerificationDocumentPickerCard({
    required this.badge,
    required this.title,
    required this.icon,
    required this.currentStatus,
    required this.currentReason,
    required this.hasExistingDocument,
    required this.selectedPath,
    required this.acceptedHint,
    required this.picking,
    required this.enabled,
    required this.onPick,
    this.onClear,
  });

  final String badge;
  final String title;
  final IconData icon;
  final String currentStatus;
  final String currentReason;
  final bool hasExistingDocument;
  final String? selectedPath;
  final String acceptedHint;
  final bool picking;
  final bool enabled;
  final VoidCallback onPick;
  final VoidCallback? onClear;

  String get _fileName {
    final path = selectedPath;
    if (path == null || path.isEmpty) return '';
    return path.replaceAll('\\', '/').split('/').last;
  }

  bool get _isImageFile {
    final lower = _fileName.toLowerCase();
    return lower.endsWith('.jpg') ||
        lower.endsWith('.jpeg') ||
        lower.endsWith('.png') ||
        lower.endsWith('.webp');
  }

  @override
  Widget build(BuildContext context) {
    final c = _ProfileColors.of(context);
    final normalized = currentStatus.toLowerCase();
    final approved = normalized == 'approved' || normalized == 'verified';
    final rejected = normalized == 'rejected';
    final pending = normalized == 'pending' || normalized.contains('review');

    final statusFg = approved
        ? c.successText
        : rejected
        ? Colors.redAccent
        : pending
        ? (c.isDark ? const Color(0xFFFBBF24) : const Color(0xFFB45309))
        : c.iconBlue;
    final statusBg = approved
        ? c.greenLight
        : rejected
        ? Colors.redAccent.withValues(alpha: 0.14)
        : pending
        ? (c.isDark ? const Color(0xFF2B2212) : const Color(0xFFFFFBEB))
        : c.blueLight;
    final statusBorder = approved
        ? c.greenBorder
        : rejected
        ? Colors.redAccent.withValues(alpha: 0.4)
        : pending
        ? (c.isDark ? const Color(0xFF6B4F1A) : const Color(0xFFFDE68A))
        : c.blueBorder;

    final cardBorder = selectedPath != null
        ? c.iconBlue
        : rejected
        ? Colors.redAccent.withValues(alpha: 0.45)
        : c.border;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: c.subCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: cardBorder,
          width: selectedPath != null ? 1.4 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: badge == 'ADDRESS PROOF' ? c.goldLight : c.blueLight,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: c.iconBlue, size: 18),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      badge,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: c.iconBlue,
                        fontSize: 9.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.8,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: c.text,
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: statusBg,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: statusBorder),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: statusFg,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      currentStatus,
                      style: TextStyle(
                        color: statusFg,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (currentReason.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: approved
                    ? c.greenLight.withValues(alpha: 0.55)
                    : rejected
                    ? Colors.redAccent.withValues(alpha: 0.10)
                    : c.card,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: approved
                      ? c.greenBorder
                      : rejected
                      ? Colors.redAccent.withValues(alpha: 0.35)
                      : c.border,
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    approved
                        ? LucideIcons.circleCheck
                        : rejected
                        ? LucideIcons.circleAlert
                        : LucideIcons.info,
                    size: 14,
                    color: statusFg,
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      currentReason,
                      style: TextStyle(
                        color: rejected
                            ? (c.isDark
                                  ? const Color(0xFFFCA5A5)
                                  : const Color(0xFFB91C1C))
                            : c.text,
                        fontSize: 11.5,
                        height: 1.35,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 10),
          Material(
            color: c.card,
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              onTap: enabled ? onPick : null,
              borderRadius: BorderRadius.circular(12),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: selectedPath != null ? c.iconBlue : c.border,
                    width: selectedPath != null ? 1.4 : 1,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color: selectedPath != null
                                ? c.greenLight
                                : c.blueLight,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            selectedPath != null
                                ? LucideIcons.fileCheck
                                : LucideIcons.upload,
                            color: selectedPath != null
                                ? c.successText
                                : c.iconBlue,
                            size: 18,
                          ),
                        ),
                        const SizedBox(width: 11),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                selectedPath != null
                                    ? _fileName
                                    : (hasExistingDocument
                                          ? 'Choose replacement document'
                                          : 'Choose verification document'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: c.text,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                selectedPath != null
                                    ? 'Ready to upload · Tap Save Changes'
                                    : acceptedHint,
                                style: TextStyle(
                                  color: selectedPath != null
                                      ? c.successText
                                      : c.muted,
                                  fontSize: 10.5,
                                  height: 1.3,
                                  fontWeight: selectedPath != null
                                      ? FontWeight.w600
                                      : FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        if (onClear != null) ...[
                          InkWell(
                            onTap: onClear,
                            borderRadius: BorderRadius.circular(8),
                            child: Padding(
                              padding: const EdgeInsets.all(4),
                              child: Icon(
                                LucideIcons.x,
                                size: 15,
                                color: c.muted,
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                        ],
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: c.blueLight,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: c.blueBorder),
                          ),
                          child: Text(
                            picking
                                ? 'Opening...'
                                : (selectedPath != null ? 'Change' : 'Browse'),
                            style: TextStyle(
                              color: c.iconBlue,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (selectedPath != null && _isImageFile) ...[
                      const SizedBox(height: 10),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxHeight: 130),
                          child: Image.file(
                            File(selectedPath!),
                            width: double.infinity,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => const SizedBox.shrink(),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Shared biometric-first verification gate with CRM password fallback for
/// viewing or editing protected verification documents.
class _DocumentSecurityAuthGate extends StatefulWidget {
  const _DocumentSecurityAuthGate({
    required this.biometricReason,
    required this.biometricSubtitle,
    required this.biometricCancelledMessage,
    required this.biometricUnavailableMessage,
    required this.passwordDescription,
    required this.passwordButtonLabel,
    required this.onBiometricAuthenticated,
    required this.onSubmitPassword,
    this.biometricSignIn,
  });

  final String biometricReason;
  final String biometricSubtitle;
  final String biometricCancelledMessage;
  final String biometricUnavailableMessage;
  final String passwordDescription;
  final String passwordButtonLabel;
  final Future<void> Function() onBiometricAuthenticated;
  final Future<void> Function(String password) onSubmitPassword;
  final BiometricSignIn? biometricSignIn;

  @override
  State<_DocumentSecurityAuthGate> createState() =>
      _DocumentSecurityAuthGateState();
}

class _DocumentSecurityAuthGateState extends State<_DocumentSecurityAuthGate> {
  final TextEditingController _passwordController = TextEditingController();
  bool _obscurePassword = true;
  bool _loading = false;
  bool _biometricCanUse = false;
  bool _biometricChecking = true;
  bool _showPasswordForm = false;
  int _biometricAttemptId = 0;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        unawaited(_initializeVerification());
      }
    });
  }

  @override
  void dispose() {
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _initializeVerification() async {
    final bio = widget.biometricSignIn ?? BiometricSignIn.instance;
    bool enabled = false;
    bool available = false;
    try {
      enabled = await bio.isEnabled();
      available = enabled ? await bio.isAvailable() : false;
    } catch (_) {
      enabled = false;
      available = false;
    }
    if (!mounted) return;
    final canUse = enabled && available;
    setState(() {
      _biometricCanUse = canUse;
      _biometricChecking = canUse;
      _showPasswordForm = !canUse;
    });
    if (canUse) {
      await _verifyWithBiometrics();
    }
  }

  void _switchToPasswordForm() {
    _biometricAttemptId += 1;
    setState(() {
      _loading = false;
      _biometricChecking = false;
      _showPasswordForm = true;
      _error = null;
    });
  }

  Future<void> _verifyWithBiometrics() async {
    if (_loading && !_biometricChecking) return;
    final attemptId = ++_biometricAttemptId;
    final bio = widget.biometricSignIn ?? BiometricSignIn.instance;

    setState(() {
      _loading = true;
      _biometricChecking = true;
      _showPasswordForm = false;
      _error = null;
    });

    try {
      final hasSigningKey = await bio.isSigningKeyAvailable();
      if (!mounted || attemptId != _biometricAttemptId) return;

      if (hasSigningKey) {
        await AuthApi.instance.verifyBiometricSession(bio.signMessage);
      } else {
        final authenticated = await bio.authenticate(
          localizedReason: widget.biometricReason,
        );
        if (!mounted || attemptId != _biometricAttemptId) return;
        if (!authenticated) {
          setState(() {
            _loading = false;
            _biometricChecking = false;
            _showPasswordForm = true;
            _error = widget.biometricCancelledMessage;
          });
          return;
        }
      }

      if (!mounted || attemptId != _biometricAttemptId) return;
      await widget.onBiometricAuthenticated();
      if (!mounted || attemptId != _biometricAttemptId) return;
      setState(() {
        _loading = false;
        _biometricChecking = false;
      });
    } catch (error) {
      if (!mounted || attemptId != _biometricAttemptId) return;
      setState(() {
        _loading = false;
        _biometricChecking = false;
        _showPasswordForm = true;
        _error = error is AuthApiException && error.message.isNotEmpty
            ? '${error.message} Enter your CRM password to continue.'
            : widget.biometricUnavailableMessage;
      });
    }
  }

  Future<void> _verifyPassword() async {
    final password = _passwordController.text;
    if (password.isEmpty) {
      setState(() => _error = 'Enter your CRM password to continue.');
      return;
    }
    unawaited(AppHaptics.selectionClick());
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await widget.onSubmitPassword(password);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error is AuthApiException && error.message.isNotEmpty
            ? error.message
            : 'Unable to verify your CRM password. Please try again.';
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = _ProfileColors.of(context);
    if (!_showPasswordForm) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: c.card,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: c.border),
        ),
        child: Column(
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: c.blueLight,
                shape: BoxShape.circle,
              ),
              child: Icon(LucideIcons.fingerprint, color: c.iconBlue, size: 26),
            ),
            const SizedBox(height: 12),
            Text(
              'Verifying with biometrics...',
              style: TextStyle(
                color: c.text,
                fontSize: 14.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              widget.biometricSubtitle,
              textAlign: TextAlign.center,
              style: TextStyle(color: c.muted, fontSize: 12, height: 1.4),
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(
                strokeWidth: 2.2,
                color: c.iconBlue,
              ),
            ),
            const SizedBox(height: 14),
            TextButton(
              onPressed: _switchToPasswordForm,
              child: Text(
                'Use CRM password instead',
                style: TextStyle(
                  color: c.iconBlue,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          widget.passwordDescription,
          style: TextStyle(color: c.muted, fontSize: 12, height: 1.4),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _passwordController,
          obscureText: _obscurePassword,
          enabled: !_loading,
          style: TextStyle(color: c.text, fontSize: 13.5),
          cursorColor: c.iconBlue,
          decoration: InputDecoration(
            filled: true,
            fillColor: c.card,
            labelText: 'CRM password',
            labelStyle: TextStyle(color: c.muted),
            prefixIcon: Icon(LucideIcons.lock, color: c.iconBlue),
            suffixIcon: IconButton(
              onPressed: () =>
                  setState(() => _obscurePassword = !_obscurePassword),
              icon: Icon(
                _obscurePassword ? LucideIcons.eye : LucideIcons.eyeOff,
                color: c.muted,
              ),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: c.border),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: c.iconBlue, width: 1.5),
            ),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: 10),
          Text(
            _error!,
            style: const TextStyle(color: Colors.redAccent, fontSize: 12),
          ),
        ],
        if (_biometricCanUse) ...[
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _loading ? null : _verifyWithBiometrics,
              icon: Icon(LucideIcons.fingerprint, size: 17, color: c.iconBlue),
              label: Text(
                'Use Biometrics instead',
                style: TextStyle(
                  color: c.iconBlue,
                  fontWeight: FontWeight.w700,
                ),
              ),
              style: OutlinedButton.styleFrom(
                side: BorderSide(color: c.border),
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
        ],
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton(
            onPressed: _loading ? null : _verifyPassword,
            style: ElevatedButton.styleFrom(
              backgroundColor: c.accentBlue,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 13),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: _loading
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : Text(
                    widget.passwordButtonLabel,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
          ),
        ),
      ],
    );
  }
}

class _DocumentViewerModal extends StatefulWidget {
  const _DocumentViewerModal({
    required this.documentType,
    this.biometricSignIn,
  });

  final String documentType;
  final BiometricSignIn? biometricSignIn;

  @override
  State<_DocumentViewerModal> createState() => _DocumentViewerModalState();
}

class _DocumentViewerModalState extends State<_DocumentViewerModal> {
  Uint8List? _documentBytes;
  String _contentType = '';
  String _fileName = '';

  bool get _isIdentity => widget.documentType == 'identity';

  Future<void> _loadWithBiometrics() async {
    final document = await AuthApi.instance.getSecureProfileDocument(
      documentType: widget.documentType,
      biometricVerified: true,
    );
    if (!mounted) return;
    unawaited(AppHaptics.mediumImpact());
    setState(() {
      _documentBytes = document.bytes;
      _contentType = document.contentType;
      _fileName = document.fileName;
    });
  }

  Future<void> _loadWithPassword(String password) async {
    final document = await AuthApi.instance.getSecureProfileDocument(
      documentType: widget.documentType,
      password: password,
    );
    if (!mounted) return;
    setState(() {
      _documentBytes = document.bytes;
      _contentType = document.contentType;
      _fileName = document.fileName;
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = _ProfileColors.of(context);
    final title = _isIdentity
        ? 'Identity Verification'
        : 'Address Verification';
    final badge = _isIdentity ? 'IDENTITY PROOF' : 'ADDRESS PROOF';
    final bytes = _documentBytes;

    return Container(
      padding: EdgeInsets.fromLTRB(
        20,
        14,
        20,
        MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      decoration: BoxDecoration(
        color: c.subCard,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border(top: BorderSide(color: c.subBorder, width: 1.5)),
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: c.muted.withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Icon(
                  _isIdentity ? LucideIcons.idCard : LucideIcons.house,
                  color: c.accentBlue,
                  size: 20,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          color: c.text,
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        badge,
                        style: TextStyle(
                          color: c.muted,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: Icon(LucideIcons.x, color: c.muted, size: 20),
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (bytes == null)
              _DocumentSecurityAuthGate(
                biometricSignIn: widget.biometricSignIn,
                biometricReason:
                    'Verify your identity to preview this document',
                biometricSubtitle: 'Authenticate with your fingerprint or face ID to unlock this document preview.',
                biometricCancelledMessage: 'Biometric verification was not completed. Enter your CRM password to view.',
                biometricUnavailableMessage: 'Biometric verification unavailable. Enter your CRM password to view.',
                passwordDescription: 'Confirm your CRM password to retrieve this document from the secure backend.',
                passwordButtonLabel: 'Verify password and view',
                onBiometricAuthenticated: _loadWithBiometrics,
                onSubmitPassword: _loadWithPassword,
              )
            else ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: c.card,
                  border: Border.all(color: c.border),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Icon(LucideIcons.fileCheck, color: c.accentBlue, size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _fileName,
                            style: TextStyle(
                              color: c.text,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            _contentType,
                            style: TextStyle(color: c.muted, fontSize: 10),
                          ),
                        ],
                      ),
                    ),
                    Icon(
                      LucideIcons.shieldCheck,
                      color: c.accentBlue,
                      size: 18,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              if (_contentType.startsWith('image/'))
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.memory(bytes, fit: BoxFit.contain),
                )
              else
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: c.card,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: c.border),
                  ),
                  child: Text(
                    _contentType == 'application/pdf'
                        ? 'The PDF was retrieved securely. This app build does not currently include an embedded PDF preview.'
                        : 'The file was retrieved securely, but this file type cannot be previewed in the app.',
                    style: TextStyle(color: c.muted, fontSize: 12, height: 1.4),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _PaymentMethodsTabView extends StatelessWidget {
  const _PaymentMethodsTabView({
    required this.bankName,
    required this.bankAccountNumber,
    required this.bankIfscCode,
    required this.bankBranch,
    required this.bankStatus,
    required this.cryptoWalletAddress,
    required this.cryptoCurrency,
    required this.cryptoStatus,
    required this.onViewBankDetails,
    required this.onEditBankDetails,
    required this.onBankMenuAction,
    required this.onViewCryptoDetails,
    required this.onEditCryptoDetails,
    required this.onCryptoMenuAction,
  });

  final String bankName;
  final String bankAccountNumber;
  final String bankIfscCode;
  final String bankBranch;
  final String bankStatus;

  final String cryptoWalletAddress;
  final String cryptoCurrency;
  final String cryptoStatus;

  final VoidCallback onViewBankDetails;
  final VoidCallback onEditBankDetails;
  final ValueChanged<String> onBankMenuAction;
  final VoidCallback onViewCryptoDetails;
  final VoidCallback onEditCryptoDetails;
  final ValueChanged<String> onCryptoMenuAction;

  @override
  Widget build(BuildContext context) {
    final c = _ProfileColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Payment Methods',
                style: TextStyle(
                  color: c.text,
                  fontSize: 21,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.3,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Manage the destinations used for withdrawals and payouts.',
                style: TextStyle(color: c.muted, fontSize: 12, height: 1.35),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        // Bank and crypto payment cards are displayed one per row.
        Column(
          children: [
            _buildBankCard(context),
            const SizedBox(height: 12),
            _buildCryptoCard(context),
          ],
        ),
        const SizedBox(height: 16),
        _buildSecurityFooter(context),
      ],
    );
  }

  Widget _buildBankCard(BuildContext context) {
    final c = _ProfileColors.of(context);
    return _paymentGridCard(
      context,
      icon: LucideIcons.landmark,
      iconColor: c.iconBlue,
      title: 'Bank Account',
      status: bankStatus,
      description: 'Bank-based withdrawals and payouts',
      details: [
        _paymentGridDetail(context, 'Bank', bankName),
        _paymentGridDetail(context, 'Account', bankAccountNumber),
        _paymentGridDetail(context, 'IFSC', bankIfscCode),
        _paymentGridDetail(context, 'Branch', bankBranch),
      ],
      onView: onViewBankDetails,
      onEdit: onEditBankDetails,
      onMenu: onBankMenuAction,
    );
  }

  Widget _buildCryptoCard(BuildContext context) {
    return _paymentGridCard(
      context,
      icon: LucideIcons.wallet,
      iconColor: _profileGold,
      title: 'Crypto Wallet',
      status: cryptoStatus,
      description: 'Digital asset withdrawal destination',
      details: [
        _paymentGridDetail(context, 'Wallet', cryptoWalletAddress),
        _paymentGridDetail(context, 'Currency', cryptoCurrency),
      ],
      onView: onViewCryptoDetails,
      onEdit: onEditCryptoDetails,
      onMenu: onCryptoMenuAction,
    );
  }

  Widget _paymentGridCard(
    BuildContext context, {
    required IconData icon,
    required Color iconColor,
    required String title,
    required String status,
    required String description,
    required List<Widget> details,
    required VoidCallback onView,
    required VoidCallback onEdit,
    required ValueChanged<String> onMenu,
  }) {
    final c = _ProfileColors.of(context);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: c.border),
        boxShadow: _profileShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: c.blueLight,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: iconColor, size: 18),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: c.text,
                    fontSize: 14,
                    height: 1.2,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              _connectedBadge(context, status),
              _buildEllipsisMenu(context, onMenu),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            description,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: c.muted, fontSize: 10, height: 1.3),
          ),
          const SizedBox(height: 9),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: details,
          ),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: onView,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: c.iconBlue,
                    side: BorderSide(color: c.blueBorder),
                    padding: const EdgeInsets.symmetric(
                      vertical: 10,
                      horizontal: 6,
                    ),
                    minimumSize: const Size(0, 40),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(9),
                    ),
                  ),
                  child: const Text(
                    'View details',
                    maxLines: 1,
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ElevatedButton(
                  onPressed: onEdit,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: c.accentBlue,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      vertical: 10,
                      horizontal: 6,
                    ),
                    minimumSize: const Size(0, 40),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(9),
                    ),
                  ),
                  child: const Text(
                    'Edit details',
                    maxLines: 1,
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _paymentGridDetail(BuildContext context, String label, String value) {
    final c = _ProfileColors.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          SizedBox(
            width: 88,
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: c.muted,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              value.trim().isEmpty ? '—' : value,
              maxLines: 1,
              textAlign: TextAlign.right,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: c.text,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSecurityFooter(BuildContext context) {
    final c = _ProfileColors.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: c.border, width: 1.2),
        boxShadow: _profileShadow,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: c.subCard,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: c.blueBorder),
            ),
            child: Icon(LucideIcons.shieldCheck, color: c.accentBlue, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Keep your destinations up to date.',
                  style: TextStyle(
                    color: c.text,
                    fontSize: 12.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Always double-check account and wallet details before saving changes.',
                  style: TextStyle(
                    color: c.muted,
                    fontSize: 11.5,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _connectedBadge(BuildContext context, String status) {
    final c = _ProfileColors.of(context);
    final normalized = status.toLowerCase();
    final approved =
        normalized == 'approved' ||
        normalized == 'verified' ||
        normalized == 'connected';
    final rejected = normalized == 'rejected' || normalized == 'failed';
    final foreground = approved
        ? c.successText
        : (rejected ? Colors.redAccent : c.iconBlue);
    final background = approved ? c.greenLight : c.blueLight;
    final border = approved ? c.greenBorder : c.blueBorder;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              color: foreground,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 5),
          Text(
            status,
            style: TextStyle(
              color: foreground,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEllipsisMenu(
    BuildContext context,
    ValueChanged<String> onAction,
  ) {
    final c = _ProfileColors.of(context);
    return PopupMenuButton<String>(
      icon: Icon(
        LucideIcons.ellipsis,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
        size: 20,
      ),
      tooltip: 'Options',
      color: Theme.of(context).colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Theme.of(context).dividerColor),
      ),
      onSelected: onAction,
      itemBuilder: (context) => [
        PopupMenuItem(
          value: 'refresh',
          child: Row(
            children: [
              Icon(LucideIcons.refreshCw, size: 16, color: c.accentBlue),
              const SizedBox(width: 10),
              Text(
                'Refresh status',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurface,
                  fontSize: 13,
                ),
              ),
            ],
          ),
        ),
        PopupMenuItem(
          value: 'copy',
          child: Row(
            children: [
              Icon(
                LucideIcons.copy,
                size: 16,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 10),
              Text(
                'Copy details',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurface,
                  fontSize: 13,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// ------------------------------------------
// PAYMENT METHOD MODALS
// ------------------------------------------

class _PaymentDetailItem {
  const _PaymentDetailItem({
    required this.label,
    required this.value,
    this.copyable = false,
  });

  final String label;
  final String value;
  final bool copyable;
}

class _PaymentDestinationDetailsModal extends StatelessWidget {
  const _PaymentDestinationDetailsModal({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.iconColor,
    required this.iconBgColor,
    required this.status,
    required this.details,
    required this.onEdit,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final Color iconColor;
  final Color iconBgColor;
  final String status;
  final List<_PaymentDetailItem> details;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final c = _ProfileColors.of(context);
    final normalizedStatus = status.toLowerCase();
    final approved =
        normalizedStatus == 'approved' ||
        normalizedStatus == 'verified' ||
        normalizedStatus == 'connected';
    final rejected =
        normalizedStatus == 'rejected' || normalizedStatus == 'failed';
    final statusColor = approved
        ? c.successText
        : (rejected ? Colors.redAccent : c.iconBlue);
    final statusBackground = approved ? c.greenLight : c.blueLight;
    final statusBorder = approved ? c.greenBorder : c.blueBorder;
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border(top: BorderSide(color: c.border, width: 1.5)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Drag handle
          Center(
            child: Container(
              width: 44,
              height: 4,
              decoration: BoxDecoration(
                color: c.muted.withValues(alpha: 0.3),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Header Row
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: iconBgColor,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: iconColor, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        color: c.text,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(color: c.muted, fontSize: 12),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: statusBackground,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: statusBorder),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 5,
                      height: 5,
                      decoration: BoxDecoration(
                        color: statusColor,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      status,
                      style: TextStyle(
                        color: statusColor,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),

          // Details List
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: c.subCard,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: c.subBorder),
            ),
            child: Column(
              children: [
                for (var i = 0; i < details.length; i++) ...[
                  if (i > 0)
                    Divider(color: c.subBorder, height: 16, thickness: 1),
                  _modalDetailRow(context, details[i]),
                ],
              ],
            ),
          ),
          const SizedBox(height: 20),

          // Action Buttons
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    side: BorderSide(color: c.border),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: () => Navigator.pop(context),
                  child: Text(
                    'Close',
                    style: TextStyle(
                      color: c.text,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: c.accentBlue,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    elevation: 1,
                  ),
                  onPressed: onEdit,
                  icon: const Icon(LucideIcons.penLine, size: 16),
                  label: const Text(
                    'Edit Details',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _modalDetailRow(BuildContext context, _PaymentDetailItem item) {
    final c = _ProfileColors.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          flex: 2,
          child: Text(
            item.label,
            style: TextStyle(
              color: c.muted,
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          flex: 3,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Flexible(
                child: Text(
                  item.value,
                  textAlign: TextAlign.end,
                  style: TextStyle(
                    color: c.text,
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              if (item.copyable) ...[
                const SizedBox(width: 6),
                AppCopyButton(
                  value: item.value,
                  label: item.label,
                  size: 14,
                  padding: const EdgeInsets.all(4),
                  color: c.accentBlue,
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _EditBankDestinationModal extends StatefulWidget {
  const _EditBankDestinationModal({
    required this.currentBankName,
    required this.currentAccountNumber,
    required this.currentIfscCode,
    required this.currentBranchName,
    required this.onSave,
  });

  final String currentBankName;
  final String currentAccountNumber;
  final String currentIfscCode;
  final String currentBranchName;
  final Future<void> Function(
    String name,
    String accountNumber,
    String ifsc,
    String branch,
  )
  onSave;

  @override
  State<_EditBankDestinationModal> createState() =>
      _EditBankDestinationModalState();
}

class _EditBankDestinationModalState extends State<_EditBankDestinationModal> {
  late final TextEditingController _nameController;
  late final TextEditingController _accountController;
  late final TextEditingController _ifscController;
  late final TextEditingController _branchController;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(
      text: widget.currentBankName == '—' ? '' : widget.currentBankName,
    );
    _accountController = TextEditingController(
      text: widget.currentAccountNumber == '—'
          ? ''
          : widget.currentAccountNumber,
    );
    _ifscController = TextEditingController(
      text: widget.currentIfscCode == '—' ? '' : widget.currentIfscCode,
    );
    _branchController = TextEditingController(
      text: widget.currentBranchName == '—' ? '' : widget.currentBranchName,
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    _accountController.dispose();
    _ifscController.dispose();
    _branchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = _ProfileColors.of(context);
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.9,
        ),
        decoration: BoxDecoration(
          color: c.card,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          border: Border(top: BorderSide(color: c.border, width: 1.5)),
          boxShadow: _profileSheetShadow,
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              decoration: const BoxDecoration(color: _profileNavy),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Bank Details',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  IconButton(
                    onPressed: _saving ? null : () => Navigator.pop(context),
                    icon: const Icon(
                      LucideIcons.x,
                      color: Colors.white,
                      size: 18,
                    ),
                  ),
                ],
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: c.blueLight,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(
                            LucideIcons.landmark,
                            color: c.accentBlue,
                            size: 22,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Bank payout information',
                                style: TextStyle(
                                  color: c.text,
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                'Updates are submitted for admin approval.',
                                style: TextStyle(color: c.muted, fontSize: 12),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Divider(color: c.border, thickness: 1, height: 1),
                    const SizedBox(height: 16),
                    _inputField(
                      label: 'Bank name',
                      controller: _nameController,
                    ),
                    const SizedBox(height: 14),
                    _inputField(
                      label: 'Account number',
                      controller: _accountController,
                      keyboardType: TextInputType.number,
                    ),
                    const SizedBox(height: 14),
                    _inputField(
                      label: 'IFSC code',
                      controller: _ifscController,
                      textCapitalization: TextCapitalization.characters,
                    ),
                    const SizedBox(height: 14),
                    _inputField(
                      label: 'Branch name',
                      controller: _branchController,
                    ),
                    const SizedBox(height: 18),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: c.blueLight,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: c.blueBorder, width: 1),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            LucideIcons.shieldCheck,
                            color: c.accentBlue,
                            size: 18,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'The backend does not accept an account-holder field. Use the registered account holder details when submitting.',
                              style: TextStyle(
                                color: c.isDark
                                    ? c.accentBlue
                                    : _profileBlueDark,
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _profileBlue,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          elevation: 1,
                        ),
                        onPressed: _saving ? null : _handleSave,
                        child: _saving
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Text(
                                'Submit bank details',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _handleSave() async {
    final name = _nameController.text.trim();
    final account = _accountController.text.trim();
    if (name.isEmpty || account.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Bank name and account number are required.'),
        ),
      );
      return;
    }
    unawaited(AppHaptics.selectionClick());
    setState(() => _saving = true);
    try {
      await widget.onSave(
        name,
        account,
        _ifscController.text.trim(),
        _branchController.text.trim(),
      );
      if (mounted) Navigator.pop(context);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              error is AuthApiException
                  ? error.message
                  : 'Unable to submit bank details.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _inputField({
    required String label,
    required TextEditingController controller,
    TextInputType? keyboardType,
    TextCapitalization textCapitalization = TextCapitalization.none,
  }) {
    final c = _ProfileColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            color: c.muted,
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 6),
        TextField(
          controller: controller,
          keyboardType: keyboardType,
          textCapitalization: textCapitalization,
          cursorColor: c.accentBlue,
          style: TextStyle(
            color: c.text,
            fontSize: 14,
            fontWeight: FontWeight.w500,
          ),
          decoration: InputDecoration(
            isDense: true,
            filled: true,
            fillColor: c.subCard,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 12,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide(color: c.border),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide(color: c.border),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide(color: c.accentBlue, width: 1.5),
            ),
          ),
        ),
      ],
    );
  }
}

class _EditCryptoDestinationModal extends StatefulWidget {
  const _EditCryptoDestinationModal({
    required this.currentWalletAddress,
    required this.currentCurrency,
    required this.onSave,
  });

  final String currentWalletAddress;
  final String currentCurrency;
  final Future<void> Function(String address, String currency) onSave;

  @override
  State<_EditCryptoDestinationModal> createState() =>
      _EditCryptoDestinationModalState();
}

class _EditCryptoDestinationModalState
    extends State<_EditCryptoDestinationModal> {
  late final TextEditingController _addressController;
  late final TextEditingController _currencyController;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _addressController = TextEditingController(
      text: widget.currentWalletAddress == '—'
          ? ''
          : widget.currentWalletAddress,
    );
    _currencyController = TextEditingController(
      text: widget.currentCurrency == '—' ? '' : widget.currentCurrency,
    );
  }

  @override
  void dispose() {
    _addressController.dispose();
    _currencyController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = _ProfileColors.of(context);
    return Container(
      padding: EdgeInsets.fromLTRB(
        20,
        16,
        20,
        MediaQuery.of(context).viewInsets.bottom + 28,
      ),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border(top: BorderSide(color: c.border, width: 1.5)),
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 44,
                height: 4,
                decoration: BoxDecoration(
                  color: c.muted.withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Edit Crypto Wallet',
              style: TextStyle(
                color: c.text,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Update the wallet address and currency. Changes require admin approval.',
              style: TextStyle(color: c.muted, fontSize: 12),
            ),
            const SizedBox(height: 18),
            _inputField(
              label: 'Wallet Address',
              controller: _addressController,
            ),
            const SizedBox(height: 12),
            _inputField(
              label: 'Currency',
              controller: _currencyController,
              textCapitalization: TextCapitalization.characters,
            ),
            const SizedBox(height: 22),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(color: c.border),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: _saving ? null : () => Navigator.pop(context),
                    child: Text(
                      'Cancel',
                      style: TextStyle(
                        color: c.text,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: c.accentBlue,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      elevation: 1,
                    ),
                    onPressed: _saving ? null : _handleSave,
                    child: _saving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Text(
                            'Submit Changes',
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _handleSave() async {
    final address = _addressController.text.trim();
    final currency = _currencyController.text.trim();
    if (address.isEmpty || currency.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Wallet address and currency are required.'),
        ),
      );
      return;
    }
    unawaited(AppHaptics.selectionClick());
    setState(() => _saving = true);
    try {
      await widget.onSave(address, currency);
      if (mounted) Navigator.pop(context);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              error is AuthApiException
                  ? error.message
                  : 'Unable to submit crypto details.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _inputField({
    required String label,
    required TextEditingController controller,
    TextInputType? keyboardType,
    TextCapitalization textCapitalization = TextCapitalization.none,
  }) {
    final c = _ProfileColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            color: c.muted,
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 6),
        TextField(
          controller: controller,
          keyboardType: keyboardType,
          textCapitalization: textCapitalization,
          cursorColor: c.accentBlue,
          style: TextStyle(color: c.text, fontSize: 14),
          decoration: InputDecoration(
            isDense: true,
            filled: true,
            fillColor: c.subCard,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 12,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide(color: c.border),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide(color: c.border),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide(color: c.accentBlue, width: 1.5),
            ),
          ),
        ),
      ],
    );
  }
}

/// Compact selectable option used by the profile-banner theme sheet.
class _EditPersonalDetailsModal extends StatefulWidget {
  const _EditPersonalDetailsModal({
    required this.initialName,
    required this.initialEmail,
    required this.initialPhone,
    required this.initialDob,
    required this.initialAddress,
    required this.initialCity,
    required this.initialState,
    required this.initialCountry,
    required this.initialZipCode,
    required this.identityStatus,
    required this.residenceStatus,
    required this.onSave,
  });

  final String initialName;
  final String initialEmail;
  final String initialPhone;
  final String initialDob;
  final String initialAddress;
  final String initialCity;
  final String initialState;
  final String initialCountry;
  final String initialZipCode;
  final String identityStatus;
  final String residenceStatus;
  final Future<void> Function({
    required String phone,
    required String dob,
    required String address,
    required String city,
    required String state,
    required String country,
    required String zipCode,
  })
  onSave;

  @override
  State<_EditPersonalDetailsModal> createState() =>
      _EditPersonalDetailsModalState();
}

class _EditPersonalDetailsModalState extends State<_EditPersonalDetailsModal> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _emailCtrl;
  late final TextEditingController _phoneCtrl;
  late final TextEditingController _dobCtrl;
  late final TextEditingController _addressCtrl;
  late final TextEditingController _cityCtrl;
  late final TextEditingController _stateCtrl;
  late final TextEditingController _countryCtrl;
  late final TextEditingController _zipCtrl;
  bool _saving = false;
  String? _sheetError;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.initialName);
    _emailCtrl = TextEditingController(text: widget.initialEmail);
    _phoneCtrl = TextEditingController(text: widget.initialPhone);
    _dobCtrl = TextEditingController(text: widget.initialDob);
    _addressCtrl = TextEditingController(text: widget.initialAddress);
    _cityCtrl = TextEditingController(text: widget.initialCity);
    _stateCtrl = TextEditingController(text: widget.initialState);
    _countryCtrl = TextEditingController(text: widget.initialCountry);
    _zipCtrl = TextEditingController(text: widget.initialZipCode);
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _phoneCtrl.dispose();
    _dobCtrl.dispose();
    _addressCtrl.dispose();
    _cityCtrl.dispose();
    _stateCtrl.dispose();
    _countryCtrl.dispose();
    _zipCtrl.dispose();
    super.dispose();
  }

  void _closeSheet() {
    if (_saving) return;
    FocusScope.of(context).unfocus();
    Navigator.pop(context);
  }

  Future<void> _handleSave() async {
    unawaited(AppHaptics.selectionClick());
    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _sheetError = null;
    });
    try {
      await widget.onSave(
        phone: _phoneCtrl.text.trim(),
        dob: _dobCtrl.text.trim(),
        address: _addressCtrl.text.trim(),
        city: _cityCtrl.text.trim(),
        state: _stateCtrl.text.trim(),
        country: _countryCtrl.text.trim(),
        zipCode: _zipCtrl.text.trim(),
      );
      if (mounted) Navigator.pop(context);
    } catch (error) {
      final message = error is AuthApiException
          ? error.message
          : 'Unable to update profile information.';
      if (mounted) {
        setState(() {
          _saving = false;
          _sheetError = message;
        });
        showAppMessage(message, type: AppFeedbackType.error);
      }
    }
  }

  Widget _inputField({
    required _ProfileColors colors,
    required TextEditingController controller,
    required String label,
    required IconData icon,
    int maxLines = 1,
    TextInputType? keyboardType,
    TextCapitalization textCapitalization = TextCapitalization.none,
    bool readOnly = false,
  }) {
    final fillColor = readOnly
        ? (colors.isDark ? const Color(0xFF0D1829) : const Color(0xFFF1F5F9))
        : (colors.isDark ? const Color(0xFF101D31) : const Color(0xFFF8FAFC));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            color: colors.muted,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 6),
        TextField(
          controller: controller,
          readOnly: readOnly,
          maxLines: maxLines,
          keyboardType: keyboardType,
          textCapitalization: textCapitalization,
          cursorColor: colors.iconBlue,
          style: TextStyle(
            color: readOnly ? colors.muted : colors.text,
            fontSize: 13,
            fontWeight: FontWeight.w500,
          ),
          decoration: InputDecoration(
            isDense: true,
            filled: true,
            fillColor: fillColor,
            prefixIcon: Icon(
              icon,
              color: readOnly ? colors.muted : colors.iconBlue,
              size: 18,
            ),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 12,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: colors.border),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: colors.border),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(
                color: readOnly ? colors.border : colors.iconBlue,
                width: readOnly ? 1.0 : 1.5,
              ),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = _ProfileColors.of(context);
    return PopScope(
      canPop: !_saving,
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
        ),
        child: Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.85,
          ),
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          decoration: BoxDecoration(
            color: c.card,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            border: Border(top: BorderSide(color: c.border, width: 1.5)),
            boxShadow: c.isDark ? null : _profileSheetShadow,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 44,
                  height: 4,
                  decoration: BoxDecoration(
                    color: c.muted.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Edit Personal Details',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: c.text,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Semantics(
                    label: 'Close',
                    button: true,
                    child: IconButton(
                      onPressed: _saving ? null : _closeSheet,
                      icon: Icon(LucideIcons.x, color: c.muted, size: 20),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                'Update the personal information supported by your verified account.',
                style: TextStyle(color: c.muted, fontSize: 12),
              ),
              const SizedBox(height: 16),
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    children: [
                      _inputField(
                        colors: c,
                        controller: _nameCtrl,
                        label: 'Registered Name (read-only)',
                        icon: LucideIcons.user,
                        readOnly: true,
                      ),
                      const SizedBox(height: 12),
                      _inputField(
                        colors: c,
                        controller: _emailCtrl,
                        label: 'Registered Email (read-only)',
                        icon: LucideIcons.mail,
                        keyboardType: TextInputType.emailAddress,
                        readOnly: true,
                      ),
                      const SizedBox(height: 12),
                      _inputField(
                        colors: c,
                        controller: _phoneCtrl,
                        label: 'Phone Number',
                        icon: LucideIcons.phone,
                        keyboardType: TextInputType.phone,
                      ),
                      const SizedBox(height: 12),
                      _inputField(
                        colors: c,
                        controller: _dobCtrl,
                        label: 'Date of Birth (DD-MM-YYYY)',
                        icon: LucideIcons.calendar,
                        keyboardType: TextInputType.datetime,
                      ),
                      const SizedBox(height: 12),
                      _inputField(
                        colors: c,
                        controller: _addressCtrl,
                        label: 'Residential Address',
                        icon: LucideIcons.home,
                        maxLines: 2,
                      ),
                      const SizedBox(height: 12),
                      _inputField(
                        colors: c,
                        controller: _cityCtrl,
                        label: 'City',
                        icon: LucideIcons.mapPin,
                      ),
                      const SizedBox(height: 12),
                      _inputField(
                        colors: c,
                        controller: _stateCtrl,
                        label: 'State',
                        icon: LucideIcons.map,
                      ),
                      const SizedBox(height: 12),
                      _inputField(
                        colors: c,
                        controller: _countryCtrl,
                        label: 'Country',
                        icon: LucideIcons.globe,
                      ),
                      const SizedBox(height: 12),
                      _inputField(
                        colors: c,
                        controller: _zipCtrl,
                        label: 'ZIP / Postal Code',
                        icon: LucideIcons.mail,
                      ),
                      const SizedBox(height: 14),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: c.blueLight,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: c.blueBorder),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              LucideIcons.shieldCheck,
                              color: c.iconBlue,
                              size: 18,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Verification Documents (Next Step)',
                                    style: TextStyle(
                                      color: c.text,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Identity: ${widget.identityStatus} · Address: ${widget.residenceStatus}',
                                    style: TextStyle(
                                      color: c.muted,
                                      fontSize: 11,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),
                    ],
                  ),
                ),
              ),
              if (_sheetError != null) ...[
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.redAccent.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: Colors.redAccent.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Text(
                    _sheetError!,
                    style: const TextStyle(
                      color: Colors.redAccent,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        side: BorderSide(color: c.border),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: _saving ? null : _closeSheet,
                      child: Text(
                        'Cancel',
                        style: TextStyle(
                          color: c.text,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: c.accentBlue,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        elevation: 1,
                      ),
                      onPressed: _saving ? null : _handleSave,
                      child: _saving
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Text(
                              'Save Changes',
                              style: TextStyle(fontWeight: FontWeight.bold),
                            ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

List<Color> _bannerGradientColorsForTheme(String theme) {
  switch (theme) {
    case 'Deep Ocean Aurora':
      return const [Color(0xFF041C32), Color(0xFF0A4D68), Color(0xFF088395)];
    case 'Astral Cyber Gold':
      return const [Color(0xFF1A1423), Color(0xFF4B2E1E), Color(0xFFB57B1C)];
    case 'Cosmic Landscape':
    default:
      return const [Color(0xFF091A33), Color(0xFF0B2B60), Color(0xFF154C89)];
  }
}

/// Shared cover artwork supporting preset gradient themes and custom files.
class _ProfileBannerArtwork extends StatelessWidget {
  const _ProfileBannerArtwork({
    required this.theme,
    this.imagePath,
    this.showDecorations = true,
  });

  final String theme;
  final String? imagePath;
  final bool showDecorations;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: _bannerGradientColorsForTheme(theme),
            ),
          ),
        ),
        if (imagePath != null)
          Image.file(
            File(imagePath!),
            fit: BoxFit.cover,
            alignment: Alignment.center,
            gaplessPlayback: true,
            errorBuilder: (context, error, stackTrace) {
              debugPrint('Profile cover image render error: $error');
              return const SizedBox.shrink();
            },
          ),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0x2607182F), Color(0x9907182F)],
            ),
          ),
        ),
        if (showDecorations) ...[
          Positioned(
            right: -34,
            top: -70,
            child: Container(
              width: 176,
              height: 176,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: Colors.white.withValues(alpha: .10),
                  width: 22,
                ),
              ),
            ),
          ),
          Positioned(
            left: 18,
            bottom: 12,
            child: Container(
              width: 58,
              height: 2,
              decoration: BoxDecoration(
                color: _profileGold,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// Shared circular avatar renderer for header, preview dialog, and edit sheets.
class _ProfileAvatarVisual extends StatelessWidget {
  const _ProfileAvatarVisual({
    super.key,
    required this.name,
    required this.backgroundColor,
    required this.size,
    this.imagePath,
    this.borderColor = Colors.white,
    this.borderWidth = 3.5,
    this.initialFontSize,
  });

  final String name;
  final Color backgroundColor;
  final double size;
  final String? imagePath;
  final Color borderColor;
  final double borderWidth;
  final double? initialFontSize;

  @override
  Widget build(BuildContext context) {
    final trimmed = name.trim();
    final initial = trimmed.isNotEmpty && trimmed != '—'
        ? trimmed[0].toUpperCase()
        : 'U';
    final fontSize = initialFontSize ?? (size * 0.41);

    Widget buildFallback() => Center(
      child: Text(
        initial,
        style: TextStyle(
          color: Colors.white,
          fontSize: fontSize,
          fontWeight: FontWeight.w800,
        ),
      ),
    );

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: backgroundColor,
        shape: BoxShape.circle,
        border: borderWidth > 0
            ? Border.all(color: borderColor, width: borderWidth)
            : null,
        boxShadow: const [
          BoxShadow(
            color: Color(0x2607182F),
            blurRadius: 10,
            offset: Offset(0, 3),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: imagePath != null
          ? Image.file(
              File(imagePath!),
              fit: BoxFit.cover,
              gaplessPlayback: true,
              errorBuilder: (_, _, _) => buildFallback(),
            )
          : buildFallback(),
    );
  }
}

/// Compact live profile + banner header preview card shared by preview and edit modals.
class _ProfileHeaderPreviewCard extends StatelessWidget {
  const _ProfileHeaderPreviewCard({
    required this.name,
    required this.email,
    required this.bannerTheme,
    required this.avatarBg,
    this.bannerImagePath,
    this.profileImagePath,
    this.badgeLabel,
  });

  final String name;
  final String email;
  final String bannerTheme;
  final Color avatarBg;
  final String? bannerImagePath;
  final String? profileImagePath;
  final String? badgeLabel;

  @override
  Widget build(BuildContext context) {
    final c = _ProfileColors.of(context);
    const coverHeight = 82.0;
    const avatarSize = 54.0;

    return Container(
      height: 146,
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: c.border),
        boxShadow: c.isDark ? null : _profileShadow,
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: coverHeight,
            child: _ProfileBannerArtwork(
              theme: bannerTheme,
              imagePath: bannerImagePath,
            ),
          ),
          if (badgeLabel != null)
            Positioned(
              top: 8,
              right: 8,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.25),
                  ),
                ),
                child: Text(
                  badgeLabel!,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.2,
                  ),
                ),
              ),
            ),
          Positioned(
            left: 14,
            top: coverHeight - 24,
            child: _ProfileAvatarVisual(
              name: name,
              backgroundColor: avatarBg,
              imagePath: profileImagePath,
              size: avatarSize,
              borderColor: c.card,
              borderWidth: 3,
              initialFontSize: 22,
            ),
          ),
          Positioned(
            left: 14 + avatarSize + 12,
            right: 12,
            top: coverHeight + 8,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: c.text,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  email,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: c.muted,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Interactive full-screen lightbox for inspecting both profile photo and banner.
class _ProfileMediaPreviewDialog extends StatefulWidget {
  const _ProfileMediaPreviewDialog({
    required this.initialIsBanner,
    required this.name,
    required this.email,
    required this.avatarBg,
    required this.bannerTheme,
    this.profileImagePath,
    this.bannerImagePath,
  });

  final bool initialIsBanner;
  final String name;
  final String email;
  final Color avatarBg;
  final String bannerTheme;
  final String? profileImagePath;
  final String? bannerImagePath;

  @override
  State<_ProfileMediaPreviewDialog> createState() =>
      _ProfileMediaPreviewDialogState();
}

class _ProfileMediaPreviewDialogState extends State<_ProfileMediaPreviewDialog>
    with SingleTickerProviderStateMixin {
  static const double _minAvatarZoom = 0.5;
  static const double _maxAvatarZoom = 4.0;
  static const double _doubleTapAvatarZoom = 2.2;

  late bool _showingBanner;
  final TransformationController _avatarTransformController =
      TransformationController();
  late final AnimationController _avatarZoomAnimController;
  Animation<Matrix4>? _avatarZoomAnimation;
  Offset? _avatarDoubleTapPosition;

  @override
  void initState() {
    super.initState();
    _showingBanner = widget.initialIsBanner;
    _avatarZoomAnimController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 180),
    )..addListener(() {
        final anim = _avatarZoomAnimation;
        if (anim != null) {
          _avatarTransformController.value = anim.value;
        }
      });
  }

  @override
  void dispose() {
    _avatarZoomAnimController.dispose();
    _avatarTransformController.dispose();
    super.dispose();
  }

  void _animateAvatarTransform(Matrix4 target) {
    _avatarZoomAnimation = Matrix4Tween(
      begin: _avatarTransformController.value.clone(),
      end: target,
    ).animate(
      CurvedAnimation(
        parent: _avatarZoomAnimController,
        curve: Curves.easeOutCubic,
      ),
    );
    _avatarZoomAnimController.forward(from: 0);
  }

  double _avatarScale(Matrix4 matrix) => matrix.storage[0].abs();

  Matrix4 _buildAvatarZoomMatrix({
    required double targetScale,
    required Size viewportSize,
    required Offset defaultFocalPoint,
    Offset? focalPoint,
  }) {
    final clampedScale = targetScale.clamp(_minAvatarZoom, _maxAvatarZoom);
    if ((clampedScale - 1.0).abs() < 0.001) {
      return Matrix4.identity();
    }
    final current = _avatarTransformController.value;
    final currentScale = _avatarScale(current).clamp(
      _minAvatarZoom,
      _maxAvatarZoom,
    );
    final currentTranslation = current.getTranslation();
    final focus = focalPoint ?? defaultFocalPoint;
    final childX = (focus.dx - currentTranslation.x) / currentScale;
    final childY = (focus.dy - currentTranslation.y) / currentScale;
    final boundX = viewportSize.width * (1 - clampedScale);
    final boundY = viewportSize.height * (1 - clampedScale);
    final minX = boundX < 0 ? boundX : 0.0;
    final maxX = boundX > 0 ? boundX : 0.0;
    final minY = boundY < 0 ? boundY : 0.0;
    final maxY = boundY > 0 ? boundY : 0.0;
    final tx = (focus.dx - clampedScale * childX).clamp(minX, maxX);
    final ty = (focus.dy - clampedScale * childY).clamp(minY, maxY);
    return Matrix4.diagonal3Values(clampedScale, clampedScale, 1.0)
      ..setTranslationRaw(tx, ty, 0.0);
  }

  void _stepAvatarZoom(
    double delta, {
    required Size viewportSize,
    required Offset circleCenter,
  }) {
    unawaited(AppHaptics.selectionClick());
    final currentScale = _avatarScale(
      _avatarTransformController.value,
    ).clamp(_minAvatarZoom, _maxAvatarZoom);
    final targetScale = ((currentScale + delta) * 2).roundToDouble() / 2;
    _animateAvatarTransform(
      _buildAvatarZoomMatrix(
        targetScale: targetScale,
        viewportSize: viewportSize,
        defaultFocalPoint: circleCenter,
      ),
    );
  }

  void _toggleAvatarZoom({
    required Size viewportSize,
    required Offset circleCenter,
  }) {
    unawaited(AppHaptics.selectionClick());
    final currentScale = _avatarScale(_avatarTransformController.value);
    if ((currentScale - 1.0).abs() > 0.05) {
      _animateAvatarTransform(Matrix4.identity());
    } else {
      _animateAvatarTransform(
        _buildAvatarZoomMatrix(
          targetScale: _doubleTapAvatarZoom,
          viewportSize: viewportSize,
          defaultFocalPoint: circleCenter,
          focalPoint: _avatarDoubleTapPosition,
        ),
      );
    }
  }

  Widget _zoomControlButton({
    required Key key,
    required IconData icon,
    required String tooltip,
    required bool enabled,
    required VoidCallback onPressed,
  }) {
    return IconButton(
      key: key,
      tooltip: tooltip,
      onPressed: enabled ? onPressed : null,
      constraints: const BoxConstraints.tightFor(width: 32, height: 32),
      padding: EdgeInsets.zero,
      visualDensity: VisualDensity.compact,
      icon: Icon(
        icon,
        size: 16,
        color: enabled ? Colors.white : Colors.white.withValues(alpha: 0.32),
      ),
    );
  }

  Widget _modeTab({
    required String label,
    required IconData icon,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: () {
        unawaited(AppHaptics.selectionClick());
        onTap();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 14,
              color: selected ? _profileNavy : Colors.white70,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: selected ? _profileNavy : Colors.white70,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final avatarPreviewSize = (screenWidth * 0.62).clamp(180.0, 260.0);

    return Material(
      color: Colors.transparent,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
          child: Column(
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.18),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _modeTab(
                          label: 'Profile',
                          icon: LucideIcons.userRound,
                          selected: !_showingBanner,
                          onTap: () => setState(() => _showingBanner = false),
                        ),
                        _modeTab(
                          label: 'Banner',
                          icon: LucideIcons.image,
                          selected: _showingBanner,
                          onTap: () => setState(() => _showingBanner = true),
                        ),
                      ],
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    tooltip: 'Close preview',
                    onPressed: () => Navigator.of(context).pop(),
                    style: IconButton.styleFrom(
                      backgroundColor: Colors.white.withValues(alpha: 0.12),
                    ),
                    icon: const Icon(
                      LucideIcons.x,
                      color: Colors.white,
                      size: 20,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Expanded(
                child: _showingBanner
                    ? Center(
                        child: SingleChildScrollView(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 520),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(20),
                                  child: AspectRatio(
                                    aspectRatio: 16 / 7,
                                    child: widget.bannerImagePath != null
                                        ? InteractiveViewer(
                                            minScale: 1,
                                            maxScale: 4,
                                            child: _ProfileBannerArtwork(
                                              theme: widget.bannerTheme,
                                              imagePath: widget.bannerImagePath,
                                              showDecorations: false,
                                            ),
                                          )
                                        : _ProfileBannerArtwork(
                                            theme: widget.bannerTheme,
                                          ),
                                  ),
                                ),
                                if (widget.bannerImagePath == null) ...[
                                  const SizedBox(height: 12),
                                  Text(
                                    '${widget.bannerTheme} Theme',
                                    style: const TextStyle(
                                      color: Colors.white70,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      )
                    : Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 520),
                          child: ClipRect(
                            child: LayoutBuilder(
                              builder: (context, constraints) {
                                final canvasWidth = constraints.maxWidth;
                                final canvasHeight = constraints.maxHeight;
                                const bottomInfoReserve = 152.0;
                                final availableCircleHeight =
                                    (canvasHeight - bottomInfoReserve).clamp(
                                      140.0,
                                      canvasHeight,
                                    );
                                final effectiveAvatarSize = avatarPreviewSize
                                    .clamp(
                                      120.0,
                                      (availableCircleHeight - 12).clamp(
                                        120.0,
                                        avatarPreviewSize,
                                      ),
                                    );
                                final circleLeft =
                                    (canvasWidth - effectiveAvatarSize) / 2;
                                final circleTop =
                                    ((availableCircleHeight -
                                                effectiveAvatarSize) /
                                            2)
                                        .clamp(
                                          0.0,
                                          (canvasHeight - effectiveAvatarSize)
                                              .clamp(0.0, canvasHeight),
                                        );
                                final viewportSize = Size(
                                  canvasWidth,
                                  canvasHeight,
                                );
                                final circleCenter = Offset(
                                  circleLeft + effectiveAvatarSize / 2,
                                  circleTop + effectiveAvatarSize / 2,
                                );

                                return Stack(
                                  children: [
                                    Positioned.fill(
                                      child: GestureDetector(
                                        behavior: HitTestBehavior.translucent,
                                        onDoubleTapDown: (details) =>
                                            _avatarDoubleTapPosition =
                                                details.localPosition,
                                        onDoubleTap: () => _toggleAvatarZoom(
                                          viewportSize: viewportSize,
                                          circleCenter: circleCenter,
                                        ),
                                        child: InteractiveViewer(
                                          key: const ValueKey(
                                            'profile_avatar_interactive_viewer',
                                          ),
                                          transformationController:
                                              _avatarTransformController,
                                          boundaryMargin: EdgeInsets.symmetric(
                                            horizontal: canvasWidth * 0.5,
                                            vertical: canvasHeight * 0.5,
                                          ),
                                          minScale: _minAvatarZoom,
                                          maxScale: _maxAvatarZoom,
                                          onInteractionStart: (_) =>
                                              _avatarZoomAnimController.stop(),
                                          child: SizedBox(
                                            width: canvasWidth,
                                            height: canvasHeight,
                                            child: Stack(
                                              children: [
                                                Positioned(
                                                  left: circleLeft,
                                                  top: circleTop,
                                                  width: effectiveAvatarSize,
                                                  height: effectiveAvatarSize,
                                                  child: _ProfileAvatarVisual(
                                                    key: const ValueKey(
                                                      'profile_avatar_zoom_surface',
                                                    ),
                                                    name: widget.name,
                                                    backgroundColor:
                                                        widget.avatarBg,
                                                    imagePath:
                                                        widget.profileImagePath,
                                                    size: effectiveAvatarSize,
                                                    borderWidth: 4,
                                                    borderColor: Colors.white
                                                        .withValues(
                                                          alpha: 0.85,
                                                        ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    Positioned(
                                      left: 0,
                                      right: 0,
                                      bottom: 0,
                                      child: Container(
                                        padding: const EdgeInsets.only(top: 18),
                                        decoration: BoxDecoration(
                                          gradient: LinearGradient(
                                            begin: Alignment.topCenter,
                                            end: Alignment.bottomCenter,
                                            colors: [
                                              Colors.black.withValues(alpha: 0),
                                              Colors.black.withValues(
                                                alpha: 0.72,
                                              ),
                                            ],
                                          ),
                                        ),
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            ValueListenableBuilder<Matrix4>(
                                              valueListenable:
                                                  _avatarTransformController,
                                              builder: (context, matrix, _) {
                                                final zoom = _avatarScale(matrix)
                                                    .clamp(
                                                      _minAvatarZoom,
                                                      _maxAvatarZoom,
                                                    );
                                                final canZoomOut =
                                                    zoom > _minAvatarZoom + 0.01;
                                                final canZoomIn =
                                                    zoom < _maxAvatarZoom - 0.01;
                                                final canReset =
                                                    (zoom - 1.0).abs() > 0.01;
                                                return Container(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 6,
                                                        vertical: 4,
                                                      ),
                                                  decoration: BoxDecoration(
                                                    color: Colors.white
                                                        .withValues(
                                                          alpha: 0.12,
                                                        ),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          999,
                                                        ),
                                                    border: Border.all(
                                                      color: Colors.white
                                                          .withValues(
                                                            alpha: 0.18,
                                                          ),
                                                    ),
                                                  ),
                                                  child: Row(
                                                    mainAxisSize:
                                                        MainAxisSize.min,
                                                    children: [
                                                      _zoomControlButton(
                                                        key: const ValueKey(
                                                          'profile_avatar_zoom_out',
                                                        ),
                                                        icon: LucideIcons.minus,
                                                        tooltip: 'Zoom out',
                                                        enabled: canZoomOut,
                                                        onPressed: () =>
                                                            _stepAvatarZoom(
                                                              -0.5,
                                                              viewportSize:
                                                                  viewportSize,
                                                              circleCenter:
                                                                  circleCenter,
                                                            ),
                                                      ),
                                                      Tooltip(
                                                        message: 'Reset zoom',
                                                        child: GestureDetector(
                                                          key: const ValueKey(
                                                            'profile_avatar_zoom_reset',
                                                          ),
                                                          onTap: canReset
                                                              ? () {
                                                                  unawaited(
                                                                    AppHaptics
                                                                        .selectionClick(),
                                                                  );
                                                                  _animateAvatarTransform(
                                                                    Matrix4
                                                                        .identity(),
                                                                  );
                                                                }
                                                              : null,
                                                          child: Padding(
                                                            padding:
                                                                const EdgeInsets.symmetric(
                                                                  horizontal:
                                                                      10,
                                                                  vertical: 4,
                                                                ),
                                                            child: Text(
                                                              '${zoom.toStringAsFixed(1)}x',
                                                              style: const TextStyle(
                                                                color: Colors
                                                                    .white,
                                                                fontSize: 12,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w700,
                                                                fontFeatures: [
                                                                  FontFeature.tabularFigures(),
                                                                ],
                                                              ),
                                                            ),
                                                          ),
                                                        ),
                                                      ),
                                                      _zoomControlButton(
                                                        key: const ValueKey(
                                                          'profile_avatar_zoom_in',
                                                        ),
                                                        icon: LucideIcons.plus,
                                                        tooltip: 'Zoom in',
                                                        enabled: canZoomIn,
                                                        onPressed: () =>
                                                            _stepAvatarZoom(
                                                              0.5,
                                                              viewportSize:
                                                                  viewportSize,
                                                              circleCenter:
                                                                  circleCenter,
                                                            ),
                                                      ),
                                                    ],
                                                  ),
                                                );
                                              },
                                            ),
                                            const SizedBox(height: 12),
                                            Text(
                                              widget.name,
                                              textAlign: TextAlign.center,
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 20,
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                            const SizedBox(height: 4),
                                            Text(
                                              widget.email,
                                              textAlign: TextAlign.center,
                                              style: const TextStyle(
                                                color: Colors.white70,
                                                fontSize: 12.5,
                                              ),
                                            ),
                                            const SizedBox(height: 10),
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 12,
                                                    vertical: 5,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: Colors.white.withValues(
                                                  alpha: 0.12,
                                                ),
                                                borderRadius:
                                                    BorderRadius.circular(999),
                                              ),
                                              child: Text(
                                                widget.profileImagePath != null
                                                    ? 'Custom Photo · Pinch to zoom'
                                                    : 'Avatar Accent Preview',
                                                style: const TextStyle(
                                                  color: Colors.white70,
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                );
                              },
                            ),
                          ),
                        ),
                      ),
              ),
              const SizedBox(height: 16),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white,
                          side: BorderSide(
                            color: Colors.white.withValues(alpha: 0.35),
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onPressed: () => Navigator.of(context).pop(),
                        child: const Text(
                          'Close',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 2,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _profileGold,
                          foregroundColor: _profileNavy,
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onPressed: () {
                          unawaited(AppHaptics.selectionClick());
                          Navigator.of(
                            context,
                          ).pop(_showingBanner ? 'edit_banner' : 'edit_photo');
                        },
                        icon: Icon(
                          _showingBanner
                              ? LucideIcons.imageUp
                              : LucideIcons.camera,
                          size: 16,
                        ),
                        label: Text(
                          _showingBanner ? 'Edit Cover' : 'Change Photo',
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CustomizeBannerSheet extends StatefulWidget {
  const _CustomizeBannerSheet({
    required this.name,
    required this.email,
    required this.avatarBg,
    required this.initialBannerTheme,
    required this.onPickImage,
    required this.onUploadBanner,
    required this.onApplyTheme,
    this.profileImagePath,
    this.initialBannerImagePath,
  });

  final String name;
  final String email;
  final Color avatarBg;
  final String? profileImagePath;
  final String initialBannerTheme;
  final String? initialBannerImagePath;
  final Future<({String path, String mimeType})?> Function(ImageSource source)
  onPickImage;
  final Future<void> Function(String path, String mimeType) onUploadBanner;
  final ValueChanged<String> onApplyTheme;

  @override
  State<_CustomizeBannerSheet> createState() => _CustomizeBannerSheetState();
}

class _CustomizeBannerSheetState extends State<_CustomizeBannerSheet> {
  late String _previewTheme;
  String? _previewBannerPath;
  ({String path, String mimeType})? _stagedImage;
  bool _saving = false;
  bool _saved = false;

  @override
  void initState() {
    super.initState();
    _previewTheme = widget.initialBannerTheme;
    _previewBannerPath = widget.initialBannerImagePath;
  }

  @override
  void dispose() {
    if (!_saved && _stagedImage != null) {
      unawaited(_deleteTempFile(_stagedImage!.path));
    }
    super.dispose();
  }

  Future<void> _deleteTempFile(String path) async {
    try {
      final file = File(path);
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {}
  }

  Future<void> _pickImageForPreview() async {
    if (_saving) return;
    final previousStaged = _stagedImage;
    final picked = await widget.onPickImage(ImageSource.gallery);
    if (!mounted || picked == null) return;
    if (previousStaged != null && previousStaged.path != picked.path) {
      unawaited(_deleteTempFile(previousStaged.path));
    }
    setState(() {
      _stagedImage = picked;
      _previewBannerPath = picked.path;
    });
  }

  void _selectTheme(String theme) {
    unawaited(AppHaptics.selectionClick());
    final previousStaged = _stagedImage;
    if (previousStaged != null) {
      unawaited(_deleteTempFile(previousStaged.path));
    }
    setState(() {
      _stagedImage = null;
      _previewBannerPath = null;
      _previewTheme = theme;
    });
  }

  Future<void> _saveStagedBanner() async {
    final staged = _stagedImage;
    if (staged == null || _saving) return;
    unawaited(AppHaptics.selectionClick());
    setState(() => _saving = true);
    try {
      await widget.onUploadBanner(staged.path, staged.mimeType);
      _saved = true;
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _applyThemeChoice() {
    unawaited(AppHaptics.selectionClick());
    widget.onApplyTheme(_previewTheme);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final c = _ProfileColors.of(context);
    final hasStagedImage = _stagedImage != null;
    final hasThemeChange =
        !hasStagedImage &&
        (_previewTheme != widget.initialBannerTheme ||
            _previewBannerPath != widget.initialBannerImagePath);

    return PopScope(
      canPop: !_saving,
      child: Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.88,
        ),
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        decoration: BoxDecoration(
          color: c.card,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          border: Border(top: BorderSide(color: c.border, width: 1.5)),
          boxShadow: c.isDark ? null : _profileSheetShadow,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 44,
                  height: 4,
                  decoration: BoxDecoration(
                    color: c.muted.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Customize Profile Banner',
                style: TextStyle(
                  color: c.text,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Preview a cosmic theme or custom banner image before saving.',
                style: TextStyle(color: c.muted, fontSize: 12),
              ),
              const SizedBox(height: 14),
              _ProfileHeaderPreviewCard(
                name: widget.name,
                email: widget.email,
                bannerTheme: _previewTheme,
                avatarBg: widget.avatarBg,
                bannerImagePath: _previewBannerPath,
                profileImagePath: widget.profileImagePath,
                badgeLabel: hasStagedImage
                    ? 'New Image Preview'
                    : _previewBannerPath != null
                    ? 'Current Cover'
                    : 'Live Theme Preview',
              ),
              const SizedBox(height: 16),
              _BannerOptionTile(
                title: 'Cosmic Landscape (Default)',
                subtitle: 'Midnight sapphire with stars and mountain ridges',
                icon: LucideIcons.sparkles,
                gradientColors: _bannerGradientColorsForTheme(
                  'Cosmic Landscape',
                ),
                selected:
                    _previewBannerPath == null &&
                    _previewTheme == 'Cosmic Landscape',
                onTap: () => _selectTheme('Cosmic Landscape'),
              ),
              const SizedBox(height: 10),
              _BannerOptionTile(
                title: 'Deep Ocean Aurora',
                subtitle: 'Cyan and deep cobalt planetary glow',
                icon: LucideIcons.waves,
                gradientColors: _bannerGradientColorsForTheme(
                  'Deep Ocean Aurora',
                ),
                selected:
                    _previewBannerPath == null &&
                    _previewTheme == 'Deep Ocean Aurora',
                onTap: () => _selectTheme('Deep Ocean Aurora'),
              ),
              const SizedBox(height: 10),
              _BannerOptionTile(
                title: 'Astral Cyber Gold',
                subtitle: 'Warm celestial nebula with gold horizon',
                icon: LucideIcons.sun,
                gradientColors: _bannerGradientColorsForTheme(
                  'Astral Cyber Gold',
                ),
                selected:
                    _previewBannerPath == null &&
                    _previewTheme == 'Astral Cyber Gold',
                onTap: () => _selectTheme('Astral Cyber Gold'),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                height: 46,
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    side: BorderSide(color: c.iconBlue),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    backgroundColor: c.blueLight,
                  ),
                  onPressed: _saving
                      ? null
                      : () {
                          unawaited(AppHaptics.selectionClick());
                          _pickImageForPreview();
                        },
                  icon: Icon(LucideIcons.imageUp, size: 18, color: c.iconBlue),
                  label: Text(
                    hasStagedImage
                        ? 'Choose Another Image'
                        : 'Upload Custom Image',
                    style: TextStyle(
                      color: c.isDark ? c.text : _profileBlueDark,
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
              if (hasStagedImage || hasThemeChange) ...[
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          side: BorderSide(color: c.border),
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onPressed: _saving
                            ? null
                            : () => Navigator.pop(context),
                        child: Text(
                          'Cancel',
                          style: TextStyle(
                            color: c.text,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 2,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: c.accentBlue,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onPressed: _saving
                            ? null
                            : (hasStagedImage
                                  ? _saveStagedBanner
                                  : _applyThemeChoice),
                        child: _saving
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : Text(
                                hasStagedImage ? 'Save Banner' : 'Apply Theme',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _CustomizePhotoSheet extends StatefulWidget {
  const _CustomizePhotoSheet({
    required this.name,
    required this.email,
    required this.bannerTheme,
    required this.initialAvatarBg,
    required this.onPickImage,
    required this.onUploadPhoto,
    required this.onSelectColor,
    this.bannerImagePath,
    this.initialProfileImagePath,
  });

  final String name;
  final String email;
  final String bannerTheme;
  final String? bannerImagePath;
  final Color initialAvatarBg;
  final String? initialProfileImagePath;
  final Future<({String path, String mimeType})?> Function(ImageSource source)
  onPickImage;
  final Future<void> Function(String path, String mimeType) onUploadPhoto;
  final void Function(Color color, String name) onSelectColor;

  @override
  State<_CustomizePhotoSheet> createState() => _CustomizePhotoSheetState();
}

class _CustomizePhotoSheetState extends State<_CustomizePhotoSheet> {
  late Color _previewColor;
  String? _previewPhotoPath;
  ({String path, String mimeType})? _stagedImage;
  bool _saving = false;
  bool _saved = false;

  @override
  void initState() {
    super.initState();
    _previewColor = widget.initialAvatarBg;
    _previewPhotoPath = widget.initialProfileImagePath;
  }

  @override
  void dispose() {
    if (!_saved && _stagedImage != null) {
      unawaited(_deleteTempFile(_stagedImage!.path));
    }
    super.dispose();
  }

  Future<void> _deleteTempFile(String path) async {
    try {
      final file = File(path);
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {}
  }

  Future<void> _pickImageForPreview(ImageSource source) async {
    if (_saving) return;
    final previousStaged = _stagedImage;
    final picked = await widget.onPickImage(source);
    if (!mounted || picked == null) return;
    if (previousStaged != null && previousStaged.path != picked.path) {
      unawaited(_deleteTempFile(previousStaged.path));
    }
    setState(() {
      _stagedImage = picked;
      _previewPhotoPath = picked.path;
    });
  }

  Future<void> _saveStagedPhoto() async {
    final staged = _stagedImage;
    if (staged == null || _saving) return;
    unawaited(AppHaptics.selectionClick());
    setState(() => _saving = true);
    try {
      await widget.onUploadPhoto(staged.path, staged.mimeType);
      _saved = true;
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _colorCircle(Color color, String name) {
    final selected = _previewColor.toARGB32() == color.toARGB32();
    return GestureDetector(
      onTap: _saving
          ? null
          : () {
              unawaited(AppHaptics.selectionClick());
              setState(() => _previewColor = color);
              widget.onSelectColor(color, name);
            },
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              border: Border.all(
                color: selected ? _profileBlue : const Color(0xFFE2E8F0),
                width: selected ? 3.5 : 2.0,
              ),
              boxShadow: selected
                  ? [
                      BoxShadow(
                        color: color.withValues(alpha: 0.4),
                        blurRadius: 10,
                        spreadRadius: 2,
                      ),
                    ]
                  : null,
            ),
            child: selected
                ? const Icon(LucideIcons.check, color: Colors.white, size: 20)
                : null,
          ),
          const SizedBox(height: 5),
          Text(
            name,
            style: TextStyle(
              color: _ProfileColors.of(context).muted,
              fontSize: 10.5,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = _ProfileColors.of(context);
    final hasStagedImage = _stagedImage != null;

    return PopScope(
      canPop: !_saving,
      child: Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.88,
        ),
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        decoration: BoxDecoration(
          color: c.card,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          border: Border(top: BorderSide(color: c.border, width: 1.5)),
          boxShadow: c.isDark ? null : _profileSheetShadow,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 44,
                  height: 4,
                  decoration: BoxDecoration(
                    color: c.muted.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Change Profile Picture',
                style: TextStyle(
                  color: c.text,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Preview your profile avatar and banner together before saving.',
                style: TextStyle(color: c.muted, fontSize: 12),
              ),
              const SizedBox(height: 14),
              _ProfileHeaderPreviewCard(
                name: widget.name,
                email: widget.email,
                bannerTheme: widget.bannerTheme,
                avatarBg: _previewColor,
                bannerImagePath: widget.bannerImagePath,
                profileImagePath: _previewPhotoPath,
                badgeLabel: hasStagedImage
                    ? 'New Photo Preview'
                    : 'Live Avatar Preview',
              ),
              const SizedBox(height: 14),
              Material(
                color: c.card,
                child: ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: c.blueLight,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      LucideIcons.camera,
                      color: c.iconBlue,
                      size: 20,
                    ),
                  ),
                  title: Text(
                    'Take Photo',
                    style: TextStyle(
                      color: c.text,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  subtitle: Text(
                    'Use camera for instant snapshot',
                    style: TextStyle(color: c.muted, fontSize: 11),
                  ),
                  trailing: Icon(
                    LucideIcons.chevronRight,
                    color: c.muted,
                    size: 18,
                  ),
                  onTap: _saving
                      ? null
                      : () {
                          unawaited(AppHaptics.selectionClick());
                          _pickImageForPreview(ImageSource.camera);
                        },
                ),
              ),
              Material(
                color: c.card,
                child: ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: c.goldLight,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      LucideIcons.image,
                      color: _profileGold,
                      size: 20,
                    ),
                  ),
                  title: Text(
                    'Choose from Gallery',
                    style: TextStyle(
                      color: c.text,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  subtitle: Text(
                    'Upload JPG or PNG from storage',
                    style: TextStyle(color: c.muted, fontSize: 11),
                  ),
                  trailing: Icon(
                    LucideIcons.chevronRight,
                    color: c.muted,
                    size: 18,
                  ),
                  onTap: _saving
                      ? null
                      : () {
                          unawaited(AppHaptics.selectionClick());
                          _pickImageForPreview(ImageSource.gallery);
                        },
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'Avatar Color Accent',
                style: TextStyle(
                  color: c.text,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _colorCircle(const Color(0xFF0B2B60), 'VT Navy'),
                  _colorCircle(const Color(0xFF154C89), 'Deep Navy'),
                  _colorCircle(const Color(0xFFF4C84A), 'Gold'),
                ],
              ),
              if (hasStagedImage) ...[
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          side: BorderSide(color: c.border),
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onPressed: _saving
                            ? null
                            : () => Navigator.pop(context),
                        child: Text(
                          'Cancel',
                          style: TextStyle(
                            color: c.text,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 2,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: c.accentBlue,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onPressed: _saving ? null : _saveStagedPhoto,
                        child: _saving
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Text(
                                'Save Photo',
                                style: TextStyle(fontWeight: FontWeight.bold),
                              ),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _BannerOptionTile extends StatelessWidget {
  const _BannerOptionTile({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.selected,
    required this.onTap,
    this.gradientColors,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;
  final List<Color>? gradientColors;

  @override
  Widget build(BuildContext context) {
    final c = _ProfileColors.of(context);
    final foreground = selected
        ? (c.isDark ? c.text : _profileBlueDark)
        : c.text;
    return Material(
      color: selected ? c.blueLight : c.card,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected ? c.iconBlue : c.border,
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: gradientColors == null
                      ? (selected ? c.card : c.blueLight)
                      : null,
                  gradient: gradientColors != null
                      ? LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: gradientColors!,
                        )
                      : null,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(
                  icon,
                  color: gradientColors != null ? Colors.white : c.iconBlue,
                  size: 19,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        color: foreground,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      style: TextStyle(color: c.muted, fontSize: 11),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                selected ? Icons.check_circle : Icons.radio_button_unchecked,
                color: selected ? c.iconBlue : c.muted,
                size: 19,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
