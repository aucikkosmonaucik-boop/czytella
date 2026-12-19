import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/auction_bid.dart';
import '../models/book_discussion.dart';
import '../models/listing.dart';
import '../models/user_profile.dart';
import '../models/chat_message.dart';
import '../models/order.dart';
import '../models/reader_ranking.dart';
import '../models/seller_review.dart';
import '../models/login_history_entry.dart';

class AuthApiResult {
  final bool success;
  final bool requiresVerification;
  final bool requiresTwoFactor;
  final String? email;
  final String? error;
  final String? code;
  final String? message;
  final UserProfile? user;

  const AuthApiResult({
    required this.success,
    this.requiresVerification = false,
    this.requiresTwoFactor = false,
    this.email,
    this.error,
    this.code,
    this.message,
    this.user,
  });
}

class TwoFactorSetupResult {
  final bool success;
  final String? secret;
  final String? otpauthUrl;
  final String? qrCodeDataUrl;
  final String? error;

  const TwoFactorSetupResult({
    required this.success,
    this.secret,
    this.otpauthUrl,
    this.qrCodeDataUrl,
    this.error,
  });
}

class AuctionBidResult {
  final bool success;
  final Listing? listing;
  final AuctionBid? bid;
  final String? error;
  final double? minNextBid;

  const AuctionBidResult({
    required this.success,
    this.listing,
    this.bid,
    this.error,
    this.minNextBid,
  });
}

class AiChatResult {
  final bool success;
  final String reply;
  final List<Listing> recommendedListings;
  final String? error;

  const AiChatResult({
    required this.success,
    this.reply = '',
    this.recommendedListings = const [],
    this.error,
  });
}

class _AuthenticatedHttpClient extends http.BaseClient {
  final http.Client _inner = http.Client();

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final token = ApiService.authToken;
    if (token != null &&
        token.isNotEmpty &&
        !request.headers.containsKey('Authorization')) {
      request.headers['Authorization'] = 'Bearer $token';
    }
    final client = ApiService.testHttpClient ?? _inner;
    final response = await client.send(request);
    if (response.statusCode == 401 &&
        !request.url.path.startsWith('/api/auth/')) {
      ApiService.notifyUnauthorized();
    }
    return response;
  }
}

class ApiService {
  static const String _defaultProductionUrl =
      'https://czytella-production.up.railway.app';
  static const String _prefApiUrlKey = 'czytella_backend_api_url';
  static const String _prefAuthTokenKey = 'czytella_auth_token';

  // Default Railway production URL
  static String _baseUrl = _defaultProductionUrl;
  static String? _authToken;
  static final _AuthenticatedHttpClient _http = _AuthenticatedHttpClient();

  @visibleForTesting
  static http.Client? testHttpClient;

  static String? get authToken => _authToken;
  static bool get hasAuthToken => _authToken != null && _authToken!.isNotEmpty;

  /// Callback invoked whenever a protected backend endpoint returns HTTP 401.
  static void Function()? onUnauthorized;

  static void notifyUnauthorized() {
    onUnauthorized?.call();
  }

