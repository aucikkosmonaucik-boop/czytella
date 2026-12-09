import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:czytella/providers/czytella_provider.dart';
import 'package:czytella/services/api_service.dart';
import 'package:czytella/views/auth_dialog.dart';
import 'package:czytella/views/user_profile_dialog.dart';
import 'package:czytella/views/create_listing_dialog.dart';
import 'package:czytella/models/book.dart';
import 'package:czytella/models/listing.dart';
import 'package:czytella/views/listing_detail_screen.dart';
import 'package:czytella/views/chat_detail_screen.dart';
import 'package:provider/provider.dart';

http.Response _jsonRes(Map<String, dynamic> data, int statusCode) {
  return http.Response.bytes(
    utf8.encode(json.encode(data)),
    statusCode,
    headers: {'content-type': 'application/json; charset=utf-8'},
  );
}

http.Client _createMockAuthClient() {
  final Map<String, Map<String, dynamic>> users = {};
  final List<Map<String, dynamic>> loginHistory = [];

  return MockClient((request) async {
    final path = request.url.path;
    final body = request.body.isNotEmpty
        ? Map<String, dynamic>.from(json.decode(request.body))
        : <String, dynamic>{};

    if (path == '/api/auth/register') {
      final email = (body['email'] as String).trim().toLowerCase();
      if (users.containsKey(email) && users[email]!['isVerified'] == true) {
        return _jsonRes({
          'error': 'Konto z tym adresem e-mail już istnieje.',
          'code': 'EMAIL_ALREADY_REGISTERED',
        }, 409);
      }
      users[email] = {
        'id': 'user_${users.length + 1}',
        'name': body['name'],
        'email': email,
        'city': body['city'] ?? 'Warszawa',
        'bio': body['bio'],
        'password': body['password'],
        'createdAt': DateTime.now().toIso8601String(),
        'rating': 5.0,
        'completedExchanges': 0,
        'isAdmin': email == 'aucikkosmonaucik@gmail.com',
        'isBlocked': false,
        'isVerified': false,
        'code': '123456',
      };
      return _jsonRes({
        'success': true,
        'requiresVerification': true,
        'email': email,
      }, 201);
    }

    if (path == '/api/auth/verify') {
      final email = (body['email'] as String).trim().toLowerCase();
      final code = (body['code'] as String).trim();
      final user = users[email];
      if (user == null || user['code'] != code) {
        return _jsonRes({'error': 'Nieprawidłowy kod weryfikacyjny.'}, 400);
      }
      user['isVerified'] = true;
      return _jsonRes({'success': true, 'user': user}, 200);
    }

    if (path == '/api/auth/login') {
      final email = (body['email'] as String).trim().toLowerCase();
      final password = body['password'] as String? ?? '';
      final user = users[email];
      if (user == null || user['password'] != password) {
        if (user != null) {
          loginHistory.insert(0, {
            'id': 'lh_${loginHistory.length + 1}',
            'email': email,
            'ipAddress': '127.0.0.1',
            'deviceLabel': 'Chrome • Windows',
            'userAgent': 'Mozilla/5.0',
            'status': 'failed',
            'createdAt': DateTime.now().toIso8601String(),
          });
        }
        return _jsonRes({'error': 'Nieprawidłowy adres e-mail lub hasło.'}, 401);
      }
      if (user['isVerified'] != true) {
        return _jsonRes({
          'error': 'Konto nie zostało jeszcze zweryfikowane.',
          'code': 'EMAIL_NOT_VERIFIED',
          'email': email,
        }, 403);
      }
      if (user['twoFactorEnabled'] == true) {
        final totpCode = (body['totpCode'] as String? ?? '').trim();
        if (totpCode.isEmpty) {
          return _jsonRes({
            'error': 'Wpisz 6-cyfrowy kod z aplikacji Google Authenticator.',
            'code': 'TWO_FACTOR_REQUIRED',
            'requiresTwoFactor': true,
            'email': email,
          }, 403);
        }
        if (totpCode != '654321') {
          loginHistory.insert(0, {
            'id': 'lh_${loginHistory.length + 1}',
            'email': email,
            'ipAddress': '127.0.0.1',
            'deviceLabel': 'Chrome • Windows',
            'userAgent': 'Mozilla/5.0',
            'status': 'failed',
            'createdAt': DateTime.now().toIso8601String(),
          });
          return _jsonRes({
            'error': 'Nieprawidłowy kod z Google Authenticator.',
            'code': 'INVALID_TOTP_CODE',
          }, 401);
        }
      }
      loginHistory.insert(0, {
        'id': 'lh_${loginHistory.length + 1}',
        'email': email,
        'ipAddress': '127.0.0.1',
        'deviceLabel': 'Chrome • Windows',
        'userAgent': 'Mozilla/5.0',
        'status': 'success',
        'createdAt': DateTime.now().toIso8601String(),
      });
      return _jsonRes({'success': true, 'user': user}, 200);
    }

    if (path == '/api/auth/2fa/setup') {
      final email = (body['email'] as String).trim().toLowerCase();
      final password = body['password'] as String? ?? '';
      final user = users[email];
      if (user == null || user['password'] != password) {
        return _jsonRes({'error': 'Nieprawidłowe obecne hasło.'}, 401);
      }
      return _jsonRes({
        'success': true,
        'secret': 'GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ',
        'otpauthUrl':
            'otpauth://totp/Czytella:$email?secret=GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ&issuer=Czytella',
        'qrCodeDataUrl':
            'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
      }, 200);
    }

    if (path == '/api/auth/2fa/enable') {
      final email = (body['email'] as String).trim().toLowerCase();
      final code = (body['code'] as String? ?? '').trim();
      final user = users[email];
      if (user == null) {
        return _jsonRes({'error': 'Nie znaleziono konta.'}, 404);
      }
      if (code != '654321') {
        return _jsonRes({
          'error': 'Nieprawidłowy kod z Google Authenticator. Spróbuj ponownie.',
        }, 401);
      }
      user['twoFactorEnabled'] = true;
      return _jsonRes({'success': true, 'user': user}, 200);
    }

    if (path == '/api/auth/2fa/disable') {
      final email = (body['email'] as String).trim().toLowerCase();
      final password = body['password'] as String? ?? '';
      final code = (body['code'] as String? ?? '').trim();
      final user = users[email];
      if (user == null || user['password'] != password) {
        return _jsonRes({'error': 'Nieprawidłowe obecne hasło.'}, 401);
      }
      if (code != '654321') {
        return _jsonRes({
          'error': 'Podaj poprawny 6-cyfrowy kod z Google Authenticator.',
        }, 401);
      }
      user['twoFactorEnabled'] = false;
      return _jsonRes({'success': true, 'user': user}, 200);
    }

    if (path == '/api/auth/change-password') {
      final email = (body['email'] as String).trim().toLowerCase();
      final currentPassword = body['currentPassword'] as String? ?? '';
      final newPassword = body['newPassword'] as String? ?? '';
      final user = users[email];
      if (user == null) {
        return _jsonRes({'error': 'Nie znaleziono konta.'}, 404);
      }
      if (user['password'] != currentPassword) {
        return _jsonRes({'error': 'Nieprawidłowe obecne hasło.'}, 401);
      }
      if (newPassword.length < 6) {
        return _jsonRes(
            {'error': 'Nowe hasło musi mieć minimum 6 znaków.'}, 400);
      }
      user['password'] = newPassword;
      return _jsonRes({
        'success': true,
        'message': 'Hasło zostało pomyślnie zmienione.',
      }, 200);
    }

    if (path == '/api/auth/login-history') {
      final email =
          (request.url.queryParameters['email'] ?? '').trim().toLowerCase();
      final filtered =
          loginHistory.where((e) => e['email'] == email).toList();
      return _jsonRes({'success': true, 'history': filtered}, 200);
    }

    return _jsonRes({'error': 'Not found'}, 404);
  });
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ApiService.testHttpClient = _createMockAuthClient();
  });

  tearDown(() {
    ApiService.testHttpClient = null;
  });

  test('Czytella user shelf starts empty with 0 sample books and 0 wishlist', () async {
    final provider = CzytellaProvider();
    await Future.delayed(const Duration(milliseconds: 50));

    expect(provider.userBooks, isEmpty);
    expect(provider.wishlist, isEmpty);
    expect(provider.isAuthenticated, isFalse);
    expect(provider.currentUser, isNull);
  });

  test('CzytellaProvider blocks unverified/unknown login and allows verified registration flow', () async {
    final provider = CzytellaProvider();
    await Future.delayed(const Duration(milliseconds: 50));

    // 0. Unregistered user cannot log in
    final unknownLogin = await provider.login(
      email: 'random@czytella.pl',
      password: 'anypassword',
    );
    expect(unknownLogin, isFalse);
    expect(provider.isAuthenticated, isFalse);

    // 1. Register new user -> awaits email verification (not logged in yet)
    final registered = await provider.register(
      name: 'Tomasz Nowak',
      email: 'tomasz.nowak@czytella.pl',
      password: 'bezpieczne_haslo_123',
      city: 'Kraków, Stare Miasto',
      bio: 'Czytam literaturę faktu i reportaże',
    );
    expect(registered, isTrue);
    expect(provider.isAuthenticated, isFalse);
    expect(provider.pendingVerificationEmail, 'tomasz.nowak@czytella.pl');

    // 1b. Unverified user cannot log in yet
    final unverifiedLogin = await provider.login(
      email: 'tomasz.nowak@czytella.pl',
      password: 'bezpieczne_haslo_123',
    );
    expect(unverifiedLogin, isFalse);
    expect(provider.lastAuthRequiresVerification, isTrue);

    // 1c. Verify email with 6-digit code -> logs in
    final verified = await provider.verifyEmail(
      email: 'tomasz.nowak@czytella.pl',
      code: '123456',
    );
    expect(verified, isTrue);
    expect(provider.isAuthenticated, isTrue);
    expect(provider.currentUser?.isVerified, isTrue);
    expect(provider.currentUser?.name, 'Tomasz Nowak');
    expect(provider.currentUser?.initials, 'TN');
    expect(provider.currentUser?.city, 'Kraków, Stare Miasto');
    expect(provider.currentUser?.bio, 'Czytam literaturę faktu i reportaże');

    // 2. Update profile
    await provider.updateProfile(
      name: 'Tomasz N.',
      city: 'Wrocław, Krzyki',
      bio: 'Nowy opis profilu',
    );
    expect(provider.currentUser?.name, 'Tomasz N.');
    expect(provider.currentUser?.city, 'Wrocław, Krzyki');
    expect(provider.currentUser?.bio, 'Nowy opis profilu');

    // 3. Logout
    await provider.logout();
    expect(provider.isAuthenticated, isFalse);
    expect(provider.currentUser, isNull);

    // 4. Wrong password is rejected
    final wrongPw = await provider.login(
      email: 'tomasz.nowak@czytella.pl',
      password: 'zle_haslo',
    );
    expect(wrongPw, isFalse);
    expect(provider.isAuthenticated, isFalse);

    // 5. Login again with correct password
    final loggedIn = await provider.login(
      email: 'tomasz.nowak@czytella.pl',
      password: 'bezpieczne_haslo_123',
    );
    expect(loggedIn, isTrue);
    expect(provider.isAuthenticated, isTrue);
    expect(provider.currentUser?.email, 'tomasz.nowak@czytella.pl');
  });

  testWidgets('AuthDialog renders login and register tabs', (WidgetTester tester) async {
    final provider = CzytellaProvider();

    // Test Login tab
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: provider,
        child: const MaterialApp(
          home: Scaffold(
            body: AuthDialog(initialTabIndex: 0),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Konto w Czytella'), findsOneWidget);
    expect(find.text('Logowanie'), findsOneWidget);
    expect(find.text('Rejestracja'), findsOneWidget);
    expect(find.text('Zaloguj się do swojego profilu'), findsOneWidget);
    expect(find.text('Zaloguj się'), findsOneWidget);
    expect(find.text('Szybkie logowanie demo (Jan Czytelnik)'), findsNothing);

    // Test Register tab
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: provider,
        child: const MaterialApp(
          home: Scaffold(
            body: AuthDialog(key: ValueKey('register'), initialTabIndex: 1),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Utwórz darmowe konto'), findsOneWidget);
    expect(find.text('Imię lub pseudonim'), findsOneWidget);
    expect(find.text('Twoje miasto / dzielnica'), findsOneWidget);
  });

  testWidgets('UserProfileDialog renders user details and stats when authenticated', (WidgetTester tester) async {
    final provider = CzytellaProvider();
    await provider.register(
      name: 'Ewa',
      email: 'ewa@czytella.pl',
      password: 'password123',
      city: 'Warszawa',
    );
    await provider.verifyEmail(email: 'ewa@czytella.pl', code: '123456');

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: provider,
        child: const MaterialApp(
          home: Scaffold(
            body: UserProfileDialog(),
          ),
        ),
      ),
    );
    await tester.pump();

    // Verify UserProfileDialog
    expect(find.text('Panel czytelnika'), findsOneWidget);
    expect(find.text('Ewa'), findsOneWidget);
    expect(find.text('Zweryfikowany czytelnik'), findsOneWidget);
    expect(find.text('Twoja aktywność'), findsOneWidget);
    expect(find.text('Przejdź do Mojej Półki'), findsOneWidget);
    expect(find.text('Edytuj dane profilu'), findsOneWidget);
    expect(find.text('Zmień hasło'), findsOneWidget);
    expect(find.text('Historia logowania'), findsOneWidget);
    expect(find.text('Wyloguj się z Czytelli'), findsOneWidget);
  });

  testWidgets('CreateListingDialog requires authentication', (WidgetTester tester) async {
    final provider = CzytellaProvider();

    // 1. Unauthenticated state -> shows login barrier
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: provider,
        child: const MaterialApp(
          home: Scaffold(
            body: CreateListingDialog(),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Wymagane logowanie'), findsOneWidget);
    expect(find.text('Zaloguj się lub załóż konto'), findsOneWidget);
    expect(find.text('Dodaj nowe ogłoszenie'), findsNothing);

    // 2. Authenticated state -> shows listing form
    await provider.register(
      name: 'Adam',
      email: 'adam@czytella.pl',
      password: 'password123',
      city: 'Kraków',
    );
    await provider.verifyEmail(email: 'adam@czytella.pl', code: '123456');

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: provider,
        child: const MaterialApp(
          home: Scaffold(
            body: CreateListingDialog(),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Dodaj nowe ogłoszenie'), findsOneWidget);
    expect(find.text('Tytuł książki *'), findsOneWidget);
    expect(find.text('Wymagane logowanie'), findsNothing);
  });

  testWidgets('ListingDetailScreen hides edit and delete actions when logged out', (WidgetTester tester) async {
    final provider = CzytellaProvider();

    // Create a listing that has isUserListing flag or current_user
    final listing = Listing(
      id: 'listing_test_1',
      book: Book(
        id: 'book_test_1',
        title: 'Solaris',
        author: 'Stanisław Lem',
        isbn: '9788308060000',
        description: 'Klasyka polskiej SF',
        condition: BookCondition.veryGood,
      ),
      sellerId: 'current_user',
      sellerName: 'Ja (Moje konto)',
      city: 'Kraków',
      latitude: 50.0647,
      longitude: 19.9450,
      isUserListing: true,
    );

    // 1. Unauthenticated state: edit/delete buttons and banner must NOT appear
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: provider,
        child: MaterialApp(
          home: ListingDetailScreen(listing: listing),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Edytuj ofertę'), findsNothing);
    expect(find.text('Usuń ogłoszenie'), findsNothing);
    expect(find.byTooltip('Edytuj ogłoszenie'), findsNothing);
    expect(find.byTooltip('Usuń ogłoszenie'), findsNothing);
    expect(find.text('To jest Twoje ogłoszenie. Możesz je edytować lub usunąć.'), findsNothing);
    expect(find.text('Napisz na czacie'), findsOneWidget);
    expect(find.text('Zaproponuj wymianę'), findsOneWidget);

    // 2. Now user logs in as owner: edit/delete actions should become available
    await provider.register(
      name: 'Ja (Moje konto)',
      email: 'owner@czytella.pl',
      password: 'password123',
      city: 'Kraków',
    );
    await provider.verifyEmail(email: 'owner@czytella.pl', code: '123456');

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: provider,
        child: MaterialApp(
          home: ListingDetailScreen(listing: listing),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Edytuj ofertę'), findsOneWidget);
    expect(find.text('Usuń ogłoszenie'), findsOneWidget);
    expect(find.byTooltip('Edytuj ogłoszenie'), findsOneWidget);
    expect(find.byTooltip('Usuń ogłoszenie'), findsOneWidget);
    expect(find.text('To jest Twoje ogłoszenie. Możesz je edytować lub usunąć.'), findsOneWidget);

    // 3. User logs out: actions must be hidden again
    await provider.logout();
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: provider,
        child: MaterialApp(
          home: ListingDetailScreen(listing: listing),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Edytuj ofertę'), findsNothing);
    expect(find.text('Usuń ogłoszenie'), findsNothing);
    expect(find.byTooltip('Edytuj ogłoszenie'), findsNothing);
    expect(find.text('To jest Twoje ogłoszenie. Możesz je edytować lub usunąć.'), findsNothing);
  });

  testWidgets('ListingDetailScreen displays working share button with tooltip', (WidgetTester tester) async {
    final provider = CzytellaProvider();
    final listing = Listing(
      id: 'listing_share_test',
      book: Book(
        id: 'book_share_1',
        title: 'Lalka',
        author: 'Bolesław Prus',
        isbn: '9788308060001',
        description: 'Klasyka',
        condition: BookCondition.good,
      ),
      sellerId: 'other_user',
      sellerName: 'Ktoś',
      city: 'Warszawa',
      latitude: 52.2297,
      longitude: 21.0122,
    );

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: provider,
        child: MaterialApp(
          home: ListingDetailScreen(listing: listing),
        ),
      ),
    );
    await tester.pump();

    final shareButton = find.byTooltip('Udostępnij ogłoszenie');
    expect(shareButton, findsOneWidget);
    expect(find.byIcon(Icons.share_outlined), findsOneWidget);

    await tester.tap(shareButton);
    await tester.pump();
  });

  testWidgets('Chat requires authentication to send messages', (WidgetTester tester) async {
    final provider = CzytellaProvider();
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 100)));
    await tester.pump();

    final testListing = Listing(
      id: 'listing_chat_test',
      book: const Book(
        id: 'book_1',
        title: 'Czysty Kod',
        author: 'Robert C. Martin',
        isbn: '9788328302341',
      ),
      sellerId: 'other_user',
      sellerName: 'Anna Kowalska',
      city: 'Warszawa',
      latitude: 52.2297,
      longitude: 21.0122,
    );
    final conv = provider.getOrCreateConversationForListing(testListing);
    final initialMessageCount = conv.messages.length;

    // 1. Unauthenticated test: sendMessage must be rejected
    provider.sendMessage(conv.id, 'Testowa wiadomość od gościa');
    expect(conv.messages.length, initialMessageCount);

    // 2. ChatDetailScreen in unauthenticated state shows login prompt, hides text field
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: provider,
        child: MaterialApp(
          home: ChatDetailScreen(conversation: conv),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Zaloguj się, aby pisać wiadomości i umawiać wymiany.'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);

    // 3. Authenticate user: text field appears and messages can be sent
    await provider.register(
      name: 'Marek Czytający',
      email: 'marek@czytella.pl',
      password: 'password123',
      city: 'Gdańsk',
    );
    await provider.verifyEmail(email: 'marek@czytella.pl', code: '123456');

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: provider,
        child: MaterialApp(
          home: ChatDetailScreen(conversation: conv),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Zaloguj się, aby pisać wiadomości i umawiać wymiany.'), findsNothing);
    expect(find.byType(TextField), findsOneWidget);

    provider.sendMessage(conv.id, 'Cześć! Chętnie wymienię tę książkę.');
    final updatedConv = provider.conversations.firstWhere((c) => c.id == conv.id);
    expect(updatedConv.messages.length, initialMessageCount + 1);
    expect(updatedConv.messages.last.text, 'Cześć! Chętnie wymienię tę książkę.');
    expect(updatedConv.messages.last.senderName, 'Marek Czytający');
  });

  test('Updating nickname syncs all user listings sellerName and preserves shelf ownership', () async {
    final provider = CzytellaProvider();
    await Future.delayed(const Duration(milliseconds: 50));

    // 1. Register user with nickname "Grun"
    await provider.register(
      name: 'Grun',
      email: 'grun@czytella.pl',
      password: 'password123',
      city: 'Warszawa',
    );
    await provider.verifyEmail(email: 'grun@czytella.pl', code: '123456');
    expect(provider.currentUser?.name, 'Grun');

    // 2. User creates a listing
    final book = Book(
      id: 'book_test_1',
      isbn: '9788300000001',
      title: 'Solaris',
      author: 'Stanisław Lem',
      condition: BookCondition.veryGood,
    );

    provider.createDirectListing(
      book: book,
      type: ListingType.both,
      price: 25.0,
      city: 'Warszawa',
    );

    expect(provider.allListings.length, greaterThanOrEqualTo(1));
    final listing = provider.allListings.firstWhere((l) => l.book.title == 'Solaris');
    expect(listing.sellerName, 'Grun');
    expect(listing.isUserListing, isTrue);

    // Verify it is on user's shelf
    expect(provider.userBooks.any((ub) => ub.book.title == 'Solaris'), isTrue);

    // 3. User updates nickname from "Grun" to "Stanisław G."
    await provider.updateProfile(
      name: 'Stanisław G.',
      city: 'Kraków',
    );

    // Verify currentUser is updated
    expect(provider.currentUser?.name, 'Stanisław G.');
    expect(provider.currentUser?.city, 'Kraków');

    // Verify listing sellerName changed and isUserListing remains true!
    final updatedListing = provider.allListings.firstWhere((l) => l.book.title == 'Solaris');
    expect(updatedListing.sellerName, 'Stanisław G.');
    expect(updatedListing.city, 'Kraków');
    expect(updatedListing.isUserListing, isTrue);

    // Verify book is still on user shelf
    expect(provider.userBooks.any((ub) => ub.book.title == 'Solaris'), isTrue);
  });

  test('Account aucikkosmonaucik@gmail.com has administrator rights and access to admin features', () async {
    final provider = CzytellaProvider();
    await Future.delayed(const Duration(milliseconds: 50));

    // Regular user is not admin
    await provider.register(
      name: 'Zwykły Czytelnik',
      email: 'czytelnik@czytella.pl',
      password: 'password123',
      city: 'Warszawa',
    );
    await provider.verifyEmail(email: 'czytelnik@czytella.pl', code: '123456');
    expect(provider.isAdmin, isFalse);
    expect(provider.currentUser?.isSuperAdmin, isFalse);

    // Register & verify aucikkosmonaucik@gmail.com, then login
    await provider.register(
      name: 'Admin',
      email: 'aucikkosmonaucik@gmail.com',
      password: 'password123',
      city: 'Warszawa',
    );
    await provider.verifyEmail(
        email: 'aucikkosmonaucik@gmail.com', code: '123456');
    await provider.logout();
    await provider.login(
      email: 'aucikkosmonaucik@gmail.com',
      password: 'password123',
    );
    expect(provider.isAuthenticated, isTrue);
    expect(provider.isAdmin, isTrue);
    expect(provider.currentUser?.isSuperAdmin, isTrue);
    expect(provider.currentUser?.isBlocked, isFalse);
  });

  test('CzytellaProvider changes password and fetches login history', () async {
    final provider = CzytellaProvider();
    await Future.delayed(const Duration(milliseconds: 50));

    await provider.register(
      name: 'Marek',
      email: 'marek@czytella.pl',
      password: 'stare_haslo_1',
      city: 'Gdańsk',
    );
    await provider.verifyEmail(email: 'marek@czytella.pl', code: '123456');
    await provider.logout();

    // Failed login attempt + successful login attempt
    final failed = await provider.login(
      email: 'marek@czytella.pl',
      password: 'zle_haslo',
    );
    expect(failed, isFalse);

    final ok = await provider.login(
      email: 'marek@czytella.pl',
      password: 'stare_haslo_1',
    );
    expect(ok, isTrue);

    // Fetch login history
    final history = await provider.fetchLoginHistory();
    expect(history.length, 2);
    expect(history[0].isSuccess, isTrue);
    expect(history[0].deviceLabel, 'Chrome • Windows');
    expect(history[1].isSuccess, isFalse);

    // Change password fails with wrong current password
    final wrongCurrent = await provider.changePassword(
      currentPassword: 'zle',
      newPassword: 'nowe_haslo_2',
    );
    expect(wrongCurrent, isFalse);
    expect(provider.lastAuthError, contains('Nieprawidłowe obecne hasło'));

    // Change password succeeds with valid current password
    final changed = await provider.changePassword(
      currentPassword: 'stare_haslo_1',
      newPassword: 'nowe_haslo_2',
    );
    expect(changed, isTrue);

    // Logout and verify new password works
    await provider.logout();
    final relogin = await provider.login(
      email: 'marek@czytella.pl',
      password: 'nowe_haslo_2',
    );
    expect(relogin, isTrue);
  });

  testWidgets('UserProfileDialog opens Change Password and Login History dialogs',
      (WidgetTester tester) async {
    final provider = CzytellaProvider();
    await provider.register(
      name: 'Kasia',
      email: 'kasia@czytella.pl',
      password: 'password123',
      city: 'Poznań',
    );
    await provider.verifyEmail(email: 'kasia@czytella.pl', code: '123456');
    await provider.logout();
    await provider.login(
      email: 'kasia@czytella.pl',
      password: 'password123',
    );

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: provider,
        child: const MaterialApp(
          home: Scaffold(
            body: UserProfileDialog(),
          ),
        ),
      ),
    );
    await tester.pump();

    // Open Change Password dialog
    await tester.ensureVisible(find.text('Zmień hasło'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Zmień hasło'));
    await tester.pumpAndSettle();
    expect(find.text('Zmiana hasła'), findsOneWidget);
    expect(find.text('Zapisz nowe hasło'), findsOneWidget);
    await tester.tap(find.text('Anuluj'));
    await tester.pumpAndSettle();

    // Open Login History dialog
    await tester.ensureVisible(find.text('Historia logowania'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Historia logowania'));
    await tester.pumpAndSettle();
    expect(find.text('Udane logowanie'), findsOneWidget);
    expect(find.text('Chrome • Windows'), findsOneWidget);
    expect(find.text('IP: 127.0.0.1'), findsOneWidget);
  });

  testWidgets('2FA setup, login challenge in AuthDialog, and disable flow',
      (WidgetTester tester) async {
    final provider = CzytellaProvider();
    await provider.register(
      name: 'Tomek',
      email: 'tomek@czytella.pl',
      password: 'password123',
      city: 'Kraków',
    );
    await provider.verifyEmail(email: 'tomek@czytella.pl', code: '123456');

    expect(provider.currentUser?.twoFactorEnabled, isFalse);

    // 1. Setup 2FA fails with wrong password
    final badSetup = await provider.setupTwoFactor(password: 'wrong');
    expect(badSetup.success, isFalse);

    // 2. Setup 2FA succeeds with valid password
    final setup = await provider.setupTwoFactor(password: 'password123');
    expect(setup.success, isTrue);
    expect(setup.secret, 'GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ');
    expect(setup.qrCodeDataUrl, startsWith('data:image/png;base64,'));

    // 3. Enable 2FA fails with wrong code, succeeds with valid code
    expect(await provider.enableTwoFactor(code: '000000'), isFalse);
    expect(await provider.enableTwoFactor(code: '654321'), isTrue);
    expect(provider.currentUser?.twoFactorEnabled, isTrue);

    // 4. Logout and test AuthDialog 2FA step
    await provider.logout();
    expect(provider.currentUser, isNull);

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: provider,
        child: const MaterialApp(
          home: Scaffold(
            body: AuthDialog(initialTabIndex: 0),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Adres e-mail'),
      'tomek@czytella.pl',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Hasło'),
      'password123',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Zaloguj się'));
    await tester.pumpAndSettle();

    // Should now show Google Authenticator 2FA step
    expect(find.text('Weryfikacja dwuetapowa (2FA)'), findsOneWidget);
    expect(
      find.widgetWithText(TextFormField, 'Kod z Google Authenticator (6 cyfr)'),
      findsOneWidget,
    );

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Kod z Google Authenticator (6 cyfr)'),
      '654321',
    );
    await tester.tap(
      find.widgetWithText(FilledButton, 'Potwierdź i zaloguj się'),
    );
    await tester.pumpAndSettle();

    expect(provider.currentUser, isNotNull);
    expect(provider.currentUser?.email, 'tomek@czytella.pl');
    expect(provider.currentUser?.twoFactorEnabled, isTrue);

    // 5. Disable 2FA
    expect(
      await provider.disableTwoFactor(password: 'password123', code: '654321'),
      isTrue,
    );
    expect(provider.currentUser?.twoFactorEnabled, isFalse);
  });
}


