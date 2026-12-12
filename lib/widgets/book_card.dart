import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/listing.dart';
import '../models/book.dart';
import '../providers/czytella_provider.dart';
import '../services/distance_service.dart';
import '../views/listing_detail_screen.dart';
import '../views/cart_dialog.dart';
import 'book_cover_widget.dart';
import 'cart_toast.dart';

class ListingCard extends StatefulWidget {
  final Listing listing;
  final EdgeInsetsGeometry? margin;

  const ListingCard({
    super.key,
    required this.listing,
    this.margin,
  });

  @override
  State<ListingCard> createState() => _ListingCardState();
}

class _ListingCardState extends State<ListingCard> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final listing = widget.listing;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final provider = context.watch<CzytellaProvider>();
    final isForeign = DistanceService.isForeignCity(listing.city) ||
        DistanceService.isForeignCity(provider.currentCity);
    final distanceKm = provider.getDistanceFromUser(listing);
    final isNearby = !isForeign && distanceKm <= 5.0;

    final highlightColor = theme.colorScheme.primary;
    final hairline = theme.dividerColor;
    final borderColor = _isHovered
        ? highlightColor
        : (isNearby ? highlightColor.withOpacity(0.55) : hairline);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        margin: widget.margin ??
            const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        child: Material(
          color: _isHovered
              ? Color.alphaBlend(
                  highlightColor.withOpacity(isDark ? 0.08 : 0.03),
                  theme.cardColor)
              : theme.cardColor,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.zero,
            side: BorderSide(
              color: borderColor,
              width: _isHovered ? 1.5 : 1.0,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            hoverColor: highlightColor.withOpacity(isDark ? 0.08 : 0.04),
            splashColor: highlightColor.withOpacity(0.12),
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (ctx) => ListingDetailScreen(listing: listing),
                ),
              );
            },
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Book Cover
                  _buildBookCover(listing.book),
                  const SizedBox(width: 14),

              // Book Details
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Top badges row: Type + Nearby indicator
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        _buildTypeBadge(listing, theme),
                        if (isNearby)
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: highlightColor,
                            ),
                            child: const Text(
                              '< 5 KM',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.5,
                                fontFeatures: [FontFeature.tabularFigures()],
                                color: Colors.white,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),

                    // Title
                    Text(
                      listing.book.title,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                        height: 1.2,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),

                    // Author
                    Text(
                      listing.book.author,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.brightness == Brightness.dark
                            ? Colors.grey.shade400
                            : Colors.grey.shade700,
                        fontWeight: FontWeight.w500,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 8),

                    // Condition + Category
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            border: Border.all(color: theme.dividerColor),
                          ),
                          child: Text(
                            listing.book.condition.label,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                        if (listing.book.categories.isNotEmpty) ...[
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              listing.book.categories.first,
                              style: TextStyle(
                                fontSize: 11,
                                color: theme.brightness == Brightness.dark
                                    ? Colors.grey.shade400
                                    : Colors.grey.shade600,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 8),

                    // Location, distance, views & favorites
                    Row(
                      children: [
                        Icon(Icons.location_on_outlined,
                            size: 13,
                            color: isNearby
                                ? highlightColor
                                : theme.colorScheme.onSurfaceVariant),
                        const SizedBox(width: 3),
                        Expanded(
                          child: Text(
                            isForeign
                                ? '${listing.city}${listing.district != null ? ", ${listing.district!.split(" ").first}" : ""}'
                                : '${listing.city}${listing.district != null ? ", ${listing.district!.split(" ").first}" : ""} · ${DistanceService.formatDistance(distanceKm)}',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight:
                                  isNearby ? FontWeight.w700 : FontWeight.w500,
                              fontFeatures: const [FontFeature.tabularFigures()],
                              color: isNearby
                                  ? highlightColor
                                  : theme.colorScheme.onSurfaceVariant,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Icon(
                          Icons.visibility_outlined,
                          size: 13,
                          color: theme.brightness == Brightness.dark
                              ? Colors.grey.shade400
                              : Colors.grey.shade600,
                        ),
                        const SizedBox(width: 3),
                        Text(
                          '${listing.viewsCount}',
                          style: TextStyle(
                            fontSize: 11,
                            color: theme.brightness == Brightness.dark
                                ? Colors.grey.shade400
                                : Colors.grey.shade600,
                          ),
                        ),
                        const SizedBox(width: 8),
                        InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () async {
                            final ok = await provider
                                .toggleListingFavorite(listing.id);
                            if (!ok && context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                      'Zaloguj się, aby obserwować książkę.'),
                                  behavior: SnackBarBehavior.floating,
                                ),
                              );
                            }
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 4, vertical: 2),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  listing.isFavorited
                                      ? Icons.favorite
                                      : Icons.favorite_border,
                                  size: 15,
                                  color: listing.isFavorited
                                      ? Colors.redAccent
                                      : (theme.brightness == Brightness.dark
                                          ? Colors.grey.shade400
                                          : Colors.grey.shade600),
                                ),
                                const SizedBox(width: 3),
                                Text(
                                  '${listing.favoritesCount}',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: listing.isFavorited
                                        ? FontWeight.bold
                                        : FontWeight.normal,
                                    color: listing.isFavorited
                                        ? Colors.redAccent
                                        : (theme.brightness == Brightness.dark
                                            ? Colors.grey.shade400
                                            : Colors.grey.shade600),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (listing.isAuction) ...[
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Icon(
                            Icons.gavel_rounded,
                            size: 13,
                            color: theme.brightness == Brightness.dark
                                ? const Color(0xFFFBBF24)
                                : const Color(0xFFB45309),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '${listing.bidsCount} ${listing.bidsCount == 1 ? 'oferta' : (listing.bidsCount >= 2 && listing.bidsCount <= 4 ? 'oferty' : 'ofert')}',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Icon(
                            Icons.timer_outlined,
                            size: 13,
                            color: listing.isAuctionEnded
                                ? Colors.redAccent
                                : theme.colorScheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 3),
                          Expanded(
                            child: Text(
                              _formatAuctionRemaining(listing),
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: listing.isAuctionEnded
                                    ? Colors.redAccent
                                    : theme.colorScheme.onSurfaceVariant,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ] else if (provider.canAddToCart(listing)) ...[
                      const SizedBox(height: 8),
                      Align(
                        alignment: Alignment.centerRight,
                        child: Builder(
                          builder: (ctx) {
                            final inCart = provider.isInCart(listing.id);
                            return InkWell(
                              onTap: () {
                                if (inCart) {
                                  CartDialog.show(context);
                                } else {
                                  final added = provider.addToCart(listing);
                                  if (added) {
                                    CartToast.show(
                                      context,
                                      bookTitle: listing.book.title,
                                      actionLabel: 'Koszyk',
                                      onAction: () => CartDialog.show(context),
                                    );
                                  }
                                }
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 10, vertical: 5),
                                decoration: BoxDecoration(
                                  color: inCart
                                      ? highlightColor
                                      : Colors.transparent,
                                  border: Border.all(
                                    color: inCart
                                        ? highlightColor
                                        : theme.colorScheme.onSurface,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      inCart
                                          ? Icons.shopping_cart_checkout
                                          : Icons.add_shopping_cart_outlined,
                                      size: 14,
                                      color: inCart
                                          ? Colors.white
                                          : theme.colorScheme.onSurface,
                                    ),
                                    const SizedBox(width: 5),
                                    Text(
                                      inCart ? 'W koszyku' : 'Do koszyka',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: inCart
                                            ? Colors.white
                                            : theme.colorScheme.onSurface,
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
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
    ),
    );
  }

  Widget _buildBookCover(Book book) {
    final isDesktop = MediaQuery.of(context).size.width >= 800;
    return BookCoverWidget(
      book: book,
      width: isDesktop ? 108 : 88,
      height: isDesktop ? 156 : 126,
      borderRadius: BorderRadius.zero,
    );
  }

  Widget _buildTypeBadge(Listing listing, ThemeData theme) {
    final onSurface = theme.colorScheme.onSurface;
    final hairline = theme.dividerColor;

    if (listing.type == ListingType.auction) {
      final isDark = theme.brightness == Brightness.dark;
      final auctionColor = listing.isAuctionEnded
          ? (isDark ? Colors.grey.shade400 : Colors.grey.shade700)
          : (isDark ? const Color(0xFFFBBF24) : const Color(0xFFB45309));
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        color: auctionColor.withOpacity(0.15),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.gavel_rounded, size: 11, color: auctionColor),
            const SizedBox(width: 4),
            Text(
              listing.isAuctionEnded
                  ? 'AUKCJA ZAKOŃCZONA · ${listing.effectiveCurrentPrice.toStringAsFixed(0)} ZŁ'
                  : 'AUKCJA · ${listing.effectiveCurrentPrice.toStringAsFixed(0)} ZŁ',
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.4,
                fontFeatures: const [FontFeature.tabularFigures()],
                color: auctionColor,
              ),
            ),
          ],
        ),
      );
    } else if (listing.type == ListingType.exchange) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(
          border: Border.all(color: onSurface, width: 1),
        ),
        child: Text(
          'WYMIANA',
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.6,
            color: onSurface,
          ),
        ),
      );
    } else if (listing.type == ListingType.sale) {
      if (listing.hasDiscount) {
        final isDark = theme.brightness == Brightness.dark;
        final greenColor =
            isDark ? const Color(0xFF4ADE80) : const Color(0xFF15803D);
        return Wrap(
          spacing: 5,
          runSpacing: 2,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              '${listing.originalPrice!.toStringAsFixed(0)} ZŁ',
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                decoration: TextDecoration.lineThrough,
                fontFeatures: const [FontFeature.tabularFigures()],
                color: theme.colorScheme.onSurface.withOpacity(0.55),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
              color: greenColor,
              child: Text(
                '-${listing.discountPercent}%',
                style: TextStyle(
                  fontSize: 9.5,
                  fontWeight: FontWeight.w800,
                  fontFeatures: const [FontFeature.tabularFigures()],
                  color: isDark ? Colors.black : Colors.white,
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              color: greenColor.withOpacity(0.14),
              child: Text(
                '${listing.price!.toStringAsFixed(0)} ZŁ',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.4,
                  fontFeatures: const [FontFeature.tabularFigures()],
                  color: greenColor,
                ),
              ),
            ),
          ],
        );
      }
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(
          color: onSurface,
        ),
        child: Text(
          '${listing.price?.toStringAsFixed(0) ?? "--"} ZŁ',
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.5,
            fontFeatures: const [FontFeature.tabularFigures()],
            color: theme.colorScheme.surface,
          ),
        ),
      );
    } else {
      if (listing.hasDiscount) {
        final isDark = theme.brightness == Brightness.dark;
        final greenColor =
            isDark ? const Color(0xFF4ADE80) : const Color(0xFF15803D);
        return Wrap(
          spacing: 5,
          runSpacing: 2,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                border: Border.all(color: hairline, width: 1),
                color: theme.scaffoldBackgroundColor,
              ),
              child: Text(
                'WYMIANA',
                style: TextStyle(
                  fontSize: 9.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.4,
                  color: onSurface,
                ),
              ),
            ),
            Text(
              '${listing.originalPrice!.toStringAsFixed(0)} ZŁ',
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                decoration: TextDecoration.lineThrough,
                fontFeatures: const [FontFeature.tabularFigures()],
                color: theme.colorScheme.onSurface.withOpacity(0.55),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
              color: greenColor,
              child: Text(
                '-${listing.discountPercent}%',
                style: TextStyle(
                  fontSize: 9.5,
                  fontWeight: FontWeight.w800,
                  fontFeatures: const [FontFeature.tabularFigures()],
                  color: isDark ? Colors.black : Colors.white,
                ),
              ),
            ),
            Text(
              '${listing.price!.toStringAsFixed(0)} ZŁ',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                fontFeatures: const [FontFeature.tabularFigures()],
                color: greenColor,
              ),
            ),
          ],
        );
      }
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(
          border: Border.all(color: hairline, width: 1),
          color: theme.scaffoldBackgroundColor,
        ),
        child: Text(
          'WYMIANA · ${listing.price?.toStringAsFixed(0) ?? "--"} ZŁ',
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.4,
            fontFeatures: const [FontFeature.tabularFigures()],
            color: onSurface,
          ),
        ),
      );
    }
  }

  String _formatAuctionRemaining(Listing listing) {
    if (listing.isAuctionEnded) return 'Zakończona';
    final rem = listing.auctionTimeRemaining;
    if (rem == null) return 'Aktywna';
    if (rem.inDays >= 1) {
      final hours = rem.inHours % 24;
      return '${rem.inDays}d ${hours}h';
    }
    if (rem.inHours >= 1) {
      final mins = rem.inMinutes % 60;
      return '${rem.inHours}h ${mins}m';
    }
    if (rem.inMinutes >= 1) {
      return '${rem.inMinutes} min';
    }
    return '${rem.inSeconds} sek';
  }
}
