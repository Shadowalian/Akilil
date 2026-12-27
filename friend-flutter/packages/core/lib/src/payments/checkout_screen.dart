import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:url_launcher/url_launcher.dart';

import '../theme/design_tokens.dart';
import '../util/i18n.dart';

/// True when [url] is the page the payment provider sends people back to.
bool isCheckoutReturn(Uri? url, Uri returnUrl) =>
    url != null && url.host == returnUrl.host && url.path == returnUrl.path;

/// The provider's payment page (Chapa, or the simulated one in test mode),
/// shown inside the app.
///
/// Pops `true` when the provider sent the person back, and null when they
/// closed it. Neither means "paid": ask the server to verify afterwards.
class CheckoutScreen extends StatefulWidget {
  const CheckoutScreen({super.key, required this.url, required this.returnUrl, this.testMode = false});

  final Uri url;
  final Uri returnUrl;
  final bool testMode;

  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<CheckoutScreen> {
  var _done = false;
  var _loading = true;
  String? _error;
  InAppWebViewController? _controller;

  void _finishIfReturned(Uri? url) {
    if (_done || !mounted || !isCheckoutReturn(url, widget.returnUrl)) return;
    _done = true;
    Navigator.of(context).pop(true);
  }

  Future<NavigationActionPolicy> _route(InAppWebViewController _, NavigationAction action) async {
    final url = action.request.url;
    _finishIfReturned(url);
    if (_done) return NavigationActionPolicy.CANCEL;
    const inPage = {'http', 'https', 'about', 'data', 'blob'};
    if (url == null || inPage.contains(url.scheme)) return NavigationActionPolicy.ALLOW;
    // Wallet apps such as telebirr open through their own link type.
    try {
      await launchUrl(url, mode: LaunchMode.externalApplication);
    } catch (_) {}
    return NavigationActionPolicy.CANCEL;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: FriendColors.background,
      appBar: AppBar(
        title: Text(coreTr('Payment')),
        leading: IconButton(
          tooltip: coreTr('Close'),
          icon: const Icon(Icons.close_rounded),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            if (widget.testMode) const TestModeBanner(),
            Expanded(child: kIsWeb ? _browserTab(context) : _webView(context)),
          ],
        ),
      ),
    );
  }

  /// The browser build has no in-app page; pay in a new tab and come back.
  Widget _browserTab(BuildContext context) => Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(coreTr('The payment page opens in a new tab. Come back here when you are done.'), textAlign: TextAlign.center),
            const SizedBox(height: 20),
            FilledButton(onPressed: () => launchUrl(widget.url), child: Text(coreTr('Open payment page'))),
            const SizedBox(height: 10),
            OutlinedButton(onPressed: () => Navigator.of(context).pop(true), child: Text(coreTr("I've finished paying"))),
          ],
        ),
      );

  Widget _webView(BuildContext context) => Stack(
        fit: StackFit.expand,
        children: [
          InAppWebView(
            initialUrlRequest: URLRequest(url: WebUri.uri(widget.url)),
            initialSettings: InAppWebViewSettings(useShouldOverrideUrlLoading: true),
            onWebViewCreated: (c) => _controller = c,
            shouldOverrideUrlLoading: _route,
            // Redirects do not always pass through the hook above.
            onLoadStart: (_, url) => _finishIfReturned(url),
            onLoadStop: (_, url) {
              _finishIfReturned(url);
              if (mounted) setState(() => _loading = false);
            },
            onReceivedError: (_, request, error) {
              if (_done || request.isForMainFrame != true || error.type == WebResourceErrorType.CANCELLED) return;
              if (mounted) {
                setState(() {
                  _loading = false;
                  _error = coreTr('The payment page could not be loaded. Check your connection.');
                });
              }
            },
          ),
          if (_loading) const Center(child: CircularProgressIndicator()),
          if (_error != null)
            ColoredBox(
              color: FriendColors.background,
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(_error!, textAlign: TextAlign.center),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: () {
                        setState(() {
                          _error = null;
                          _loading = true;
                        });
                        _controller?.reload();
                      },
                      child: Text(coreTr('Try again')),
                    ),
                  ],
                ),
              ),
            ),
        ],
      );
}

/// Shown wherever money is handled while the server is in test mode.
class TestModeBanner extends StatelessWidget {
  const TestModeBanner({super.key});

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        color: FriendColors.accent.withValues(alpha: 0.25),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Text(
          coreTr('Test mode: no real money moves.'),
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.labelLarge?.copyWith(color: FriendColors.textPrimary),
        ),
      );
}
