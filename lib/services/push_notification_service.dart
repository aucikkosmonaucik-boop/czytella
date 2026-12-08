import 'dart:async';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'api_service.dart';

const String _czytellaChannelId = 'czytella_default';
const String _czytellaChannelName = 'Powiadomienia Czytella';
const String _czytellaChannelDescription =
    'Powiadomienia o sprzedaży książek, zamówieniach i wiadomościach.';

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp();
    }
  } catch (e) {
    debugPrint('FCM background init error: $e');
  }
}

class PushNotificationService {
  PushNotificationService._();

  static final PushNotificationService instance = PushNotificationService._();

  final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();

  bool _isInitialized = false;
  bool _isFirebaseAvailable = false;
  String? _currentEmail;
  String? _lastRegisteredToken;
  StreamSubscription<String>? _tokenRefreshSub;
  StreamSubscription<RemoteMessage>? _foregroundMessageSub;
  StreamSubscription<RemoteMessage>? _openedAppSub;

  VoidCallback? onNotificationReceived;
  void Function(Map<String, dynamic> data)? onNotificationTap;

  bool get _isMobilePlatform {
    if (kIsWeb) return false;
    return defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS;
  }

  String get _platformName {
    if (defaultTargetPlatform == TargetPlatform.iOS) return 'ios';
    return 'android';
  }

  Future<void> initialize() async {
    if (_isInitialized || !_isMobilePlatform) return;
    _isInitialized = true;

    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp();
      }
      _isFirebaseAvailable = true;
    } catch (e) {
      // Happens when google-services.json / GoogleService-Info.plist is not added yet.
      debugPrint('PushNotificationService: Firebase not configured yet ($e)');
      _isFirebaseAvailable = false;
      return;
    }

    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

    await _initLocalNotifications();
    await _requestPermissions();

    _foregroundMessageSub =
        FirebaseMessaging.onMessage.listen(_handleForegroundMessage);
    _openedAppSub =
        FirebaseMessaging.onMessageOpenedApp.listen(_handleNotificationTap);

    final initialMessage = await FirebaseMessaging.instance.getInitialMessage();
    if (initialMessage != null) {
      _handleNotificationTap(initialMessage);
    }

    _tokenRefreshSub =
        FirebaseMessaging.instance.onTokenRefresh.listen((newToken) async {
      final email = _currentEmail;
      if (email != null && email.isNotEmpty) {
        _lastRegisteredToken = newToken;
        await ApiService.registerPushToken(
          email: email,
          token: newToken,
          platform: _platformName,
        );
      }
    });
  }

  Future<void> _initLocalNotifications() async {
    const androidSettings =
        AndroidInitializationSettings('@mipmap/ic_launcher');
    const darwinSettings = DarwinInitializationSettings();
    const initSettings = InitializationSettings(
      android: androidSettings,
      iOS: darwinSettings,
    );

    await _localNotifications.initialize(settings: initSettings);

    const channel = AndroidNotificationChannel(
      _czytellaChannelId,
      _czytellaChannelName,
      description: _czytellaChannelDescription,
      importance: Importance.high,
    );

    final androidPlugin =
        _localNotifications.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
    await androidPlugin?.createNotificationChannel(channel);
  }

  Future<void> _requestPermissions() async {
    try {
      await FirebaseMessaging.instance.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
      if (defaultTargetPlatform == TargetPlatform.android) {
        final androidPlugin =
            _localNotifications.resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin>();
        await androidPlugin?.requestNotificationsPermission();
      }
    } catch (e) {
      debugPrint('PushNotificationService: permission request error: $e');
    }
  }

  Future<void> _handleForegroundMessage(RemoteMessage message) async {
    onNotificationReceived?.call();

    final notification = message.notification;
    if (notification == null) return;

    final title = notification.title ?? 'Czytella';
    final body = notification.body ?? '';

    const androidDetails = AndroidNotificationDetails(
      _czytellaChannelId,
      _czytellaChannelName,
      channelDescription: _czytellaChannelDescription,
      importance: Importance.high,
      priority: Priority.high,
    );
    const details = NotificationDetails(
      android: androidDetails,
      iOS: DarwinNotificationDetails(),
    );

    await _localNotifications.show(
      id: message.hashCode,
      title: title,
      body: body,
      notificationDetails: details,
    );
  }

  void _handleNotificationTap(RemoteMessage message) {
    onNotificationTap?.call(message.data);
  }

  Future<void> syncUserToken(String email) async {
    final cleanEmail = email.trim().toLowerCase();
    _currentEmail = cleanEmail;
    if (!_isMobilePlatform || !_isFirebaseAvailable || cleanEmail.isEmpty) {
      return;
    }

    try {
      final token = await FirebaseMessaging.instance.getToken();
      if (token == null || token.isEmpty) return;
      _lastRegisteredToken = token;
      await ApiService.registerPushToken(
        email: cleanEmail,
        token: token,
        platform: _platformName,
      );
    } catch (e) {
      debugPrint('PushNotificationService.syncUserToken error: $e');
    }
  }

  Future<void> unregisterCurrentUser(String email) async {
    final cleanEmail = email.trim().toLowerCase();
    _currentEmail = null;
    if (!_isMobilePlatform || !_isFirebaseAvailable || cleanEmail.isEmpty) {
      return;
    }

    try {
      final token =
          _lastRegisteredToken ?? await FirebaseMessaging.instance.getToken();
      if (token != null && token.isNotEmpty) {
        await ApiService.unregisterPushToken(email: cleanEmail, token: token);
      }
      _lastRegisteredToken = null;
    } catch (e) {
      debugPrint('PushNotificationService.unregisterCurrentUser error: $e');
    }
  }

  Future<void> dispose() async {
    await _tokenRefreshSub?.cancel();
    await _foregroundMessageSub?.cancel();
    await _openedAppSub?.cancel();
  }
}
