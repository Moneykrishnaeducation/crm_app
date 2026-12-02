part of '../main.dart';

Future<bool> _hasExpectedDownloadSignature(io.File file, String fileName) async {
  final name = fileName.toLowerCase();
  final isWindowsInstaller = name.endsWith('.exe');
  final isZipArchive = name.endsWith('.zip') || name.endsWith('.apk');
  if (!isWindowsInstaller && !isZipArchive) return false;

  io.RandomAccessFile? handle;
  try {
    handle = await file.open(mode: io.FileMode.read);
    final header = await handle.read(4);
    if (isWindowsInstaller) {
      return header.length >= 2 && header[0] == 0x4d && header[1] == 0x5a;
    }
    return header.length >= 4 &&
        header[0] == 0x50 &&
        header[1] == 0x4b &&
        ((header[2] == 0x03 && header[3] == 0x04) ||
            (header[2] == 0x05 && header[3] == 0x06) ||
            (header[2] == 0x07 && header[3] == 0x08));
  } catch (_) {
    return false;
  } finally {
    try {
      await handle?.close();
    } catch (_) {}
  }
}

String _downloadPlatformForFileName(String fileName) {
  final name = fileName.toLowerCase();
  if (name.contains('windows') || name.endsWith('.exe')) return 'Windows';
  if (name.contains('macos') || name.contains('mac') || name.endsWith('.pkg')) return 'macOS';
  if (name.endsWith('.apk')) return 'Android';
  if (name.endsWith('.zip') && name.toLowerCase().contains('metatrader')) return 'macOS';
  if (name.endsWith('.ipa')) return 'iOS';
  return 'Unknown';
}

final Map<String, Future<int?>> _downloadFileSizeCache = <String, Future<int?>>{};

Future<int?> _cachedDownloadFileSize(Transfer transfer) {
  final taskId = transfer.task.taskId;
  if (!_downloadFileSizeCache.containsKey(taskId) &&
      _downloadFileSizeCache.length >= 100) {
    _downloadFileSizeCache.remove(_downloadFileSizeCache.keys.first);
  }
  return _downloadFileSizeCache.putIfAbsent(taskId, () async {
    try {
      final file = await transfer.file;
      if (!await file.exists()) return null;
      return await file.length();
    } catch (_) {
      return null;
    }
  });
}

Future<void> _downloadNameQueue = Future<void>.value();
final Set<String> _reservedDownloadFileNames = <String>{};

Future<String> _reserveUniqueDownloadFileName(String requestedName) {
  final result = Completer<String>();
  final operation = _downloadNameQueue.then<void>((_) {
    final existingNames = FileDownloader().transfers.notifier.value
        .map((transfer) => transfer.task.filename)
        .toSet()
      ..addAll(_reservedDownloadFileNames);
    var candidate = requestedName;
    if (existingNames.contains(candidate)) {
      final dot = requestedName.lastIndexOf('.');
      final hasExtension = dot > 0;
      final stem = hasExtension ? requestedName.substring(0, dot) : requestedName;
      final extension = hasExtension ? requestedName.substring(dot) : '';
      var suffix = 2;
      while (existingNames.contains('$stem ($suffix)$extension')) {
        suffix++;
      }
      candidate = '$stem ($suffix)$extension';
    }
    _reservedDownloadFileNames.add(candidate);
    result.complete(candidate);
  });
  // Keep the queue usable after a failed reservation, while returning the
  // original error to the caller that requested it.
  _downloadNameQueue = operation.catchError((Object error, StackTrace stackTrace) {
    if (!result.isCompleted) result.completeError(error, stackTrace);
  });
  return result.future;
}

void _releaseReservedDownloadFileName(String fileName) {
  _reservedDownloadFileNames.remove(fileName);
}

const _mt5WindowsUrl =
    'https://download.terminal.free/cdn/web/vtindex.ltd/mt5/vtindex5setup.exe';
const _mt5MacUrl =
    'https://download.terminal.free/cdn/web/metaquotes.ltd/mt5/MetaTrader5.pkg.zip';
const _mt5AndroidApkUrl =
    'https://download.terminal.free/cdn/web/metaquotes.software.corp/mt5/metatrader5.apk?utm_source=www.metatrader5.com&utm_campaign=install.metaquotes';
const _mt5IphoneUrl =
    'https://apps.apple.com/us/app/metatrader-5/id413251709?utm_campaign=install.metaquotes&utm_source=www.metatrader5.com';
const _vtindexPlatformUrl = 'https://client.vtindex.com/platform';

int _nextDownloadLiveUpdateId = 7788;
final Set<int> _activeDownloadLiveUpdateIds = <int>{};

int _allocateDownloadLiveUpdateId() {
  while (_activeDownloadLiveUpdateIds.contains(_nextDownloadLiveUpdateId)) {
    _nextDownloadLiveUpdateId++;
    if (_nextDownloadLiveUpdateId > 0x7fffffff) _nextDownloadLiveUpdateId = 7788;
  }
  final id = _nextDownloadLiveUpdateId;
  _activeDownloadLiveUpdateIds.add(id);
  _nextDownloadLiveUpdateId++;
  if (_nextDownloadLiveUpdateId > 0x7fffffff) _nextDownloadLiveUpdateId = 7788;
  return id;
}

void _releaseDownloadLiveUpdateId(int id) {
  _activeDownloadLiveUpdateIds.remove(id);
}

final Map<String, _DownloadLifecycleObserver> _downloadLifecycleObservers = {};

class _DownloadLifecycleObserver {
  _DownloadLifecycleObserver(this.transfer, this.fileName)
      : liveUpdateId = _allocateDownloadLiveUpdateId();

  final Transfer transfer;
  final String fileName;
  final int liveUpdateId;
  int _lastLivePercent = -10;
  bool _stopped = false;
  Future<void> _liveUpdateQueue = Future<void>.value();

  static void attach(Transfer transfer, String fileName) {
    final taskId = transfer.task.taskId;
    final current = _downloadLifecycleObservers[taskId];
    if (current != null && identical(current.transfer, transfer)) return;
    if (current != null) current.dispose();
    final observer = _DownloadLifecycleObserver(transfer, fileName);
    _downloadLifecycleObservers[taskId] = observer;
    observer._start();
  }

