import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import '../models/listing.dart';
import '../models/book.dart';
import '../models/user_book.dart';
import '../models/chat_message.dart';
import '../models/seller_review.dart';
import '../providers/czytella_provider.dart';
import '../services/api_service.dart';
import '../services/content_filter_service.dart';
import '../services/distance_service.dart';
import '../widgets/book_cover_widget.dart';
import '../widgets/auction_bidding_panel.dart';
import '../widgets/book_discussion_section.dart';
import '../widgets/cover_image_input.dart';
import '../widgets/exchange_preferences_input.dart';
import '../widgets/report_abuse_dialog.dart';
import '../widgets/cart_toast.dart';
import 'chat_detail_screen.dart';
import 'auth_dialog.dart';
import 'cart_dialog.dart';

class ListingDetailScreen extends StatefulWidget {
  final Listing listing;

  const ListingDetailScreen({super.key, required this.listing});

  @override
  State<ListingDetailScreen> createState() => _ListingDetailScreenState();
}

class _ListingDetailScreenState extends State<ListingDetailScreen> {
  late Listing _currentListing;
  List<SellerReview> _sellerReviews = [];
  int _sellerReviewCount = 0;
  bool _isLoadingReviews = false;

  @override
  void initState() {
    super.initState();
    _currentListing = widget.listing;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<CzytellaProvider>().recordListingView(widget.listing.id);
        _loadSellerReviews();
      }
    });
  }

  Future<void> _loadSellerReviews() async {
    if (_currentListing.sellerId.isEmpty) return;
    setState(() => _isLoadingReviews = true);
    final res = await context
        .read<CzytellaProvider>()
        .fetchSellerReviews(_currentListing.sellerId);
    if (!mounted) return;
    setState(() {
      _isLoadingReviews = false;
      if (res['success'] == true) {
        _sellerReviews = (res['reviews'] as List<SellerReview>?) ?? [];
        _sellerReviewCount = (res['reviewCount'] as num?)?.toInt() ?? _sellerReviews.length;
        if (_sellerReviewCount > 0 && res['averageRating'] != null) {
          _currentListing = _currentListing.copyWith(
            sellerRating: (res['averageRating'] as num).toDouble(),
          );
        }
      }
    });
  }

  bool _isMyListing(CzytellaProvider provider) {
    if (!provider.isAuthenticated || provider.currentUser == null) {
      return false;
    }
    final user = provider.currentUser!;
    if (_currentListing.isUserListing) {
      return true;
    }
    if (_currentListing.sellerId == user.id ||
        _currentListing.sellerName == user.name) {
      return true;
    }
    if (provider.userBooks.any((ub) =>
        ub.book.id == _currentListing.book.id ||
        (ub.book.title.trim().toLowerCase() ==
                _currentListing.book.title.trim().toLowerCase() &&
            ub.book.author.trim().toLowerCase() ==
                _currentListing.book.author.trim().toLowerCase()))) {
      return true;
    }
    return false;
  }

  Future<void> _confirmDeleteListing(
      BuildContext context, CzytellaProvider provider) async {
    if (!provider.isAuthenticated) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Musisz być zalogowany, aby usunąć ogłoszenie.'),
        ),
      );
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dCtx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: Colors.red),
            SizedBox(width: 8),
            Text('Usunąć ogłoszenie?'),
          ],
        ),
        content: Text(
          'Czy na pewno chcesz usunąć ofertę "${_currentListing.book.title}" z giełdy Czytelli? Książka pozostanie na Twojej prywatnej półce.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dCtx, false),
            child: const Text('Anuluj'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(dCtx, true),
            child: const Text('Usuń ogłoszenie'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      final deleted = await provider.removeListing(_currentListing.id);
      if (!mounted) return;
      if (deleted) {
        Navigator.of(this.context).pop();
        ScaffoldMessenger.of(this.context).showSnackBar(
          SnackBar(
            content: Text('Usunięto ogłoszenie "${_currentListing.book.title}".'),
          ),
        );
      } else {
        ScaffoldMessenger.of(this.context).showSnackBar(
          const SnackBar(
            content: Text('Nie udało się usunąć ogłoszenia. Spróbuj ponownie.'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _confirmAdminDeleteListing(
      CzytellaProvider provider) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dCtx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.shield_rounded, color: Colors.red),
            SizedBox(width: 8),
            Text('Moderacja Administratora'),
          ],
        ),
        content: Text(
          'Czy na pewno chcesz usunąć ogłoszenie "${_currentListing.book.title}" (wystawił: ${_currentListing.sellerName}) jako administrator platformy Czytella?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dCtx, false),
            child: const Text('Anuluj'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(dCtx, true),
            child: const Text('Usuń z platformy'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      await provider.adminDeleteListing(_currentListing.id);
      if (!mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Usunięto ogłoszenie "${_currentListing.book.title}" jako administrator.',
          ),
          backgroundColor: Colors.red.shade800,
        ),
      );
    }
  }

  Future<void> _shareListing(BuildContext context) async {
    final listing = _currentListing;
    final location =
        listing.district != null && listing.district!.trim().isNotEmpty
            ? '${listing.city}, ${listing.district}'
            : listing.city;

    final typeDescription = listing.type == ListingType.exchange
        ? 'Tylko wymiana'
        : listing.type == ListingType.sale
            ? 'Sprzedaż: ${listing.price?.toStringAsFixed(0) ?? "--"} zł'
            : listing.type == ListingType.auction
                ? 'Aukcja książkowa: aktualnie ${listing.effectiveCurrentPrice.toStringAsFixed(0)} zł'
                : 'Wymiana lub sprzedaż (${listing.price?.toStringAsFixed(0) ?? "--"} zł)';

    final shareUrl = 'https://czytella.pl/?listing=${listing.id}';
    final shareText = '''
📚 Czytella: "${listing.book.title}" – ${listing.book.author}
📍 Lokalizacja: $location
🔄 Oferta: $typeDescription
📖 Stan: ${listing.book.condition.label}

Zobacz ogłoszenie:
$shareUrl'''
        .trim();

    try {
      final box = context.findRenderObject() as RenderBox?;
      final origin =
          box != null ? (box.localToGlobal(Offset.zero) & box.size) : null;

      XFile? imageFile;
      final coverUrl = listing.book.coverUrl;
      if (coverUrl != null && coverUrl.trim().isNotEmpty) {
        try {
          if (coverUrl.startsWith('data:image/')) {
            final commaIndex = coverUrl.indexOf(',');
            if (commaIndex != -1) {
              final base64Str = coverUrl.substring(commaIndex + 1);
              final bytes = base64Decode(base64Str);
              imageFile = XFile.fromData(
                bytes,
                mimeType: 'image/jpeg',
                name: 'okladka.jpg',
              );
            }
          } else {
            final resolvedUrl = coverUrl.startsWith('//')
                ? 'https:$coverUrl'
                : (coverUrl.startsWith('/')
                    ? 'https://czytella.pl$coverUrl'
                    : coverUrl);
            if (resolvedUrl.startsWith('http')) {
              http.Response? res;
              try {
                res = await http
                    .get(Uri.parse(resolvedUrl))
                    .timeout(const Duration(seconds: 4));
              } catch (_) {
                res = null;
              }
              if (res == null || res.statusCode != 200 || res.bodyBytes.isEmpty) {
                final proxyUrl =
                    'https://czytella.pl/api/cover-proxy?url=${Uri.encodeComponent(resolvedUrl)}';
                res = await http
                    .get(Uri.parse(proxyUrl))
                    .timeout(const Duration(seconds: 4));
              }
              if (res.statusCode == 200 && res.bodyBytes.isEmpty == false) {
                final contentType = res.headers['content-type'] ?? 'image/jpeg';
                imageFile = XFile.fromData(
                  res.bodyBytes,
                  mimeType: contentType,
                  name: 'okladka.jpg',
                );
              }
            }
          }
        } catch (e) {
          debugPrint('Error preparing cover for share: $e');
        }
      }

      ShareResult result;
      if (imageFile != null) {
        result = await Share.shareXFiles(
          [imageFile],
          text: shareText,
          subject: 'Książka w Czytella: ${listing.book.title}',
          sharePositionOrigin: origin,
        );
      } else {
        result = await Share.share(
          shareText,
          subject: 'Książka w Czytella: ${listing.book.title}',
          sharePositionOrigin: origin,
        );
      }

      if (result.status == ShareResultStatus.unavailable) {
        throw Exception('Share unavailable');
      }
    } catch (_) {
      await Clipboard.setData(ClipboardData(text: shareText));
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Skopiowano treść i link ogłoszenia do schowka!'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  Future<void> _openEditListingDialog(
      BuildContext context, CzytellaProvider provider) async {
    if (!provider.isAuthenticated) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Musisz być zalogowany, aby edytować ogłoszenie.'),
        ),
      );
      return;
    }
    final formKey = GlobalKey<FormState>();
    final titleCtrl = TextEditingController(text: _currentListing.book.title);
    final authorCtrl = TextEditingController(text: _currentListing.book.author);
    final double? initialPrice =
        _currentListing.isAuction ? _currentListing.startingPrice ?? _currentListing.price : _currentListing.price;
    final double? initialOriginalPrice = _currentListing.originalPrice;
    final priceCtrl = TextEditingController(
      text: initialPrice != null ? initialPrice.toStringAsFixed(0) : '20',
    );
    final originalPriceCtrl = TextEditingController(
      text: initialOriginalPrice != null
          ? initialOriginalPrice.toStringAsFixed(0)
          : '',
    );
    final buyNowPriceCtrl = TextEditingController(
      text: _currentListing.buyNowPrice != null
          ? _currentListing.buyNowPrice!.toStringAsFixed(0)
          : '',
    );
    final rarityNoteCtrl = TextEditingController(
      text: _currentListing.rarityNote ?? '',
    );
    bool discountClearedManually = false;
    final prefCtrl = TextEditingController(
      text: _currentListing.exchangePreferences ?? '',
    );
    final descCtrl = TextEditingController(
      text: _currentListing.book.description,
    );
    final coverCtrl = TextEditingController(
      text: _currentListing.book.coverUrl ?? '',
    );
    final quantityCtrl = TextEditingController(
      text: '${_currentListing.quantity}',
    );

    ListingType selectedType = _currentListing.type;
    BookCondition selectedCondition = _currentListing.book.condition;
    String selectedCity = _currentListing.city;
    double minBidIncrement = const [2.0, 5.0, 10.0, 20.0, 50.0]
            .contains(_currentListing.minBidIncrement)
        ? _currentListing.minBidIncrement
        : 5.0;
    int auctionDurationDays = 7;

    await showDialog(
      context: context,
      builder: (mCtx) {
        final isDark = Theme.of(mCtx).brightness == Brightness.dark;
        final mediaQuery = MediaQuery.of(mCtx);
        return StatefulBuilder(
          builder: (ctx, setSheetState) => Dialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.zero,
            ),
            insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: mediaQuery.size.height * 0.88,
                maxWidth: 560,
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.edit_note,
                            size: 24,
                            color: isDark
                                ? const Color(0xFFE4002B)
                                : const Color(0xFFE4002B)),
                        const SizedBox(width: 8),
                        const Expanded(
                          child: Text(
                            'Edytuj ogłoszenie',
                            style: TextStyle(
                                fontSize: 18, fontWeight: FontWeight.bold),
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.pop(mCtx),
                          icon: const Icon(Icons.close),
                          tooltip: 'Zamknij',
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Flexible(
                      child: SingleChildScrollView(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [

                  // Title & Author
                  TextField(
                    controller: titleCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Tytuł książki',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: authorCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Autor',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 14),

                  // Typ oferty
                  const Text('Typ oferty:',
                      style:
                          TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    children: [
                      ChoiceChip(
                        label: const Text('Wymiana lub sprzedaż'),
                        selected: selectedType == ListingType.both,
                        selectedColor: isDark
                            ? const Color(0xFF2E6B32)
                            : const Color(0xFFFCE8EC),
                        onSelected: (_) =>
                            setSheetState(() => selectedType = ListingType.both),
                      ),
                      ChoiceChip(
                        label: const Text('Tylko sprzedaż'),
                        selected: selectedType == ListingType.sale,
                        selectedColor: isDark
                            ? const Color(0xFF2E6B32)
                            : const Color(0xFFFCE8EC),
                        onSelected: (_) =>
                            setSheetState(() => selectedType = ListingType.sale),
                      ),
                      ChoiceChip(
                        label: const Text('Tylko wymiana'),
                        selected: selectedType == ListingType.exchange,
                        selectedColor: isDark
                            ? const Color(0xFF2E6B32)
                            : const Color(0xFFFCE8EC),
                        onSelected: (_) => setSheetState(
                            () => selectedType = ListingType.exchange),
                      ),
                      ChoiceChip(
                        label: const Text('Aukcja'),
                        selected: selectedType == ListingType.auction,
                        selectedColor: isDark
                            ? const Color(0xFF2E6B32)
                            : const Color(0xFFFCE8EC),
                        onSelected: (_) => setSheetState(
                            () => selectedType = ListingType.auction),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),

                  // Price & Auction (if sale, both, or auction)
                  if (selectedType != ListingType.exchange) ...[
                    Form(
                      key: formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: TextFormField(
                                  controller: priceCtrl,
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                          decimal: true),
                                  decoration: InputDecoration(
                                    labelText:
                                        selectedType == ListingType.auction
                                            ? 'Cena wywoławcza (PLN) *'
                                            : 'Nowa cena (PLN)',
                                    suffixText: 'zł',
                                    border: const OutlineInputBorder(),
                                    prefixIcon: Icon(
                                      selectedType == ListingType.auction
                                          ? Icons.gavel_rounded
                                          : Icons.payments_outlined,
                                    ),
                                  ),
                                  validator: (val) {
                                    if (selectedType == ListingType.auction) {
                                      if (val == null || val.trim().isEmpty) {
                                        return 'Podaj cenę wywoławczą';
                                      }
                                      final parsed = double.tryParse(
                                          val.trim().replaceAll(',', '.'));
                                      if (parsed == null || parsed <= 0) {
                                        return 'Nieprawidłowa kwota';
                                      }
                                    }
                                    return null;
                                  },
                                  onChanged: (val) {
                                    final newVal = double.tryParse(
                                        val.trim().replaceAll(',', '.'));
                                    if (selectedType != ListingType.auction &&
                                        !discountClearedManually &&
                                        initialPrice != null &&
                                        newVal != null &&
                                        newVal > 0 &&
                                        newVal < initialPrice &&
                                        originalPriceCtrl.text.trim().isEmpty) {
                                      final baseOrig =
                                          (initialOriginalPrice != null &&
                                                  initialOriginalPrice >
                                                      initialPrice)
                                              ? initialOriginalPrice
                                              : initialPrice;
                                      originalPriceCtrl.text =
                                          baseOrig.toStringAsFixed(0);
                                    }
                                    setSheetState(() {});
                                  },
                                ),
                              ),
                              if (selectedType != ListingType.auction) ...[
                                const SizedBox(width: 10),
                                Expanded(
                                  child: TextField(
                                    controller: originalPriceCtrl,
                                    keyboardType: TextInputType.number,
                                    decoration: InputDecoration(
                                      labelText: 'Stara cena (opcj.)',
                                      suffixText: 'zł',
                                      border: const OutlineInputBorder(),
                                      suffixIcon:
                                          originalPriceCtrl.text.isNotEmpty
                                              ? IconButton(
                                                  icon: const Icon(Icons.clear,
                                                      size: 18),
                                                  tooltip: 'Usuń starą cenę',
                                                  onPressed: () {
                                                    originalPriceCtrl.clear();
                                                    discountClearedManually =
                                                        true;
                                                    setSheetState(() {});
                                                  },
                                                )
                                              : null,
                                    ),
                                    onChanged: (_) => setSheetState(() {}),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          if (selectedType != ListingType.auction)
                            Builder(builder: (_) {
                              final newP = double.tryParse(
                                  priceCtrl.text.trim().replaceAll(',', '.'));
                              final oldP = double.tryParse(originalPriceCtrl
                                  .text
                                  .trim()
                                  .replaceAll(',', '.'));
                              if (newP != null &&
                                  oldP != null &&
                                  oldP > newP &&
                                  newP > 0) {
                                final pct = (((oldP - newP) / oldP) * 100)
                                    .round()
                                    .clamp(1, 99);
                                return Padding(
                                  padding: const EdgeInsets.only(top: 8),
                                  child: Row(
                                    children: [
                                      const Text(
                                        'Podgląd: ',
                                        style: TextStyle(
                                            fontSize: 12, color: Colors.grey),
                                      ),
                                      Text(
                                        '${oldP.toStringAsFixed(0)} zł',
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: Colors.grey,
                                          decoration:
                                              TextDecoration.lineThrough,
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 5, vertical: 1),
                                        color: Colors.green.shade700,
                                        child: Text(
                                          '-$pct%',
                                          style: const TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.bold,
                                            color: Colors.white,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        '${newP.toStringAsFixed(0)} zł',
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.bold,
                                          color: Colors.green.shade700,
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              }
                              return const SizedBox.shrink();
                            }),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            children:
                                ['10', '15', '20', '25', '30', '50'].map((p) {
                              return ActionChip(
                                label: Text('$p zł'),
                                onPressed: () {
                                  priceCtrl.text = p;
                                  final newVal = double.tryParse(p);
                                  if (selectedType != ListingType.auction &&
                                      !discountClearedManually &&
                                      initialPrice != null &&
                                      newVal != null &&
                                      newVal < initialPrice &&
                                      originalPriceCtrl.text.trim().isEmpty) {
                                    final baseOrig =
                                        (initialOriginalPrice != null &&
                                                initialOriginalPrice >
                                                    initialPrice)
                                            ? initialOriginalPrice
                                            : initialPrice;
                                    originalPriceCtrl.text =
                                        baseOrig.toStringAsFixed(0);
                                  }
                                  setSheetState(() {});
                                },
                              );
                            }).toList(),
                          ),
                          if (selectedType == ListingType.auction) ...[
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Expanded(
                                  child: DropdownButtonFormField<double>(
                                    value: minBidIncrement,
                                    decoration: const InputDecoration(
                                      labelText: 'Min. postąpienie',
                                      border: OutlineInputBorder(),
                                    ),
                                    items: const [
                                      DropdownMenuItem(
                                          value: 2.0, child: Text('2 zł')),
                                      DropdownMenuItem(
                                          value: 5.0, child: Text('5 zł')),
                                      DropdownMenuItem(
                                          value: 10.0, child: Text('10 zł')),
                                      DropdownMenuItem(
                                          value: 20.0, child: Text('20 zł')),
                                      DropdownMenuItem(
                                          value: 50.0, child: Text('50 zł')),
                                    ],
                                    onChanged: (val) {
                                      if (val != null) {
                                        setSheetState(
                                            () => minBidIncrement = val);
                                      }
                                    },
                                  ),
                                ),
                                if (_currentListing.auctionEndsAt == null) ...[
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: DropdownButtonFormField<int>(
                                      value: auctionDurationDays,
                                      decoration: const InputDecoration(
                                        labelText: 'Czas trwania',
                                        border: OutlineInputBorder(),
                                      ),
                                      items: const [
                                        DropdownMenuItem(
                                            value: 1,
                                            child: Text('24 godziny')),
                                        DropdownMenuItem(
                                            value: 3, child: Text('3 dni')),
                                        DropdownMenuItem(
                                            value: 7, child: Text('7 dni')),
                                        DropdownMenuItem(
                                            value: 14, child: Text('14 dni')),
                                      ],
                                      onChanged: (val) {
                                        if (val != null) {
                                          setSheetState(
                                              () => auctionDurationDays = val);
                                        }
                                      },
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: 12),
                            TextFormField(
                              controller: buyNowPriceCtrl,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                      decimal: true),
                              decoration: const InputDecoration(
                                labelText: 'Cena „Kup teraz” (opcjonalnie)',
                                hintText: 'Pozwala zakończyć aukcję natychmiast',
                                border: OutlineInputBorder(),
                                prefixIcon: Icon(Icons.flash_on_outlined),
                                suffixText: 'zł',
                              ),
                              validator: (val) {
                                if (selectedType == ListingType.auction &&
                                    val != null &&
                                    val.trim().isNotEmpty) {
                                  final buyNow = double.tryParse(
                                      val.trim().replaceAll(',', '.'));
                                  final start = double.tryParse(priceCtrl.text
                                      .trim()
                                      .replaceAll(',', '.'));
                                  if (buyNow == null || buyNow <= 0) {
                                    return 'Nieprawidłowa kwota';
                                  }
                                  if (start != null && buyNow <= start) {
                                    return 'Musi być wyższa niż cena wywoławcza';
                                  }
                                }
                                return null;
                              },
                            ),
                            const SizedBox(height: 12),
                            TextFormField(
                              controller: rarityNoteCtrl,
                              maxLines: 2,
                              decoration: const InputDecoration(
                                labelText:
                                    'Nota o rzadkości / wydaniu (opcjonalnie)',
                                hintText:
                                    'np. I wydanie z 1968 r., autograf autora, numerowany egzemplarz',
                                border: OutlineInputBorder(),
                                prefixIcon: Icon(Icons.auto_awesome_outlined),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],

                  // Condition
                  const Text('Stan książki:',
                      style:
                          TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    children: BookCondition.values.map((cond) {
                      return ChoiceChip(
                        label: Text(cond.label),
                        selected: selectedCondition == cond,
                        selectedColor: isDark
                            ? const Color(0xFF2E6B32)
                            : const Color(0xFFFCE8EC),
                        onSelected: (_) =>
                            setSheetState(() => selectedCondition = cond),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 14),

                  // Quantity
                  TextFormField(
                    controller: quantityCtrl,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(
                      labelText: 'Ilość sztuk',
                      hintText: 'np. Dostępne 1 szt.',
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.inventory_2_outlined),
                      suffixText: 'szt.',
                    ),
                  ),
                  const SizedBox(height: 14),

                  // City
                  Row(
                    children: [
                      Icon(Icons.location_on,
                          size: 18,
                          color: isDark
                              ? const Color(0xFFE4002B)
                              : const Color(0xFFE4002B)),
                      const SizedBox(width: 6),
                    Text(
                      'Miasto: $selectedCity',
                      style: const TextStyle(
                          fontSize: 13, fontWeight: FontWeight.bold),
                    ),
                    const Spacer(),
                    TextButton(
                      onPressed: () async {
                        final cities = DistanceService.popularCities;
                        final picked = await showDialog<String>(
                          context: ctx,
                          builder: (dCtx) => SimpleDialog(
                            title: const Text('Wybierz miasto'),
                            children: cities.map((c) {
                              return SimpleDialogOption(
                                onPressed: () => Navigator.pop(dCtx, c.name),
                                child: Text(c.name),
                              );
                            }).toList(),
                          ),
                        );
                        if (picked != null) {
                          setSheetState(() => selectedCity = picked);
                        }
                      },
                      child: const Text('Zmień miasto'),
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                // Cover URL
                CoverImageInput(
                  controller: coverCtrl,
                  labelText: 'Link do okładki (URL, opcjonalnie)',
                  prefixIcon: Icons.image_outlined,
                ),
                const SizedBox(height: 10),

                // Exchange Preferences
                ExchangePreferencesInput(
                  controller: prefCtrl,
                  labelText: 'Preferencje wymiany (opcjonalnie)',
                  hintText: 'np. chętnie wymienię na kryminał lub Kinga',
                ),
                const SizedBox(height: 10),

                // Book Description
                TextField(
                  controller: descCtrl,
                  maxLines: 3,
                  minLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Opis książki (opcjonalnie)',
                    hintText: 'Krótki opis treści lub wydania...',
                    border: OutlineInputBorder(),
                    alignLabelWithHint: true,
                  ),
                ),
                const SizedBox(height: 8),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),

                // Buttons (pinned at bottom so never cut off)
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.pop(mCtx),
                      child: const Text('Anuluj'),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: isDark ? const Color(0xFFE4002B) : const Color(0xFFE4002B),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 20, vertical: 12),
                      ),
                      onPressed: () {
                        if (selectedType == ListingType.auction &&
                            !(formKey.currentState?.validate() ?? false)) {
                          return;
                        }
                        final modResult = ContentFilterService.checkFields(
                          [
                            titleCtrl.text,
                            authorCtrl.text,
                            descCtrl.text,
                            prefCtrl.text,
                            rarityNoteCtrl.text,
                            selectedCity,
                          ],
                          imageUrls: [coverCtrl.text],
                        );
                        if (!modResult.isAllowed) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(modResult.reason ??
                                  'Wykryto niedozwolone treści.'),
                              backgroundColor:
                                  Theme.of(context).colorScheme.error,
                            ),
                          );
                          return;
                        }
                        final priceVal = double.tryParse(
                            priceCtrl.text.trim().replaceAll(',', '.'));
                        final origVal = double.tryParse(
                            originalPriceCtrl.text.trim().replaceAll(',', '.'));
                        final buyNowVal = buyNowPriceCtrl.text.trim().isNotEmpty
                            ? double.tryParse(buyNowPriceCtrl.text
                                .trim()
                                .replaceAll(',', '.'))
                            : null;
                        final rarityNote = rarityNoteCtrl.text.trim();
                        final parsedQty =
                            int.tryParse(quantityCtrl.text.trim());
                        final finalQuantity =
                            (parsedQty != null && parsedQty > 0)
                                ? parsedQty
                                : _currentListing.quantity;
                        final double? finalOriginalPrice =
                            (selectedType == ListingType.exchange ||
                                    selectedType == ListingType.auction ||
                                    origVal == null ||
                                    priceVal == null ||
                                    origVal <= priceVal)
                                ? null
                                : origVal;
                        final updatedBook = _currentListing.book.copyWith(
                          title: titleCtrl.text.trim().isNotEmpty
                              ? titleCtrl.text.trim()
                              : _currentListing.book.title,
                          author: authorCtrl.text.trim().isNotEmpty
                              ? authorCtrl.text.trim()
                              : _currentListing.book.author,
                          condition: selectedCondition,
                          coverUrl: coverCtrl.text.trim().isNotEmpty
                              ? coverCtrl.text.trim()
                              : _currentListing.book.coverUrl,
                          description: descCtrl.text.trim(),
                        );

                        final updatedListing = _currentListing.copyWith(
                          book: updatedBook,
                          type: selectedType,
                          price: selectedType == ListingType.exchange
                              ? null
                              : priceVal,
                          clearPrice: selectedType == ListingType.exchange,
                          originalPrice: finalOriginalPrice,
                          clearOriginalPrice: finalOriginalPrice == null,
                          city: selectedCity,
                          exchangePreferences: prefCtrl.text.trim().isNotEmpty
                              ? prefCtrl.text.trim()
                              : null,
                          clearExchangePreferences:
                              prefCtrl.text.trim().isEmpty,
                          startingPrice: selectedType == ListingType.auction
                              ? (_currentListing.bidsCount > 0
                                  ? _currentListing.startingPrice
                                  : priceVal)
                              : null,
                          minBidIncrement: selectedType == ListingType.auction
                              ? minBidIncrement
                              : 5.0,
                          buyNowPrice: selectedType == ListingType.auction
                              ? buyNowVal
                              : null,
                          clearBuyNowPrice:
                              selectedType != ListingType.auction ||
                                  buyNowVal == null,
                          auctionEndsAt: selectedType == ListingType.auction
                              ? (_currentListing.auctionEndsAt ??
                                  DateTime.now().add(
                                      Duration(days: auctionDurationDays)))
                              : null,
                          rarityNote: selectedType == ListingType.auction &&
                                  rarityNote.isNotEmpty
                              ? rarityNote
                              : null,
                          auctionStatus: selectedType == ListingType.auction
                              ? (_currentListing.auctionStatus ?? 'active')
                              : null,
                          quantity: finalQuantity,
                        );

                        provider.updateListing(updatedListing);
                        setState(() {
                          _currentListing = updatedListing;
                        });

                        Navigator.pop(mCtx);
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Zaktualizowano ogłoszenie!'),
                          ),
                        );
                      },
                      child: const Text('Zapisz zmiany'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        ),
        );
      },
    );
}

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final provider = context.watch<CzytellaProvider>();
    final liveIdx =
        provider.allListings.indexWhere((l) => l.id == _currentListing.id);
    if (liveIdx != -1) {
      _currentListing = provider.allListings[liveIdx];
    }
    final distanceKm = provider.getDistanceFromUser(_currentListing);
    final isNearby = distanceKm <= 5.0;
    final isMine = _isMyListing(provider);
    final isDark = theme.brightness == Brightness.dark;
    final screenWidth = MediaQuery.of(context).size.width;
    final isDesktop = screenWidth >= 800;
    final coverWidth = isDesktop ? 180.0 : (screenWidth < 380 ? 125.0 : 140.0);
    final coverHeight = coverWidth * 1.5;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Szczegóły oferty'),
        actions: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.visibility_outlined,
                  size: 18,
                  color: isDark ? Colors.grey.shade400 : Colors.grey.shade600,
                ),
                const SizedBox(width: 4),
                Text(
                  '${_currentListing.viewsCount}',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.grey.shade300 : Colors.grey.shade700,
                  ),
                ),
              ],
            ),
          ),
          TextButton.icon(
            onPressed: () async {
              final ok = await provider.toggleListingFavorite(_currentListing.id);
              if (!ok && context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Zaloguj się, aby obserwować książkę.'),
                    behavior: SnackBarBehavior.floating,
                  ),
                );
              }
            },
            icon: Icon(
              _currentListing.isFavorited
                  ? Icons.favorite
                  : Icons.favorite_border,
              size: 20,
              color: _currentListing.isFavorited
                  ? Colors.redAccent
                  : (isDark ? Colors.grey.shade300 : Colors.grey.shade700),
            ),
            label: Text(
              '${_currentListing.favoritesCount}',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: _currentListing.isFavorited
                    ? Colors.redAccent
                    : (isDark ? Colors.grey.shade300 : Colors.grey.shade700),
              ),
            ),
          ),
          if (isMine) ...[
            IconButton(
              icon: const Icon(Icons.edit_outlined),
              tooltip: 'Edytuj ogłoszenie',
              onPressed: () => _openEditListingDialog(context, provider),
            ),
            IconButton(
              icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
              tooltip: 'Usuń ogłoszenie',
              onPressed: () => _confirmDeleteListing(context, provider),
            ),
          ] else if (provider.isAdmin) ...[
            IconButton(
              icon: const Icon(Icons.shield_outlined, color: Colors.red),
              tooltip: 'Usuń jako Administrator',
              onPressed: () => _confirmAdminDeleteListing(provider),
            ),
          ],
          Builder(
            builder: (btnContext) => IconButton(
              icon: const Icon(Icons.share_outlined),
              tooltip: 'Udostępnij ogłoszenie',
              onPressed: () => _shareListing(btnContext),
            ),
          ),
        ],
      ),
      body: SingleChildScrollView(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 880),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: isDesktop ? 24 : 0,
                vertical: isDesktop ? 20 : 0,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
            // Banner if user's own listing
            if (isMine)
              Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
                color: isDark ? const Color(0xFF1E3520) : Colors.green.shade100,
                child: Row(
                  children: [
                    Icon(Icons.verified_user_outlined,
                        size: 16,
                        color: isDark
                            ? const Color(0xFFE4002B)
                            : const Color(0xFFE4002B)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'To jest Twoje ogłoszenie. Możesz je edytować lub usunąć.',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: isDark
                              ? const Color(0xFFA5F098)
                              : const Color(0xFFE4002B),
                        ),
                      ),
                    ),
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 2),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      icon: Icon(Icons.edit,
                          size: 13,
                          color: isDark
                              ? const Color(0xFFE4002B)
                              : const Color(0xFFE4002B)),
                      label: Text('Edytuj',
                          style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: isDark
                                  ? const Color(0xFFE4002B)
                                  : const Color(0xFFE4002B))),
                      onPressed: () =>
                          _openEditListingDialog(context, provider),
                    ),
                  ],
                ),
              ),

            // Top Cover & Main Details Banner
            Container(
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceVariant.withOpacity(0.35),
                borderRadius: isDesktop
                    ? BorderRadius.zero
                    : BorderRadius.zero,
                border: isDesktop
                    ? Border.all(
                        color: isDark
                            ? const Color(0xFF27272B)
                            : Colors.grey.shade200,
                      )
                    : null,
              ),
              padding: EdgeInsets.symmetric(
                horizontal: isDesktop ? 28 : 20,
                vertical: isDesktop ? 26 : 24,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Book Cover using BookCoverWidget
                  BookCoverWidget(
                    book: _currentListing.book,
                    width: coverWidth,
                    height: coverHeight,
                    borderRadius: BorderRadius.zero,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.18),
                        blurRadius: 10,
                        offset: const Offset(2, 4),
                      ),
                    ],
                  ),
                  const SizedBox(width: 18),

                  // Metadata column
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Type Badge
                        _buildDetailTypeBadge(_currentListing, isDark),
                        const SizedBox(height: 8),

                        // Title
                        Text(
                          _currentListing.book.title,
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.bold,
                            height: 1.2,
                          ),
                        ),
                        const SizedBox(height: 4),

                        // Author
                        Text(
                          _currentListing.book.author,
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: theme.colorScheme.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 10),

                        // Condition Chip
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: isDark ? const Color(0xFF141416) : Colors.white,
                            borderRadius: BorderRadius.zero,
                            border: Border.all(color: isDark ? const Color(0xFF27272B) : Colors.grey.shade300),
                          ),
                          child: Text(
                            'Stan: ${_currentListing.book.condition.label}',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: isDark ? Colors.grey.shade200 : Colors.black87,
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),

                        // Location
                        Row(
                          children: [
                            Icon(Icons.location_on,
                                size: 16, color: isDark ? Colors.grey.shade400 : Colors.grey.shade700),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                _currentListing.district != null
                                    ? '${_currentListing.city}, ${_currentListing.district}'
                                    : _currentListing.city,
                                style: TextStyle(
                                  fontSize: 13,
                                  color: isDark ? Colors.grey.shade300 : Colors.grey.shade800,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),

                        // Quantity
                        Row(
                          children: [
                            Icon(Icons.inventory_2_outlined,
                                size: 16, color: isDark ? Colors.grey.shade400 : Colors.grey.shade700),
                            const SizedBox(width: 4),
                            Text(
                              'Dostępne: ${_currentListing.quantity} szt.',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                                color: isDark ? Colors.grey.shade300 : Colors.grey.shade800,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // Distance Radar Banner (<= 5 km)
            if (isNearby)
              Container(
                margin: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF162E18) : Colors.green.shade50,
                  borderRadius: BorderRadius.zero,
                  border: Border.all(color: isDark ? const Color(0xFF28552D) : Colors.green.shade300),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF1F4324) : Colors.green.shade100,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(Icons.near_me,
                          size: 18, color: isDark ? const Color(0xFFE4002B) : Colors.green.shade900),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'W Twojej okolicy (${DistanceService.formatDistance(distanceKm)})',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                              color: isDark ? const Color(0xFFE4002B) : Colors.green.shade900,
                            ),
                          ),
                          Text(
                            'Idealna okazja do szybkiej wymiany osobiście bez kosztów wysyłki!',
                            style: TextStyle(
                              fontSize: 11,
                              color: isDark ? Colors.grey.shade300 : Colors.black87,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

            // Content Sections
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (_currentListing.isAuction) ...[
                    AuctionBiddingPanel(
                      listing: _currentListing,
                      isOwner: _isMyListing(provider),
                      onListingUpdated: (updated) {
                        setState(() {
                          _currentListing = updated;
                        });
                      },
                    ),
                    const SizedBox(height: 20),
                  ],
                  // Description
                  if (_currentListing.book.description.trim().isNotEmpty) ...[
                    Text(
                      'O książce:',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _currentListing.book.description,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        height: 1.45,
                        color: isDark
                            ? const Color(0xFFDDE3DD)
                            : Colors.grey.shade800,
                      ),
                    ),
                    const SizedBox(height: 20),
                  ],

                  // Exchange Preferences
                  if (_currentListing.exchangePreferences != null &&
                      _currentListing.exchangePreferences!.isNotEmpty) ...[
                    Text(
                      'Preferencje wymiany:',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF2E2413) : Colors.amber.shade50,
                        borderRadius: BorderRadius.zero,
                        border: Border.all(color: isDark ? const Color(0xFF5E4923) : Colors.amber.shade200),
                      ),
                      child: Text(
                        _currentListing.exchangePreferences!,
                        style: TextStyle(
                          fontSize: 13,
                          color: isDark ? const Color(0xFFFFD54F) : Colors.brown.shade900,
                          height: 1.3,
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                  ],

                  // Additional metadata details
                  _buildBookSpecs(context, _currentListing.book),
                  const SizedBox(height: 20),

                  // Seller Profile Card (or My Account indicator)
                  _buildSellerCard(context, provider),
                  const SizedBox(height: 12),
                  _buildSellerReviewsSection(context, provider),
                  if (provider.currentUser?.id != _currentListing.sellerId) ...[
                    const SizedBox(height: 10),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        icon: Icon(
                          Icons.report_problem_outlined,
                          size: 16,
                          color: Colors.grey.shade600,
                        ),
                        label: Text(
                          'Zgłoś oszustwo lub nieprawidłowość',
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.grey.shade600,
                          ),
                        ),
                        onPressed: () => ReportAbuseDialog.show(
                          context,
                          targetType: 'listing',
                          targetId: _currentListing.id,
                          targetLabel:
                              'Ogłoszenie: ${_currentListing.book.title} (sprzedawca: ${_currentListing.sellerName})',
                          reportedUserId: _currentListing.sellerId,
                          reportedUserName: _currentListing.sellerName,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  BookDiscussionSection(book: _currentListing.book),
                  const SizedBox(height: 40),
                ],
              ),
            ),
          ],
        ),
            ),
          ),
        ),
      ),

      // Bottom Bar with Action Buttons
      bottomNavigationBar: Container(
        padding: EdgeInsets.fromLTRB(
            isDesktop ? 24 : 16, 12, isDesktop ? 24 : 16, 16),
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.08),
              blurRadius: 8,
              offset: const Offset(0, -3),
            ),
          ],
        ),
        child: SafeArea(
          child: Center(
            heightFactor: 1.0,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 880),
              child: isMine
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 7),
                      margin: const EdgeInsets.only(bottom: 10),
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF162E18) : Colors.green.shade50,
                        borderRadius: BorderRadius.zero,
                        border: Border.all(color: isDark ? const Color(0xFF28552D) : Colors.green.shade200),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.info_outline,
                              size: 15, color: isDark ? const Color(0xFFE4002B) : Colors.green.shade900),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'To Twoja oferta. Inni czytelnicy widzą tutaj przycisk „Napisz na czacie” i mogą pisać do Ciebie.',
                              style: TextStyle(
                                fontSize: 11,
                                color: isDark ? const Color(0xFFC7EBC6) : Colors.green.shade900,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            icon: const Icon(Icons.delete_outline,
                                color: Colors.red),
                            label: const Text(
                              'Usuń ogłoszenie',
                              style: TextStyle(
                                  color: Colors.red,
                                  fontWeight: FontWeight.bold),
                            ),
                            style: OutlinedButton.styleFrom(
                              side: const BorderSide(color: Colors.red),
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.zero,
                              ),
                            ),
                            onPressed: () =>
                                _confirmDeleteListing(context, provider),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: FilledButton.icon(
                            icon: const Icon(Icons.edit_outlined),
                            label: const Text(
                              'Edytuj ofertę',
                              style: TextStyle(fontWeight: FontWeight.bold),
                            ),
                            style: FilledButton.styleFrom(
                              backgroundColor: isDark ? const Color(0xFFE4002B) : const Color(0xFFE4002B),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.zero,
                              ),
                            ),
                            onPressed: () =>
                                _openEditListingDialog(context, provider),
                          ),
                        ),
                      ],
                    ),
                  ],
                )
              : Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    if (provider.canAddToCart(_currentListing))
                      Row(
                        children: [
                          Expanded(
                            flex: 3,
                            child: FilledButton.icon(
                              icon: const Icon(Icons.flash_on_rounded),
                              label: Text(
                                'Kup teraz (${_currentListing.price?.toStringAsFixed(0) ?? "--"} zł)',
                                style: const TextStyle(fontWeight: FontWeight.bold),
                              ),
                              style: FilledButton.styleFrom(
                                backgroundColor: const Color(0xFFE4002B),
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(vertical: 14),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.zero,
                                ),
                              ),
                              onPressed: () {
                                if (!provider.isInCart(_currentListing.id)) {
                                  provider.addToCart(_currentListing);
                                }
                                CartDialog.show(context);
                              },
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            flex: 2,
                            child: OutlinedButton.icon(
                              icon: Icon(
                                provider.isInCart(_currentListing.id)
                                    ? Icons.shopping_cart_checkout
                                    : Icons.add_shopping_cart_rounded,
                                size: 18,
                              ),
                              label: Text(
                                provider.isInCart(_currentListing.id)
                                    ? 'W koszyku'
                                    : 'Do koszyka',
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5),
                              ),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: Colors.teal.shade700,
                                side: BorderSide(color: Colors.teal.shade700),
                                padding: const EdgeInsets.symmetric(vertical: 14),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.zero,
                                ),
                              ),
                              onPressed: () {
                                if (provider.isInCart(_currentListing.id)) {
                                  CartDialog.show(context);
                                } else {
                                  provider.addToCart(_currentListing);
                                  CartToast.show(
                                    context,
                                    bookTitle: _currentListing.book.title,
                                    actionLabel: 'Kup teraz',
                                    onAction: () => CartDialog.show(context),
                                  );
                                }
                              },
                            ),
                          ),
                        ],
                      ),
                    Row(
                      children: [
                        if (_currentListing.type != ListingType.sale &&
                            _currentListing.type != ListingType.auction) ...[
                          // Propose Exchange Button
                          Expanded(
                            child: OutlinedButton.icon(
                              icon: const Icon(Icons.swap_horiz),
                              label: const Text('Zaproponuj wymianę'),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: isDark ? const Color(0xFFE4002B) : const Color(0xFFE4002B),
                                side: BorderSide(color: isDark ? const Color(0xFFE4002B) : const Color(0xFFE4002B)),
                                padding: const EdgeInsets.symmetric(vertical: 14),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.zero,
                                ),
                              ),
                              onPressed: () {
                                if (!provider.isAuthenticated) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                          'Zaloguj się, aby zaproponować wymianę książek.'),
                                    ),
                                  );
                                  AuthDialog.show(context);
                                  return;
                                }
                                _openExchangeProposalModal(context, provider);
                              },
                            ),
                          ),
                          const SizedBox(width: 10),
                        ],

                        // Open Internal Chat Button
                        Expanded(
                          child: FilledButton.icon(
                            icon: const Icon(Icons.chat_outlined),
                            label: const Text('Napisz na czacie'),
                            style: FilledButton.styleFrom(
                              backgroundColor: isDark ? const Color(0xFFE4002B) : const Color(0xFFE4002B),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.zero,
                              ),
                            ),
                            onPressed: () {
                              if (!provider.isAuthenticated ||
                                  provider.sessionExpired) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      provider.sessionExpired
                                          ? 'Sesja wygasła. Zaloguj się ponownie, aby pisać na czacie.'
                                          : 'Zaloguj się, aby pisać na czacie z właścicielem oferty.',
                                    ),
                                  ),
                                );
                                AuthDialog.show(context);
                                return;
                              }
                              final conv = provider
                                  .getOrCreateConversationForListing(_currentListing);
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (ctx) =>
                                      ChatDetailScreen(conversation: conv),
                                ),
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDetailTypeBadge(Listing listing, bool isDark) {
    if (listing.type == ListingType.auction) {
      final accent =
          isDark ? const Color(0xFFFBBF24) : const Color(0xFFB45309);
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: accent.withOpacity(0.16),
          border: Border.all(color: accent.withOpacity(0.5)),
          borderRadius: BorderRadius.zero,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.gavel_rounded, size: 13, color: accent),
            const SizedBox(width: 5),
            Text(
              listing.isAuctionEnded
                  ? 'Aukcja zakończona · ${listing.effectiveCurrentPrice.toStringAsFixed(0)} zł'
                  : 'Aukcja · ${listing.effectiveCurrentPrice.toStringAsFixed(0)} zł',
              style: TextStyle(
                color: accent,
                fontWeight: FontWeight.bold,
                fontSize: 12,
              ),
            ),
          ],
        ),
      );
    } else if (listing.type == ListingType.exchange) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1E284A) : Colors.indigo.shade100,
          borderRadius: BorderRadius.zero,
        ),
        child: Text(
          'Tylko wymiana',
          style: TextStyle(
            color: isDark ? const Color(0xFF90CAF9) : Colors.indigo.shade900,
            fontWeight: FontWeight.bold,
            fontSize: 12,
          ),
        ),
      );
    } else if (listing.type == ListingType.sale) {
      if (listing.hasDiscount) {
        final greenColor =
            isDark ? const Color(0xFF4ADE80) : const Color(0xFF15803D);
        return Wrap(
          spacing: 8,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF113834) : Colors.teal.shade100,
                borderRadius: BorderRadius.zero,
              ),
              child: Text(
                'Sprzedaż',
                style: TextStyle(
                  color:
                      isDark ? const Color(0xFF80CBC4) : Colors.teal.shade900,
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                ),
              ),
            ),
            Text(
              '${listing.originalPrice!.toStringAsFixed(0)} zł',
              style: TextStyle(
                fontSize: 13,
                color: isDark ? Colors.grey.shade400 : Colors.grey.shade600,
                decoration: TextDecoration.lineThrough,
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              color: greenColor,
              child: Text(
                '-${listing.discountPercent}%',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.black : Colors.white,
                ),
              ),
            ),
            Text(
              '${listing.price!.toStringAsFixed(0)} zł',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.bold,
                color: greenColor,
              ),
            ),
          ],
        );
      }
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF113834) : Colors.teal.shade100,
          borderRadius: BorderRadius.zero,
        ),
        child: Text(
          'Sprzedaż: ${listing.price?.toStringAsFixed(0) ?? "--"} PLN',
          style: TextStyle(
            color: isDark ? const Color(0xFF80CBC4) : Colors.teal.shade900,
            fontWeight: FontWeight.bold,
            fontSize: 12,
          ),
        ),
      );
    } else {
      if (listing.hasDiscount) {
        final greenColor =
            isDark ? const Color(0xFF4ADE80) : const Color(0xFF15803D);
        return Wrap(
          spacing: 8,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF382A13) : Colors.amber.shade100,
                borderRadius: BorderRadius.zero,
              ),
              child: Text(
                'Wymiana lub sprzedaż',
                style: TextStyle(
                  color:
                      isDark ? const Color(0xFFFFD54F) : Colors.brown.shade900,
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                ),
              ),
            ),
            Text(
              '${listing.originalPrice!.toStringAsFixed(0)} zł',
              style: TextStyle(
                fontSize: 13,
                color: isDark ? Colors.grey.shade400 : Colors.grey.shade600,
                decoration: TextDecoration.lineThrough,
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              color: greenColor,
              child: Text(
                '-${listing.discountPercent}%',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.black : Colors.white,
                ),
              ),
            ),
            Text(
              '${listing.price!.toStringAsFixed(0)} zł',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.bold,
                color: greenColor,
              ),
            ),
          ],
        );
      }
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF382A13) : Colors.amber.shade100,
          borderRadius: BorderRadius.zero,
        ),
        child: Text(
          'Wymiana lub sprzedaż (${listing.price?.toStringAsFixed(0) ?? "--"} PLN)',
          style: TextStyle(
            color: isDark ? const Color(0xFFFFD54F) : Colors.brown.shade900,
            fontWeight: FontWeight.bold,
            fontSize: 12,
          ),
        ),
      );
    }
  }

  Widget _buildSellerCard(BuildContext context, CzytellaProvider provider) {
    final isMine = _isMyListing(provider);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isMine
            ? (isDark ? const Color(0xFF162E18) : Colors.green.shade50)
            : (isDark ? const Color(0xFF141416) : Colors.grey.shade50),
        borderRadius: BorderRadius.zero,
        border: Border.all(
          color: isMine
              ? (isDark ? const Color(0xFF28552D) : Colors.green.shade200)
              : (isDark ? const Color(0xFF27272B) : Colors.grey.shade200),
        ),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 22,
            backgroundColor: isMine
                ? (isDark ? const Color(0xFFE4002B) : const Color(0xFFE4002B))
                : (isDark ? const Color(0xFF1C3A35) : Colors.teal.shade100),
            child: Builder(
              builder: (_) {
                final rawAvatar = (isMine &&
                        provider.currentUser?.avatarUrl != null &&
                        provider.currentUser!.avatarUrl!.trim().isNotEmpty)
                    ? provider.currentUser!.avatarUrl
                    : _currentListing.sellerAvatarUrl;
                final avatarUrl = ApiService.resolveImageUrl(rawAvatar);
                final fallback = Text(
                  _currentListing.sellerName.isNotEmpty
                      ? _currentListing.sellerName[0].toUpperCase()
                      : 'U',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: isMine
                        ? Colors.white
                        : (isDark
                            ? const Color(0xFF80CBC4)
                            : Colors.teal.shade800),
                  ),
                );
                if (avatarUrl == null) return fallback;
                return ClipOval(
                  child: Image.network(
                    avatarUrl,
                    width: 44,
                    height: 44,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => fallback,
                  ),
                );
              },
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        isMine ? 'Moje konto' : _currentListing.sellerName,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                          color: isDark ? Colors.white : Colors.black87,
                        ),
                      ),
                    ),
                    if (isMine) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 1),
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFF2E5E33)
                              : Colors.green.shade200,
                          borderRadius: BorderRadius.zero,
                        ),
                        child: Text('Autor',
                            style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: isDark
                                    ? Colors.white
                                    : Colors.green.shade900)),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 6,
                  runSpacing: 2,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.star, size: 14, color: Colors.amber),
                        const SizedBox(width: 2),
                        Text(
                          '${_currentListing.sellerRating}',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: isDark ? Colors.grey.shade200 : Colors.black87,
                          ),
                        ),
                      ],
                    ),
                    Text(
                      '• ${_currentListing.completedExchangesCount} udanych transakcji',
                      style: TextStyle(
                        fontSize: 11,
                        color: isDark ? Colors.grey.shade400 : Colors.grey.shade700,
                      ),
                    ),
                    if (_sellerReviewCount > 0)
                      Text(
                        '• $_sellerReviewCount ${_sellerReviewCount == 1 ? 'opinia' : 'opinii'}',
                        style: TextStyle(
                          fontSize: 11,
                          color: isDark ? Colors.grey.shade400 : Colors.grey.shade700,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          if (!isMine) ...[
            const SizedBox(width: 8),
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Builder(
                  builder: (ctx) {
                    final isFollowing =
                        provider.isFollowingSeller(_currentListing.sellerId);
                    return OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 6),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        backgroundColor: isFollowing
                            ? const Color(0xFFE4002B).withValues(alpha: 0.12)
                            : null,
                        foregroundColor: const Color(0xFFE4002B),
                        side: BorderSide(
                          color: isFollowing
                              ? const Color(0xFFE4002B)
                              : (isDark
                                  ? Colors.grey.shade700
                                  : Colors.grey.shade400),
                        ),
                      ),
                      icon: Icon(
                        isFollowing
                            ? Icons.notifications_active_rounded
                            : Icons.person_add_alt_1_outlined,
                        size: 15,
                      ),
                      label: Text(
                        isFollowing ? 'Obserwujesz' : 'Obserwuj',
                        style: const TextStyle(
                            fontSize: 12, fontWeight: FontWeight.bold),
                      ),
                      onPressed: () =>
                          _handleFollowSellerTap(context, provider),
                    );
                  },
                ),
                const SizedBox(height: 4),
                TextButton.icon(
                  style: TextButton.styleFrom(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    foregroundColor: isDark
                        ? const Color(0xFFE4002B)
                        : const Color(0xFFE4002B),
                  ),
                  icon: Icon(
                    provider.isAuthenticated
                        ? Icons.rate_review_outlined
                        : Icons.lock_outline,
                    size: 16,
                  ),
                  label: Text(
                    provider.isAuthenticated
                        ? (_sellerReviews.any(
                                (r) => r.reviewerId == provider.currentUser?.id)
                            ? 'Edytuj opinię'
                            : 'Oceń')
                        : 'Oceń',
                    style: const TextStyle(
                        fontSize: 12, fontWeight: FontWeight.bold),
                  ),
                  onPressed: () => _handleRateSellerTap(context, provider),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _handleFollowSellerTap(
      BuildContext context, CzytellaProvider provider) async {
    if (!provider.isAuthenticated) {
      final messenger = ScaffoldMessenger.of(context);
      final screenWidth = MediaQuery.of(context).size.width;
      messenger.hideCurrentSnackBar();
      final controller = messenger.showSnackBar(
        SnackBar(
          content: const Text('Zaloguj się, aby obserwować sprzedawcę.'),
          behavior: SnackBarBehavior.floating,
          width: screenWidth > 460 ? 400 : null,
          duration: const Duration(seconds: 4),
          action: SnackBarAction(
            label: 'Zaloguj',
            onPressed: () => AuthDialog.show(context),
          ),
        ),
      );
      Future.delayed(const Duration(seconds: 4), () {
        try {
          controller.close();
        } catch (_) {}
      });
      return;
    }

    final wasFollowing = provider.isFollowingSeller(_currentListing.sellerId);
    final ok = await provider.toggleFollowSeller(
      sellerId: _currentListing.sellerId,
      sellerName: _currentListing.sellerName,
    );
    if (!context.mounted || !ok) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          wasFollowing
              ? 'Przestałeś obserwować sprzedawcę ${_currentListing.sellerName}.'
              : 'Obserwujesz sprzedawcę ${_currentListing.sellerName}. Powiadomimy Cię o nowych ofertach.',
        ),
      ),
    );
  }

  void _handleRateSellerTap(BuildContext context, CzytellaProvider provider) {
    if (!provider.isAuthenticated) {
      final isWide = MediaQuery.of(context).size.width >= 520;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          width: isWide ? 380 : null,
          duration: const Duration(seconds: 2),
          content: const Text(
            'Zaloguj się, aby wystawiać oceny i komentarze.',
            textAlign: TextAlign.center,
          ),
        ),
      );
      AuthDialog.show(context);
      return;
    }
    _openReviewDialog(context, provider);
  }

  Future<void> _openReviewDialog(BuildContext context, CzytellaProvider provider) async {
    final messenger = ScaffoldMessenger.of(context);
    final existing = _sellerReviews
        .where((r) => r.reviewerId == provider.currentUser?.id)
        .toList();
    int selectedRating = existing.isNotEmpty ? existing.first.rating : 5;
    final commentCtrl = TextEditingController(
      text: existing.isNotEmpty ? existing.first.comment : '',
    );
    String? errorMsg;
    bool isSubmitting = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          return AlertDialog(
            title: Text(
              existing.isNotEmpty
                  ? 'Edytuj opinię o ${_currentListing.sellerName}'
                  : 'Oceń sprzedawcę: ${_currentListing.sellerName}',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Twoja ocena:',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(5, (i) {
                      final star = i + 1;
                      return IconButton(
                        icon: Icon(
                          star <= selectedRating
                              ? Icons.star_rounded
                              : Icons.star_outline_rounded,
                          color: Colors.amber,
                          size: 32,
                        ),
                        onPressed: isSubmitting
                            ? null
                            : () => setDialogState(() => selectedRating = star),
                      );
                    }),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: commentCtrl,
                    maxLines: 3,
                    maxLength: 500,
                    enabled: !isSubmitting,
                    decoration: InputDecoration(
                      labelText: 'Komentarz *',
                      hintText: 'Opisz przebieg transakcji lub kontakt ze sprzedawcą...',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.zero,
                      ),
                    ),
                  ),
                  if (errorMsg != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      errorMsg!,
                      style: TextStyle(color: Colors.red.shade700, fontSize: 12),
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: isSubmitting ? null : () => Navigator.of(ctx).pop(),
                child: const Text('Anuluj'),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFFE4002B),
                ),
                onPressed: isSubmitting
                    ? null
                    : () async {
                        final comment = commentCtrl.text.trim();
                        if (comment.length < 2) {
                          setDialogState(() {
                            errorMsg = 'Napisz krótki komentarz (min. 2 znaki).';
                          });
                          return;
                        }
                        final modError = ContentFilterService.validateField(comment);
                        if (modError != null) {
                          setDialogState(() => errorMsg = modError);
                          return;
                        }
                        setDialogState(() {
                          isSubmitting = true;
                          errorMsg = null;
                        });
                        final res = await provider.submitSellerReview(
                          sellerId: _currentListing.sellerId,
                          rating: selectedRating,
                          comment: comment,
                          listingId: _currentListing.id,
                        );
                        if (!ctx.mounted) return;
                        if (res['success'] == true) {
                          Navigator.of(ctx).pop();
                          await _loadSellerReviews();
                          messenger.showSnackBar(
                            const SnackBar(
                              content: Text('Dziękujemy! Twoja opinia została zapisana.'),
                            ),
                          );
                        } else {
                          setDialogState(() {
                            isSubmitting = false;
                            errorMsg = res['error']?.toString() ?? 'Nie udało się zapisać opinii.';
                          });
                        }
                      },
                child: isSubmitting
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text('Zapisz opinię'),
              ),
            ],
          );
        },
      ),
    );
    commentCtrl.dispose();
  }

  Widget _buildSellerReviewsSection(BuildContext context, CzytellaProvider provider) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isMine = _isMyListing(provider);
    final isMobile = MediaQuery.of(context).size.width < 600;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF141416) : Colors.grey.shade50,
        borderRadius: BorderRadius.zero,
        border: Border.all(
          color: isDark ? const Color(0xFF27272B) : Colors.grey.shade200,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.reviews_outlined, size: 17, color: Colors.amber),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Opinie o sprzedawcy ($_sellerReviewCount)',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13.5,
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                ),
              ),
              if (!isMine && !provider.isAuthenticated) ...[
                const SizedBox(width: 8),
                if (isMobile)
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      foregroundColor: isDark ? const Color(0xFFE4002B) : const Color(0xFFE4002B),
                    ),
                    onPressed: () => AuthDialog.show(context),
                    icon: const Icon(Icons.lock_outline, size: 15),
                    label: const Text(
                      'Oceń',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                    ),
                  )
                else
                  TextButton(
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      foregroundColor: isDark ? const Color(0xFFE4002B) : const Color(0xFFE4002B),
                    ),
                    onPressed: () => AuthDialog.show(context),
                    child: const Text(
                      'Zaloguj się, aby ocenić',
                      style: TextStyle(fontSize: 11.5),
                    ),
                  ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          if (_isLoadingReviews)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Center(
                child: SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            )
          else if (_sellerReviews.isEmpty)
            Text(
              provider.isAuthenticated && !isMine
                  ? 'Brak opinii. Kliknij „Oceń”, aby wystawić pierwszą opinię temu sprzedawcy.'
                  : 'Ten sprzedawca nie ma jeszcze opinii. Tylko zarejestrowani użytkownicy mogą dodawać oceny i komentarze.',
              style: TextStyle(
                fontSize: 12,
                color: isDark ? Colors.grey.shade400 : Colors.grey.shade600,
              ),
            )
          else
            ..._sellerReviews.take(5).map((rev) {
              return Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: isDark ? Colors.white.withOpacity(0.04) : Colors.white,
                    borderRadius: BorderRadius.zero,
                    border: Border.all(
                      color: isDark ? Colors.grey.shade800 : Colors.grey.shade200,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              rev.reviewerName,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 12.5,
                              ),
                            ),
                          ),
                          ...List.generate(
                            5,
                            (idx) => Icon(
                              idx < rev.rating
                                  ? Icons.star_rounded
                                  : Icons.star_outline_rounded,
                              size: 14,
                              color: Colors.amber,
                            ),
                          ),
                        ],
                      ),
                      if (rev.comment.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          rev.comment,
                          style: TextStyle(
                            fontSize: 12,
                            color: isDark ? Colors.grey.shade300 : Colors.black87,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _buildBookSpecs(BuildContext context, Book book) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Metryka książki:',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 14,
            color: isDark ? Colors.white : Colors.black87,
          ),
        ),
        const SizedBox(height: 8),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF141416) : Colors.grey.shade50,
            borderRadius: BorderRadius.zero,
            border: Border.all(color: isDark ? const Color(0xFF27272B) : Colors.grey.shade200),
          ),
          child: Column(
            children: [
              _buildSpecRow(context, 'Numer ISBN', book.isbn),
              if (book.publisher != null)
                _buildSpecRow(context, 'Wydawnictwo', book.publisher!),
              if (book.publishYear != null)
                _buildSpecRow(context, 'Rok wydania', '${book.publishYear}'),
              if (book.pageCount != null)
                _buildSpecRow(context, 'Liczba stron', '${book.pageCount}'),
              if (book.categories.isNotEmpty)
                _buildSpecRow(context, 'Kategoria', book.categories.join(', ')),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSpecRow(BuildContext context, String label, String value) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              color: isDark ? Colors.grey.shade400 : Colors.grey.shade600,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.end,
              softWrap: true,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white : Colors.black87,
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _openExchangeProposalModal(
      BuildContext context, CzytellaProvider provider) {
    final userBooks = provider.userBooks;

    if (userBooks.isEmpty) {
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Brak książek na półce'),
          content: const Text(
            'Aby zaproponować wymianę, dodaj najpierw przynajmniej jedną książkę do zakładki "Moje książki na wymianę/sprzedaż".',
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('OK'),
            ),
          ],
        ),
      );
      return;
    }

    UserBook? selectedUserBook = userBooks.first;
    final locationController = TextEditingController(
      text: 'np. stacja metra, rynek, kawiarnia',
    );

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        final isDark = Theme.of(ctx).brightness == Brightness.dark;
        return StatefulBuilder(
          builder: (context, setModalState) {
            return Padding(
              padding: EdgeInsets.only(
                top: 20,
                left: 20,
                right: 20,
                bottom: MediaQuery.of(context).viewInsets.bottom + 24,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF3E4F41) : Colors.grey.shade300,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Zaproponuj wymianę książek',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Wybierz książkę ze swojej półki, którą chcesz zaoferować za "${_currentListing.book.title}":',
                    style: TextStyle(
                      fontSize: 13,
                      color: isDark ? Colors.grey.shade300 : Colors.grey.shade700,
                    ),
                  ),
                  const SizedBox(height: 14),

                  // Book Selector
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.zero,
                      border: Border.all(
                        color: isDark ? const Color(0xFF27272B) : Colors.grey.shade300,
                      ),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<UserBook>(
                        isExpanded: true,
                        value: selectedUserBook,
                        dropdownColor: isDark ? const Color(0xFF141416) : null,
                        items: userBooks.map((ub) {
                          return DropdownMenuItem<UserBook>(
                            value: ub,
                            child: Text(
                              '${ub.book.title} (${ub.book.author})',
                              overflow: TextOverflow.ellipsis,
                            ),
                          );
                        }).toList(),
                        onChanged: (val) {
                          if (val != null) {
                            setModalState(() => selectedUserBook = val);
                          }
                        },
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),

                  // Location field
                  TextField(
                    controller: locationController,
                    decoration: const InputDecoration(
                      labelText: 'Proponowane miejsce bezpiecznego spotkania',
                      prefixIcon: Icon(Icons.place_outlined),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 18),

                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      icon: const Icon(Icons.send),
                      label: const Text('Wyślij propozycję na czacie'),
                      style: FilledButton.styleFrom(
                        backgroundColor: isDark ? const Color(0xFFE4002B) : const Color(0xFFE4002B),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      onPressed: () {
                      if (!provider.isAuthenticated) {
                        AuthDialog.show(context);
                        return;
                      }
                      if (selectedUserBook == null) return;
                      Navigator.pop(ctx);

                      final conv = provider
                          .getOrCreateConversationForListing(_currentListing);

                      final proposal = ExchangeProposal(
                        id: 'prop_${DateTime.now().millisecondsSinceEpoch}',
                        offeredBookTitle:
                            '${selectedUserBook!.book.title} (${selectedUserBook!.book.author})',
                        offeredBookCover: selectedUserBook!.book.coverUrl,
                        requestedBookTitle:
                            '${_currentListing.book.title} (${_currentListing.book.author})',
                        proposedLocation: locationController.text.trim(),
                        status: ProposalStatus.pending,
                      );

                      provider.sendMessage(
                        conv.id,
                        '',
                        proposal: proposal,
                      );

                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (c) => ChatDetailScreen(conversation: conv),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          );
        },
      );
    },
  );
}
}
