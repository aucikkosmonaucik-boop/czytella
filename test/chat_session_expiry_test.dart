import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:czytella/models/chat_message.dart';
import 'package:czytella/models/user_profile.dart';
import 'package:czytella/providers/czytella_provider.dart';
import 'package:czytella/services/api_service.dart';
import 'package:czytella/views/chat_detail_screen.dart';
import 'package:czytella/views/chat_list_view.dart';

http.Response _jsonResponse(Object data, int statusCode) {
  return http.Response.bytes(
    utf8.encode(json.encode(data)),
    statusCode,
    headers: {'content-type': 'application/json; charset=utf-8'},
  );
}

void main() {
  tearDown(() async {
    ApiService.testHttpClient = null;
    ApiService.onUnauthorized = null;
    await ApiService.clearAuthToken();
  });

  testWidgets(
    'ChatListView prompts for re-login when /api/conversations returns 401 and recovers after login',
    (WidgetTester tester) async {
      final cachedUser = UserProfile(
        id: 'user_42',
        name: 'Anna Czytelnik',
        email: 'anna@example.com',
        city: 'Warszawa',
        createdAt: DateTime(2026, 1, 1),
        isVerified: true,
      );

      SharedPreferences.setMockInitialValues({
        'czytella_is_logged_in': true,
        'czytella_user_profile': json.encode(cachedUser.toJson()),
      });
      await ApiService.clearAuthToken();

      ApiService.testHttpClient = MockClient((request) async {
        final path = request.url.path;
        final authHeader = request.headers['Authorization'] ?? '';

        if (path == '/api/conversations') {
          if (authHeader != 'Bearer valid-jwt-token') {
            return _jsonResponse({
              'error': 'Wymagane zalogowanie.',
              'code': 'AUTH_REQUIRED',
            }, 401);
          }
          return _jsonResponse([
            {
              'id': 'conv_1',
              'listingId': 'listing_1',
              'bookTitle': 'Wiedźmin',
              'bookAuthor': 'Andrzej Sapkowski',
              'otherUserId': 'user_99',
              'otherUserName': 'Jan Kowalski',
              'otherUserCity': 'Kraków',
              'lastActivity': DateTime.now().toIso8601String(),
              'unreadCount': 1,
              'messages': [
                {
                  'id': 'msg_1',
                  'senderId': 'user_99',
                  'senderName': 'Jan Kowalski',
                  'text': 'Cześć, książka aktualna?',
                  'timestamp': DateTime.now().toIso8601String(),
                  'isMe': false,
                },
              ],
            },
          ], 200);
        }

        if (path == '/api/auth/login') {
          return _jsonResponse({
            'success': true,
            'token': 'valid-jwt-token',
            'user': cachedUser.toJson(),
          }, 200);
        }

        if (path.startsWith('/api/users/')) {
          return _jsonResponse(cachedUser.toJson(), 200);
        }

        if (path == '/api/listings' ||
            path.startsWith('/api/orders') ||
            path.startsWith('/api/follows') ||
            path.startsWith('/api/notifications')) {
          return _jsonResponse([], 200);
        }

        return _jsonResponse({}, 200);
      });

      final provider = CzytellaProvider(autoSync: false);
      // Wait for async initialization + initial conversation sync (which gets 401)
      await tester.runAsync(() async {
        await Future.delayed(const Duration(milliseconds: 100));
      });

      expect(provider.isAuthenticated, isTrue);
      expect(provider.sessionExpired, isTrue);

      await tester.pumpWidget(
        ChangeNotifierProvider<CzytellaProvider>.value(
          value: provider,
          child: const MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(size: Size(400, 800)),
              child: ChatListView(),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Wymagane ponowne logowanie'), findsOneWidget);
      expect(find.text('Zaloguj się ponownie'), findsOneWidget);

      // Re-authenticate: should clear sessionExpired and load conversations
      final ok = await tester.runAsync(() async {
        final loggedIn = await provider.login(
          email: 'anna@example.com',
          password: 'password123',
        );
        await Future.delayed(const Duration(milliseconds: 100));
        return loggedIn;
      });

      expect(ok, isTrue);
      expect(provider.sessionExpired, isFalse);
      expect(ApiService.authToken, 'valid-jwt-token');
      expect(provider.conversations.length, 1);

      await tester.pump();

      expect(find.text('Wymagane ponowne logowanie'), findsNothing);
      expect(find.text('Jan Kowalski'), findsOneWidget);
      expect(find.text('Cześć, książka aktualna?'), findsOneWidget);

      provider.dispose();
    },
  );

  testWidgets(
    'ChatListView renders conversations older than 7 days without locale crash and preserves chats on 500 error',
    (WidgetTester tester) async {
      final cachedUser = UserProfile(
        id: 'user_42',
        name: 'Anna Czytelnik',
        email: 'anna@example.com',
        city: 'Warszawa',
        createdAt: DateTime(2026, 1, 1),
        isVerified: true,
      );

      SharedPreferences.setMockInitialValues({
        'czytella_is_logged_in': true,
        'czytella_user_profile': json.encode(cachedUser.toJson()),
        'czytella_auth_token': 'valid-jwt-token',
      });
      await ApiService.setAuthToken('valid-jwt-token');

      bool failNextConversationsRequest = false;
      final oldDate = DateTime.now().subtract(const Duration(days: 14));

      ApiService.testHttpClient = MockClient((request) async {
        final path = request.url.path;
        if (path == '/api/conversations') {
          if (failNextConversationsRequest) {
            return _jsonResponse({'error': 'Server error'}, 500);
          }
          return _jsonResponse([
            {
              'id': 'conv_old',
              'listingId': 'listing_old',
              'bookTitle': 'Solaris',
              'bookAuthor': 'Stanisław Lem',
              'otherUserId': 'user_77',
              'otherUserName': 'Marek Nowak',
              'otherUserCity': 'Gdańsk',
              'updatedAt': oldDate.toIso8601String(),
              'unreadCount': 0,
              'messages': [
                {
                  'id': 'msg_old',
                  'senderId': 'user_77',
                  'senderName': 'Marek Nowak',
                  'text': 'Wiadomość sprzed 2 tygodni',
                  'timestamp': oldDate.toIso8601String(),
                  'isMe': false,
                },
              ],
            },
          ], 200);
        }
        if (path.startsWith('/api/users/')) {
          return _jsonResponse(cachedUser.toJson(), 200);
        }
        return _jsonResponse([], 200);
      });

      final provider = CzytellaProvider(autoSync: false);
      await tester.runAsync(() async {
        await Future.delayed(const Duration(milliseconds: 100));
      });

      expect(provider.conversations.length, 1);

      await tester.pumpWidget(
        ChangeNotifierProvider<CzytellaProvider>.value(
          value: provider,
          child: const MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(size: Size(400, 800)),
              child: ChatListView(),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(find.text('Marek Nowak'), findsOneWidget);
      expect(find.text('Wiadomość sprzed 2 tygodni'), findsOneWidget);

      // Simulate transient 500 server error — existing conversations must stay intact
      failNextConversationsRequest = true;
      await tester.runAsync(() async {
        await provider.refreshConversations();
      });
      await tester.pump();

      expect(provider.conversations.length, 1);
      expect(find.text('Marek Nowak'), findsOneWidget);

      provider.dispose();
    },
  );

  testWidgets(
    'ChatDetailScreen shows re-login prompt when session is expired',
    (WidgetTester tester) async {
      final cachedUser = UserProfile(
        id: 'user_42',
        name: 'Anna Czytelnik',
        email: 'anna@example.com',
        city: 'Warszawa',
        createdAt: DateTime(2026, 1, 1),
        isVerified: true,
      );

      SharedPreferences.setMockInitialValues({
        'czytella_is_logged_in': true,
        'czytella_user_profile': json.encode(cachedUser.toJson()),
      });
      await ApiService.clearAuthToken();

      ApiService.testHttpClient = MockClient((request) async {
        if (request.url.path == '/api/conversations') {
          return _jsonResponse({'error': 'Auth required'}, 401);
        }
        if (request.url.path.startsWith('/api/users/')) {
          return _jsonResponse(cachedUser.toJson(), 200);
        }
        return _jsonResponse([], 200);
      });

      final provider = CzytellaProvider(autoSync: false);
      await tester.runAsync(() async {
        await Future.delayed(const Duration(milliseconds: 100));
      });

      expect(provider.sessionExpired, isTrue);

      final conv = ChatConversation(
        id: 'conv_1',
        listingId: 'listing_1',
        bookTitle: 'Diuna',
        bookAuthor: 'Frank Herbert',
        otherUserId: 'user_99',
        otherUserName: 'Jan Kowalski',
        otherUserCity: 'Kraków',
        messages: const [],
      );

      await tester.pumpWidget(
        ChangeNotifierProvider<CzytellaProvider>.value(
          value: provider,
          child: MaterialApp(
            home: ChatDetailScreen(conversation: conv),
          ),
        ),
      );
      await tester.pump();

      expect(
        find.text('Sesja wygasła. Zaloguj się ponownie, aby wysyłać wiadomości.'),
        findsOneWidget,
      );
      expect(find.text('Zaloguj ponownie'), findsOneWidget);

      provider.dispose();
    },
  );
}
