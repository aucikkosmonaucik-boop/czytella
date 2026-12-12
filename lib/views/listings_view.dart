import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/listing.dart';
import '../providers/czytella_provider.dart';
import '../services/url_launcher_service.dart';
import '../widgets/book_card.dart';
import '../widgets/book_cover_widget.dart';
import '../widgets/desktop_footer.dart';
import 'listing_detail_screen.dart';
import '../widgets/location_filter_sheet.dart';
import '../widgets/user_avatar.dart';
import 'create_listing_dialog.dart';
import 'auth_dialog.dart';
import 'user_profile_dialog.dart';
import 'admin_panel_dialog.dart';
import 'notifications_dialog.dart';
import 'cart_dialog.dart';
import 'buyer_seller_panel_dialog.dart';

class ListingsView extends StatefulWidget {
  final Function(int)? onNavigate;

  const ListingsView({super.key, this.onNavigate});

  @override
  State<ListingsView> createState() => _ListingsViewState();
}

class _ListingsViewState extends State<ListingsView> with WidgetsBindingObserver {
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<CzytellaProvider>().refreshListings();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      context.read<CzytellaProvider>().refreshListings();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final provider = context.watch<CzytellaProvider>();
    final listings = provider.filteredListings;

    final screenWidth = MediaQuery.of(context).size.width;
    final isDesktop = screenWidth >= 800;

    final hasActiveLocationFilter =
        provider.radiusFilterKm != null || provider.selectedCityFilter != null;

