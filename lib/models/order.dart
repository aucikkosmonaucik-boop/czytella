import 'listing.dart';

enum DeliveryProviderId {
  inpostPaczkomat,
  inpostKurier,
  orlenPaczka,
  dpd,
  pocztaPolska,
  odbiorOsobisty,
}

class DeliveryProviderOption {
  final DeliveryProviderId id;
  final String apiKey;
  final String name;
  final String subtitle;
  final double cost;
  final bool requiresPaczkomatCode;
  final bool requiresAddress;

  const DeliveryProviderOption({
    required this.id,
    required this.apiKey,
    required this.name,
    required this.subtitle,
    required this.cost,
    this.requiresPaczkomatCode = false,
    this.requiresAddress = true,
  });

  static const List<DeliveryProviderOption> all = [
    DeliveryProviderOption(
      id: DeliveryProviderId.inpostPaczkomat,
      apiKey: 'inpost_paczkomat',
      name: 'InPost Paczkomat 24/7',
      subtitle: 'Odbiór w wybranym Paczkomacie • 1–2 dni robocze',
      cost: 11.99,
      requiresPaczkomatCode: true,
      requiresAddress: false,
    ),
    DeliveryProviderOption(
      id: DeliveryProviderId.inpostKurier,
      apiKey: 'inpost_kurier',
      name: 'InPost Kurier',
      subtitle: 'Dostawa pod drzwi przez kuriera InPost • 1–2 dni',
      cost: 15.99,
      requiresAddress: true,
    ),
    DeliveryProviderOption(
      id: DeliveryProviderId.orlenPaczka,
      apiKey: 'orlen_paczka',
      name: 'Orlen Paczka',
      subtitle: 'Odbiór w automacie lub punkcie Orlen • 2 dni robocze',
      cost: 9.99,
      requiresAddress: true,
    ),
    DeliveryProviderOption(
      id: DeliveryProviderId.dpd,
      apiKey: 'dpd',
      name: 'DPD Kurier / Pickup',
      subtitle: 'Kurier DPD lub punkt odbioru DPD Pickup • 1–2 dni',
      cost: 14.99,
      requiresAddress: true,
    ),
    DeliveryProviderOption(
      id: DeliveryProviderId.pocztaPolska,
      apiKey: 'poczta_polska',
      name: 'Poczta Polska (Pocztex)',
      subtitle: 'Przesyłka rejestrowana Pocztex • 2–3 dni robocze',
      cost: 12.50,
      requiresAddress: true,
    ),
    DeliveryProviderOption(
      id: DeliveryProviderId.odbiorOsobisty,
      apiKey: 'odbior_osobisty',
      name: 'Odbiór osobisty',
      subtitle: 'Bezpośrednio u sprzedającego po ustaleniu na czacie',
      cost: 0.00,
      requiresAddress: false,
    ),
  ];

  static DeliveryProviderOption fromApiKey(String? key) {
    return all.firstWhere(
      (o) => o.apiKey == key,
      orElse: () => all.first,
    );
  }
}

class CartItem {
  final String listingId;
  final String title;
  final String author;
  final String? coverUrl;
  final double price;
  final String sellerId;
  final String sellerName;
  final String sellerCity;
  final DateTime addedAt;

  CartItem({
    required this.listingId,
    required this.title,
    required this.author,
    this.coverUrl,
    required this.price,
    required this.sellerId,
    required this.sellerName,
    required this.sellerCity,
    DateTime? addedAt,
  }) : addedAt = addedAt ?? DateTime.now();

  factory CartItem.fromListing(Listing listing) {
    return CartItem(
      listingId: listing.id,
      title: listing.book.title,
      author: listing.book.author,
      coverUrl: listing.book.coverUrl,
      price: listing.price ?? 0.0,
      sellerId: listing.sellerId,
      sellerName: listing.sellerName,
      sellerCity: listing.city,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'listingId': listingId,
      'title': title,
      'author': author,
      'coverUrl': coverUrl,
      'price': price,
      'sellerId': sellerId,
      'sellerName': sellerName,
      'sellerCity': sellerCity,
      'addedAt': addedAt.toIso8601String(),
    };
  }

  factory CartItem.fromJson(Map<String, dynamic> json) {
    return CartItem(
      listingId: json['listingId'] as String? ?? '',
      title: json['title'] as String? ?? 'Książka',
      author: json['author'] as String? ?? '',
      coverUrl: json['coverUrl'] as String?,
      price: (json['price'] as num?)?.toDouble() ?? 0.0,
      sellerId: json['sellerId'] as String? ?? '',
      sellerName: json['sellerName'] as String? ?? 'Czytelnik',
      sellerCity: json['sellerCity'] as String? ?? 'Warszawa',
      addedAt: json['addedAt'] != null
          ? DateTime.tryParse(json['addedAt'] as String) ?? DateTime.now()
          : DateTime.now(),
    );
  }
}

