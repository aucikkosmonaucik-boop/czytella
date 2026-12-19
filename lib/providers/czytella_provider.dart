import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/book.dart';
import '../models/user_book.dart';
import '../models/wishlist_book.dart';
import '../models/listing.dart';
import '../models/chat_message.dart';
import '../models/user_profile.dart';
import '../models/app_notification.dart';
import '../models/order.dart';
import '../models/login_history_entry.dart';
import '../models/followed_seller.dart';
import '../services/api_service.dart';
import '../services/chat_sse_client.dart';
import '../services/content_filter_service.dart';
import '../services/distance_service.dart';
import '../services/google_customer_reviews_js.dart';
import '../services/push_notification_service.dart';
import '../services/sample_data.dart';
import '../widgets/in_app_notification_banner.dart';

class CzytellaProvider with ChangeNotifier {
  // Current user location
  String _currentCity = 'Warszawa';
  double _userLatitude = 52.2297;
  double _userLongitude = 21.0122;

  // User Profile & Authentication
  UserProfile? _currentUser;
  UserProfile? get currentUser => _currentUser;
  bool get isAuthenticated => _currentUser != null;
  bool get isAdmin => _currentUser?.isSuperAdmin ?? false;
  bool get isBlocked => _currentUser?.isBlocked ?? false;

  // Theme Mode (Light / Dark / System)
  ThemeMode _themeMode = ThemeMode.system;
  ThemeMode get themeMode => _themeMode;

  void setThemeMode(ThemeMode mode) {
    if (_themeMode == mode) return;
    _themeMode = mode;
    notifyListeners();
    _saveThemeMode(mode);
  }

  void toggleTheme() {
    if (_themeMode == ThemeMode.dark) {
      setThemeMode(ThemeMode.light);
    } else {
      setThemeMode(ThemeMode.dark);
    }
  }

