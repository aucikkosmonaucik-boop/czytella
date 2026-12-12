import 'dart:async';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../models/auction_bid.dart';
import '../models/listing.dart';
import '../providers/czytella_provider.dart';
import '../services/api_service.dart';
import '../views/auth_dialog.dart';
import '../views/cart_dialog.dart';

class AuctionBiddingPanel extends StatefulWidget {
  final Listing listing;
  final bool isOwner;
  final ValueChanged<Listing> onListingUpdated;

  const AuctionBiddingPanel({
    super.key,
    required this.listing,
    required this.isOwner,
    required this.onListingUpdated,
  });

  @override
  State<AuctionBiddingPanel> createState() => _AuctionBiddingPanelState();
}

class _AuctionBiddingPanelState extends State<AuctionBiddingPanel> {
  final TextEditingController _bidController = TextEditingController();
  Timer? _countdownTimer;
  List<AuctionBid> _bids = [];
  bool _isLoadingBids = false;
  bool _isSubmittingBid = false;
  String? _bidError;

  @override
  void initState() {
    super.initState();
    _syncSuggestedBid();
    _loadBids();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void didUpdateWidget(covariant AuctionBiddingPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.listing.currentBid != widget.listing.currentBid ||
        oldWidget.listing.startingPrice != widget.listing.startingPrice) {
      _syncSuggestedBid();
    }
  }

  void _syncSuggestedBid() {
    _bidController.text = widget.listing.minimumNextBid.toStringAsFixed(0);
  }

  Future<void> _loadBids() async {
    if (!mounted) return;
    setState(() => _isLoadingBids = true);
    final bids = await ApiService.fetchAuctionBids(widget.listing.id);
    if (!mounted) return;
    setState(() {
      _bids = bids;
      _isLoadingBids = false;
    });
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    _bidController.dispose();
    super.dispose();
  }

