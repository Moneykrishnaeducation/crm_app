import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../services/auth_api.dart';

enum PaymentCheckoutOutcome { returned, cancelled, closed }

class PaymentCheckoutResult {
  const PaymentCheckoutResult({required this.outcome, this.finalUrl});

  final PaymentCheckoutOutcome outcome;
  final String? finalUrl;
}

class PaymentCheckoutPage extends StatefulWidget {
  const PaymentCheckoutPage({
    super.key,
    required this.initialUrl,
    this.title = 'Secure Checkout',
    this.returnUrls = const <String>[],
    this.failureUrls = const <String>[],
  });

  final String initialUrl;
  final String title;
  final List<String> returnUrls;
  final List<String> failureUrls;

  @override
  State<PaymentCheckoutPage> createState() => _PaymentCheckoutPageState();
}

class _PaymentCheckoutPageState extends State<PaymentCheckoutPage> {
  late final WebViewController _controller;
  double _progress = 0;
  bool _hasPopped = false;

  static const Set<String> _externalSchemes = <String>{
    'upi',
    'tez',
    'phonepe',
    'paytmmp',
    'bhim',
    'gpay',
    'credpay',
    'intent',
    'mailto',
    'tel',
  };

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onProgress: (int progress) {
            if (!mounted) return;
            setState(() => _progress = progress / 100.0);
          },
          onNavigationRequest: (NavigationRequest request) {
            final uri = Uri.tryParse(request.url);
            if (uri == null) return NavigationDecision.navigate;

            if (_isReturnUrl(uri)) {
              _completeWithReturn(uri);
              return NavigationDecision.prevent;
            }

            final scheme = uri.scheme.toLowerCase();
            if (_externalSchemes.contains(scheme)) {
              unawaited(_launchExternalUri(uri));
              return NavigationDecision.prevent;
            }

            return NavigationDecision.navigate;
          },
          onPageStarted: (String url) {
            final uri = Uri.tryParse(url);
            if (uri != null && _isReturnUrl(uri)) {
              _completeWithReturn(uri);
            }
          },
        ),
      )
      ..loadRequest(Uri.parse(widget.initialUrl));
  }

  bool _matchesConfiguredUrl(Uri uri, List<String> targets) {
    final host = uri.host.toLowerCase();
    final path = uri.path.toLowerCase();
    for (final raw in targets) {
      final target = Uri.tryParse(raw.trim());
      if (target == null || target.host.isEmpty) continue;
      if (host == target.host.toLowerCase() &&
          (target.path.isEmpty ||
              target.path == '/' ||
              path.startsWith(target.path.toLowerCase()))) {
        return true;
      }
    }
    return false;
  }

  bool _isReturnUrl(Uri uri) {
    final scheme = uri.scheme.toLowerCase();
    if (scheme == 'vtindex') return true;
    if (scheme != 'http' && scheme != 'https') return false;

    if (_matchesConfiguredUrl(uri, widget.returnUrls) ||
        _matchesConfiguredUrl(uri, widget.failureUrls)) {
      return true;
    }

    final host = uri.host.toLowerCase();
    final apiHost = AuthApi.instance.baseUri.host.toLowerCase();
    final isCrmHost =
        host == 'client.hi5trader.com' ||
        host.endsWith('.vtindex.com') ||
        host == 'client.hi5trader.com' ||
        host.endsWith('.hi5trader.com') ||
        (apiHost.isNotEmpty && host == apiHost);
    if (!isCrmHost) return false;

    final path = uri.path.toLowerCase();
    return path.isEmpty ||
        path == '/' ||
        path.startsWith('/dashboard') ||
        path.startsWith('/login') ||
        path.startsWith('/funds') ||
        path.startsWith('/deposit');
  }

  void _completeWithReturn(Uri uri) {
    if (_hasPopped || !mounted) return;
    _hasPopped = true;
    final raw = uri.toString().toLowerCase();
    final matchedFailure =
        _matchesConfiguredUrl(uri, widget.failureUrls) &&
        !_matchesConfiguredUrl(uri, widget.returnUrls);
    final isCancel =
        matchedFailure ||
        raw.contains('cancel') ||
        raw.contains('fail') ||
        uri.queryParameters['status']?.toLowerCase() == 'failed' ||
        uri.queryParameters['status']?.toLowerCase() == 'cancelled';
    Navigator.of(context).pop(
      PaymentCheckoutResult(
        outcome: isCancel
            ? PaymentCheckoutOutcome.cancelled
            : PaymentCheckoutOutcome.returned,
        finalUrl: uri.toString(),
      ),
    );
  }

  Future<void> _launchExternalUri(Uri uri) async {
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      // Ignore if the specific UPI/wallet app is not installed.
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        leading: IconButton(
          icon: const Icon(Icons.close),
          tooltip: 'Close checkout',
          onPressed: () {
            if (_hasPopped) return;
            _hasPopped = true;
            Navigator.of(context).pop(
              const PaymentCheckoutResult(
                outcome: PaymentCheckoutOutcome.closed,
              ),
            );
          },
        ),
        actions: <Widget>[
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Reload',
            onPressed: () => _controller.reload(),
          ),
        ],
        bottom: _progress < 1.0
            ? PreferredSize(
                preferredSize: const Size.fromHeight(3),
                child: LinearProgressIndicator(value: _progress),
              )
            : null,
      ),
      body: WebViewWidget(controller: _controller),
    );
  }
}
