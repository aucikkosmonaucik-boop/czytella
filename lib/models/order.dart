import 'listing.dart';

enum DeliveryProviderId {
  inpostPaczkomat,
  inpostKurier,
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
    final effectivePrice = listing.isAuction
        ? (listing.isAuctionActive && listing.buyNowPrice != null
            ? listing.buyNowPrice!
            : listing.effectiveCurrentPrice)
        : (listing.price ?? 0.0);
    return CartItem(
      listingId: listing.id,
      title: listing.book.title,
      author: listing.book.author,
      coverUrl: listing.book.coverUrl,
      price: effectivePrice,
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
  static const double platformCommissionRate = 0.05;
  static const String commissionRecipientUrl = 'https://czytella.pl';

  static double calculatePlatformFee(double itemsTotal) {
    if (itemsTotal <= 0) return 0.0;
    return (itemsTotal * 100 * platformCommissionRate).round() / 100.0;
  }

  static double calculateSellerPayout(double itemsTotal) {
    if (itemsTotal <= 0) return 0.0;
    final fee = calculatePlatformFee(itemsTotal);
    return double.parse((itemsTotal - fee).toStringAsFixed(2));
  }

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
  final String status; // paid, shipped, in_transit, delivered, completed
  final String trackingNumber;
  final String paymentStatus; // paid, cod_pending, refunded
  final String settlementStatus; // pending, settled, on_hold, refunded
  final double platformFee;
  final double sellerPayout;
  final bool labelGenerated;
  final DateTime? labelGeneratedAt;
  final String? inpostShipmentId;
  final DateTime? buyerConfirmedAt;
  final String? issueStatus; // open, resolved
  final String? issueReason;
  final String? issueDescription;
  final DateTime? issueCreatedAt;
  final String? returnStatus; // requested, approved, rejected, completed
  final String? returnType; // return, complaint
  final String? returnReason;
  final String? returnDescription;
  final String? returnResolutionNote;
  final DateTime? returnCreatedAt;
  final DateTime? returnUpdatedAt;
  final bool sellerOrderCleared;
  final bool sellerDisputeCleared;
  final bool sellerSettlementCleared;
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
    this.paymentStatus = 'paid',
    this.settlementStatus = 'pending',
    this.platformFee = 0.0,
    double? sellerPayout,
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
    this.labelGenerated = false,
    this.labelGeneratedAt,
    this.inpostShipmentId,
    this.buyerConfirmedAt,
    this.issueStatus,
    this.issueReason,
    this.issueDescription,
    this.issueCreatedAt,
    this.returnStatus,
    this.returnType,
    this.returnReason,
    this.returnDescription,
    this.returnResolutionNote,
    this.returnCreatedAt,
    this.returnUpdatedAt,
    this.sellerOrderCleared = false,
    this.sellerDisputeCleared = false,
    this.sellerSettlementCleared = false,
    required this.createdAt,
    required this.updatedAt,
  }) : sellerPayout = sellerPayout ?? itemsTotal;

  String get paymentMethodLabel {
    switch (paymentMethod) {
      case 'blik':
        return 'BLIK';
      case 'card':
        return 'Karta płatnicza';
      case 'bank_transfer':
        return 'Szybki przelew';
      case 'cod':
        return 'Płatność przy odbiorze';
      default:
        return paymentMethod;
    }
  }

  String get paymentStatusLabel {
    switch (paymentStatus) {
      case 'pending_payment':
        return 'Oczekuje na płatność (Stripe)';
      case 'paid':
        return 'Opłacone';
      case 'cod_pending':
        return 'Płatność przy odbiorze';
      case 'refunded':
        return 'Zwrócono środki';
      default:
        return paymentStatus;
    }
  }

  String get settlementStatusLabel {
    switch (settlementStatus) {
      case 'pending':
        return 'Oczekuje na potwierdzenie odbioru';
      case 'settled':
        return 'Rozliczone – gotowe do wypłaty';
      case 'on_hold':
        return 'Wstrzymane (zgłoszenie/zwrot)';
      case 'refunded':
        return 'Zwrócone kupującemu';
      default:
        return settlementStatus;
    }
  }

  String get returnStatusLabel {
    final prefix = returnType == 'complaint' ? 'Reklamacja' : 'Zwrot';
    switch (returnStatus) {
      case 'requested':
        return '$prefix – oczekuje na decyzję';
      case 'approved':
        return '$prefix – zaakceptowano';
      case 'rejected':
        return '$prefix – odrzucono';
      case 'completed':
        return '$prefix – zakończono (zwrot środków)';
      default:
        return '';
    }
  }

  String get issueStatusLabel {
    switch (issueStatus) {
      case 'open':
        return 'Zgłoszony problem (otwarty)';
      case 'resolved':
        return 'Problem rozwiązany';
      default:
        return '';
    }
  }

  bool get isAwaitingPayment =>
      status == 'awaiting_payment' || paymentStatus == 'pending_payment';

  String get statusLabel {
    switch (status) {
      case 'awaiting_payment':
        return 'Oczekuje na opłacenie (Stripe)';
      case 'paid':
        return paymentStatus == 'cod_pending'
            ? 'Przyjęte (przy odbiorze) – oczekuje na nadanie'
            : 'Opłacone – oczekuje na nadanie';
      case 'shipped':
        return 'Nadane przez sprzedawcę';
      case 'in_transit':
        return 'W drodze do Ciebie';
      case 'delivered':
        return 'Dostarczone / gotowe do odbioru';
      case 'completed':
        return 'Odebrane i potwierdzone';
      default:
        return status;
    }
  }

  int get statusStepIndex {
    if (isAwaitingPayment) return -1;
    switch (status) {
      case 'paid':
        return 0;
      case 'shipped':
        return 1;
      case 'in_transit':
        return 2;
      case 'delivered':
        return 3;
      case 'completed':
        return 4;
      default:
        return -1;
    }
  }

  factory MarketplaceOrder.fromJson(Map<String, dynamic> json) {
    final rawItems = (json['items'] as List<dynamic>?) ?? const [];
    final itemsTotal = (json['itemsTotal'] as num?)?.toDouble() ?? 0.0;
    final rawStatus = json['status'] as String? ?? 'awaiting_payment';
    return MarketplaceOrder(
      id: json['id'] as String? ?? '',
      buyerId: json['buyerId'] as String? ?? '',
      buyerEmail: json['buyerEmail'] as String? ?? '',
      buyerName: json['buyerName'] as String? ?? '',
      buyerPhone: json['buyerPhone'] as String? ?? '',
      buyerPostalCity: json['buyerPostalCity'] as String? ?? '',
      paymentMethod: json['paymentMethod'] as String? ?? 'blik',
      paymentStatus: json['paymentStatus'] as String? ??
          ((json['paymentMethod'] == 'cod')
              ? 'cod_pending'
              : (rawStatus == 'awaiting_payment' ? 'pending_payment' : 'paid')),
      settlementStatus: json['settlementStatus'] as String? ?? 'pending',
      platformFee: (json['platformFee'] as num?)?.toDouble() ?? 0.0,
      sellerPayout: (json['sellerPayout'] as num?)?.toDouble() ?? itemsTotal,
      deliveryProvider: json['deliveryProvider'] as String? ?? 'inpost_paczkomat',
      deliveryProviderName:
          json['deliveryProviderName'] as String? ?? 'InPost Paczkomat 24/7',
      deliveryCost: (json['deliveryCost'] as num?)?.toDouble() ?? 0.0,
      deliveryAddress: json['deliveryAddress'] as String? ?? '',
      paczkomatCode: json['paczkomatCode'] as String? ?? '',
      items: rawItems
          .map((e) => CartItem.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
      itemsTotal: itemsTotal,
      totalAmount: (json['totalAmount'] as num?)?.toDouble() ?? 0.0,
      status: json['status'] as String? ?? 'paid',
      trackingNumber: json['trackingNumber'] as String? ?? '',
      labelGenerated: json['labelGenerated'] == true,
      labelGeneratedAt: json['labelGeneratedAt'] != null
          ? DateTime.tryParse(json['labelGeneratedAt'].toString())
          : null,
      inpostShipmentId: json['inpostShipmentId']?.toString(),
      buyerConfirmedAt: json['buyerConfirmedAt'] != null
          ? DateTime.tryParse(json['buyerConfirmedAt'].toString())
          : null,
      issueStatus: json['issueStatus'] as String?,
      issueReason: json['issueReason'] as String?,
      issueDescription: json['issueDescription'] as String?,
      issueCreatedAt: json['issueCreatedAt'] != null
          ? DateTime.tryParse(json['issueCreatedAt'].toString())
          : null,
      returnStatus: json['returnStatus'] as String?,
      returnType: json['returnType'] as String?,
      returnReason: json['returnReason'] as String?,
      returnDescription: json['returnDescription'] as String?,
      returnResolutionNote: json['returnResolutionNote'] as String?,
      returnCreatedAt: json['returnCreatedAt'] != null
          ? DateTime.tryParse(json['returnCreatedAt'].toString())
          : null,
      returnUpdatedAt: json['returnUpdatedAt'] != null
          ? DateTime.tryParse(json['returnUpdatedAt'].toString())
          : null,
      sellerOrderCleared: json['sellerOrderCleared'] == true,
      sellerDisputeCleared: json['sellerDisputeCleared'] == true,
      sellerSettlementCleared: json['sellerSettlementCleared'] == true,
      createdAt: json['createdAt'] != null
          ? DateTime.tryParse(json['createdAt'].toString()) ?? DateTime.now()
          : DateTime.now(),
      updatedAt: json['updatedAt'] != null
          ? DateTime.tryParse(json['updatedAt'].toString()) ?? DateTime.now()
          : DateTime.now(),
    );
  }

  MarketplaceOrder withSellerCleared({
    bool? orderCleared,
    bool? disputeCleared,
    bool? settlementCleared,
  }) {
    return MarketplaceOrder(
      id: id,
      buyerId: buyerId,
      buyerEmail: buyerEmail,
      buyerName: buyerName,
      buyerPhone: buyerPhone,
      buyerPostalCity: buyerPostalCity,
      paymentMethod: paymentMethod,
      paymentStatus: paymentStatus,
      settlementStatus: settlementStatus,
      platformFee: platformFee,
      sellerPayout: sellerPayout,
      deliveryProvider: deliveryProvider,
      deliveryProviderName: deliveryProviderName,
      deliveryCost: deliveryCost,
      deliveryAddress: deliveryAddress,
      paczkomatCode: paczkomatCode,
      items: items,
      itemsTotal: itemsTotal,
      totalAmount: totalAmount,
      status: status,
      trackingNumber: trackingNumber,
      labelGenerated: labelGenerated,
      labelGeneratedAt: labelGeneratedAt,
      inpostShipmentId: inpostShipmentId,
      buyerConfirmedAt: buyerConfirmedAt,
      issueStatus: issueStatus,
      issueReason: issueReason,
      issueDescription: issueDescription,
      issueCreatedAt: issueCreatedAt,
      returnStatus: returnStatus,
      returnType: returnType,
      returnReason: returnReason,
      returnDescription: returnDescription,
      returnResolutionNote: returnResolutionNote,
      returnCreatedAt: returnCreatedAt,
      returnUpdatedAt: returnUpdatedAt,
      sellerOrderCleared: orderCleared ?? sellerOrderCleared,
      sellerDisputeCleared: disputeCleared ?? sellerDisputeCleared,
      sellerSettlementCleared: settlementCleared ?? sellerSettlementCleared,
      createdAt: createdAt,
      updatedAt: updatedAt,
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
      'paymentStatus': paymentStatus,
      'settlementStatus': settlementStatus,
      'platformFee': platformFee,
      'sellerPayout': sellerPayout,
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
      'labelGenerated': labelGenerated,
      'labelGeneratedAt': labelGeneratedAt?.toIso8601String(),
      'inpostShipmentId': inpostShipmentId,
      'buyerConfirmedAt': buyerConfirmedAt?.toIso8601String(),
      'issueStatus': issueStatus,
      'issueReason': issueReason,
      'issueDescription': issueDescription,
      'issueCreatedAt': issueCreatedAt?.toIso8601String(),
      'returnStatus': returnStatus,
      'returnType': returnType,
      'returnReason': returnReason,
      'returnDescription': returnDescription,
      'returnResolutionNote': returnResolutionNote,
      'returnCreatedAt': returnCreatedAt?.toIso8601String(),
      'returnUpdatedAt': returnUpdatedAt?.toIso8601String(),
      'sellerOrderCleared': sellerOrderCleared,
      'sellerDisputeCleared': sellerDisputeCleared,
      'sellerSettlementCleared': sellerSettlementCleared,
      'createdAt': createdAt.toIso8601String(),
      'updatedAt': updatedAt.toIso8601String(),
    };
  }
}
