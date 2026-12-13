import 'book.dart';

enum ListingType {
  exchange,
  sale,
  both,
  auction,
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
      case ListingType.auction:
        return 'Aukcja książkowa';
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
      case ListingType.auction:
        return 'Aukcja';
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
      case 'auction':
      case 'Aukcja':
      case 'Aukcja książkowa':
        return ListingType.auction;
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
  final int quantity;

  // Auction fields
  final double? startingPrice;
  final double? currentBid;
  final double minBidIncrement;
  final double? buyNowPrice;
  final DateTime? auctionEndsAt;
  final String? highestBidderId;
  final String? highestBidderName;
  final int bidsCount;
  final String? rarityNote;
  final String? auctionStatus;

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
    this.quantity = 1,
    this.startingPrice,
    this.currentBid,
    this.minBidIncrement = 5.0,
    this.buyNowPrice,
    this.auctionEndsAt,
    this.highestBidderId,
    this.highestBidderName,
    this.bidsCount = 0,
    this.rarityNote,
    this.auctionStatus,
  }) : createdAt = createdAt ?? DateTime.now();

  bool get isAuction => type == ListingType.auction;

  bool get isAuctionEnded {
    if (!isAuction) return false;
    if (auctionStatus == 'ended' || auctionStatus == 'sold') return true;
    if (auctionEndsAt == null) return false;
    return !DateTime.now().isBefore(auctionEndsAt!);
  }

  bool get isAuctionActive => isAuction && !isAuctionEnded;

  double get effectiveCurrentPrice =>
      currentBid ?? startingPrice ?? price ?? 0.0;

  double get minimumNextBid {
    if (currentBid != null) {
      return double.parse(
          (currentBid! + (minBidIncrement > 0 ? minBidIncrement : 5.0))
              .toStringAsFixed(2));
    }
    return startingPrice ?? price ?? 1.0;
  }

  Duration? get auctionTimeRemaining {
    if (!isAuction || auctionEndsAt == null) return null;
    final diff = auctionEndsAt!.difference(DateTime.now());
    return diff.isNegative ? Duration.zero : diff;
  }

  bool get hasDiscount =>
      !isAuction &&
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
    bool clearExchangePreferences = false,
    DateTime? createdAt,
    bool? isUserListing,
    int? viewsCount,
    int? favoritesCount,
    bool? isFavorited,
    int? quantity,
    double? startingPrice,
    double? currentBid,
    double? minBidIncrement,
    double? buyNowPrice,
    bool clearBuyNowPrice = false,
    DateTime? auctionEndsAt,
    String? highestBidderId,
    String? highestBidderName,
    int? bidsCount,
    String? rarityNote,
    String? auctionStatus,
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
      exchangePreferences: clearExchangePreferences
          ? null
          : (exchangePreferences ?? this.exchangePreferences),
      createdAt: createdAt ?? this.createdAt,
      isUserListing: isUserListing ?? this.isUserListing,
      viewsCount: viewsCount ?? this.viewsCount,
      favoritesCount: favoritesCount ?? this.favoritesCount,
      isFavorited: isFavorited ?? this.isFavorited,
      quantity: quantity ?? this.quantity,
      startingPrice: startingPrice ?? this.startingPrice,
      currentBid: currentBid ?? this.currentBid,
      minBidIncrement: minBidIncrement ?? this.minBidIncrement,
      buyNowPrice:
          clearBuyNowPrice ? null : (buyNowPrice ?? this.buyNowPrice),
      auctionEndsAt: auctionEndsAt ?? this.auctionEndsAt,
      highestBidderId: highestBidderId ?? this.highestBidderId,
      highestBidderName: highestBidderName ?? this.highestBidderName,
      bidsCount: bidsCount ?? this.bidsCount,
      rarityNote: rarityNote ?? this.rarityNote,
      auctionStatus: auctionStatus ?? this.auctionStatus,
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
      'quantity': quantity,
      if (startingPrice != null) 'startingPrice': startingPrice,
      if (currentBid != null) 'currentBid': currentBid,
      if (isAuction) 'minBidIncrement': minBidIncrement,
      if (buyNowPrice != null) 'buyNowPrice': buyNowPrice,
      if (auctionEndsAt != null)
        'auctionEndsAt': auctionEndsAt!.toIso8601String(),
      if (highestBidderId != null) 'highestBidderId': highestBidderId,
      if (highestBidderName != null) 'highestBidderName': highestBidderName,
      if (isAuction) 'bidsCount': bidsCount,
      if (rarityNote != null) 'rarityNote': rarityNote,
      if (auctionStatus != null) 'auctionStatus': auctionStatus,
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
      quantity: ((json['quantity'] as num?)?.toInt() ?? 1).clamp(1, 9999),
      startingPrice: (json['startingPrice'] as num?)?.toDouble(),
      currentBid: (json['currentBid'] as num?)?.toDouble(),
      minBidIncrement: (json['minBidIncrement'] as num?)?.toDouble() ?? 5.0,
      buyNowPrice: (json['buyNowPrice'] as num?)?.toDouble(),
      auctionEndsAt: json['auctionEndsAt'] != null
          ? DateTime.tryParse(json['auctionEndsAt'].toString())
          : null,
      highestBidderId: json['highestBidderId'] as String?,
      highestBidderName: json['highestBidderName'] as String?,
      bidsCount: (json['bidsCount'] as num?)?.toInt() ?? 0,
      rarityNote: json['rarityNote'] as String?,
      auctionStatus: json['auctionStatus'] as String?,
    );
  }
}
