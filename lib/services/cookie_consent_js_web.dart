import 'dart:js_interop';

@JS('__czytellaSetCookieConsent')
external void _czytellaSetCookieConsent(bool granted);

void setCookieConsentJs(bool granted) {
  try {
    _czytellaSetCookieConsent(granted);
  } catch (_) {}
}
