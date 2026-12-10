import 'dart:convert';

import 'package:czytella/models/app_notification.dart';
import 'package:czytella/models/book.dart';
import 'package:czytella/models/followed_seller.dart';
import 'package:czytella/models/listing.dart';
import 'package:czytella/models/user_profile.dart';
import 'package:czytella/providers/czytella_provider.dart';
import 'package:czytella/views/listings_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Listing _makeListing(String id, String title, {String sellerId = 'seller_1'}) {
  return Listing(
    id: id,
    book: Book(
      id: 'book_$id',
      title: title,
      author: 'Stanisław Lem',
      isbn: '9788308060000',
    ),
    sellerId: sellerId,
    sellerName: 'Jan Sprzedawca',
    city: 'Warszawa',
    latitude: 52.2297,
    longitude: 21.0122,
    type: ListingType.sale,
    price: 29.0,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('FollowedSeller & AppNotification models', () {
    test('FollowedSeller round-trip serialization', () {
      final now = DateTime.utc(2026, 12, 10, 14, 0, 0);
      final seller = FollowedSeller(
        sellerId: 'seller_42',
        sellerName: 'Katarzyna',
        followedAt: now,
      );
      final decoded = FollowedSeller.fromJson(seller.toJson());
      expect(decoded.sellerId, 'seller_42');
      expect(decoded.sellerName, 'Katarzyna');
      expect(decoded.followedAt.toUtc(), now);
    });

    test('AppNotification parses listingId and new_listing type', () {
      final notif = AppNotification.fromJson({
        'id': 'notif_1',
        'targetEmail': 'reader@example.com',
        'title': 'Nowa oferta od Anna',
        'message': 'Anna dodała nową książkę: „Solaris” (25 zł).',
        'type': 'new_listing',
        'listingId': 'listing_99',
        'createdAt': '2026-12-10T12:00:00Z',
        'isRead': false,
      });

      expect(notif.type, 'new_listing');
      expect(notif.listingId, 'listing_99');
      expect(notif.isRead, isFalse);
    });
  });

  group('CzytellaProvider viewing history', () {
    test('records, deduplicates/reorders, removes, and clears recently viewed',
        () async {
      final initialListings = [
        _makeListing('l_1', 'Solaris'),
        _makeListing('l_2', 'Diuna'),
        _makeListing('l_3', 'Wiedźmin'),
      ];
      SharedPreferences.setMockInitialValues({
        'czytella_listings_v2':
            json.encode(initialListings.map((l) => l.toJson()).toList()),
      });
      final provider = CzytellaProvider(autoSync: false);
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(provider.allListings.length, 3);
      final first = provider.allListings[0];
      final second = provider.allListings[1];

      await provider.recordListingView(first.id);
      await provider.recordListingView(second.id);

      expect(provider.recentlyViewedListings.map((l) => l.id).toList(),
          [second.id, first.id]);

      // Viewing first again moves it to the front
      await provider.recordListingView(first.id);
      expect(provider.recentlyViewedListings.map((l) => l.id).toList(),
          [first.id, second.id]);

      // Unknown id is ignored
      await provider.recordListingView('non_existent_id');
      expect(provider.recentlyViewedListings.length, 2);

      // Remove one
      provider.removeFromRecentlyViewed(first.id);
      expect(provider.recentlyViewedListings.map((l) => l.id).toList(),
          [second.id]);

      // Clear all
      provider.clearRecentlyViewed();
      expect(provider.recentlyViewedListings, isEmpty);
    });
  });

  group('CzytellaProvider seller following', () {
    test('requires authentication and toggles follow state', () async {
      SharedPreferences.setMockInitialValues({});
      final guestProvider = CzytellaProvider(autoSync: false);
      await Future<void>.delayed(const Duration(milliseconds: 50));

      final guestAttempt = await guestProvider.toggleFollowSeller(
        sellerId: 'seller_1',
        sellerName: 'Marek',
      );
      expect(guestAttempt, isFalse);
      expect(guestProvider.followedSellers, isEmpty);

      final user = UserProfile(
        id: 'user_1',
        name: 'Ola',
        email: 'ola@example.com',
        city: 'Warszawa',
        isVerified: true,
        createdAt: DateTime.utc(2026, 12, 1),
      );
      SharedPreferences.setMockInitialValues({
        'czytella_is_logged_in': true,
        'czytella_user_profile': json.encode(user.toJson()),
      });

      final authProvider = CzytellaProvider(autoSync: false);
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(authProvider.isAuthenticated, isTrue);

      // Cannot follow own account
      final selfAttempt = await authProvider.toggleFollowSeller(
        sellerId: 'user_1',
        sellerName: 'Ola',
      );
      expect(selfAttempt, isFalse);

      // Follow another seller
      final followOk = await authProvider.toggleFollowSeller(
        sellerId: 'seller_2',
        sellerName: 'Krzysztof',
      );
      expect(followOk, isTrue);
      expect(authProvider.isFollowingSeller('seller_2'), isTrue);
      expect(authProvider.followedSellers.length, 1);

      // Unfollow
      final unfollowOk = await authProvider.toggleFollowSeller(
        sellerId: 'seller_2',
        sellerName: 'Krzysztof',
      );
      expect(unfollowOk, isTrue);
      expect(authProvider.isFollowingSeller('seller_2'), isFalse);
      expect(authProvider.followedSellers, isEmpty);
    });
  });

  group('ListingsView viewing history widget', () {
    testWidgets('shows Ostatnio oglądane strip and clears on tap',
        (tester) async {
      tester.view.physicalSize = const Size(1600, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final initialListings = [
        _makeListing('l_10', 'Lalka'),
      ];
      SharedPreferences.setMockInitialValues({
        'czytella_listings_v2':
            json.encode(initialListings.map((l) => l.toJson()).toList()),
      });
      final provider = CzytellaProvider(autoSync: false);
      await tester.pump(const Duration(milliseconds: 50));

      await provider.recordListingView('l_10');

      await tester.pumpWidget(
        ChangeNotifierProvider<CzytellaProvider>.value(
          value: provider,
          child: const MaterialApp(
            home: ListingsView(),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Ostatnio oglądane (1)'), findsOneWidget);
      expect(find.text('Wyczyść'), findsOneWidget);

      await tester.tap(find.text('Wyczyść'));
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Ostatnio oglądane (1)'), findsNothing);
      expect(provider.recentlyViewedListings, isEmpty);
    });
  });
}
