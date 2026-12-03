import 'dart:js_interop';
import 'dart:ui_web' as ui_web;
import 'package:flutter/material.dart';
import 'package:web/web.dart' as web;

@JS('__czytellaMountStripeCheckout')
external JSPromise<JSString> _mountStripeCheckout(
  String containerId,
  String publishableKey,
  String clientSecret,
  JSFunction onComplete,
);

@JS('__czytellaDestroyStripeCheckout')
external void _destroyStripeCheckout(String containerId);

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
  static int _viewCounter = 0;
  late final String _viewType;
  late final String _containerId;
  bool _mounted = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _viewCounter += 1;
    _viewType = 'czytella-stripe-checkout-$_viewCounter';
    _containerId = 'czytella-stripe-el-$_viewCounter';

    final containerId = _containerId;
    ui_web.platformViewRegistry.registerViewFactory(_viewType, (int viewId) {
      final div = web.document.createElement('div') as web.HTMLDivElement
        ..id = containerId
        ..style.width = '100%'
        ..style.height = '100%'
        ..style.overflowY = 'auto';

      Future.delayed(const Duration(milliseconds: 120), () {
        _initCheckout();
      });

      return div;
    });
  }

  Future<void> _initCheckout() async {
    if (_mounted || !mounted) return;
    _mounted = true;
    try {
      final errMsg = await _mountStripeCheckout(
        _containerId,
        widget.publishableKey,
        widget.clientSecret,
        (() {
          if (mounted) {
            widget.onCompleted();
          }
        }).toJS,
      ).toDart;
      final text = errMsg.toDart;
      if (text.isNotEmpty && mounted) {
        setState(() => _error = text);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'Błąd uruchamiania Stripe: $e');
      }
    }
  }

  @override
  void dispose() {
    try {
      _destroyStripeCheckout(_containerId);
    } catch (_) {}
    super.dispose();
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
    return HtmlElementView(viewType: _viewType);
  }
}
