part of '../main.dart';

class _SettingsPalette {
  static const navy = Color(0xFF173B70);
  static const deepNavy = Color(0xFF102A4C);
  static const gold = Color(0xFFD6AD55);
  static const paleGold = Color(0xFFF7F0E1);

  static Color blue(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? const Color(0xFF8DB5F0) : navy;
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
                              _SettingsPalette.navy.withValues(alpha: theme.brightness == Brightness.dark ? .42 : .07),
                            ],
                          ),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: _SettingsPalette.gold.withValues(alpha: .48)),
                        ),
                        child: Row(children: [
                          Container(
                            width: 48,
                            height: 48,
                            decoration: BoxDecoration(
                              color: _SettingsPalette.gold.withValues(alpha: .18),
                              borderRadius: BorderRadius.circular(15),
                            ),
                            child: Icon(LucideIcons.settings2, color: _SettingsPalette.blue(context), size: 23),
                          ),
                          const SizedBox(width: 13),
                          Expanded(child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Settings', style: TextStyle(color: colors.onSurface, fontSize: 19, fontWeight: FontWeight.w900)),
                              const SizedBox(height: 4),
                              Text(
                                'Personalize your app experience, privacy, and preferences.',
                                style: TextStyle(color: colors.onSurfaceVariant, fontSize: 11, height: 1.4),
                              ),
                            ],
                          )),
                        ]),
                      ),
                      _SettingsSection(
                        title: 'PREFERENCES',
                        children: [
                          _SettingsTile(
                            icon: LucideIcons.sun,
                            title: 'Appearance',
                            subtitle: 'Choose light, dark, or follow your device.',
                            value: _themeModeLabel(widget.themeMode),
                            onTap: () => widget.onSelectPage?.call('Theme Mode'),
                          ),
                          const _SettingsDivider(),
                          _SettingsTile(
                            icon: LucideIcons.shieldCheck,
                            title: 'Privacy Policy',
                            subtitle: 'Review how your information is handled.',
                            onTap: () => widget.onSelectPage?.call('Privacy Policy'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 22),
                      _SettingsSection(
                        title: 'APPLICATION',
                        children: [
                          _SettingsAppVersionTile(
                            onTap: () => widget.onSelectPage?.call('Version Management'),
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
                          side: BorderSide(color: colors.error.withValues(alpha: .55)),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                    const SizedBox(height: 7),
                    Text(
                      'You can sign in again whenever you need.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: colors.onSurfaceVariant, fontSize: 11),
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
            border: Border.all(color: Theme.of(context).dividerColor.withValues(alpha: .65)),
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
                child: Icon(icon, size: 19, color: _SettingsPalette.blue(context)),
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
                            color: onTap == null ? colors.onSurfaceVariant : _SettingsPalette.blue(context),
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
  State<_SettingsAppVersionTile> createState() => _SettingsAppVersionTileState();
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
  late final AnimationController _updateOrbController = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 3),
  );

  bool _checkingForUpdates = false;
  double? _downloadProgress;
  String? _updateMessage;
  bool _smartUpdatesEnabled = false;
  bool _simulatedUpdateAvailable = false;
  late final Future<PackageInfo> _packageInfoFuture = PackageInfo.fromPlatform();

  @override
  void dispose() {
    _updateOrbController.dispose();
    super.dispose();
  }

  Future<void> _checkForUpdates() async {
    if (_checkingForUpdates) return;
    if (!io.Platform.isAndroid) {
      showAppMessage('APK updates are available in the Android app.');
      return;
    }

    setState(() {
      _checkingForUpdates = true;
      _downloadProgress = null;
      _updateMessage = 'Checking for updates…';
    });
    _updateOrbController.repeat();

    String? reservedFileName;
    String? advertisedReleaseVersion;
    Transfer? activeTransfer;
    VoidCallback? progressListener;
    try {
      final installedInfo = await PackageInfo.fromPlatform();

      // Read release metadata before creating a downloader task.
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
        var metadataResponse = await metadataRequest
            .close()
            .timeout(const Duration(seconds: 12));

        // Some deployments/proxies expose the client-prefixed API alias.
        // Retry that route on a missing primary metadata endpoint before
        // falling back to the large APK download.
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
          metadataResponse = await metadataRequest
              .close()
              .timeout(const Duration(seconds: 12));
        }
        if (metadataResponse.statusCode == io.HttpStatus.ok) {
          final metadataText = await utf8.decoder
              .bind(metadataResponse)
              .join()
              .timeout(const Duration(seconds: 12));
          final metadata = jsonDecode(metadataText) as Map<String, dynamic>;
          final serverVersion = (metadata['version'] ?? '').toString().trim();
          advertisedReleaseVersion = serverVersion;
          final serverBuildRaw = metadata['versionCode'];
          final serverBuild = serverBuildRaw is num
              ? serverBuildRaw.toInt()
              : int.tryParse(serverBuildRaw?.toString() ?? '');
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
          if (metadata['available'] == true && metadataSaysCurrent) {
            if (mounted) {
              setState(() {
                _updateMessage = 'You have the latest version.';
                _downloadProgress = null;
              });
              showAppMessage(
                'You have the latest version (${installedInfo.version}).',
              );
            }
            return;
          }
        } else {
          debugPrint(
            '[VersionManagement] Version metadata unavailable: HTTP ${metadataResponse.statusCode}; continuing with APK verification.',
          );
        }
      } finally {
        metadataClient.close(force: true);
      }

      if (mounted) {
        setState(() => _updateMessage = 'Downloading the latest APK…');
      }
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
        transferHints: {
          TransferHint.userInitiated,
          TransferHint.largeFile,
        },
      );
      final transfer = await FileDownloader().transfers.start(task);
      activeTransfer = transfer;
      _releaseReservedDownloadFileName(fileName);
      reservedFileName = null;
      _DownloadLifecycleObserver.attach(transfer, fileName);

      void listener() {
        final progress = transfer.progressNotifier.value;
        if (!mounted) return;
        setState(() {
          _downloadProgress = progress;
          _updateMessage = progress == null || progress < 0
              ? 'Downloading the latest APK…'
              : 'Downloading the latest APK (${(progress * 100).round()}%)';
        });
      }
      progressListener = listener;
      transfer.progressNotifier.addListener(listener);
      listener();

      final result = await transfer.result;
      debugPrint('[VersionManagement] APK download finished: status=${result.status}');
      if (result.status != TaskStatus.complete) {
        throw StateError('The APK download did not complete.');
      }
      if (mounted) {
        setState(() => _updateMessage = 'Checking the downloaded version…');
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
      debugPrint('[VersionManagement] Version check: installed=${installedInfo.version} ($installedBuild), available=$availableName ($availableBuild)');
      final apkIsNewer = isAppReleaseNewer(
        installedVersion: installedInfo.version,
        installedBuild: installedBuild,
        candidateVersion: availableName,
        candidateBuild: availableBuild,
      );
      if (!apkIsNewer) {
        final metadataAdvertisesNewer =
            advertisedReleaseVersion != null &&
            advertisedReleaseVersion.isNotEmpty &&
            compareAppVersionStrings(
                  advertisedReleaseVersion,
                  installedInfo.version,
                ) >
                0;
        if (metadataAdvertisesNewer) {
          final message =
              'Release metadata advertises $advertisedReleaseVersion, but the downloaded APK is $availableName (build $availableBuild). The server APK and release metadata do not match. Please contact support or retry after the release is corrected.';
          debugPrint('[VersionManagement] RELEASE MISMATCH: $message');
          if (mounted) {
            setState(() {
              _updateMessage = 'Release file mismatch. Update was not installed.';
              _downloadProgress = null;
            });
            showAppMessage(message, type: AppFeedbackType.error);
          }
        } else if (mounted) {
          setState(() {
            _updateMessage = 'You have the latest version.';
            _downloadProgress = null;
          });
          showAppMessage(
            'You have the latest version (${installedInfo.version}).',
          );
        }
        return;
      }

      if (mounted) {
        setState(() => _updateMessage = 'Update ready to install.');
        await _openDownloadedUpdate(apkFile.path);
      }
    } catch (error) {
      debugPrint('[VersionManagement] Update check failed: $error');
      if (mounted) {
        setState(() => _updateMessage = 'Could not check for updates.');
        showAppMessage(
          'Unable to check for updates. Check your connection and try again.',
          type: AppFeedbackType.error,
        );
      }
    } finally {
      if (activeTransfer != null && progressListener != null) {
        activeTransfer.progressNotifier.removeListener(progressListener);
      }
      if (reservedFileName != null) {
        _releaseReservedDownloadFileName(reservedFileName);
      }
      _updateOrbController.stop();
      if (mounted) setState(() => _checkingForUpdates = false);
    }
  }

  Future<void> _openDownloadedUpdate(String apkPath) async {
    try {
      await _updateChannel.invokeMethod<String>(
        'installApk',
        {'path': apkPath},
      );
    } on PlatformException catch (error) {
      debugPrint('[VersionManagement] Could not open Android installer: $error');
      if (mounted) {
        setState(() => _updateMessage = 'Could not open Android installer.');
      }
    }
  }

  void _simulateUpdateResult({required bool available}) {
    setState(() {
      _simulatedUpdateAvailable = available;
      _updateMessage = available
          ? 'Update available · v2.5.0 · 142 MB'
          : 'You’re using the latest software.';
      _downloadProgress = null;
    });
  }

  Future<void> _simulateDownload() async {
    if (!kDebugMode || _checkingForUpdates) return;
    setState(() {
      _checkingForUpdates = true;
      _downloadProgress = 0;
      _simulatedUpdateAvailable = false;
    });
    _updateOrbController.repeat();
    for (var step = 1; step <= 20; step++) {
      await Future<void>.delayed(const Duration(milliseconds: 140));
      if (!mounted) return;
      setState(() => _downloadProgress = step / 20);
    }
    if (!mounted) return;
    setState(() {
      _checkingForUpdates = false;
      _updateMessage = 'Update ready to install.';
    });
    _updateOrbController.stop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isChecking = _checkingForUpdates;
    final isResult = !isChecking && _updateMessage != null;
    final statusTitle = _simulatedUpdateAvailable
        ? 'Update available'
        : _updateMessage?.startsWith('You have') == true ||
                _updateMessage?.startsWith('You’re') == true
            ? 'Everything looks good!'
            : _updateMessage?.startsWith('Update ready') == true
                ? 'Ready to install'
                : 'Update status';

    return ColoredBox(
      color: theme.brightness == Brightness.dark ? Colors.black : colors.surface,
      child: SafeArea(
        child: Column(
          children: [
            if (!isChecking)
              Align(
                alignment: Alignment.centerLeft,
                child: IconButton(
                  tooltip: 'Back to settings',
                  onPressed: widget.onBack,
                  icon: const Icon(Icons.arrow_back_rounded),
                ),
              ),
            Expanded(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 420),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                child: isChecking
                    ? _buildCheckingState(context, key: const ValueKey('checking'))
                    : isResult
                        ? _buildUpdateResult(context, statusTitle, key: const ValueKey('result'))
                        : _buildUpdateMenu(context, key: const ValueKey('menu')),
              ),
            ),
            if (kDebugMode && !isChecking && !isResult)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                child: Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  children: [
                    TextButton(
                      onPressed: () => _simulateUpdateResult(available: false),
                      child: const Text('Simulate: Up to date'),
                    ),
                    TextButton(
                      onPressed: () => _simulateUpdateResult(available: true),
                      child: const Text('Simulate: Update available'),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildUpdateMenu(BuildContext context, {Key? key}) {
    final colors = Theme.of(context).colorScheme;
    return ListView(
      key: key,
      padding: const EdgeInsets.fromLTRB(22, 10, 22, 28),
      children: [
        Text('System update', style: TextStyle(color: colors.onSurface, fontSize: 30, fontWeight: FontWeight.w800, letterSpacing: -.6)),
        const SizedBox(height: 8),
        Text('Protect your device from security threats and get the latest features', style: TextStyle(color: colors.onSurfaceVariant, height: 1.45)),
        const SizedBox(height: 28),
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(color: colors.surfaceContainerLow, borderRadius: BorderRadius.circular(20)),
          child: Row(children: [
            Container(width: 48, height: 48, decoration: BoxDecoration(color: colors.primary.withValues(alpha: .14), shape: BoxShape.circle), child: Icon(Icons.verified_user_outlined, color: colors.primary)),
            const SizedBox(width: 14),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Update status', style: TextStyle(color: colors.onSurface, fontWeight: FontWeight.w700, fontSize: 16)),
              const SizedBox(height: 4),
              Text('Ready to check for the latest software', style: TextStyle(color: colors.onSurfaceVariant, fontSize: 13)),
              const SizedBox(height: 6),
              FutureBuilder<PackageInfo>(future: _packageInfoFuture, builder: (context, snapshot) => Text('Software version ${snapshot.data?.version ?? '…'}', style: TextStyle(color: colors.onSurfaceVariant, fontSize: 11))),
            ])),
          ]),
        ),
        const SizedBox(height: 20),
        _updateActionTile(context, icon: Icons.system_update_alt_rounded, title: 'Check for updates', subtitle: 'Find and securely install the latest release', onTap: _checkForUpdates),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(color: colors.surfaceContainerLow, borderRadius: BorderRadius.circular(18)),
          child: Row(children: [
            Icon(Icons.cloud_sync_outlined, color: colors.primary),
            const SizedBox(width: 14),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('Smart updates', style: TextStyle(color: colors.onSurface, fontWeight: FontWeight.w700)), const SizedBox(height: 3), Text('Download over Wi-Fi automatically', style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12))])),
            Switch.adaptive(value: _smartUpdatesEnabled, onChanged: (value) => setState(() => _smartUpdatesEnabled = value)),
          ]),
        ),
        const SizedBox(height: 8),
        _updateActionTile(context, icon: Icons.history_rounded, title: 'Update history', subtitle: 'View installed software updates', onTap: () => showAppMessage('You’re on version history’s latest entry.')),
        const SizedBox(height: 18),
        SizedBox(height: 54, child: FilledButton(onPressed: _checkForUpdates, style: FilledButton.styleFrom(backgroundColor: colors.primary, foregroundColor: colors.onPrimary, shape: const StadiumBorder()), child: const Text('Check for updates', style: TextStyle(fontWeight: FontWeight.w700)))),
      ],
    );
  }

  Widget _updateActionTile(BuildContext context, {required IconData icon, required String title, required String subtitle, required VoidCallback onTap}) {
    final colors = Theme.of(context).colorScheme;
    return Material(color: colors.surfaceContainerLow, borderRadius: BorderRadius.circular(18), child: InkWell(borderRadius: BorderRadius.circular(18), onTap: onTap, child: Padding(padding: const EdgeInsets.all(16), child: Row(children: [Icon(icon, color: colors.primary), const SizedBox(width: 14), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: TextStyle(color: colors.onSurface, fontWeight: FontWeight.w700)), const SizedBox(height: 3), Text(subtitle, style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12))])), Icon(Icons.chevron_right_rounded, color: colors.onSurfaceVariant)]))));
  }

  Widget _buildCheckingState(BuildContext context, {Key? key}) {
    final colors = Theme.of(context).colorScheme;
    final progress = _downloadProgress;
    return Center(key: key, child: Padding(padding: const EdgeInsets.all(28), child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
      AnimatedBuilder(
        animation: _updateOrbController,
        builder: (context, _) {
          final angle = _updateOrbController.value * math.pi * 2;
          final centerColor = Theme.of(context).brightness == Brightness.dark
              ? Colors.black
              : colors.surface;
          return SizedBox(
            width: 170,
            height: 170,
            child: Stack(alignment: Alignment.center, children: [
              Container(width: 150, height: 150, decoration: BoxDecoration(shape: BoxShape.circle, gradient: SweepGradient(transform: GradientRotation(angle * .18), colors: [colors.primary, const Color(0xFF7B61FF), const Color(0xFFFF4D8D), const Color(0xFFFF7A45), colors.primary]), boxShadow: [BoxShadow(color: colors.primary.withValues(alpha: .22), blurRadius: 34)])),
              Positioned(left: 27 + math.cos(angle) * 16, top: 68 + math.sin(angle) * 28, child: _updateOrb(centerColor, colors.primary, 27)),
              Positioned(right: 24 + math.cos(angle + 2) * 12, top: 68 + math.sin(angle + 2) * 25, child: _updateOrb(centerColor, const Color(0xFFFF4D8D), 25)),
              Positioned(left: 70 + math.cos(angle + 4) * 15, bottom: 24 + math.sin(angle + 4) * 13, child: _updateOrb(centerColor, const Color(0xFF1EA1F2), 22)),
              if (progress != null && progress >= 0)
                Text('${(progress * 100).round()}%', style: TextStyle(color: colors.onSurface, fontSize: 27, fontWeight: FontWeight.w800))
              else
                SizedBox(width: 38, height: 38, child: CircularProgressIndicator(color: colors.primary, strokeWidth: 3)),
            ]),
          );
        },
      ),
      const SizedBox(height: 32),
      Text(progress == null ? 'Checking for updates…' : 'Downloading update…', textAlign: TextAlign.center, style: TextStyle(color: colors.onSurface, fontSize: 23, fontWeight: FontWeight.w800)),
      const SizedBox(height: 10),
      Text(progress == null ? 'Please wait while we check for the latest software.' : '${(progress * 100).round()}% downloaded', textAlign: TextAlign.center, style: TextStyle(color: colors.onSurfaceVariant, height: 1.5)),
    ])));
  }

  Widget _updateOrb(Color background, Color color, double size) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: color.withValues(alpha: .82),
      shape: BoxShape.circle,
      border: Border.all(color: background.withValues(alpha: .72), width: 7),
      boxShadow: [BoxShadow(color: color.withValues(alpha: .45), blurRadius: 16)],
    ),
  );

  Widget _buildUpdateResult(BuildContext context, String title, {Key? key}) {
    final colors = Theme.of(context).colorScheme;
    final available = _simulatedUpdateAvailable;
    final latest = !available && (_updateMessage?.startsWith('You have') == true || _updateMessage?.startsWith('You’re') == true);
    final accent = colors.primary;
    return Center(key: key, child: ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(24, 24, 24, 28), children: [
      Center(child: Container(width: 116, height: 116, decoration: BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(colors: [accent, const Color(0xFF7B61FF)]), boxShadow: [BoxShadow(color: accent.withValues(alpha: .25), blurRadius: 32)]), child: Icon(available ? Icons.download_rounded : latest ? Icons.check_rounded : Icons.info_outline_rounded, color: Colors.white, size: 52))),
      const SizedBox(height: 28),
      Text(title, textAlign: TextAlign.center, style: TextStyle(color: colors.onSurface, fontSize: 25, fontWeight: FontWeight.w800)),
      const SizedBox(height: 9),
      Text(available ? 'v2.5.0  •  142 MB' : _updateMessage ?? 'Update check complete', textAlign: TextAlign.center, style: TextStyle(color: colors.onSurfaceVariant, height: 1.5)),
      if (available) ...[
        const SizedBox(height: 24),
        Container(padding: const EdgeInsets.all(18), decoration: BoxDecoration(color: colors.surfaceContainerLow, borderRadius: BorderRadius.circular(20)), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('What’s new', style: TextStyle(color: colors.onSurface, fontWeight: FontWeight.w700)), const SizedBox(height: 12), for (final item in ['Security improvements', 'Performance and stability updates', 'Latest VTIndex features']) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text('•  $item', style: TextStyle(color: colors.onSurfaceVariant, height: 1.35)))])),
      ],
      const SizedBox(height: 24),
      SizedBox(height: 54, child: FilledButton(onPressed: available && kDebugMode ? _simulateDownload : () => setState(() { _updateMessage = null; _simulatedUpdateAvailable = false; }), style: FilledButton.styleFrom(backgroundColor: colors.primary, foregroundColor: colors.onPrimary, shape: const StadiumBorder()), child: Text(available ? 'Download & install' : 'OK', style: const TextStyle(fontWeight: FontWeight.w700)))),
      if (available) Center(child: TextButton(onPressed: () => setState(() { _updateMessage = null; _simulatedUpdateAvailable = false; }), child: const Text('Later'))),
    ]));
  }


}

