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
    extends State<BrokerVersionManagementPage> {
  static const _updateChannel = MethodChannel('com.vtindex.crm/app_update');

  bool _checkingForUpdates = false;
  double? _downloadProgress;
  String? _updateMessage;
  late final Future<PackageInfo> _packageInfoFuture = PackageInfo.fromPlatform();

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
          setState(() => _updateMessage = 'You have the latest version.');
          showAppMessage(
            'You have the latest version (${installedInfo.version}).',
          );
        }
        return;
      }

      if (mounted) {
        setState(() => _updateMessage = 'A mandatory update is available.');
        await _showMandatoryUpdateDialog(
          installedVersion:
              '${installedInfo.version} (${installedInfo.buildNumber})',
          availableVersion: '$availableName ($availableBuild)',
          apkPath: apkFile.path,
        );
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
      if (mounted) setState(() => _checkingForUpdates = false);
    }
  }

  Future<void> _showMandatoryUpdateDialog({
    required String installedVersion,
    required String availableVersion,
    required String apkPath,
  }) async {
    var installPermissionRequired = false;
    var installError = false;
    var autoInstallStarted = false;
    String? installStatus;

    Future<void> launchInstaller(
      void Function(void Function()) setDialogState,
    ) async {
      try {
        final result = await _updateChannel.invokeMethod<String>(
          'installApk',
          {'path': apkPath},
        );
        setDialogState(() {
          installPermissionRequired = result == 'permission_required';
          installError = result == 'failed';
          installStatus = result == 'installer_launched'
              ? 'Android installer opened. Confirm the installation in the system prompt.'
              : installPermissionRequired
                  ? 'Allow VTIndex to install unknown apps in Android settings. When you return, Android’s installer will open automatically.'
                  : null;
        });
      } on PlatformException {
        setDialogState(() {
          installPermissionRequired = false;
          installError = true;
          installStatus = null;
        });
      }
    }

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => PopScope(
        canPop: false,
        child: StatefulBuilder(
          builder: (context, setDialogState) {
            if (!autoInstallStarted) {
              autoInstallStarted = true;
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (context.mounted) {
                  unawaited(launchInstaller(setDialogState));
                }
              });
            }
            return AlertDialog(
              title: const Text('Update ready to install'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('The downloaded APK has been verified for this application. Android will ask you to confirm the update.'),
                    const SizedBox(height: 14),
                    Text('Installed: $installedVersion'),
                    const SizedBox(height: 5),
                    Text('Available: $availableVersion'),
                    if (installStatus != null) ...[
                      const SizedBox(height: 14),
                      Text(installStatus!, style: TextStyle(
                        color: Theme.of(context).colorScheme.primary,
                        fontSize: 12,
                      )),
                    ],
                    if (installPermissionRequired) ...[
                      const SizedBox(height: 12),
                      const Text('Enable “Allow from this source” for VTIndex, then return to this screen.'),
                    ],
                    if (installError) ...[
                      const SizedBox(height: 12),
                      Text('Could not open Android’s installer. Try again.',
                        style: TextStyle(color: Theme.of(context).colorScheme.error)),
                    ],
                  ],
                ),
              ),
              actions: [
                FilledButton(
                  onPressed: () => launchInstaller(setDialogState),
                  child: Text(installPermissionRequired ? 'Open Installer' : 'Open Installer Again'),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return ColoredBox(
      color: colors.surface,
      child: LayoutBuilder(
        builder: (context, viewport) => ListView(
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
                              color: _SettingsPalette.gold.withValues(alpha: .18),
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
                                  color: _SettingsPalette.navy.withValues(alpha: .10),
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
                                    color: theme.dividerColor.withValues(alpha: .5),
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
                                      'Check for the latest release',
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
                                color: theme.dividerColor.withValues(alpha: .55),
                              ),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Padding(
                                  padding: const EdgeInsets.only(top: 1),
                                  child: Icon(
                                    _checkingForUpdates
                                        ? LucideIcons.refreshCw
                                        : LucideIcons.info,
                                    size: 18,
                                    color: _SettingsPalette.blue(context),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    _updateMessage ??
                                        (_checkingForUpdates
                                            ? 'Checking for the latest release…'
                                            : 'Ready to check whether a newer version is available.'),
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
                          if (_checkingForUpdates) ...[
                            const SizedBox(height: 14),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: LinearProgressIndicator(
                                value: _downloadProgress == null ||
                                        _downloadProgress! < 0
                                    ? null
                                    : _downloadProgress!
                                        .clamp(0.0, 1.0)
                                        .toDouble(),
                                minHeight: 7,
                                backgroundColor: colors.surfaceContainerHighest,
                                color: _SettingsPalette.gold,
                              ),
                            ),
                          ],
                          const SizedBox(height: 16),
                          SizedBox(
                            height: 54,
                            child: FilledButton.icon(
                              onPressed: _checkingForUpdates
                                  ? null
                                  : _checkForUpdates,
                              icon: _checkingForUpdates
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(LucideIcons.refreshCw, size: 18),
                              label: Text(
                                _checkingForUpdates
                                    ? 'Checking...'
                                    : 'Check for Updates',
                              ),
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