  void _start() {
    transfer.progressNotifier.addListener(_onProgress);
    final progress = transfer.progressNotifier.value;
    _queueLiveUpdate(percent: progress == null ? 0 : (progress * 100).round());
    unawaited(transfer.result.then(_onResult).catchError((Object _) async {
      await _finish();
    }));
  }

  void _onProgress() {
    final progress = transfer.progressNotifier.value;
    final percent = progress == null ? -1 : (progress * 100).round();
    if (percent < 0 || percent >= _lastLivePercent + 5) {
      _lastLivePercent = percent;
      _queueLiveUpdate(percent: percent);
    }
  }

  void _queueLiveUpdate({required int percent}) {
    if (_stopped) return;
    _liveUpdateQueue = _liveUpdateQueue.then((_) async {
      if (_stopped) return;
      try {
        await AppNotificationCenter.instance.updateLiveUpdate(
          id: liveUpdateId,
          title: 'VTIndex · Downloading',
          body: percent < 0 ? fileName : '$fileName · $percent% complete',
          subText: 'DOWNLOAD',
          shortText: percent < 0 ? 'DOWNLOADING' : 'DL $percent%',
          colorHex: '#D8A82E',
          iconType: 'vt',
        );
      } catch (_) {
        // Notification failures must not interrupt native transfer tracking.
      }
    });
  }

  Future<void> _onResult(TaskStatusUpdate result) async {
    await _finish();
    try {
      if (result.status == TaskStatus.complete) {
        final downloadedFile = await transfer.file;
        final fileExists = await downloadedFile.exists();
        final fileSize = fileExists ? await downloadedFile.length() : 0;
        final signatureValid = fileExists &&
            fileSize > 0 &&
            await _hasExpectedDownloadSignature(downloadedFile, fileName);
        await AppNotificationCenter.instance.sendNotification(
          title: signatureValid
              ? 'Download completed'
              : 'Download could not be verified',
          body: signatureValid
              ? '$fileName passed a basic file-format check and is ready to share.'
              : '$fileName is empty or has an unexpected file format. Do not open it; download it again.',
          category: 'General',
          icon: LucideIcons.download,
          isGold: signatureValid,
        );
      } else if (result.status == TaskStatus.failed ||
          result.status == TaskStatus.notFound) {
        await AppNotificationCenter.instance.sendNotification(
          title: 'Download failed',
          body: 'VTIndex could not download $fileName. Please try again.',
          category: 'General',
          icon: LucideIcons.download,
        );
      }
    } catch (_) {
      // Notification delivery and file checks must not affect transfer state.
    }
  }

  Future<void> _finish() async {
    if (_stopped) return;
    _stopped = true;
    transfer.progressNotifier.removeListener(_onProgress);
    try {
      await _liveUpdateQueue;
      await AppNotificationCenter.instance.stopLiveUpdate(liveUpdateId);
    } catch (_) {
      // Best-effort cleanup only.
    } finally {
      _releaseDownloadLiveUpdateId(liveUpdateId);
      final taskId = transfer.task.taskId;
      if (identical(_downloadLifecycleObservers[taskId], this)) {
        _downloadLifecycleObservers.remove(taskId);
      }
    }
  }

  void dispose() {
    unawaited(_finish());
  }
}


class BrokerDownloadCenterPage extends StatelessWidget {
  const BrokerDownloadCenterPage({super.key});

