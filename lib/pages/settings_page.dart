part of '../main.dart';

class _SettingsPalette {
  static const navy = Color(0xFF173B70);
  static const deepNavy = Color(0xFF102A4C);
  static const gold = Color(0xFFD6AD55);
  static const paleGold = Color(0xFFF7F0E1);

  static Color blue(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
      ? const Color(0xFF8DB5F0)
      : navy;
  static Color goldTint(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
      ? gold.withValues(alpha: .16)
      : paleGold;
}

class BrokerSettingsPage extends StatefulWidget {
  const BrokerSettingsPage({
    super.key,
    this.themeMode = ThemeMode.system,
    this.onThemeModeChanged,
    this.onSelectPage,
    this.biometricSignIn,
  });

  final ThemeMode themeMode;
  final ValueChanged<ThemeMode>? onThemeModeChanged;
  final ValueChanged<String>? onSelectPage;
  final BiometricSignIn? biometricSignIn;

  @override
  State<BrokerSettingsPage> createState() => _BrokerSettingsPageState();
}

class _BrokerSettingsPageState extends State<BrokerSettingsPage> {
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return ColoredBox(
      color: colors.surface,
      child: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 680),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 17),
                        margin: const EdgeInsets.only(bottom: 22),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              _SettingsPalette.gold.withValues(alpha: .20),
                              _SettingsPalette.navy.withValues(
                                alpha: theme.brightness == Brightness.dark
                                    ? .42
                                    : .07,
                              ),
                            ],
                          ),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: _SettingsPalette.gold.withValues(alpha: .48),
                          ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 48,
                              height: 48,
                              decoration: BoxDecoration(
                                color: _SettingsPalette.gold.withValues(
                                  alpha: .18,
                                ),
                                borderRadius: BorderRadius.circular(15),
                              ),
                              child: Icon(
                                LucideIcons.settings2,
                                color: _SettingsPalette.blue(context),
                                size: 23,
                              ),
                            ),
                            const SizedBox(width: 13),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Settings',
                                    style: TextStyle(
                                      color: colors.onSurface,
                                      fontSize: 19,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Personalize your app experience, privacy, and preferences.',
                                    style: TextStyle(
                                      color: colors.onSurfaceVariant,
                                      fontSize: 11,
                                      height: 1.4,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      _SettingsSection(
                        title: 'PREFERENCES',
                        children: [
                          _SettingsTile(
                            icon: LucideIcons.sun,
                            title: 'Appearance',
                            subtitle:
                                'Choose light, dark, or follow your device.',
                            value: _themeModeLabel(widget.themeMode),
                            onTap: () =>
                                widget.onSelectPage?.call('Theme Mode'),
                          ),
                          const _SettingsDivider(),
                          _SettingsTile(
                            icon: LucideIcons.shieldCheck,
                            title: 'Privacy Policy',
                            subtitle: 'Review how your information is handled.',
                            onTap: () =>
                                widget.onSelectPage?.call('Privacy Policy'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 22),
                      _SettingsSection(
                        title: 'APPLICATION',
                        children: [
                          _SettingsAppVersionTile(
                            onTap: () =>
                                widget.onSelectPage?.call('Version Management'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          SafeArea(
            top: false,
            minimum: const EdgeInsets.fromLTRB(18, 10, 18, 14),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      height: 50,
                      child: OutlinedButton.icon(
                        onPressed: () {
                          AppHaptics.selectionClick();
                          showModalBottomSheet<void>(
                            context: context,
                            backgroundColor: Colors.transparent,
                            barrierColor: Colors.black54,
                            isDismissible: true,
                            isScrollControlled: true,
                            builder: (sheetContext) => LogoutBottomSheet(
                              onConfirm: () {
                                AppHaptics.selectionClick();
                                Navigator.of(sheetContext).pop();
                                widget.onSelectPage?.call('Logout');
                              },
                            ),
                          );
                        },
                        icon: const Icon(LucideIcons.logOut, size: 19),
                        label: const Text('Log Out'),
                        style: FilledButton.styleFrom(
                          foregroundColor: colors.error,
                          side: BorderSide(
                            color: colors.error.withValues(alpha: .55),
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                          textStyle: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 7),
                    Text(
                      'You can sign in again whenever you need.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: colors.onSurfaceVariant,
                        fontSize: 11,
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
}

class _SettingsSection extends StatelessWidget {
  const _SettingsSection({required this.title, required this.children});
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 3, bottom: 9),
          child: Text(
            title,
            style: TextStyle(
              color: colors.onSurfaceVariant,
              fontSize: 10,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.1,
            ),
          ),
        ),
        Container(
          decoration: BoxDecoration(
            color: colors.surfaceContainerLow,
            borderRadius: BorderRadius.circular(17),
            border: Border.all(
              color: Theme.of(context).dividerColor.withValues(alpha: .65),
            ),
          ),
          child: Column(children: children),
        ),
      ],
    );
  }
}

class _SettingsTile extends StatelessWidget {
  const _SettingsTile({
    required this.icon,
    required this.title,
    this.subtitle,
    this.value,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final String? value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(17),
      child: InkWell(
        onTap: onTap == null
            ? null
            : () {
                AppHaptics.selectionClick();
                onTap!();
              },
        borderRadius: BorderRadius.circular(17),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: _SettingsPalette.goldTint(context),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  icon,
                  size: 19,
                  color: _SettingsPalette.blue(context),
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
                        color: colors.onSurface,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 3),
                      Text(
                        subtitle!,
                        style: TextStyle(
                          color: colors.onSurfaceVariant,
                          fontSize: 10,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 96,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  mainAxisSize: MainAxisSize.max,
                  children: [
                    if (value != null)
                      Flexible(
                        child: Text(
                          value!,
                          textAlign: TextAlign.end,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: onTap == null
                                ? colors.onSurfaceVariant
                                : _SettingsPalette.blue(context),
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    if (value != null) const SizedBox(width: 7),
                    Icon(
                      LucideIcons.chevronRight,
                      size: 16,
                      color: colors.onSurfaceVariant.withValues(alpha: .7),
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

class _SettingsAppVersionTile extends StatefulWidget {
  const _SettingsAppVersionTile({required this.onTap});

  final VoidCallback onTap;

  @override
  State<_SettingsAppVersionTile> createState() =>
      _SettingsAppVersionTileState();
}

class _SettingsAppVersionTileState extends State<_SettingsAppVersionTile> {
  late final Future<PackageInfo> _packageInfo = PackageInfo.fromPlatform();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<PackageInfo>(
      future: _packageInfo,
      builder: (context, snapshot) {
        final info = snapshot.data;
        final versionLabel = snapshot.hasError
            ? 'Version unavailable'
            : info == null
            ? 'Reading installed version…'
            : 'Version ${info.version} · Build ${info.buildNumber}';
        return _SettingsTile(
          icon: LucideIcons.info,
          title: 'App version',
          subtitle: versionLabel,
          value: 'Details',
          onTap: widget.onTap,
        );
      },
    );
  }
}

class _SettingsDivider extends StatelessWidget {
  const _SettingsDivider();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 66),
      child: Divider(
        height: 1,
        thickness: 1,
        color: Theme.of(context).dividerColor.withValues(alpha: .55),
      ),
    );
  }
}

String _themeModeLabel(ThemeMode mode) => switch (mode) {
  ThemeMode.system => 'Auto',
  ThemeMode.light => 'Light Mode',
  ThemeMode.dark => 'Dark Mode',
};

/// Compares two dotted app version strings (e.g. `1.1.2.2026.12.08` vs `1.0.1`)
/// numerically segment-by-segment, ignoring any leading `v` or `+build` suffix.
int compareAppVersionStrings(String a, String b) {
  List<int> parseSegments(String raw) {
    var normalized = raw.trim();
    if (normalized.startsWith('v') || normalized.startsWith('V')) {
      normalized = normalized.substring(1);
    }
    final plusIndex = normalized.indexOf('+');
    if (plusIndex >= 0) {
      normalized = normalized.substring(0, plusIndex);
    }
    if (normalized.isEmpty) return const [];
    return normalized.split('.').map((part) {
      final match = RegExp(r'^\d+').firstMatch(part.trim());
      return match != null ? int.parse(match.group(0)!) : 0;
    }).toList();
  }

  final partsA = parseSegments(a);
  final partsB = parseSegments(b);
  final maxLen = partsA.length > partsB.length ? partsA.length : partsB.length;
  for (var i = 0; i < maxLen; i++) {
    final segA = i < partsA.length ? partsA[i] : 0;
    final segB = i < partsB.length ? partsB[i] : 0;
    if (segA != segB) return segA.compareTo(segB);
  }
  return 0;
}

/// Returns `true` when [candidateVersion]/[candidateBuild] represents a newer
/// installable release than [installedVersion]/[installedBuild].
///
/// When both build numbers are present and equal (e.g. `versionCode` remained
/// `1` across releases), falls back to comparing the version names numerically.
bool isAppReleaseNewer({
  required String installedVersion,
  required int installedBuild,
  required String candidateVersion,
  int? candidateBuild,
}) {
  final hasValidInstalledBuild = installedBuild >= 0;
  final hasValidCandidateBuild = candidateBuild != null && candidateBuild >= 0;
  final cleanCandidate = candidateVersion.trim();
  final cleanInstalled = installedVersion.trim();
  final hasBothVersions =
      cleanCandidate.isNotEmpty && cleanInstalled.isNotEmpty;
  final versionCmp = hasBothVersions
      ? compareAppVersionStrings(cleanCandidate, cleanInstalled)
      : 0;

  if (hasValidCandidateBuild && hasValidInstalledBuild) {
    if (candidateBuild > installedBuild) return true;
    if (candidateBuild < installedBuild) return false;
    return versionCmp > 0;
  }
  return versionCmp > 0;
}

/// Extracts the leading numeric major version segment from [raw] (e.g. `2`
/// from `v2.0.0+1`), or `null` if no leading numeric segment exists.
int? parseMajorAppVersion(String raw) {
  var normalized = raw.trim();
  if (normalized.startsWith('v') || normalized.startsWith('V')) {
    normalized = normalized.substring(1);
  }
  final plusIndex = normalized.indexOf('+');
  if (plusIndex >= 0) {
    normalized = normalized.substring(0, plusIndex);
  }
  if (normalized.isEmpty) return null;
  final firstPart = normalized.split('.').first.trim();
  final match = RegExp(r'^\d+').firstMatch(firstPart);
  return match != null ? int.parse(match.group(0)!) : null;
}

/// Returns `true` when [candidateVersion] increases the first (major) version
/// digit compared to [installedVersion] (e.g. `1.x.x` -> `2.0.0`).
bool isMajorAppVersionChanged(String installedVersion, String candidateVersion) {
  final installedMajor = parseMajorAppVersion(installedVersion);
  final candidateMajor = parseMajorAppVersion(candidateVersion);
  if (installedMajor == null || candidateMajor == null) return false;
  return candidateMajor > installedMajor;
}

class _AppReleaseMetadata {
  const _AppReleaseMetadata({
    required this.available,
    required this.version,
    this.versionCode,
    this.description,
  });

  final bool available;
  final String version;
  final int? versionCode;
  final String? description;
}

Future<_AppReleaseMetadata?> _fetchAppUpdateMetadata() async {
  final metadataUri = AuthApi.instance.baseUri.replace(
    path: '/api/pub/apk/version/',
    query: null,
    fragment: null,
  );
  final metadataClient = io.HttpClient();
  try {
    var metadataRequest = await metadataClient
        .getUrl(metadataUri)
        .timeout(const Duration(seconds: 12));
    metadataRequest.headers.set('Cache-Control', 'no-cache');
    var metadataResponse = await metadataRequest.close().timeout(
      const Duration(seconds: 12),
    );

    if (metadataResponse.statusCode == io.HttpStatus.notFound ||
        metadataResponse.statusCode == io.HttpStatus.badRequest) {
      await metadataResponse.drain<void>();
      final fallbackUri = metadataUri.replace(
        path: '/client/api/pub/apk/version/',
      );
      metadataRequest = await metadataClient
          .getUrl(fallbackUri)
          .timeout(const Duration(seconds: 12));
      metadataRequest.headers.set('Cache-Control', 'no-cache');
      metadataResponse = await metadataRequest.close().timeout(
        const Duration(seconds: 12),
      );
    }
    if (metadataResponse.statusCode != io.HttpStatus.ok) {
      debugPrint(
        '[VersionManagement] Version metadata unavailable: HTTP ${metadataResponse.statusCode}',
      );
      return null;
    }
    final metadataText = await utf8.decoder
        .bind(metadataResponse)
        .join()
        .timeout(const Duration(seconds: 12));
    final metadata = jsonDecode(metadataText) as Map<String, dynamic>;
    final serverVersion = (metadata['version'] ?? '').toString().trim();
    final serverDescription =
        (metadata['description'] ?? '').toString().trim();
    final serverBuildRaw = metadata['versionCode'];
    final serverBuild = serverBuildRaw is num
        ? serverBuildRaw.toInt()
        : int.tryParse(serverBuildRaw?.toString() ?? '');
    return _AppReleaseMetadata(
      available: metadata['available'] == true,
      version: serverVersion,
      versionCode: serverBuild,
      description: serverDescription.isNotEmpty ? serverDescription : null,
    );
  } finally {
    metadataClient.close(force: true);
  }
}

class _MandatoryUpdateBottomSheet extends StatefulWidget {
  const _MandatoryUpdateBottomSheet({
    required this.installedVersion,
    required this.installedBuild,
    required this.installedPackageName,
    required this.release,
    this.initialApkPath,
    this.initialApkVersion,
    this.initialApkBuild,
  });

  final String installedVersion;
  final int installedBuild;
  final String installedPackageName;
  final _AppReleaseMetadata release;
  final String? initialApkPath;
  final String? initialApkVersion;
  final int? initialApkBuild;

  @override
  State<_MandatoryUpdateBottomSheet> createState() =>
      _MandatoryUpdateBottomSheetState();
}

enum _MandatorySheetPhase {
  promptDownload,
  downloading,
  verifying,
  readyToInstall,
  error,
}

class _MandatoryUpdateBottomSheetState
    extends State<_MandatoryUpdateBottomSheet> {
  static const _updateChannel = MethodChannel('com.vtindex.crm/app_update');
  static const _cachedApkPathKey = 'vt_cached_update_apk_path';
  static const _cachedVersionKey = 'vt_cached_update_version';
  static const _cachedBuildKey = 'vt_cached_update_build';
  static const _cachedDescriptionKey = 'vt_cached_update_description';

  late _MandatorySheetPhase _phase;
  double? _progress;
  String? _downloadedApkPath;
  String? _errorMessage;
  bool _permissionRequired = false;
  String? _installStatus;
  Transfer? _activeTransfer;
  VoidCallback? _progressListener;

  @override
  void initState() {
    super.initState();
    final hasCached =
        widget.initialApkPath != null &&
        widget.initialApkPath!.isNotEmpty &&
        widget.initialApkVersion != null;
    _downloadedApkPath = hasCached ? widget.initialApkPath : null;
    _phase = hasCached
        ? _MandatorySheetPhase.readyToInstall
        : _MandatorySheetPhase.promptDownload;
  }

  @override
  void dispose() {
    if (_activeTransfer != null && _progressListener != null) {
      _activeTransfer!.progressNotifier.removeListener(_progressListener!);
    }
    super.dispose();
  }

  Future<void> _downloadUpdate() async {
    if (_phase == _MandatorySheetPhase.downloading ||
        _phase == _MandatorySheetPhase.verifying) {
      return;
    }
    setState(() {
      _phase = _MandatorySheetPhase.downloading;
      _progress = null;
      _errorMessage = null;
      _permissionRequired = false;
      _installStatus = null;
    });

    String? reservedFileName;
    try {
      final downloadUri = AuthApi.instance.baseUri.replace(
        path: '/api/pub/apk/download/',
        query: null,
        fragment: null,
      );
      final fileName = await _reserveUniqueDownloadFileName(
        'VTIndex-latest.apk',
      );
      reservedFileName = fileName;
      final task = DownloadTask(
        url: downloadUri.toString(),
        filename: fileName,
        baseDirectory: BaseDirectory.applicationSupport,
        directory: 'downloads',
        updates: Updates.statusAndProgress,
        allowPause: true,
        transferHints: {TransferHint.userInitiated, TransferHint.largeFile},
      );
      final transfer = await FileDownloader().transfers.start(task);
      _activeTransfer = transfer;
      _releaseReservedDownloadFileName(fileName);
      reservedFileName = null;
      _DownloadLifecycleObserver.attach(transfer, fileName);

      void listener() {
        if (!mounted) return;
        setState(() => _progress = transfer.progressNotifier.value);
      }

      _progressListener = listener;
      transfer.progressNotifier.addListener(listener);
      listener();

      final result = await transfer.result;
      if (result.status != TaskStatus.complete) {
        throw StateError('The APK download did not complete.');
      }

      if (mounted) {
        setState(() => _phase = _MandatorySheetPhase.verifying);
      }

      final apkFile = await transfer.file;
      if (!await _hasExpectedDownloadSignature(apkFile, fileName)) {
        throw StateError('The downloaded file is not a valid APK.');
      }
      final apkInfo = await _updateChannel.invokeMapMethod<String, dynamic>(
        'getApkInfo',
        {'path': apkFile.path},
      );
      if (apkInfo == null ||
          apkInfo['packageName'] != widget.installedPackageName) {
        throw StateError('The APK does not belong to this application.');
      }

      final availableBuild = (apkInfo['versionCode'] as num?)?.toInt() ?? -1;
      if (availableBuild < 0) {
        throw StateError('Version code could not be read.');
      }
      final availableName = (apkInfo['versionName'] ?? availableBuild)
          .toString();
      if (!isAppReleaseNewer(
        installedVersion: widget.installedVersion,
        installedBuild: widget.installedBuild,
        candidateVersion: availableName,
        candidateBuild: availableBuild,
      )) {
        throw StateError(
          'Downloaded APK ($availableName) is not newer than installed version (${widget.installedVersion}).',
        );
      }

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_cachedApkPathKey, apkFile.path);
      await prefs.setString(_cachedVersionKey, availableName);
      await prefs.setInt(_cachedBuildKey, availableBuild);
      if (widget.release.description != null &&
          widget.release.description!.isNotEmpty) {
        await prefs.setString(
          _cachedDescriptionKey,
          widget.release.description!,
        );
      }

      if (!mounted) return;
      setState(() {
        _downloadedApkPath = apkFile.path;
        _phase = _MandatorySheetPhase.readyToInstall;
      });
    } catch (error) {
      debugPrint('[MandatoryUpdate] Download failed: $error');
      if (!mounted) return;
      setState(() {
        _phase = _MandatorySheetPhase.error;
        _errorMessage =
            'Unable to download the update. Please check your connection and try again.';
      });
    } finally {
      if (_activeTransfer != null && _progressListener != null) {
        _activeTransfer!.progressNotifier.removeListener(_progressListener!);
      }
      _activeTransfer = null;
      _progressListener = null;
      if (reservedFileName != null) {
        _releaseReservedDownloadFileName(reservedFileName);
      }
    }
  }

  Future<void> _installUpdate() async {
    final apkPath = _downloadedApkPath;
    if (apkPath == null) return;
    try {
      final result = await _updateChannel.invokeMethod<String>('installApk', {
        'path': apkPath,
      });
      if (!mounted) return;
      if (result == 'permission_required') {
        setState(() {
          _permissionRequired = true;
          _installStatus =
              'Allow VTIndex to install unknown apps in Android settings, then tap Install now.';
        });
      } else if (result == 'installer_launched') {
        setState(() {
          _permissionRequired = false;
          _installStatus =
              'Android’s installer is open. Confirm the installation to continue.';
        });
      }
    } on PlatformException {
      if (!mounted) return;
      setState(() {
        _phase = _MandatorySheetPhase.error;
        _errorMessage =
            'Could not open Android installer. Tap Try Again to retry.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final hasProgress =
        _phase == _MandatorySheetPhase.downloading &&
        _progress != null &&
        _progress! >= 0;
    final clampedProgress = hasProgress
        ? _progress!.clamp(0.0, 1.0).toDouble()
        : 0.0;
    final isBusy =
        _phase == _MandatorySheetPhase.downloading ||
        _phase == _MandatorySheetPhase.verifying;
    final isReady = _phase == _MandatorySheetPhase.readyToInstall;
    final isError = _phase == _MandatorySheetPhase.error;
    final releaseNotes = widget.release.description?.trim();

    return PopScope(
      canPop: false,
      child: Container(
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        ),
        padding: EdgeInsets.fromLTRB(24, 24, 24, bottomInset + 24),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.78,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 68,
                  height: 68,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [_SettingsPalette.navy, Color(0xFF246BFD)],
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF246BFD).withValues(alpha: .24),
                        blurRadius: 20,
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.system_update_rounded,
                    color: Colors.white,
                    size: 32,
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Text(
                isReady ? 'Update ready to install' : 'Update required',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: colors.onSurface,
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: _SettingsPalette.goldTint(context),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    'Version ${widget.release.version}',
                    style: TextStyle(
                      color: _SettingsPalette.blue(context),
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                _installStatus ??
                    (isReady
                        ? 'The latest major release is downloaded and verified. Install it now to continue.'
                        : 'A major update is required before you can continue using VTIndex.'),
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: colors.onSurfaceVariant,
                  fontSize: 13,
                  height: 1.45,
                ),
              ),
              if (releaseNotes != null && releaseNotes.isNotEmpty) ...[
                const SizedBox(height: 14),
                Flexible(
                  child: SingleChildScrollView(
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: colors.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: theme.dividerColor.withValues(alpha: .65),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                LucideIcons.sparkles,
                                size: 15,
                                color: _SettingsPalette.blue(context),
                              ),
                              const SizedBox(width: 7),
                              Text(
                                'Release notes',
                                style: TextStyle(
                                  color: colors.onSurface,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            releaseNotes,
                            style: TextStyle(
                              color: colors.onSurfaceVariant,
                              fontSize: 12.5,
                              height: 1.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
              if (isBusy) ...[
                const SizedBox(height: 16),
                Text(
                  _phase == _MandatorySheetPhase.verifying
                      ? 'Verifying update…'
                      : hasProgress
                      ? 'Downloading update… ${(clampedProgress * 100).round()}%'
                      : 'Preparing download…',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: colors.onSurface,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: LinearProgressIndicator(
                    value: _phase == _MandatorySheetPhase.downloading && hasProgress
                        ? clampedProgress
                        : null,
                    minHeight: 7,
                    backgroundColor: colors.surfaceContainerHighest,
                    color: _SettingsPalette.gold,
                  ),
                ),
              ],
              if (isError && _errorMessage != null) ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: colors.errorContainer.withValues(alpha: .65),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    _errorMessage!,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: colors.onErrorContainer,
                      fontSize: 12.5,
                      height: 1.4,
                    ),
                  ),
                ),
              ],
              if (_permissionRequired) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: _SettingsPalette.goldTint(context),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: _SettingsPalette.gold.withValues(alpha: .45),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        LucideIcons.shieldAlert,
                        size: 18,
                        color: _SettingsPalette.blue(context),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Permission is required to install APK updates from VTIndex.',
                          style: TextStyle(
                            color: colors.onSurface,
                            fontSize: 12,
                            height: 1.35,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 20),
              SizedBox(
                height: 54,
                child: FilledButton(
                  onPressed: isBusy
                      ? null
                      : isReady
                      ? _installUpdate
                      : _downloadUpdate,
                  style: FilledButton.styleFrom(
                    backgroundColor: _SettingsPalette.navy,
                    foregroundColor: Colors.white,
                    shape: const StadiumBorder(),
                  ),
                  child: isBusy
                      ? Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Text(
                              _phase == _MandatorySheetPhase.verifying
                                  ? 'Verifying…'
                                  : 'Downloading…',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        )
                      : Text(
                          isReady
                              ? 'Install now'
                              : isError
                              ? 'Try Again'
                              : 'Download update',
                          style: const TextStyle(fontWeight: FontWeight.w700),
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

enum _UpdatePhase {
  idle,
  checking,
  updateAvailable,
  downloading,
  verifying,
  upToDate,
  readyToInstall,
  error,
}

class BrokerVersionManagementPage extends StatefulWidget {
  const BrokerVersionManagementPage({super.key, this.onBack});

  final VoidCallback? onBack;

  @override
  State<BrokerVersionManagementPage> createState() =>
      _BrokerVersionManagementPageState();
}

class _BrokerVersionManagementPageState
    extends State<BrokerVersionManagementPage>
    with SingleTickerProviderStateMixin {
  static const _updateChannel = MethodChannel('com.vtindex.crm/app_update');
  static const _cachedApkPathKey = 'vt_cached_update_apk_path';
  static const _cachedVersionKey = 'vt_cached_update_version';
  static const _cachedBuildKey = 'vt_cached_update_build';
  static const _cachedDescriptionKey = 'vt_cached_update_description';
  late final AnimationController _updateOrbController = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 6),
  );

  _UpdatePhase _phase = _UpdatePhase.idle;
  double? _downloadProgress;
  String? _updateMessage;
  String? _resultDetail;
  String? _downloadedApkPath;
  String? _availableVersionLabel;
  String? _availableDescription;
  int? _downloadedVersionCode;
  bool _installPermissionRequired = false;
  bool _cancelRequested = false;
  Transfer? _activeTransfer;
  late final Future<PackageInfo> _packageInfoFuture =
      PackageInfo.fromPlatform();

  bool get _isBusy =>
      _phase == _UpdatePhase.checking ||
      _phase == _UpdatePhase.downloading ||
      _phase == _UpdatePhase.verifying;

  bool get _hasCachedUpdate =>
      _downloadedApkPath != null && _availableVersionLabel != null;

  @override
  void initState() {
    super.initState();
    unawaited(_loadCachedUpdate());
  }

  Future<void> _loadCachedUpdate() async {
    if (!io.Platform.isAndroid) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final path = prefs.getString(_cachedApkPathKey);
      final version = prefs.getString(_cachedVersionKey);
      final build = prefs.getInt(_cachedBuildKey);
      final description = prefs.getString(_cachedDescriptionKey)?.trim();
      if (path == null ||
          path.isEmpty ||
          version == null ||
          version.isEmpty ||
          build == null) {
        return;
      }
      if (!await io.File(path).exists()) {
        await _clearCachedUpdate();
        return;
      }
      final installedInfo = await PackageInfo.fromPlatform();
      final installedBuild = int.tryParse(installedInfo.buildNumber) ?? -1;
      final stillNewer = isAppReleaseNewer(
        installedVersion: installedInfo.version,
        installedBuild: installedBuild,
        candidateVersion: version,
        candidateBuild: build,
      );
      if (!stillNewer) {
        await _clearCachedUpdate(deleteFile: true, knownPath: path);
        return;
      }
      if (!mounted) return;
      setState(() {
        _downloadedApkPath = path;
        _availableVersionLabel = version;
        _availableDescription =
            (description != null && description.isNotEmpty) ? description : null;
        _downloadedVersionCode = build;
      });
    } catch (_) {}
  }

  Future<void> _saveCachedUpdate({
    required String path,
    required String version,
    required int build,
    String? description,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_cachedApkPathKey, path);
    await prefs.setString(_cachedVersionKey, version);
    await prefs.setInt(_cachedBuildKey, build);
    final trimmed = description?.trim() ?? '';
    if (trimmed.isNotEmpty) {
      await prefs.setString(_cachedDescriptionKey, trimmed);
    } else {
      await prefs.remove(_cachedDescriptionKey);
    }
  }

  String _readyToInstallDetail({
    required String version,
    String? description,
    String? fallback,
  }) {
    final trimmed = description?.trim() ?? '';
    if (trimmed.isNotEmpty) return trimmed;
    return fallback ?? 'Version $version is verified and ready to install.';
  }

  Future<void> _clearCachedUpdate({
    bool deleteFile = false,
    String? knownPath,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final path = knownPath ?? prefs.getString(_cachedApkPathKey);
    await prefs.remove(_cachedApkPathKey);
    await prefs.remove(_cachedVersionKey);
    await prefs.remove(_cachedBuildKey);
    await prefs.remove(_cachedDescriptionKey);
    if (deleteFile && path != null && path.isNotEmpty) {
      try {
        final file = io.File(path);
        if (await file.exists()) {
          await file.delete();
        }
      } catch (_) {}
    }
    if (mounted) {
      setState(() {
        _downloadedApkPath = null;
        _availableVersionLabel = null;
        _availableDescription = null;
        _downloadedVersionCode = null;
      });
    }
  }

  Future<void> _installCachedUpdate() async {
    final path = _downloadedApkPath;
    final version = _availableVersionLabel;
    if (path == null || version == null) return;
    if (!await io.File(path).exists()) {
      await _clearCachedUpdate();
      if (mounted) {
        await _checkForUpdates();
      }
      return;
    }
    if (!mounted) return;
    setState(() {
      _phase = _UpdatePhase.readyToInstall;
      _updateMessage = 'Update ready to install';
      _resultDetail = _readyToInstallDetail(
        version: version,
        description: _availableDescription,
      );
    });
    await _openDownloadedUpdate(path);
  }

  @override
  void dispose() {
    _cancelRequested = true;
    unawaited(_activeTransfer?.cancel());
    _updateOrbController.dispose();
    super.dispose();
  }

  void _resetToMenu() {
    _updateOrbController.stop();
    setState(() {
      _phase = _UpdatePhase.idle;
      _downloadProgress = null;
      _updateMessage = null;
      _resultDetail = null;
      _installPermissionRequired = false;
      if (_downloadedApkPath == null) {
        _availableVersionLabel = null;
        _availableDescription = null;
      }
    });
  }

  Future<void> _checkForUpdates() async {
    if (_isBusy) return;
    if (!io.Platform.isAndroid) {
      showAppMessage('APK updates are available in the Android app.');
      return;
    }

    setState(() {
      _phase = _UpdatePhase.checking;
      _downloadProgress = null;
      _updateMessage = 'Checking for updates…';
      _resultDetail = null;
      _installPermissionRequired = false;
      _cancelRequested = false;
    });
    _updateOrbController.repeat();

    String? advertisedReleaseVersion;
    String? advertisedReleaseDescription;
    try {
      final installedInfo = await PackageInfo.fromPlatform();
      if (_cancelRequested) return;

      // Read release metadata before downloading the APK.
      final metadata = await _fetchAppUpdateMetadata();
      if (metadata != null) {
        final serverVersion = metadata.version;
        advertisedReleaseVersion = serverVersion;
        advertisedReleaseDescription = metadata.description;
        final serverBuild = metadata.versionCode;
        final installedBuild = int.tryParse(installedInfo.buildNumber) ?? -1;
        final metadataSaysCurrent = !isAppReleaseNewer(
          installedVersion: installedInfo.version,
          installedBuild: installedBuild,
          candidateVersion: serverVersion,
          candidateBuild: serverBuild,
        );
        debugPrint(
          '[VersionManagement] Release metadata: installed=${installedInfo.version} (${installedInfo.buildNumber}), server=$serverVersion (${serverBuild?.toString() ?? 'unknown'})',
        );
        if (metadata.available && metadataSaysCurrent) {
          await _clearCachedUpdate(deleteFile: true);
          if (_cancelRequested) return;
          if (mounted) {
            setState(() {
              _phase = _UpdatePhase.upToDate;
              _availableDescription = advertisedReleaseDescription;
              _updateMessage = 'You’re up to date!';
              _resultDetail =
                  'Installed version ${installedInfo.version} is the latest release.';
              _downloadProgress = null;
            });
          }
          return;
        }

        // Reuse an already-downloaded APK if it is at least as new as the
        // server's advertised release and still newer than the installed app.
        if (_downloadedApkPath == null) {
          await _loadCachedUpdate();
        }
        final cachedPath = _downloadedApkPath;
        final cachedVersion = _availableVersionLabel;
        final cachedBuild = _downloadedVersionCode;
        if (cachedPath != null &&
            cachedVersion != null &&
            cachedBuild != null &&
            await io.File(cachedPath).exists()) {
          final serverIsNewerThanCached =
              serverVersion.isNotEmpty &&
              isAppReleaseNewer(
                installedVersion: cachedVersion,
                installedBuild: cachedBuild,
                candidateVersion: serverVersion,
                candidateBuild: serverBuild,
              );
          final cachedIsNewerThanInstalled = isAppReleaseNewer(
            installedVersion: installedInfo.version,
            installedBuild: installedBuild,
            candidateVersion: cachedVersion,
            candidateBuild: cachedBuild,
          );
          if (!serverIsNewerThanCached && cachedIsNewerThanInstalled) {
            final nextDescription =
                advertisedReleaseDescription ?? _availableDescription;
            if (advertisedReleaseDescription != null &&
                advertisedReleaseDescription != _availableDescription) {
              await _saveCachedUpdate(
                path: cachedPath,
                version: cachedVersion,
                build: cachedBuild,
                description: advertisedReleaseDescription,
              );
            }
            if (_cancelRequested) return;
            if (mounted) {
              setState(() {
                _phase = _UpdatePhase.readyToInstall;
                _availableDescription = nextDescription;
                _updateMessage = 'Update ready to install';
                _resultDetail = _readyToInstallDetail(
                  version: cachedVersion,
                  description: nextDescription,
                  fallback:
                      'Version $cachedVersion is already downloaded and ready to install.',
                );
                _downloadProgress = null;
              });
            }
            return;
          }
        }

        if (metadata.available && !metadataSaysCurrent) {
          if (_cancelRequested) return;
          if (mounted) {
            setState(() {
              _phase = _UpdatePhase.updateAvailable;
              _availableVersionLabel = serverVersion;
              _availableDescription = advertisedReleaseDescription;
              _updateMessage = 'Update available';
              _resultDetail =
                  'A new version of VTIndex is available to download.';
              _downloadProgress = null;
            });
          }
          return;
        }
      }

      // Fallback when version metadata is unavailable: download & inspect APK.
      await _downloadVerifiedUpdate(
        advertisedReleaseVersion: advertisedReleaseVersion,
        advertisedReleaseDescription: advertisedReleaseDescription,
      );
    } catch (error) {
      if (_cancelRequested) return;
      debugPrint('[VersionManagement] Update check failed: $error');
      if (mounted) {
        setState(() {
          _phase = _UpdatePhase.error;
          _updateMessage = 'Could not check for updates';
          _resultDetail =
              'Unable to verify the latest release. Check your connection and try again.';
        });
      }
    } finally {
      if (!_isBusy || _phase == _UpdatePhase.checking) {
        _updateOrbController.stop();
      }
    }
  }

  Future<void> _downloadVerifiedUpdate({
    String? advertisedReleaseVersion,
    String? advertisedReleaseDescription,
  }) async {
    if (_phase == _UpdatePhase.downloading ||
        _phase == _UpdatePhase.verifying) {
      return;
    }
    final targetVersion = advertisedReleaseVersion ?? _availableVersionLabel;
    final targetDescription =
        advertisedReleaseDescription ?? _availableDescription;

    setState(() {
      _phase = _UpdatePhase.downloading;
      _downloadProgress = null;
      _updateMessage = 'Downloading update…';
      _resultDetail = null;
      _installPermissionRequired = false;
      _cancelRequested = false;
    });
    _updateOrbController.repeat();

    String? reservedFileName;
    Transfer? activeTransfer;
    VoidCallback? progressListener;
    try {
      final installedInfo = await PackageInfo.fromPlatform();
      if (_cancelRequested) return;

      final downloadUri = AuthApi.instance.baseUri.replace(
        path: '/api/pub/apk/download/',
        query: null,
        fragment: null,
      );
      final fileName = await _reserveUniqueDownloadFileName(
        'VTIndex-latest.apk',
      );
      reservedFileName = fileName;
      final task = DownloadTask(
        url: downloadUri.toString(),
        filename: fileName,
        baseDirectory: BaseDirectory.applicationSupport,
        directory: 'downloads',
        updates: Updates.statusAndProgress,
        allowPause: true,
        transferHints: {TransferHint.userInitiated, TransferHint.largeFile},
      );
      final transfer = await FileDownloader().transfers.start(task);
      activeTransfer = transfer;
      _activeTransfer = transfer;
      _releaseReservedDownloadFileName(fileName);
      reservedFileName = null;
      _DownloadLifecycleObserver.attach(transfer, fileName);

      if (_cancelRequested) {
        await transfer.cancel();
        return;
      }

      void listener() {
        final progress = transfer.progressNotifier.value;
        if (!mounted || _cancelRequested) return;
        setState(() {
          _downloadProgress = progress;
        });
      }

      progressListener = listener;
      transfer.progressNotifier.addListener(listener);
      listener();

      final result = await transfer.result;
      debugPrint(
        '[VersionManagement] APK download finished: status=${result.status}',
      );
      if (_cancelRequested || result.status == TaskStatus.canceled) {
        return;
      }
      if (result.status != TaskStatus.complete) {
        throw StateError('The APK download did not complete.');
      }
      if (mounted) {
        setState(() {
          _phase = _UpdatePhase.verifying;
          _updateMessage = 'Verifying update…';
        });
      }

      final apkFile = await transfer.file;
      if (!await _hasExpectedDownloadSignature(apkFile, fileName)) {
        throw StateError('The downloaded file is not a valid APK.');
      }
      final apkInfo = await _updateChannel.invokeMapMethod<String, dynamic>(
        'getApkInfo',
        {'path': apkFile.path},
      );
      if (apkInfo == null ||
          apkInfo['packageName'] != installedInfo.packageName) {
        throw StateError('The APK does not belong to this application.');
      }

      final installedBuild = int.tryParse(installedInfo.buildNumber) ?? -1;
      final availableBuild = (apkInfo['versionCode'] as num?)?.toInt() ?? -1;
      if (installedBuild < 0 || availableBuild < 0) {
        throw StateError('Version codes could not be read.');
      }
      final availableName = (apkInfo['versionName'] ?? availableBuild)
          .toString();
      debugPrint(
        '[VersionManagement] Version check: installed=${installedInfo.version} ($installedBuild), available=$availableName ($availableBuild)',
      );
      final apkIsNewer = isAppReleaseNewer(
        installedVersion: installedInfo.version,
        installedBuild: installedBuild,
        candidateVersion: availableName,
        candidateBuild: availableBuild,
      );
      if (!apkIsNewer) {
        final metadataAdvertisesNewer =
            targetVersion != null &&
            targetVersion.isNotEmpty &&
            compareAppVersionStrings(targetVersion, installedInfo.version) > 0;
        if (metadataAdvertisesNewer) {
          final message =
              'Release metadata advertises $targetVersion, but the downloaded APK is $availableName (build $availableBuild). The server APK and release metadata do not match. Please contact support or retry after the release is corrected.';
          debugPrint('[VersionManagement] RELEASE MISMATCH: $message');
          if (mounted) {
            setState(() {
              _phase = _UpdatePhase.error;
              _updateMessage = 'Release file mismatch';
              _resultDetail = message;
              _downloadProgress = null;
            });
          }
        } else if (mounted) {
          setState(() {
            _phase = _UpdatePhase.upToDate;
            _updateMessage = 'You’re up to date!';
            _resultDetail =
                'Installed version ${installedInfo.version} is the latest release.';
            _downloadProgress = null;
          });
        }
        return;
      }

      if (_cancelRequested) return;
      await _saveCachedUpdate(
        path: apkFile.path,
        version: availableName,
        build: availableBuild,
        description: targetDescription,
      );
      if (mounted) {
        setState(() {
          _phase = _UpdatePhase.readyToInstall;
          _downloadedApkPath = apkFile.path;
          _availableVersionLabel = availableName;
          _availableDescription = targetDescription;
          _downloadedVersionCode = availableBuild;
          _updateMessage = 'Update ready to install';
          _resultDetail = _readyToInstallDetail(
            version: availableName,
            description: targetDescription,
          );
        });
      }
    } catch (error) {
      if (_cancelRequested) return;
      debugPrint('[VersionManagement] Update download failed: $error');
      if (mounted) {
        setState(() {
          _phase = _UpdatePhase.error;
          _updateMessage = 'Could not download update';
          _resultDetail =
              'Unable to download the latest release. Check your connection and try again.';
        });
      }
    } finally {
      if (activeTransfer != null && progressListener != null) {
        activeTransfer.progressNotifier.removeListener(progressListener);
      }
      if (identical(_activeTransfer, activeTransfer)) {
        _activeTransfer = null;
      }
      if (reservedFileName != null) {
        _releaseReservedDownloadFileName(reservedFileName);
      }
      _updateOrbController.stop();
      if (_cancelRequested && mounted && _isBusy) {
        setState(() {
          _phase = _UpdatePhase.idle;
          _downloadProgress = null;
          _updateMessage = null;
          _resultDetail = null;
        });
      }
    }
  }

  Future<void> _openDownloadedUpdate(String apkPath) async {
    try {
      final result = await _updateChannel.invokeMethod<String>('installApk', {
        'path': apkPath,
      });
      if (!mounted) return;
      if (result == 'permission_required') {
        setState(() {
          _installPermissionRequired = true;
          _resultDetail =
              'Allow VTIndex to install unknown apps in Android settings, then tap Install now below.';
        });
      } else if (result == 'installer_launched') {
        setState(() {
          _installPermissionRequired = false;
          _resultDetail =
              'Android’s installer is open. Confirm the installation in the system prompt.';
        });
      }
    } on PlatformException catch (error) {
      debugPrint(
        '[VersionManagement] Could not open Android installer: $error',
      );
      if (mounted) {
        setState(() {
          _phase = _UpdatePhase.error;
          _updateMessage = 'Could not open installer';
          _resultDetail =
              'Android could not launch the package installer. Tap Try Again to retry.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return ColoredBox(
      color: theme.scaffoldBackgroundColor,
      child: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 380),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                child: _isBusy
                    ? _buildCheckingState(
                        context,
                        key: const ValueKey('checking'),
                      )
                    : _phase != _UpdatePhase.idle
                    ? _buildUpdateResult(
                        context,
                        key: ValueKey('result_${_phase.name}'),
                      )
                    : _buildUpdateMenu(context, key: const ValueKey('menu')),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildUpdateMenu(BuildContext context, {Key? key}) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return ColoredBox(
      color: colors.surface,
      child: LayoutBuilder(
        builder: (context, viewport) => ListView(
          key: key,
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 28),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 680),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      constraints: BoxConstraints(
                        minHeight: viewport.maxHeight * .4,
                      ),
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: theme.brightness == Brightness.dark
                              ? const [Color(0xFF173B70), Color(0xFF0B1D35)]
                              : const [Color(0xFFFFF8E8), Color(0xFFEAF1FA)],
                        ),
                        borderRadius: BorderRadius.circular(28),
                        border: Border.all(
                          color: _SettingsPalette.gold.withValues(alpha: .55),
                        ),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 7,
                            ),
                            decoration: BoxDecoration(
                              color: _SettingsPalette.gold.withValues(
                                alpha: .18,
                              ),
                              borderRadius: BorderRadius.circular(24),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  LucideIcons.shieldCheck,
                                  size: 14,
                                  color: _SettingsPalette.blue(context),
                                ),
                                const SizedBox(width: 7),
                                Text(
                                  'VERSION MANAGEMENT',
                                  style: TextStyle(
                                    color: _SettingsPalette.blue(context),
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 1,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 28),
                          Container(
                            width: 96,
                            height: 96,
                            padding: const EdgeInsets.all(13),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: .82),
                              borderRadius: BorderRadius.circular(28),
                              boxShadow: [
                                BoxShadow(
                                  color: _SettingsPalette.navy.withValues(
                                    alpha: .10,
                                  ),
                                  blurRadius: 20,
                                  offset: const Offset(0, 8),
                                ),
                              ],
                            ),
                            child: Image.asset(
                              'assets/images/vtindex_logo_img.png',
                              fit: BoxFit.contain,
                            ),
                          ),
                          const SizedBox(height: 20),
                          Text(
                            'VTIndex',
                            style: TextStyle(
                              color: colors.onSurface,
                              fontSize: 30,
                              fontWeight: FontWeight.w900,
                              letterSpacing: -.5,
                            ),
                          ),
                          const SizedBox(height: 10),
                          FutureBuilder<PackageInfo>(
                            future: _packageInfoFuture,
                            builder: (context, snapshot) {
                              final info = snapshot.data;
                              return Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 8,
                                ),
                                decoration: BoxDecoration(
                                  color: colors.surface.withValues(alpha: .78),
                                  borderRadius: BorderRadius.circular(24),
                                  border: Border.all(
                                    color: theme.dividerColor.withValues(
                                      alpha: .5,
                                    ),
                                  ),
                                ),
                                child: Text(
                                  info == null
                                      ? 'Loading installed version...'
                                      : 'Installed version  ${info.version}',
                                  style: TextStyle(
                                    color: colors.onSurfaceVariant,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              );
                            },
                          ),
                          const SizedBox(height: 18),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 310),
                            child: Text(
                              'Review your installed version and securely install the latest VTIndex release.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: colors.onSurfaceVariant,
                                fontSize: 12,
                                height: 1.5,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 22),
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: colors.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(
                          color: theme.dividerColor.withValues(alpha: .7),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 46,
                                height: 46,
                                decoration: BoxDecoration(
                                  color: _SettingsPalette.goldTint(context),
                                  borderRadius: BorderRadius.circular(15),
                                ),
                                child: Icon(
                                  LucideIcons.refreshCw,
                                  color: _SettingsPalette.blue(context),
                                  size: 20,
                                ),
                              ),
                              const SizedBox(width: 13),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Software updates',
                                      style: TextStyle(
                                        color: colors.onSurface,
                                        fontSize: 16,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      _hasCachedUpdate
                                          ? 'Version $_availableVersionLabel is ready to install'
                                          : 'Check for the latest release',
                                      style: TextStyle(
                                        color: colors.onSurfaceVariant,
                                        fontSize: 11,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 18),
                          Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: colors.surface,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: theme.dividerColor.withValues(
                                  alpha: .55,
                                ),
                              ),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Padding(
                                  padding: const EdgeInsets.only(top: 1),
                                  child: Icon(
                                    LucideIcons.info,
                                    size: 18,
                                    color: _SettingsPalette.blue(context),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    _hasCachedUpdate
                                        ? 'Version $_availableVersionLabel has already been downloaded and verified. Tap Install now when you’re ready.'
                                        : 'Ready to check whether a newer release is available.',
                                    style: TextStyle(
                                      color: colors.onSurfaceVariant,
                                      fontSize: 12,
                                      height: 1.45,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),
                          if (_hasCachedUpdate)
                            Row(
                              children: [
                                Expanded(
                                  child: SizedBox(
                                    height: 52,
                                    child: OutlinedButton(
                                      onPressed: _checkForUpdates,
                                      style: OutlinedButton.styleFrom(
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            16,
                                          ),
                                        ),
                                        side: BorderSide(
                                          color: theme.dividerColor.withValues(
                                            alpha: .85,
                                          ),
                                        ),
                                      ),
                                      child: const Text(
                                        'Check again',
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: SizedBox(
                                    height: 52,
                                    child: FilledButton(
                                      onPressed: _installCachedUpdate,
                                      style: FilledButton.styleFrom(
                                        backgroundColor: _SettingsPalette.navy,
                                        foregroundColor: Colors.white,
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            16,
                                          ),
                                        ),
                                        textStyle: const TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                      child: const Text('Install now'),
                                    ),
                                  ),
                                ),
                              ],
                            )
                          else
                            SizedBox(
                              height: 54,
                              child: FilledButton.icon(
                                onPressed: _checkForUpdates,
                                icon: const Icon(
                                  LucideIcons.refreshCw,
                                  size: 18,
                                ),
                                label: const Text('Check for Updates'),
                                style: FilledButton.styleFrom(
                                  backgroundColor: _SettingsPalette.navy,
                                  foregroundColor: Colors.white,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                  textStyle: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ),
                          const SizedBox(height: 15),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                LucideIcons.lockKeyhole,
                                size: 15,
                                color: colors.onSurfaceVariant,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Downloads are verified before Android opens the installer. Android will ask you to confirm installation.',
                                  style: TextStyle(
                                    color: colors.onSurfaceVariant,
                                    fontSize: 11,
                                    height: 1.45,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCheckingState(BuildContext context, {Key? key}) {
    final colors = Theme.of(context).colorScheme;
    final progress = _downloadProgress;
    final hasProgress =
        _phase == _UpdatePhase.downloading &&
        progress != null &&
        progress >= 0;
    final clampedProgress = hasProgress
        ? progress.clamp(0.0, 1.0).toDouble()
        : 0.0;

    final phaseTitle = switch (_phase) {
      _UpdatePhase.downloading => 'Downloading update…',
      _UpdatePhase.verifying => 'Verifying update…',
      _ => 'Checking for updates…',
    };
    final phaseSubtitle = switch (_phase) {
      _UpdatePhase.downloading =>
        hasProgress
            ? '${(clampedProgress * 100).round()}% downloaded'
            : 'Preparing download…',
      _UpdatePhase.verifying =>
        'Verifying package signature and version before installing.',
      _ => 'Please wait while we check for the latest release.',
    };

    return LayoutBuilder(
      key: key,
      builder: (context, constraints) {
        final canvasSize = math
            .min(320.0, math.max(200.0, constraints.maxWidth - 56.0))
            .clamp(200.0, constraints.maxHeight < 620 ? 250.0 : 320.0)
            .toDouble();

        return SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 20),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: math.max(0.0, constraints.maxHeight - 40),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                  AnimatedBuilder(
                    animation: _updateOrbController,
                    builder: (context, _) {
                      final t = _updateOrbController.value;
                      final angle = t * math.pi * 2;
                      final pulse = 1.0 + 0.045 * math.sin(angle * 2);
                      final coreSize = canvasSize * 0.60 * pulse;

                      double mergeWave(double freq, double phase) =>
                          0.5 - 0.5 * math.cos(angle * freq + phase);

                      final orbitRadius = canvasSize * 0.27;
                      final r1 =
                          canvasSize * 0.082 + orbitRadius * mergeWave(2, 0.0);
                      final r2 =
                          canvasSize * 0.082 +
                          orbitRadius * mergeWave(2, math.pi / 2);
                      final r3 =
                          canvasSize * 0.082 +
                          orbitRadius * mergeWave(2, math.pi);
                      final r4 =
                          canvasSize * 0.082 +
                          orbitRadius * mergeWave(2, 3 * math.pi / 2);

                      final center = canvasSize / 2;
                      Widget orbAt(
                        double theta,
                        double radius,
                        Color color,
                        double size,
                      ) {
                        final dx = center + math.cos(theta) * radius - size / 2;
                        final dy = center + math.sin(theta) * radius - size / 2;
                        return Positioned(
                          left: dx,
                          top: dy,
                          child: _updateOrb(color, size),
                        );
                      }

                      Widget rippleRing(double offset) {
                        final raw = (t * 2 + offset) % 1.0;
                        final eased = Curves.easeOutCubic.transform(raw);
                        final size =
                            canvasSize * 0.60 + canvasSize * 0.34 * eased;
                        final alpha = (1.0 - eased) * (1.0 - eased) * 0.24;
                        return Container(
                          width: size,
                          height: size,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: const Color(0xFF246BFD)
                                  .withValues(alpha: alpha),
                              width: 2.2,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFF246BFD)
                                    .withValues(alpha: alpha * 0.6),
                                blurRadius: 24,
                                spreadRadius: 4,
                              ),
                            ],
                          ),
                        );
                      }

                      return SizedBox(
                        width: canvasSize,
                        height: canvasSize,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            rippleRing(0.0),
                            rippleRing(0.5),
                            Container(
                              width: coreSize + 24,
                              height: coreSize + 24,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                boxShadow: [
                                  BoxShadow(
                                    color: const Color(0xFF246BFD).withValues(
                                      alpha: 0.22 + 0.08 * math.sin(angle * 2),
                                    ),
                                    blurRadius: 42,
                                    spreadRadius: 6,
                                  ),
                                ],
                              ),
                            ),
                            ColorFiltered(
                              colorFilter: const ColorFilter.matrix([
                                1,
                                0,
                                0,
                                0,
                                0,
                                0,
                                1,
                                0,
                                0,
                                0,
                                0,
                                0,
                                1,
                                0,
                                0,
                                0,
                                0,
                                0,
                                20,
                                -2100,
                              ]),
                              child: ImageFiltered(
                                imageFilter: ImageFilter.blur(
                                  sigmaX: 15,
                                  sigmaY: 15,
                                ),
                                child: SizedBox(
                                  width: canvasSize,
                                  height: canvasSize,
                                  child: Stack(
                                    alignment: Alignment.center,
                                    children: [
                                      Container(
                                        width: coreSize,
                                        height: coreSize,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          gradient: SweepGradient(
                                            transform: GradientRotation(angle),
                                            colors: const [
                                              Color(0xFF246BFD),
                                              Color(0xFF1D4ED8),
                                              Color(0xFF3B82F6),
                                              Color(0xFFD6AD55),
                                              Color(0xFF60A5FA),
                                              Color(0xFF246BFD),
                                            ],
                                            stops: const [
                                              0,
                                              .45,
                                              .80,
                                              .89,
                                              .94,
                                              1,
                                            ],
                                          ),
                                        ),
                                      ),
                                      orbAt(
                                        angle,
                                        r1,
                                        const Color(0xFF246BFD),
                                        canvasSize * 0.14 -
                                            canvasSize *
                                                0.03 *
                                                mergeWave(2, 0.0),
                                      ),
                                      orbAt(
                                        angle + math.pi / 2,
                                        r2,
                                        const Color(0xFFD6AD55),
                                        canvasSize * 0.13 -
                                            canvasSize *
                                                0.024 *
                                                mergeWave(2, math.pi / 2),
                                      ),
                                      orbAt(
                                        angle + math.pi,
                                        r3,
                                        const Color(0xFF60A5FA),
                                        canvasSize * 0.112 -
                                            canvasSize *
                                                0.024 *
                                                mergeWave(2, math.pi),
                                      ),
                                      orbAt(
                                        angle + 3 * math.pi / 2,
                                        r4,
                                        const Color(0xFF3B82F6),
                                        canvasSize * 0.124 -
                                            canvasSize *
                                                0.024 *
                                                mergeWave(2, 3 * math.pi / 2),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 28),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 300),
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: Curves.easeInCubic,
                    transitionBuilder: (child, animation) => FadeTransition(
                      opacity: animation,
                      child: SlideTransition(
                        position: Tween<Offset>(
                          begin: const Offset(0, 0.14),
                          end: Offset.zero,
                        ).animate(animation),
                        child: child,
                      ),
                    ),
                    child: Column(
                      key: ValueKey<_UpdatePhase>(_phase),
                      children: [
                        Text(
                          phaseTitle,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: colors.onSurface,
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 10),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 300),
                          child: Text(
                            phaseSubtitle,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: colors.onSurfaceVariant,
                              height: 1.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_phase == _UpdatePhase.downloading) ...[
                    const SizedBox(height: 20),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 260),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: LinearProgressIndicator(
                          value: hasProgress ? clampedProgress : null,
                          minHeight: 6,
                          backgroundColor: colors.surfaceContainerHighest,
                          color: _SettingsPalette.gold,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      );
    }

  Widget _updateOrb(Color color, double size) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: color,
      shape: BoxShape.circle,
      boxShadow: [
        BoxShadow(color: color.withValues(alpha: .45), blurRadius: 16),
      ],
    ),
  );

  Widget _buildUpdateResult(BuildContext context, {Key? key}) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isAvailable = _phase == _UpdatePhase.updateAvailable;
    final isReady = _phase == _UpdatePhase.readyToInstall;
    final isLatest = _phase == _UpdatePhase.upToDate;
    final isError = _phase == _UpdatePhase.error;

    final badgeColors = isLatest
        ? const [Color(0xFF159B6A), Color(0xFF0E7C54)]
        : isError
        ? [colors.error, const Color(0xFFD97706)]
        : const [_SettingsPalette.navy, Color(0xFF246BFD)];

    final badgeIcon = isAvailable
        ? Icons.download_rounded
        : isReady
        ? Icons.system_update_rounded
        : isLatest
        ? Icons.check_rounded
        : Icons.error_outline_rounded;

    final title =
        _updateMessage ??
        (isAvailable
            ? 'Update available'
            : isReady
            ? 'Update ready to install'
            : isLatest
            ? 'You’re up to date!'
            : 'Update check failed');

    final subtitle =
        _resultDetail ??
        (isLatest
            ? 'You have the latest version.'
            : 'Update check complete.');

    return Center(
      key: key,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Container(
                          width: 108,
                          height: 108,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: badgeColors,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: badgeColors.first.withValues(alpha: .28),
                                blurRadius: 28,
                              ),
                            ],
                          ),
                          child: Icon(badgeIcon, color: Colors.white, size: 48),
                        ),
                      ),
                      const SizedBox(height: 26),
                      Text(
                        title,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: colors.onSurface,
                          fontSize: 24,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      if ((isAvailable || isReady) &&
                          _availableVersionLabel != null) ...[
                        const SizedBox(height: 10),
                        Center(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: _SettingsPalette.goldTint(context),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              'Version $_availableVersionLabel',
                              style: TextStyle(
                                color: _SettingsPalette.blue(context),
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 14),
                      if (subtitle.contains('\n') || subtitle.length > 120)
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: colors.surfaceContainerLow,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: theme.dividerColor.withValues(alpha: .65),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(
                                    LucideIcons.sparkles,
                                    size: 15,
                                    color: _SettingsPalette.blue(context),
                                  ),
                                  const SizedBox(width: 7),
                                  Text(
                                    'Release notes',
                                    style: TextStyle(
                                      color: colors.onSurface,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Text(
                                subtitle,
                                textAlign: TextAlign.start,
                                style: TextStyle(
                                  color: colors.onSurfaceVariant,
                                  fontSize: 12.5,
                                  height: 1.55,
                                ),
                              ),
                            ],
                          ),
                        )
                      else
                        Text(
                          subtitle,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: colors.onSurfaceVariant,
                            height: 1.5,
                          ),
                        ),
                      if ((isAvailable || isReady || isLatest) &&
                          _availableDescription != null &&
                          _availableDescription!.trim().isNotEmpty &&
                          subtitle.trim() != _availableDescription!.trim()) ...[
                        const SizedBox(height: 16),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: colors.surfaceContainerLow,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: theme.dividerColor.withValues(alpha: .65),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(
                                    LucideIcons.sparkles,
                                    size: 15,
                                    color: _SettingsPalette.blue(context),
                                  ),
                                  const SizedBox(width: 7),
                                  Text(
                                    'Release notes',
                                    style: TextStyle(
                                      color: colors.onSurface,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Text(
                                _availableDescription!.trim(),
                                textAlign: TextAlign.start,
                                style: TextStyle(
                                  color: colors.onSurfaceVariant,
                                  fontSize: 12.5,
                                  height: 1.55,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      if (isReady && _installPermissionRequired) ...[
                        const SizedBox(height: 16),
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: _SettingsPalette.goldTint(context),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: _SettingsPalette.gold.withValues(alpha: .45),
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                LucideIcons.shieldAlert,
                                size: 18,
                                color: _SettingsPalette.blue(context),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'Permission is required to install APK updates from VTIndex.',
                                  style: TextStyle(
                                    color: colors.onSurface,
                                    fontSize: 12,
                                    height: 1.4,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 112),
              child: (isAvailable || isReady || isError)
                  ? Row(
                      children: [
                        Expanded(
                          child: SizedBox(
                            height: 52,
                            child: OutlinedButton(
                              onPressed: _resetToMenu,
                              style: OutlinedButton.styleFrom(
                                shape: const StadiumBorder(),
                                side: BorderSide(
                                  color: theme.dividerColor.withValues(
                                    alpha: .85,
                                  ),
                                ),
                              ),
                              child: Text(
                                isError ? 'Back' : 'Later',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: SizedBox(
                            height: 52,
                            child: FilledButton(
                              onPressed: isAvailable
                                  ? _downloadVerifiedUpdate
                                  : isReady && _downloadedApkPath != null
                                  ? () => _openDownloadedUpdate(
                                      _downloadedApkPath!,
                                    )
                                  : _checkForUpdates,
                              style: FilledButton.styleFrom(
                                backgroundColor: _SettingsPalette.navy,
                                foregroundColor: Colors.white,
                                shape: const StadiumBorder(),
                              ),
                              child: Text(
                                isAvailable
                                    ? 'Download'
                                    : isReady
                                    ? 'Install now'
                                    : 'Try Again',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    )
                  : SizedBox(
                      height: 52,
                      child: FilledButton(
                        onPressed: _resetToMenu,
                        style: FilledButton.styleFrom(
                          backgroundColor: _SettingsPalette.navy,
                          foregroundColor: Colors.white,
                          shape: const StadiumBorder(),
                        ),
                        child: const Text(
                          'Done',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class BrokerThemeModePage extends StatelessWidget {
  const BrokerThemeModePage({
    super.key,
    this.themeMode = ThemeMode.system,
    this.onThemeModeChanged,
  });

  final ThemeMode themeMode;
  final ValueChanged<ThemeMode>? onThemeModeChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final colors = theme.colorScheme;
    final accent = _SettingsPalette.gold;
    final pageBackground = theme.brightness == Brightness.dark
        ? _SettingsPalette.deepNavy
        : colors.surface;
    return ColoredBox(
      color: pageBackground,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 24),
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(16, 15, 16, 15),
            decoration: BoxDecoration(
              color: accent.withValues(
                alpha: theme.brightness == Brightness.dark ? .14 : .12,
              ),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: accent.withValues(alpha: .42)),
            ),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: .20),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    LucideIcons.palette,
                    color: _SettingsPalette.blue(context),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Theme Settings',
                    style: TextStyle(
                      color: colors.onSurface,
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Choose your preferred display mode. You can also switch automatically based on your system settings.',
            style: TextStyle(color: muted, fontSize: 12, height: 1.45),
          ),
          const SizedBox(height: 20),
          _ThemeModeCard(
            mode: ThemeMode.system,
            title: 'Auto',
            subtitle: 'Automatically adjusts to your device settings.',
            icon: LucideIcons.smartphone,
            selected: themeMode == ThemeMode.system,
            onTap: () => onThemeModeChanged?.call(ThemeMode.system),
          ),
          const SizedBox(height: 11),
          _ThemeModeCard(
            mode: ThemeMode.light,
            title: 'Light Mode',
            subtitle: 'A clean and bright experience.',
            icon: LucideIcons.sun,
            selected: themeMode == ThemeMode.light,
            onTap: () => onThemeModeChanged?.call(ThemeMode.light),
          ),
          const SizedBox(height: 16),
          _ThemeModeCard(
            mode: ThemeMode.dark,
            title: 'Dark Mode',
            subtitle: 'A sleek and focused experience.',
            icon: LucideIcons.moon,
            selected: themeMode == ThemeMode.dark,
            onTap: () => onThemeModeChanged?.call(ThemeMode.dark),
          ),
        ],
      ),
    );
  }
}

class _ThemeModeCard extends StatelessWidget {
  const _ThemeModeCard({
    required this.mode,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final ThemeMode mode;
  final String title;
  final String subtitle;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final blue = _SettingsPalette.blue(context);
    final gold = _SettingsPalette.gold;
    final selectedBackground = gold.withValues(
      alpha: theme.brightness == Brightness.dark ? .20 : .13,
    );
    final selectedBorder = gold;
    final titleColor = colors.onSurface;
    final subtitleColor = colors.onSurfaceVariant;
    return Material(
      color: selected
          ? selectedBackground
          : (theme.brightness == Brightness.dark
                ? _SettingsPalette.deepNavy.withValues(alpha: .55)
                : colors.surface),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: () {
          AppHaptics.selectionClick();
          onTap();
        },
        borderRadius: BorderRadius.circular(14),
        child: Container(
          height: 98,
          padding: const EdgeInsets.fromLTRB(12, 9, 10, 9),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected
                  ? selectedBorder
                  : Theme.of(context).dividerColor.withValues(alpha: .65),
              width: selected ? 1.2 : .8,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: gold.withValues(alpha: .18),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 22, color: blue),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        color: titleColor,
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 7),
                    Text(
                      subtitle,
                      style: TextStyle(
                        color: subtitleColor,
                        fontSize: 10.5,
                        height: 1.3,
                      ),
                    ),
                  ],
                ),
              ),
              _ThemePreview(mode: mode),
              const SizedBox(width: 10),
              Icon(
                selected ? LucideIcons.circleCheck : LucideIcons.circle,
                size: 18,
                color: selected
                    ? gold
                    : colors.onSurfaceVariant.withValues(alpha: .45),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ThemePreview extends StatelessWidget {
  const _ThemePreview({required this.mode});
  final ThemeMode mode;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 58,
      height: 76,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(7),
        child: mode == ThemeMode.system
            ? const Row(
                children: [
                  Expanded(child: _ThemePreviewPanel(dark: false)),
                  Expanded(child: _ThemePreviewPanel(dark: true)),
                ],
              )
            : _ThemePreviewPanel(dark: mode == ThemeMode.dark),
      ),
    );
  }
}

class _ThemePreviewPanel extends StatelessWidget {
  const _ThemePreviewPanel({required this.dark});
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final background = dark ? const Color(0xFF102A4C) : const Color(0xFFFFFFFF);
    final block = dark ? const Color(0xFF456184) : const Color(0xFFDCE5F1);
    return ColoredBox(
      color: background,
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(width: 24, height: 7, color: block),
            const SizedBox(height: 6),
            Row(
              children: [
                for (var i = 0; i < 3; i++)
                  Expanded(
                    child: Container(
                      height: 14,
                      margin: const EdgeInsets.only(right: 2),
                      color: block,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Container(width: 28, height: 5, color: block),
            const Spacer(),
            Container(height: 7, color: const Color(0xFFD6AD55)),
            const SizedBox(height: 3),
            Container(height: 7, color: const Color(0xFF173B70)),
          ],
        ),
      ),
    );
  }
}
