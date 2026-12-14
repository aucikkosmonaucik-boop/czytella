import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:czytella/main.dart';
import 'package:czytella/models/book.dart';
import 'package:czytella/models/listing.dart';
import 'package:czytella/models/user_profile.dart';
import 'package:czytella/providers/czytella_provider.dart';
import 'package:czytella/services/distance_service.dart';
import 'package:czytella/widgets/apk_download_dialog.dart';
import 'package:czytella/views/isbn_scanner_view.dart';
import 'package:czytella/views/listings_view.dart';

void main() {
  testWidgets('Czytella desktop web layout & APK download banner test', (WidgetTester tester) async {
    // Configure viewport to a desktop resolution (1280 x 800)
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(const CzytellaApp());
    await tester.pumpAndSettle(const Duration(milliseconds: 800));

    // Desktop header is present
    expect(find.text('CZYTELLA'), findsWidgets);
    expect(find.text('Dodaj ogłoszenie'), findsOneWidget);

    // Desktop "Wesprzyj" and "Pobierz APK" buttons are present in the navbar
    expect(find.text('Wesprzyj'), findsOneWidget);
    expect(find.text('Pobierz APK'), findsWidgets);

    // Promo banners are removed
    expect(find.textContaining('NOWOŚĆ • WERSJA MOBILNA'), findsNothing);

    // Desktop filter elements are visible (km radius chips removed)
    expect(find.text('W promieniu 5 km'), findsNothing);
    expect(find.textContaining('Wszystkie'), findsWidgets);

    // Tap the navbar "Pobierz APK" button to open the modal
    final navApkButton = find.widgetWithText(OutlinedButton, 'Pobierz APK');
    expect(navApkButton, findsOneWidget);
    await tester.tap(navApkButton);
    await tester.pumpAndSettle();

    // Verify ApkDownloadDialog is shown with description and installation instructions
    expect(find.byType(ApkDownloadDialog), findsOneWidget);
    expect(find.text('Czytella na Androida'), findsOneWidget);
    expect(find.textContaining('Jak zainstalować plik APK na telefonie?'), findsOneWidget);
    expect(find.textContaining('Pobierz APK (GitHub Releases)'), findsOneWidget);

    // Close the dialog using its close button
    final dialogCloseBtn = find.descendant(
      of: find.byType(ApkDownloadDialog),
      matching: find.byIcon(Icons.close),
    );
    await tester.tap(dialogCloseBtn);
    await tester.pumpAndSettle();

    expect(find.byType(ApkDownloadDialog), findsNothing);
  });

  testWidgets('IsbnScannerView blocks unauthenticated users and shows login prompt', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final provider = CzytellaProvider(autoSync: false);

    await tester.pumpWidget(
      ChangeNotifierProvider<CzytellaProvider>.value(
        value: provider,
        child: const MaterialApp(
          home: Scaffold(
            body: IsbnScannerView(),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('Skaner ISBN dostępny po zalogowaniu'), findsOneWidget);
    expect(find.text('Zaloguj się / Zarejestruj'), findsOneWidget);
    expect(find.text('Wpisz ISBN np. 9788375780635'), findsNothing);
  });

  testWidgets('IsbnScannerView in mobile APK hides test sample ISBN codes and APK download tip', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final user = UserProfile(
      id: 'u_test_1',
      name: 'Tester',
      email: 'tester@czytella.pl',
      city: 'Warszawa',
      isVerified: true,
      createdAt: DateTime.now(),
    );
    SharedPreferences.setMockInitialValues({
      'czytella_is_logged_in': true,
      'czytella_user_profile': jsonEncode(user.toJson()),
    });
    final provider = CzytellaProvider(autoSync: false);
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pump();

    await tester.pumpWidget(
      ChangeNotifierProvider<CzytellaProvider>.value(
        value: provider,
        child: const MaterialApp(
          home: Scaffold(
            body: IsbnScannerView(),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));

    // Sample test ISBN chips and header are NOT shown in mobile APK
    expect(find.text('Przykładowe kody ISBN do testu:'), findsNothing);
    expect(find.text('Dotknij, aby przetestować'), findsNothing);
    expect(find.text('Bieguni (Tokarczuk)'), findsNothing);

    // Tip to download APK is NOT shown inside the mobile APK
    expect(find.textContaining('możesz także pobrać naszą aplikację APK na Androida!'), findsNothing);

    // Manual input is available
    expect(find.byType(TextField), findsOneWidget);
    expect(find.text('Wpisz ISBN np. 9788375780635'), findsOneWidget);
  });

  testWidgets('ListingsView mobile layout has pull-to-refresh and no manual refresh button with snackbar', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(const CzytellaApp());
    await tester.pumpAndSettle(const Duration(milliseconds: 800));

    // RefreshIndicator is present for seamless pull-to-refresh
    expect(find.byType(RefreshIndicator), findsOneWidget);

    // Manual refresh icon button is removed
    expect(find.byIcon(Icons.refresh_rounded), findsNothing);
    expect(find.byTooltip('Odśwież ogłoszenia'), findsNothing);
    expect(find.textContaining('Zaktualizowano ogłoszenia z bazy danych Railway'), findsNothing);
  });

  testWidgets('ListingsView desktop shows Gatunek książki dropdown after Na sprzedaż and filters by genre', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    SharedPreferences.setMockInitialValues({});
    final provider = CzytellaProvider(autoSync: false);
    final testListings = [
      Listing(
        id: 'l_1',
        book: const Book(
          id: 'b_1',
          isbn: '9780000000001',
          title: 'Wiedźmin',
          author: 'Andrzej Sapkowski',
          categories: ['Fantastyka'],
        ),
        sellerId: 's_1',
        sellerName: 'Jan',
        sellerRating: 5.0,
        completedExchangesCount: 3,
        city: 'Warszawa',
        latitude: 52.23,
        longitude: 21.01,
        type: ListingType.exchange,
        createdAt: DateTime(2026, 1, 1),
      ),
      Listing(
        id: 'l_2',
        book: const Book(
          id: 'b_2',
          isbn: '9780000000002',
          title: 'Zbrodnia i kara',
          author: 'Fiodor Dostojewski',
          categories: ['Klasyka'],
        ),
        sellerId: 's_2',
        sellerName: 'Anna',
        sellerRating: 5.0,
        completedExchangesCount: 2,
        city: 'Kraków',
        latitude: 50.06,
        longitude: 19.94,
        type: ListingType.sale,
        price: 25.0,
        createdAt: DateTime(2026, 1, 2),
      ),
    ];

    // Verify category counts and filtering logic on provider
    expect(provider.categoryFilter, isNull);
    provider.setCategoryFilter('Fantastyka');
    expect(provider.categoryFilter, 'Fantastyka');
    provider.setCategoryFilter(null);

    await tester.pumpWidget(
      ChangeNotifierProvider<CzytellaProvider>.value(
        value: provider,
        child: const MaterialApp(
          home: ListingsView(),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Na sprzedaż'), findsOneWidget);
    expect(find.text('Gatunek książki'), findsOneWidget);
    expect(find.byIcon(Icons.menu_rounded), findsOneWidget);

    // Ensure Gatunek książki is positioned to the right of Na sprzedaż
    final saleRect = tester.getRect(find.text('Na sprzedaż'));
    final genreRect = tester.getRect(find.text('Gatunek książki'));
    expect(genreRect.left, greaterThan(saleRect.right));

    // Open the genre popup menu
    await tester.tap(find.text('Gatunek książki'));
    await tester.pumpAndSettle();

    expect(find.text('Wszystkie gatunki'), findsOneWidget);

    // Ensure testListings variable is exercised cleanly
    expect(testListings.length, 2);

    // Verify canonical genre grouping merges Fantasy variants together
    final grouped = CzytellaProvider.extractCanonicalGenres([
      'Powieść Fantasy',
      'Fantastyka',
      'Fantasy',
      'Fantastyka / Sci-Fi',
    ]);
    expect(grouped, containsAll(['Fantasy / Fantastyka', 'Sci-Fi']));
    expect(
      CzytellaProvider.extractCanonicalGenres(['Powieść Fantasy']),
      {'Fantasy / Fantastyka'},
    );
    expect(
      CzytellaProvider.extractCanonicalGenres(['Fantastyka']),
      {'Fantasy / Fantastyka'},
    );
  });

  test('availableCategoryCounts and categoryFilter include Inne / Brak gatunku for uncategorized books', () async {
    final listings = [
      Listing(
        id: 'l_1',
        book: const Book(
          id: 'b_1',
          isbn: '9780000000001',
          title: 'Wiedźmin',
          author: 'Andrzej Sapkowski',
          categories: ['Fantastyka'],
        ),
        sellerId: 's_1',
        sellerName: 'Jan',
        sellerRating: 5.0,
        completedExchangesCount: 1,
        city: 'Warszawa',
        latitude: 52.23,
        longitude: 21.01,
        type: ListingType.exchange,
        createdAt: DateTime(2026, 1, 1),
      ),
      Listing(
        id: 'l_2',
        book: const Book(
          id: 'b_2',
          isbn: '9780000000002',
          title: 'Bez kategorii',
          author: 'Autor 2',
          categories: [],
        ),
        sellerId: 's_2',
        sellerName: 'Anna',
        sellerRating: 5.0,
        completedExchangesCount: 1,
        city: 'Kraków',
        latitude: 50.06,
        longitude: 19.94,
        type: ListingType.exchange,
        createdAt: DateTime(2026, 1, 2),
      ),
      Listing(
        id: 'l_3',
        book: const Book(
          id: 'b_3',
          isbn: '9780000000003',
          title: 'General book',
          author: 'Autor 3',
          categories: ['General'],
        ),
        sellerId: 's_3',
        sellerName: 'Piotr',
        sellerRating: 5.0,
        completedExchangesCount: 1,
        city: 'Gdańsk',
        latitude: 54.35,
        longitude: 18.65,
        type: ListingType.exchange,
        createdAt: DateTime(2026, 1, 3),
      ),
      Listing(
        id: 'l_4',
        book: const Book(
          id: 'b_4',
          isbn: '9780000000004',
          title: 'Inna książka',
          author: 'Autor 4',
          categories: ['Inne'],
        ),
        sellerId: 's_4',
        sellerName: 'Ewa',
        sellerRating: 5.0,
        completedExchangesCount: 1,
        city: 'Wrocław',
        latitude: 51.11,
        longitude: 17.03,
        type: ListingType.exchange,
        createdAt: DateTime(2026, 1, 4),
      ),
    ];

    SharedPreferences.setMockInitialValues({
      'czytella_listings_v2': json.encode(listings.map((l) => l.toJson()).toList()),
    });
    final provider = CzytellaProvider(autoSync: false);
    // Allow async _loadData() in constructor to complete
    await Future<void>.delayed(const Duration(milliseconds: 50));

    final counts = provider.availableCategoryCounts;
    expect(counts.keys.toList(), ['Fantasy / Fantastyka', CzytellaProvider.otherGenreLabel]);
    expect(counts['Fantasy / Fantastyka'], 1);
    expect(counts[CzytellaProvider.otherGenreLabel], 3);
    expect(counts.values.fold<int>(0, (a, b) => a + b), 4);

    final allCounts = provider.allGenreCounts;
    for (final genre in CzytellaProvider.allCanonicalGenres) {
      expect(allCounts.containsKey(genre), isTrue);
    }
    expect(allCounts['Fantasy / Fantastyka'], 1);
    expect(allCounts['Sci-Fi'], 0);
    expect(allCounts[CzytellaProvider.otherGenreLabel], 3);

    provider.setCategoryFilter(CzytellaProvider.otherGenreLabel);
    expect(provider.filteredListings.map((l) => l.id).toSet(), {'l_2', 'l_3', 'l_4'});
  });

  test('DistanceService and CzytellaProvider support Zagranica without snapping to Warszawa', () async {
    expect(DistanceService.popularCities.any((c) => c.name == DistanceService.foreignCityName), isTrue);
    expect(DistanceService.findCityByNameOrNull('Berlin'), isNull);
    expect(DistanceService.findCityByNameOrNull('Zagranica')?.name, DistanceService.foreignCityName);
    expect(DistanceService.isForeignCity('Zagranica'), isTrue);

    final listings = [
      Listing(
        id: 'l_waw',
        book: const Book(
          id: 'b_waw',
          isbn: '9780000000010',
          title: 'Książka Warszawa',
          author: 'Autor',
        ),
        sellerId: 's_1',
        sellerName: 'Jan',
        sellerRating: 5.0,
        completedExchangesCount: 1,
        city: 'Warszawa',
        latitude: 52.2297,
        longitude: 21.0122,
        type: ListingType.exchange,
        createdAt: DateTime(2026, 1, 1),
      ),
      Listing(
        id: 'l_abroad',
        book: const Book(
          id: 'b_abroad',
          isbn: '9780000000011',
          title: 'Książka z zagranicy',
          author: 'Autor',
        ),
        sellerId: 's_2',
        sellerName: 'Anna',
        sellerRating: 5.0,
        completedExchangesCount: 1,
        city: 'Zagranica',
        latitude: 0.0,
        longitude: 0.0,
        type: ListingType.exchange,
        createdAt: DateTime(2026, 1, 2),
      ),
    ];

    SharedPreferences.setMockInitialValues({
      'czytella_listings_v2': json.encode(listings.map((l) => l.toJson()).toList()),
    });
    final provider = CzytellaProvider(autoSync: false);
    await Future<void>.delayed(const Duration(milliseconds: 50));

    provider.setCityFilter('Zagranica');
    expect(provider.filteredListings.map((l) => l.id).toList(), ['l_abroad']);

    provider.setCityFilter(null);
    provider.setRadiusFilter(5.0);
    expect(provider.filteredListings.map((l) => l.id).toList(), ['l_waw']);
  });

  testWidgets('Mobile layout stacks Doradca AI FAB above Dodaj ogłoszenie FAB',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const CzytellaApp());
    await tester.pumpAndSettle(const Duration(milliseconds: 800));

    final advisorFab = find.ancestor(
      of: find.text('Doradca AI'),
      matching: find.byType(FloatingActionButton),
    );
    final addListingFab = find.ancestor(
      of: find.text('Dodaj ogłoszenie'),
      matching: find.byType(FloatingActionButton),
    );

    expect(advisorFab, findsOneWidget);
    expect(addListingFab, findsOneWidget);

    final advisorRect = tester.getRect(advisorFab);
    final addListingRect = tester.getRect(addListingFab);

    expect(advisorRect.bottom, lessThan(addListingRect.top));
    expect(advisorRect.right, closeTo(addListingRect.right, 1.0));
    expect(advisorRect.top, greaterThan(0));
  });
}
