import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../providers/czytella_provider.dart';
import '../models/chat_message.dart';
import '../models/listing.dart';
import '../services/api_service.dart';
import '../services/push_notification_service.dart';
import '../services/url_launcher_service.dart';
import '../widgets/in_app_notification_banner.dart';
import 'listing_detail_screen.dart';
import 'listings_view.dart';
import 'my_shelf_view.dart';
import 'isbn_scanner_view.dart';
import 'chat_list_view.dart';
import 'chat_detail_screen.dart';
import 'community_view.dart';
import 'create_listing_dialog.dart';
import '../widgets/apk_download_dialog.dart';
import '../widgets/cookie_consent_banner.dart';
import 'auth_dialog.dart';
import 'user_profile_dialog.dart';
import 'admin_panel_dialog.dart';
import 'notifications_dialog.dart';
import 'cart_dialog.dart';
import 'buyer_seller_panel_dialog.dart';
import 'ai_book_advisor_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  static const MethodChannel _deepLinkChannel =
      MethodChannel('com.czytella/deep_link');
  int _currentIndex = 0;
  bool _deepLinkHandled = false;
  final InAppNotificationController _notificationBannerController =
      InAppNotificationController();
  StreamSubscription<InAppNotificationItem>? _inAppNotifSub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      _deepLinkChannel.setMethodCallHandler((call) async {
        if (call.method == 'onNewLink' && call.arguments is String) {
          final uri = Uri.tryParse(call.arguments as String);
          if (uri != null) {
            await _handleIncomingUri(uri);
          }
        }
      });
    }
    PushNotificationService.instance.onNotificationTap =
        _handlePushNotificationTap;
    PushNotificationService.instance.onForegroundBanner =
        _handleForegroundPushBanner;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final provider = context.read<CzytellaProvider>();
      _inAppNotifSub = provider.inAppNotifications.listen((item) {
        if (!mounted) return;
        _notificationBannerController.show(
          context,
          item,
          onTap: () {
            if (item.conversationId != null && item.conversationId!.isNotEmpty) {
              _openChatById(item.conversationId!);
            } else {
              NotificationsDialog.show(context);
            }
          },
        );
      });

      final pendingTap =
          PushNotificationService.instance.consumePendingNotificationTap();
      if (pendingTap != null) {
        _handlePushNotificationTap(pendingTap);
      }

      _handleInitialDeepLink();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      context.read<CzytellaProvider>().onAppResumed();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _inAppNotifSub?.cancel();
    _notificationBannerController.dispose();
    if (PushNotificationService.instance.onNotificationTap ==
        _handlePushNotificationTap) {
      PushNotificationService.instance.onNotificationTap = null;
    }
    if (PushNotificationService.instance.onForegroundBanner ==
        _handleForegroundPushBanner) {
      PushNotificationService.instance.onForegroundBanner = null;
    }
    super.dispose();
  }

  void _handleForegroundPushBanner(
    String title,
    String body,
    Map<String, dynamic> data,
  ) {
    if (!mounted) return;
    final type = (data['type'] ?? 'info').toString();
    final convId = data['conversationId']?.toString();
    final senderName = (data['senderName'] ?? '').toString().trim();
    final bookTitle = (data['bookTitle'] ?? '').toString().trim();

    _notificationBannerController.show(
      context,
      InAppNotificationItem(
        id: data['notificationId']?.toString() ??
            DateTime.now().millisecondsSinceEpoch.toString(),
        title: senderName.isNotEmpty ? senderName : title,
        subtitle: bookTitle.isNotEmpty ? bookTitle : null,
        body: body,
        conversationId: convId,
        type: type,
      ),
      onTap: () => _handlePushNotificationTap(data),
    );
  }

  void _handlePushNotificationTap(Map<String, dynamic> data) {
    if (!mounted) return;
    final convId = data['conversationId']?.toString();
    if (convId != null && convId.isNotEmpty) {
      _openChatById(convId);
      return;
    }
    NotificationsDialog.show(context);
  }

  Future<void> _openChatById(String conversationId) async {
    if (!mounted) return;
    final provider = context.read<CzytellaProvider>();
    if (!provider.isInitialized) {
      await Future.delayed(const Duration(milliseconds: 400));
    }
    if (!mounted) return;

    ChatConversation? target;
    for (final c in provider.conversations) {
      if (c.id == conversationId) {
        target = c;
        break;
      }
    }

    if (target == null) {
      await provider.refreshConversations();
      if (!mounted) return;
      for (final c in provider.conversations) {
        if (c.id == conversationId) {
          target = c;
          break;
        }
      }
    }

    if (!mounted) return;
    final isDesktop = MediaQuery.of(context).size.width >= 800;
    if (isDesktop || target == null) {
      if (target != null) {
        provider.selectChatConversation(target.id);
      }
      setState(() => _currentIndex = 3);
      return;
    }

    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (ctx) => ChatDetailScreen(conversation: target!),
      ),
    );
  }

  Future<void> _handleInitialDeepLink() async {
    if (_deepLinkHandled) return;
    try {
      Uri uri = Uri.base;
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
        try {
          final initialLink =
              await _deepLinkChannel.invokeMethod<String>('getInitialLink');
          if (initialLink != null && initialLink.isNotEmpty) {
            final parsed = Uri.tryParse(initialLink);
            if (parsed != null) uri = parsed;
          }
        } catch (_) {}
      }
      await _handleIncomingUri(uri);
    } catch (e) {
      debugPrint('Deep link error: $e');
    }
  }

  Future<void> _handleIncomingUri(Uri uri) async {
    try {
      final payment = uri.queryParameters['payment'];
      final orderId = uri.queryParameters['orderId'];
      final connect = uri.queryParameters['connect'];

      if (payment != null || connect != null) {
        _deepLinkHandled = true;
        final provider = context.read<CzytellaProvider>();
        if (!provider.isInitialized) {
          await Future.delayed(const Duration(milliseconds: 500));
        }
        await Future.wait([
          provider.loadOrders(),
          provider.loadNotifications(),
          provider.refreshListings(),
        ]);
        if (!mounted) return;

        if (payment == 'success') {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                orderId != null && orderId.isNotEmpty
                    ? 'Płatność Stripe zakończona! Zamówienie $orderId zostało zaktualizowane.'
                    : 'Płatność Stripe zakończona pomyślnie!',
              ),
              backgroundColor: const Color(0xFF0A0A0B),
              behavior: SnackBarBehavior.floating,
              duration: const Duration(seconds: 5),
            ),
          );
          BuyerSellerPanelDialog.show(context, initialRole: 0);
        } else if (payment == 'cancelled') {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Płatność Stripe została anulowana. Możesz ją dokończyć w Panelu Kupującego.',
              ),
              backgroundColor: Colors.orange,
              behavior: SnackBarBehavior.floating,
              duration: Duration(seconds: 5),
            ),
          );
          BuyerSellerPanelDialog.show(context, initialRole: 0);
        } else if (connect == 'success') {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Konfiguracja wypłat Stripe Connect zakończona!'),
              backgroundColor: Color(0xFF0A0A0B),
              behavior: SnackBarBehavior.floating,
            ),
          );
          BuyerSellerPanelDialog.show(context, initialRole: 1, initialSubTab: 2);
        } else if (connect == 'refresh') {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Link konfiguracji Stripe wygasł — wygeneruj go ponownie w Panelu Sprzedawcy.',
              ),
              backgroundColor: Colors.orange,
              behavior: SnackBarBehavior.floating,
            ),
          );
          BuyerSellerPanelDialog.show(context, initialRole: 1, initialSubTab: 2);
        }
        return;
      }

      final chatConvId =
          uri.queryParameters['chat'] ?? uri.queryParameters['conversationId'];
      if (chatConvId != null && chatConvId.trim().isNotEmpty) {
        _deepLinkHandled = true;
        await _openChatById(chatConvId.trim());
        return;
      }

      String? listingId = uri.queryParameters['listing'] ?? uri.queryParameters['id'];

      if (listingId == null || listingId.isEmpty) {
        final segments = uri.pathSegments;
        if (segments.length >= 2 &&
            (segments[0] == 'ogloszenie' ||
             segments[0] == 'listing' ||
             segments[0] == 'ksiazka')) {
          listingId = segments[1];
        }
      }

      if (listingId == null || listingId.trim().isEmpty) return;
      _deepLinkHandled = true;

      final provider = context.read<CzytellaProvider>();

      if (!provider.isInitialized) {
        await Future.delayed(const Duration(milliseconds: 400));
      }

      Listing? targetListing;
      try {
        targetListing = provider.allListings.firstWhere(
          (l) => l.id == listingId,
        );
      } catch (_) {
        targetListing = await ApiService.fetchListingById(listingId);
      }

      if (targetListing != null && mounted) {
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (ctx) => ListingDetailScreen(listing: targetListing!),
          ),
        );
      }
    } catch (e) {
      debugPrint('Deep link error: $e');
    }
  }

  Widget _buildActiveView() {
    switch (_currentIndex) {
      case 0:
        return ListingsView(
          onNavigate: (index) => setState(() => _currentIndex = index),
        );
      case 1:
        return const MyShelfView();
      case 2:
        return const IsbnScannerView();
      case 3:
        return const ChatListView();
      case 4:
        return const CommunityView();
      default:
        return ListingsView(
          onNavigate: (index) => setState(() => _currentIndex = index),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    // ignore: unused_local_variable
    final provider = context.watch<CzytellaProvider>();
    final unreadChats = provider.totalUnreadChats;
    final screenWidth = MediaQuery.of(context).size.width;
    final isDesktop = screenWidth >= 800;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      appBar: isDesktop
          ? PreferredSize(
              preferredSize: const Size.fromHeight(66),
              child: Container(
                decoration: BoxDecoration(
                  color: theme.colorScheme.surface,
                  border: Border(
                    bottom: BorderSide(color: theme.dividerColor, width: 1.5),
                  ),
                ),
                child: SafeArea(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1580),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 8),
                        child: Row(
                          children: [
                            // Logo & Branding
                            InkWell(
                              onTap: () => setState(() => _currentIndex = 0),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    width: 8,
                                    height: 28,
                                    color: theme.colorScheme.primary,
                                  ),
                                  const SizedBox(width: 10),
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Text(
                                        'CZYTELLA',
                                        style: TextStyle(
                                          fontSize: 18,
                                          fontWeight: FontWeight.w900,
                                          color: theme.colorScheme.onSurface,
                                          letterSpacing: 0.8,
                                          height: 1.0,
                                        ),
                                      ),
                                      if (screenWidth >= 1200) ...[
                                        const SizedBox(height: 2),
                                        Text(
                                          'Wymiana i sprzedaż książek',
                                          style: TextStyle(
                                            fontSize: 10,
                                            color: theme.colorScheme.onSurfaceVariant,
                                            fontWeight: FontWeight.w500,
                                            letterSpacing: 0.2,
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 16),

                            // Right-aligned Navigation & Action controls
                            Expanded(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerRight,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    // Desktop Navigation Pills
                                    _buildDesktopNavButton(
                                      index: 0,
                                      icon: Icons.explore_outlined,
                                      activeIcon: Icons.explore,
                                      label: 'Ogłoszenia',
                                      count: provider.allListings.length,
                                    ),
                                    const SizedBox(width: 4),
                                    _buildDesktopNavButton(
                                      index: 1,
                                      icon: Icons.auto_stories_outlined,
                                      activeIcon: Icons.auto_stories,
                                      label: 'Moja Półka',
                                      count: provider.userBooks.length,
                                    ),
                                    const SizedBox(width: 4),
                                    _buildDesktopNavButton(
                                      index: 2,
                                      icon: Icons.qr_code_scanner,
                                      activeIcon: Icons.qr_code_scanner,
                                      label: 'Skaner ISBN',
                                    ),
                                    const SizedBox(width: 4),
                                    _buildDesktopNavButton(
                                      index: 3,
                                      icon: Icons.chat_bubble_outline,
                                      activeIcon: Icons.chat_bubble,
                                      label: 'Czat',
                                      badgeCount: unreadChats,
                                    ),
                                    const SizedBox(width: 4),
                                    _buildDesktopNavButton(
                                      index: 4,
                                      icon: Icons.forum_outlined,
                                      activeIcon: Icons.forum,
                                      label: 'Społeczność',
                                    ),

                                    const SizedBox(width: 10),

                                    // AI Book Advisor button
                                    OutlinedButton.icon(
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: theme.colorScheme.primary,
                                        side: BorderSide(
                                          color: theme.colorScheme.primary.withValues(alpha: 0.6),
                                          width: 1,
                                        ),
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 10, vertical: 8),
                                        shape: const RoundedRectangleBorder(
                                          borderRadius: BorderRadius.zero,
                                        ),
                                      ),
                                      icon: Icon(
                                        Icons.auto_awesome,
                                        size: 16,
                                        color: theme.colorScheme.primary,
                                      ),
                                      label: const Text(
                                        'Asystent AI',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 12,
                                        ),
                                      ),
                                      onPressed: () {
                                        Navigator.of(context).push(
                                          MaterialPageRoute(
                                            builder: (_) =>
                                                const AiBookAdvisorScreen(),
                                          ),
                                        );
                                      },
                                    ),

                                    const SizedBox(width: 8),

                                    // BuyCoffee support button
                                    OutlinedButton.icon(
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: theme.colorScheme.onSurface,
                                        side: BorderSide(
                                          color: theme.dividerColor,
                                          width: 1,
                                        ),
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 10, vertical: 8),
                                        shape: const RoundedRectangleBorder(
                                          borderRadius: BorderRadius.zero,
                                        ),
                                      ),
                                      icon: Icon(
                                        Icons.coffee_outlined,
                                        size: 16,
                                        color: theme.colorScheme.onSurface,
                                      ),
                                      label: const Text(
                                        'Wesprzyj',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 12,
                                        ),
                                      ),
                                      onPressed: () =>
                                          UrlLauncherService.openBuyCoffee(),
                                    ),

                                    const SizedBox(width: 8),

                                    // Mobile APK button
                                    OutlinedButton.icon(
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: theme.colorScheme.onSurface,
                                        side: BorderSide(
                                          color: theme.dividerColor,
                                          width: 1,
                                        ),
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 10, vertical: 8),
                                        shape: const RoundedRectangleBorder(
                                          borderRadius: BorderRadius.zero,
                                        ),
                                      ),
                                      icon: Icon(Icons.android_rounded,
                                          size: 17,
                                          color: theme.colorScheme.onSurface),
                                      label: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Text(
                                            'Pobierz APK',
                                            style: TextStyle(
                                              fontWeight: FontWeight.w700,
                                              fontSize: 12,
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 5, vertical: 1),
                                            color: theme.colorScheme.onSurface,
                                            child: Text(
                                              'v1.0',
                                              style: TextStyle(
                                                fontSize: 9,
                                                color: theme.colorScheme.surface,
                                                fontWeight: FontWeight.w800,
                                                fontFeatures: const [
                                                  FontFeature.tabularFigures()
                                                ],
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      onPressed: () =>
                                          ApkDownloadDialog.show(context),
                                    ),

                                    const SizedBox(width: 8),

                                    // "+ Dodaj ogłoszenie" button
                                    FilledButton.icon(
                                      style: FilledButton.styleFrom(
                                        backgroundColor: theme.colorScheme.primary,
                                        foregroundColor: Colors.white,
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 14, vertical: 10),
                                        shape: const RoundedRectangleBorder(
                                          borderRadius: BorderRadius.zero,
                                        ),
                                      ),
                                      icon: const Icon(Icons.add, size: 16),
                                      label: const Text(
                                        'Dodaj ogłoszenie',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 12,
                                        ),
                                      ),
                                      onPressed: () async {
                                        if (!provider.isAuthenticated) {
                                          final loggedIn =
                                              await AuthDialog.show(context);
                                          if (loggedIn != true ||
                                              !context.mounted) {
                                            return;
                                          }
                                        }
                                        if (!context.mounted) {
                                          return;
                                        }
                                        CreateListingDialog.show(context);
                                      },
                                    ),

                                    const SizedBox(width: 6),

                                    // Dark / Light Theme Toggle Button
                                    IconButton(
                                      icon: Icon(
                                        provider.themeMode == ThemeMode.dark
                                            ? Icons.light_mode_outlined
                                            : Icons.dark_mode_outlined,
                                        size: 20,
                                        color: theme.colorScheme.onSurface,
                                      ),
                                      tooltip: provider.themeMode == ThemeMode.dark
                                          ? 'Przełącz na motyw jasny'
                                          : 'Przełącz na motyw ciemny',
                                      onPressed: () => provider.toggleTheme(),
                                    ),

                                    // Buyer & Seller Panel Button
                                    IconButton(
                                      icon: Badge(
                                        isLabelVisible:
                                            provider.pendingSellerActionsCount > 0,
                                        backgroundColor: theme.colorScheme.primary,
                                        label: Text(
                                            '${provider.pendingSellerActionsCount}'),
                                        child: Icon(
                                          Icons.storefront_outlined,
                                          size: 20,
                                          color: theme.colorScheme.onSurface,
                                        ),
                                      ),
                                      tooltip: 'Panel Kupującego i Sprzedawcy',
                                      onPressed: () =>
                                          BuyerSellerPanelDialog.show(context),
                                    ),

                                    // Shopping Cart Button
                                    IconButton(
                                      icon: Badge(
                                        isLabelVisible:
                                            provider.cartItemCount > 0,
                                        backgroundColor: theme.colorScheme.primary,
                                        label: Text('${provider.cartItemCount}'),
                                        child: Icon(
                                          Icons.shopping_cart_outlined,
                                          size: 20,
                                          color: theme.colorScheme.onSurface,
                                        ),
                                      ),
                                      tooltip: 'Koszyk i zakupy',
                                      onPressed: () => CartDialog.show(context),
                                    ),

                                    // Notifications Bell Button
                                    IconButton(
                                      icon: Badge(
                                        isLabelVisible:
                                            provider.unreadNotificationsCount > 0,
                                        backgroundColor: theme.colorScheme.primary,
                                        label: Text(
                                            '${provider.unreadNotificationsCount}'),
                                        child: Icon(
                                          Icons.notifications_outlined,
                                          size: 20,
                                          color: theme.colorScheme.onSurface,
                                        ),
                                      ),
                                      tooltip: 'Powiadomienia',
                                      onPressed: () =>
                                          NotificationsDialog.show(context),
                                    ),

                                    // Quick Admin Panel Button (only for admins)
                                    if (provider.isAdmin) ...[
                                      const SizedBox(width: 4),
                                      Tooltip(
                                        message: 'Panel Administratora',
                                        child: FilledButton.tonalIcon(
                                          style: FilledButton.styleFrom(
                                            backgroundColor:
                                                const Color(0xFFFFC107)
                                                    .withOpacity(0.22),
                                            foregroundColor: isDark
                                                ? const Color(0xFFFFD54F)
                                                : const Color(0xFF8D6E00),
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 10, vertical: 8),
                                            shape: RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(10),
                                              side: const BorderSide(
                                                  color: Color(0xFFFFC107),
                                                  width: 1),
                                            ),
                                          ),
                                          icon: const Icon(
                                              Icons.shield_rounded,
                                              size: 16),
                                          label: const Text(
                                            'Admin',
                                            style: TextStyle(
                                              fontWeight: FontWeight.w800,
                                              fontSize: 12,
                                            ),
                                          ),
                                          onPressed: () =>
                                              AdminPanelDialog.show(context),
                                        ),
                                      ),
                                    ],

                                    const SizedBox(width: 6),

                                    // User Account Button
                                    if (provider.isAuthenticated)
                                      InkWell(
                                        onTap: () => UserProfileDialog.show(
                                          context,
                                          onNavigateToShelf: () =>
                                              setState(() => _currentIndex = 1),
                                          onNavigateToListings: () =>
                                              setState(() => _currentIndex = 0),
                                        ),
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 10, vertical: 6),
                                          decoration: BoxDecoration(
                                            border: Border.all(
                                              color: theme.dividerColor,
                                            ),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Container(
                                                width: 24,
                                                height: 24,
                                                alignment: Alignment.center,
                                                color: theme.colorScheme.primary,
                                                child: Builder(
                                                  builder: (_) {
                                                    final avatarUrl =
                                                        ApiService.resolveImageUrl(
                                                            provider.currentUser
                                                                ?.avatarUrl);
                                                    final fallback = Text(
                                                      provider
                                                          .currentUser!.initials,
                                                      style: const TextStyle(
                                                        color: Colors.white,
                                                        fontSize: 10,
                                                        fontWeight:
                                                            FontWeight.w800,
                                                      ),
                                                    );
                                                    if (avatarUrl == null) {
                                                      return fallback;
                                                    }
                                                    return Image.network(
                                                      avatarUrl,
                                                      width: 24,
                                                      height: 24,
                                                      fit: BoxFit.cover,
                                                      errorBuilder:
                                                          (_, __, ___) =>
                                                              fallback,
                                                    );
                                                  },
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              ConstrainedBox(
                                                constraints:
                                                    const BoxConstraints(
                                                        maxWidth: 100),
                                                child: Text(
                                                  provider.currentUser!.name,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    fontWeight:
                                                        FontWeight.w700,
                                                    fontSize: 12,
                                                    color: theme.colorScheme.onSurface,
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 2),
                                              Icon(
                                                  Icons.arrow_drop_down,
                                                  size: 16,
                                                  color: theme.colorScheme.onSurface),
                                            ],
                                          ),
                                        ),
                                      )
                                    else
                                      OutlinedButton.icon(
                                        style: OutlinedButton.styleFrom(
                                          foregroundColor:
                                              theme.colorScheme.onSurface,
                                          side: BorderSide(
                                              color: theme.colorScheme.onSurface),
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 12, vertical: 8),
                                          shape: const RoundedRectangleBorder(
                                            borderRadius: BorderRadius.zero,
                                          ),
                                        ),
                                        icon: const Icon(
                                            Icons.person_outline_rounded,
                                            size: 16),
                                        label: const Text(
                                          'Zaloguj się',
                                          style: TextStyle(
                                            fontWeight: FontWeight.w700,
                                            fontSize: 12,
                                          ),
                                        ),
                                        onPressed: () =>
                                            AuthDialog.show(context),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            )
          : null,
      body: Stack(
        children: [
          Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: isDesktop ? 1580 : double.infinity,
              ),
              child: _buildActiveView(),
            ),
          ),
          const CookieConsentBanner(),
        ],
      ),
      floatingActionButton: isDesktop
          ? null
          : Padding(
              padding: EdgeInsets.only(
                bottom: (_currentIndex == 0 ||
                        (_currentIndex == 1 && provider.isAuthenticated))
                    ? 68
                    : 0,
              ),
              child: FloatingActionButton.extended(
                heroTag: 'ai_book_advisor_fab',
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const AiBookAdvisorScreen(),
                    ),
                  );
                },
                icon: const Icon(Icons.auto_awesome),
                label: const Text('Doradca AI'),
              ),
            ),
      bottomNavigationBar: isDesktop
          ? null
          : MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: MediaQuery.of(context)
                    .textScaler
                    .clamp(maxScaleFactor: 1.0),
              ),
              child: NavigationBar(
                labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
                selectedIndex: _currentIndex,
                onDestinationSelected: (index) {
                  setState(() => _currentIndex = index);
                },
              destinations: [
                const NavigationDestination(
                  icon: Icon(Icons.explore_outlined),
                  selectedIcon: Icon(Icons.explore),
                  label: 'Ogłoszenia',
                ),
                const NavigationDestination(
                  icon: Icon(Icons.auto_stories_outlined),
                  selectedIcon: Icon(Icons.auto_stories),
                  label: 'Moja Półka',
                ),
                const NavigationDestination(
                  icon: Icon(Icons.qr_code_scanner),
                  selectedIcon: Icon(Icons.qr_code_scanner_outlined),
                  label: 'Skaner ISBN',
                ),
                NavigationDestination(
                  icon: Badge(
                    isLabelVisible: unreadChats > 0,
                    label: Text('$unreadChats'),
                    child: const Icon(Icons.chat_bubble_outline),
                  ),
                  selectedIcon: Badge(
                    isLabelVisible: unreadChats > 0,
                    label: Text('$unreadChats'),
                    child: const Icon(Icons.chat_bubble),
                  ),
                  label: 'Czat',
                ),
                const NavigationDestination(
                  icon: Icon(Icons.forum_outlined),
                  selectedIcon: Icon(Icons.forum),
                  label: 'Społeczność',
                ),
              ],
            ),
          ),
    );
  }

  Widget _buildDesktopNavButton({
    required int index,
    required IconData icon,
    required IconData activeIcon,
    required String label,
    int? count,
    int? badgeCount,
  }) {
    final isSelected = _currentIndex == index;
    final theme = Theme.of(context);
    final accent = theme.colorScheme.primary;
    final onSurface = theme.colorScheme.onSurface;
    final muted = theme.colorScheme.onSurfaceVariant;

    return InkWell(
      onTap: () => setState(() => _currentIndex = index),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: isSelected ? accent : Colors.transparent,
              width: 2.5,
            ),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Badge(
              isLabelVisible: (badgeCount != null && badgeCount > 0),
              backgroundColor: accent,
              label: Text('$badgeCount'),
              child: Icon(
                isSelected ? activeIcon : icon,
                size: 18,
                color: isSelected ? accent : muted,
              ),
            ),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                color: isSelected ? onSurface : muted,
                letterSpacing: 0.1,
              ),
            ),
            if (count != null) ...[
              const SizedBox(width: 6),
              Text(
                '$count',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                  color: isSelected ? accent : muted,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
