import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/listing.dart';
import '../models/book.dart';
import '../providers/czytella_provider.dart';
import '../services/distance_service.dart';
import '../views/listing_detail_screen.dart';
import '../views/cart_dialog.dart';
import 'book_cover_widget.dart';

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
    final distanceKm = provider.getDistanceFromUser(listing);
    final isNearby = distanceKm <= 5.0;

    final highlightColor =
        isDark ? const Color(0xFF66BB6A) : const Color(0xFF2E7D32);
    final borderColor = _isHovered
        ? highlightColor
        : (isNearby
            ? (isDark ? Colors.green.shade600 : Colors.green.shade400)
            : (isDark ? Colors.grey.shade800 : Colors.grey.shade200));

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        transform: Matrix4.translationValues(0, _isHovered ? -3 : 0, 0),
        margin: widget.margin ??
            const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          boxShadow: _isHovered
              ? [
                  BoxShadow(
                    color: highlightColor.withOpacity(isDark ? 0.28 : 0.22),
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
                ]
              : [
                  BoxShadow(
                    color: Colors.black.withOpacity(isDark ? 0.2 : 0.05),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ],
        ),
        child: Material(
          color: _isHovered
              ? (isDark
                  ? Color.alphaBlend(
                      highlightColor.withOpacity(0.10), theme.cardColor)
                  : Color.alphaBlend(
                      highlightColor.withOpacity(0.04), theme.cardColor))
              : theme.cardColor,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(
              color: borderColor,
              width: _isHovered ? 1.6 : (isNearby ? 1.2 : 1.0),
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
                              color: theme.brightness == Brightness.dark
                                  ? Colors.green.shade900.withOpacity(0.3)
                                  : Colors.green.shade50,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(
                                  color: theme.brightness == Brightness.dark
                                      ? Colors.green.shade800
                                      : Colors.green.shade300,
                                  width: 0.8),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.flash_on,
                                    size: 11,
                                    color: theme.brightness == Brightness.dark
                                        ? Colors.green.shade300
                                        : Colors.green.shade800),
                                Text(
                                  '< 5 km',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                    color: theme.brightness == Brightness.dark
                                        ? Colors.green.shade300
                                        : Colors.green.shade800,
                                  ),
                                ),
                              ],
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
                            color: theme.brightness == Brightness.dark
                                ? theme.colorScheme.surfaceContainerHighest
                                : Colors.grey.shade100,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            listing.book.condition.label,
                            style: TextStyle(
                              fontSize: 11,
                              color: theme.brightness == Brightness.dark
                                  ? Colors.grey.shade300
                                  : Colors.grey.shade800,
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
                        Icon(Icons.location_on,
                            size: 13,
                            color: isNearby
                                ? (theme.brightness == Brightness.dark
                                    ? Colors.green.shade400
                                    : Colors.green.shade700)
                                : Colors.blueGrey),
                        const SizedBox(width: 2),
                        Expanded(
                          child: Text(
                            '${listing.city}${listing.district != null ? ", ${listing.district!.split(" ").first}" : ""} • ${DistanceService.formatDistance(distanceKm)}',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight:
                                  isNearby ? FontWeight.w600 : FontWeight.normal,
                              color: isNearby
                                  ? (theme.brightness == Brightness.dark
                                      ? Colors.green.shade300
                                      : Colors.green.shade800)
                                  : (theme.brightness == Brightness.dark
                                      ? Colors.grey.shade400
                                      : Colors.grey.shade700),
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
                    if (provider.canAddToCart(listing)) ...[
                      const SizedBox(height: 8),
                      Align(
                        alignment: Alignment.centerRight,
                        child: Builder(
                          builder: (ctx) {
                            final inCart = provider.isInCart(listing.id);
                            return InkWell(
                              borderRadius: BorderRadius.circular(8),
                              onTap: () {
                                if (inCart) {
                                  CartDialog.show(context);
                                } else {
                                  final added = provider.addToCart(listing);
                                  if (added) {
                                    ScaffoldMessenger.of(context)
                                      ..clearSnackBars()
                                      ..showSnackBar(
                                        SnackBar(
                                          backgroundColor:
                                              const Color(0xFF1E5128),
                                          elevation: 8,
                                          behavior: SnackBarBehavior.floating,
                                          shape: RoundedRectangleBorder(
                                            borderRadius:
                                                BorderRadius.circular(12),
                                            side: const BorderSide(
                                              color: Color(0xFF86E875),
                                              width: 1.2,
                                            ),
                                          ),
                                          content: Row(
                                            children: [
                                              const Icon(
                                                Icons.check_circle_rounded,
                                                color: Color(0xFFFFC107),
                                                size: 20,
                                              ),
                                              const SizedBox(width: 10),
                                              Expanded(
                                                child: Text(
                                                  'Dodano „${listing.book.title}” do koszyka',
                                                  style: const TextStyle(
                                                    color: Colors.white,
                                                    fontWeight: FontWeight.w700,
                                                    fontSize: 13.5,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                          action: SnackBarAction(
                                            label: 'KOSZYK',
                                            textColor: const Color(0xFFFFC107),
                                            onPressed: () =>
                                                CartDialog.show(context),
                                          ),
                                        ),
                                      );
                                  }
                                }
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 10, vertical: 5),
                                decoration: BoxDecoration(
                                  color: inCart
                                      ? (isDark
                                          ? const Color(0xFF2E7D32)
                                          : const Color(0xFF1E5128))
                                      : (isDark
                                          ? Colors.teal.shade900
                                              .withOpacity(0.45)
                                          : Colors.teal.shade50),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: inCart
                                        ? Colors.transparent
                                        : (isDark
                                            ? Colors.teal.shade700
                                            : Colors.teal.shade300),
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      inCart
                                          ? Icons.shopping_cart_checkout
                                          : Icons.add_shopping_cart_rounded,
                                      size: 14,
                                      color: inCart
                                          ? Colors.white
                                          : (isDark
                                              ? Colors.teal.shade200
                                              : Colors.teal.shade800),
                                    ),
                                    const SizedBox(width: 5),
                                    Text(
                                      inCart ? 'W koszyku' : 'Do koszyka',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                        color: inCart
                                            ? Colors.white
                                            : (isDark
                                                ? Colors.teal.shade200
                                                : Colors.teal.shade800),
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
      borderRadius: BorderRadius.circular(10),
    );
  }

  Widget _buildTypeBadge(Listing listing, ThemeData theme) {
    final isDark = theme.brightness == Brightness.dark;
    if (listing.type == ListingType.exchange) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(
          color: isDark ? Colors.indigo.shade900.withOpacity(0.4) : Colors.indigo.shade50,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
              color: isDark ? Colors.indigo.shade800 : Colors.indigo.shade200),
        ),
        child: Text(
          'Wymiana',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.bold,
            color: isDark ? Colors.indigo.shade200 : Colors.indigo.shade700,
          ),
        ),
      );
    } else if (listing.type == ListingType.sale) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(
          color: isDark ? Colors.teal.shade900.withOpacity(0.4) : Colors.teal.shade50,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
              color: isDark ? Colors.teal.shade800 : Colors.teal.shade200),
        ),
        child: Text(
          'Sprzedaż: ${listing.price?.toStringAsFixed(0) ?? "--"} zł',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.bold,
            color: isDark ? Colors.teal.shade200 : Colors.teal.shade800,
          ),
        ),
      );
    } else {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(
          color: isDark ? Colors.amber.shade900.withOpacity(0.4) : Colors.amber.shade50,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
              color: isDark ? Colors.amber.shade800 : Colors.amber.shade300),
        ),
        child: Text(
          'Wymiana / ${listing.price?.toStringAsFixed(0) ?? "--"} zł',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.bold,
            color: isDark ? Colors.amber.shade200 : Colors.brown.shade800,
          ),
        ),
      );
    }
  }
}
