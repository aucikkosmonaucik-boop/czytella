class DeliveryAddress {
  final String id;
  final String label;
  final String recipientName;
  final String phone;
  final String email;
  final String country;
  final String city;
  final String postalCode;
  final String streetAndNumber;
  final String? apartmentNumber;
  final bool isDefault;

  const DeliveryAddress({
    required this.id,
    this.label = 'Dom',
    required this.recipientName,
    required this.phone,
    required this.email,
    this.country = 'Polska',
    required this.city,
    required this.postalCode,
    required this.streetAndNumber,
    this.apartmentNumber,
    this.isDefault = false,
  });

  String get formattedAddress {
    final apt = (apartmentNumber != null && apartmentNumber!.trim().isNotEmpty)
        ? '/${apartmentNumber!.trim()}'
        : '';
    return '$streetAndNumber$apt, $postalCode $city, $country';
  }

  DeliveryAddress copyWith({
    String? id,
    String? label,
    String? recipientName,
    String? phone,
    String? email,
    String? country,
    String? city,
    String? postalCode,
    String? streetAndNumber,
    String? apartmentNumber,
    bool? isDefault,
  }) {
    return DeliveryAddress(
      id: id ?? this.id,
      label: label ?? this.label,
      recipientName: recipientName ?? this.recipientName,
      phone: phone ?? this.phone,
      email: email ?? this.email,
      country: country ?? this.country,
      city: city ?? this.city,
      postalCode: postalCode ?? this.postalCode,
      streetAndNumber: streetAndNumber ?? this.streetAndNumber,
      apartmentNumber: apartmentNumber ?? this.apartmentNumber,
      isDefault: isDefault ?? this.isDefault,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'label': label,
      'recipientName': recipientName,
      'phone': phone,
      'email': email,
      'country': country,
      'city': city,
      'postalCode': postalCode,
      'streetAndNumber': streetAndNumber,
      'apartmentNumber': apartmentNumber,
      'isDefault': isDefault,
    };
  }

  factory DeliveryAddress.fromJson(Map<String, dynamic> json) {
    return DeliveryAddress(
      id: json['id'] as String? ?? 'addr_${DateTime.now().millisecondsSinceEpoch}',
      label: json['label'] as String? ?? 'Dom',
      recipientName: json['recipientName'] as String? ?? '',
      phone: json['phone'] as String? ?? '',
      email: json['email'] as String? ?? '',
      country: json['country'] as String? ?? 'Polska',
      city: json['city'] as String? ?? '',
      postalCode: json['postalCode'] as String? ?? '',
      streetAndNumber: json['streetAndNumber'] as String? ?? '',
      apartmentNumber: json['apartmentNumber'] as String?,
      isDefault: json['isDefault'] as bool? ?? false,
    );
  }
}

class UserProfile {
  final String id;
  final String name;
  final String? lastName;
  final String? username;
  final String email;
  final String city;
  final String? bio;
  final String? avatarUrl;
  final DateTime createdAt;
  final double rating;
  final int completedExchanges;
  final bool isAdmin;
  final bool isBlocked;
  final bool isVerified;
  final bool twoFactorEnabled;
  final String? phone;
  final String? shippingAddress;
  final String? bankAccountNumber;
  final bool payoutIdentityVerified;

  // Buyer preferences & multiple saved delivery addresses
  final List<DeliveryAddress> savedAddresses;
  final String? preferredDeliveryMethod;
  final String? preferredPaymentMethod;

  // Seller type & details ('private' | 'business')
  final String sellerType;
  final String? sellerFullName;
  final String? sellerDisplayName;
  final String? sellerEmail;
  final String? sellerPhone;
  final String? sellerLocation;

  // Business seller details
  final String? companyName;
  final String? companyNip;
  final String? companyRegon;
  final String? companyRegisteredAddress;
  final String? companyOperatingAddress;
  final String? companyRepresentative;
  final String? companyBillingData;
  final String? companyBankAccount;

