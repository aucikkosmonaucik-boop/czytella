import 'package:flutter_test/flutter_test.dart';
import 'package:czytella/models/book.dart';
import 'package:czytella/models/listing.dart';
import 'package:czytella/models/user_book.dart';

void main() {
  group('Discount price calculations & serialization', () {
    final sampleBook = Book(
      id: 'b_1',
      title: 'Solaris',
      author: 'Stanisław Lem',
      isbn: '9788308049990',
      condition: BookCondition.good,
    );

    test('Listing calculates hasDiscount and discountPercent accurately', () {
      final discounted = Listing(
        id: 'l_1',
        book: sampleBook,
        sellerId: 'u_1',
        sellerName: 'Anna',
        city: 'Warszawa',
        latitude: 52.2297,
        longitude: 21.0122,
        type: ListingType.sale,
        price: 30,
        originalPrice: 40,
      );

      expect(discounted.hasDiscount, isTrue);
      expect(discounted.discountPercent, 25);

      final roundTrip = Listing.fromJson(discounted.toJson());
      expect(roundTrip.price, 30);
      expect(roundTrip.originalPrice, 40);
      expect(roundTrip.hasDiscount, isTrue);
      expect(roundTrip.discountPercent, 25);

      final cleared = discounted.copyWith(clearOriginalPrice: true);
      expect(cleared.originalPrice, isNull);
      expect(cleared.hasDiscount, isFalse);
      expect(cleared.discountPercent, 0);
    });

    test('Listing hasDiscount is false when originalPrice <= price', () {
      final notDiscounted = Listing(
        id: 'l_2',
        book: sampleBook,
        sellerId: 'u_1',
        sellerName: 'Anna',
        city: 'Warszawa',
        latitude: 52.2297,
        longitude: 21.0122,
        type: ListingType.both,
        price: 40,
        originalPrice: 40,
      );

      expect(notDiscounted.hasDiscount, isFalse);
      expect(notDiscounted.discountPercent, 0);
    });

    test('UserBook calculates hasDiscount and discountPercent accurately', () {
      final ub = UserBook(
        id: 'ub_1',
        book: sampleBook,
        type: UserBookType.forSale,
        price: 15,
        originalPrice: 30,
      );

      expect(ub.hasDiscount, isTrue);
      expect(ub.discountPercent, 50);

      final roundTrip = UserBook.fromJson(ub.toJson());
      expect(roundTrip.price, 15);
      expect(roundTrip.originalPrice, 30);
      expect(roundTrip.hasDiscount, isTrue);
      expect(roundTrip.discountPercent, 50);

      final cleared = ub.copyWith(clearOriginalPrice: true);
      expect(cleared.originalPrice, isNull);
      expect(cleared.hasDiscount, isFalse);
    });
  });
}