  Future<void> _openLink(BuildContext context, String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null ||
        uri.scheme != 'https' ||
        !uri.hasAuthority ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        (uri.hasPort && uri.port != 443) ||
        uri.hasFragment ||
        !const {
          'client.vtindex.com',
          'apps.apple.com',
          'download.terminal.free',
        }.contains(uri.host.toLowerCase())) {
      if (context.mounted) {
        showAppMessage('This download link is not valid.');
      }
      return;
    }
    try {
      final opened = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!opened && context.mounted) {
        showAppMessage('Unable to open this link. Please try again.');
      } else if (opened) {
        AppHaptics.selectionClick();
      }
    } catch (_) {
      if (context.mounted) {
        showAppMessage('Unable to open this link. Check your connection and try again.');
      }
    }
  }

  Future<void> _downloadAndShare(
    BuildContext context, {
    required String url,
    required String fileName,
    required String platform,
  }) async {
    final proceed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (_) => _DownloadConfirmSheet(platform: platform, fileName: fileName),
    );
    if (proceed != true || !context.mounted) return;
    final uri = Uri.tryParse(url);
    if (uri == null ||
        uri.scheme != 'https' ||
        !uri.hasAuthority ||
        uri.host.toLowerCase() != 'download.terminal.free' ||
        uri.userInfo.isNotEmpty ||
        (uri.hasPort && uri.port != 443) ||
        uri.hasFragment) {
      showAppMessage('This download link is not valid or is not from an approved download host.');
      return;
    }

    String? reservedFileName;
    try {
      final transferFileName = await _reserveUniqueDownloadFileName(fileName);
      reservedFileName = transferFileName;
      final task = DownloadTask(
        url: uri.toString(),
        filename: transferFileName,
        baseDirectory: BaseDirectory.applicationDocuments,
        directory: 'downloads',
        updates: Updates.statusAndProgress,
        allowPause: true,
        transferHints: {
          TransferHint.userInitiated,
          TransferHint.largeFile,
        },
      );
      final transfer = await FileDownloader().transfers.start(task);
      // The transfer manager now owns this filename, so the temporary
      // reservation can be released without allowing a duplicate start.
      _releaseReservedDownloadFileName(transferFileName);
      reservedFileName = null;
      _DownloadLifecycleObserver.attach(transfer, transferFileName);

      if (!context.mounted) return;
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        backgroundColor: Theme.of(context).colorScheme.surface,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
        ),
        builder: (_) => _DownloadTransferSheet(
          transfer: transfer,
          fileName: transferFileName,
          platform: platform,
        ),
      );
    } catch (_) {
      if (reservedFileName != null) {
        _releaseReservedDownloadFileName(reservedFileName);
      }
      // Keep plugin/platform exception details out of the user-facing message.
      showAppMessage(
        'Unable to start this download. Check your connection and try again.',
        type: AppFeedbackType.error,
      );
    }
  }


  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final muted = scheme.onSurfaceVariant;
    final border = theme.dividerColor;
    final gold = const Color(0xFFFFC52E);

    return SafeArea(
      top: false,
      bottom: false,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 116),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('VTINDEX • RESOURCES', style: TextStyle(
                            color: muted, fontSize: 9, letterSpacing: 1.35,
                            fontWeight: FontWeight.w800,
                          )),
                          const SizedBox(height: 6),
                          Text('Download Center', style: TextStyle(
                            color: scheme.onSurface, fontSize: 25,
                            height: 1.12, fontWeight: FontWeight.w800,
                            letterSpacing: -.55,
                          )),
                          const SizedBox(height: 5),
                          Text('Your trading platform, one tap away.',
                            style: TextStyle(color: muted, fontSize: 11, height: 1.45)),
                        ],
                      ),
                    ),
                    Container(
                      width: 44, height: 44,
                      decoration: BoxDecoration(
                        color: gold.withValues(alpha: dark ? .14 : .18),
                        borderRadius: BorderRadius.circular(15),
                      ),
                      child: const Icon(LucideIcons.download, color: Color(0xFFD49A00), size: 21),
                    ),
                  ],
                ),
                // Primary destination: VTIndex client platform.
                Container(
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(24),
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: dark
                          ? const [Color(0xFF101F35), Color(0xFF0A1426)]
                          : const [Color(0xFFFFFFFF), Color(0xFFF2F6FC)],
                    ),
                    border: Border.all(color: dark ? const Color(0xFF29466A) : const Color(0xFFDCE5F1)),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: dark ? .18 : .05),
                        blurRadius: 22, offset: const Offset(0, 9),
                      ),
                    ],
                  ),
                  child: Stack(
                    children: [
                      Positioned(
                        right: -34, top: -45,
                        child: Container(
                          width: 150, height: 150,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: gold.withValues(alpha: .12), width: 22),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.all(19),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 48, height: 48,
                                  decoration: BoxDecoration(
                                    color: gold.withValues(alpha: .16),
                                    borderRadius: BorderRadius.circular(15),
                                  ),
                                  child: const Icon(LucideIcons.chartNoAxesCombined,
                                    color: Color(0xFFFFC52E), size: 25),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text('VTIndex Platform', style: TextStyle(
                                        color: scheme.onSurface, fontSize: 17,
                                        fontWeight: FontWeight.w800, letterSpacing: -.25,
                                      )),
                                      const SizedBox(height: 3),
                                      Text('Client portal & trading access',
                                        style: TextStyle(color: muted, fontSize: 10)),
                                    ],
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                                  decoration: BoxDecoration(
                                    color: gold.withValues(alpha: dark ? .16 : .20),
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  child: const Text('RECOMMENDED', style: TextStyle(
                                    color: Color(0xFF0A9B68), fontSize: 7,
                                    fontWeight: FontWeight.w900, letterSpacing: .45,
                                  )),
                                ),
                              ],
                            ),
                            const SizedBox(height: 18),
                            Text('Manage your trading journey', style: TextStyle(
                              color: scheme.onSurface, fontSize: 19,
                              fontWeight: FontWeight.w800, height: 1.2,
                            )),
                            const SizedBox(height: 6),
                            Text(
                              'Open the VTIndex client platform to access your account and available platform resources.',
                              style: TextStyle(color: muted, fontSize: 10, height: 1.55),
                            ),
                            const SizedBox(height: 16),
                            SizedBox(
                              width: double.infinity,
                              child: FilledButton(
                                onPressed: () => _openLink(context, _vtindexPlatformUrl),
                                style: FilledButton.styleFrom(
                                  backgroundColor: gold,
                                  foregroundColor: const Color(0xFF17243A),
                                  elevation: 0,
                                  padding: const EdgeInsets.symmetric(vertical: 15),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                                ),
                                child: const Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(LucideIcons.externalLink, size: 17),
                                    SizedBox(width: 9),
                                    Flexible(
                                      child: Text(
                                        'Open VTIndex Platform',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w800,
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
                    ],
                  ),                ),

                const SizedBox(height: 22),
                Text('METATRADER 5', style: TextStyle(
                  color: muted, fontSize: 9, letterSpacing: 1.1,
                  fontWeight: FontWeight.w800,
                )),
                const SizedBox(height: 5),
                Text('Choose your device', style: TextStyle(
                  color: scheme.onSurface, fontSize: 17, fontWeight: FontWeight.w800,
                )),
                const SizedBox(height: 5),
                Text(
                  'Download MetaTrader 5 for your operating system using the links below.',
                  style: TextStyle(color: muted, fontSize: 10, height: 1.45),
                ),
                const SizedBox(height: 12),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final columns = constraints.maxWidth < 340 ? 1 : 2;
                    final cardWidth = columns == 1
                        ? constraints.maxWidth
                        : (constraints.maxWidth - 10) / 2;
                    return Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        SizedBox(
                          width: cardWidth,
                          child: _DownloadPlatformCard(
                            title: 'Windows',
                            subtitle: 'VTIndex Windows installer',
                            buttonLabel: 'Download EXE',
                            icon: LucideIcons.monitor,
                            accent: const Color(0xFF3478F6),
                            onTap: () => _downloadAndShare(
                              context,
                              url: _mt5WindowsUrl,
                              fileName: 'VTIndex-MT5-Windows.exe',
                              platform: 'Windows',
                            ),
                          ),
                        ),
                        SizedBox(
                          width: cardWidth,
                          child: _DownloadPlatformCard(
                            title: 'macOS',
                            subtitle: 'Official MetaQuotes package',
                            buttonLabel: 'Download ZIP',
                            icon: LucideIcons.laptop,
                            accent: const Color(0xFF8B7CF6),
                            onTap: () => _downloadAndShare(
                              context,
                              url: _mt5MacUrl,
                              fileName: 'MetaTrader5-macOS.zip',
                              platform: 'macOS',
                            ),
                          ),
                        ),
                        SizedBox(
                          width: cardWidth,
                          child: _DownloadPlatformCard(
                            title: 'Android',
                            subtitle: 'MetaQuotes APK download',
                            buttonLabel: 'Download APK',
                            icon: LucideIcons.smartphone,
                            accent: const Color(0xFF20A875),
                            onTap: () => _downloadAndShare(
                              context,
                              url: _mt5AndroidApkUrl,
                              fileName: 'MetaTrader5.apk',
                              platform: 'Android',
                            ),
                          ),
                        ),
                        SizedBox(
                          width: cardWidth,
                          child: _DownloadPlatformCard(
                            title: 'iPhone',
                            subtitle: 'Official MetaQuotes app',
                            buttonLabel: 'View in Store',
                            icon: LucideIcons.apple,
                            accent: const Color(0xFF64748B),
                            onTap: () => _openLink(context, _mt5IphoneUrl),
                          ),
                        ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 10),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(LucideIcons.info, size: 14, color: muted),
                    const SizedBox(width: 7),
                    Expanded(child: Text(
                      'Downloads use native background transfer while VTIndex is suspended, subject to Android and iOS system scheduling. Progress notifications require notification permission. Force-quitting the app may stop an active transfer; reopen VTIndex to restore saved transfer status. Completed files remain in Download Activity. iPhone installation is handled through the App Store.',
                      style: TextStyle(color: muted, fontSize: 9, height: 1.45),
                    )),
                  ],
                ),

                const SizedBox(height: 22),
                Text('CONNECT YOUR VTINDEX ACCOUNT', style: TextStyle(
                  color: muted, fontSize: 9, letterSpacing: 1.1, fontWeight: FontWeight.w800,
                )),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.fromLTRB(14, 5, 14, 5),
                  decoration: BoxDecoration(
                    color: theme.cardColor,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: border),
                  ),
                  child: const Column(
                    children: [
                      _DownloadCenterStep(number: '01', title: 'Open VTIndex Platform',
                        detail: 'Sign in to the client portal using your registered credentials.'),
                      _DownloadCenterStep(number: '02', title: 'Choose your platform',
                        detail: 'Review the platform and device options available in the portal.'),
                      _DownloadCenterStep(number: '03', title: 'Connect your MT5 account',
                        detail: 'Use the MT5 login and password shown in your account details. Select VTindex-MT5 for live and demo accounts.'),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: scheme.primary.withValues(alpha: dark ? .14 : .06),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: scheme.primary.withValues(alpha: .20)),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: scheme.primary.withValues(alpha: .10),
                          borderRadius: BorderRadius.circular(11),
                        ),
                        child: Icon(LucideIcons.server, color: scheme.primary, size: 19),
                      ),
                      const SizedBox(width: 11),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('VTIndex MT5 server', style: TextStyle(
                              color: muted, fontSize: 9, fontWeight: FontWeight.w700,
                            )),
                            const SizedBox(height: 3),
                            Text('VTindex-MT5', style: TextStyle(
                              color: scheme.onSurface, fontSize: 14,
                              fontWeight: FontWeight.w800, letterSpacing: .2,
                            )),
                            const SizedBox(height: 2),
                            Text('Used for live and demo accounts', style: TextStyle(
                              color: muted, fontSize: 9,
                            )),
                          ],
                        ),
                      ),
                      OutlinedButton.icon(
                        onPressed: () async {
                          await Clipboard.setData(
                            const ClipboardData(text: 'VTindex-MT5'),
                          );
                          if (context.mounted) {
                            showAppMessage('Server name copied.');
                          }
                        },
                        icon: const Icon(LucideIcons.copy, size: 14),
                        label: const Text('Copy'),
                        style: OutlinedButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(13),
                  decoration: BoxDecoration(
                    color: gold.withValues(alpha: dark ? .09 : .12),
                    borderRadius: BorderRadius.circular(15),
                    border: Border.all(color: gold.withValues(alpha: .28)),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(LucideIcons.shieldCheck, color: Color(0xFFD49A00), size: 18),
                      const SizedBox(width: 10),
                      Expanded(child: Text(
                        'Security reminder: download software only from trusted sources. VTIndex will never ask you to disclose your account password or one-time security codes.',
                        style: TextStyle(color: scheme.onSurface, fontSize: 9, height: 1.5),
                      )),
                    ],
                  ),
                ),
                const SizedBox(height: 22),
                const _DownloadActivityPanel(),
                const SizedBox(height: 20),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DownloadActivityPanel extends StatefulWidget {
  const _DownloadActivityPanel();

  @override
  State<_DownloadActivityPanel> createState() => _DownloadActivityPanelState();
}