  const UserProfile({
    required this.id,
    required this.name,
    this.lastName,
    this.username,
    required this.email,
    required this.city,
    this.bio,
    this.avatarUrl,
    required this.createdAt,
    this.rating = 5.0,
    this.completedExchanges = 0,
    this.isAdmin = false,
    this.isBlocked = false,
    this.isVerified = false,
    this.twoFactorEnabled = false,
    this.phone,
    this.shippingAddress,
    this.bankAccountNumber,
    this.payoutIdentityVerified = false,
    this.savedAddresses = const [],
    this.preferredDeliveryMethod,
    this.preferredPaymentMethod,
    this.sellerType = 'private',
    this.sellerFullName,
    this.sellerDisplayName,
    this.sellerEmail,
    this.sellerPhone,
    this.sellerLocation,
    this.companyName,
    this.companyNip,
    this.companyRegon,
    this.companyRegisteredAddress,
    this.companyOperatingAddress,
    this.companyRepresentative,
    this.companyBillingData,
    this.companyBankAccount,
  });

  static bool isSuperAdminEmail(String email) {
    final clean = email.trim().toLowerCase();
    return clean == 'aucikkosmonaucik@gmail.com' || clean == 'admin@czytella.pl';
  }

  bool get isSuperAdmin => isSuperAdminEmail(email) || isAdmin;

  String get initials {
    final parts = name.trim().split(' ');
    if (parts.length >= 2 && parts[0].isNotEmpty && parts[1].isNotEmpty) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    return name.isNotEmpty ? name[0].toUpperCase() : 'U';
  }

  UserProfile copyWith({
    String? id,
    String? name,
    String? lastName,
    String? username,
    String? email,
    String? city,
    String? bio,
    String? avatarUrl,
    DateTime? createdAt,
    double? rating,
    int? completedExchanges,
    bool? isAdmin,
    bool? isBlocked,
    bool? isVerified,
    bool? twoFactorEnabled,
    String? phone,
    String? shippingAddress,
    String? bankAccountNumber,
    bool? payoutIdentityVerified,
    List<DeliveryAddress>? savedAddresses,
    String? preferredDeliveryMethod,
    String? preferredPaymentMethod,
    String? sellerType,
    String? sellerFullName,
    String? sellerDisplayName,
    String? sellerEmail,
    String? sellerPhone,
    String? sellerLocation,
    String? companyName,
    String? companyNip,
    String? companyRegon,
    String? companyRegisteredAddress,
    String? companyOperatingAddress,
    String? companyRepresentative,
    String? companyBillingData,
    String? companyBankAccount,
  }) {
    return UserProfile(
      id: id ?? this.id,
      name: name ?? this.name,
      lastName: lastName ?? this.lastName,
      username: username ?? this.username,
      email: email ?? this.email,
      city: city ?? this.city,
      bio: bio ?? this.bio,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      createdAt: createdAt ?? this.createdAt,
      rating: rating ?? this.rating,
      completedExchanges: completedExchanges ?? this.completedExchanges,
      isAdmin: isAdmin ?? this.isAdmin,
      isBlocked: isBlocked ?? this.isBlocked,
      isVerified: isVerified ?? this.isVerified,
      twoFactorEnabled: twoFactorEnabled ?? this.twoFactorEnabled,
      phone: phone ?? this.phone,
      shippingAddress: shippingAddress ?? this.shippingAddress,
      bankAccountNumber: bankAccountNumber ?? this.bankAccountNumber,
      payoutIdentityVerified:
          payoutIdentityVerified ?? this.payoutIdentityVerified,
      savedAddresses: savedAddresses ?? this.savedAddresses,
      preferredDeliveryMethod:
          preferredDeliveryMethod ?? this.preferredDeliveryMethod,
      preferredPaymentMethod:
          preferredPaymentMethod ?? this.preferredPaymentMethod,
      sellerType: sellerType ?? this.sellerType,
      sellerFullName: sellerFullName ?? this.sellerFullName,
      sellerDisplayName: sellerDisplayName ?? this.sellerDisplayName,
      sellerEmail: sellerEmail ?? this.sellerEmail,
      sellerPhone: sellerPhone ?? this.sellerPhone,
      sellerLocation: sellerLocation ?? this.sellerLocation,
      companyName: companyName ?? this.companyName,
      companyNip: companyNip ?? this.companyNip,
      companyRegon: companyRegon ?? this.companyRegon,
      companyRegisteredAddress:
          companyRegisteredAddress ?? this.companyRegisteredAddress,
      companyOperatingAddress:
          companyOperatingAddress ?? this.companyOperatingAddress,
      companyRepresentative:
          companyRepresentative ?? this.companyRepresentative,
      companyBillingData: companyBillingData ?? this.companyBillingData,
      companyBankAccount: companyBankAccount ?? this.companyBankAccount,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'lastName': lastName,
      'username': username,
      'email': email,
      'city': city,
      'bio': bio,
      'avatarUrl': avatarUrl,
      'createdAt': createdAt.toIso8601String(),
      'rating': rating,
      'completedExchanges': completedExchanges,
      'isAdmin': isSuperAdmin,
      'isBlocked': isBlocked,
      'isVerified': isVerified,
      'twoFactorEnabled': twoFactorEnabled,
      'phone': phone,
      'shippingAddress': shippingAddress,
      'bankAccountNumber': bankAccountNumber,
      'payoutIdentityVerified': payoutIdentityVerified,
      'savedAddresses': savedAddresses.map((a) => a.toJson()).toList(),
      'preferredDeliveryMethod': preferredDeliveryMethod,
      'preferredPaymentMethod': preferredPaymentMethod,
      'sellerType': sellerType,
      'sellerFullName': sellerFullName,
      'sellerDisplayName': sellerDisplayName,
      'sellerEmail': sellerEmail,
      'sellerPhone': sellerPhone,
      'sellerLocation': sellerLocation,
      'companyName': companyName,
      'companyNip': companyNip,
      'companyRegon': companyRegon,
      'companyRegisteredAddress': companyRegisteredAddress,
      'companyOperatingAddress': companyOperatingAddress,
      'companyRepresentative': companyRepresentative,
      'companyBillingData': companyBillingData,
      'companyBankAccount': companyBankAccount,
    };
  }

