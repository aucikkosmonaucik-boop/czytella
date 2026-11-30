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
    );
  }
}
