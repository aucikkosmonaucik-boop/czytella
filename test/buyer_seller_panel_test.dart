import 'package:flutter_test/flutter_test.dart';
import 'package:czytella/models/order.dart';

void main() {
  group('MarketplaceOrder buyer & seller lifecycle', () {
    test('parses and serializes payment, settlement, label, issue and return fields', () {
      final now = DateTime.utc(2026, 12, 1, 20, 0, 0);
      final order = MarketplaceOrder.fromJson({
        'id': 'ord_test_1',
        'buyerId': 'u_buyer',
        'buyerEmail': 'buyer@example.com',
        'buyerName': 'Jan Kowalski',
        'paymentMethod': 'blik',
        'paymentStatus': 'paid',
        'settlementStatus': 'settled',
        'platformFee': 0.0,
        'sellerPayout': 35.0,
        'deliveryProvider': 'inpost_paczkomat',
        'deliveryProviderName': 'InPost Paczkomat 24/7',
        'deliveryCost': 11.99,
        'deliveryAddress': 'Warszawa',
        'paczkomatCode': 'WAW01M',
        'items': [
          {
            'listingId': 'l_1',
            'title': 'Solaris',
            'author': 'Stanisław Lem',
            'price': 35.0,
            'sellerId': 'u_seller',
            'sellerName': 'Anna Nowak',
            'sellerCity': 'Kraków',
          }
        ],
        'itemsTotal': 35.0,
        'totalAmount': 46.99,
        'status': 'completed',
        'trackingNumber': 'INP-12345678',
        'labelGenerated': true,
        'issueStatus': 'resolved',
        'issueReason': 'Opóźnienie kuriera',
        'returnStatus': 'approved',
        'returnType': 'complaint',
        'returnReason': 'Uszkodzona okładka',
        'returnResolutionNote': 'Zaakceptowano reklamację',
        'createdAt': now.toIso8601String(),
        'updatedAt': now.toIso8601String(),
      });

      expect(order.paymentMethodLabel, 'BLIK');
      expect(order.paymentStatusLabel, 'Opłacone');
      expect(order.settlementStatusLabel, 'Rozliczone – gotowe do wypłaty');
      expect(order.statusLabel, 'Odebrane i potwierdzone');
      expect(order.statusStepIndex, 4);
      expect(order.labelGenerated, isTrue);
      expect(order.issueStatusLabel, 'Problem rozwiązany');
      expect(order.returnStatusLabel, 'Reklamacja – zaakceptowano');
      expect(order.sellerPayout, 35.0);

      final roundTrip = MarketplaceOrder.fromJson(order.toJson());
      expect(roundTrip.id, 'ord_test_1');
      expect(roundTrip.paczkomatCode, 'WAW01M');
      expect(roundTrip.returnResolutionNote, 'Zaakceptowano reklamację');
    });

    test('calculates 5% platform commission for https://czytella.pl', () {
      expect(MarketplaceOrder.platformCommissionRate, 0.05);
      expect(MarketplaceOrder.commissionRecipientUrl, 'https://czytella.pl');
      expect(MarketplaceOrder.calculatePlatformFee(35.0), 1.75);
      expect(MarketplaceOrder.calculateSellerPayout(35.0), 33.25);
      expect(MarketplaceOrder.calculatePlatformFee(19.99), 1.0);
      expect(MarketplaceOrder.calculateSellerPayout(19.99), 18.99);
      expect(MarketplaceOrder.calculatePlatformFee(0.0), 0.0);
      expect(MarketplaceOrder.calculateSellerPayout(0.0), 0.0);
    });
  });
}