class _DownloadActivityPanelState extends State<_DownloadActivityPanel> {
  String _filter = 'All';
  bool _clearing = false;

  bool _isTerminalStatus(TaskStatus status) =>
      status == TaskStatus.complete ||
      status == TaskStatus.failed ||
      status == TaskStatus.notFound ||
      status == TaskStatus.canceled;

  Future<void> _clearActivity(
    BuildContext context,
    List<Transfer> transfers, {
    bool individual = false,
  }) async {
    if (_clearing) return;
    final terminal = transfers
        .where((transfer) => _isTerminalStatus(transfer.statusNotifier.value))
        .toList();
    if (terminal.isEmpty) return;

    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) {
        final scheme = Theme.of(sheetContext).colorScheme;
        return Padding(
          padding: EdgeInsets.fromLTRB(
            22, 8, 22, 22 + MediaQuery.of(sheetContext).viewInsets.bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Icon(
                LucideIcons.trash2,
                size: 28,
                color: scheme.error,
              ),
              const SizedBox(height: 12),
              Text(
                individual ? 'Clear this download?' : 'Clear download activity?',
                textAlign: TextAlign.center,
                style: Theme.of(sheetContext).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                individual
                    ? 'Remove “${terminal.first.task.filename}” from the activity list? The downloaded file will remain on your device.'
                    : 'Remove ${terminal.length} completed or inactive download record${terminal.length == 1 ? '' : 's'} from the activity list? Active downloads and downloaded files will not be affected.',
                textAlign: TextAlign.center,
                style: Theme.of(sheetContext).textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(sheetContext).pop(false),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: const Text('Cancel'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: scheme.error,
                        foregroundColor: scheme.onError,
                        minimumSize: const Size.fromHeight(48),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      onPressed: () => Navigator.of(sheetContext).pop(true),
                      child: Text(individual ? 'Clear download' : 'Clear activity'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
    if (confirmed != true || !mounted) return;

    setState(() => _clearing = true);
    try {
      final manager = FileDownloader().transfers;
      final taskIds = terminal.map((transfer) => transfer.task.taskId).toList();
      // Persist the deletion first. If the database operation fails, leave
      // the in-memory records visible rather than hiding records that may
      // reappear after the next app launch.
      await FileDownloader().database.deleteRecordsWithIds(taskIds);
      for (final transfer in terminal) {
        manager.remove(transfer.task.taskId);
      }
      if (mounted) {
        showAppMessage(individual ? 'Download activity item cleared.' : 'Download activity cleared.');
      }
    } catch (_) {
      if (mounted) {
        showAppMessage(
          'Unable to clear download activity. Please try again.',
          type: AppFeedbackType.error,
        );
      }
    } finally {
      if (mounted) setState(() => _clearing = false);
    }
  }
  String _activityStatus(TaskStatus status) => switch (status) {
    TaskStatus.enqueued => 'Queued',
    TaskStatus.running => 'Downloading',
    TaskStatus.paused => 'Paused',
    TaskStatus.waitingToRetry => 'Connection interrupted · retrying',
    TaskStatus.complete => 'Completed',
    TaskStatus.failed => 'Download failed · tap to retry',
    TaskStatus.notFound => 'File not found · tap to retry',
    TaskStatus.canceled => 'Cancelled',
  };

  bool _matchesFilter(TaskStatus status) {
    switch (_filter) {
      case 'Active':
        return status == TaskStatus.enqueued ||
            status == TaskStatus.running ||
            status == TaskStatus.paused ||
            status == TaskStatus.waitingToRetry;
      case 'Completed':
        return status == TaskStatus.complete;
      case 'Issues':
        return status == TaskStatus.failed ||
            status == TaskStatus.notFound ||
            status == TaskStatus.canceled;
      default:
        return true;
    }
  }

  String _formatCreatedAt(DateTime value) {
    final local = value.toLocal();
    final hour = local.hour % 12 == 0 ? 12 : local.hour % 12;
    final minute = local.minute.toString().padLeft(2, '0');
    final period = local.hour >= 12 ? 'PM' : 'AM';
    return '${local.day.toString().padLeft(2, '0')}/${local.month.toString().padLeft(2, '0')}/${local.year} · $hour:$minute $period';
  }

  String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    if (bytes < 1024 * 1024 * 1024) return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<List<Transfer>>(
      valueListenable: FileDownloader().transfers.notifier,
      builder: (context, transfers, _) {
        final filtered = transfers.where((transfer) =>
            _matchesFilter(transfer.statusNotifier.value)).toList()
          ..sort((a, b) => b.task.creationTime.compareTo(a.task.creationTime));
        // Keep the activity UI bounded even if the downloader database has
        // accumulated a large history. All records remain available to Clear.
        const activityDisplayLimit = 100;
        final visible = filtered.take(activityDisplayLimit).toList();

        final theme = Theme.of(context);
        final scheme = theme.colorScheme;
        return Container(
          padding: const EdgeInsets.fromLTRB(14, 13, 14, 8),
          decoration: BoxDecoration(
            color: theme.cardColor,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: theme.dividerColor),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(LucideIcons.arrowDownToLine, size: 16, color: scheme.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'DOWNLOAD ACTIVITY',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1,
                      ),
                    ),
                  ),
                  Text(
                    filtered.length > activityDisplayLimit
                        ? 'Latest $activityDisplayLimit of ${filtered.length}'
                        : '${visible.length} item${visible.length == 1 ? '' : 's'}',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  if (transfers.any((transfer) =>
                      _isTerminalStatus(transfer.statusNotifier.value)))
                    TextButton.icon(
                      onPressed: _clearing
                          ? null
                          : () => _clearActivity(context, transfers),
                      icon: _clearing
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(LucideIcons.trash2, size: 15),
                      label: Text(_clearing ? 'Clearing...' : 'Clear'),
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 7,
                runSpacing: 6,
                children: ['All', 'Active', 'Completed', 'Issues'].map((filter) {
                  return ChoiceChip(
                    label: Text(filter),
                    selected: _filter == filter,
                    onSelected: (_) => setState(() => _filter = filter),
                    visualDensity: VisualDensity.compact,
                    labelStyle: theme.textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                    selectedColor: const Color(0xFFD8A82E).withValues(alpha: .20),
                    side: BorderSide(
                      color: _filter == filter
                          ? const Color(0xFFD8A82E)
                          : scheme.outlineVariant,
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 6),
              if (visible.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 22),
                  child: Column(
                    children: [
                      Icon(LucideIcons.inbox, size: 25, color: scheme.onSurfaceVariant),
                      const SizedBox(height: 8),
                      Text(
                        transfers.isEmpty
                            ? 'No downloads yet'
                            : 'No ${_filter.toLowerCase()} downloads',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'Your download activity will appear here.',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                )
              else
                ...visible.map((transfer) {
                  return ValueListenableBuilder<TaskStatus>(
                    valueListenable: transfer.statusNotifier,
                    builder: (context, status, _) {
                      final complete = status == TaskStatus.complete;
                      final failed = status == TaskStatus.failed ||
                          status == TaskStatus.notFound;
                      final cancelled = status == TaskStatus.canceled;
                      final accent = complete
                          ? const Color(0xFF16A36A)
                          : failed || cancelled
                              ? scheme.error
                              : const Color(0xFFD8A82E);
                      return InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => showModalBottomSheet<void>(
                          context: context,
                          isScrollControlled: true,
                          useSafeArea: true,
                          showDragHandle: true,
                          backgroundColor: scheme.surface,
                          shape: const RoundedRectangleBorder(
                            borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
                          ),
                          builder: (_) => _DownloadTransferSheet(
                            transfer: transfer,
                            fileName: transfer.task.filename,
                            platform: _downloadPlatformForFileName(transfer.task.filename),
                          ),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          child: Row(
                            children: [
                              Container(
                                width: 34,
                                height: 34,
                                decoration: BoxDecoration(
                                  color: accent.withValues(alpha: .12),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Icon(
                                  complete
                                      ? LucideIcons.check
                                      : failed || cancelled
                                          ? LucideIcons.alertCircle
                                          : LucideIcons.download,
                                  size: 17,
                                  color: accent,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      transfer.task.filename,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.bodySmall?.copyWith(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      '${_activityStatus(status)} · ${_formatCreatedAt(transfer.task.creationTime)}',
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.labelSmall?.copyWith(
                                        color: scheme.onSurfaceVariant,
                                      ),
                                    ),
                                    if (complete)
                                      FutureBuilder<int?>(
                                        future: _cachedDownloadFileSize(transfer),
                                        builder: (context, sizeSnapshot) {
                                          final size = sizeSnapshot.data;
                                          if (size == null) return const SizedBox.shrink();
                                          return Padding(
                                            padding: const EdgeInsets.only(top: 3),
                                            child: Text(
                                              _formatBytes(size),
                                              style: theme.textTheme.labelSmall?.copyWith(
                                                color: scheme.onSurfaceVariant,
                                              ),
                                            ),
                                          );
                                        },
                                      ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              ValueListenableBuilder<double?>(
                                valueListenable: transfer.progressNotifier,
                                builder: (context, progress, _) => Text(
                                  complete
                                      ? '100%'
                                      : progress == null
                                          ? '—'
                                          : '${(progress * 100).clamp(0, 100).round()}%',
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    fontWeight: FontWeight.w800,
                                    fontFeatures: const [FontFeature.tabularFigures()],
                                  ),
                                ),
                              ),
                              const SizedBox(width: 3),
                              if (_isTerminalStatus(status))
                                IconButton(
                                  tooltip: 'Clear this activity',
                                  visualDensity: VisualDensity.compact,
                                  constraints: const BoxConstraints.tightFor(
                                    width: 32,
                                    height: 32,
                                  ),
                                  padding: EdgeInsets.zero,
                                  onPressed: _clearing
                                      ? null
                                      : () => _clearActivity(
                                            context, [transfer], individual: true),
                                  icon: Icon(
                                    LucideIcons.x,
                                    size: 16,
                                    color: scheme.onSurfaceVariant,
                                  ),
                                )
                              else
                                Icon(
                                  LucideIcons.chevronRight,
                                  size: 16,
                                  color: scheme.onSurfaceVariant,
                                ),
                            ],
                          ),
                        ),
                      );
                    },
                  );
                }),
            ],
          ),
        );
      },
    );
  }
}

class _DownloadTransferSheet extends StatefulWidget {
  const _DownloadTransferSheet({
    required this.transfer,
    required this.fileName,
    required this.platform,
  });
  final Transfer transfer;
  final String fileName;
  final String platform;

  @override
  State<_DownloadTransferSheet> createState() => _DownloadTransferSheetState();
}

class _DownloadTransferSheetState extends State<_DownloadTransferSheet> {
  late Transfer _transfer;
  bool _sharing = false;
  bool _saving = false;
  bool _retrying = false;

  @override
  void initState() {
    super.initState();
    _transfer = widget.transfer;
  }

  Future<void> _retryDownload() async {
    if (_retrying) return;
    setState(() => _retrying = true);
    try {
      final restarted = await FileDownloader().transfers.getOrStart(
        _transfer.task,
        reEnqueueIfFailed: true,
      );
      _DownloadLifecycleObserver.attach(restarted, widget.fileName);
      if (mounted) setState(() => _transfer = restarted);
    } catch (_) {
      if (mounted) {
        showAppMessage(
          'Unable to retry this download. Please try again.',
          type: AppFeedbackType.error,
        );
      }
    } finally {
      if (mounted) setState(() => _retrying = false);
    }
  }

  Future<void> _saveFileToDevice() async {
    if (_saving || _sharing) return;
    setState(() => _saving = true);
    try {
      final file = await _transfer.file;
      if (!await file.exists() ||
          await file.length() <= 0 ||
          !await _hasExpectedDownloadSignature(file, widget.fileName)) {
        throw StateError('Downloaded file is missing or has an unexpected format');
      }
      final bytes = await file.readAsBytes();
      final savedUri = await FilePicker.saveFile(
        dialogTitle: 'Save VTIndex download',
        fileName: widget.fileName,
        bytes: bytes,
      );
      if (mounted && savedUri != null) {
        showAppMessage('File saved to the selected device location.');
      } else if (mounted) {
        showAppMessage('Save cancelled. The downloaded file remains in VTIndex.');
      }
    } catch (_) {
      if (mounted) {
        showAppMessage(
          'Unable to save this file to the selected location. Try sharing it instead.',
          type: AppFeedbackType.error,
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _shareFile() async {
    if (_sharing) return;
    final box = context.findRenderObject() as RenderBox?;
    final origin = box == null
        ? null
        : box.localToGlobal(Offset.zero) & box.size;
    setState(() => _sharing = true);
    try {
      final file = await _transfer.file;
      if (!await file.exists() ||
          await file.length() <= 0 ||
          !await _hasExpectedDownloadSignature(file, widget.fileName)) {
        throw StateError('Downloaded file is missing, empty, or has an unexpected format');
      }
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path)],
          subject: widget.fileName,
          text: 'Downloaded from VTIndex Download Center',
          sharePositionOrigin: origin,
        ),
      );
    } catch (_) {
      if (mounted) {
        showAppMessage('Unable to share this file. Please try again.',
            type: AppFeedbackType.error);
      }
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  String _statusLabel(TaskStatus status) {
    return switch (status) {
      TaskStatus.enqueued => 'Queued',
      TaskStatus.running => 'Downloading',
      TaskStatus.paused => 'Paused',
      TaskStatus.complete => 'Completed',
      TaskStatus.failed => 'Download failed',
      TaskStatus.notFound => 'File not found',
      TaskStatus.waitingToRetry => 'Retrying',
      TaskStatus.canceled => 'Cancelled',
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final transfer = _transfer;

    final media = MediaQuery.of(context);
    final keyboardInset = media.viewInsets.bottom;
    final availableHeight = (media.size.height - keyboardInset - media.padding.top - 24)
        .clamp(240.0, media.size.height * .9).toDouble();

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: availableHeight),
      child: SingleChildScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: EdgeInsets.fromLTRB(20, 8, 20, 20 + keyboardInset),
        child: ValueListenableBuilder<TaskStatus>(
          valueListenable: transfer.statusNotifier,
          builder: (context, status, _) {
          final isComplete = status == TaskStatus.complete;
          final isFailed = status == TaskStatus.failed ||
              status == TaskStatus.notFound ||
              status == TaskStatus.canceled;
          final isPaused = status == TaskStatus.paused;
          final canRetry = status == TaskStatus.failed || status == TaskStatus.notFound;

          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      color: (isComplete
                              ? const Color(0xFF16A36A)
                              : isFailed
                                  ? scheme.error
                                  : const Color(0xFFD8A82E))
                          .withValues(alpha: .13),
                      borderRadius: BorderRadius.circular(15),
                    ),
                    child: Icon(
                      isComplete
                          ? LucideIcons.check
                          : isFailed
                              ? LucideIcons.alertCircle
                              : LucideIcons.download,
                      color: isComplete
                          ? const Color(0xFF16A36A)
                          : isFailed
                              ? scheme.error
                              : const Color(0xFFD8A82E),
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 13),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isComplete
                              ? 'Download ready'
                              : isFailed
                                  ? 'Download status'
                                  : 'Downloading file',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          widget.fileName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(30),
                    ),
                    child: Text(
                      _statusLabel(status),
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 25),
              ValueListenableBuilder<double?>(
                valueListenable: transfer.progressNotifier,
                builder: (context, progress, _) {
                  final percent = progress == null
                      ? null
                      : (progress * 100).clamp(0, 100).round();
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            isComplete
                                ? 'File saved in VTIndex'
                                : isFailed
                                    ? 'Transfer did not finish'
                                    : isPaused
                                        ? 'Download paused'
                                        : 'Transfer progress',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            isComplete ? '100%' : percent == null ? '—' : '$percent%',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(20),
                        child: LinearProgressIndicator(
                          value: isComplete ? 1 : isFailed ? 0 : progress,
                          minHeight: 9,
                          backgroundColor: scheme.surfaceContainerHighest,
                          color: isComplete
                              ? const Color(0xFF16A36A)
                              : const Color(0xFFD8A82E),
                        ),
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 15),
              Text(
                isComplete
                    ? 'Your file is stored in VTIndex app storage. Save a copy to a device location or open it with a compatible app.'
                    : isFailed
                        ? 'The download was interrupted or the server returned an error. You can close this panel and try again.'
                        : 'You can leave this screen. VTIndex will continue tracking the transfer and show its status in system notifications.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                  height: 1.5,
                ),
              ),
              if (isFailed) ...[
                const SizedBox(height: 16),
                Row(children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(49),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      child: const Text('Close'),
                    ),
                  ),
                  if (canRetry) ...[
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: _retrying ? null : _retryDownload,
                        icon: _retrying
                            ? const SizedBox(width: 17, height: 17, child: CircularProgressIndicator(strokeWidth: 2))
                            : const Icon(LucideIcons.refreshCw, size: 17),
                        label: Text(_retrying ? 'Retrying...' : 'Retry download'),
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFFD8A82E),
                          foregroundColor: const Color(0xFF14233A),
                          minimumSize: const Size.fromHeight(49),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                      ),
                    ),
                  ],
                ]),
              ],
              if (isComplete) ...[
                const SizedBox(height: 14),
                _DownloadInstructionList(platform: widget.platform),
                const SizedBox(height: 14),
                Row(children: [
                  Expanded(child: OutlinedButton.icon(
                    onPressed: (_saving || _sharing) ? null : _saveFileToDevice,
                    icon: _saving
                        ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(LucideIcons.folderDown, size: 17),
                    label: Text(_saving ? 'Saving...' : 'Save to Device'),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(49),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                  )),
                  const SizedBox(width: 10),
                  Expanded(child: FilledButton.icon(
                    onPressed: (_sharing || _saving) ? null : _shareFile,
                    icon: _sharing
                        ? const SizedBox(width: 17, height: 17, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(LucideIcons.externalLink, size: 18),
                    label: Text(_sharing ? 'Preparing...' : 'Open / Share'),
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFFD8A82E),
                      foregroundColor: const Color(0xFF14233A),
                      minimumSize: const Size.fromHeight(49),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                  )),
                ]),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Done'),
                ),
              ] else if (!isFailed) ...[
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          try {
                            if (isPaused) {
                              await transfer.resume();
                            } else {
                              await transfer.pause();
                            }
                          } catch (_) {
                            if (context.mounted) {
                              showAppMessage(
                                isPaused
                                    ? 'Unable to resume this download. Please try again.'
                                    : 'Unable to pause this download. Please try again.',
                                type: AppFeedbackType.error,
                              );
                            }
                          }
                        },
                        icon: Icon(
                          isPaused ? LucideIcons.play : LucideIcons.pause,
                          size: 16,
                        ),
                        label: Text(isPaused ? 'Resume' : 'Pause'),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(47),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextButton.icon(
                        onPressed: () async {
                          try {
                            await transfer.cancel();
                            if (context.mounted) Navigator.of(context).pop();
                          } catch (_) {
                            if (context.mounted) {
                              showAppMessage(
                                'Unable to cancel this download. Please try again.',
                                type: AppFeedbackType.error,
                              );
                            }
                          }
                        },
                        icon: const Icon(LucideIcons.x, size: 16),
                        label: const Text('Cancel download'),
                        style: TextButton.styleFrom(
                          foregroundColor: scheme.error,
                          minimumSize: const Size.fromHeight(47),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Continue in background'),
                ),
              ],
            ],
          );
          },
        ),
      ),
    );
  }
}

