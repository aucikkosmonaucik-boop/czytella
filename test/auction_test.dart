import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:czytella/models/auction_bid.dart';
import 'package:czytella/models/book.dart';
import 'package:czytella/models/listing.dart';
import 'package:czytella/models/order.dart';
import 'package:czytella/providers/czytella_provider.dart';
import 'package:czytella/widgets/auction_bidding_panel.dart';

void main() {
  group('Auction models', () {
    test('Listing auction serialization and price helpers', () {
      final endsAt = DateTime.now().add(const Duration(days: 3));
      final listing = Listing(
        id: 'auc_1',
        book: Book(
          id: 'b1',
          isbn: '9788300000001',
          title: 'Lalka (I wydanie)',
          author: 'Bolesław Prus',
          condition: BookCondition.good,
        ),
        sellerId: 'seller_1',
        sellerName: 'Antykwariat Krakowski',
        city: 'Kraków',
        latitude: 50.0647,
        longitude: 19.9450,
        type: ListingType.auction,
        price: 250.0,
        startingPrice: 200.0,
        currentBid: 250.0,
        minBidIncrement: 10.0,
        buyNowPrice: 500.0,
        auctionEndsAt: endsAt,
        highestBidderId: 'buyer_1',
        highestBidderName: 'Anna K.',
        bidsCount: 3,
        rarityNote: 'Pierwsze wydanie, oprawa z epoki',
        auctionStatus: 'active',
      );

      expect(listing.isAuction, isTrue);
      expect(listing.isAuctionActive, isTrue);
      expect(listing.isAuctionEnded, isFalse);
      expect(listing.effectiveCurrentPrice, 250.0);
      expect(listing.minimumNextBid, 260.0);

      final roundTrip = Listing.fromJson(listing.toJson());
      expect(roundTrip.type, ListingType.auction);
      expect(roundTrip.startingPrice, 200.0);
      expect(roundTrip.currentBid, 250.0);
      expect(roundTrip.minBidIncrement, 10.0);
      expect(roundTrip.buyNowPrice, 500.0);
      expect(roundTrip.bidsCount, 3);
      expect(roundTrip.rarityNote, 'Pierwsze wydanie, oprawa z epoki');
    });

    test('AuctionBid fromJson and toJson round-trip', () {
      final bid = AuctionBid.fromJson({
        'id': 'bid_1',
        'listingId': 'auc_1',
        'bidderId': 'u_2',
        'bidderName': 'Marek',
        'amount': 310.5,
        'createdAt': '2026-12-12T10:00:00.000Z',
      });
      expect(bid.amount, 310.5);
      expect(bid.bidderName, 'Marek');
      expect(bid.toJson()['listingId'], 'auc_1');
    });

    test('CartItem.fromListing uses buyNowPrice for active auction', () {
      final activeAuction = Listing(
        id: 'auc_2',
        book: Book(
          id: 'b2',
          isbn: '9788300000002',
          title: 'Solaris (autograf)',
          author: 'Stanisław Lem',
          condition: BookCondition.veryGood,
        ),
        sellerId: 'seller_1',
        sellerName: 'Jan',
        city: 'Warszawa',
        latitude: 52.2297,
        longitude: 21.0122,
        type: ListingType.auction,
        price: 150.0,
        startingPrice: 120.0,
        currentBid: 150.0,
        buyNowPrice: 400.0,
        auctionEndsAt: DateTime.now().add(const Duration(days: 2)),
      );

      final cartItem = CartItem.fromListing(activeAuction);
      expect(cartItem.price, 400.0);
    });
  });

  group('AuctionBiddingPanel widget', () {
    testWidgets('renders auction details, rarity note, and quick bid chips',
        (tester) async {
      final listing = Listing(
        id: 'auc_widget_1',
        book: Book(
          id: 'b3',
          isbn: '9788300000003',
          title: 'Pan Tadeusz',
          author: 'Adam Mickiewicz',
          condition: BookCondition.good,
        ),
        sellerId: 'seller_1',
        sellerName: 'Antykwariat',
        city: 'Poznań',
        latitude: 52.4064,
        longitude: 16.9252,
        type: ListingType.auction,
        price: 180.0,
        startingPrice: 180.0,
        minBidIncrement: 10.0,
        buyNowPrice: 350.0,
        auctionEndsAt: DateTime.now().add(const Duration(hours: 12)),
        bidsCount: 0,
        rarityNote: 'Wydanie ilustrowane z 1925 r.',
      );

      await tester.pumpWidget(
        ChangeNotifierProvider(
          create: (_) => CzytellaProvider(),
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: AuctionBiddingPanel(
                  listing: listing,
                  isOwner: false,
                  onListingUpdated: (_) {},
                ),
              ),
            ),
          ),
        ),
      );

      expect(find.text('AUKCJA KSIĄŻKOWA'), findsOneWidget);
      expect(find.text('Wydanie ilustrowane z 1925 r.'), findsOneWidget);
      expect(find.text('180.00 zł'), findsOneWidget);
      expect(find.text('180 zł'), findsOneWidget);
      expect(find.text('190 zł'), findsOneWidget);
      expect(find.text('200 zł'), findsOneWidget);
      expect(find.text('Licytuj'), findsOneWidget);
      expect(
        find.text('Kup teraz bez licytacji za 350.00 zł'),
        findsOneWidget,
      );
    });
  });
}