  Future<void> _saveThemeMode(ThemeMode mode) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('czytella_theme_mode', mode.name);
    } catch (_) {}
  }

  // Data lists
  List<Listing> _listings = [];
  List<UserBook> _userBooks = SampleData.getInitialUserBooks();
  List<WishlistBook> _wishlist = SampleData.getInitialWishlist();
  List<ChatConversation> _conversations = SampleData.getInitialConversations();
  List<AppNotification> _notifications = [];
  Set<String> _readNotificationIds = {};
  Map<String, int> _readConversationIncomingCounts = {};
  List<CartItem> _cartItems = [];
  List<MarketplaceOrder> _orders = [];
  List<MarketplaceOrder> _sellerOrders = [];
  List<String> _recentlyViewedListingIds = [];
  Set<String> _biddedAuctionIds = {};
  List<FollowedSeller> _followedSellers = [];
  bool _hasLoadedNotificationsOnce = false;
  static const int maxRecentlyViewedCount = 20;

  // Filter state
  String _searchQuery = '';
  String? _selectedCityFilter; // null = all
  double? _radiusFilterKm; // e.g. 5.0 for "w promieniu 5 km"
  ListingType? _typeFilter; // null = all
  String? _categoryFilter;
  String _sortBy = 'distance'; // 'distance', 'newest', 'price'

  bool _isInitialized = false;
  Timer? _autoSyncTimer;
  int _syncTick = 0;
  bool _hasCompletedInitialConversationSync = false;
  String? _activeConversationId;
  String? _selectedChatConversationId;
  final Set<String> _syncedConversationIds = {};
  ChatSseConnection? _chatSseConnection;
  String? _chatSseUserId;
  bool _isChatSseConnected = false;
  bool _sessionExpired = false;

  bool get sessionExpired => _sessionExpired;
  final StreamController<InAppNotificationItem> _inAppNotificationController =
      StreamController<InAppNotificationItem>.broadcast();

  Stream<InAppNotificationItem> get inAppNotifications =>
      _inAppNotificationController.stream;
  String? get selectedChatConversationId => _selectedChatConversationId;

  void setActiveConversationId(String? id) {
    _activeConversationId = id;
    if (id != null) {
      markConversationAsRead(id);
    }
  }

  void selectChatConversation(String? id) {
    if (_selectedChatConversationId == id) return;
    _selectedChatConversationId = id;
    notifyListeners();
  }

  void emitInAppNotification(InAppNotificationItem item) {
    if (!_inAppNotificationController.isClosed) {
      _inAppNotificationController.add(item);
    }
  }

  String get _userScope => _currentUser?.id ?? 'guest';
  String get _userBooksPrefKey => 'czytella_user_books_$_userScope';
  String get _wishlistPrefKey => 'czytella_wishlist_$_userScope';
  String get _readNotificationsPrefKey => 'czytella_read_notifications_$_userScope';
  String get _readChatsPrefKey => 'czytella_read_chats_$_userScope';
  String get _cartPrefKey => 'czytella_cart_$_userScope';
  String get _viewHistoryPrefKey => 'czytella_view_history_$_userScope';
  String get _biddedAuctionsPrefKey => 'czytella_bidded_auctions_$_userScope';
  String get _followedSellersPrefKey => 'czytella_followed_sellers_$_userScope';

  CzytellaProvider({bool? autoSync}) {
    ApiService.onUnauthorized = _handleUnauthorized;
    _loadInitialData();
    final shouldAutoSync = autoSync ?? !_isTestMode();
    if (shouldAutoSync) {
      PushNotificationService.instance.onNotificationReceived = () {
        loadNotifications();
        loadOrders();
        if (_currentUser != null) {
          _syncConversationsWithBackend();
        }
      };
      _startAutoSync();
    }
  }

  static bool _isTestMode() {
    try {
      final bindingName = WidgetsBinding.instance.runtimeType.toString();
      return bindingName.contains('Test');
    } catch (_) {
      return false;
    }
  }

  void _startAutoSync() {
    _autoSyncTimer?.cancel();
    // Poll backend chat every 10s as fallback when SSE is disconnected (or every 60s as safety net),
    // and listings every 20s in the background.
    _autoSyncTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      _syncTick++;
      if (_currentUser != null) {
        if (!_sessionExpired) {
          if (!_isChatSseConnected || _syncTick % 6 == 0) {
            _syncConversationsWithBackend();
          }
          loadOrders();
        }
      }
      if (_syncTick % 2 == 0) {
        _syncWithBackendListings();
        if (_currentUser != null) {
          loadNotifications();
        }
      }
    });
  }

  void _handleUnauthorized() {
    if (_currentUser == null || _sessionExpired) return;
    _sessionExpired = true;
    _stopChatSse();
    unawaited(ApiService.clearAuthToken());
    notifyListeners();
  }

  void _startChatSse() {
    if (_isTestMode()) return;
    final user = _currentUser;
    if (user == null || _sessionExpired || !ApiService.hasAuthToken) {
      _stopChatSse();
      return;
    }
    if (_chatSseConnection != null && _chatSseUserId == user.id) return;
    _stopChatSse();
    _chatSseUserId = user.id;
    _chatSseConnection = createChatSseConnection(
      ApiService.getChatStreamUri(user.id),
      onEvent: _handleChatSseEvent,
      onConnectionChange: (connected) {
        _isChatSseConnected = connected;
      },
      onUnauthorized: _handleUnauthorized,
    );
  }

  void _stopChatSse() {
    _chatSseConnection?.close();
    _chatSseConnection = null;
    _chatSseUserId = null;
    _isChatSseConnected = false;
  }

  /// Called when the mobile app returns from background to foreground.
  /// Re-establishes the SSE stream (which Android may have suspended) and syncs chat.
  void onAppResumed() {
    if (_currentUser == null || _sessionExpired) return;
    _stopChatSse();
    _startChatSse();
    unawaited(_syncConversationsWithBackend());
  }

  void _handleChatSseEvent(ChatSseEvent sseEvent) {
    if (_currentUser == null) return;
    if (sseEvent.event == 'new_message') {
      final convId = sseEvent.data['conversationId']?.toString();
      final rawMsg = sseEvent.data['message'];
      if (convId == null || convId.isEmpty || rawMsg is! Map) return;

      final convIdx = _conversations.indexWhere((c) => c.id == convId);
      if (convIdx == -1) {
        // Brand-new conversation started by another user — fetch full metadata
        unawaited(_syncConversationsWithBackend());
        return;
      }

      final msgMap = Map<String, dynamic>.from(rawMsg);
      final incomingMsg = ChatMessage.fromJson({
        ...msgMap,
        'isMe': msgMap['senderId'] == _currentUser!.id,
      });

      final conv = _conversations[convIdx];
      if (conv.messages.any((m) => m.id == incomingMsg.id)) {
        return;
      }

      _syncedConversationIds.add(convId);
      final updatedMessages = List<ChatMessage>.from(conv.messages)
        ..add(incomingMsg);

      final isActive = convId == _activeConversationId;
      int nextUnread = conv.unreadCount;
      if (!incomingMsg.isMe) {
        if (isActive) {
          nextUnread = 0;
          final totalIncoming =
              updatedMessages.where((m) => !m.isMe).length;
          _readConversationIncomingCounts[convId] = totalIncoming;
          unawaited(_saveReadConversationCounts());
          unawaited(ApiService.markConversationRead(convId, _currentUser!.id));
        } else {
          nextUnread = conv.unreadCount + 1;
          if (!_inAppNotificationController.isClosed) {
            _inAppNotificationController.add(InAppNotificationItem(
              id: incomingMsg.id.isNotEmpty
                  ? incomingMsg.id
                  : '${conv.id}_${updatedMessages.length}',
              title: conv.otherUserName,
              subtitle: conv.bookTitle.isNotEmpty ? conv.bookTitle : null,
              body: incomingMsg.proposal != null
                  ? 'Propozycja wymiany: ${incomingMsg.proposal!.offeredBookTitle}'
                  : (incomingMsg.text.isNotEmpty
                      ? incomingMsg.text
                      : 'Nowa wiadomość'),
              avatarUrl: conv.otherUserAvatarUrl,
              conversationId: conv.id,
              type: 'chat',
            ));
          }
        }
      }

      _conversations[convIdx] = conv.copyWith(
        messages: updatedMessages,
        updatedAt: incomingMsg.timestamp,
        unreadCount: nextUnread,
      );
      notifyListeners();
    } else if (sseEvent.event == 'proposal_updated') {
      final convId = sseEvent.data['conversationId']?.toString();
      final proposalId = sseEvent.data['proposalId']?.toString();
      final statusStr = sseEvent.data['status']?.toString();
      if (convId == null || proposalId == null || statusStr == null) return;

      final convIdx = _conversations.indexWhere((c) => c.id == convId);
      if (convIdx == -1) return;

      final newStatus = ProposalStatus.values.firstWhere(
        (e) => e.name == statusStr,
        orElse: () => ProposalStatus.pending,
      );
      final conv = _conversations[convIdx];
      final updatedMessages = conv.messages.map((m) {
        if (m.proposal != null && m.proposal!.id == proposalId) {
          return ChatMessage(
            id: m.id,
            senderId: m.senderId,
            senderName: m.senderName,
            text: m.text,
            timestamp: m.timestamp,
            isMe: m.isMe,
            proposal: m.proposal!.copyWith(status: newStatus),
          );
        }
        return m;
      }).toList();
      _conversations[convIdx] = conv.copyWith(messages: updatedMessages);
      notifyListeners();
    } else if (sseEvent.event == 'messages_read') {
      final convId = sseEvent.data['conversationId']?.toString();
      final readerId = sseEvent.data['readerId']?.toString();
      if (convId == null || readerId == null || readerId == _currentUser!.id) {
        return;
      }
      final convIdx = _conversations.indexWhere((c) => c.id == convId);
      if (convIdx == -1) return;
      final conv = _conversations[convIdx];
      bool changed = false;
      final updatedMessages = conv.messages.map((m) {
        if (m.isMe && (!m.isRead || !m.isDelivered)) {
          changed = true;
          return m.copyWith(isDelivered: true, isRead: true);
        }
        return m;
      }).toList();
      if (changed) {
        _conversations[convIdx] = conv.copyWith(messages: updatedMessages);
        notifyListeners();
      }
    }
  }

  @override
  void dispose() {
    if (ApiService.onUnauthorized == _handleUnauthorized) {
      ApiService.onUnauthorized = null;
    }
    _autoSyncTimer?.cancel();
    _stopChatSse();
    _inAppNotificationController.close();
    super.dispose();
  }

  // Getters
  bool get isInitialized => _isInitialized;
  String get currentCity => _currentCity;
  double get userLatitude => _userLatitude;
  double get userLongitude => _userLongitude;

  List<Listing> get allListings => _listings;
  List<Listing> get favoritedListings =>
      _listings.where((l) => l.isFavorited).toList();
  List<Listing> get recentlyViewedListings {
    final result = <Listing>[];
    for (final id in _recentlyViewedListingIds) {
      final idx = _listings.indexWhere((l) => l.id == id);
      if (idx != -1) {
        result.add(_listings[idx]);
      }
    }
    return result;
  }

  List<FollowedSeller> get followedSellers =>
      List.unmodifiable(_followedSellers);

  bool isFollowingSeller(String sellerId) =>
      sellerId.isNotEmpty &&
      _followedSellers.any((s) => s.sellerId == sellerId);

  List<Listing> listingsBySeller(String sellerId) =>
      _listings.where((l) => l.sellerId == sellerId).toList();
  List<Listing> get userListings =>
      _listings.where((l) => l.isUserListing).toList();

  /// Auctions in which the current user participates as a bidder/winner.
  List<Listing> get myParticipatingAuctions {
    final userId = _currentUser?.id;
    final items = _listings.where((l) {
      if (!l.isAuction) return false;
      if (l.isUserListing || (userId != null && l.sellerId == userId)) {
        return false;
      }
      final isHighestBidder = userId != null && l.highestBidderId == userId;
      final hasPlacedBid = _biddedAuctionIds.contains(l.id);
      return isHighestBidder || hasPlacedBid;
    }).toList();

    int priority(Listing l) {
      final isWinner = userId != null &&
          l.isAuctionEnded &&
          l.highestBidderId == userId &&
          l.auctionStatus != 'sold';
      if (isWinner) return 0;
      if (l.isAuctionActive) return 1;
      return 2;
    }

    items.sort((a, b) {
      final pa = priority(a);
      final pb = priority(b);
      if (pa != pb) return pa.compareTo(pb);
      final ea = a.auctionEndsAt;
      final eb = b.auctionEndsAt;
      if (ea != null && eb != null) return ea.compareTo(eb);
      return b.createdAt.compareTo(a.createdAt);
    });
    return items;
  }

  /// Auctions created by the current user (seller perspective).
  List<Listing> get mySellerAuctions {
    final items = userListings.where((l) => l.isAuction).toList();
    items.sort((a, b) {
      if (a.isAuctionActive != b.isAuctionActive) {
        return a.isAuctionActive ? -1 : 1;
      }
      final ea = a.auctionEndsAt;
      final eb = b.auctionEndsAt;
      if (ea != null && eb != null) return ea.compareTo(eb);
      return b.createdAt.compareTo(a.createdAt);
    });
    return items;
  }
  List<UserBook> get userBooks => _userBooks;
  List<WishlistBook> get wishlist => _wishlist;
  List<ChatConversation> get conversations => _conversations;

  String get searchQuery => _searchQuery;
  String? get selectedCityFilter => _selectedCityFilter;
  double? get radiusFilterKm => _radiusFilterKm;
  ListingType? get typeFilter => _typeFilter;
  String? get categoryFilter => _categoryFilter;
  String get sortBy => _sortBy;

  static const String otherGenreLabel = 'Inne / Brak gatunku';

  static const List<String> allCanonicalGenres = [
    'Biografia / Reportaż',
    'Dla dzieci i młodzieży',
    'Ekonomia i prawo',
    'Fantasy / Fantastyka',
    'Historyczna',
    'Hobby i dom',
    'Horror / Groza',
    'Klasyka',
    'Komiks / Manga',
    'Kryminał / Thriller',
    'Kuchnia i kulinaria',
    'Literatura piękna',
    'Podróże i przygoda',
    'Podręczniki i języki',
    'Poezja / Dramat',
    'Popularnonaukowa / Nauka',
    'Poradniki i psychologia',
    'Religia i filozofia',
    'Romans / Obyczajowa',
    'Satyra i humor',
    'Sci-Fi',
    'Sztuka i kultura',
    'Zdrowie i sport',
  ];

  /// Normalizes raw book category strings into canonical genre labels so that
  /// variants like "Powieść Fantasy", "Fantastyka", and "Fantasy" group together.
  static Set<String> extractCanonicalGenres(List<String> rawCategories) {
    final genres = <String>{};
    for (final raw in rawCategories) {
      final parts = raw.split(RegExp(r'[/,;]+'));
      for (final part in parts) {
        final trimmed = part.trim();
        if (trimmed.isEmpty) continue;
        final lower = trimmed.toLowerCase();

        if (lower == 'general' || lower == 'inne') continue;

        if (lower.contains('sci-fi') ||
            lower.contains('scifi') ||
            lower.contains('science fiction') ||
            lower.contains('fantastyka naukow') ||
            lower.contains('fantastycznonaukow')) {
          genres.add('Sci-Fi');
        } else if (lower.contains('fantasy') ||
            lower.contains('fantazy') ||
            lower.contains('fantastyk')) {
          genres.add('Fantasy / Fantastyka');
        } else if (lower.contains('krymina') ||
            lower.contains('thriller') ||
            lower.contains('sensacj') ||
            lower.contains('detektyw') ||
            lower.contains('crime') ||
            lower.contains('mystery')) {
          genres.add('Kryminał / Thriller');
        } else if (lower.contains('horror') || lower.contains('groz')) {
          genres.add('Horror / Groza');
        } else if (lower.contains('klasyk') ||
            lower.contains('classic') ||
            lower.contains('dystopi')) {
          genres.add('Klasyka');
        } else if (lower.contains('romans') ||
            lower.contains('romantyczn') ||
            lower.contains('romance') ||
            lower.contains('obyczaj')) {
          genres.add('Romans / Obyczajowa');
        } else if (lower.contains('histor')) {
          genres.add('Historyczna');
        } else if (lower.contains('biograf') ||
            lower.contains('reportaż') ||
            lower.contains('reportaz') ||
            lower.contains('non-fiction') ||
            lower.contains('nonfiction') ||
            lower.contains('faktu') ||
            lower.contains('dokument')) {
          genres.add('Biografia / Reportaż');
        } else if (lower.contains('dziec') ||
            lower.contains('młodzież') ||
            lower.contains('mlodziez') ||
            lower.contains('young adult') ||
            lower.contains('juvenile')) {
          genres.add('Dla dzieci i młodzieży');
        } else if (lower.contains('ekonom') ||
            lower.contains('finans') ||
            lower.contains('prawo') ||
            lower.contains('prawn') ||
            lower.contains('marketing') ||
            lower.contains('zarządzan') ||
            lower.contains('zarzadzan') ||
            lower.contains('economics') ||
            lower.contains('law')) {
          genres.add('Ekonomia i prawo');
        } else if (lower.contains('podręcznik') ||
            lower.contains('podrecznik') ||
            lower.contains('słownik') ||
            lower.contains('slownik') ||
            lower.contains('język') ||
            lower.contains('jezyk') ||
            lower.contains('lektur') ||
            lower.contains('repetytor') ||
            lower.contains('textbook') ||
            lower.contains('language')) {
          genres.add('Podręczniki i języki');
        } else if (lower.contains('popularnonauk') ||
            lower.contains('nauk') ||
            lower.contains('fizyk') ||
            lower.contains('biolog') ||
            lower.contains('matemat') ||
            lower.contains('astronom') ||
            lower.contains('technik') ||
            lower.contains('informat') ||
            lower.contains('programow') ||
            lower == 'science') {
          genres.add('Popularnonaukowa / Nauka');
        } else if (lower.contains('podróż') ||
            lower.contains('podroz') ||
            lower.contains('przewodnik') ||
            lower.contains('przygod') ||
            lower.contains('travel') ||
            lower.contains('adventure')) {
          genres.add('Podróże i przygoda');
        } else if (lower.contains('kuchn') ||
            lower.contains('kulinar') ||
            lower.contains('przepis') ||
            lower.contains('gotowan') ||
            lower.contains('cooking') ||
            lower.contains('cookbook')) {
          genres.add('Kuchnia i kulinaria');
        } else if (lower.contains('sztuk') ||
            lower.contains('muzyk') ||
            lower.contains('film') ||
            lower.contains('teatr') ||
            lower.contains('fotograf') ||
            lower.contains('architektur') ||
            lower.contains('music') ||
            lower == 'art') {
          genres.add('Sztuka i kultura');
        } else if (lower.contains('relig') ||
            lower.contains('duchow') ||
            lower.contains('filozof') ||
            lower.contains('teolog') ||
            lower.contains('bibl') ||
            lower.contains('philosophy') ||
            lower.contains('religion')) {
          genres.add('Religia i filozofia');
        } else if (lower.contains('zdrow') ||
            lower.contains('sport') ||
            lower.contains('fitness') ||
            lower.contains('diet') ||
            lower.contains('medycz') ||
            lower.contains('health')) {
          genres.add('Zdrowie i sport');
        } else if (lower.contains('satyr') ||
            lower.contains('humor') ||
            lower.contains('komedi') ||
            lower.contains('comedy')) {
          genres.add('Satyra i humor');
        } else if (lower.contains('hobby') ||
            lower.contains('ogród') ||
            lower.contains('ogrod') ||
            lower.contains('majsterk') ||
            lower.contains('rękodzieł') ||
            lower.contains('rekodziel') ||
            lower.contains('zwierzęt') ||
            lower.contains('zwierzet')) {
          genres.add('Hobby i dom');
        } else if (lower.contains('poradnik') ||
            lower.contains('psycholog') ||
            lower.contains('rozwój') ||
            lower.contains('rozwoj') ||
            lower.contains('self-help') ||
            lower.contains('biznes') ||
            lower.contains('edukac')) {
          genres.add('Poradniki i psychologia');
        } else if (lower.contains('poezj') ||
            lower.contains('wiersz') ||
            lower.contains('dramat') ||
            lower.contains('poetry')) {
          genres.add('Poezja / Dramat');
        } else if (lower.contains('komiks') ||
            lower.contains('manga') ||
            lower.contains('graphic novel')) {
          genres.add('Komiks / Manga');
        } else if (lower.contains('literatura') || lower == 'fiction') {
          genres.add('Literatura piękna');
        } else {
          genres.add(trimmed);
        }
      }
    }
    return genres;
  }

  /// Returns unique book genres/categories sorted alphabetically with listing counts.
  /// Listings without any recognized genre (empty or only "General"/"Inne") are
  /// grouped under [otherGenreLabel] at the end of the list.
  Map<String, int> get availableCategoryCounts {
    final counts = <String, int>{};
    for (final listing in _listings) {
      final canonicalGenres = extractCanonicalGenres(listing.book.categories);
      if (canonicalGenres.isEmpty) {
        counts[otherGenreLabel] = (counts[otherGenreLabel] ?? 0) + 1;
      } else {
        for (final genre in canonicalGenres) {
          counts[genre] = (counts[genre] ?? 0) + 1;
        }
      }
    }
    final sortedKeys = counts.keys.toList()
      ..sort((a, b) {
        if (a == otherGenreLabel) return 1;
        if (b == otherGenreLabel) return -1;
        return a.toLowerCase().compareTo(b.toLowerCase());
      });
    return {for (final k in sortedKeys) k: counts[k]!};
  }

  /// Returns all canonical book genres (plus any custom genres present in
  /// active listings and [otherGenreLabel]) with their current listing counts.
  Map<String, int> get allGenreCounts {
    final active = availableCategoryCounts;
    final counts = <String, int>{
      for (final genre in allCanonicalGenres) genre: active[genre] ?? 0,
      otherGenreLabel: active[otherGenreLabel] ?? 0,
    };
    for (final entry in active.entries) {
      counts.putIfAbsent(entry.key, () => entry.value);
    }
    final sortedKeys = counts.keys.toList()
      ..sort((a, b) {
        if (a == otherGenreLabel) return 1;
        if (b == otherGenreLabel) return -1;
        return a.toLowerCase().compareTo(b.toLowerCase());
      });
    return {for (final k in sortedKeys) k: counts[k]!};
  }

  int get totalUnreadChats =>
      _conversations.fold(0, (sum, conv) => sum + conv.unreadCount);
  List<AppNotification> get notifications => _notifications;
  int get unreadNotificationsCount =>
      _notifications.where((n) => !n.isRead).length;
  List<CartItem> get cartItems => List.unmodifiable(_cartItems);
  int get cartItemCount => _cartItems.length;
  double get cartItemsTotal =>
      _cartItems.fold(0.0, (sum, item) => sum + item.price);
  List<MarketplaceOrder> get orders => List.unmodifiable(_orders);
  List<MarketplaceOrder> get sellerOrders =>
      List.unmodifiable(_sellerOrders.where((o) => !o.sellerOrderCleared));
  List<MarketplaceOrder> get sellerDisputeOrders => List.unmodifiable(
        _sellerOrders.where((o) =>
            !o.sellerDisputeCleared &&
            (o.issueStatus != null || o.returnStatus != null)),
      );
  List<MarketplaceOrder> get sellerSettlementOrders =>
      List.unmodifiable(_sellerOrders.where((o) => !o.sellerSettlementCleared));
  int get pendingSellerActionsCount => _sellerOrders
      .where((o) =>
          (!o.sellerOrderCleared && o.status == 'paid') ||
          (!o.sellerDisputeCleared &&
              (o.returnStatus == 'requested' || o.issueStatus == 'open')))
      .length;

  bool isInCart(String listingId) =>
      _cartItems.any((e) => e.listingId == listingId);

  bool canAddToCart(Listing listing) {
    if (listing.type == ListingType.exchange) return false;
    if (listing.isUserListing) return false;
    if (_currentUser != null && listing.sellerId == _currentUser!.id) {
      return false;
    }
    if (listing.isAuction) {
      if (listing.auctionStatus == 'sold') return false;
      final isWinner = listing.isAuctionEnded &&
          _currentUser != null &&
          listing.highestBidderId == _currentUser!.id;
      final canBuyNow =
          listing.isAuctionActive && (listing.buyNowPrice ?? 0) > 0;
      return isWinner || canBuyNow;
    }
    if ((listing.price ?? 0) <= 0) return false;
    return true;
  }

  // Filtered listings logic
  List<Listing> get filteredListings {
    var result = List<Listing>.from(_listings);

    // 1. Text Search Filter (Title, Author, ISBN, Categories)
    if (_searchQuery.trim().isNotEmpty) {
      final query = _searchQuery.toLowerCase().trim();
      result = result.where((item) {
        final title = item.book.title.toLowerCase();
        final author = item.book.author.toLowerCase();
        final isbn = item.book.isbn.toLowerCase();
        final categories = item.book.categories.join(' ').toLowerCase();
        return title.contains(query) ||
            author.contains(query) ||
            isbn.contains(query) ||
            categories.contains(query);
      }).toList();
    }

    // 2. City Filter (exact city match)
    if (_selectedCityFilter != null &&
        _selectedCityFilter != 'Wszystkie' &&
        _selectedCityFilter!.isNotEmpty) {
      result = result.where((item) {
        return item.city.toLowerCase() == _selectedCityFilter!.toLowerCase();
      }).toList();
    }

    // 3. Radius Filter ("w promieniu 5 km", 10 km, etc.)
    if (_radiusFilterKm != null) {
      if (DistanceService.isForeignCity(_currentCity)) {
        result = [];
      } else {
        result = result.where((item) {
          if (DistanceService.isForeignCity(item.city)) return false;
          final dist = DistanceService.calculateDistanceKm(
            lat1: _userLatitude,
            lon1: _userLongitude,
            lat2: item.latitude,
            lon2: item.longitude,
          );
          return dist <= _radiusFilterKm!;
        }).toList();
      }
    }

    // 4. Offer Type Filter (exchange / sale / auction)
    if (_typeFilter != null) {
      result = result.where((item) {
        if (_typeFilter == ListingType.exchange) {
          return item.type == ListingType.exchange ||
              item.type == ListingType.both;
        } else if (_typeFilter == ListingType.sale) {
          return item.type == ListingType.sale || item.type == ListingType.both;
        } else if (_typeFilter == ListingType.auction) {
          return item.type == ListingType.auction;
        }
        return true;
      }).toList();
    }

    // 5. Category Filter
    if (_categoryFilter != null && _categoryFilter!.isNotEmpty) {
      final filterLower = _categoryFilter!.toLowerCase();
      result = result.where((item) {
        final canonical = extractCanonicalGenres(item.book.categories);
        if (filterLower == otherGenreLabel.toLowerCase()) {
          return canonical.isEmpty;
        }
        if (canonical.any((g) => g.toLowerCase() == filterLower)) {
          return true;
        }
        return item.book.categories.any((c) =>
            c.toLowerCase().contains(filterLower));
      }).toList();
    }

    // 6. Sorting
    result.sort((a, b) {
      if (_sortBy == 'distance') {
        final distA = DistanceService.calculateDistanceKm(
          lat1: _userLatitude,
          lon1: _userLongitude,
          lat2: a.latitude,
          lon2: a.longitude,
        );
        final distB = DistanceService.calculateDistanceKm(
          lat1: _userLatitude,
          lon1: _userLongitude,
          lat2: b.latitude,
          lon2: b.longitude,
        );
        return distA.compareTo(distB);
      } else if (_sortBy == 'newest') {
        return b.createdAt.compareTo(a.createdAt);
      } else if (_sortBy == 'price') {
        final priceA = a.price ?? 0;
        final priceB = b.price ?? 0;
        return priceA.compareTo(priceB);
      }
      return 0;
    });

    return result;
  }

  // Calculate distance for a listing
  double getDistanceFromUser(Listing listing) {
    return DistanceService.calculateDistanceKm(
      lat1: _userLatitude,
      lon1: _userLongitude,
      lat2: listing.latitude,
      lon2: listing.longitude,
    );
  }

  // Matches between community listings and wishlist items
  List<Listing> getMatchesForWishlist(WishlistBook wish) {
    return _listings.where((l) {
      if (wish.isbn != null && wish.isbn!.isNotEmpty && l.book.isbn.isNotEmpty) {
        if (l.book.isbn.replaceAll(RegExp(r'[-\s]'), '') ==
            wish.isbn!.replaceAll(RegExp(r'[-\s]'), '')) {
          return true;
        }
      }
      final wishTitle = wish.title.toLowerCase().trim();
      final listTitle = l.book.title.toLowerCase().trim();
      return listTitle.contains(wishTitle) || wishTitle.contains(listTitle);
    }).toList();
  }

  // --- ACTIONS & MUTATIONS ---

  void setUserLocation({
    required String cityName,
    required double latitude,
    required double longitude,
  }) {
    _currentCity = cityName;
    _userLatitude = latitude;
    _userLongitude = longitude;
    notifyListeners();
    _saveState();
  }

  void setSearchQuery(String query) {
    _searchQuery = query;
    notifyListeners();
  }

  void setCityFilter(String? city) {
    _selectedCityFilter = city;
    notifyListeners();
  }

  void setRadiusFilter(double? radiusKm) {
    _radiusFilterKm = radiusKm;
    notifyListeners();
  }

  void setTypeFilter(ListingType? type) {
    _typeFilter = type;
    notifyListeners();
  }

  void setCategoryFilter(String? category) {
    _categoryFilter = category;
    notifyListeners();
  }

  void setSortBy(String sort) {
    _sortBy = sort;
    notifyListeners();
  }

  void resetFilters() {
    _searchQuery = '';
    _selectedCityFilter = null;
    _radiusFilterKm = null;
    _typeFilter = null;
    _categoryFilter = null;
    _sortBy = 'distance';
    notifyListeners();
  }

  // User Books (Tab 1)
  void addUserBook(UserBook userBook) {
    final mod = ContentFilterService.checkFields(
      [userBook.book.title, userBook.book.author, userBook.book.description, userBook.preferredExchangeGenres],
      imageUrls: [userBook.book.coverUrl],
    );
    if (!mod.isAllowed) return;
    _userBooks.insert(0, userBook);
    notifyListeners();
    _saveState();
  }

  void removeUserBook(String id) {
    final index = _userBooks.indexWhere((b) => b.id == id);
    if (index != -1) {
      final ub = _userBooks[index];
      if (ub.isListed) {
        final listIdx = _listings.indexWhere((l) =>
            l.book.id == ub.book.id ||
            l.book.title.trim().toLowerCase() ==
                ub.book.title.trim().toLowerCase());
        if (listIdx != -1) {
          final removed = _listings.removeAt(listIdx);
          ApiService.deleteListing(removed.id);
        }
      }
      _userBooks.removeAt(index);
      notifyListeners();
      _saveState();
    }
  }

  void publishUserBookAsListing(
    UserBook userBook, {
    required double? price,
    required ListingType type,
    String? exchangePreferences,
    String? district,
  }) {
    // 1. Mark as listed in shelf
    final index = _userBooks.indexWhere((b) => b.id == userBook.id);
    if (index != -1) {
      final userBookType = type == ListingType.exchange
          ? UserBookType.forExchange
          : type == ListingType.sale
              ? UserBookType.forSale
              : type == ListingType.auction
                  ? UserBookType.auction
                  : UserBookType.both;
      _userBooks[index] = _userBooks[index].copyWith(
        isListed: true,
        price: price,
        type: userBookType,
        preferredExchangeGenres: exchangePreferences,
      );
    }

    final isAuction = type == ListingType.auction;

    // 2. Add to marketplace listings
    final newListing = Listing(
      id: 'listing_user_${DateTime.now().millisecondsSinceEpoch}',
      book: userBook.book,
      sellerId: _currentUser?.id ?? 'current_user',
      sellerName: _currentUser?.name ?? 'Ja (Moje konto)',
      sellerAvatarUrl: _currentUser?.avatarUrl,
      sellerRating: _currentUser?.rating ?? 5.0,
      completedExchangesCount: _currentUser?.completedExchanges ?? 3,
      city: _currentCity,
      district: district ?? 'Moja lokalizacja',
      latitude: _userLatitude,
      longitude: _userLongitude,
      type: type,
      price: price,
      originalPrice: userBook.originalPrice,
      exchangePreferences: exchangePreferences,
      isUserListing: _currentUser != null,
      startingPrice: isAuction ? price : null,
      minBidIncrement: isAuction ? userBook.minBidIncrement : 5.0,
      buyNowPrice: isAuction ? userBook.buyNowPrice : null,
      auctionEndsAt: isAuction
          ? DateTime.now().add(Duration(days: userBook.auctionDurationDays))
          : null,
      rarityNote: isAuction ? userBook.rarityNote : null,
      auctionStatus: isAuction ? 'active' : null,
    );

    _listings.insert(0, newListing);
    notifyListeners();
    _saveState();
    ApiService.createListing(newListing);
  }

  void createDirectListing({
    required Book book,
    required ListingType type,
    required double? price,
    String? exchangePreferences,
    String? district,
    String? city,
    double? latitude,
    double? longitude,
    double? startingPrice,
    double minBidIncrement = 5.0,
    double? buyNowPrice,
    DateTime? auctionEndsAt,
    String? rarityNote,
    int quantity = 1,
  }) {
    final mod = ContentFilterService.checkFields(
      [
        book.title,
        book.author,
        book.description,
        exchangePreferences,
        rarityNote,
        city,
        district,
      ],
      imageUrls: [book.coverUrl],
    );
    if (!mod.isAllowed) return;

    final effectiveCity =
        (city != null && city.trim().isNotEmpty) ? city.trim() : _currentCity;
    double lat = latitude ?? _userLatitude;
    double lon = longitude ?? _userLongitude;
    if (city != null && city.trim().isNotEmpty && latitude == null) {
      final found = DistanceService.findCityByNameOrNull(city);
      if (found != null) {
        lat = found.latitude;
        lon = found.longitude;
      }
    }

    // Add to user shelf
    final userBook = UserBook(
      id: 'ub_${DateTime.now().millisecondsSinceEpoch}',
      book: book,
      type: type == ListingType.exchange
          ? UserBookType.forExchange
          : type == ListingType.sale
              ? UserBookType.forSale
              : type == ListingType.auction
                  ? UserBookType.auction
                  : UserBookType.both,
      price: type == ListingType.auction ? (startingPrice ?? price) : price,
      isListed: true,
      preferredExchangeGenres: exchangePreferences,
      minBidIncrement: type == ListingType.auction ? minBidIncrement : 5.0,
      buyNowPrice: type == ListingType.auction ? buyNowPrice : null,
      rarityNote: type == ListingType.auction ? rarityNote : null,
    );
    _userBooks.insert(0, userBook);

    final isAuction = type == ListingType.auction;
    final effectiveStartPrice = isAuction ? (startingPrice ?? price) : null;

    // Add to listings
    final newListing = Listing(
      id: 'listing_user_${DateTime.now().millisecondsSinceEpoch}',
      book: book,
      sellerId: _currentUser?.id ?? 'current_user',
      sellerName: _currentUser?.name ?? 'Ja (Moje konto)',
      sellerAvatarUrl: _currentUser?.avatarUrl,
      sellerRating: _currentUser?.rating ?? 5.0,
      completedExchangesCount: _currentUser?.completedExchanges ?? 3,
      city: effectiveCity,
      district: district ?? 'Moja dzielnica',
      latitude: lat,
      longitude: lon,
      type: type,
      price: isAuction ? effectiveStartPrice : price,
      originalPrice: userBook.originalPrice,
      exchangePreferences: exchangePreferences,
      isUserListing: _currentUser != null,
      startingPrice: effectiveStartPrice,
      minBidIncrement: isAuction ? minBidIncrement : 5.0,
      buyNowPrice: isAuction ? buyNowPrice : null,
      auctionEndsAt: isAuction
          ? (auctionEndsAt ?? DateTime.now().add(const Duration(days: 7)))
          : null,
      rarityNote: isAuction ? rarityNote : null,
      auctionStatus: isAuction ? 'active' : null,
      quantity: quantity < 1 ? 1 : quantity,
    );
    _listings.insert(0, newListing);
    notifyListeners();
    _saveState();
    ApiService.createListing(newListing);
  }

  Future<AuctionBidResult> placeAuctionBid(String listingId, double amount) async {
    final user = _currentUser;
    if (user == null) {
      return const AuctionBidResult(
        success: false,
        error: 'Zaloguj się, aby licytować.',
      );
    }
    final result = await ApiService.placeAuctionBid(
      listingId: listingId,
      bidderId: user.id,
      bidderName: user.name,
      amount: amount,
    );
    if (result.success && result.listing != null) {
      _biddedAuctionIds.add(listingId);
      _saveBiddedAuctions();
      final idx = _listings.indexWhere((l) => l.id == listingId);
      if (idx != -1) {
        _listings[idx] = result.listing!.copyWith(
          isUserListing: _listings[idx].isUserListing,
        );
      }
      notifyListeners();
    }
    return result;
  }

  void updateListing(Listing updatedListing) {
    final mod = ContentFilterService.checkFields(
      [
        updatedListing.book.title,
        updatedListing.book.author,
        updatedListing.book.description,
        updatedListing.exchangePreferences,
        updatedListing.city,
        updatedListing.district,
      ],
      imageUrls: [updatedListing.book.coverUrl],
    );
    if (!mod.isAllowed) return;
    final index = _listings.indexWhere((l) => l.id == updatedListing.id);
    if (index != -1) {
      _listings[index] = updatedListing;
      // Also sync matching user shelf book
      final ubIndex = _userBooks.indexWhere((b) =>
          b.book.id == updatedListing.book.id ||
          b.book.title == updatedListing.book.title);
      if (ubIndex != -1) {
        _userBooks[ubIndex] = _userBooks[ubIndex].copyWith(
          book: updatedListing.book,
          price: updatedListing.price,
          clearPrice: updatedListing.price == null,
          originalPrice: updatedListing.originalPrice,
          clearOriginalPrice: updatedListing.originalPrice == null,
          type: updatedListing.type == ListingType.exchange
              ? UserBookType.forExchange
              : updatedListing.type == ListingType.sale
                  ? UserBookType.forSale
                  : updatedListing.type == ListingType.auction
                      ? UserBookType.auction
                      : UserBookType.both,
          preferredExchangeGenres: updatedListing.exchangePreferences,
          clearPreferredExchangeGenres:
              updatedListing.exchangePreferences == null,
          minBidIncrement: updatedListing.minBidIncrement,
          buyNowPrice: updatedListing.buyNowPrice,
          clearBuyNowPrice: updatedListing.buyNowPrice == null,
          rarityNote: updatedListing.rarityNote,
        );
      }
      notifyListeners();
      _saveState();
      ApiService.updateListing(updatedListing);
    }
  }

  void updateUserBook(UserBook updatedUserBook) {
    final mod = ContentFilterService.checkFields(
      [
        updatedUserBook.book.title,
        updatedUserBook.book.author,
        updatedUserBook.book.description,
        updatedUserBook.preferredExchangeGenres,
      ],
      imageUrls: [updatedUserBook.book.coverUrl],
    );
    if (!mod.isAllowed) return;
    final index = _userBooks.indexWhere((b) => b.id == updatedUserBook.id);
    if (index != -1) {
      _userBooks[index] = updatedUserBook;
      // Sync matching listing
      final listingIndex = _listings.indexWhere((l) =>
          l.book.id == updatedUserBook.book.id ||
          l.book.title == updatedUserBook.book.title);
      if (listingIndex != -1) {
        if (!updatedUserBook.isListed) {
          final removed = _listings.removeAt(listingIndex);
          ApiService.deleteListing(removed.id);
        } else {
          final isAuction = updatedUserBook.type == UserBookType.auction;
          final existingListing = _listings[listingIndex];
          final updatedListing = existingListing.copyWith(
            book: updatedUserBook.book,
            price: updatedUserBook.price,
            clearPrice: updatedUserBook.price == null,
            originalPrice: updatedUserBook.originalPrice,
            clearOriginalPrice: updatedUserBook.originalPrice == null,
            type: updatedUserBook.type == UserBookType.forExchange
                ? ListingType.exchange
                : updatedUserBook.type == UserBookType.forSale
                    ? ListingType.sale
                    : isAuction
                        ? ListingType.auction
                        : ListingType.both,
            exchangePreferences: updatedUserBook.preferredExchangeGenres,
            clearExchangePreferences:
                updatedUserBook.preferredExchangeGenres == null,
            startingPrice: isAuction
                ? (existingListing.bidsCount > 0
                    ? existingListing.startingPrice
                    : updatedUserBook.price)
                : null,
            minBidIncrement:
                isAuction ? updatedUserBook.minBidIncrement : 5.0,
            buyNowPrice: isAuction ? updatedUserBook.buyNowPrice : null,
            clearBuyNowPrice: !isAuction || updatedUserBook.buyNowPrice == null,
            auctionEndsAt: isAuction
                ? (existingListing.auctionEndsAt ??
                    DateTime.now().add(
                        Duration(days: updatedUserBook.auctionDurationDays)))
                : null,
            rarityNote: isAuction ? updatedUserBook.rarityNote : null,
            auctionStatus:
                isAuction ? (existingListing.auctionStatus ?? 'active') : null,
          );
          _listings[listingIndex] = updatedListing;
          ApiService.updateListing(updatedListing);
        }
      }
      notifyListeners();
      _saveState();
    }
  }

  void _removeListingLocally(String listingId) {
    final index = _listings.indexWhere((l) => l.id == listingId);
    if (index != -1) {
      final listing = _listings[index];
      // Mark matching shelf book as unlisted
      final ubIndex = _userBooks.indexWhere((b) =>
          b.book.id == listing.book.id || b.book.title == listing.book.title);
      if (ubIndex != -1) {
        _userBooks[ubIndex] = _userBooks[ubIndex].copyWith(isListed: false);
      }
      _listings.removeAt(index);
      notifyListeners();
      _saveState();
    }
  }

  Future<bool> removeListing(String listingId) async {
    final index = _listings.indexWhere((l) => l.id == listingId);
    if (index == -1) return false;
    final ok = await ApiService.deleteListing(listingId);
    if (!ok) return false;
    _removeListingLocally(listingId);
    return true;
  }

  /// Record a view for a listing (skips owner's own views)
  Future<void> recordListingView(String listingId) async {
    final index = _listings.indexWhere((l) => l.id == listingId);
    if (index == -1) return;
    final listing = _listings[index];
    if (_isListingMine(listing)) return;

    _addRecentlyViewed(listingId);

    final remoteViews = await ApiService.recordListingView(
      listingId,
      viewerId: _currentUser?.id,
    );
    final updatedIndex = _listings.indexWhere((l) => l.id == listingId);
    if (updatedIndex == -1) return;

    final nextViews = remoteViews ?? (_listings[updatedIndex].viewsCount + 1);
    _listings[updatedIndex] =
        _listings[updatedIndex].copyWith(viewsCount: nextViews);
    notifyListeners();
  }

  void _addRecentlyViewed(String listingId) {
    _recentlyViewedListingIds.remove(listingId);
    _recentlyViewedListingIds.insert(0, listingId);
    if (_recentlyViewedListingIds.length > maxRecentlyViewedCount) {
      _recentlyViewedListingIds =
          _recentlyViewedListingIds.sublist(0, maxRecentlyViewedCount);
    }
    notifyListeners();
    unawaited(_saveRecentlyViewed());
  }

  void removeFromRecentlyViewed(String listingId) {
    if (_recentlyViewedListingIds.remove(listingId)) {
      notifyListeners();
      unawaited(_saveRecentlyViewed());
    }
  }

  void clearRecentlyViewed() {
    if (_recentlyViewedListingIds.isEmpty) return;
    _recentlyViewedListingIds.clear();
    notifyListeners();
    unawaited(_saveRecentlyViewed());
  }

  /// Toggle following a seller. Returns false if user is not logged in or invalid.
  Future<bool> toggleFollowSeller({
    required String sellerId,
    required String sellerName,
    String? sellerAvatarUrl,
  }) async {
    if (!isAuthenticated || _currentUser == null) return false;
    final cleanSellerId = sellerId.trim();
    if (cleanSellerId.isEmpty || cleanSellerId == _currentUser!.id) {
      return false;
    }

    final resolvedAvatar = (sellerAvatarUrl != null && sellerAvatarUrl.trim().isNotEmpty)
        ? sellerAvatarUrl.trim()
        : listingsBySeller(cleanSellerId)
            .map((l) => l.sellerAvatarUrl)
            .firstWhere(
              (url) => url != null && url.trim().isNotEmpty,
              orElse: () => null,
            );

    final existingIdx =
        _followedSellers.indexWhere((s) => s.sellerId == cleanSellerId);
    if (existingIdx != -1) {
      _followedSellers.removeAt(existingIdx);
    } else {
      _followedSellers.insert(
        0,
        FollowedSeller(
          sellerId: cleanSellerId,
          sellerName: sellerName.trim().isNotEmpty ? sellerName.trim() : 'Sprzedawca',
          sellerAvatarUrl: resolvedAvatar,
          followedAt: DateTime.now(),
        ),
      );
    }
    notifyListeners();
    unawaited(_saveFollowedSellers());

    final res = await ApiService.toggleFollowSeller(
      sellerId: cleanSellerId,
      userId: _currentUser!.id,
      userEmail: _currentUser!.email,
      sellerName: sellerName,
    );
    if (res != null && res['isFollowing'] is bool) {
      final serverFollowing = res['isFollowing'] as bool;
      final hasLocal =
          _followedSellers.any((s) => s.sellerId == cleanSellerId);
      if (serverFollowing && !hasLocal) {
        _followedSellers.insert(
          0,
          FollowedSeller(
            sellerId: cleanSellerId,
            sellerName:
                sellerName.trim().isNotEmpty ? sellerName.trim() : 'Sprzedawca',
            sellerAvatarUrl: resolvedAvatar,
            followedAt: DateTime.now(),
          ),
        );
        notifyListeners();
        unawaited(_saveFollowedSellers());
      } else if (!serverFollowing && hasLocal) {
        _followedSellers.removeWhere((s) => s.sellerId == cleanSellerId);
        notifyListeners();
        unawaited(_saveFollowedSellers());
      }
    }
    return true;
  }

  Future<void> syncFollowedSellers() async {
    if (_currentUser == null) return;
    final remote = await ApiService.fetchFollowedSellers(_currentUser!.id);
    if (remote == null) return;
    _followedSellers = remote
        .map((e) => FollowedSeller.fromJson(e))
        .where((s) => s.sellerId.isNotEmpty)
        .toList();
    notifyListeners();
    unawaited(_saveFollowedSellers());
  }

  /// Toggle favorite (heart) for a listing. Returns false if user is not logged in.
  Future<bool> toggleListingFavorite(String listingId) async {
    if (!isAuthenticated || _currentUser == null) return false;
    final index = _listings.indexWhere((l) => l.id == listingId);
    if (index == -1) return false;

    final current = _listings[index];
    final optimisticFav = !current.isFavorited;
    final optimisticCount = (current.favoritesCount + (optimisticFav ? 1 : -1))
        .clamp(0, 999999);

    _listings[index] = current.copyWith(
      isFavorited: optimisticFav,
      favoritesCount: optimisticCount,
    );
    notifyListeners();

    final res = await ApiService.toggleListingFavorite(
      listingId,
      userId: _currentUser!.id,
    );
    if (res != null) {
      final idx = _listings.indexWhere((l) => l.id == listingId);
      if (idx != -1) {
        _listings[idx] = _listings[idx].copyWith(
          isFavorited: res['isFavorited'] == true,
          favoritesCount: (res['favoritesCount'] as num?)?.toInt() ??
              _listings[idx].favoritesCount,
        );
        notifyListeners();
      }
    }
    _saveState();
    return true;
  }

  // Wishlist (Tab 2)
  void addWishlistBook(WishlistBook wish) {
    final mod = ContentFilterService.checkFields(
      [wish.title, wish.author, wish.notes],
      imageUrls: [wish.coverUrl],
    );
    if (!mod.isAllowed) return;
    _wishlist.insert(0, wish);
    notifyListeners();
    _saveState();
  }

  void removeWishlistBook(String id) {
    _wishlist.removeWhere((w) => w.id == id);
    notifyListeners();
    _saveState();
  }

  // Chat methods
  ChatConversation getOrCreateConversationForListing(Listing listing) {
    final buyerId = _currentUser?.id ?? 'guest';
    final convId = 'conv_${listing.id}_$buyerId';

    // Check if conversation already exists for this listing & seller
    final existingIndex = _conversations.indexWhere((c) =>
        c.id == convId ||
        c.listingId == listing.id && c.otherUserId == listing.sellerId);

    if (existingIndex != -1) {
      return _conversations[existingIndex];
    }

    final sellerCity = listing.district != null
        ? '${listing.city}, ${listing.district}'
        : listing.city;

    // Create new conversation
    final newConv = ChatConversation(
      id: convId,
      listingId: listing.id,
      bookTitle: listing.book.title,
      bookAuthor: listing.book.author,
      bookCoverUrl: listing.book.coverUrl,
      otherUserId: listing.sellerId,
      otherUserName: listing.sellerName,
      otherUserCity: sellerCity,
      otherUserAvatarUrl: listing.sellerAvatarUrl,
      messages: [],
    );

    _conversations.insert(0, newConv);
    notifyListeners();
    _saveState();

    if (_currentUser != null) {
      ApiService.createOrGetConversation(
        id: convId,
        listingId: listing.id,
        bookTitle: listing.book.title,
        bookAuthor: listing.book.author,
        bookCoverUrl: listing.book.coverUrl,
        buyerId: _currentUser!.id,
        buyerName: _currentUser!.name,
        buyerCity: _currentCity,
        sellerId: listing.sellerId,
        sellerName: listing.sellerName,
        sellerCity: sellerCity,
      ).then((created) {
        if (created != null) {
          _syncedConversationIds.add(convId);
        }
      });
    }

    return newConv;
  }

  void markConversationAsRead(String conversationId) {
    final idx = _conversations.indexWhere((c) => c.id == conversationId);
    if (idx == -1) return;
    final conv = _conversations[idx];
    final incomingCount = conv.messages.where((m) => !m.isMe).length;
    final prevRead = _readConversationIncomingCounts[conversationId] ?? 0;
    if (incomingCount > prevRead) {
      _readConversationIncomingCounts[conversationId] = incomingCount;
      unawaited(_saveReadConversationCounts());
    }
    final hasUnreadRemote = conv.messages.any((m) => !m.isMe && !m.isRead);
    if (_currentUser != null && (conv.unreadCount > 0 || hasUnreadRemote)) {
      unawaited(
        ApiService.markConversationRead(conversationId, _currentUser!.id),
      );
    }
    if (conv.unreadCount > 0 || hasUnreadRemote) {
      final updatedMsgs = conv.messages
          .map((m) => (!m.isMe && !m.isRead) ? m.copyWith(isRead: true) : m)
          .toList();
      _conversations[idx] = conv.copyWith(
        unreadCount: 0,
        messages: updatedMsgs,
      );
      notifyListeners();
      _saveState();
    }
  }

  void deleteConversation(String conversationId) {
    _conversations.removeWhere((c) => c.id == conversationId);
    notifyListeners();
    _saveState();
    ApiService.deleteConversation(conversationId);
  }

  void sendMessage(
    String conversationId,
    String text, {
    ExchangeProposal? proposal,
  }) {
    if (!isAuthenticated || _currentUser == null || _sessionExpired) return;

    final mod = ContentFilterService.checkFields(
      [text, proposal?.offeredBookTitle],
      imageUrls: [proposal?.offeredBookCover],
    );
    if (!mod.isAllowed) return;

    final idx = _conversations.indexWhere((c) => c.id == conversationId);
    if (idx == -1) return;

    final userMessage = ChatMessage(
      id: 'msg_${DateTime.now().millisecondsSinceEpoch}',
      senderId: _currentUser!.id,
      senderName: _currentUser!.name,
      text: text,
      isMe: true,
      isDelivered: false,
      isRead: false,
      proposal: proposal,
    );

    final conv = _conversations[idx];
    final hadMessagesBefore = conv.messages.isNotEmpty;
    final currentMessages = List<ChatMessage>.from(conv.messages);
    currentMessages.add(userMessage);

    _conversations[idx] = conv.copyWith(
      messages: currentMessages,
      updatedAt: DateTime.now(),
    );

    notifyListeners();
    _saveState();

    void markDelivered() {
      final cIdx = _conversations.indexWhere((c) => c.id == conv.id);
      if (cIdx == -1) return;
      final c = _conversations[cIdx];
      bool updated = false;
      final msgs = c.messages.map((m) {
        if (m.id == userMessage.id && !m.isDelivered) {
          updated = true;
          return m.copyWith(isDelivered: true);
        }
        return m;
      }).toList();
      if (updated) {
        _conversations[cIdx] = c.copyWith(messages: msgs);
        notifyListeners();
      }
    }

    Future<void> ensureAndSend() async {
      if (_sessionExpired || _currentUser == null) return;
      await ApiService.createOrGetConversation(
        id: conv.id,
        listingId: conv.listingId,
        bookTitle: conv.bookTitle,
        bookAuthor: conv.bookAuthor,
        bookCoverUrl: conv.bookCoverUrl,
        buyerId: _currentUser!.id,
        buyerName: _currentUser!.name,
        buyerCity: _currentCity,
        sellerId: conv.otherUserId,
        sellerName: conv.otherUserName,
        sellerCity: conv.otherUserCity,
      );
      if (_sessionExpired) return;
      _syncedConversationIds.add(conv.id);
      final ok = await ApiService.sendChatMessage(conv.id, userMessage);
      if (ok) markDelivered();
    }

    // Skip redundant createOrGetConversation when conversation is already synced on backend
    if (_syncedConversationIds.contains(conv.id) || hadMessagesBefore) {
      ApiService.sendChatMessage(conv.id, userMessage).then((ok) {
        if (ok) {
          markDelivered();
        } else if (!_sessionExpired) {
          unawaited(ensureAndSend());
        }
      });
    } else {
      unawaited(ensureAndSend());
    }
  }

  void updateProposalStatus(
    String conversationId,
    String proposalId,
    ProposalStatus newStatus,
  ) {
    if (!isAuthenticated || _currentUser == null) return;
    final convIdx = _conversations.indexWhere((c) => c.id == conversationId);
    if (convIdx == -1) return;

    final conv = _conversations[convIdx];
    final updatedMessages = conv.messages.map((m) {
      if (m.proposal != null && m.proposal!.id == proposalId) {
        return ChatMessage(
          id: m.id,
          senderId: m.senderId,
          senderName: m.senderName,
          text: m.text,
          timestamp: m.timestamp,
          isMe: m.isMe,
          proposal: m.proposal!.copyWith(status: newStatus),
        );
      }
      return m;
    }).toList();

    _conversations[convIdx] = conv.copyWith(messages: updatedMessages);
    notifyListeners();
    _saveState();
    ApiService.updateProposalStatus(conversationId, proposalId, newStatus);
  }

  // --- USER AUTH & PROFILE ---

  String? _lastAuthError;
  String? get lastAuthError => _lastAuthError;

  bool _lastAuthRequiresVerification = false;
  bool get lastAuthRequiresVerification => _lastAuthRequiresVerification;

  bool _lastAuthRequiresTwoFactor = false;
  bool get lastAuthRequiresTwoFactor => _lastAuthRequiresTwoFactor;

  bool _stayLoggedIn = true;
  bool get stayLoggedIn => _stayLoggedIn;

  String? _pendingVerificationEmail;
  String? get pendingVerificationEmail => _pendingVerificationEmail;

  Future<void> _completeSignIn(UserProfile profile) async {
    final prefs = await SharedPreferences.getInstance();
    final wasDifferentUser =
        _currentUser != null && _currentUser!.email != profile.email;
    _currentUser = profile;
    _sessionExpired = false;
    _currentCity = profile.city;
    _lastAuthError = null;
    _lastAuthRequiresVerification = false;
    _lastAuthRequiresTwoFactor = false;
    _pendingVerificationEmail = null;
    _loadUserScopedShelfAndWishlist(prefs);
    _loadReadNotificationIds(prefs);
    _loadReadConversationCounts(prefs);
    _loadCart(prefs);
    _loadRecentlyViewed(prefs);
    _loadBiddedAuctions(prefs);
    _loadFollowedSellers(prefs);
    _hasLoadedNotificationsOnce = false;
    if (wasDifferentUser) {
      _conversations = [];
      _syncedConversationIds.clear();
    }
    _recalculateListingOwnership();
    _syncUserBooksWithListings();
    await _saveState();
    notifyListeners();
    _syncConversationsWithBackend();
    _startChatSse();
    _syncWithBackendListings();
    loadNotifications();
    loadOrders();
    syncFollowedSellers();
    unawaited(PushNotificationService.instance.syncUserToken(profile.email));
  }

  Future<bool> register({
    required String name,
    required String email,
    required String password,
    required String city,
    String? bio,
  }) async {
    final cleanEmail = email.trim().toLowerCase();
    final cleanName = name.trim();
    if (cleanEmail.isEmpty || cleanName.isEmpty || password.length < 6) {
      _lastAuthError = 'Uzupełnij poprawnie wszystkie wymagane pola.';
      notifyListeners();
      return false;
    }

    _lastAuthError = null;
    _lastAuthRequiresVerification = false;

    final res = await ApiService.registerAccount(
      name: cleanName,
      email: cleanEmail,
      password: password,
      city: city.trim().isNotEmpty ? city.trim() : _currentCity,
      bio: bio?.trim(),
    );

    if (res.success) {
      _pendingVerificationEmail = res.email ?? cleanEmail;
      _lastAuthRequiresVerification = true;
      notifyListeners();
      return true;
    }

    _lastAuthError = res.error ?? 'Nie udało się utworzyć konta.';
    notifyListeners();
    return false;
  }

  Future<bool> verifyEmail({
    required String email,
    required String code,
  }) async {
    final cleanEmail = email.trim().toLowerCase();
    final cleanCode = code.trim();
    if (cleanEmail.isEmpty || cleanCode.isEmpty) {
      _lastAuthError = 'Wpisz kod weryfikacyjny.';
      notifyListeners();
      return false;
    }

    _lastAuthError = null;
    final res = await ApiService.verifyEmailCode(
      email: cleanEmail,
      code: cleanCode,
    );

    if (res.success && res.user != null) {
      await _completeSignIn(res.user!);
      return true;
    }

    _lastAuthError = res.error ?? 'Nieprawidłowy kod weryfikacyjny.';
    notifyListeners();
    return false;
  }

  Future<bool> resendVerificationCode({required String email}) async {
    final cleanEmail = email.trim().toLowerCase();
    if (cleanEmail.isEmpty) return false;
    _lastAuthError = null;
    final res = await ApiService.resendVerificationCode(email: cleanEmail);
    if (!res.success) {
      _lastAuthError = res.error ?? 'Nie udało się ponownie wysłać kodu.';
    }
    notifyListeners();
    return res.success;
  }

  Future<bool> requestPasswordReset({required String email}) async {
    final cleanEmail = email.trim().toLowerCase();
    if (cleanEmail.isEmpty) {
      _lastAuthError = 'Podaj adres e-mail.';
      notifyListeners();
      return false;
    }
    _lastAuthError = null;
    final res = await ApiService.requestPasswordReset(email: cleanEmail);
    if (!res.success) {
      _lastAuthError = res.error ?? 'Nie udało się wysłać kodu.';
    }
    notifyListeners();
    return res.success;
  }

  Future<bool> resetPassword({
    required String email,
    required String code,
    required String newPassword,
  }) async {
    final cleanEmail = email.trim().toLowerCase();
    final cleanCode = code.trim();
    if (cleanEmail.isEmpty || cleanCode.isEmpty || newPassword.length < 6) {
      _lastAuthError = 'Wpisz kod i nowe hasło (minimum 6 znaków).';
      notifyListeners();
      return false;
    }
    _lastAuthError = null;
    final res = await ApiService.resetPassword(
      email: cleanEmail,
      code: cleanCode,
      newPassword: newPassword,
    );
    if (res.success && res.user != null) {
      await _completeSignIn(res.user!);
      return true;
    }
    _lastAuthError = res.error ?? 'Nie udało się zmienić hasła.';
    notifyListeners();
    return false;
  }

  Future<bool> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final user = _currentUser;
    if (user == null) {
      _lastAuthError = 'Musisz być zalogowany, aby zmienić hasło.';
      notifyListeners();
      return false;
    }
    if (currentPassword.isEmpty) {
      _lastAuthError = 'Podaj obecne hasło.';
      notifyListeners();
      return false;
    }
    if (newPassword.length < 6) {
      _lastAuthError = 'Nowe hasło musi mieć minimum 6 znaków.';
      notifyListeners();
      return false;
    }
    if (currentPassword == newPassword) {
      _lastAuthError = 'Nowe hasło musi różnić się od obecnego.';
      notifyListeners();
      return false;
    }

    _lastAuthError = null;
    final res = await ApiService.changePassword(
      email: user.email,
      currentPassword: currentPassword,
      newPassword: newPassword,
    );
    if (!res.success) {
      _lastAuthError = res.error ?? 'Nie udało się zmienić hasła.';
      notifyListeners();
      return false;
    }
    notifyListeners();
    return true;
  }

  Future<TwoFactorSetupResult> setupTwoFactor({
    required String password,
  }) async {
    final user = _currentUser;
    if (user == null) {
      _lastAuthError = 'Musisz być zalogowany, aby skonfigurować 2FA.';
      notifyListeners();
      return TwoFactorSetupResult(success: false, error: _lastAuthError);
    }
    _lastAuthError = null;
    final res = await ApiService.setupTwoFactor(
      email: user.email,
      password: password,
    );
    if (!res.success) {
      _lastAuthError = res.error ?? 'Nie udało się rozpocząć konfiguracji 2FA.';
      notifyListeners();
    }
    return res;
  }

  Future<bool> enableTwoFactor({required String code}) async {
    final user = _currentUser;
    if (user == null) {
      _lastAuthError = 'Musisz być zalogowany, aby aktywować 2FA.';
      notifyListeners();
      return false;
    }
    _lastAuthError = null;
    final res = await ApiService.enableTwoFactor(
      email: user.email,
      code: code,
    );
    if (!res.success) {
      _lastAuthError = res.error ?? 'Nie udało się aktywować 2FA.';
      notifyListeners();
      return false;
    }
    _currentUser = res.user ?? user.copyWith(twoFactorEnabled: true);
    await _saveState();
    notifyListeners();
    return true;
  }

  Future<bool> disableTwoFactor({
    required String password,
    String? code,
  }) async {
    final user = _currentUser;
    if (user == null) {
      _lastAuthError = 'Musisz być zalogowany, aby wyłączyć 2FA.';
      notifyListeners();
      return false;
    }
    _lastAuthError = null;
    final res = await ApiService.disableTwoFactor(
      email: user.email,
      password: password,
      code: code,
    );
    if (!res.success) {
      _lastAuthError = res.error ?? 'Nie udało się wyłączyć 2FA.';
      notifyListeners();
      return false;
    }
    _currentUser = res.user ?? user.copyWith(twoFactorEnabled: false);
    await _saveState();
    notifyListeners();
    return true;
  }

  Future<List<LoginHistoryEntry>> fetchLoginHistory({int limit = 20}) async {
    final user = _currentUser;
    if (user == null) return const [];
    return ApiService.fetchLoginHistory(user.email, limit: limit);
  }

  bool _isListingMine(Listing l, {String? previousName, String? previousId}) {
    if (_currentUser == null) return false;
    if (l.sellerId == _currentUser!.id) return true;
    if (previousId != null && l.sellerId == previousId) return true;
    return false;
  }

  void _recalculateListingOwnership({String? previousName, String? previousId}) {
    _listings = _listings.map((l) {
      final isMine = _isListingMine(l,
          previousName: previousName, previousId: previousId);
      return l.copyWith(
        isUserListing: isMine,
        sellerName: isMine ? _currentUser!.name : l.sellerName,
        sellerId: isMine ? _currentUser!.id : l.sellerId,
        sellerAvatarUrl: isMine
            ? (_currentUser?.avatarUrl ?? l.sellerAvatarUrl)
            : l.sellerAvatarUrl,
        city: (isMine && _currentUser != null && _currentUser!.city.trim().isNotEmpty)
            ? _currentUser!.city
            : l.city,
      );
    }).toList();
  }

  void _syncUserBooksWithListings() {
    if (_currentUser == null) return;
    bool changed = false;

    final myListings = _listings.where((l) => _isListingMine(l)).toList();

    for (final listing in myListings) {
      final index = _userBooks.indexWhere((ub) =>
          ub.book.id == listing.book.id ||
          (ub.book.title.trim().toLowerCase() ==
                  listing.book.title.trim().toLowerCase() &&
              ub.book.author.trim().toLowerCase() ==
                  listing.book.author.trim().toLowerCase()));

      final expectedType = listing.type == ListingType.exchange
          ? UserBookType.forExchange
          : listing.type == ListingType.sale
              ? UserBookType.forSale
              : listing.type == ListingType.auction
                  ? UserBookType.auction
                  : UserBookType.both;

      if (index == -1) {
        final importedUserBook = UserBook(
          id: 'ub_${listing.id}',
          book: listing.book,
          type: expectedType,
          price: listing.price,
          isListed: true,
          preferredExchangeGenres: listing.exchangePreferences,
        );
        _userBooks.add(importedUserBook);
        changed = true;
      } else {
        final existing = _userBooks[index];
        if (!existing.isListed ||
            existing.price != listing.price ||
            existing.type != expectedType ||
            existing.preferredExchangeGenres != listing.exchangePreferences) {
          _userBooks[index] = existing.copyWith(
            isListed: true,
            price: listing.price,
            type: expectedType,
            preferredExchangeGenres: listing.exchangePreferences,
          );
          changed = true;
        }
      }
    }

    if (changed) {
      _saveState();
      notifyListeners();
    }
  }

  Future<void> loginSetStayLoggedIn(bool value) async {
    _stayLoggedIn = value;
    await _saveState();
  }

  Future<bool> login({
    required String email,
    required String password,
    String? totpCode,
    bool stayLoggedIn = true,
  }) async {
    final cleanEmail = email.trim().toLowerCase();
    if (cleanEmail.isEmpty || password.isEmpty) {
      _lastAuthError = 'Podaj adres e-mail i hasło.';
      _lastAuthRequiresVerification = false;
      _lastAuthRequiresTwoFactor = false;
      notifyListeners();
      return false;
    }

    _lastAuthError = null;
    _lastAuthRequiresVerification = false;
    _lastAuthRequiresTwoFactor = false;

    final res = await ApiService.loginAccount(
      email: cleanEmail,
      password: password,
      totpCode: totpCode,
    );

    if (res.success && res.user != null) {
      final user = res.user!;
      if (!user.isVerified) {
        _lastAuthError =
            'Konto nie zostało jeszcze zweryfikowane. Sprawdź skrzynkę e-mail.';
        _lastAuthRequiresVerification = true;
        _pendingVerificationEmail = user.email;
        notifyListeners();
        return false;
      }
      if (user.isBlocked && !user.isSuperAdmin) {
        _lastAuthError =
            'Twoje konto zostało zablokowane przez administratora.';
        notifyListeners();
        return false;
      }
      _stayLoggedIn = stayLoggedIn;
      await _completeSignIn(user);
      return true;
    }

    _lastAuthError = res.error ?? 'Nieprawidłowy adres e-mail lub hasło.';
    _lastAuthRequiresVerification = res.requiresVerification;
    _lastAuthRequiresTwoFactor = res.requiresTwoFactor;
    if (res.requiresVerification) {
      _pendingVerificationEmail = res.email ?? cleanEmail;
    }
    notifyListeners();
    return false;
  }

  Future<void> logout() async {
    final previousEmail = _currentUser?.email;
    if (previousEmail != null && previousEmail.isNotEmpty) {
      unawaited(PushNotificationService.instance.unregisterCurrentUser(previousEmail));
    }
    await ApiService.clearAuthToken();
    _currentUser = null;
    _sessionExpired = false;
    _stopChatSse();
    _syncedConversationIds.clear();
    _hasCompletedInitialConversationSync = false;
    _activeConversationId = null;
    _selectedChatConversationId = null;
    _userBooks = [];
    _wishlist = [];
    _conversations = [];
    _notifications = [];
    _orders = [];
    _sellerOrders = [];
    _followedSellers = [];
    _hasLoadedNotificationsOnce = false;
    final prefs = await SharedPreferences.getInstance();
    _loadReadNotificationIds(prefs);
    _loadReadConversationCounts(prefs);
    _loadCart(prefs);
    _loadRecentlyViewed(prefs);
    _loadBiddedAuctions(prefs);
    await prefs.remove('czytella_user_profile');
    await prefs.setBool('czytella_is_logged_in', false);
    _recalculateListingOwnership();
    _listings = _listings.map((l) => l.copyWith(isFavorited: false)).toList();
    await _saveState();
    notifyListeners();
  }

  Future<void> updateProfile({
    String? name,
    String? lastName,
    String? username,
    String? avatarUrl,
    String? city,
    String? bio,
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
  }) async {
    if (_currentUser == null) return;
    final previousName = _currentUser!.name;
    final previousId = _currentUser!.id;

    final updatedProfile = _currentUser!.copyWith(
      name: (name != null && name.trim().isNotEmpty) ? name.trim() : null,
      lastName: lastName?.trim(),
      username: username?.trim(),
      avatarUrl: avatarUrl?.trim().isNotEmpty == true ? avatarUrl?.trim() : null,
      city: (city != null && city.trim().isNotEmpty) ? city.trim() : null,
      bio: bio?.trim(),
      phone: phone?.trim(),
      shippingAddress: shippingAddress?.trim(),
      bankAccountNumber: bankAccountNumber?.trim(),
      payoutIdentityVerified: payoutIdentityVerified,
      savedAddresses: savedAddresses,
      preferredDeliveryMethod: preferredDeliveryMethod,
      preferredPaymentMethod: preferredPaymentMethod,
      sellerType: sellerType,
      sellerFullName: sellerFullName?.trim(),
      sellerDisplayName: sellerDisplayName?.trim(),
      sellerEmail: sellerEmail?.trim(),
      sellerPhone: sellerPhone?.trim(),
      sellerLocation: sellerLocation?.trim(),
      companyName: companyName?.trim(),
      companyNip: companyNip?.trim(),
      companyRegon: companyRegon?.trim(),
      companyRegisteredAddress: companyRegisteredAddress?.trim(),
      companyOperatingAddress: companyOperatingAddress?.trim(),
      companyRepresentative: companyRepresentative?.trim(),
      companyBillingData: companyBillingData?.trim(),
      companyBankAccount: companyBankAccount?.trim(),
    );
    _currentUser = updatedProfile;
    if (city != null && city.trim().isNotEmpty) {
      _currentCity = city.trim();
      final matched = DistanceService.findCityByNameOrNull(_currentCity);
      if (matched != null) {
        _userLatitude = matched.latitude;
        _userLongitude = matched.longitude;
      }
    }

    // Keep listings by this user in sync with updated seller name and city
    final updatedListings = <Listing>[];
    for (final l in _listings) {
      final isMine = _isListingMine(l,
          previousName: previousName, previousId: previousId);

      if (isMine) {
        final updated = l.copyWith(
          sellerName: updatedProfile.name,
          sellerId: updatedProfile.id,
          sellerAvatarUrl: updatedProfile.avatarUrl,
          city: updatedProfile.city,
          isUserListing: true,
        );
        updatedListings.add(updated);
        // Persist each listing in backend database
        ApiService.updateListing(updated);
      } else {
        updatedListings.add(l);
      }
    }
    _listings = updatedListings;

    _syncUserBooksWithListings();
    await _saveState();
    notifyListeners();

    // Persist permanently in Railway PostgreSQL database
    ApiService.saveUserProfile(updatedProfile, previousName: previousName);
  }

  // --- ADMIN OPERATIONS ---

  Future<List<Map<String, dynamic>>> fetchAdminUsers() async {
    return await ApiService.fetchAdminUsers();
  }

  Future<bool> toggleBlockUser(String email) async {
    final success = await ApiService.toggleBlockUser(email);
    if (success) {
      notifyListeners();
    }
    return success;
  }

  Future<bool> adminDeleteListing(String listingId) async {
    final ok = await ApiService.adminDeleteListing(listingId);
    if (ok) {
      _removeListingLocally(listingId);
    }
    return ok;
  }

  Future<Map<String, dynamic>> fetchAdminStats() async {
    return await ApiService.fetchAdminStats();
  }

  Future<bool> deleteAdminUser(String email) async {
    final success = await ApiService.deleteAdminUser(email);
    if (success) {
      await _syncWithBackendListings();
      notifyListeners();
    }
    return success;
  }

  Future<Map<String, dynamic>> sendAdminNotification({
    String? targetEmail,
    required String title,
    required String message,
    String type = 'info',
  }) async {
    final res = await ApiService.sendAdminNotification(
      targetEmail: targetEmail,
      title: title,
      message: message,
      type: type,
      senderEmail: _currentUser?.email,
    );
    if (res['ok'] == true) {
      await loadNotifications();
    }
    return res;
  }

  Future<List<Map<String, dynamic>>> fetchAdminNotifications() async {
    return await ApiService.fetchAdminNotifications();
  }

  Future<bool> deleteAdminNotification(String id) async {
    final ok = await ApiService.deleteAdminNotification(id);
    if (ok) {
      await loadNotifications();
    }
    return ok;
  }

  // --- USER NOTIFICATIONS ---

  void _loadReadNotificationIds(SharedPreferences prefs) {
    _readNotificationIds =
        (prefs.getStringList(_readNotificationsPrefKey) ?? []).toSet();
  }

  void _loadReadConversationCounts(SharedPreferences prefs) {
    final raw = prefs.getString(_readChatsPrefKey);
    if (raw == null || raw.isEmpty) {
      _readConversationIncomingCounts = {};
      return;
    }
    try {
      final decoded = json.decode(raw) as Map<String, dynamic>;
      _readConversationIncomingCounts = decoded.map(
        (k, v) => MapEntry(k, (v as num).toInt()),
      );
    } catch (_) {
      _readConversationIncomingCounts = {};
    }
  }

  Future<void> _saveReadConversationCounts() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _readChatsPrefKey,
        json.encode(_readConversationIncomingCounts),
      );
    } catch (_) {}
  }

  Future<void> _saveReadNotificationIds() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(
          _readNotificationsPrefKey, _readNotificationIds.toList());
    } catch (_) {}
  }

  Future<void> loadNotifications() async {
    if (!_isInitialized && _readNotificationIds.isEmpty) {
      try {
        final prefs = await SharedPreferences.getInstance();
        _loadReadNotificationIds(prefs);
      } catch (_) {}
    }

    final email = _currentUser?.email;
    final raw = await ApiService.fetchUserNotifications(email);
    final loaded = raw.map((e) => AppNotification.fromJson(e)).toList();

    bool addedFromServer = false;
    for (final n in loaded) {
      if (n.isRead && _readNotificationIds.add(n.id)) {
        addedFromServer = true;
      }
    }
    if (addedFromServer) {
      await _saveReadNotificationIds();
    }

    final previousIds = _notifications.map((n) => n.id).toSet();
    _notifications = loaded
        .map((n) => _readNotificationIds.contains(n.id)
            ? n.copyWith(isRead: true)
            : n)
        .toList();

    if (_hasLoadedNotificationsOnce) {
      for (final n in _notifications) {
        if (!n.isRead &&
            !previousIds.contains(n.id) &&
            n.type == 'new_listing') {
          emitInAppNotification(InAppNotificationItem(
            id: n.id,
            title: n.title,
            body: n.message,
            type: 'notification',
          ));
        }
      }
    }
    _hasLoadedNotificationsOnce = true;
    notifyListeners();
  }

  Future<void> markNotificationAsRead(String id) async {
    final email = _currentUser?.email;
    _readNotificationIds.add(id);
    _notifications = _notifications
        .map((n) => n.id == id ? n.copyWith(isRead: true) : n)
        .toList();
    notifyListeners();
    await _saveReadNotificationIds();
    if (email != null && email.isNotEmpty) {
      await ApiService.markNotificationRead(id, email);
    }
  }

  Future<void> markAllNotificationsAsRead() async {
    final email = _currentUser?.email;
    _readNotificationIds.addAll(_notifications.map((n) => n.id));
    _notifications =
        _notifications.map((n) => n.copyWith(isRead: true)).toList();
    notifyListeners();
    await _saveReadNotificationIds();
    if (email != null && email.isNotEmpty) {
      await ApiService.markAllNotificationsRead(email);
    }
  }

  // --- PERSISTENCE ---

  void _loadUserScopedShelfAndWishlist(SharedPreferences prefs) {
    if (_currentUser == null) {
      _userBooks = [];
      _wishlist = [];
      return;
    }

    final userBooksJson = prefs.getString(_userBooksPrefKey);
    if (userBooksJson != null) {
      try {
        final List decoded = json.decode(userBooksJson);
        _userBooks = decoded
            .map((e) => UserBook.fromJson(e))
            .where((b) => b.id != 'ub_1' && b.id != 'ub_2')
            .toList();
      } catch (_) {
        _userBooks = [];
      }
    } else {
      _userBooks = [];
    }

    final wishlistJson = prefs.getString(_wishlistPrefKey);
    if (wishlistJson != null) {
      try {
        final List decoded = json.decode(wishlistJson);
        _wishlist = decoded
            .map((e) => WishlistBook.fromJson(e))
            .where((w) => w.id != 'w_1' && w.id != 'w_2' && w.id != 'w_3')
            .toList();
      } catch (_) {
        _wishlist = [];
      }
    } else {
      _wishlist = [];
    }
  }

  Future<void> _loadInitialData() async {
    try {
      final prefs = await SharedPreferences.getInstance();

      // Location
      _currentCity = prefs.getString('user_city') ?? 'Warszawa';
      _userLatitude = prefs.getDouble('user_lat') ?? 52.2297;
      _userLongitude = prefs.getDouble('user_lon') ?? 21.0122;

      // Theme Mode
      final themeStr = prefs.getString('czytella_theme_mode');
      if (themeStr == 'dark') {
        _themeMode = ThemeMode.dark;
      } else if (themeStr == 'light') {
        _themeMode = ThemeMode.light;
      } else {
        _themeMode = ThemeMode.system;
      }

      // User Profile & Authentication
      if (_currentUser == null) {
        final isLoggedIn = prefs.getBool('czytella_is_logged_in') ?? false;
        final profileJson = prefs.getString('czytella_user_profile');
        if (isLoggedIn && profileJson != null) {
          try {
            final decoded = json.decode(profileJson);
            final cached = UserProfile.fromJson(decoded);
            if (cached.isVerified && (!cached.isBlocked || cached.isSuperAdmin)) {
              _currentUser = cached;
            }
          } catch (_) {
            _currentUser = null;
          }
        }
      }
      if (_currentUser != null) {
        unawaited(
          PushNotificationService.instance.syncUserToken(_currentUser!.email),
        );
        // Sync profile from PostgreSQL in background
        ApiService.fetchUserProfile(_currentUser!.email).then((remote) {
          if (remote != null) {
            if (!remote.isVerified || (remote.isBlocked && !remote.isSuperAdmin)) {
              _currentUser = null;
            } else {
              _currentUser = remote;
              _currentCity = remote.city;
            }
            _saveState();
            notifyListeners();
          }
        }).catchError((_) {});
      }

      // Listings (clean up any legacy cached sample listings)
      final listingsJson = prefs.getString('czytella_listings_v2');
      if (listingsJson != null) {
        final List decoded = json.decode(listingsJson);
        _listings = decoded
            .map((e) => Listing.fromJson(e))
            .map((l) {
              final isMine = _isListingMine(l);
              return l.copyWith(
                isUserListing: isMine,
                sellerName: isMine ? _currentUser!.name : l.sellerName,
                sellerId: isMine ? _currentUser!.id : l.sellerId,
                sellerAvatarUrl: isMine
                    ? (_currentUser?.avatarUrl ?? l.sellerAvatarUrl)
                    : l.sellerAvatarUrl,
              );
            })
            .toList();
      } else {
        prefs.remove('czytella_listings');
        _listings = [];
      }

      // Remove legacy un-scoped shelf/wishlist keys so old data never leaks across accounts
      prefs.remove('czytella_user_books');
      prefs.remove('czytella_wishlist');

      // Load per-user shelf and wishlist
      _loadUserScopedShelfAndWishlist(prefs);
      _loadReadNotificationIds(prefs);
      _loadReadConversationCounts(prefs);
      _loadCart(prefs);

      // Conversations
      _conversations = SampleData.getInitialConversations();
      _loadRecentlyViewed(prefs);
      _loadBiddedAuctions(prefs);
      _loadFollowedSellers(prefs);
    } catch (e) {
      debugPrint('Error loading saved state: $e');
      _listings = [];
      _userBooks = [];
      _wishlist = [];
      _conversations = [];
      _currentUser = null;
    } finally {
      _isInitialized = true;
      _recalculateListingOwnership();
      _syncUserBooksWithListings();
      notifyListeners();
      _syncWithBackendListings();
      if (_currentUser != null) {
        _syncConversationsWithBackend();
        _startChatSse();
        loadOrders();
        syncFollowedSellers();
      }
    }
  }

  Future<void> refreshConversations() => _syncConversationsWithBackend();

  Future<void> _syncConversationsWithBackend() async {
    if (_currentUser == null) return;
    try {
      final remoteConvs =
          await ApiService.fetchConversations(_currentUser!.id);
      if (remoteConvs == null) return;
      if (remoteConvs.isEmpty && _conversations.isEmpty) return;

      final merged = <ChatConversation>[];
      final pendingNotifications = <InAppNotificationItem>[];
      bool readCountsUpdated = false;
      for (final rc in remoteConvs) {
        _syncedConversationIds.add(rc.id);
        final existingIdx = _conversations.indexWhere((c) => c.id == rc.id);
        final totalIncoming = rc.messages.where((m) => !m.isMe).length;
        final isActive = rc.id == _activeConversationId;
        if (isActive && (_readConversationIncomingCounts[rc.id] ?? 0) < totalIncoming) {
          _readConversationIncomingCounts[rc.id] = totalIncoming;
          readCountsUpdated = true;
        }
        final readIncoming = _readConversationIncomingCounts[rc.id] ?? 0;
        final unread = isActive
            ? 0
            : (totalIncoming - readIncoming).clamp(0, totalIncoming);

        if (existingIdx != -1) {
          final existing = _conversations[existingIdx];
          if (rc.messages.length > existing.messages.length) {
            final newIncomingMsgs = rc.messages
                .skip(existing.messages.length)
                .where((m) => !m.isMe)
                .toList();
            if (_hasCompletedInitialConversationSync &&
                newIncomingMsgs.isNotEmpty &&
                !isActive) {
              final latest = newIncomingMsgs.last;
              pendingNotifications.add(InAppNotificationItem(
                id: latest.id.isNotEmpty ? latest.id : '${rc.id}_${rc.messages.length}',
                title: rc.otherUserName,
                subtitle: rc.bookTitle.isNotEmpty ? rc.bookTitle : null,
                body: latest.proposal != null
                    ? 'Propozycja wymiany: ${latest.proposal!.offeredBookTitle}'
                    : (latest.text.isNotEmpty ? latest.text : 'Nowa wiadomość'),
                avatarUrl: rc.otherUserAvatarUrl,
                conversationId: rc.id,
                type: 'chat',
              ));
            }
          }
          merged.add(rc.copyWith(unreadCount: unread));
        } else {
          final incomingMsgs = rc.messages.where((m) => !m.isMe).toList();
          if (_hasCompletedInitialConversationSync &&
              incomingMsgs.isNotEmpty &&
              !isActive &&
              unread > 0) {
            final latest = incomingMsgs.last;
            pendingNotifications.add(InAppNotificationItem(
              id: latest.id.isNotEmpty ? latest.id : '${rc.id}_${rc.messages.length}',
              title: rc.otherUserName,
              subtitle: rc.bookTitle.isNotEmpty ? rc.bookTitle : null,
              body: latest.proposal != null
                  ? 'Propozycja wymiany: ${latest.proposal!.offeredBookTitle}'
                  : (latest.text.isNotEmpty ? latest.text : 'Nowa wiadomość'),
              avatarUrl: rc.otherUserAvatarUrl,
              conversationId: rc.id,
              type: 'chat',
            ));
          }
          merged.add(rc.copyWith(
            unreadCount: unread,
          ));
        }
      }
      if (readCountsUpdated) {
        unawaited(_saveReadConversationCounts());
      }
      _hasCompletedInitialConversationSync = true;

      // Preserve any local-only empty conversations just created on this client
      for (final local in _conversations) {
        if (!merged.any((m) => m.id == local.id) && local.messages.isEmpty) {
          merged.add(local);
        }
      }

      final hasChanged = _conversations.length != merged.length ||
          !_conversations.every((existing) => merged.any((m) =>
              m.id == existing.id &&
              m.messages.length == existing.messages.length &&
              m.otherUserName == existing.otherUserName &&
              m.otherUserAvatarUrl == existing.otherUserAvatarUrl &&
              m.unreadCount == existing.unreadCount));

      if (hasChanged) {
        _conversations = merged;
        notifyListeners();
      }
      if (pendingNotifications.isNotEmpty && !_inAppNotificationController.isClosed) {
        _inAppNotificationController.add(pendingNotifications.last);
      }
    } catch (e) {
      debugPrint('Sync conversations error: $e');
    }
  }

  Future<void> _syncWithBackendListings() async {
    try {
      final remoteListings =
          await ApiService.fetchListings(userId: _currentUser?.id);
      if (remoteListings.isNotEmpty) {
        final updated = remoteListings.map((l) {
          final isMine = _isListingMine(l);
          return l.copyWith(
            isUserListing: isMine,
            sellerName: isMine ? _currentUser!.name : l.sellerName,
            sellerId: isMine ? _currentUser!.id : l.sellerId,
            sellerAvatarUrl: isMine
                ? (_currentUser?.avatarUrl ?? l.sellerAvatarUrl)
                : l.sellerAvatarUrl,
          );
        }).toList();

        final hasChanged = _listings.length != updated.length ||
            !_listings.every((existing) => updated.any((u) =>
                u.id == existing.id &&
                u.book.title == existing.book.title &&
                u.sellerName == existing.sellerName &&
                u.sellerAvatarUrl == existing.sellerAvatarUrl &&
                u.viewsCount == existing.viewsCount &&
                u.favoritesCount == existing.favoritesCount &&
                u.isFavorited == existing.isFavorited));

        if (hasChanged) {
          _listings = updated;
          _syncUserBooksWithListings();
          notifyListeners();
          _saveState();
        } else {
          _syncUserBooksWithListings();
        }
      }
    } catch (e) {
      debugPrint('Sync with backend listings error: $e');
    }
  }

  Future<void> refreshListings() async {
    await _syncWithBackendListings();
  }

  Future<void> _saveState() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('user_city', _currentCity);
      await prefs.setDouble('user_lat', _userLatitude);
      await prefs.setDouble('user_lon', _userLongitude);

      if (_currentUser != null && _stayLoggedIn) {
        await prefs.setString(
            'czytella_user_profile', json.encode(_currentUser!.toJson()));
        await prefs.setBool('czytella_is_logged_in', true);
      } else {
        await prefs.remove('czytella_user_profile');
        await prefs.setBool('czytella_is_logged_in', false);
      }

      final listingsJson =
          json.encode(_listings.map((l) => l.toJson()).toList());
      await prefs.setString('czytella_listings_v2', listingsJson);

      if (_currentUser != null) {
        final userBooksJson =
            json.encode(_userBooks.map((b) => b.toJson()).toList());
        await prefs.setString(_userBooksPrefKey, userBooksJson);

        final wishlistJson =
            json.encode(_wishlist.map((w) => w.toJson()).toList());
        await prefs.setString(_wishlistPrefKey, wishlistJson);
      }
    } catch (e) {
      debugPrint('Error saving state: $e');
    }
  }

  // ==========================================
  // CART & MARKETPLACE ORDERS
  // ==========================================

  void _loadCart(SharedPreferences prefs) {
    try {
      final raw = prefs.getString(_cartPrefKey);
      if (raw != null && raw.isNotEmpty) {
        final List decoded = json.decode(raw);
        _cartItems = decoded
            .map((e) => CartItem.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
      } else {
        _cartItems = [];
      }
    } catch (_) {
      _cartItems = [];
    }
  }

  Future<void> _saveCart() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _cartPrefKey,
        json.encode(_cartItems.map((e) => e.toJson()).toList()),
      );
    } catch (_) {}
  }

  void _loadRecentlyViewed(SharedPreferences prefs) {
    try {
      final raw = prefs.getString(_viewHistoryPrefKey);
      if (raw != null && raw.isNotEmpty) {
        final List decoded = json.decode(raw);
        _recentlyViewedListingIds = decoded
            .map((e) => e.toString())
            .where((id) => id.isNotEmpty)
            .take(maxRecentlyViewedCount)
            .toList();
      } else {
        _recentlyViewedListingIds = [];
      }
    } catch (_) {
      _recentlyViewedListingIds = [];
    }
  }

  Future<void> _saveRecentlyViewed() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _viewHistoryPrefKey,
        json.encode(_recentlyViewedListingIds),
      );
    } catch (_) {}
  }

  void _loadBiddedAuctions(SharedPreferences prefs) {
    try {
      final raw = prefs.getString(_biddedAuctionsPrefKey);
      if (raw != null && raw.isNotEmpty) {
        final List decoded = json.decode(raw);
        _biddedAuctionIds = decoded
            .map((e) => e.toString())
            .where((id) => id.isNotEmpty)
            .toSet();
      } else {
        _biddedAuctionIds = {};
      }
    } catch (_) {
      _biddedAuctionIds = {};
    }
  }

  Future<void> _saveBiddedAuctions() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _biddedAuctionsPrefKey,
        json.encode(_biddedAuctionIds.toList()),
      );
    } catch (_) {}
  }

  void _loadFollowedSellers(SharedPreferences prefs) {
    if (_currentUser == null) {
      _followedSellers = [];
      return;
    }
    try {
      final raw = prefs.getString(_followedSellersPrefKey);
      if (raw != null && raw.isNotEmpty) {
        final List decoded = json.decode(raw);
        _followedSellers = decoded
            .map((e) =>
                FollowedSeller.fromJson(Map<String, dynamic>.from(e as Map)))
            .where((s) => s.sellerId.isNotEmpty)
            .toList();
      } else {
        _followedSellers = [];
      }
    } catch (_) {
      _followedSellers = [];
    }
  }

  Future<void> _saveFollowedSellers() async {
    if (_currentUser == null) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _followedSellersPrefKey,
        json.encode(_followedSellers.map((e) => e.toJson()).toList()),
      );
    } catch (_) {}
  }

  bool addToCart(Listing listing) {
    if (!canAddToCart(listing)) return false;
    if (isInCart(listing.id)) return false;
    _cartItems.add(CartItem.fromListing(listing));
    notifyListeners();
    _saveCart();
    return true;
  }

  void removeFromCart(String listingId) {
    _cartItems.removeWhere((e) => e.listingId == listingId);
    notifyListeners();
    _saveCart();
  }

  void clearCart() {
    _cartItems.clear();
    notifyListeners();
    _saveCart();
  }

  Future<void> loadOrders() async {
    if (_currentUser == null) return;
    final results = await Future.wait([
      ApiService.fetchOrders(
        buyerId: _currentUser!.id,
        email: _currentUser!.email,
      ),
      ApiService.fetchSellerOrders(_currentUser!.id),
    ]);
    _orders = results[0];
    _sellerOrders = results[1];
    notifyListeners();
  }

  Future<Map<String, dynamic>> clearSellerSection(String scope) async {
    if (_currentUser == null) {
      return {'success': false, 'error': 'Brak zalogowanego użytkownika.'};
    }
    final res = await ApiService.clearSellerSection(
      sellerId: _currentUser!.id,
      scope: scope,
    );
    _sellerOrders = _sellerOrders
        .map((o) => o.withSellerCleared(
              orderCleared: scope == 'orders' ? true : null,
              disputeCleared: scope == 'disputes' ? true : null,
              settlementCleared: scope == 'settlements' ? true : null,
            ))
        .toList();
    notifyListeners();
    return res;
  }

  Future<Map<String, dynamic>> checkoutCart({
    required DeliveryProviderOption deliveryProvider,
    required String deliveryAddress,
    String paczkomatCode = '',
    String buyerName = '',
    String buyerEmail = '',
    String buyerPhone = '',
    String buyerPostalCity = '',
    String paymentMethod = 'blik',
  }) async {
    if (_currentUser == null) {
      return {
        'success': false,
        'error': 'Zaloguj się, aby kupić książki.',
      };
    }
    if (_cartItems.isEmpty) {
      return {
        'success': false,
        'error': 'Koszyk jest pusty.',
      };
    }

    final itemsToBuy = List<CartItem>.from(_cartItems);
    final res = await ApiService.createOrder(
      buyerId: _currentUser!.id,
      buyerEmail:
          buyerEmail.trim().isNotEmpty ? buyerEmail.trim() : _currentUser!.email,
      buyerName:
          buyerName.trim().isNotEmpty ? buyerName.trim() : _currentUser!.name,
      buyerPhone: buyerPhone.trim(),
      buyerPostalCity: buyerPostalCity.trim(),
      paymentMethod: paymentMethod,
      deliveryProvider: deliveryProvider.apiKey,
      deliveryAddress: deliveryAddress.trim(),
      paczkomatCode: paczkomatCode.trim().toUpperCase(),
      items: itemsToBuy,
    );

    if (res['success'] == true) {
      final purchasedIds = itemsToBuy.map((e) => e.listingId).toSet();
      _cartItems.removeWhere((e) => purchasedIds.contains(e.listingId));
      final order = res['order'] as MarketplaceOrder?;
      if (order != null) {
        _orders.insert(0, order);
        if (!order.isAwaitingPayment) {
          _listings.removeWhere((l) => purchasedIds.contains(l.id));
          _triggerGoogleCustomerReviews(order);
        }
      }
      await _saveCart();
      await _saveState();
      notifyListeners();
      await loadNotifications();
    }
    return res;
  }

  Future<Map<String, dynamic>> _runOrderAction(
    Future<Map<String, dynamic>> Function() action, {
    bool refreshNotifications = true,
  }) async {
    final res = await action();
    if (res['success'] == true && res['order'] is MarketplaceOrder) {
      final updated = res['order'] as MarketplaceOrder;
      final bIdx = _orders.indexWhere((o) => o.id == updated.id);
      if (bIdx != -1) _orders[bIdx] = updated;
      final sIdx = _sellerOrders.indexWhere((o) => o.id == updated.id);
      if (sIdx != -1) _sellerOrders[sIdx] = updated;
      notifyListeners();
      if (refreshNotifications) {
        await loadNotifications();
      }
    }
    return res;
  }

  Future<Map<String, dynamic>> resumeOrderPayment(String orderId) {
    return _runOrderAction(
      () => ApiService.resumeOrderPayment(orderId),
      refreshNotifications: false,
    );
  }

  void _triggerGoogleCustomerReviews(MarketplaceOrder order) {
    final email = order.buyerEmail.trim().isNotEmpty
        ? order.buyerEmail.trim()
        : (_currentUser?.email.trim() ?? '');
    if (order.id.isEmpty || email.isEmpty) return;

    final deliveryDays = order.deliveryProvider == 'odbior_osobisty' ? 2 : 4;
    final eta = DateTime.now().add(Duration(days: deliveryDays));
    final yyyy = eta.year.toString().padLeft(4, '0');
    final mm = eta.month.toString().padLeft(2, '0');
    final dd = eta.day.toString().padLeft(2, '0');

    renderGoogleSurveyOptInJs(
      orderId: order.id,
      email: email,
      deliveryCountry: 'PL',
      estimatedDeliveryDate: '$yyyy-$mm-$dd',
    );
  }

  Future<Map<String, dynamic>> verifyStripeOrder(String orderId) async {
    final res = await _runOrderAction(() => ApiService.verifyStripeOrder(orderId));
    if (res['success'] == true && res['paid'] == true) {
      if (res['order'] is MarketplaceOrder) {
        _triggerGoogleCustomerReviews(res['order'] as MarketplaceOrder);
      }
      await refreshListings();
    }
    return res;
  }

  Future<Map<String, dynamic>> advanceOrderDelivery(String orderId) {
    return _runOrderAction(() => ApiService.advanceOrderDelivery(orderId));
  }

  Future<Map<String, dynamic>> generateOrderLabel(String orderId) {
    return _runOrderAction(
      () => ApiService.generateOrderLabel(orderId),
      refreshNotifications: false,
    );
  }

  Future<Map<String, dynamic>> syncInpostOrderStatus(String orderId) {
    return _runOrderAction(
      () => ApiService.syncInpostOrderStatus(orderId),
      refreshNotifications: false,
    );
  }

  Future<Map<String, dynamic>> confirmOrderReceipt(String orderId) {
    return _runOrderAction(() => ApiService.confirmOrderReceipt(orderId));
  }

  Future<Map<String, dynamic>> reportOrderIssue(
    String orderId, {
    required String reason,
    required String description,
  }) {
    return _runOrderAction(
      () => ApiService.reportOrderIssue(
        orderId,
        reason: reason,
        description: description,
      ),
    );
  }

  Future<Map<String, dynamic>> requestOrderReturn(
    String orderId, {
    required String type,
    required String reason,
    required String description,
  }) {
    return _runOrderAction(
      () => ApiService.requestOrderReturn(
        orderId,
        type: type,
        reason: reason,
        description: description,
      ),
    );
  }

  Future<Map<String, dynamic>> manageOrderReturn(
    String orderId, {
    required String action,
    String note = '',
  }) {
    return _runOrderAction(
      () => ApiService.manageOrderReturn(
        orderId,
        action: action,
        note: note,
      ),
    );
  }

  Future<Map<String, dynamic>> fetchSellerReviews(String sellerId) {
    return ApiService.fetchSellerReviews(sellerId);
  }

  Future<Map<String, dynamic>> submitSellerReview({
    required String sellerId,
    required int rating,
    required String comment,
    String? listingId,
  }) async {
    if (!isAuthenticated || _currentUser == null) {
      return {
        'success': false,
        'error': 'Tylko zarejestrowani użytkownicy mogą wystawiać oceny i komentarze.',
      };
    }
    if (_currentUser!.id == sellerId) {
      return {
        'success': false,
        'error': 'Nie możesz ocenić własnego konta.',
      };
    }
    final res = await ApiService.submitSellerReview(
      sellerId: sellerId,
      reviewerId: _currentUser!.id,
      reviewerEmail: _currentUser!.email,
      reviewerName: _currentUser!.name,
      rating: rating,
      comment: comment,
      listingId: listingId,
    );
    if (res['success'] == true) {
      final newAvg = (res['averageRating'] as num?)?.toDouble();
      if (newAvg != null) {
        var changed = false;
        for (var i = 0; i < _listings.length; i++) {
          if (_listings[i].sellerId == sellerId) {
            _listings[i] = _listings[i].copyWith(sellerRating: newAvg);
            changed = true;
          }
        }
        if (changed) {
          notifyListeners();
        }
      }
    }
    return res;
  }
}