class _DownloadPlatformCard extends StatefulWidget {
  const _DownloadPlatformCard({
    required this.title,
    required this.subtitle,
    required this.buttonLabel,
    required this.icon,
    required this.accent,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final String buttonLabel;
  final IconData icon;
  final Color accent;
  final Future<void> Function() onTap;

  @override
  State<_DownloadPlatformCard> createState() => _DownloadPlatformCardState();
}

class _DownloadPlatformCardState extends State<_DownloadPlatformCard> {
  bool _isOpening = false;

  Future<void> _handleTap() async {
    if (_isOpening) return;
    setState(() => _isOpening = true);
    try {
      await widget.onTap();
    } finally {
      if (mounted) setState(() => _isOpening = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final scheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: theme.dividerColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: widget.accent.withValues(alpha: dark ? .20 : .10),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(widget.icon, color: widget.accent, size: 20),
          ),
          const SizedBox(height: 10),
          Text(widget.title, style: TextStyle(
            color: scheme.onSurface,
            fontSize: 12,
            fontWeight: FontWeight.w800,
          )),
          const SizedBox(height: 3),
          Text(widget.subtitle, style: TextStyle(
            color: scheme.onSurfaceVariant,
            fontSize: 9,
          )),
          const SizedBox(height: 11),
          SizedBox(
            width: double.infinity,
            child: FilledButton.tonal(
              onPressed: _isOpening ? null : _handleTap,
              style: FilledButton.styleFrom(
                foregroundColor: dark
                    ? widget.accent.withValues(alpha: .95)
                    : widget.accent,
                backgroundColor: widget.accent.withValues(
                  alpha: dark ? .18 : .09,
                ),
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
                textStyle: const TextStyle(
                  fontSize: 9,
                  fontWeight: FontWeight.w800,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: _isOpening
                  ? const SizedBox(                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(
                      widget.buttonLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
            ),
          ),
        ],
      ),
    );
  }
}


class _DownloadConfirmSheet extends StatelessWidget {
  const _DownloadConfirmSheet({required this.platform, required this.fileName});
  final String platform;
  final String fileName;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final media = MediaQuery.of(context);
    final keyboardInset = media.viewInsets.bottom;
    final availableHeight = (media.size.height - keyboardInset - media.padding.top - 24)
        .clamp(180.0, media.size.height * .9).toDouble();
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: availableHeight),
      child: SingleChildScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: EdgeInsets.fromLTRB(20, 8, 20, 20 + keyboardInset),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Container(width: 44, height: 44, decoration: BoxDecoration(color: const Color(0xFFD8A82E).withValues(alpha: .14), borderRadius: BorderRadius.circular(14)), child: const Icon(LucideIcons.download, color: Color(0xFFD8A82E))),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Confirm download', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 3),
            Text('$platform · $fileName', maxLines: 2, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
          ])),
        ]),
        const SizedBox(height: 12),
        Text('The file will download in VTIndex. You can monitor progress, pause it, or continue in the background.', style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant, height: 1.45)),
        const SizedBox(height: 18),
        Row(children: [
          Expanded(child: OutlinedButton(onPressed: () => Navigator.of(context).pop(false), style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))), child: const Text('Cancel'))),
          const SizedBox(width: 10),
          Expanded(child: FilledButton.icon(onPressed: () => Navigator.of(context).pop(true), icon: const Icon(LucideIcons.download, size: 17), label: const Text('Download'), style: FilledButton.styleFrom(backgroundColor: const Color(0xFFD8A82E), foregroundColor: const Color(0xFF14233A), minimumSize: const Size.fromHeight(48), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))))),
        ]),
        ]),
      ),
    );
  }
}
class _DownloadInstructionList extends StatelessWidget {
  const _DownloadInstructionList({required this.platform});
  final String platform;

