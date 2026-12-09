import 'dart:async';
import 'dart:convert';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show Color;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'api_service.dart';

const String _czytellaChannelId = 'czytella_default';
const String _czytellaChannelName = 'Powiadomienia Czytella';
const String _czytellaChannelDescription =
    'Powiadomienia o sprzedaży książek, zamówieniach i wiadomościach.';
const Color _czytellaAccentColor = Color(0xFFE4002B);

const String _webApiKey = String.fromEnvironment(
  'FIREBASE_WEB_API_KEY',
  defaultValue: 'AIzaSyCbI4stcu76wtwXlX5ygDnB-KhGyDBc9A8',
);
const String _webAppId = String.fromEnvironment(
  'FIREBASE_WEB_APP_ID',
  defaultValue: '',
);
const String _webProjectId = String.fromEnvironment(
  'FIREBASE_WEB_PROJECT_ID',
  defaultValue: 'czytella',
);
const String _webSenderId = String.fromEnvironment(
  'FIREBASE_WEB_MESSAGING_SENDER_ID',
  defaultValue: '101838187858',
);
const String _webStorageBucket = String.fromEnvironment(
  'FIREBASE_WEB_STORAGE_BUCKET',
  defaultValue: 'czytella.firebasestorage.app',
);
const String _webVapidKey = String.fromEnvironment(
  'FIREBASE_WEB_VAPID_KEY',
  defaultValue: '',
);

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
  Map<String, dynamic>? _pendingNotificationData;

  VoidCallback? onNotificationReceived;
  void Function(Map<String, dynamic> data)? onNotificationTap;
  void Function(String title, String body, Map<String, dynamic> data)?
      onForegroundBanner;

  bool get _isMobilePlatform {
    if (kIsWeb) return false;
    return defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS;
  }

  bool get _isSupportedPlatform => _isMobilePlatform || kIsWeb;

  String get _platformName {
    if (kIsWeb) return 'web';
    if (defaultTargetPlatform == TargetPlatform.iOS) return 'ios';
    return 'android';
  }

  Map<String, dynamic>? consumePendingNotificationTap() {
    final pending = _pendingNotificationData;
    _pendingNotificationData = null;
    return pending;
  }

  Future<void> initialize() async {
    if (_isInitialized || !_isSupportedPlatform) return;
    _isInitialized = true;

    try {
      if (Firebase.apps.isEmpty) {
        if (kIsWeb) {
          if (_webAppId.isEmpty) {
            debugPrint(
              'PushNotificationService: Web Push skipped (FIREBASE_WEB_APP_ID not set).',
            );
            _isFirebaseAvailable = false;
            return;
          }
          await Firebase.initializeApp(
            options: const FirebaseOptions(
              apiKey: _webApiKey,
              appId: _webAppId,
              messagingSenderId: _webSenderId,
              projectId: _webProjectId,
              storageBucket: _webStorageBucket,
            ),
          );
        } else {
          await Firebase.initializeApp();
        }
      }
      _isFirebaseAvailable = true;
    } catch (e) {
      // Happens when google-services.json / GoogleService-Info.plist / Web config is not added yet.
      debugPrint('PushNotificationService: Firebase not configured yet ($e)');
      _isFirebaseAvailable = false;
      return;
    }

    if (!kIsWeb) {
      FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
      await _initLocalNotifications();
      await _requestPermissions();
    }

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

    await _localNotifications.initialize(
      settings: initSettings,
      onDidReceiveNotificationResponse: _handleLocalNotificationResponse,
    );

    final launchDetails =
        await _localNotifications.getNotificationAppLaunchDetails();
    final launchPayload = launchDetails?.notificationResponse?.payload;
    if ((launchDetails?.didNotificationLaunchApp ?? false) &&
        launchPayload != null &&
        launchPayload.isNotEmpty) {
      _dispatchPayloadString(launchPayload);
    }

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

  void _handleLocalNotificationResponse(NotificationResponse response) {
    final payload = response.payload;
    if (payload == null || payload.isEmpty) return;
    _dispatchPayloadString(payload);
  }

  void _dispatchPayloadString(String payload) {
    try {
      final decoded = jsonDecode(payload);
      if (decoded is Map) {
        final data = Map<String, dynamic>.from(decoded);
        _dispatchTapData(data);
      }
    } catch (e) {
      debugPrint('PushNotificationService: invalid notification payload: $e');
    }
  }

  Future<void> _requestPermissions() async {
    try {
      await FirebaseMessaging.instance.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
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
    final data = message.data;
    final isChat = data['type'] == 'chat';

    if (kIsWeb) {
      onForegroundBanner?.call(title, body, data);
      return;
    }

    if (!isChat) {
      onForegroundBanner?.call(title, body, data);
    }

    final senderName = (data['senderName'] ?? '').toString().trim();
    final bookTitle = (data['bookTitle'] ?? '').toString().trim();
    final StyleInformation styleInfo = isChat
        ? MessagingStyleInformation(
            const Person(name: 'Ty'),
            conversationTitle: bookTitle.isNotEmpty ? bookTitle : null,
            messages: [
              Message(
                body,
                DateTime.now(),
                Person(name: senderName.isNotEmpty ? senderName : title),
              ),
            ],
          )
        : BigTextStyleInformation(
            body,
            contentTitle: title,
            summaryText: 'Czytella',
          );

    final androidDetails = AndroidNotificationDetails(
      _czytellaChannelId,
      _czytellaChannelName,
      channelDescription: _czytellaChannelDescription,
      importance: Importance.high,
      priority: Priority.high,
      color: _czytellaAccentColor,
      category: isChat
          ? AndroidNotificationCategory.message
          : AndroidNotificationCategory.status,
      styleInformation: styleInfo,
    );
    final details = NotificationDetails(
      android: androidDetails,
      iOS: const DarwinNotificationDetails(),
    );

    await _localNotifications.show(
      id: message.hashCode,
      title: title,
      body: body,
      notificationDetails: details,
      payload: data.isNotEmpty ? jsonEncode(data) : null,
    );
  }

  void _handleNotificationTap(RemoteMessage message) {
    _dispatchTapData(message.data);
  }

  void _dispatchTapData(Map<String, dynamic> data) {
    if (data.isEmpty) return;
    if (onNotificationTap != null) {
      onNotificationTap!.call(data);
    } else {
      _pendingNotificationData = data;
    }
  }

  Future<void> syncUserToken(String email) async {
    final cleanEmail = email.trim().toLowerCase();
    _currentEmail = cleanEmail;
    if (!_isSupportedPlatform || !_isFirebaseAvailable || cleanEmail.isEmpty) {
      return;
    }

    try {
      if (kIsWeb) {
        final settings = await FirebaseMessaging.instance.requestPermission(
          alert: true,
          badge: true,
          sound: true,
        );
        if (settings.authorizationStatus == AuthorizationStatus.denied) {
          return;
        }
      }

      final token = kIsWeb
          ? await FirebaseMessaging.instance.getToken(
              vapidKey: _webVapidKey.isNotEmpty ? _webVapidKey : null,
            )
          : await FirebaseMessaging.instance.getToken();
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
    if (!_isSupportedPlatform || !_isFirebaseAvailable || cleanEmail.isEmpty) {
      return;
    }

    try {
      final token = _lastRegisteredToken ??
          (kIsWeb
              ? await FirebaseMessaging.instance.getToken(
                  vapidKey: _webVapidKey.isNotEmpty ? _webVapidKey : null,
                )
              : await FirebaseMessaging.instance.getToken());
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