  String _formatCountdown(Listing listing) {
    if (listing.isAuctionEnded) return 'Aukcja zakończona';
    final rem = listing.auctionTimeRemaining;
    if (rem == null) return 'Aktywna';
    final days = rem.inDays;
    final hours = rem.inHours % 24;
    final minutes = rem.inMinutes % 60;
    final seconds = rem.inSeconds % 60;
    if (days > 0) {
      return '${days}d ${hours.toString().padLeft(2, '0')}h ${minutes.toString().padLeft(2, '0')}m';
    }
    return '${hours.toString().padLeft(2, '0')}:${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }

  Future<void> _submitBid(double amount) async {
    final provider = context.read<CzytellaProvider>();
    if (!provider.isAuthenticated) {
      AuthDialog.show(context);
      return;
    }

    setState(() {
      _isSubmittingBid = true;
      _bidError = null;
    });

    final result = await provider.placeAuctionBid(widget.listing.id, amount);
    if (!mounted) return;

    setState(() => _isSubmittingBid = false);

    if (result.success && result.listing != null) {
      widget.onListingUpdated(result.listing!);
      await _loadBids();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Złożono ofertę: ${amount.toStringAsFixed(2)} zł!',
          ),
          backgroundColor: const Color(0xFF15803D),
        ),
      );
    } else {
      setState(() {
        _bidError = result.error ?? 'Nie udało się złożyć oferty.';
        if (result.minNextBid != null) {
          _bidController.text = result.minNextBid!.toStringAsFixed(0);
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final provider = context.watch<CzytellaProvider>();
    final listing = widget.listing;
    final accentColor =
        isDark ? const Color(0xFFFBBF24) : const Color(0xFFB45309);
    final borderColor =
        isDark ? const Color(0xFF4B3D1A) : const Color(0xFFE7C873);
    final bgColor =
        isDark ? const Color(0xFF1D180D) : const Color(0xFFFFFBEB);

    final isWinner = listing.isAuctionEnded &&
        provider.currentUser != null &&
        listing.highestBidderId == provider.currentUser!.id;
    final isCurrentlyLeading = provider.currentUser != null &&
        listing.highestBidderId == provider.currentUser!.id;

    final minNext = listing.minimumNextBid;
    final inc = listing.minBidIncrement > 0 ? listing.minBidIncrement : 5.0;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: bgColor,
        border: Border.all(color: borderColor, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Top header: Aukcja + Countdown
          Row(
            children: [
              Icon(Icons.gavel_rounded, size: 18, color: accentColor),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'AUKCJA KSIĄŻKOWA',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                    color: accentColor,
                  ),
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                color: listing.isAuctionEnded
                    ? Colors.red.withOpacity(0.15)
                    : accentColor.withOpacity(0.15),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.timer_outlined,
                      size: 14,
                      color:
                          listing.isAuctionEnded ? Colors.redAccent : accentColor,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      _formatCountdown(listing),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        fontFeatures: const [FontFeature.tabularFigures()],
                        color: listing.isAuctionEnded
                            ? Colors.redAccent
                            : accentColor,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Rarity Note if provided
          if (listing.rarityNote != null &&
              listing.rarityNote!.trim().isNotEmpty) ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: theme.colorScheme.surface,
                border: Border.all(color: theme.dividerColor),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.auto_awesome, size: 16, color: accentColor),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Rzadkość / Walor kolekcjonerski',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: accentColor,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          listing.rarityNote!,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],

          // Current Bid Summary
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      listing.currentBid != null
                          ? 'Aktualna najwyższa oferta'
                          : 'Cena wywoławcza',
                      style: TextStyle(
                        fontSize: 12,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${listing.effectiveCurrentPrice.toStringAsFixed(2)} zł',
                      style: TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w800,
                        fontFeatures: const [FontFeature.tabularFigures()],
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    'Liczba ofert: ${listing.bidsCount}',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Min. postąpienie: ${inc.toStringAsFixed(0)} zł',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ],
          ),

          if (listing.highestBidderName != null &&
              listing.highestBidderName!.isNotEmpty) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                Icon(
                  isCurrentlyLeading
                      ? Icons.verified_rounded
                      : Icons.person_outline,
                  size: 15,
                  color: isCurrentlyLeading
                      ? const Color(0xFF15803D)
                      : theme.colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 5),
                Text(
                  isCurrentlyLeading
                      ? 'Prowadzisz w licytacji (${listing.highestBidderName})'
                      : 'Prowadzi: ${listing.highestBidderName}',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight:
                        isCurrentlyLeading ? FontWeight.w700 : FontWeight.w500,
                    color: isCurrentlyLeading
                        ? const Color(0xFF15803D)
                        : theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ],

          if (listing.auctionEndsAt != null) ...[
            const SizedBox(height: 4),
            Text(
              'Koniec aukcji: ${DateFormat('dd.MM.yyyy, HH:mm').format(listing.auctionEndsAt!.toLocal())}',
              style: TextStyle(
                fontSize: 11.5,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],

          const SizedBox(height: 14),

          // Active Bidding Controls
          if (listing.isAuctionActive && !widget.isOwner) ...[
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _QuickBidChip(
                  amount: minNext,
                  onTap: _isSubmittingBid ? null : () => _submitBid(minNext),
                ),
                _QuickBidChip(
                  amount: minNext + inc,
                  onTap: _isSubmittingBid
                      ? null
                      : () => _submitBid(minNext + inc),
                ),
                _QuickBidChip(
                  amount: minNext + inc * 2,
                  onTap: _isSubmittingBid
                      ? null
                      : () => _submitBid(minNext + inc * 2),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _bidController,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: 'Twoja oferta (min. ${minNext.toStringAsFixed(0)} zł)',
                      suffixText: 'zł',
                      isDense: true,
                      filled: true,
                      fillColor: theme.colorScheme.surface,
                      border: const OutlineInputBorder(
                        borderRadius: BorderRadius.zero,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                SizedBox(
                  height: 48,
                  child: FilledButton.icon(
                    onPressed: _isSubmittingBid
                        ? null
                        : () {
                            final parsed = double.tryParse(
                              _bidController.text.trim().replaceAll(',', '.'),
                            );
                            if (parsed == null || parsed <= 0) {
                              setState(() => _bidError = 'Podaj poprawną kwotę.');
                              return;
                            }
                            _submitBid(parsed);
                          },
                    icon: _isSubmittingBid
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.gavel_rounded, size: 18),
                    label: const Text('Licytuj'),
                    style: FilledButton.styleFrom(
                      backgroundColor: accentColor,
                      foregroundColor: Colors.white,
                      shape: const RoundedRectangleBorder(
                        borderRadius: BorderRadius.zero,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            if (_bidError != null) ...[
              const SizedBox(height: 8),
              Text(
                _bidError!,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: Colors.redAccent,
                ),
              ),
            ],
            if (listing.buyNowPrice != null && listing.buyNowPrice! > 0) ...[
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () {
                    if (!provider.isAuthenticated) {
                      AuthDialog.show(context);
                      return;
                    }
                    provider.addToCart(listing);
                    CartDialog.show(context);
                  },
                  icon: const Icon(Icons.flash_on_rounded, size: 18),
                  label: Text(
                    'Kup teraz bez licytacji za ${listing.buyNowPrice!.toStringAsFixed(2)} zł',
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: theme.colorScheme.onSurface,
                    side: BorderSide(color: theme.colorScheme.onSurface),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: const RoundedRectangleBorder(
                      borderRadius: BorderRadius.zero,
                    ),
                  ),
                ),
              ),
            ],
          ] else if (listing.isAuctionActive && widget.isOwner) ...[
            Text(
              'To Twoja aukcja. Obserwuj oferty kupujących powyżej.',
              style: TextStyle(
                fontSize: 12.5,
                fontStyle: FontStyle.italic,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ] else if (listing.isAuctionEnded) ...[
            if (isWinner && listing.auctionStatus != 'sold') ...[
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () {
                    provider.addToCart(listing);
                    CartDialog.show(context);
                  },
                  icon: const Icon(Icons.emoji_events_rounded),
                  label: Text(
                    'Wygrałeś aukcję! Opłać ${listing.effectiveCurrentPrice.toStringAsFixed(2)} zł',
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF15803D),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: const RoundedRectangleBorder(
                      borderRadius: BorderRadius.zero,
                    ),
                  ),
                ),
              ),
            ] else if (listing.bidsCount == 0) ...[
              Text(
                'Aukcja zakończyła się bez złożonych ofert.',
                style: TextStyle(
                  fontSize: 12.5,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ],

          // Bid History
          const SizedBox(height: 14),
          Divider(height: 1, color: borderColor),
          const SizedBox(height: 10),
          Row(
            children: [
              Text(
                'Historia licytacji',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: theme.colorScheme.onSurface,
                ),
              ),
              const Spacer(),
              InkWell(
                onTap: _isLoadingBids ? null : _loadBids,
                child: Row(
                  children: [
                    Icon(
                      Icons.refresh,
                      size: 14,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'Odśwież',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: theme.colorScheme.primary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (_isLoadingBids && _bids.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: LinearProgressIndicator(minHeight: 2),
            )
          else if (_bids.isEmpty)
            Text(
              'Brak ofert. Bądź pierwszy i zalicytuj ten egzemplarz!',
              style: TextStyle(
                fontSize: 12,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            )
          else
            Column(
              children: _bids.take(6).map((b) {
                final isTop = _bids.first.id == b.id;
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Icon(
                        isTop ? Icons.emoji_events_outlined : Icons.circle,
                        size: isTop ? 15 : 6,
                        color: isTop
                            ? accentColor
                            : theme.colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          b.bidderName,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight:
                                isTop ? FontWeight.w700 : FontWeight.w500,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Text(
                        DateFormat('dd.MM HH:mm').format(b.createdAt.toLocal()),
                        style: TextStyle(
                          fontSize: 11,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        '${b.amount.toStringAsFixed(2)} zł',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          fontFeatures: const [FontFeature.tabularFigures()],
                          color: isTop
                              ? accentColor
                              : theme.colorScheme.onSurface,
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
        ],
      ),
    );
  }
}

class _QuickBidChip extends StatelessWidget {
  final double amount;
  final VoidCallback? onTap;

  const _QuickBidChip({required this.amount, this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ActionChip(
      label: Text(
        '${amount.toStringAsFixed(0)} zł',
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          fontFeatures: [FontFeature.tabularFigures()],
        ),
      ),
      backgroundColor: theme.colorScheme.surface,
      side: BorderSide(color: theme.dividerColor),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
      onPressed: onTap,
    );
  }
}
