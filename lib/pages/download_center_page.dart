part of '../main.dart';

const _mt5WindowsUrl =
    'https://download.terminal.free/cdn/web/vtindex.ltd/mt5/vtindex5setup.exe';
const _mt5MacUrl =
    'https://download.terminal.free/cdn/web/metaquotes.ltd/mt5/MetaTrader5.pkg.zip';
const _mt5AndroidApkUrl =
    'https://download.terminal.free/cdn/web/metaquotes.software.corp/mt5/metatrader5.apk?utm_source=www.metatrader5.com&utm_campaign=install.metaquotes';
const _mt5IphoneUrl =
    'https://apps.apple.com/us/app/metatrader-5/id413251709?utm_campaign=install.metaquotes&utm_source=www.metatrader5.com';
const _vtindexPlatformUrl = 'https://client.vtindex.com/platform';

class BrokerDownloadCenterPage extends StatelessWidget {
  const BrokerDownloadCenterPage({super.key});

  Future<void> _openLink(BuildContext context, String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null ||
        uri.scheme != 'https' ||
        !uri.hasAuthority ||
        uri.host.isEmpty) {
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

  Future<void> _confirmAndroidDownload(BuildContext context) async {
    final proceed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Download Android APK?'),
        content: const Text(
          'The APK will be downloaded inside VTIndex. After it completes, use '
          'the share sheet to save or open the file. Continue only if you trust '
          'the download source.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Continue'),
          ),
        ],
      ),
    );
    if (proceed == true && context.mounted) {
      await _downloadAndShare(
        context,
        url: _mt5AndroidApkUrl,
        fileName: 'MetaTrader5.apk',
      );
    }
  }

  Future<void> _downloadAndShare(
    BuildContext context, {
    required String url,
    required String fileName,
  }) async {
    final uri = Uri.tryParse(url);
    if (uri == null ||
        uri.scheme != 'https' ||
        !uri.hasAuthority ||
        uri.host.isEmpty) {
      showAppMessage('This download link is not valid.');
      return;
    }

    final client = http.Client();
    final transfer = ValueNotifier<_DownloadProgress>(
      const _DownloadProgress(status: 'Connecting to download server...'),
    );
    var cancelled = false;
    File? partialFile;

    final dialogFuture = showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => ValueListenableBuilder<_DownloadProgress>(
        valueListenable: transfer,
        builder: (context, state, _) => AlertDialog(
          title: Text(state.isComplete ? 'Download complete' : 'Downloading $fileName'),
          content: SizedBox(
            width: 360,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LinearProgressIndicator(value: state.progress),
                const SizedBox(height: 12),
                Text(state.status, style: Theme.of(context).textTheme.bodySmall),
                if (state.totalBytes > 0) ...[
                  const SizedBox(height: 5),
                  Text(
                    '${_formatDownloadSize(state.receivedBytes)} of ${_formatDownloadSize(state.totalBytes)}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
                if (state.error != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    state.error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                      fontSize: 12,
                    ),
                  ),
                ],
                if (state.isComplete) ...[
                  const SizedBox(height: 10),
                  const Text(
                    'The file is saved in VTIndex app storage. Share it to save it to your device or open it with a compatible app.',
                    style: TextStyle(fontSize: 12, height: 1.4),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            if (state.isComplete)
              TextButton.icon(
                onPressed: () async {
                  final box = context.findRenderObject() as RenderBox?;
                  final origin = box == null
                      ? null
                      : box.localToGlobal(Offset.zero) & box.size;
                  try {
                    await SharePlus.instance.share(
                      ShareParams(
                        files: [XFile(state.filePath!)],
                        subject: fileName,
                        text: 'Downloaded from VTIndex Download Center',
                        sharePositionOrigin: origin,
                      ),
                    );
                  } catch (_) {
                    showAppMessage('Unable to open the share menu for this file.');
                  }
                },
                icon: const Icon(LucideIcons.share2, size: 16),
                label: const Text('Share / Save'),
              ),
            TextButton(
              onPressed: () {
                cancelled = !state.isComplete;
                if (cancelled) client.close();
                Navigator.of(dialogContext).pop();
              },
              child: Text(state.isComplete ? 'Done' : 'Cancel'),
            ),
          ],
        ),
      ),
    );

    unawaited(() async {
      IOSink? sink;
      try {
        final response = await client.send(http.Request('GET', uri));
        if (response.statusCode < 200 || response.statusCode >= 300) {
          throw HttpException('Download server returned HTTP ${response.statusCode}.');
        }
        final contentType = response.headers['content-type']?.toLowerCase() ?? '';
        if (contentType.contains('text/html')) {
          throw const HttpException('The server returned a web page instead of a download file.');
        }

        final appDirectory = await getApplicationDocumentsDirectory();
        final downloadDirectory = Directory('${appDirectory.path}/downloads');
        await downloadDirectory.create(recursive: true);
        partialFile = File('${downloadDirectory.path}/$fileName');
        if (await partialFile!.exists()) {
          await partialFile!.delete();
        }
        sink = partialFile!.openWrite();

        final total = response.contentLength ?? 0;
        var received = 0;
        transfer.value = _DownloadProgress(
          status: 'Downloading...',
          totalBytes: total,
        );

        await for (final chunk in response.stream) {
          if (cancelled) throw const _DownloadCancelled();
          sink.add(chunk);
          received += chunk.length;
          transfer.value = _DownloadProgress(
            status: total > 0
                ? 'Downloading ${((received / total) * 100).clamp(0, 100).toStringAsFixed(0)}%'
                : 'Downloaded ${_formatDownloadSize(received)}',
            receivedBytes: received,
            totalBytes: total,
          );
        }

        await sink.flush();
        await sink.close();
        sink = null;

        if (cancelled) throw const _DownloadCancelled();
        if (received == 0) {
          throw const HttpException('The download was empty. Please try again.');
        }

        transfer.value = _DownloadProgress(
          status: 'Download finished successfully.',
          receivedBytes: received,
          totalBytes: total,
          filePath: partialFile!.path,
          isComplete: true,
        );
      } catch (error) {
        if (sink != null) await sink.close();
        if (partialFile != null && await partialFile!.exists()) {
          await partialFile!.delete();
        }
        if (!cancelled) {
          transfer.value = _DownloadProgress(
            status: 'Download could not be completed.',
            error: error is HttpException
                ? error.message
                : 'Check your connection and try again.',
          );
        }
      } finally {
        client.close();
      }
    }());

    await dialogFuture;
    cancelled = true;
    client.close();
    transfer.dispose();
  }

  static String _formatDownloadSize(int bytes) {
    if (bytes >= 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    if (bytes >= 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }
    return '$bytes B';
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
                const SizedBox(height: 20),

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
                                    Text('Open VTIndex Platform', style: TextStyle(
                                      fontSize: 12, fontWeight: FontWeight.w800,
                                    )),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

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
                            onTap: () => _confirmAndroidDownload(context),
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
                      'Windows, macOS and Android files download inside VTIndex with live progress. When complete, use Share / Save to export the file or open it with a compatible app. iPhone installation is handled through the App Store.',
                      style: TextStyle(color: muted, fontSize: 9, height: 1.45),
                    )),
                  ],
                ),

                const SizedBox(height: 22),
                Text('INSTALLATION GUIDE', style: TextStyle(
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
                      _DownloadCenterStep(
                        number: '01',
                        title: 'Windows',
                        detail: 'Open the downloaded VTIndex setup .exe file, approve the Windows security prompt only if the publisher and source are trusted, then follow the installer.',
                      ),
                      _DownloadCenterStep(
                        number: '02',
                        title: 'macOS',
                        detail: 'Extract the downloaded ZIP, open the MetaTrader 5 .pkg installer and follow the macOS installation prompts.',
                      ),
                      _DownloadCenterStep(
                        number: '03',
                        title: 'Android',
                        detail: 'Prefer the Google Play version when available. For the APK, open the downloaded file and allow your browser to install apps only if you trust this source; disable that permission again after installation.',
                      ),
                      _DownloadCenterStep(
                        number: '04',
                        title: 'iPhone',
                        detail: 'Open the App Store listing, tap Get and authenticate with your Apple Account, Face ID or Touch ID.',
                      ),
                    ],
                  ),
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
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DownloadProgress {
  const _DownloadProgress({
    required this.status,
    this.receivedBytes = 0,
    this.totalBytes = 0,
    this.filePath,
    this.error,
    this.isComplete = false,
  });

  final String status;
  final int receivedBytes;
  final int totalBytes;
  final String? filePath;
  final String? error;
  final bool isComplete;

  double? get progress => totalBytes > 0
      ? (receivedBytes / totalBytes).clamp(0.0, 1.0).toDouble()
      : null;
}

class _DownloadCancelled implements Exception {
  const _DownloadCancelled();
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
                  ? const SizedBox(
                      width: 14,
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