class MarketplaceOrder {
  final String id;
  final String buyerId;
  final String buyerEmail;
  final String buyerName;
  final String buyerPhone;
  final String buyerPostalCity;
  final String paymentMethod;
  final String deliveryProvider;
  final String deliveryProviderName;
  final double deliveryCost;
  final String deliveryAddress;
  final String paczkomatCode;
  final List<CartItem> items;
  final double itemsTotal;
  final double totalAmount;
  final String status; // paid, shipped, in_transit, delivered
  final String trackingNumber;
  final DateTime createdAt;
  final DateTime updatedAt;

  const MarketplaceOrder({
    required this.id,
    required this.buyerId,
    required this.buyerEmail,
    required this.buyerName,
    this.buyerPhone = '',
    this.buyerPostalCity = '',
    this.paymentMethod = 'blik',
    required this.deliveryProvider,
    required this.deliveryProviderName,
    required this.deliveryCost,
    required this.deliveryAddress,
    required this.paczkomatCode,
    required this.items,
    required this.itemsTotal,
    required this.totalAmount,
    required this.status,
    required this.trackingNumber,
    required this.createdAt,
    required this.updatedAt,
  });

  String get statusLabel {
    switch (status) {
      case 'paid':
        return 'Opłacone – oczekuje na nadanie';
      case 'shipped':
        return 'Nadane przez sprzedawcę';
      case 'in_transit':
        return 'W drodze do Ciebie';
      case 'delivered':
        return 'Dostarczone / gotowe do odbioru';
      default:
        return status;
    }
  }

  int get statusStepIndex {
    switch (status) {
      case 'paid':
        return 0;
      case 'shipped':
        return 1;
      case 'in_transit':
        return 2;
      case 'delivered':
        return 3;
      default:
        return 0;
    }
  }

  factory MarketplaceOrder.fromJson(Map<String, dynamic> json) {
    final rawItems = (json['items'] as List<dynamic>?) ?? const [];
    return MarketplaceOrder(
      id: json['id'] as String? ?? '',
      buyerId: json['buyerId'] as String? ?? '',
      buyerEmail: json['buyerEmail'] as String? ?? '',
      buyerName: json['buyerName'] as String? ?? '',
      buyerPhone: json['buyerPhone'] as String? ?? '',
      buyerPostalCity: json['buyerPostalCity'] as String? ?? '',
      paymentMethod: json['paymentMethod'] as String? ?? 'blik',
      deliveryProvider: json['deliveryProvider'] as String? ?? 'inpost_paczkomat',
      deliveryProviderName:
          json['deliveryProviderName'] as String? ?? 'InPost Paczkomat 24/7',
      deliveryCost: (json['deliveryCost'] as num?)?.toDouble() ?? 0.0,
      deliveryAddress: json['deliveryAddress'] as String? ?? '',
      paczkomatCode: json['paczkomatCode'] as String? ?? '',
      items: rawItems
          .map((e) => CartItem.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
      itemsTotal: (json['itemsTotal'] as num?)?.toDouble() ?? 0.0,
      totalAmount: (json['totalAmount'] as num?)?.toDouble() ?? 0.0,
      status: json['status'] as String? ?? 'paid',
      trackingNumber: json['trackingNumber'] as String? ?? '',
      createdAt: json['createdAt'] != null
          ? DateTime.tryParse(json['createdAt'].toString()) ?? DateTime.now()
          : DateTime.now(),
      updatedAt: json['updatedAt'] != null
          ? DateTime.tryParse(json['updatedAt'].toString()) ?? DateTime.now()
          : DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'buyerId': buyerId,
      'buyerEmail': buyerEmail,
      'buyerName': buyerName,
      'buyerPhone': buyerPhone,
      'buyerPostalCity': buyerPostalCity,
      'paymentMethod': paymentMethod,
      'deliveryProvider': deliveryProvider,
      'deliveryProviderName': deliveryProviderName,
      'deliveryCost': deliveryCost,
      'deliveryAddress': deliveryAddress,
      'paczkomatCode': paczkomatCode,
      'items': items.map((e) => e.toJson()).toList(),
      'itemsTotal': itemsTotal,
      'totalAmount': totalAmount,
      'status': status,
      'trackingNumber': trackingNumber,
      'createdAt': createdAt.toIso8601String(),
      'updatedAt': updatedAt.toIso8601String(),
    };
  }
}
