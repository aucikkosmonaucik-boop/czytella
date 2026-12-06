import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'cookie_consent_js.dart';

enum CookieConsentChoice {
  unset,
  essentialOnly,
  all,
}

/// Manages user cookie consent state and synchronizes it with Google Consent Mode.
class CookieConsentService extends ChangeNotifier {
  CookieConsentService._();

  static final CookieConsentService instance = CookieConsentService._();
  static const String _prefsKey = 'czytella_cookie_consent_v1';

  CookieConsentChoice _choice = CookieConsentChoice.unset;
  bool _initialized = false;
  bool _isBannerVisible = false;

  CookieConsentChoice get choice => _choice;
  bool get isInitialized => _initialized;
  bool get isBannerVisible => kIsWeb && _initialized && _isBannerVisible;
  bool get analyticsGranted => _choice == CookieConsentChoice.all;

  Future<void> init() async {
    if (_initialized) return;
    if (!kIsWeb) {
      _initialized = true;
      _isBannerVisible = false;
      return;
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_prefsKey);
      if (saved == 'all') {
        _choice = CookieConsentChoice.all;
        _isBannerVisible = false;
        setCookieConsentJs(true);
      } else if (saved == 'essentialOnly') {
        _choice = CookieConsentChoice.essentialOnly;
        _isBannerVisible = false;
        setCookieConsentJs(false);
      } else {
        _choice = CookieConsentChoice.unset;
        _isBannerVisible = true;
      }
    } catch (_) {
      _choice = CookieConsentChoice.unset;
      _isBannerVisible = true;
    }

    _initialized = true;
    notifyListeners();
  }

  Future<void> setConsent(CookieConsentChoice choice) async {
    if (choice == CookieConsentChoice.unset) return;
    _choice = choice;
    _isBannerVisible = false;
    final granted = choice == CookieConsentChoice.all;

    if (kIsWeb) {
      setCookieConsentJs(granted);
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _prefsKey,
        granted ? 'all' : 'essentialOnly',
      );
    } catch (_) {}

    notifyListeners();
  }

  void reopenBanner() {
    if (!kIsWeb) return;
    _isBannerVisible = true;
    notifyListeners();
  }
}
