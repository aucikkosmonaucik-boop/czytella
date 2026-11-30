import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../models/listing.dart';
import '../models/user_profile.dart';
import '../models/chat_message.dart';

class ApiService {
  static const String _defaultProductionUrl =
      'https://czytella-production.up.railway.app';
  static const String _prefApiUrlKey = 'czytella_backend_api_url';
  
  // Default Railway production URL
  static String _baseUrl = _defaultProductionUrl;

  static String get baseUrl => _baseUrl;

  static Future<void> initialize() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedUrl = prefs.getString(_prefApiUrlKey);
      if (savedUrl != null && savedUrl.trim().isNotEmpty) {
        _baseUrl = savedUrl.trim();
      } else {
        _baseUrl = _defaultProductionUrl;
      }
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

  /// Checks if the backend and Railway PostgreSQL database are operational
  static Future<Map<String, dynamic>> checkDatabaseConnection() async {
    try {
      final uri = _getUri('/api/db-check');
      final res = await http.get(uri).timeout(const Duration(seconds: 8));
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
      final res = await http.get(uri).timeout(const Duration(seconds: 8));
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
      final res = await http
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
      final res = await http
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

  /// Fetch a single listing by ID from the PostgreSQL database
  static Future<Listing?> fetchListingById(String id) async {
    try {
      final uri = _getUri('/api/listings/$id');
      final res = await http.get(uri).timeout(const Duration(seconds: 8));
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
      final res = await http.post(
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
      final res = await http.put(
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
      final res = await http.delete(uri).timeout(const Duration(seconds: 8));
      return res.statusCode == 200;
    } catch (e) {
      debugPrint('ApiService.deleteListing error: $e');
      return false;
    }
  }
  /// Fetch user profile by email from PostgreSQL backend
  static Future<UserProfile?> fetchUserProfile(String email) async {
    try {
      final cleanEmail = Uri.encodeComponent(email.trim().toLowerCase());
      final uri = _getUri('/api/users/$cleanEmail');
      final res = await http.get(uri).timeout(const Duration(seconds: 8));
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
      final res = await http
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
      final res = await http.get(uri).timeout(const Duration(seconds: 8));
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
      final res = await http.post(uri).timeout(const Duration(seconds: 8));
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
      final res = await http.delete(uri).timeout(const Duration(seconds: 8));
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
      final res = await http.get(uri).timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        return json.decode(utf8.decode(res.bodyBytes));
      }
    } catch (e) {
      debugPrint('ApiService.fetchAdminStats error: $e');
    }
    return {};
  }

  // ── Chat & Messages API ────────────────────────────────────────────────────

  /// Fetch all conversations and messages for the logged-in user
  static Future<List<ChatConversation>> fetchConversations(String userId) async {
    try {
      final cleanId = Uri.encodeQueryComponent(userId);
      final uri = _getUri('/api/conversations?userId=$cleanId');
      final res = await http.get(uri).timeout(const Duration(seconds: 8));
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
    return [];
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
      final res = await http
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
      final res = await http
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

  /// Update an exchange proposal status on the backend
  static Future<bool> updateProposalStatus(
      String conversationId, String proposalId, ProposalStatus status) async {
    try {
      final uri =
          _getUri('/api/conversations/$conversationId/proposals/$proposalId');
      final res = await http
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
      final res = await http.delete(uri).timeout(const Duration(seconds: 8));
      return res.statusCode == 200;
    } catch (e) {
      debugPrint('ApiService.deleteConversation error: $e');
      return false;
    }
  }
}
