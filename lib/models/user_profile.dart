class UserProfile {
  final String id;
  final String name;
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
  final String? phone;
  final String? shippingAddress;
  final String? bankAccountNumber;
  final bool payoutIdentityVerified;

  const UserProfile({
    required this.id,
    required this.name,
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
    this.phone,
    this.shippingAddress,
    this.bankAccountNumber,
    this.payoutIdentityVerified = false,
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
    String? phone,
    String? shippingAddress,
    String? bankAccountNumber,
    bool? payoutIdentityVerified,
  }) {
    return UserProfile(
      id: id ?? this.id,
      name: name ?? this.name,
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
      phone: phone ?? this.phone,
      shippingAddress: shippingAddress ?? this.shippingAddress,
      bankAccountNumber: bankAccountNumber ?? this.bankAccountNumber,
      payoutIdentityVerified:
          payoutIdentityVerified ?? this.payoutIdentityVerified,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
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
      'phone': phone,
      'shippingAddress': shippingAddress,
      'bankAccountNumber': bankAccountNumber,
      'payoutIdentityVerified': payoutIdentityVerified,
    };
  }

  factory UserProfile.fromJson(Map<String, dynamic> json) {
    final email = json['email'] as String? ?? '';
    final isSuper = isSuperAdminEmail(email);
    return UserProfile(
      id: json['id'] as String? ?? 'user_guest',
      name: json['name'] as String? ?? 'Czytelnik',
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
      phone: json['phone'] as String?,
      shippingAddress: json['shippingAddress'] as String?,
      bankAccountNumber: json['bankAccountNumber'] as String?,
      payoutIdentityVerified: json['payoutIdentityVerified'] as bool? ?? false,
    );
  }
}
