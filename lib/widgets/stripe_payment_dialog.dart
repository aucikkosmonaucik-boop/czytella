import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'stripe_embedded_checkout.dart';

class StripePaymentDialog extends StatelessWidget {
  final String publishableKey;
  final String clientSecret;
  final String orderId;

  const StripePaymentDialog({
    super.key,
    required this.publishableKey,
    required this.clientSecret,
    required this.orderId,
  });

  /// Returns `true` if Stripe Embedded Checkout reported completion.
  static Future<bool> show(
    BuildContext context, {
    required String publishableKey,
    required String clientSecret,
    required String orderId,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StripePaymentDialog(
        publishableKey: publishableKey,
        clientSecret: clientSecret,
        orderId: orderId,
      ),
    );
    return result == true;
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final width = math.min(size.width - 32, 540.0);
    final height = math.min(size.height * 0.78, 620.0);

    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
      title: const Row(
        children: [
          Icon(Icons.lock_outline_rounded, color: Color(0xFF1E5128)),
          SizedBox(width: 8),
          Expanded(child: Text('Bezpieczna płatność Stripe')),
        ],
      ),
      content: SizedBox(
        width: width,
        height: height,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: StripeEmbeddedCheckoutView(
            publishableKey: publishableKey,
            clientSecret: clientSecret,
            orderId: orderId,
            onCompleted: () {
              if (Navigator.of(context).canPop()) {
                Navigator.of(context).pop(true);
              }
            },
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Anuluj'),
        ),
      ],
    );
  }
}
