import 'book.dart';

enum ListingType {
  exchange,
  sale,
  both,
}

extension ListingTypeExtension on ListingType {
  String get label {
    switch (this) {
      case ListingType.exchange:
        return 'Tylko wymiana';
      case ListingType.sale:
        return 'Tylko sprzedaż';
      case ListingType.both:
        return 'Wymiana lub sprzedaż';
    }
  }

  String get shortBadge {
    switch (this) {
      case ListingType.exchange:
        return 'Wymiana';
      case ListingType.sale:
        return 'Sprzedaż';
      case ListingType.both:
        return 'Wymiana / Sprzedaż';
    }
  }

  static ListingType fromString(String? value) {
    switch (value) {
      case 'exchange':
      case 'Tylko wymiana':
      case 'Wymiana':
        return ListingType.exchange;
      case 'sale':
      case 'Tylko sprzedaż':
      case 'Sprzedaż':
        return ListingType.sale;
      case 'both':
      case 'Wymiana lub sprzedaż':
      case 'Wymiana / Sprzedaż':
      default:
        return ListingType.both;
    }
  }
}

class Listing {
  final String id;
  final Book book;
  final String sellerId;
  final String sellerName;
  final String? sellerAvatarUrl;
  final double sellerRating;
  final int completedExchangesCount;
  final String city;
  final String? district;
  final double latitude;
  final double longitude;
  final ListingType type;
  final double? price; // PLN
  final double? originalPrice; // PLN before discount
  final String? exchangePreferences;
  final DateTime createdAt;
  final bool isUserListing;
  final int viewsCount;
  final int favoritesCount;
  final bool isFavorited;

  Listing({
    required this.id,
    required this.book,
    required this.sellerId,
    required this.sellerName,
    this.sellerAvatarUrl,
    this.sellerRating = 4.9,
    this.completedExchangesCount = 8,
    required this.city,
    this.district,
    required this.latitude,
    required this.longitude,
    this.type = ListingType.both,
    this.price,
    this.originalPrice,
    this.exchangePreferences,
    DateTime? createdAt,
    this.isUserListing = false,
    this.viewsCount = 0,
    this.favoritesCount = 0,
    this.isFavorited = false,
  }) : createdAt = createdAt ?? DateTime.now();

  bool get hasDiscount =>
      originalPrice != null &&
      price != null &&
      originalPrice! > price! &&
      originalPrice! > 0;

  int get discountPercent => hasDiscount
      ? (((originalPrice! - price!) / originalPrice!) * 100)
          .round()
          .clamp(1, 99)
      : 0;

  Listing copyWith({
    String? id,
    Book? book,
    String? sellerId,
    String? sellerName,
    String? sellerAvatarUrl,
    double? sellerRating,
    int? completedExchangesCount,
    String? city,
    String? district,
    double? latitude,
    double? longitude,
    ListingType? type,
    double? price,
    bool clearPrice = false,
    double? originalPrice,
    bool clearOriginalPrice = false,
    String? exchangePreferences,
    DateTime? createdAt,
    bool? isUserListing,
    int? viewsCount,
    int? favoritesCount,
    bool? isFavorited,
  }) {
    return Listing(
      id: id ?? this.id,
      book: book ?? this.book,
      sellerId: sellerId ?? this.sellerId,
      sellerName: sellerName ?? this.sellerName,
      sellerAvatarUrl: sellerAvatarUrl ?? this.sellerAvatarUrl,
      sellerRating: sellerRating ?? this.sellerRating,
      completedExchangesCount:
          completedExchangesCount ?? this.completedExchangesCount,
      city: city ?? this.city,
      district: district ?? this.district,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      type: type ?? this.type,
      price: clearPrice ? null : (price ?? this.price),
      originalPrice:
          clearOriginalPrice ? null : (originalPrice ?? this.originalPrice),
      exchangePreferences: exchangePreferences ?? this.exchangePreferences,
      createdAt: createdAt ?? this.createdAt,
      isUserListing: isUserListing ?? this.isUserListing,
      viewsCount: viewsCount ?? this.viewsCount,
      favoritesCount: favoritesCount ?? this.favoritesCount,
      isFavorited: isFavorited ?? this.isFavorited,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'book': book.toJson(),
      'sellerId': sellerId,
      'sellerName': sellerName,
      'sellerAvatarUrl': sellerAvatarUrl,
      'sellerRating': sellerRating,
      'completedExchangesCount': completedExchangesCount,
      'city': city,
      'district': district,
      'latitude': latitude,
      'longitude': longitude,
      'type': type.name,
      'price': price,
      'originalPrice': originalPrice,
      'exchangePreferences': exchangePreferences,
      'createdAt': createdAt.toIso8601String(),
      'isUserListing': false,
      'viewsCount': viewsCount,
      'favoritesCount': favoritesCount,
      'isFavorited': isFavorited,
    };
  }

  factory Listing.fromJson(Map<String, dynamic> json) {
    return Listing(
      id: json['id'] ?? '',
      book: Book.fromJson(json['book'] ?? {}),
      sellerId: json['sellerId'] ?? '',
      sellerName: json['sellerName'] ?? 'Anonimowy Czytelnik',
      sellerAvatarUrl: json['sellerAvatarUrl'] as String?,
      sellerRating: (json['sellerRating'] as num?)?.toDouble() ?? 4.8,
      completedExchangesCount: json['completedExchangesCount'] ?? 0,
      city: json['city'] ?? 'Warszawa',
      district: json['district'],
      latitude: (json['latitude'] as num?)?.toDouble() ?? 52.2297,
      longitude: (json['longitude'] as num?)?.toDouble() ?? 21.0122,
      type: ListingTypeExtension.fromString(json['type']),
      price: (json['price'] as num?)?.toDouble(),
      originalPrice: (json['originalPrice'] as num?)?.toDouble(),
      exchangePreferences: json['exchangePreferences'],
      createdAt: json['createdAt'] != null
          ? DateTime.parse(json['createdAt'])
          : DateTime.now(),
      isUserListing: false,
      viewsCount: (json['viewsCount'] as num?)?.toInt() ?? 0,
      favoritesCount: (json['favoritesCount'] as num?)?.toInt() ?? 0,
      isFavorited: json['isFavorited'] == true,
    );
  }
}