  static Future<void> setAuthToken(String? token) async {
    final clean = token?.trim();
    _authToken = (clean != null && clean.isNotEmpty) ? clean : null;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (_authToken != null) {
        await prefs.setString(_prefAuthTokenKey, _authToken!);
      } else {
        await prefs.remove(_prefAuthTokenKey);
      }
    } catch (e) {
      debugPrint('ApiService.setAuthToken error: $e');
    }
  }

  static Future<void> clearAuthToken() => setAuthToken(null);

  static Map<String, String> _authHeaders({bool jsonContent = false}) {
    return {
      if (jsonContent) 'Content-Type': 'application/json; charset=utf-8',
      if (_authToken != null && _authToken!.isNotEmpty)
        'Authorization': 'Bearer $_authToken',
    };
  }

  static Future<http.Response> _postJson(Uri uri, Map<String, dynamic> body) {
    final client = testHttpClient;
    final headers = _authHeaders(jsonContent: true);
    final encoded = json.encode(body);
    if (client != null) {
      return client
          .post(uri, headers: headers, body: encoded)
          .timeout(const Duration(seconds: 8));
    }
    return _http
        .post(uri, headers: headers, body: encoded)
        .timeout(const Duration(seconds: 8));
  }

  static String get baseUrl => _baseUrl;

  static String get _clientPlatform =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android
          ? 'android'
          : 'web';

  static Future<void> initialize() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedUrl = prefs.getString(_prefApiUrlKey);
      if (savedUrl != null && savedUrl.trim().isNotEmpty) {
        _baseUrl = savedUrl.trim();
      } else {
        _baseUrl = _defaultProductionUrl;
      }
      final savedToken = prefs.getString(_prefAuthTokenKey);
      _authToken =
          (savedToken != null && savedToken.trim().isNotEmpty) ? savedToken.trim() : null;
    } catch (e) {
      debugPrint('Error loading API URL: $e');
    }
  }

  static Future<void> setBaseUrl(String newUrl) async {
    _baseUrl =
        newUrl.trim().isNotEmpty ? newUrl.trim() : _defaultProductionUrl;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefApiUrlKey, _baseUrl);
  }

  static Uri _getUri(String path) {
    final effectiveBase =
        _baseUrl.isNotEmpty ? _baseUrl : _defaultProductionUrl;
    final cleanBase = effectiveBase.endsWith('/')
        ? effectiveBase.substring(0, effectiveBase.length - 1)
        : effectiveBase;
    final cleanPath = path.startsWith('/') ? path : '/$path';
    return Uri.parse('$cleanBase$cleanPath');
  }

  /// Normalizes an image URL for display, routing external CORS-restricted hosts
  /// (including Firebase Storage) through `/api/cover-proxy` on Web.
  static String? resolveImageUrl(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    var url = raw.trim();
    if (url.startsWith('http://')) {
      url = 'https://${url.substring(7)}';
    }
    if (kIsWeb && !url.contains('/api/cover-proxy')) {
      final uri = Uri.tryParse(url);
      final host = uri?.host.toLowerCase() ?? '';
      const proxiedHosts = {
        'books.google.com',
        'books.googleusercontent.com',
        'lh3.googleusercontent.com',
        'covers.openlibrary.org',
        'archive.org',
        'firebasestorage.googleapis.com',
        'storage.googleapis.com',
      };
      if (proxiedHosts.contains(host)) {
        final effectiveBase =
            _baseUrl.isNotEmpty ? _baseUrl : _defaultProductionUrl;
        final cleanBase = effectiveBase.endsWith('/')
            ? effectiveBase.substring(0, effectiveBase.length - 1)
            : effectiveBase;
        return '$cleanBase/api/cover-proxy?url=${Uri.encodeComponent(url)}';
      }
    }
    return url;
  }

  /// Checks if the backend and Railway PostgreSQL database are operational
  static Future<Map<String, dynamic>> checkDatabaseConnection() async {
    try {
      final uri = _getUri('/api/db-check');
      final res = await _http.get(uri).timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        return json.decode(utf8.decode(res.bodyBytes));
      } else {
        return {
          'status': 'error',
          'connected': false,
          'message': 'Serwer zwrócił kod ${res.statusCode}',
        };
      }
    } catch (e) {
      return {
        'status': 'error',
        'connected': false,
        'message': 'Nie udało się połączyć z backendem: $e',
      };
    }
  }

  /// Fetch listings from the PostgreSQL database
  static Future<List<Listing>> fetchListings({String? userId}) async {
    try {
      final path = (userId != null && userId.isNotEmpty)
          ? '/api/listings?userId=${Uri.encodeQueryComponent(userId)}'
          : '/api/listings';
      final uri = _getUri(path);
      final res = await _http.get(uri).timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        final List data = json.decode(utf8.decode(res.bodyBytes));
        return data.map((item) => Listing.fromJson(item)).toList();
      }
    } catch (e) {
      debugPrint('ApiService.fetchListings error: $e');
    }
    return [];
  }

  /// Record a listing view (owner views are ignored by the server)
  static Future<int?> recordListingView(
    String listingId, {
    String? viewerId,
  }) async {
    try {
      final uri = _getUri('/api/listings/$listingId/view');
      final res = await _http
          .post(
            uri,
            headers: {'Content-Type': 'application/json'},
            body: json.encode({'viewerId': viewerId ?? ''}),
          )
          .timeout(const Duration(seconds: 6));
      if (res.statusCode == 200) {
        final data = json.decode(utf8.decode(res.bodyBytes));
        return (data['viewsCount'] as num?)?.toInt();
      }
    } catch (e) {
      debugPrint('ApiService.recordListingView error: $e');
    }
    return null;
  }

  /// Toggle favorite (heart) on a listing for a logged-in user
  static Future<Map<String, dynamic>?> toggleListingFavorite(
    String listingId, {
    required String userId,
  }) async {
    try {
      final uri = _getUri('/api/listings/$listingId/favorite');
      final res = await _http
          .post(
            uri,
            headers: {'Content-Type': 'application/json'},
            body: json.encode({'userId': userId}),
          )
          .timeout(const Duration(seconds: 6));
      if (res.statusCode == 200) {
        return json.decode(utf8.decode(res.bodyBytes));
      }
    } catch (e) {
      debugPrint('ApiService.toggleListingFavorite error: $e');
    }
    return null;
  }

  /// Fetch sellers followed by the given user
  static Future<List<Map<String, dynamic>>?> fetchFollowedSellers(
      String userId) async {
    try {
      final uri = _getUri('/api/sellers/following?userId=${Uri.encodeComponent(userId)}');
      final res = await _http.get(uri).timeout(const Duration(seconds: 6));
      if (res.statusCode == 200) {
        final decoded = json.decode(utf8.decode(res.bodyBytes));
        if (decoded is Map && decoded['following'] is List) {
          return List<Map<String, dynamic>>.from(
            (decoded['following'] as List)
                .map((e) => Map<String, dynamic>.from(e as Map)),
          );
        }
      }
    } catch (e) {
      debugPrint('ApiService.fetchFollowedSellers error: $e');
    }
    return null;
  }

  /// Toggle following a seller
  static Future<Map<String, dynamic>?> toggleFollowSeller({
    required String sellerId,
    required String userId,
    required String userEmail,
    required String sellerName,
  }) async {
    try {
      final uri = _getUri('/api/sellers/${Uri.encodeComponent(sellerId)}/follow');
      final res = await _http
          .post(
            uri,
            headers: {'Content-Type': 'application/json'},
            body: json.encode({
              'userId': userId,
              'userEmail': userEmail,
              'sellerName': sellerName,
            }),
          )
          .timeout(const Duration(seconds: 6));
      if (res.statusCode == 200) {
        return json.decode(utf8.decode(res.bodyBytes));
      }
    } catch (e) {
      debugPrint('ApiService.toggleFollowSeller error: $e');
    }
    return null;
  }

  /// Fetch follow status and followers count for a seller
  static Future<Map<String, dynamic>?> fetchSellerFollowStatus({
    required String sellerId,
    String? userId,
  }) async {
    try {
      final query = userId != null && userId.isNotEmpty
          ? '?userId=${Uri.encodeComponent(userId)}'
          : '';
      final uri = _getUri(
          '/api/sellers/${Uri.encodeComponent(sellerId)}/follow-status$query');
      final res = await _http.get(uri).timeout(const Duration(seconds: 6));
      if (res.statusCode == 200) {
        return json.decode(utf8.decode(res.bodyBytes));
      }
    } catch (e) {
      debugPrint('ApiService.fetchSellerFollowStatus error: $e');
    }
    return null;
  }

  /// Fetch a single listing by ID from the PostgreSQL database
  static Future<Listing?> fetchListingById(String id) async {
    try {
      final uri = _getUri('/api/listings/$id');
      final res = await _http.get(uri).timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        final Map<String, dynamic> data = json.decode(utf8.decode(res.bodyBytes));
        return Listing.fromJson(data);
      }
    } catch (e) {
      debugPrint('ApiService.fetchListingById error: $e');
    }
    return null;
  }

  /// Send a newly created listing to the PostgreSQL database
  static Future<bool> createListing(Listing listing) async {
    try {
      final uri = _getUri('/api/listings');
      final res = await _http.post(
        uri,
        headers: {'Content-Type': 'application/json'},
        body: json.encode(listing.toJson()),
      ).timeout(const Duration(seconds: 8));

      return res.statusCode == 200 || res.statusCode == 201;
    } catch (e) {
      debugPrint('ApiService.createListing error: $e');
      return false;
    }
  }

  /// Update an existing listing in the PostgreSQL database
  static Future<bool> updateListing(Listing listing) async {
    try {
      final uri = _getUri('/api/listings/${listing.id}');
      final res = await _http.put(
        uri,
        headers: {'Content-Type': 'application/json'},
        body: json.encode(listing.toJson()),
      ).timeout(const Duration(seconds: 8));

      return res.statusCode == 200;
    } catch (e) {
      debugPrint('ApiService.updateListing error: $e');
      return false;
    }
  }

  /// Delete a listing from the PostgreSQL database
  static Future<bool> deleteListing(String id) async {
    try {
      final uri = _getUri('/api/listings/$id');
      final res = await _http.delete(uri).timeout(const Duration(seconds: 8));
      return res.statusCode == 200;
    } catch (e) {
      debugPrint('ApiService.deleteListing error: $e');
      return false;
    }
  }

  /// Fetch bid history for an auction listing
  static Future<List<AuctionBid>> fetchAuctionBids(String listingId) async {
    try {
      final uri = _getUri('/api/listings/$listingId/bids');
      final res = await _http.get(uri).timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        final List<dynamic> data = json.decode(utf8.decode(res.bodyBytes));
        return data
            .map((e) => AuctionBid.fromJson(e as Map<String, dynamic>))
            .toList();
      }
    } catch (e) {
      debugPrint('ApiService.fetchAuctionBids error: $e');
    }
    return [];
  }

  /// Place a bid on an auction listing
  static Future<AuctionBidResult> placeAuctionBid({
    required String listingId,
    required String bidderId,
    required String bidderName,
    required double amount,
  }) async {
    try {
      final uri = _getUri('/api/listings/$listingId/bids');
      final res = await _postJson(uri, {
        'bidderId': bidderId,
        'bidderName': bidderName,
        'amount': amount,
      });
      final decoded = json.decode(utf8.decode(res.bodyBytes));
      if (res.statusCode == 200 || res.statusCode == 201) {
        return AuctionBidResult(
          success: true,
          listing: decoded['listing'] != null
              ? Listing.fromJson(decoded['listing'] as Map<String, dynamic>)
              : null,
          bid: decoded['bid'] != null
              ? AuctionBid.fromJson(decoded['bid'] as Map<String, dynamic>)
              : null,
        );
      }
      return AuctionBidResult(
        success: false,
        error: (decoded['error'] ?? 'Nie udało się złożyć oferty.').toString(),
        minNextBid: (decoded['minNextBid'] as num?)?.toDouble(),
      );
    } catch (e) {
      debugPrint('ApiService.placeAuctionBid error: $e');
      return const AuctionBidResult(
        success: false,
        error: 'Błąd połączenia z serwerem podczas licytacji.',
      );
    }
  }
  /// Register a new reader account (requires email verification before login)
  static Future<AuthApiResult> registerAccount({
    required String name,
    required String email,
    required String password,
    required String city,
    String? bio,
  }) async {
    try {
      final uri = _getUri('/api/auth/register');
      final res = await _postJson(uri, {
        'name': name,
        'email': email,
        'password': password,
        'city': city,
        if (bio != null && bio.trim().isNotEmpty) 'bio': bio.trim(),
      });
      final Map<String, dynamic> data =
          json.decode(utf8.decode(res.bodyBytes));
      if (res.statusCode == 200 || res.statusCode == 201) {
        return AuthApiResult(
          success: true,
          requiresVerification: data['requiresVerification'] as bool? ?? true,
          email: data['email'] as String? ?? email.trim().toLowerCase(),
          message: data['message'] as String?,
        );
      }
      return AuthApiResult(
        success: false,
        error: data['error'] as String? ?? 'Nie udało się utworzyć konta.',
        code: data['code'] as String?,
      );
    } catch (e) {
      debugPrint('ApiService.registerAccount error: $e');
      return const AuthApiResult(
        success: false,
        error: 'Brak połączenia z serwerem. Spróbuj ponownie za chwilę.',
      );
    }
  }

  /// Verify a registered email address using the 6-digit code
  static Future<AuthApiResult> verifyEmailCode({
    required String email,
    required String code,
  }) async {
    try {
      final uri = _getUri('/api/auth/verify');
      final res = await _postJson(uri, {
        'email': email,
        'code': code,
      });
      final Map<String, dynamic> data =
          json.decode(utf8.decode(res.bodyBytes));
      if (res.statusCode == 200 && data['user'] != null) {
        if (data['token'] is String && (data['token'] as String).isNotEmpty) {
          await setAuthToken(data['token'] as String);
        }
        return AuthApiResult(
          success: true,
          user: UserProfile.fromJson(Map<String, dynamic>.from(data['user'])),
        );
      }
      return AuthApiResult(
        success: false,
        error: data['error'] as String? ?? 'Nieprawidłowy kod weryfikacyjny.',
        code: data['code'] as String?,
      );
    } catch (e) {
      debugPrint('ApiService.verifyEmailCode error: $e');
      return const AuthApiResult(
        success: false,
        error: 'Brak połączenia z serwerem podczas weryfikacji.',
      );
    }
  }

  /// Resend the 6-digit email verification code
  static Future<AuthApiResult> resendVerificationCode({
    required String email,
  }) async {
    try {
      final uri = _getUri('/api/auth/resend-code');
      final res = await _postJson(uri, {'email': email});
      final Map<String, dynamic> data =
          json.decode(utf8.decode(res.bodyBytes));
      if (res.statusCode == 200) {
        return AuthApiResult(
          success: true,
          email: email.trim().toLowerCase(),
          message: data['message'] as String?,
        );
      }
      return AuthApiResult(
        success: false,
        error: data['error'] as String? ?? 'Nie udało się wysłać kodu.',
        code: data['code'] as String?,
      );
    } catch (e) {
      debugPrint('ApiService.resendVerificationCode error: $e');
      return const AuthApiResult(
        success: false,
        error: 'Brak połączenia z serwerem.',
      );
    }
  }

  /// Authenticate a verified reader account with email and password (and optional 2FA TOTP code)
  static Future<AuthApiResult> loginAccount({
    required String email,
    required String password,
    String? totpCode,
  }) async {
    try {
      final uri = _getUri('/api/auth/login');
      final payload = <String, dynamic>{
        'email': email,
        'password': password,
      };
      if (totpCode != null && totpCode.trim().isNotEmpty) {
        payload['totpCode'] = totpCode.trim();
      }
      final res = await _postJson(uri, payload);
      final Map<String, dynamic> data =
          json.decode(utf8.decode(res.bodyBytes));
      if (res.statusCode == 200 && data['user'] != null) {
        if (data['token'] is String && (data['token'] as String).isNotEmpty) {
          await setAuthToken(data['token'] as String);
        }
        return AuthApiResult(
          success: true,
          user: UserProfile.fromJson(Map<String, dynamic>.from(data['user'])),
        );
      }
      return AuthApiResult(
        success: false,
        requiresVerification: data['code'] == 'EMAIL_NOT_VERIFIED',
        requiresTwoFactor: data['requiresTwoFactor'] == true ||
            data['code'] == 'TWO_FACTOR_REQUIRED',
        email: data['email'] as String?,
        error: data['error'] as String? ?? 'Nieprawidłowy e-mail lub hasło.',
        code: data['code'] as String?,
      );
    } catch (e) {
      debugPrint('ApiService.loginAccount error: $e');
      return const AuthApiResult(
        success: false,
        error: 'Brak połączenia z serwerem. Spróbuj ponownie za chwilę.',
      );
    }
  }

  /// Request a 6-digit password reset code for an existing account
  static Future<AuthApiResult> requestPasswordReset({
    required String email,
  }) async {
    try {
      final uri = _getUri('/api/auth/forgot-password');
      final res = await _postJson(uri, {'email': email});
      final Map<String, dynamic> data =
          json.decode(utf8.decode(res.bodyBytes));
      if (res.statusCode == 200 && data['success'] == true) {
        return AuthApiResult(
          success: true,
          email: data['email'] as String?,
          message: data['message'] as String?,
        );
      }
      return AuthApiResult(
        success: false,
        error: data['error'] as String? ?? 'Nie udało się wysłać kodu.',
        code: data['code'] as String?,
      );
    } catch (e) {
      debugPrint('ApiService.requestPasswordReset error: $e');
      return const AuthApiResult(
        success: false,
        error: 'Brak połączenia z serwerem. Spróbuj ponownie za chwilę.',
      );
    }
  }

  /// Reset account password using the 6-digit code
  static Future<AuthApiResult> resetPassword({
    required String email,
    required String code,
    required String newPassword,
  }) async {
    try {
      final uri = _getUri('/api/auth/reset-password');
      final res = await _postJson(uri, {
        'email': email,
        'code': code,
        'newPassword': newPassword,
      });
      final Map<String, dynamic> data =
          json.decode(utf8.decode(res.bodyBytes));
      if (res.statusCode == 200 && data['user'] != null) {
        if (data['token'] is String && (data['token'] as String).isNotEmpty) {
          await setAuthToken(data['token'] as String);
        }
        return AuthApiResult(
          success: true,
          user: UserProfile.fromJson(Map<String, dynamic>.from(data['user'])),
        );
      }
      return AuthApiResult(
        success: false,
        error: data['error'] as String? ?? 'Nie udało się zmienić hasła.',
        code: data['code'] as String?,
      );
    } catch (e) {
      debugPrint('ApiService.resetPassword error: $e');
      return const AuthApiResult(
        success: false,
        error: 'Brak połączenia z serwerem. Spróbuj ponownie za chwilę.',
      );
    }
  }

  /// Change password for an authenticated user using their current password
  static Future<AuthApiResult> changePassword({
    required String email,
    required String currentPassword,
    required String newPassword,
  }) async {
    try {
      final uri = _getUri('/api/auth/change-password');
      final res = await _postJson(uri, {
        'email': email,
        'currentPassword': currentPassword,
        'newPassword': newPassword,
      });
      final Map<String, dynamic> data =
          json.decode(utf8.decode(res.bodyBytes));
      if (res.statusCode == 200 && data['success'] == true) {
        return AuthApiResult(
          success: true,
          message: data['message'] as String? ?? 'Hasło zostało pomyślnie zmienione.',
        );
      }
      return AuthApiResult(
        success: false,
        error: data['error'] as String? ?? 'Nie udało się zmienić hasła.',
        code: data['code'] as String?,
      );
    } catch (e) {
      debugPrint('ApiService.changePassword error: $e');
      return const AuthApiResult(
        success: false,
        error: 'Brak połączenia z serwerem. Spróbuj ponownie za chwilę.',
      );
    }
  }

  /// Start 2FA (Google Authenticator) setup by generating a TOTP secret and QR code
  static Future<TwoFactorSetupResult> setupTwoFactor({
    required String email,
    required String password,
  }) async {
    try {
      final uri = _getUri('/api/auth/2fa/setup');
      final res = await _postJson(uri, {
        'email': email,
        'password': password,
      });
      final Map<String, dynamic> data =
          json.decode(utf8.decode(res.bodyBytes));
      if (res.statusCode == 200 && data['success'] == true) {
        return TwoFactorSetupResult(
          success: true,
          secret: data['secret'] as String?,
          otpauthUrl: data['otpauthUrl'] as String?,
          qrCodeDataUrl: data['qrCodeDataUrl'] as String?,
        );
      }
      return TwoFactorSetupResult(
        success: false,
        error: data['error'] as String? ?? 'Nie udało się rozpocząć konfiguracji 2FA.',
      );
    } catch (e) {
      debugPrint('ApiService.setupTwoFactor error: $e');
      return const TwoFactorSetupResult(
        success: false,
        error: 'Brak połączenia z serwerem. Spróbuj ponownie za chwilę.',
      );
    }
  }

  /// Confirm and enable 2FA using the first 6-digit code from Google Authenticator
  static Future<AuthApiResult> enableTwoFactor({
    required String email,
    required String code,
  }) async {
    try {
      final uri = _getUri('/api/auth/2fa/enable');
      final res = await _postJson(uri, {
        'email': email,
        'code': code.trim(),
      });
      final Map<String, dynamic> data =
          json.decode(utf8.decode(res.bodyBytes));
      if (res.statusCode == 200 && data['success'] == true) {
        return AuthApiResult(
          success: true,
          message: data['message'] as String? ?? 'Weryfikacja dwuetapowa została włączona.',
          user: data['user'] != null
              ? UserProfile.fromJson(Map<String, dynamic>.from(data['user']))
              : null,
        );
      }
      return AuthApiResult(
        success: false,
        error: data['error'] as String? ?? 'Nie udało się aktywować 2FA.',
        code: data['code'] as String?,
      );
    } catch (e) {
      debugPrint('ApiService.enableTwoFactor error: $e');
      return const AuthApiResult(
        success: false,
        error: 'Brak połączenia z serwerem. Spróbuj ponownie za chwilę.',
      );
    }
  }

  /// Disable 2FA using current password and current Google Authenticator code
  static Future<AuthApiResult> disableTwoFactor({
    required String email,
    required String password,
    String? code,
  }) async {
    try {
      final uri = _getUri('/api/auth/2fa/disable');
      final res = await _postJson(uri, {
        'email': email,
        'password': password,
        if (code != null && code.trim().isNotEmpty) 'code': code.trim(),
      });
      final Map<String, dynamic> data =
          json.decode(utf8.decode(res.bodyBytes));
      if (res.statusCode == 200 && data['success'] == true) {
        return AuthApiResult(
          success: true,
          message: data['message'] as String? ?? 'Weryfikacja dwuetapowa została wyłączona.',
          user: data['user'] != null
              ? UserProfile.fromJson(Map<String, dynamic>.from(data['user']))
              : null,
        );
      }
      return AuthApiResult(
        success: false,
        error: data['error'] as String? ?? 'Nie udało się wyłączyć 2FA.',
        code: data['code'] as String?,
      );
    } catch (e) {
      debugPrint('ApiService.disableTwoFactor error: $e');
      return const AuthApiResult(
        success: false,
        error: 'Brak połączenia z serwerem. Spróbuj ponownie za chwilę.',
      );
    }
  }

  /// Fetch login history entries for a user email
  static Future<List<LoginHistoryEntry>> fetchLoginHistory(
    String email, {
    int limit = 20,
  }) async {
    try {
      final cleanEmail = Uri.encodeComponent(email.trim().toLowerCase());
      final uri = _getUri('/api/auth/login-history?email=$cleanEmail&limit=$limit');
      final client = testHttpClient;
      final res = await (client != null ? client.get(uri) : _http.get(uri))
          .timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        final Map<String, dynamic> data =
            json.decode(utf8.decode(res.bodyBytes));
        final rawList = data['history'] as List<dynamic>? ?? const [];
        return rawList
            .whereType<Map>()
            .map((e) => LoginHistoryEntry.fromJson(Map<String, dynamic>.from(e)))
            .toList();
      }
      return const [];
    } catch (e) {
      debugPrint('ApiService.fetchLoginHistory error: $e');
      return const [];
    }
  }

  /// Fetch user profile by email from PostgreSQL backend
  static Future<UserProfile?> fetchUserProfile(String email) async {
    try {
      final cleanEmail = Uri.encodeComponent(email.trim().toLowerCase());
      final uri = _getUri('/api/users/$cleanEmail');
      final res = await _http.get(uri).timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        final Map<String, dynamic> data =
            json.decode(utf8.decode(res.bodyBytes));
        return UserProfile.fromJson(data);
      }
      return null;
    } catch (e) {
      debugPrint('Error fetching user profile from API: $e');
      return null;
    }
  }

  /// Save or update user profile permanently in PostgreSQL backend
  static Future<bool> saveUserProfile(UserProfile profile, {String? previousName}) async {
    try {
      final uri = _getUri('/api/users');
      final data = profile.toJson();
      if (previousName != null && previousName.trim().isNotEmpty) {
        data['previousName'] = previousName.trim();
      }
      final res = await _http
          .post(
            uri,
            headers: {'Content-Type': 'application/json; charset=utf-8'},
            body: json.encode(data),
          )
          .timeout(const Duration(seconds: 8));
      return res.statusCode == 200 || res.statusCode == 201;
    } catch (e) {
      debugPrint('Error saving user profile to API: $e');
      return false;
    }
  }

  /// Admin: Fetch all registered users
  static Future<List<Map<String, dynamic>>> fetchAdminUsers() async {
    try {
      final uri = _getUri('/api/admin/users');
      final res = await _http.get(uri).timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        final List data = json.decode(utf8.decode(res.bodyBytes));
        return data.cast<Map<String, dynamic>>();
      }
    } catch (e) {
      debugPrint('ApiService.fetchAdminUsers error: $e');
    }
    return [];
  }

  /// Admin: Toggle blocked status of an account
  static Future<bool> toggleBlockUser(String email) async {
    try {
      final clean = Uri.encodeComponent(email.trim().toLowerCase());
      final uri = _getUri('/api/admin/users/$clean/toggle-block');
      final res = await _http.post(uri).timeout(const Duration(seconds: 8));
      return res.statusCode == 200;
    } catch (e) {
      debugPrint('ApiService.toggleBlockUser error: $e');
      return false;
    }
  }

  /// Admin: Delete any listing platform-wide
  static Future<bool> adminDeleteListing(String listingId) async {
    try {
      final uri = _getUri('/api/admin/listings/$listingId');
      final res = await _http.delete(uri).timeout(const Duration(seconds: 8));
      return res.statusCode == 200;
    } catch (e) {
      debugPrint('ApiService.adminDeleteListing error: $e');
      return false;
    }
  }

  /// Admin: Fetch platform statistics
  static Future<Map<String, dynamic>> fetchAdminStats() async {
    try {
      final uri = _getUri('/api/admin/stats');
      final res = await _http.get(uri).timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        return json.decode(utf8.decode(res.bodyBytes));
      }
    } catch (e) {
      debugPrint('ApiService.fetchAdminStats error: $e');
    }
    return {};
  }

  /// Admin: Delete a user account and their listings
  static Future<bool> deleteAdminUser(String email) async {
    try {
      final clean = Uri.encodeComponent(email.trim().toLowerCase());
      final uri = _getUri('/api/admin/users/$clean');
      final res = await _http.delete(uri).timeout(const Duration(seconds: 8));
      return res.statusCode == 200;
    } catch (e) {
      debugPrint('ApiService.deleteAdminUser error: $e');
      return false;
    }
  }

  /// Admin: Send notification to all users or a specific user
  static Future<Map<String, dynamic>> sendAdminNotification({
    String? targetEmail,
    required String title,
    required String message,
    String type = 'info',
    String? senderEmail,
  }) async {
    try {
      final uri = _getUri('/api/admin/notifications');
      final res = await _http
          .post(
            uri,
            headers: {'Content-Type': 'application/json'},
            body: json.encode({
              'targetEmail': targetEmail,
              'title': title,
              'message': message,
              'type': type,
              'senderEmail': senderEmail,
            }),
          )
          .timeout(const Duration(seconds: 8));
      final data = json.decode(utf8.decode(res.bodyBytes));
      return {
        'ok': res.statusCode >= 200 && res.statusCode < 300,
        'error': data['error'],
        'notification': data['notification'],
      };
    } catch (e) {
      debugPrint('ApiService.sendAdminNotification error: $e');
      return {'ok': false, 'error': 'Błąd połączenia z serwerem.'};
    }
  }

  /// Admin: Fetch sent notifications history
  static Future<List<Map<String, dynamic>>> fetchAdminNotifications() async {
    try {
      final uri = _getUri('/api/admin/notifications');
      final res = await _http.get(uri).timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        final List data = json.decode(utf8.decode(res.bodyBytes));
        return data.cast<Map<String, dynamic>>();
      }
    } catch (e) {
      debugPrint('ApiService.fetchAdminNotifications error: $e');
    }
    return [];
  }

  /// Admin: Delete a sent notification
  static Future<bool> deleteAdminNotification(String id) async {
    try {
      final uri = _getUri('/api/admin/notifications/$id');
      final res = await _http.delete(uri).timeout(const Duration(seconds: 8));
      return res.statusCode == 200;
    } catch (e) {
      debugPrint('ApiService.deleteAdminNotification error: $e');
      return false;
    }
  }

  /// Fetch notifications visible to the current user (broadcast + personal)
  static Future<List<Map<String, dynamic>>> fetchUserNotifications(
      String? email) async {
    try {
      final query = (email != null && email.trim().isNotEmpty)
          ? '?email=${Uri.encodeQueryComponent(email.trim().toLowerCase())}'
          : '';
      final uri = _getUri('/api/notifications$query');
      final res = await _http.get(uri).timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        final List data = json.decode(utf8.decode(res.bodyBytes));
        return data.cast<Map<String, dynamic>>();
      }
    } catch (e) {
      debugPrint('ApiService.fetchUserNotifications error: $e');
    }
    return [];
  }

  /// Mark a single notification as read
  static Future<bool> markNotificationRead(String id, String email) async {
    try {
      final uri = _getUri('/api/notifications/$id/read');
      final res = await _http
          .post(
            uri,
            headers: {'Content-Type': 'application/json'},
            body: json.encode({'email': email.trim().toLowerCase()}),
          )
          .timeout(const Duration(seconds: 8));
      return res.statusCode == 200;
    } catch (e) {
      debugPrint('ApiService.markNotificationRead error: $e');
      return false;
    }
  }

  /// Mark all notifications as read for a user
  static Future<bool> markAllNotificationsRead(String email) async {
    try {
      final uri = _getUri('/api/notifications/read-all');
      final res = await _http
          .post(
            uri,
            headers: {'Content-Type': 'application/json'},
            body: json.encode({'email': email.trim().toLowerCase()}),
          )
          .timeout(const Duration(seconds: 8));
      return res.statusCode == 200;
    } catch (e) {
      debugPrint('ApiService.markAllNotificationsRead error: $e');
      return false;
    }
  }

  // ── Chat & Messages API ────────────────────────────────────────────────────

  /// Build SSE stream URI for real-time chat updates
  static Uri getChatStreamUri(String userId) {
    final cleanId = Uri.encodeQueryComponent(userId);
    final tokenParam = (_authToken != null && _authToken!.isNotEmpty)
        ? '&token=${Uri.encodeQueryComponent(_authToken!)}'
        : '';
    return _getUri('/api/conversations/stream?userId=$cleanId$tokenParam');
  }

  /// Fetch all conversations and messages for the logged-in user.
  /// Returns null on network/server/auth error so callers preserve existing state.
  static Future<List<ChatConversation>?> fetchConversations(String userId) async {
    try {
      final cleanId = Uri.encodeQueryComponent(userId);
      final uri = _getUri('/api/conversations?userId=$cleanId');
      final res = await _http.get(uri).timeout(const Duration(seconds: 12));
      if (res.statusCode == 200) {
        final List data = json.decode(utf8.decode(res.bodyBytes));
        return data
            .map((item) =>
                ChatConversation.fromJson(Map<String, dynamic>.from(item)))
            .toList();
      }
    } catch (e) {
      debugPrint('ApiService.fetchConversations error: $e');
    }
    return null;
  }

  /// Create or retrieve an existing conversation on the backend
  static Future<ChatConversation?> createOrGetConversation({
    required String id,
    required String listingId,
    required String bookTitle,
    required String bookAuthor,
    String? bookCoverUrl,
    required String buyerId,
    required String buyerName,
    required String buyerCity,
    required String sellerId,
    required String sellerName,
    required String sellerCity,
  }) async {
    try {
      final uri = _getUri('/api/conversations');
      final res = await _http
          .post(
            uri,
            headers: {'Content-Type': 'application/json; charset=utf-8'},
            body: json.encode({
              'id': id,
              'listingId': listingId,
              'bookTitle': bookTitle,
              'bookAuthor': bookAuthor,
              'bookCoverUrl': bookCoverUrl,
              'buyerId': buyerId,
              'buyerName': buyerName,
              'buyerCity': buyerCity,
              'sellerId': sellerId,
              'sellerName': sellerName,
              'sellerCity': sellerCity,
            }),
          )
          .timeout(const Duration(seconds: 8));
      if (res.statusCode == 200 || res.statusCode == 201) {
        final Map<String, dynamic> data =
            json.decode(utf8.decode(res.bodyBytes));
        return ChatConversation.fromJson(data);
      }
    } catch (e) {
      debugPrint('ApiService.createOrGetConversation error: $e');
    }
    return null;
  }

  /// Send a chat message to the backend
  static Future<bool> sendChatMessage(
      String conversationId, ChatMessage message) async {
    try {
      final uri = _getUri('/api/conversations/$conversationId/messages');
      final res = await _http
          .post(
            uri,
            headers: {'Content-Type': 'application/json; charset=utf-8'},
            body: json.encode({
              'id': message.id,
              'senderId': message.senderId,
              'senderName': message.senderName,
              'text': message.text,
              'timestamp': message.timestamp.toIso8601String(),
              'proposal': message.proposal?.toJson(),
            }),
          )
          .timeout(const Duration(seconds: 8));
      return res.statusCode == 200 || res.statusCode == 201;
    } catch (e) {
      debugPrint('ApiService.sendChatMessage error: $e');
      return false;
    }
  }

  /// Mark all incoming messages in a conversation as read on the backend
  static Future<bool> markConversationRead(
      String conversationId, String userId) async {
    try {
      final uri = _getUri('/api/conversations/$conversationId/read');
      final res = await _http
          .post(
            uri,
            headers: {'Content-Type': 'application/json; charset=utf-8'},
            body: json.encode({'userId': userId}),
          )
          .timeout(const Duration(seconds: 8));
      return res.statusCode == 200;
    } catch (e) {
      debugPrint('ApiService.markConversationRead error: $e');
      return false;
    }
  }

  /// Update an exchange proposal status on the backend
  static Future<bool> updateProposalStatus(
      String conversationId, String proposalId, ProposalStatus status) async {
    try {
      final uri =
          _getUri('/api/conversations/$conversationId/proposals/$proposalId');
      final res = await _http
          .patch(
            uri,
            headers: {'Content-Type': 'application/json; charset=utf-8'},
            body: json.encode({'status': status.name}),
          )
          .timeout(const Duration(seconds: 8));
      return res.statusCode == 200;
    } catch (e) {
      debugPrint('ApiService.updateProposalStatus error: $e');
      return false;
    }
  }

  /// Delete a conversation on the backend
  static Future<bool> deleteConversation(String conversationId) async {
    try {
      final uri = _getUri('/api/conversations/$conversationId');
      final res = await _http.delete(uri).timeout(const Duration(seconds: 8));
      return res.statusCode == 200;
    } catch (e) {
      debugPrint('ApiService.deleteConversation error: $e');
      return false;
    }
  }

  /// Fetch buyer's marketplace orders
  static Future<List<MarketplaceOrder>> fetchOrders({
    required String buyerId,
    required String email,
  }) async {
    try {
      final uri = _getUri(
        '/api/orders?buyerId=${Uri.encodeQueryComponent(buyerId)}&email=${Uri.encodeQueryComponent(email)}',
      );
      final res = await _http.get(uri).timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        final List data = json.decode(utf8.decode(res.bodyBytes));
        return data
            .map((e) => MarketplaceOrder.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
      }
      return [];
    } catch (e) {
      debugPrint('ApiService.fetchOrders error: $e');
      return [];
    }
  }

  /// Place a marketplace order (buy books from other users)
  static Future<Map<String, dynamic>> createOrder({
    required String buyerId,
    required String buyerEmail,
    required String buyerName,
    String buyerPhone = '',
    String buyerPostalCity = '',
    String paymentMethod = 'blik',
    required String deliveryProvider,
    required String deliveryAddress,
    required String paczkomatCode,
    required List<CartItem> items,
  }) async {
    try {
      final uri = _getUri('/api/orders');
      final res = await _postJson(uri, {
        'buyerId': buyerId,
        'buyerEmail': buyerEmail,
        'buyerName': buyerName,
        'buyerPhone': buyerPhone,
        'buyerPostalCity': buyerPostalCity,
        'paymentMethod': paymentMethod,
        'deliveryProvider': deliveryProvider,
        'deliveryAddress': deliveryAddress,
        'paczkomatCode': paczkomatCode,
        'items': items.map((e) => e.toJson()).toList(),
        'platform': _clientPlatform,
        'embedded': true,
      });
      final decoded = json.decode(utf8.decode(res.bodyBytes));
      if (res.statusCode == 200 || res.statusCode == 201) {
        return {
          'success': true,
          'checkoutUrl': decoded['checkoutUrl'],
          'clientSecret': decoded['clientSecret'],
          'publishableKey': decoded['publishableKey'],
          'embedded': decoded['embedded'] == true,
          'stripeEnabled': decoded['stripeEnabled'] == true,
          'order': decoded['order'] != null
              ? MarketplaceOrder.fromJson(
                  Map<String, dynamic>.from(decoded['order'] as Map))
              : null,
        };
      }
      return {
        'success': false,
        'error': decoded['error'] ?? 'Nie udało się złożyć zamówienia.',
      };
    } catch (e) {
      debugPrint('ApiService.createOrder error: $e');
      return {
        'success': false,
        'error': 'Błąd połączenia z serwerem: $e',
      };
    }
  }

  /// Fetch orders where the user is the seller
  static Future<List<MarketplaceOrder>> fetchSellerOrders(
      String sellerId) async {
    try {
      final uri = _getUri(
        '/api/orders?sellerId=${Uri.encodeQueryComponent(sellerId)}',
      );
      final res = await _http.get(uri).timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        final List data = json.decode(utf8.decode(res.bodyBytes));
        return data
            .map((e) =>
                MarketplaceOrder.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
      }
      return [];
    } catch (e) {
      debugPrint('ApiService.fetchSellerOrders error: $e');
      return [];
    }
  }

  static Future<Map<String, dynamic>> clearSellerSection({
    required String sellerId,
    required String scope,
  }) async {
    return _postOrderAction(
      '/api/orders/clear-seller',
      {'sellerId': sellerId, 'scope': scope},
      'Nie udało się wyczyścić sekcji sprzedawcy.',
    );
  }

  static Future<Map<String, dynamic>> _postOrderAction(
    String path,
    Map<String, dynamic> body,
    String fallbackError,
  ) async {
    try {
      final uri = _getUri(path);
      final res = await _postJson(uri, body);
      final decoded = json.decode(utf8.decode(res.bodyBytes));
      if (res.statusCode == 200) {
        return {
          'success': true,
          'changed': decoded['changed'] == true,
          'order': decoded['order'] != null
              ? MarketplaceOrder.fromJson(
                  Map<String, dynamic>.from(decoded['order'] as Map))
              : null,
        };
      }
      return {
        'success': false,
        'error': decoded['error'] ?? fallbackError,
      };
    } catch (e) {
      debugPrint('ApiService order action error ($path): $e');
      return {'success': false, 'error': 'Błąd połączenia: $e'};
    }
  }

  /// Advance order delivery status and trigger delivery notification
  static Future<Map<String, dynamic>> advanceOrderDelivery(String orderId) {
    return _postOrderAction(
      '/api/orders/$orderId/advance-delivery',
      {},
      'Nie udało się zaktualizować dostawy.',
    );
  }

  /// Generate shipping label for an order
  static Future<Map<String, dynamic>> generateOrderLabel(String orderId) {
    return _postOrderAction(
      '/api/orders/$orderId/generate-label',
      {},
      'Nie udało się wygenerować etykiety.',
    );
  }

  /// Official InPost ShipX PDF label download URL
  static String getOrderLabelPdfUrl(String orderId, {String format = 'A6'}) {
    final tokenParam = (_authToken != null && _authToken!.isNotEmpty)
        ? '&token=${Uri.encodeQueryComponent(_authToken!)}'
        : '';
    return '$baseUrl/api/orders/$orderId/label?format=$format$tokenParam';
  }

  /// Fetch InPost configuration (ShipX availability + GeoWidget token)
  static Future<Map<String, dynamic>> getInpostConfig() async {
    try {
      final uri = Uri.parse('$_baseUrl/api/inpost/config');
      final client = testHttpClient;
      final res = await (client != null
              ? client.get(uri)
              : _http.get(uri))
          .timeout(const Duration(seconds: 6));
      final decoded = json.decode(utf8.decode(res.bodyBytes));
      if (res.statusCode >= 200 && res.statusCode < 300 && decoded is Map) {
        return {
          'configured': decoded['configured'] == true,
          'geowidgetToken': decoded['geowidgetToken']?.toString() ?? '',
        };
      }
    } catch (e) {
      debugPrint('ApiService.getInpostConfig error: $e');
    }
    return {'configured': false, 'geowidgetToken': ''};
  }

  /// Sync order delivery status and tracking number from InPost ShipX
  static Future<Map<String, dynamic>> syncInpostOrderStatus(String orderId) async {
    try {
      final uri = _getUri('/api/orders/$orderId/inpost-status');
      final client = testHttpClient;
      final res = await (client != null
              ? client.get(uri)
              : _http.get(uri))
          .timeout(const Duration(seconds: 8));
      final decoded = json.decode(utf8.decode(res.bodyBytes));
      if (res.statusCode >= 200 && res.statusCode < 300 && decoded is Map) {
        return {
          'success': true,
          'synced': decoded['synced'] == true,
          'inpostStatus': decoded['inpostStatus']?.toString() ?? '',
          'order': decoded['order'] != null
              ? MarketplaceOrder.fromJson(
                  Map<String, dynamic>.from(decoded['order'] as Map))
              : null,
        };
      }
      return {
        'success': false,
        'error': (decoded is Map ? decoded['error'] : null) ??
            'Nie udało się zsynchronizować statusu InPost.',
      };
    } catch (e) {
      debugPrint('ApiService.syncInpostOrderStatus error: $e');
      return {'success': false, 'error': 'Błąd połączenia: $e'};
    }
  }

  /// Search InPost Paczkomat points via backend ShipX proxy
  static Future<List<Map<String, dynamic>>> searchInpostPoints(String query) async {
    final uri = Uri.parse('$_baseUrl/api/inpost/points')
        .replace(queryParameters: {'query': query.trim()});
    final client = testHttpClient;
    final res = await (client != null
            ? client.get(uri)
            : _http.get(uri))
        .timeout(const Duration(seconds: 8));
    final decoded = json.decode(utf8.decode(res.bodyBytes));
    if (res.statusCode < 200 || res.statusCode >= 300) {
      final errMsg = (decoded is Map && decoded['error'] != null)
          ? decoded['error'].toString()
          : 'Nie udało się wyszukać Paczkomatów.';
      throw Exception(errMsg);
    }
    if (decoded is Map<String, dynamic>) {
      final list = decoded['points'] as List<dynamic>? ?? [];
      return list.whereType<Map<String, dynamic>>().toList();
    }
    return [];
  }

  /// Buyer confirms receipt of the order and settles transaction
  static Future<Map<String, dynamic>> confirmOrderReceipt(String orderId) {
    return _postOrderAction(
      '/api/orders/$orderId/confirm-receipt',
      {},
      'Nie udało się potwierdzić odbioru.',
    );
  }

  /// Buyer reports a problem with an order
  static Future<Map<String, dynamic>> reportOrderIssue(
    String orderId, {
    required String reason,
    required String description,
  }) {
    return _postOrderAction(
      '/api/orders/$orderId/report-issue',
      {'reason': reason, 'description': description},
      'Nie udało się zgłosić problemu.',
    );
  }

  /// Buyer starts a return or complaint process
  static Future<Map<String, dynamic>> requestOrderReturn(
    String orderId, {
    required String type,
    required String reason,
    required String description,
  }) {
    return _postOrderAction(
      '/api/orders/$orderId/request-return',
      {'type': type, 'reason': reason, 'description': description},
      'Nie udało się wysłać zgłoszenia zwrotu.',
    );
  }

  /// Seller manages return / complaint / issue
  static Future<Map<String, dynamic>> manageOrderReturn(
    String orderId, {
    required String action,
    String note = '',
  }) {
    return _postOrderAction(
      '/api/orders/$orderId/manage-return',
      {'action': action, 'note': note},
      'Nie udało się zaktualizować zgłoszenia.',
    );
  }

  /// Resume Stripe Checkout payment for an awaiting_payment order
  static Future<Map<String, dynamic>> resumeOrderPayment(String orderId) async {
    try {
      final uri = _getUri('/api/orders/$orderId/resume-payment');
      final res = await _postJson(uri, {
        'platform': _clientPlatform,
        'embedded': true,
      });
      final decoded = json.decode(utf8.decode(res.bodyBytes));
      if (res.statusCode == 200 &&
          (decoded['checkoutUrl'] != null || decoded['clientSecret'] != null)) {
        return {
          'success': true,
          'checkoutUrl': decoded['checkoutUrl'] as String?,
          'clientSecret': decoded['clientSecret'] as String?,
          'publishableKey': decoded['publishableKey'] as String?,
          'embedded': decoded['embedded'] == true,
          'order': decoded['order'] != null
              ? MarketplaceOrder.fromJson(
                  Map<String, dynamic>.from(decoded['order'] as Map))
              : null,
        };
      }
      return {
        'success': false,
        'error': decoded['error'] ?? 'Nie udało się wznowić płatności.',
      };
    } catch (e) {
      debugPrint('ApiService.resumeOrderPayment error: $e');
      return {
        'success': false,
        'error': 'Błąd połączenia z serwerem: $e',
      };
    }
  }

  /// Verify Stripe Checkout session immediately after Embedded Checkout finishes
  static Future<Map<String, dynamic>> verifyStripeOrder(String orderId) async {
    try {
      final uri = _getUri('/api/orders/$orderId/verify-stripe');
      final res = await _postJson(uri, {});
      final decoded = json.decode(utf8.decode(res.bodyBytes));
      if (res.statusCode == 200) {
        return {
          'success': true,
          'paid': decoded['paid'] == true,
          'order': decoded['order'] != null
              ? MarketplaceOrder.fromJson(
                  Map<String, dynamic>.from(decoded['order'] as Map))
              : null,
        };
      }
      return {
        'success': false,
        'error': decoded['error'] ?? 'Nie udało się zweryfikować płatności.',
      };
    } catch (e) {
      debugPrint('ApiService.verifyStripeOrder error: $e');
      return {'success': false, 'error': 'Błąd połączenia: $e'};
    }
  }

  /// Create or resume Stripe Connect Express onboarding link for a seller
  static Future<Map<String, dynamic>> createStripeConnectOnboarding({
    required String userId,
    required String email,
  }) async {
    try {
      final uri = _getUri('/api/payments/connect/onboard');
      final res = await _postJson(uri, {
        'userId': userId,
        'email': email,
        'platform': _clientPlatform,
      });
      final decoded = json.decode(utf8.decode(res.bodyBytes));
      if (res.statusCode == 200 && decoded['url'] != null) {
        return {
          'success': true,
          'configured': true,
          'url': decoded['url'] as String,
          'accountId': decoded['accountId'],
        };
      }
      return {
        'success': false,
        'configured': decoded['configured'] != false,
        'error': decoded['error'] ?? 'Nie udało się rozpocząć konfiguracji wypłat Stripe.',
      };
    } catch (e) {
      debugPrint('ApiService.createStripeConnectOnboarding error: $e');
      return {'success': false, 'error': 'Błąd połączenia: $e'};
    }
  }

  /// Check seller's Stripe Connect onboarding & payout status
  static Future<Map<String, dynamic>> fetchStripeConnectStatus({
    required String userId,
    required String email,
  }) async {
    try {
      final uri = _getUri(
        '/api/payments/connect/status?userId=${Uri.encodeQueryComponent(userId)}&email=${Uri.encodeQueryComponent(email)}',
      );
      final res = await _http.get(uri).timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        return Map<String, dynamic>.from(
            json.decode(utf8.decode(res.bodyBytes)) as Map);
      }
      return {'configured': false, 'connected': false, 'onboardingCompleted': false};
    } catch (e) {
      debugPrint('ApiService.fetchStripeConnectStatus error: $e');
      return {'configured': false, 'connected': false, 'onboardingCompleted': false};
    }
  }

  /// Fetch public reviews and average rating for a seller
  static Future<Map<String, dynamic>> fetchSellerReviews(String sellerId) async {
    try {
      final uri = _getUri('/api/sellers/${Uri.encodeComponent(sellerId)}/reviews');
      final res = await _http.get(uri).timeout(const Duration(seconds: 8));
      final decoded = json.decode(utf8.decode(res.bodyBytes));
      if (res.statusCode == 200 && decoded is Map) {
        final rawList = (decoded['reviews'] as List<dynamic>? ?? []);
        final reviews = rawList
            .map((e) => SellerReview.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
        return {
          'success': true,
          'reviews': reviews,
          'averageRating': (decoded['averageRating'] as num?)?.toDouble() ?? 5.0,
          'reviewCount': (decoded['reviewCount'] as num?)?.toInt() ?? reviews.length,
        };
      }
      return {
        'success': false,
        'reviews': <SellerReview>[],
        'error': (decoded is Map ? decoded['error'] : null) ?? 'Nie udało się pobrać opinii.',
      };
    } catch (e) {
      debugPrint('ApiService.fetchSellerReviews error: $e');
      return {'success': false, 'reviews': <SellerReview>[], 'error': 'Błąd połączenia: $e'};
    }
  }

  /// Submit or update a seller rating and comment (registered users only)
  static Future<Map<String, dynamic>> submitSellerReview({
    required String sellerId,
    required String reviewerId,
    required String reviewerEmail,
    required String reviewerName,
    required int rating,
    required String comment,
    String? listingId,
  }) async {
    try {
      final uri = _getUri('/api/sellers/${Uri.encodeComponent(sellerId)}/reviews');
      final res = await _postJson(uri, {
        'reviewerId': reviewerId,
        'reviewerEmail': reviewerEmail,
        'reviewerName': reviewerName,
        'rating': rating,
        'comment': comment,
        if (listingId != null && listingId.isNotEmpty) 'listingId': listingId,
      }).timeout(const Duration(seconds: 10));
      final decoded = json.decode(utf8.decode(res.bodyBytes));
      if ((res.statusCode == 200 || res.statusCode == 201) &&
          decoded is Map &&
          decoded['success'] == true) {
        return {
          'success': true,
          'review': decoded['review'] is Map
              ? SellerReview.fromJson(Map<String, dynamic>.from(decoded['review'] as Map))
              : null,
          'averageRating': (decoded['averageRating'] as num?)?.toDouble() ?? 5.0,
          'reviewCount': (decoded['reviewCount'] as num?)?.toInt() ?? 0,
        };
      }
      return {
        'success': false,
        'error': (decoded is Map ? decoded['error'] : null) ?? 'Nie udało się zapisać opinii.',
      };
    } catch (e) {
      debugPrint('ApiService.submitSellerReview error: $e');
      return {'success': false, 'error': 'Błąd połączenia: $e'};
    }
  }

  static String _inferImageMimeType(String filename, String? mimeType) {
    final candidate = (mimeType ?? '').trim().toLowerCase();
    if (candidate == 'image/jpeg' ||
        candidate == 'image/jpg' ||
        candidate == 'image/png' ||
        candidate == 'image/webp') {
      return candidate;
    }
    final lower = filename.trim().toLowerCase();
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.webp')) return 'image/webp';
    return 'image/jpeg';
  }

  /// Upload a book cover image to the backend (which stores it in Firebase Storage)
  static Future<Map<String, dynamic>> uploadCoverImage({
    required Uint8List bytes,
    required String filename,
    required String userId,
    String? mimeType,
  }) async {
    try {
      final uri = _getUri('/api/uploads/cover');
      final request = http.MultipartRequest('POST', uri);
      request.fields['userId'] = userId;
      request.headers['x-user-id'] = userId;
      if (_authToken != null && _authToken!.isNotEmpty) {
        request.headers['Authorization'] = 'Bearer $_authToken';
      }

      final effectiveMime = _inferImageMimeType(filename, mimeType);
      final safeName = filename.trim().isNotEmpty ? filename.trim() : 'cover.jpg';
      request.files.add(
        http.MultipartFile.fromBytes(
          'file',
          bytes,
          filename: safeName,
          contentType: MediaType.parse(effectiveMime),
        ),
      );

      final client = testHttpClient;
      final streamed = client != null
          ? await client.send(request).timeout(const Duration(seconds: 25))
          : await request.send().timeout(const Duration(seconds: 25));
      final res = await http.Response.fromStream(streamed);
      final decoded = json.decode(utf8.decode(res.bodyBytes));

      if ((res.statusCode == 200 || res.statusCode == 201) &&
          decoded is Map &&
          decoded['url'] is String &&
          (decoded['url'] as String).isNotEmpty) {
        return {
          'success': true,
          'url': decoded['url'] as String,
          'path': decoded['path'],
        };
      }

      return {
        'success': false,
        'error': (decoded is Map ? decoded['error'] : null) ??
            'Nie udało się przesłać zdjęcia (kod ${res.statusCode}).',
      };
    } catch (e) {
      debugPrint('ApiService.uploadCoverImage error: $e');
      return {
        'success': false,
        'error': 'Błąd połączenia podczas przesyłania zdjęcia: $e',
      };
    }
  }

  static Future<bool> registerPushToken({
    required String email,
    required String token,
    required String platform,
  }) async {
    try {
      final res = await _postJson(
        Uri.parse('$_baseUrl/api/push/register'),
        {
          'email': email.trim().toLowerCase(),
          'token': token.trim(),
          'platform': platform,
        },
      );
      return res.statusCode == 200;
    } catch (e) {
      debugPrint('ApiService.registerPushToken error: $e');
      return false;
    }
  }

  static Future<bool> unregisterPushToken({
    required String email,
    required String token,
  }) async {
    try {
      final res = await _postJson(
        Uri.parse('$_baseUrl/api/push/unregister'),
        {
          'email': email.trim().toLowerCase(),
          'token': token.trim(),
        },
      );
      return res.statusCode == 200;
    } catch (e) {
      debugPrint('ApiService.unregisterPushToken error: $e');
      return false;
    }
  }

  // ── Book Discussions & Reader Rankings ────────────────────────────────────

  static Future<List<BookDiscussionTopic>> fetchBookDiscussionTopics({
    String query = '',
  }) async {
    try {
      final qParam =
          query.trim().isNotEmpty ? '?q=${Uri.encodeComponent(query.trim())}' : '';
      final uri = _getUri('/api/books/discussions/topics$qParam');
      final res = await _http.get(uri).timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        final decoded = json.decode(utf8.decode(res.bodyBytes));
        if (decoded is Map && decoded['topics'] is List) {
          return (decoded['topics'] as List)
              .map((e) => BookDiscussionTopic.fromJson(
                  Map<String, dynamic>.from(e as Map)))
              .toList();
        }
      }
    } catch (e) {
      debugPrint('ApiService.fetchBookDiscussionTopics error: $e');
    }
    return [];
  }

  static Future<List<BookDiscussionComment>> fetchBookDiscussionComments({
    required String bookKey,
    String? viewerUserId,
  }) async {
    try {
      final userParam = (viewerUserId != null && viewerUserId.trim().isNotEmpty)
          ? '&userId=${Uri.encodeComponent(viewerUserId.trim())}'
          : '';
      final uri = _getUri(
        '/api/books/discussions?bookKey=${Uri.encodeComponent(bookKey)}$userParam',
      );
      final res = await _http.get(uri).timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        final decoded = json.decode(utf8.decode(res.bodyBytes));
        if (decoded is Map && decoded['comments'] is List) {
          return (decoded['comments'] as List)
              .map((e) => BookDiscussionComment.fromJson(
                  Map<String, dynamic>.from(e as Map)))
              .toList();
        }
      }
    } catch (e) {
      debugPrint('ApiService.fetchBookDiscussionComments error: $e');
    }
    return [];
  }

  static Future<BookDiscussionComment?> postBookDiscussionComment({
    required String bookKey,
    required String bookTitle,
    required String bookAuthor,
    required String bookIsbn,
    String? bookCoverUrl,
    required String userId,
    required String userEmail,
    required String userName,
    required String comment,
    String? parentId,
  }) async {
    try {
      final uri = _getUri('/api/books/discussions');
      final res = await _http
          .post(
            uri,
            headers: {'Content-Type': 'application/json'},
            body: json.encode({
              'bookKey': bookKey,
              'bookTitle': bookTitle,
              'bookAuthor': bookAuthor,
              'bookIsbn': bookIsbn,
              'bookCoverUrl': bookCoverUrl,
              'userId': userId,
              'userEmail': userEmail,
              'userName': userName,
              'comment': comment,
              if (parentId != null) 'parentId': parentId,
            }),
          )
          .timeout(const Duration(seconds: 8));
      if (res.statusCode == 201 || res.statusCode == 200) {
        final decoded = json.decode(utf8.decode(res.bodyBytes));
        if (decoded is Map && decoded['comment'] is Map) {
          return BookDiscussionComment.fromJson(
              Map<String, dynamic>.from(decoded['comment'] as Map));
        }
      }
    } catch (e) {
      debugPrint('ApiService.postBookDiscussionComment error: $e');
    }
    return null;
  }

  static Future<Map<String, dynamic>?> toggleBookDiscussionLike({
    required String commentId,
    required String userId,
  }) async {
    try {
      final uri = _getUri(
          '/api/books/discussions/${Uri.encodeComponent(commentId)}/like');
      final res = await _http
          .post(
            uri,
            headers: {'Content-Type': 'application/json'},
            body: json.encode({'userId': userId}),
          )
          .timeout(const Duration(seconds: 6));
      if (res.statusCode == 200) {
        final decoded = json.decode(utf8.decode(res.bodyBytes));
        if (decoded is Map) {
          return Map<String, dynamic>.from(decoded);
        }
      }
    } catch (e) {
      debugPrint('ApiService.toggleBookDiscussionLike error: $e');
    }
    return null;
  }

  static Future<bool> deleteBookDiscussionComment({
    required String commentId,
    required String userId,
    required String userEmail,
  }) async {
    try {
      final uri = _getUri(
        '/api/books/discussions/${Uri.encodeComponent(commentId)}'
        '?userId=${Uri.encodeComponent(userId)}'
        '&userEmail=${Uri.encodeComponent(userEmail)}',
      );
      final res = await _http.delete(uri).timeout(const Duration(seconds: 6));
      return res.statusCode == 200;
    } catch (e) {
      debugPrint('ApiService.deleteBookDiscussionComment error: $e');
      return false;
    }
  }

  static Future<ReaderRankingsData?> fetchReaderRankings() async {
    try {
      final uri = _getUri('/api/rankings/readers');
      final res = await _http.get(uri).timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        final decoded = json.decode(utf8.decode(res.bodyBytes));
        if (decoded is Map) {
          return ReaderRankingsData.fromJson(
              Map<String, dynamic>.from(decoded));
        }
      }
    } catch (e) {
      debugPrint('ApiService.fetchReaderRankings error: $e');
    }
    return null;
  }

  // ── Admin Moderation & Abuse Reports ──────────────────────────────────────

  static Future<Map<String, List<Map<String, dynamic>>>>
      fetchAdminModerationItems() async {
    try {
      final uri = _getUri('/api/admin/moderation');
      final res = await _http.get(uri).timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        final decoded = json.decode(utf8.decode(res.bodyBytes));
        if (decoded is Map) {
          final reviews = (decoded['reviews'] as List? ?? [])
              .map((e) => Map<String, dynamic>.from(e as Map))
              .toList();
          final comments = (decoded['comments'] as List? ?? [])
              .map((e) => Map<String, dynamic>.from(e as Map))
              .toList();
          return {'reviews': reviews, 'comments': comments};
        }
      }
    } catch (e) {
      debugPrint('ApiService.fetchAdminModerationItems error: $e');
    }
    return {'reviews': [], 'comments': []};
  }

  static Future<bool> adminDeleteSellerReview(String reviewId) async {
    try {
      final uri =
          _getUri('/api/admin/moderation/reviews/${Uri.encodeComponent(reviewId)}');
      final res = await _http.delete(uri).timeout(const Duration(seconds: 8));
      return res.statusCode == 200;
    } catch (e) {
      debugPrint('ApiService.adminDeleteSellerReview error: $e');
      return false;
    }
  }

  static Future<bool> adminDeleteDiscussionComment(String commentId) async {
    try {
      final uri = _getUri(
          '/api/admin/moderation/comments/${Uri.encodeComponent(commentId)}');
      final res = await _http.delete(uri).timeout(const Duration(seconds: 8));
      return res.statusCode == 200;
    } catch (e) {
      debugPrint('ApiService.adminDeleteDiscussionComment error: $e');
      return false;
    }
  }

  static Future<bool> submitAbuseReport({
    required String targetType,
    required String targetId,
    required String targetLabel,
    String reportedUserId = '',
    String reportedUserName = '',
    String reportedUserEmail = '',
    required String reporterId,
    required String reporterName,
    String reporterEmail = '',
    required String category,
    required String description,
  }) async {
    try {
      final uri = _getUri('/api/reports');
      final res = await _http
          .post(
            uri,
            headers: {'Content-Type': 'application/json'},
            body: json.encode({
              'targetType': targetType,
              'targetId': targetId,
              'targetLabel': targetLabel,
              'reportedUserId': reportedUserId,
              'reportedUserName': reportedUserName,
              'reportedUserEmail': reportedUserEmail,
              'reporterId': reporterId,
              'reporterName': reporterName,
              'reporterEmail': reporterEmail,
              'category': category,
              'description': description,
            }),
          )
          .timeout(const Duration(seconds: 8));
      return res.statusCode == 201 || res.statusCode == 200;
    } catch (e) {
      debugPrint('ApiService.submitAbuseReport error: $e');
      return false;
    }
  }

  static Future<List<Map<String, dynamic>>> fetchAdminReports() async {
    try {
      final uri = _getUri('/api/admin/reports');
      final res = await _http.get(uri).timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        final decoded = json.decode(utf8.decode(res.bodyBytes));
        if (decoded is Map && decoded['reports'] is List) {
          return (decoded['reports'] as List)
              .map((e) => Map<String, dynamic>.from(e as Map))
              .toList();
        }
      }
    } catch (e) {
      debugPrint('ApiService.fetchAdminReports error: $e');
    }
    return [];
  }

  static Future<Map<String, dynamic>?> updateAdminReportStatus({
    required String reportId,
    required String status,
    String adminNote = '',
    String resolvedBy = '',
  }) async {
    try {
      final uri =
          _getUri('/api/admin/reports/${Uri.encodeComponent(reportId)}');
      final res = await _http
          .patch(
            uri,
            headers: {'Content-Type': 'application/json'},
            body: json.encode({
              'status': status,
              'adminNote': adminNote,
              'resolvedBy': resolvedBy,
            }),
          )
          .timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        final decoded = json.decode(utf8.decode(res.bodyBytes));
        if (decoded is Map && decoded['report'] is Map) {
          return Map<String, dynamic>.from(decoded['report'] as Map);
        }
      }
    } catch (e) {
      debugPrint('ApiService.updateAdminReportStatus error: $e');
    }
    return null;
  }

  /// Sends conversation history to the OpenAI-backed book advisor endpoint.
  static Future<AiChatResult> sendAiBookChatMessage(
    List<Map<String, String>> messages,
  ) async {
    try {
      final uri = _getUri('/api/ai/chat');
      final client = testHttpClient;
      const headers = {'Content-Type': 'application/json; charset=utf-8'};
      final encoded = json.encode({'messages': messages});
      final future = client != null
          ? client.post(uri, headers: headers, body: encoded)
          : _http.post(uri, headers: headers, body: encoded);
      final res = await future.timeout(const Duration(seconds: 25));

      final decoded = json.decode(utf8.decode(res.bodyBytes));
      if (res.statusCode == 200 && decoded is Map) {
        final reply = (decoded['reply'] ?? '').toString();
        final rawListings = decoded['recommendedListings'];
        final listings = <Listing>[];
        if (rawListings is List) {
          for (final item in rawListings) {
            if (item is Map<String, dynamic>) {
              listings.add(Listing.fromJson(item));
            } else if (item is Map) {
              listings.add(Listing.fromJson(Map<String, dynamic>.from(item)));
            }
          }
        }
        return AiChatResult(
          success: true,
          reply: reply,
          recommendedListings: listings,
        );
      }

      final errorMsg = (decoded is Map && decoded['error'] != null)
          ? decoded['error'].toString()
          : 'Błąd serwera (${res.statusCode}).';
      return AiChatResult(success: false, error: errorMsg);
    } catch (e) {
      debugPrint('ApiService.sendAiBookChatMessage error: $e');
      return const AiChatResult(
        success: false,
        error: 'Nie udało się połączyć z asystentem AI. Spróbuj ponownie.',
      );
    }
  }
}
