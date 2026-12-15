import 'dart:js_interop';

@JS('__czytellaRenderGoogleSurveyOptIn')
external void _czytellaRenderGoogleSurveyOptIn(
  String orderId,
  String email,
  String deliveryCountry,
  String estimatedDeliveryDate,
);

void renderGoogleSurveyOptInJs({
  required String orderId,
  required String email,
  required String deliveryCountry,
  required String estimatedDeliveryDate,
}) {
  try {
    _czytellaRenderGoogleSurveyOptIn(
      orderId,
      email,
      deliveryCountry,
      estimatedDeliveryDate,
    );
  } catch (_) {}
}