class BrokerThemeModePage extends StatelessWidget {
  const BrokerThemeModePage({super.key, this.themeMode = ThemeMode.system, this.onThemeModeChanged});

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
              color: accent.withValues(alpha: theme.brightness == Brightness.dark ? .14 : .12),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: accent.withValues(alpha: .42)),
            ),
            child: Row(children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(color: accent.withValues(alpha: .20), borderRadius: BorderRadius.circular(12)),
                child: Icon(LucideIcons.palette, color: _SettingsPalette.blue(context)),
              ),
              const SizedBox(width: 12),
              Expanded(child: Text('Theme Settings', style: TextStyle(color: colors.onSurface, fontSize: 18, fontWeight: FontWeight.w800))),
            ]),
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
  const _ThemeModeCard({required this.mode, required this.title, required this.subtitle, required this.icon, required this.selected, required this.onTap});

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
    final selectedBackground = gold.withValues(alpha: theme.brightness == Brightness.dark ? .20 : .13);
    final selectedBorder = gold;
    final titleColor = colors.onSurface;
    final subtitleColor = colors.onSurfaceVariant;
    return Material(
      color: selected ? selectedBackground : (theme.brightness == Brightness.dark ? _SettingsPalette.deepNavy.withValues(alpha: .55) : colors.surface),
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
            border: Border.all(color: selected ? selectedBorder : Theme.of(context).dividerColor.withValues(alpha: .65), width: selected ? 1.2 : .8),
          ),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(color: gold.withValues(alpha: .18), shape: BoxShape.circle),
                child: Icon(icon, size: 22, color: blue),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: TextStyle(color: titleColor, fontSize: 14, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 7),
                    Text(subtitle, style: TextStyle(color: subtitleColor, fontSize: 10.5, height: 1.3)),
                  ],
                ),
              ),
              _ThemePreview(mode: mode),
              const SizedBox(width: 10),
              Icon(selected ? LucideIcons.circleCheck : LucideIcons.circle, size: 18, color: selected ? gold : colors.onSurfaceVariant.withValues(alpha: .45)),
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
            Row(children: [for (var i = 0; i < 3; i++) Expanded(child: Container(height: 14, margin: const EdgeInsets.only(right: 2), color: block))]),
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