    if (isDesktop) {
      return _buildDesktopLayout(context, theme, provider, listings);
    } else {
      return _buildMobileLayout(
          context, theme, provider, listings, hasActiveLocationFilter);
    }
  }

  // ==========================================
  // DESKTOP PC MODERN LAYOUT
  // ==========================================
  Widget _buildDesktopLayout(
    BuildContext context,
    ThemeData theme,
    CzytellaProvider provider,
    List<Listing> listings,
  ) {
    final screenWidth = MediaQuery.of(context).size.width;
    final int crossAxisCount =
        screenWidth >= 1420 ? 4 : (screenWidth >= 1020 ? 3 : 2);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: CustomScrollView(
        slivers: [
          // Swiss Desktop Filter Bar
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
              child: Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surface,
                  border: Border.all(
                    color: theme.dividerColor,
                    width: 1,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Search bar + City picker
                    Row(
                      children: [
                        Expanded(
                          child: Container(
                            height: 46,
                            decoration: BoxDecoration(
                              color: theme.scaffoldBackgroundColor,
                              border: Border.all(
                                color: theme.dividerColor,
                                width: 1,
                              ),
                            ),
                            child: TextField(
                              controller: _searchController,
                              onChanged: (val) => provider.setSearchQuery(val),
                              style: TextStyle(
                                color: theme.colorScheme.onSurface,
                                fontSize: 14,
                              ),
                              decoration: InputDecoration(
                                hintText:
                                    'Szukaj po tytule, autorze, kategorii lub numerze ISBN...',
                                hintStyle: TextStyle(
                                  fontSize: 14,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                                prefixIcon: Icon(Icons.search,
                                    size: 20,
                                    color: theme.colorScheme.primary),
                                suffixIcon: provider.searchQuery.isNotEmpty
                                    ? IconButton(
                                        icon: const Icon(Icons.clear, size: 18),
                                        onPressed: () {
                                          _searchController.clear();
                                          provider.setSearchQuery('');
                                        },
                                      )
                                    : null,
                                filled: false,
                                border: InputBorder.none,
                                enabledBorder: InputBorder.none,
                                focusedBorder: InputBorder.none,
                                contentPadding:
                                    const EdgeInsets.symmetric(vertical: 12),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    // Filter row: Type tabs & Radius chips
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        // Deal Type: All / Exchange / Sale
                        _buildFilterPill(
                          label: 'Wszystkie (${provider.allListings.length})',
                          isSelected: provider.typeFilter == null,
                          onTap: () => provider.setTypeFilter(null),
                        ),
                        _buildFilterPill(
                          label: 'Na wymianę',
                          isSelected: provider.typeFilter == ListingType.exchange,
                          onTap: () => provider.setTypeFilter(
                            provider.typeFilter == ListingType.exchange
                                ? null
                                : ListingType.exchange,
                          ),
                        ),
                        _buildFilterPill(
                          label: 'Na sprzedaż',
                          isSelected: provider.typeFilter == ListingType.sale,
                          onTap: () => provider.setTypeFilter(
                            provider.typeFilter == ListingType.sale
                                ? null
                                : ListingType.sale,
                          ),
                        ),
                        _buildFilterPill(
                          label:
                              'Aukcje (${provider.allListings.where((l) => l.isAuction).length})',
                          isSelected: provider.typeFilter == ListingType.auction,
                          onTap: () => provider.setTypeFilter(
                            provider.typeFilter == ListingType.auction
                                ? null
                                : ListingType.auction,
                          ),
                        ),
                        _buildGenreFilterMenu(context, provider),

                        // Clear filters button
                        if (provider.radiusFilterKm != null ||
                            provider.typeFilter != null ||
                            provider.selectedCityFilter != null ||
                            provider.categoryFilter != null ||
                            provider.searchQuery.isNotEmpty)
                          ActionChip(
                            avatar: const Icon(Icons.close, size: 14),
                            label: const Text('Wyczyść filtry'),
                            onPressed: () {
                              _searchController.clear();
                              provider.resetFilters();
                            },
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),

          // Recently Viewed Products Strip (Desktop)
          if (provider.recentlyViewedListings.isNotEmpty)
            SliverToBoxAdapter(
              child: _buildRecentlyViewedSection(
                context,
                theme,
                provider,
                isDesktop: true,
              ),
            ),

          // Subheader: Result Count & Active Filters Summary
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 12),
              child: Row(
                children: [
                  Text(
                    'Oferty społeczności (${listings.length})',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w900,
                      color: isDark ? Colors.white : Colors.grey.shade900,
                      letterSpacing: -0.3,
                    ),
                  ),
                  const Spacer(),
                  if (provider.radiusFilterKm != null)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        border: Border.all(
                          color: theme.colorScheme.primary,
                        ),
                      ),
                      child: Text(
                        'Promień: ${provider.radiusFilterKm!.toInt()} km od ${provider.currentCity}',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          fontFeatures: const [FontFeature.tabularFigures()],
                          color: theme.colorScheme.primary,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),

          // Grid of Listings
          if (listings.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: _buildEmptyState(context, provider),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              sliver: SliverGrid(
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: crossAxisCount,
                  mainAxisExtent: 204,
                  crossAxisSpacing: 16,
                  mainAxisSpacing: 16,
                ),
                delegate: SliverChildBuilderDelegate(
                  (context, index) {
                    return ListingCard(
                      listing: listings[index],
                      margin: EdgeInsets.zero,
                    );
                  },
                  childCount: listings.length,
                ),
              ),
            ),

          const SliverToBoxAdapter(
            child: SizedBox(height: 48),
          ),

          // Desktop Footer
          SliverToBoxAdapter(
            child: DesktopFooter(
              onNavigate: widget.onNavigate,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRecentlyViewedSection(
    BuildContext context,
    ThemeData theme,
    CzytellaProvider provider, {
    required bool isDesktop,
  }) {
    final recent = provider.recentlyViewedListings;
    if (recent.isEmpty) return const SizedBox.shrink();
    final isDark = theme.brightness == Brightness.dark;
    final horizontalPad = isDesktop ? 20.0 : 16.0;

    return Padding(
      padding: EdgeInsets.fromLTRB(horizontalPad, 4, horizontalPad, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.history_rounded,
                size: 18,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(width: 6),
              Text(
                'Ostatnio oglądane (${recent.length})',
                style: (isDesktop
                        ? theme.textTheme.titleSmall
                        : theme.textTheme.labelLarge)
                    ?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: isDark ? Colors.white : Colors.grey.shade900,
                ),
              ),
              const Spacer(),
              TextButton(
                onPressed: provider.clearRecentlyViewed,
                style: TextButton.styleFrom(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(
                  'Wyczyść',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 98,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: recent.length,
              separatorBuilder: (_, __) => const SizedBox(width: 10),
              itemBuilder: (ctx, i) {
                final item = recent[i];
                final priceOrType = item.price != null
                    ? '${item.price!.toStringAsFixed(0)} zł'
                    : item.type.shortBadge;
                return InkWell(
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => ListingDetailScreen(listing: item),
                      ),
                    );
                  },
                  child: Container(
                    width: isDesktop ? 248 : 224,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surface,
                      border: Border.all(
                        color: theme.dividerColor,
                        width: 1,
                      ),
                    ),
                    child: Row(
                      children: [
                        BookCoverWidget(
                          book: item.book,
                          width: 48,
                          height: 74,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                item.book.title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12.5,
                                  height: 1.2,
                                  color: theme.colorScheme.onSurface,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                priceOrType,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 12,
                                  color: Color(0xFFE4002B),
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                item.city,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // MOBILE RESPONSIVE LAYOUT
  // ==========================================
  Widget _buildMobileLayout(
    BuildContext context,
    ThemeData theme,
    CzytellaProvider provider,
    List<Listing> listings,
    bool hasActiveLocationFilter,
  ) {
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      body: RefreshIndicator(
        color: theme.colorScheme.primary,
        onRefresh: () => provider.refreshListings(),
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            // App Bar with Search & Location indicator
            SliverAppBar(
              floating: true,
              pinned: true,
              snap: false,
              elevation: 0,
              automaticallyImplyLeading: false,
              title: Row(
                children: [
                  Container(
                    width: 6,
                    height: 20,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      'CZYTELLA',
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.8,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                  ),
                ],
              ),
              actions: [
                IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: Icon(
                    Icons.coffee_rounded,
                    color: isDark
                        ? const Color(0xFFFFCA28)
                        : const Color(0xFFB27B00),
                  ),
                  tooltip: 'Wesprzyj czytella.pl na BuyCoffee',
                  onPressed: () => UrlLauncherService.openBuyCoffee(),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: Icon(
                    provider.themeMode == ThemeMode.dark
                        ? Icons.light_mode_rounded
                        : Icons.dark_mode_outlined,
                    color: provider.themeMode == ThemeMode.dark
                        ? Colors.amber
                        : null,
                  ),
                  tooltip: provider.themeMode == ThemeMode.dark
                      ? 'Motyw jasny'
                      : 'Motyw ciemny',
                  onPressed: () => provider.toggleTheme(),
                ),
                if (provider.isAdmin)
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.shield_rounded,
                        color: Color(0xFFFFC107)),
                    tooltip: 'Panel Administratora',
                    onPressed: () => AdminPanelDialog.show(context),
                  ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: Badge(
                    isLabelVisible: provider.pendingSellerActionsCount > 0,
                    label: Text('${provider.pendingSellerActionsCount}'),
                    child: const Icon(Icons.storefront_outlined),
                  ),
                  tooltip: 'Panel sprzedawcy',
                  onPressed: () =>
                      BuyerSellerPanelDialog.show(context, initialRole: 1),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: Badge(
                    isLabelVisible: provider.cartItemCount > 0,
                    label: Text('${provider.cartItemCount}'),
                    child: const Icon(Icons.shopping_cart_outlined),
                  ),
                  tooltip: 'Koszyk i zakupy',
                  onPressed: () => CartDialog.show(context),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: Badge(
                    isLabelVisible: provider.unreadNotificationsCount > 0,
                    label: Text('${provider.unreadNotificationsCount}'),
                    child: const Icon(Icons.notifications_outlined),
                  ),
                  tooltip: 'Powiadomienia',
                  onPressed: () => NotificationsDialog.show(context),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: provider.isAuthenticated
                    ? UserAvatar(
                        avatarUrl: provider.currentUser?.avatarUrl,
                        name: provider.currentUser!.name,
                        radius: 13,
                        backgroundColor: const Color(0xFF0A0A0B),
                        textColor: Colors.white,
                        fontSize: 10,
                      )
                    : const Icon(Icons.person_outline_rounded),
                tooltip: provider.isAuthenticated
                    ? 'Mój profil ()'
                    : 'Zaloguj się / Rejestracja',
                onPressed: () {
                  if (provider.isAuthenticated) {
                    UserProfileDialog.show(
                      context,
                      onNavigateToShelf: () => widget.onNavigate?.call(1),
                      onNavigateToListings: () => widget.onNavigate?.call(0),
                    );
                  } else {
                    AuthDialog.show(context);
                  }
                },
              ),
            ],
            bottom: PreferredSize(
              preferredSize: const Size.fromHeight(115),
              child: Column(
                children: [
                  // Search TextField
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: Container(
                      height: 44,
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surfaceVariant.withOpacity(0.5),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: TextField(
                        controller: _searchController,
                        onChanged: (val) => provider.setSearchQuery(val),
                        style: TextStyle(
                          color: isDark ? Colors.white : Colors.black87,
                          fontSize: 14,
                        ),
                        decoration: InputDecoration(
                          hintText: 'Szukaj tytułu, autora, ISBN...',
                          hintStyle: TextStyle(
                            fontSize: 14,
                            color: isDark
                                ? Colors.grey.shade400
                                : Colors.grey.shade600,
                          ),
                          prefixIcon: Icon(Icons.search,
                              size: 20,
                              color: isDark
                                  ? theme.colorScheme.primary
                                  : Colors.grey.shade700),
                          suffixIcon: provider.searchQuery.isNotEmpty
                              ? IconButton(
                                  icon: const Icon(Icons.clear, size: 18),
                                  onPressed: () {
                                    _searchController.clear();
                                    provider.setSearchQuery('');
                                  },
                                )
                              : null,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          contentPadding:
                              const EdgeInsets.symmetric(vertical: 10),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),

                  // Horizontal Quick Filters Bar
                  SizedBox(
                    height: 48,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      children: [
                        // City quick chip
                        ActionChip(
                          avatar: const Icon(Icons.place, size: 16),
                          label: Text(
                              provider.selectedCityFilter ?? 'Miasto: Wszystkie'),
                          onPressed: () => LocationFilterSheet.show(context),
                        ),
                        const SizedBox(width: 8),

                        // Type: Exchange filter
                        FilterChip(
                          label: const Text('Na wymianę'),
                          selected: provider.typeFilter == ListingType.exchange,
                          onSelected: (selected) {
                            provider.setTypeFilter(
                                selected ? ListingType.exchange : null);
                          },
                        ),
                        const SizedBox(width: 8),

                        // Type: Sale filter
                        FilterChip(
                          label: const Text('Na sprzedaż'),
                          selected: provider.typeFilter == ListingType.sale,
                          onSelected: (selected) {
                            provider.setTypeFilter(
                                selected ? ListingType.sale : null);
                          },
                        ),
                        const SizedBox(width: 8),

                        // Type: Auction filter
                        FilterChip(
                          avatar: const Icon(Icons.gavel_rounded, size: 15),
                          showCheckmark: false,
                          label: Text(
                            'Aukcje (${provider.allListings.where((l) => l.isAuction).length})',
                            maxLines: 1,
                            softWrap: false,
                          ),
                          selected: provider.typeFilter == ListingType.auction,
                          onSelected: (selected) {
                            provider.setTypeFilter(
                                selected ? ListingType.auction : null);
                          },
                        ),
                        const SizedBox(width: 8),

                        // Genre filter dropdown
                        _buildGenreFilterMenu(context, provider, isCompact: true),
                        if (hasActiveLocationFilter ||
                            provider.typeFilter != null ||
                            provider.categoryFilter != null ||
                            provider.searchQuery.isNotEmpty) ...[
                          const SizedBox(width: 8),
                          ActionChip(
                            avatar: const Icon(Icons.close, size: 14),
                            label: const Text('Resetuj filtry'),
                            onPressed: () {
                              _searchController.clear();
                              provider.resetFilters();
                            },
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 6),
                ],
              ),
            ),
          ),

          // Recently Viewed Products Strip (Mobile)
          if (provider.recentlyViewedListings.isNotEmpty)
            SliverToBoxAdapter(
              child: _buildRecentlyViewedSection(
                context,
                theme,
                provider,
                isDesktop: false,
              ),
            ),

          // Subheader: Result Count & Active Filters summary
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
              child: Row(
                children: [
                  Text(
                    'Oferty społeczności (${listings.length})',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white : Colors.grey.shade800,
                    ),
                  ),
                  const Spacer(),
                  if (provider.radiusFilterKm != null)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: isDark
                            ? const Color(0xFF1E3520)
                            : Colors.green.shade50,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: isDark
                              ? const Color(0xFF2E6335)
                              : Colors.green.shade200,
                        ),
                      ),
                      child: Text(
                        '📍 Promień: ${provider.radiusFilterKm!.toInt()} km',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: isDark
                              ? const Color(0xFFA5F098)
                              : Colors.green.shade800,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),

          // Responsive Listings Grid: 1-col on mobile
          if (listings.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: _buildEmptyState(context, provider),
            )
          else
            SliverList(
              delegate: SliverChildBuilderDelegate(
                (context, index) {
                  return ListingCard(
                    listing: listings[index],
                  );
                },
                childCount: listings.length,
              ),
            ),

          const SliverToBoxAdapter(
            child: SizedBox(height: 56),
          ),

          // Mobile Footer
          SliverToBoxAdapter(
            child: DesktopFooter(
              onNavigate: widget.onNavigate,
            ),
          ),

          const SliverToBoxAdapter(
            child: SizedBox(height: 80),
          ),
        ],
      ),
    ),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.add),
        label: const Text('Dodaj ogłoszenie'),
        onPressed: () async {
          final provider = context.read<CzytellaProvider>();
          if (!provider.isAuthenticated) {
            final loggedIn = await AuthDialog.show(context);
            if (loggedIn != true || !context.mounted) {
              return;
            }
          }
          if (!context.mounted) {
            return;
          }
          CreateListingDialog.show(context);
        },
      ),
    );
  }

  Widget _buildGenreFilterMenu(
    BuildContext context,
    CzytellaProvider provider, {
    bool isCompact = false,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final selectedGenre = provider.categoryFilter;
    final isSelected = selectedGenre != null && selectedGenre.isNotEmpty;
    final categoryCounts = provider.allGenreCounts;
    const allGenresSentinel = '__all_genres__';

    return PopupMenuButton<String>(
      tooltip: 'Filtruj po gatunku książki',
      offset: const Offset(0, 42),
      constraints: const BoxConstraints(maxHeight: 420, minWidth: 240),
      color: theme.colorScheme.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.zero,
        side: BorderSide(
          color: theme.dividerColor,
        ),
      ),
      onSelected: (value) {
        if (value == allGenresSentinel) {
          provider.setCategoryFilter(null);
        } else {
          provider.setCategoryFilter(value);
        }
      },
      itemBuilder: (ctx) {
        final items = <PopupMenuEntry<String>>[
          PopupMenuItem<String>(
            value: allGenresSentinel,
            child: Row(
              children: [
                Icon(
                  !isSelected ? Icons.check_rounded : Icons.apps_rounded,
                  size: 18,
                  color: !isSelected
                      ? theme.colorScheme.primary
                      : theme.colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Wszystkie gatunki',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight:
                          !isSelected ? FontWeight.bold : FontWeight.w500,
                      color: isDark ? Colors.white : Colors.grey.shade900,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const PopupMenuDivider(height: 1),
        ];

        if (categoryCounts.isEmpty) {
          items.add(
            PopupMenuItem<String>(
              enabled: false,
              child: Text(
                'Brak przypisanych gatunków',
                style: TextStyle(
                  fontSize: 12,
                  color: isDark ? Colors.grey.shade500 : Colors.grey.shade600,
                ),
              ),
            ),
          );
        } else {
          for (final entry in categoryCounts.entries) {
            final isItemSelected =
                selectedGenre?.toLowerCase() == entry.key.toLowerCase();
            items.add(
              PopupMenuItem<String>(
                value: entry.key,
                child: Row(
                  children: [
                    Icon(
                      isItemSelected
                          ? Icons.check_rounded
                          : Icons.menu_book_outlined,
                      size: 17,
                      color: isItemSelected
                          ? theme.colorScheme.primary
                          : theme.colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        entry.key,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: isItemSelected
                              ? FontWeight.bold
                              : FontWeight.normal,
                          color: isDark ? Colors.white : Colors.grey.shade900,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '(${entry.value})',
                      style: TextStyle(
                        fontSize: 11,
                        color: isDark
                            ? Colors.grey.shade400
                            : Colors.grey.shade600,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }
        }

        return items;
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: EdgeInsets.symmetric(
          horizontal: isCompact ? 12 : 14,
          vertical: isCompact ? 7 : 8,
        ),
        decoration: BoxDecoration(
          color: isSelected ? theme.colorScheme.primary : Colors.transparent,
          border: Border.all(
            color: isSelected ? theme.colorScheme.primary : theme.dividerColor,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.menu_rounded,
              size: 16,
              color: isSelected
                  ? Colors.white
                  : (isDark ? Colors.grey.shade300 : Colors.grey.shade700),
            ),
            const SizedBox(width: 6),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 160),
              child: Text(
                isSelected ? selectedGenre : 'Gatunek książki',
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                  color: isSelected
                      ? Colors.white
                      : (isDark ? Colors.grey.shade200 : Colors.grey.shade800),
                ),
              ),
            ),
            const SizedBox(width: 4),
            Icon(
              Icons.keyboard_arrow_down_rounded,
              size: 16,
              color: isSelected
                  ? Colors.white
                  : (isDark ? Colors.grey.shade300 : Colors.grey.shade700),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFilterPill({
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    final theme = Theme.of(context);
    final accent = theme.colorScheme.primary;
    return InkWell(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? accent : Colors.transparent,
          border: Border.all(
            color: isSelected ? accent : theme.dividerColor,
            width: 1,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
            fontFeatures: const [FontFeature.tabularFigures()],
            color: isSelected ? Colors.white : theme.colorScheme.onSurface,
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context, CzytellaProvider provider) {
    if (provider.allListings.isEmpty) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: Colors.green.shade50,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.green.shade200, width: 2),
                ),
                child: const Icon(
                  Icons.auto_stories_outlined,
                  size: 44,
                  color: Color(0xFFE4002B),
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Brak aktywnych ogłoszeń',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                  letterSpacing: -0.3,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Text(
                  'Bądź pierwszą osobą, która doda książkę na wymianę lub sprzedaż! Wystaw książkę w kilka sekund i wymieniaj się z sąsiadami.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    color: Colors.grey.shade600,
                    height: 1.4,
                  ),
                ),
              ),
              const SizedBox(height: 18),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF0A0A0B),
                  padding: const EdgeInsets.symmetric(
                      horizontal: 20, vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: const Icon(Icons.add, size: 18),
                label: const Text(
                  'Dodaj pierwsze ogłoszenie',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                ),
                onPressed: () async {
                  final provider = context.read<CzytellaProvider>();
                  if (!provider.isAuthenticated) {
                    final loggedIn = await AuthDialog.show(context);
                    if (loggedIn != true || !context.mounted) {
                      return;
                    }
                  }
                  if (!context.mounted) {
                    return;
                  }
                  CreateListingDialog.show(context);
                },
              ),
            ],
          ),
        ),
      );
    }

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: Colors.amber.shade50,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.location_off_outlined,
                size: 44,
                color: Colors.amber.shade800,
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Brak ofert w wybranej lokalizacji',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              provider.radiusFilterKm != null
                  ? 'Nie znaleziono książek w promieniu ${provider.radiusFilterKm!.toInt()} km od ${provider.currentCity}. Zwiększ promień lub zmień miasto, aby zobaczyć więcej ogłoszeń.'
                  : 'Brak książek spełniających wybrane kryteria wyszukiwania.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
            ),
            const SizedBox(height: 18),
            Wrap(
              spacing: 10,
              children: [
                if (provider.radiusFilterKm != null)
                  FilledButton.tonal(
                    onPressed: () => provider.setRadiusFilter(25.0),
                    child: const Text('Zwiększ promień do 25 km'),
                  ),
                OutlinedButton(
                  onPressed: () {
                    _searchController.clear();
                    provider.resetFilters();
                  },
                  child: const Text('Wyczyść wszystkie filtry'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