  factory UserProfile.fromJson(Map<String, dynamic> json) {
    final email = json['email'] as String? ?? '';
    final isSuper = isSuperAdminEmail(email);
    final rawAddresses = json['savedAddresses'] as List<dynamic>?;
    return UserProfile(
      id: json['id'] as String? ?? 'user_guest',
      name: json['name'] as String? ?? 'Czytelnik',
      lastName: json['lastName'] as String?,
      username: json['username'] as String?,
      email: email,
      city: json['city'] as String? ?? 'Warszawa',
      bio: json['bio'] as String?,
      avatarUrl: json['avatarUrl'] as String?,
      createdAt: json['createdAt'] != null
          ? DateTime.tryParse(json['createdAt'] as String) ?? DateTime.now()
          : DateTime.now(),
      rating: (json['rating'] as num?)?.toDouble() ?? 5.0,
      completedExchanges: (json['completedExchanges'] as num?)?.toInt() ?? 0,
      isAdmin: isSuper || (json['isAdmin'] as bool? ?? false),
      isBlocked: isSuper ? false : (json['isBlocked'] as bool? ?? false),
      isVerified: json['isVerified'] as bool? ?? false,
      twoFactorEnabled: json['twoFactorEnabled'] as bool? ?? false,
      phone: json['phone'] as String?,
      shippingAddress: json['shippingAddress'] as String?,
      bankAccountNumber: json['bankAccountNumber'] as String?,
      payoutIdentityVerified: json['payoutIdentityVerified'] as bool? ?? false,
      savedAddresses: rawAddresses != null
          ? rawAddresses
              .whereType<Map>()
              .map((m) => DeliveryAddress.fromJson(Map<String, dynamic>.from(m)))
              .toList()
          : const [],
      preferredDeliveryMethod: json['preferredDeliveryMethod'] as String?,
      preferredPaymentMethod: json['preferredPaymentMethod'] as String?,
      sellerType: json['sellerType'] as String? ?? 'private',
      sellerFullName: json['sellerFullName'] as String?,
      sellerDisplayName: json['sellerDisplayName'] as String?,
      sellerEmail: json['sellerEmail'] as String?,
      sellerPhone: json['sellerPhone'] as String?,
      sellerLocation: json['sellerLocation'] as String?,
      companyName: json['companyName'] as String?,
      companyNip: json['companyNip'] as String?,
      companyRegon: json['companyRegon'] as String?,
      companyRegisteredAddress: json['companyRegisteredAddress'] as String?,
      companyOperatingAddress: json['companyOperatingAddress'] as String?,
      companyRepresentative: json['companyRepresentative'] as String?,
      companyBillingData: json['companyBillingData'] as String?,
      companyBankAccount: json['companyBankAccount'] as String?,
    );
  }
}