  List<(String, String)> get _steps => switch (platform) {
    'Windows' => [
      ('Locate the installer', 'After the download completes, open the downloaded VTIndex installer file from your Downloads folder.'),
      ('Review the security prompt', 'Continue only when the file source and publisher are trusted. Approve the Windows prompt.'),
      ('Complete setup', 'Follow the installer prompts, then launch MetaTrader 5 from the Start menu.'),
      ('Sign in', 'Use the MT5 credentials shown in your VTIndex account details and select the VTindex-MT5 server.'),
    ],
    'macOS' => [
      ('Extract the package', 'Open the downloaded ZIP file to extract the MetaTrader 5 installer package.'),
      ('Run the installer', 'Open the .pkg file and follow the macOS installation prompts.'),
      ('Open MetaTrader 5', 'Launch the app from Applications. If macOS displays a security warning, verify the source before allowing it.'),
      ('Sign in', 'Use the MT5 credentials shown in your VTIndex account details and select the VTindex-MT5 server.'),
    ],
    'Android' => [
      ('Open the APK', 'After the download, tap Share / Save and choose a file manager or open action to locate the downloaded APK file.'),
      ('Allow installation', 'If Android blocks the APK, allow your file manager or browser to install unknown apps only if you trust this source.'),
      ('Install the app', 'Open the APK and follow the Android installation prompts. Disable the unknown-app permission afterwards.'),
      ('Sign in', 'Open MetaTrader 5 and use the MT5 credentials shown in your VTIndex account details.'),
    ],
    'iOS' => [
      ('Open the App Store', 'Continue to the official MetaTrader 5 App Store listing.'),
      ('Install the app', 'Tap Get and authenticate with your Apple Account, Face ID or Touch ID.'),
      ('Sign in', 'Open MetaTrader 5 and use the MT5 credentials shown in your VTIndex account details.'),
    ],
    _ => [
      ('Check your device', 'This file type is not recognized as a supported installer for this device.'),
      ('Verify the source', 'Use the official VTIndex platform or contact support before opening the file.'),
    ],
  };

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 3),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      child: Column(
        children: [
          for (var i = 0; i < _steps.length; i++)
            _DownloadCenterStep(
              number: (i + 1).toString().padLeft(2, '0'),
              title: _steps[i].$1,
              detail: _steps[i].$2,
            ),
        ],
      ),
    );
  }
}

class _DownloadCenterStep extends StatelessWidget {
  const _DownloadCenterStep({
    required this.number,
    required this.title,
    required this.detail,
  });

  final String number;
  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final muted = scheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 11),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 31, height: 31,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: const Color(0xFFFFC52E).withValues(alpha: .17),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(number, style: const TextStyle(
              color: Color(0xFFB88716), fontSize: 9, fontWeight: FontWeight.w900,
            )),
          ),
          const SizedBox(width: 11),
          Expanded(child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: TextStyle(
                color: scheme.onSurface, fontSize: 10, fontWeight: FontWeight.w800,
              )),
              const SizedBox(height: 3),
              Text(detail, style: TextStyle(color: muted, fontSize: 9, height: 1.45)),
            ],
          )),
        ],
      ),
    );
  }
}
