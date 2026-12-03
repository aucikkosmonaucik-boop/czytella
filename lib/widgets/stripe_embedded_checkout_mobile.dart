import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../services/api_service.dart';
import '../services/url_launcher_service.dart';

class StripeEmbeddedCheckoutView extends StatefulWidget {
  final String publishableKey;
  final String clientSecret;
  final String orderId;
  final VoidCallback onCompleted;

  const StripeEmbeddedCheckoutView({
    super.key,
    required this.publishableKey,
    required this.clientSecret,
    required this.orderId,
    required this.onCompleted,
  });

  @override
  State<StripeEmbeddedCheckoutView> createState() =>
      _StripeEmbeddedCheckoutViewState();
}

class _StripeEmbeddedCheckoutViewState
    extends State<StripeEmbeddedCheckoutView> {
  WebViewController? _controller;
  bool _loading = true;
  bool _completed = false;
  String? _error;

  bool get _isMobileWebViewSupported =>
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS;

  @override
  void initState() {
    super.initState();
    if (!_isMobileWebViewSupported) {
      _loading = false;
      _error = 'Osadzona płatność Stripe jest dostępna na WWW i w aplikacji mobilnej.';
      return;
    }

    final uri = Uri.parse('${ApiService.baseUrl}/api/payments/embedded-checkout')
        .replace(queryParameters: {
      'clientSecret': widget.clientSecret,
      'orderId': widget.orderId,
    });

    final controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..addJavaScriptChannel(
        'CzytellaStripeChannel',
        onMessageReceived: (JavaScriptMessage message) {
          if (!mounted || _completed) return;
          try {
            final decoded = json.decode(message.message);
            if (decoded is Map && decoded['type'] == 'complete') {
              _completed = true;
              widget.onCompleted();
            }
          } catch (_) {}
        },
      )
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (_) {
            if (mounted) setState(() => _loading = false);
          },
          onNavigationRequest: (NavigationRequest request) {
            final url = request.url;
            if (url.startsWith('czytella://payment-return') ||
                url.contains('/api/payments/return')) {
              if (!_completed && mounted) {
                _completed = true;
                widget.onCompleted();
              }
              return NavigationDecision.prevent;
            }
            // External bank / Revolut / Klarna app links
            if (!url.startsWith('http://') && !url.startsWith('https://')) {
              UrlLauncherService.openUrl(url);
              return NavigationDecision.prevent;
            }
            return NavigationDecision.navigate;
          },
          onWebResourceError: (err) {
            if (mounted && err.isForMainFrame == true) {
              setState(() {
                _loading = false;
                _error = 'Błąd ładowania płatności Stripe (${err.description}).';
              });
            }
          },
        ),
      )
      ..loadRequest(uri);

    _controller = controller;
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            _error!,
            style: TextStyle(color: Colors.red.shade700),
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    if (_controller == null) return const SizedBox.shrink();
    return Stack(
      children: [
        WebViewWidget(controller: _controller!),
        if (_loading) const Center(child: CircularProgressIndicator()),
      ],
    );
  }
}
