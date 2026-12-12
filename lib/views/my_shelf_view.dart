import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/book.dart';
import '../models/user_book.dart';
import '../models/wishlist_book.dart';
import '../models/listing.dart';
import '../providers/czytella_provider.dart';
import '../services/content_filter_service.dart';
import '../services/distance_service.dart';
import 'listing_detail_screen.dart';
import 'add_book_dialog.dart';
import 'isbn_scanner_view.dart';
import 'auth_dialog.dart';
import 'user_profile_dialog.dart';
import '../widgets/book_cover_widget.dart';
import '../widgets/cover_image_input.dart';
import '../widgets/user_avatar.dart';

class MyShelfView extends StatefulWidget {
  final int initialTabIndex;

  const MyShelfView({super.key, this.initialTabIndex = 0});

  @override
  State<MyShelfView> createState() => _MyShelfViewState();
}

class _MyShelfViewState extends State<MyShelfView>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 2,
      vsync: this,
      initialIndex: widget.initialTabIndex,
    );
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  void _openAddBookDialog(BuildContext context, {required bool isWishlist}) {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.zero),
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 520,
            maxHeight: MediaQuery.of(ctx).size.height * 0.85,
          ),
          child: AddBookDialog(isWishlist: isWishlist),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final provider = context.watch<CzytellaProvider>();
    final screenWidth = MediaQuery.of(context).size.width;
    final isDesktop = screenWidth >= 800;

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: isDesktop ? 0 : kToolbarHeight,
        automaticallyImplyLeading: false,
        title: isDesktop
            ? null
            : const Text(
                'Moja Półka Czytelnika',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
        actions: isDesktop
            ? null
            : [
                IconButton(
                  icon: provider.isAuthenticated
                      ? UserAvatar(
                          avatarUrl: provider.currentUser?.avatarUrl,
                          name: provider.currentUser!.name,
                          radius: 13,
                          backgroundColor: const Color(0xFFE4002B),
                          textColor: Colors.white,
                          fontSize: 10,
                        )
                      : const Icon(Icons.person_outline_rounded),
                  tooltip: provider.isAuthenticated
                      ? 'Panel czytelnika'
                      : 'Zaloguj się',
                  onPressed: () {
                    if (provider.isAuthenticated) {
                      UserProfileDialog.show(context);
                    } else {
                      AuthDialog.show(context);
                    }
                  },
                ),
              ],
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: theme.colorScheme.primary,
          indicatorWeight: 3,
          labelPadding: EdgeInsets.symmetric(horizontal: isDesktop ? 16 : 8),
          labelStyle: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: isDesktop ? 13 : 12,
          ),
          tabs: [
            Tab(
              icon: const Icon(Icons.swap_horizontal_circle_outlined, size: 20),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  'Wymiana / Sprzedaż (${provider.userBooks.length})',
                  maxLines: 1,
                ),
              ),
            ),
            Tab(
              icon: const Icon(Icons.favorite_outline, size: 20),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  'Książki których szukam (${provider.wishlist.length + provider.favoritedListings.length})',
                  maxLines: 1,
                ),
              ),
            ),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          // Tab 1: Moje książki na wymianę/sprzedaż
          _buildMyBooksTab(context, provider),

          // Tab 2: Książki których szukam (Lista życzeń)
          _buildWishlistTab(context, provider),
        ],
      ),
      floatingActionButton: isDesktop || !provider.isAuthenticated
          ? null
          : FloatingActionButton.extended(
              icon: const Icon(Icons.qr_code_scanner),
              label: Text(
                _tabController.index == 0
                    ? 'Zeskanuj na półkę'
                    : 'Zeskanuj do życzeń',
              ),
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (ctx) => IsbnScannerView(
                      targetMode: _tabController.index == 0
                          ? ScannerTargetMode.myBooks
                          : ScannerTargetMode.wishlist,
                    ),
                  ),
                );
              },
            ),
    );
  }

  Widget _buildAccountStatusBanner(
      BuildContext context, CzytellaProvider provider) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    if (provider.isAuthenticated) {
      return Container(
        margin: const EdgeInsets.fromLTRB(16, 12, 16, 6),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: isDark
              ? Colors.green.shade900.withOpacity(0.3)
              : Colors.green.shade50.withOpacity(0.7),
          borderRadius: BorderRadius.zero,
          border: Border.all(
              color: isDark ? Colors.green.shade800 : Colors.green.shade200),
        ),
        child: Row(
          children: [
            UserAvatar(
              avatarUrl: provider.currentUser?.avatarUrl,
              name: provider.currentUser!.name,
              radius: 14,
              backgroundColor: theme.colorScheme.primary,
              textColor: Colors.white,
              fontSize: 11,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Zalogowano: ${provider.currentUser!.name} (${provider.currentUser!.city})',
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: isDark ? Colors.green.shade300 : Colors.green.shade900,
                ),
              ),
            ),
            TextButton.icon(
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              icon: Icon(Icons.settings_outlined,
                  size: 14, color: theme.colorScheme.primary),
              label: Text(
                'Panel',
                style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: theme.colorScheme.primary),
              ),
              onPressed: () => UserProfileDialog.show(context),
            ),
          ],
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 6),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: isDark
            ? theme.colorScheme.surfaceContainer
            : const Color(0xFFFBFBFA),
        borderRadius: BorderRadius.zero,
        border: Border.all(
            color: isDark ? Colors.grey.shade800 : Colors.grey.shade300),
      ),
      child: Row(
        children: [
          Icon(Icons.cloud_sync_outlined,
              color: isDark ? Colors.grey.shade400 : Colors.grey.shade700,
              size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Zaloguj się, aby zsynchronizować półkę między urządzeniami.',
              style: TextStyle(
                fontSize: 12,
                color: isDark ? Colors.grey.shade300 : Colors.grey.shade800,
              ),
            ),
          ),
          FilledButton.tonal(
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            onPressed: () => AuthDialog.show(context),
            child: const Text('Zaloguj się',
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  Widget _buildLoginRequiredScreen(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                color: isDark
                    ? theme.colorScheme.surfaceContainer
                    : Colors.green.shade50,
                shape: BoxShape.circle,
              ),
              child: Icon(icon,
                  size: 52,
                  color: isDark
                      ? theme.colorScheme.primary
                      : const Color(0xFFE4002B)),
            ),
            const SizedBox(height: 20),
            Text(
              title,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 10),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
            ),
            const SizedBox(height: 28),
            FilledButton.icon(
              icon: const Icon(Icons.login_rounded),
              label: const Text('Zaloguj się'),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFE4002B),
                padding:
                    const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              ),
              onPressed: () => AuthDialog.show(context),
            ),
            const SizedBox(height: 12),
            TextButton(
              onPressed: () => AuthDialog.show(context),
              child: const Text('Nie masz konta? Zarejestruj się'),
            ),
          ],
        ),
      ),
    );
  }

  // TAB 1: Moje książki na wymianę/sprzedaż
  Widget _buildMyBooksTab(BuildContext context, CzytellaProvider provider) {
    // Niezalogowany użytkownik widzi ekran zachęcający do logowania
    if (!provider.isAuthenticated) {
      return _buildLoginRequiredScreen(
        context,
        icon: Icons.library_books_outlined,
        title: 'Zaloguj się, aby zobaczyć swoją półkę',
        subtitle:
            'Twoja półka jest powiązana z Twoim kontem czytelnika. Zaloguj się, aby dodawać, edytować i usuwać własne książki.',
      );
    }

    final books = provider.userBooks;

    if (books.isEmpty) {
      return Column(
        children: [
          _buildAccountStatusBanner(context, provider),
          Expanded(
            child: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.blue.shade50,
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.library_books,
                    size: 48, color: Colors.blue),
              ),
              const SizedBox(height: 18),
              const Text(
                'Brak książek na wymianę lub sprzedaż',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                'Dodaj książki, które przeczytałeś i chcesz wymienić na inne lub sprzedać lokalnym czytelnikom.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
              ),
              const SizedBox(height: 20),
              FilledButton.icon(
                icon: const Icon(Icons.qr_code_scanner),
                label: const Text('Zeskanuj kod ISBN aparatem'),
                onPressed: () async {
                  if (!provider.isAuthenticated) {
                    final loggedIn = await AuthDialog.show(context);
                    if (loggedIn != true || !context.mounted) return;
                  }
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (ctx) => const IsbnScannerView(
                        targetMode: ScannerTargetMode.myBooks,
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    ),
  ],
);
  }

  return ListView(
      padding: const EdgeInsets.symmetric(vertical: 12),
      children: [
        _buildAccountStatusBanner(context, provider),
        // Informational header
        Container(
          margin: const EdgeInsets.fromLTRB(16, 4, 16, 12),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.teal.shade50,
            borderRadius: BorderRadius.zero,
            border: Border.all(color: Colors.teal.shade100),
          ),
          child: Row(
            children: [
              const Icon(Icons.auto_stories, color: Colors.teal, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Twoje książki widoczne są w Twoim profilu. Możesz je w każdej chwili wystawić jako publiczne ogłoszenie w Czytelli.',
                  style: TextStyle(fontSize: 12, color: Colors.teal.shade900),
                ),
              ),
              TextButton(
                onPressed: () =>
                    _openAddBookDialog(context, isWishlist: false),
                child: const Text('+ Dodaj ręcznie'),
              ),
            ],
          ),
        ),

        // List of books (grid on desktop, list on mobile)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth > 650) {
                return GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 520,
                    mainAxisExtent: 175,
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 12,
                  ),
                  itemCount: books.length,
                  itemBuilder: (context, i) => _buildUserBookCard(
                      context, provider, books[i], isGrid: true),
                );
              } else {
                return Column(
                  children: books
                      .map((userBook) =>
                          _buildUserBookCard(context, provider, userBook))
                      .toList(),
                );
              }
            },
          ),
        ),
        const SizedBox(height: 80),
      ],
    );
  }

  Future<void> _openEditUserBookModal(
      BuildContext context, CzytellaProvider provider, UserBook ub) async {
    final formKey = GlobalKey<FormState>();
    final titleCtrl = TextEditingController(text: ub.book.title);
    final authorCtrl = TextEditingController(text: ub.book.author);
    final double? initialPrice = ub.price;
    final double? initialOriginalPrice = ub.originalPrice;
    final priceCtrl = TextEditingController(
      text: initialPrice != null ? initialPrice.toStringAsFixed(0) : '20',
    );
    final originalPriceCtrl = TextEditingController(
      text: initialOriginalPrice != null
          ? initialOriginalPrice.toStringAsFixed(0)
          : '',
    );
    final buyNowPriceCtrl = TextEditingController(
      text: ub.buyNowPrice != null ? ub.buyNowPrice!.toStringAsFixed(0) : '',
    );
    final rarityNoteCtrl = TextEditingController(text: ub.rarityNote ?? '');
    bool discountClearedManually = false;
    final coverCtrl = TextEditingController(text: ub.book.coverUrl ?? '');

    UserBookType selectedType = ub.type;
    BookCondition selectedCondition = ub.book.condition;
    bool isListed = ub.isListed;
    double minBidIncrement = const [2.0, 5.0, 10.0, 20.0, 50.0]
            .contains(ub.minBidIncrement)
        ? ub.minBidIncrement
        : 5.0;
    int auctionDurationDays =
        const [1, 3, 7, 14].contains(ub.auctionDurationDays)
            ? ub.auctionDurationDays
            : 7;

    await showDialog<void>(
      context: context,
      builder: (mCtx) => Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 560,
            maxHeight: MediaQuery.of(mCtx).size.height * 0.9,
          ),
          child: StatefulBuilder(
            builder: (ctx, setSheetState) => Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                  children: [
                    const Icon(Icons.edit_note,
                        size: 24, color: Color(0xFFE4002B)),
                    const SizedBox(width: 8),
                    const Text(
                      'Edytuj książkę na półce',
                      style:
                          TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(
                      labelText: 'Tytuł książki', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: authorCtrl,
                  decoration: const InputDecoration(
                      labelText: 'Autor', border: OutlineInputBorder()),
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
                      selected: selectedType == UserBookType.both,
                      selectedColor: const Color(0xFFFCE8EC),
                      onSelected: (_) => setSheetState(
                          () => selectedType = UserBookType.both),
                    ),
                    ChoiceChip(
                      label: const Text('Tylko sprzedaż'),
                      selected: selectedType == UserBookType.forSale,
                      selectedColor: const Color(0xFFFCE8EC),
                      onSelected: (_) => setSheetState(
                          () => selectedType = UserBookType.forSale),
                    ),
                    ChoiceChip(
                      label: const Text('Tylko wymiana'),
                      selected: selectedType == UserBookType.forExchange,
                      selectedColor: const Color(0xFFFCE8EC),
                      onSelected: (_) => setSheetState(
                          () => selectedType = UserBookType.forExchange),
                    ),
                    ChoiceChip(
                      label: const Text('Aukcja'),
                      selected: selectedType == UserBookType.auction,
                      selectedColor: const Color(0xFFFCE8EC),
                      onSelected: (_) => setSheetState(
                          () => selectedType = UserBookType.auction),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // Cena / Aukcja
                if (selectedType != UserBookType.forExchange) ...[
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
                                      selectedType == UserBookType.auction
                                          ? 'Cena wywoławcza (PLN) *'
                                          : 'Nowa cena (PLN)',
                                  suffixText: 'zł',
                                  border: const OutlineInputBorder(),
                                  prefixIcon: Icon(
                                    selectedType == UserBookType.auction
                                        ? Icons.gavel_rounded
                                        : Icons.payments_outlined,
                                  ),
                                ),
                                validator: (val) {
                                  if (selectedType == UserBookType.auction) {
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
                                  if (selectedType != UserBookType.auction &&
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
                            if (selectedType != UserBookType.auction) ...[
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
                        if (selectedType == UserBookType.auction) ...[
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
                                        value: 1, child: Text('24 godziny')),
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
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: buyNowPriceCtrl,
                            keyboardType:
                                const TextInputType.numberWithOptions(
                                    decimal: true),
                            decoration: const InputDecoration(
                              labelText: 'Cena „Kup teraz” (opcjonalnie)',
                              border: OutlineInputBorder(),
                              prefixIcon: Icon(Icons.flash_on_outlined),
                              suffixText: 'zł',
                            ),
                            validator: (val) {
                              if (selectedType == UserBookType.auction &&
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
                              border: OutlineInputBorder(),
                              prefixIcon: Icon(Icons.auto_awesome_outlined),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  Builder(builder: (_) {
                    final newP = double.tryParse(priceCtrl.text.trim());
                    final oldP = double.tryParse(originalPriceCtrl.text.trim());
                    if (newP != null &&
                        oldP != null &&
                        oldP > newP &&
                        newP > 0) {
                      final pct =
                          (((oldP - newP) / oldP) * 100).round().clamp(1, 99);
                      return Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Row(
                          children: [
                            const Text(
                              'Podgląd: ',
                              style:
                                  TextStyle(fontSize: 12, color: Colors.grey),
                            ),
                            Text(
                              '${oldP.toStringAsFixed(0)} zł',
                              style: const TextStyle(
                                fontSize: 12,
                                color: Colors.grey,
                                decoration: TextDecoration.lineThrough,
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
                    children: ['10', '15', '20', '25', '30', '50'].map((p) {
                      return ActionChip(
                        label: Text('$p zł'),
                        onPressed: () {
                          priceCtrl.text = p;
                          final newVal = double.tryParse(p);
                          if (!discountClearedManually &&
                              initialPrice != null &&
                              newVal != null &&
                              newVal < initialPrice &&
                              originalPriceCtrl.text.trim().isEmpty) {
                            final baseOrig = (initialOriginalPrice != null &&
                                    initialOriginalPrice > initialPrice)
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
                  const SizedBox(height: 14),
                ],

                // Stan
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
                      selectedColor: const Color(0xFFFCE8EC),
                      onSelected: (_) =>
                          setSheetState(() => selectedCondition = cond),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 14),

                // Wystawione na giełdzie switch
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Wystawione na publicznej giełdzie'),
                  subtitle: const Text(
                      'Widoczne dla innych czytelników w Twoim mieście',
                      style: TextStyle(fontSize: 11)),
                  value: isListed,
                  activeColor: const Color(0xFFE4002B),
                  onChanged: (val) => setSheetState(() => isListed = val),
                ),
                const SizedBox(height: 8),

                // Cover URL
                CoverImageInput(
                  controller: coverCtrl,
                  labelText: 'Link do okładki (URL, opcjonalnie)',
                  prefixIcon: Icons.image_outlined,
                ),
                const SizedBox(height: 18),

                // Buttons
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
                          backgroundColor: const Color(0xFFE4002B)),
                      onPressed: () {
                        if (selectedType == UserBookType.auction &&
                            !(formKey.currentState?.validate() ?? false)) {
                          return;
                        }
                        final modResult = ContentFilterService.checkFields(
                          [titleCtrl.text, authorCtrl.text, rarityNoteCtrl.text],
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
                        final buyNowVal = selectedType == UserBookType.auction &&
                                buyNowPriceCtrl.text.trim().isNotEmpty
                            ? double.tryParse(buyNowPriceCtrl.text
                                .trim()
                                .replaceAll(',', '.'))
                            : null;
                        final rarityNote = rarityNoteCtrl.text.trim();
                        final double? finalOriginalPrice =
                            (selectedType == UserBookType.forExchange ||
                                    selectedType == UserBookType.auction ||
                                    origVal == null ||
                                    priceVal == null ||
                                    origVal <= priceVal)
                                ? null
                                : origVal;
                        final updatedBook = ub.book.copyWith(
                          title: titleCtrl.text.trim().isNotEmpty
                              ? titleCtrl.text.trim()
                              : ub.book.title,
                          author: authorCtrl.text.trim().isNotEmpty
                              ? authorCtrl.text.trim()
                              : ub.book.author,
                          condition: selectedCondition,
                          coverUrl: coverCtrl.text.trim().isNotEmpty
                              ? coverCtrl.text.trim()
                              : ub.book.coverUrl,
                        );

                        final updatedUserBook = ub.copyWith(
                          book: updatedBook,
                          type: selectedType,
                          price: selectedType == UserBookType.forExchange
                              ? null
                              : priceVal,
                          clearPrice: selectedType == UserBookType.forExchange,
                          originalPrice: finalOriginalPrice,
                          clearOriginalPrice: finalOriginalPrice == null,
                          isListed: isListed,
                          minBidIncrement: selectedType == UserBookType.auction
                              ? minBidIncrement
                              : 5.0,
                          buyNowPrice: buyNowVal,
                          clearBuyNowPrice:
                              selectedType != UserBookType.auction ||
                                  buyNowVal == null,
                          auctionDurationDays:
                              selectedType == UserBookType.auction
                                  ? auctionDurationDays
                                  : 7,
                          rarityNote: selectedType == UserBookType.auction &&
                                  rarityNote.isNotEmpty
                              ? rarityNote
                              : null,
                        );

                        provider.updateUserBook(updatedUserBook);
                        Navigator.pop(mCtx);
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                              content: Text('Zapisano zmiany w książce!')),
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
        ),
      ),
    );
  }

  Widget _buildUserBookCard(
      BuildContext context, CzytellaProvider provider, UserBook ub,
      {bool isGrid = false}) {
    final theme = Theme.of(context);

    return Card(
      elevation: 1.5,
      margin: isGrid
          ? EdgeInsets.zero
          : const EdgeInsets.symmetric(vertical: 6),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.zero,
        side: BorderSide(
          color: ub.isListed ? Colors.green.shade400 : Colors.grey.shade200,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.zero,
        onTap: provider.isAuthenticated
            ? () => _openEditUserBookModal(context, provider, ub)
            : () => AuthDialog.show(context),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Cover
              BookCoverWidget(
                book: ub.book,
                width: 68,
                height: 100,
                borderRadius: BorderRadius.zero,
              ),
              const SizedBox(width: 14),

              // Info
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: ub.type == UserBookType.forExchange
                                ? Colors.indigo.shade50
                                : ub.type == UserBookType.auction
                                    ? Colors.amber.shade50
                                    : Colors.teal.shade50,
                            borderRadius: BorderRadius.zero,
                          ),
                          child: Text(
                            ub.type.label,
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: ub.type == UserBookType.forExchange
                                  ? Colors.indigo.shade800
                                  : ub.type == UserBookType.auction
                                      ? Colors.amber.shade900
                                      : Colors.teal.shade900,
                            ),
                          ),
                        ),
                        if (ub.price != null && ub.type != UserBookType.forExchange)
                          if (ub.hasDiscount)
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '${ub.originalPrice!.toStringAsFixed(0)} zł',
                                  style: const TextStyle(
                                    fontSize: 10,
                                    color: Colors.grey,
                                    decoration: TextDecoration.lineThrough,
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 4, vertical: 1),
                                  color: Colors.green.shade700,
                                  child: Text(
                                    '-${ub.discountPercent}%',
                                    style: const TextStyle(
                                      fontSize: 9,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  '${ub.price!.toStringAsFixed(0)} zł',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.green.shade700,
                                  ),
                                ),
                              ],
                            )
                          else
                            Text(
                              '${ub.price!.toStringAsFixed(0)} zł',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFFE4002B),
                              ),
                            ),
                        // Listed badge
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: ub.isListed
                                ? Colors.green.shade50
                                : Colors.grey.shade100,
                            borderRadius: BorderRadius.zero,
                            border: Border.all(
                              color: ub.isListed
                                  ? Colors.green.shade300
                                  : Colors.grey.shade300,
                            ),
                          ),
                          child: Text(
                            ub.isListed ? '🟢 W ogłoszeniach' : '⚪ Tylko na półce',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              color: ub.isListed
                                  ? Colors.green.shade800
                                  : Colors.grey.shade600,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      ub.book.title,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      ub.book.author,
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey.shade700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Stan: ${ub.book.condition.label}',
                      style:
                          TextStyle(fontSize: 11, color: Colors.grey.shade600),
                    ),
                    const SizedBox(height: 8),

                    // Actions row — widoczne tylko dla zalogowanego właściciela
                    if (provider.isAuthenticated)
                      Builder(builder: (context) {
                        final matchingListing = ub.isListed
                            ? provider.allListings.cast<Listing?>().firstWhere(
                                  (l) =>
                                      l != null &&
                                      l.sellerId == provider.currentUser?.id &&
                                      (l.book.id == ub.book.id ||
                                          l.book.title.trim().toLowerCase() ==
                                              ub.book.title
                                                  .trim()
                                                  .toLowerCase()),
                                  orElse: () => null,
                                )
                            : null;
                        return Row(
                          children: [
                            if (matchingListing != null) ...[
                              Icon(
                                Icons.visibility_outlined,
                                size: 15,
                                color: Colors.grey.shade500,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                '${matchingListing.viewsCount}',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.grey.shade500,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Icon(
                                matchingListing.favoritesCount > 0
                                    ? Icons.favorite
                                    : Icons.favorite_border,
                                size: 15,
                                color: matchingListing.favoritesCount > 0
                                    ? Colors.redAccent
                                    : Colors.grey.shade500,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                '${matchingListing.favoritesCount}',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: matchingListing.favoritesCount > 0
                                      ? Colors.redAccent
                                      : Colors.grey.shade500,
                                ),
                              ),
                            ],
                            const Spacer(),
                            if (!ub.isListed)
                            FilledButton.tonal(
                              style: FilledButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 10, vertical: 6),
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              onPressed: () {
                                provider.publishUserBookAsListing(
                                  ub,
                                  price: ub.price,
                                  type: ub.type == UserBookType.forExchange
                                      ? ListingType.exchange
                                      : ub.type == UserBookType.forSale
                                          ? ListingType.sale
                                          : ub.type == UserBookType.auction
                                              ? ListingType.auction
                                              : ListingType.both,
                                );
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text(
                                        'Opublikowano ogłoszenie w Czytelli!'),
                                  ),
                                );
                              },
                              child: const Text('Wystaw ogłoszenie',
                                  style: TextStyle(fontSize: 11)),
                            ),
                          IconButton(
                            icon: const Icon(Icons.edit_outlined, size: 18),
                            tooltip: 'Edytuj książkę i cenę',
                            onPressed: () =>
                                _openEditUserBookModal(context, provider, ub),
                          ),
                          IconButton(
                            icon: const Icon(Icons.delete_outline,
                                size: 18, color: Colors.red),
                            tooltip: 'Usuń z półki',
                            onPressed: () async {
                              final del = await showDialog<bool>(
                                context: context,
                                builder: (dCtx) => AlertDialog(
                                  title: const Text('Usuń książkę z półki?'),
                                  content: Text(
                                    'Czy na pewno chcesz usunąć "${ub.book.title}" ze swojej półki? Jeśli książka była wystawiona jako ogłoszenie, zostanie także zdjęta z giełdy.',
                                  ),
                                  actions: [
                                    TextButton(
                                      onPressed: () =>
                                          Navigator.pop(dCtx, false),
                                      child: const Text('Anuluj'),
                                    ),
                                    FilledButton(
                                      style: FilledButton.styleFrom(
                                          backgroundColor: Colors.red),
                                      onPressed: () =>
                                          Navigator.pop(dCtx, true),
                                      child: const Text('Usuń'),
                                    ),
                                  ],
                                ),
                              );
                              if (del == true) {
                                provider.removeUserBook(ub.id);
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                          'Usunięto "${ub.book.title}" z półki.'),
                                    ),
                                  );
                                }
                              }
                            },
                          ),
                        ],
                      );
                      }),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }


  // TAB 2: Książki których szukam (Lista życzeń)
  Widget _buildWishlistTab(BuildContext context, CzytellaProvider provider) {
    // Niezalogowany użytkownik widzi ekran zachęcający do logowania
    if (!provider.isAuthenticated) {
      return _buildLoginRequiredScreen(
        context,
        icon: Icons.favorite_outline,
        title: 'Zaloguj się, aby zobaczyć listę życzeń',
        subtitle:
            'Lista życzeń jest powiązana z Twoim kontem. Zaloguj się, aby śledzić szukane tytuły i otrzymywać powiadomienia od Radaru Czytelli.',
      );
    }

    final wishes = provider.wishlist;
    final favorites = provider.favoritedListings;

    if (wishes.isEmpty && favorites.isEmpty) {
      return Column(
        children: [
          _buildAccountStatusBanner(context, provider),
          Expanded(
            child: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.red.shade50,
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.favorite_outline,
                    size: 48, color: Colors.redAccent),
              ),
              const SizedBox(height: 18),
              const Text(
                'Twoja lista życzeń jest pusta',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                'Dodaj książki, na które polujesz. System Czytella automatycznie powiadomi Cię, gdy ktoś w okolicy wystawi ten tytuł!',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
              ),
              const SizedBox(height: 20),
              FilledButton.icon(
                icon: const Icon(Icons.add),
                label: const Text('Dodaj tytuł do listy życzeń'),
                onPressed: () =>
                    _openAddBookDialog(context, isWishlist: true),
              ),
            ],
          ),
        ),
      ),
    ),
  ],
);
  }

  return ListView(
      padding: const EdgeInsets.symmetric(vertical: 12),
      children: [
        _buildAccountStatusBanner(context, provider),
        // Wishlist Radar Header
        Container(
          margin: const EdgeInsets.fromLTRB(16, 4, 16, 12),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.purple.shade50,
            borderRadius: BorderRadius.zero,
            border: Border.all(color: Colors.purple.shade100),
          ),
          child: Row(
            children: [
              const Icon(Icons.radar, color: Colors.purple, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Radar Czytelli automatycznie sprawdza ogłoszenia w Twoim mieście i informuje o pasujących ofertach.',
                  style: TextStyle(fontSize: 12, color: Colors.purple.shade900),
                ),
              ),
              TextButton(
                onPressed: () =>
                    _openAddBookDialog(context, isWishlist: true),
                child: const Text('+ Dodaj'),
              ),
            ],
          ),
        ),

        // Obserwowane ogłoszenia (polubione serduszkiem)
        if (favorites.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Row(
              children: [
                const Icon(Icons.favorite, color: Colors.redAccent, size: 18),
                const SizedBox(width: 8),
                Text(
                  'Obserwowane ogłoszenia (${favorites.length})',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: LayoutBuilder(
              builder: (context, constraints) {
                if (constraints.maxWidth > 650) {
                  return GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate:
                        const SliverGridDelegateWithMaxCrossAxisExtent(
                      maxCrossAxisExtent: 460,
                      mainAxisExtent: 116,
                      crossAxisSpacing: 12,
                      mainAxisSpacing: 10,
                    ),
                    itemCount: favorites.length,
                    itemBuilder: (context, i) => _buildFavoritedListingCard(
                        context, provider, favorites[i],
                        isGrid: true),
                  );
                }
                return Column(
                  children: favorites
                      .map((item) =>
                          _buildFavoritedListingCard(context, provider, item))
                      .toList(),
                );
              },
            ),
          ),
          if (wishes.isNotEmpty) const SizedBox(height: 16),
        ],

        // List of Wishlist items (grid on desktop, list on mobile)
        if (wishes.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: LayoutBuilder(
              builder: (context, constraints) {
                if (constraints.maxWidth > 650) {
                  return GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate:
                        const SliverGridDelegateWithMaxCrossAxisExtent(
                      maxCrossAxisExtent: 520,
                      mainAxisExtent: 220,
                      crossAxisSpacing: 12,
                      mainAxisSpacing: 12,
                    ),
                    itemCount: wishes.length,
                    itemBuilder: (context, i) => _buildWishlistCard(
                        context, provider, wishes[i], isGrid: true),
                  );
                } else {
                  return Column(
                    children: wishes
                        .map((wish) =>
                            _buildWishlistCard(context, provider, wish))
                        .toList(),
                  );
                }
              },
            ),
          ),
        const SizedBox(height: 80),
      ],
    );
  }

  Widget _buildFavoritedListingCard(
      BuildContext context, CzytellaProvider provider, Listing listing,
      {bool isGrid = false}) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final priceText = listing.price != null
        ? '${listing.price!.toStringAsFixed(0)} zł'
        : listing.type.shortBadge;

    return Card(
      elevation: 1,
      margin: isGrid ? EdgeInsets.zero : const EdgeInsets.symmetric(vertical: 6),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.zero,
        side: BorderSide(
          color: isDark ? const Color(0xFF27272B) : Colors.grey.shade200,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.zero,
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => ListingDetailScreen(listing: listing),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              BookCoverWidget(
                book: listing.book,
                width: 58,
                height: 86,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Row(
                      children: [
                        if (listing.hasDiscount) ...[
                          Text(
                            '${listing.originalPrice!.toStringAsFixed(0)} zł',
                            style: const TextStyle(
                              fontSize: 11,
                              color: Colors.grey,
                              decoration: TextDecoration.lineThrough,
                            ),
                          ),
                          const SizedBox(width: 5),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 5, vertical: 1),
                            color: Colors.green.shade700,
                            child: Text(
                              '-${listing.discountPercent}%',
                              style: const TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                              ),
                            ),
                          ),
                          const SizedBox(width: 5),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(
                              color: Colors.green.shade50,
                              borderRadius: BorderRadius.zero,
                            ),
                            child: Text(
                              '${listing.price!.toStringAsFixed(0)} zł',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: Colors.green.shade800,
                              ),
                            ),
                          ),
                        ] else
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(
                              color: Colors.green.shade50,
                              borderRadius: BorderRadius.zero,
                            ),
                            child: Text(
                              priceText,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: Colors.green.shade900,
                              ),
                            ),
                          ),
                        const Spacer(),
                        IconButton(
                          icon: const Icon(Icons.favorite,
                              color: Colors.redAccent, size: 19),
                          tooltip: 'Usuń z obserwowanych',
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(),
                          onPressed: () =>
                              provider.toggleListingFavorite(listing.id),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      listing.book.title,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      listing.book.author,
                      style: TextStyle(
                        fontSize: 12,
                        color: isDark
                            ? Colors.grey.shade400
                            : Colors.grey.shade700,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${listing.sellerName} • ${listing.city}',
                      style: TextStyle(
                        fontSize: 11,
                        color: isDark
                            ? Colors.grey.shade500
                            : Colors.grey.shade600,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildWishlistCard(
      BuildContext context, CzytellaProvider provider, WishlistBook wish,
      {bool isGrid = false}) {
    final theme = Theme.of(context);
    final matches = provider.getMatchesForWishlist(wish);

    return Card(
      elevation: 1,
      margin: isGrid
          ? EdgeInsets.zero
          : const EdgeInsets.symmetric(vertical: 6),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.zero,
        side: BorderSide(
          color: matches.isNotEmpty
              ? Colors.green.shade400
              : Colors.grey.shade200,
          width: matches.isNotEmpty ? 1.5 : 1,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Cover
                Container(
                  width: 60,
                  height: 90,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.zero,
                    color: Colors.grey.shade200,
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: wish.coverUrl != null && wish.coverUrl!.isNotEmpty
                      ? Image.network(
                          wish.coverUrl!,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) =>
                              const Icon(Icons.bookmark),
                        )
                      : const Icon(Icons.bookmark),
                ),
                const SizedBox(width: 14),

                // Info
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          _buildPriorityBadge(wish.priority),
                          const Spacer(),
                          if (provider.isAuthenticated)
                            IconButton(
                              icon: const Icon(Icons.delete_outline,
                                  size: 18, color: Colors.grey),
                              tooltip: 'Usuń z listy życzeń',
                              onPressed: () => provider.removeWishlistBook(wish.id),
                            ),
                        ],
                      ),
                      Text(
                        wish.title,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        wish.author,
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey.shade700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      if (wish.maxBudget != null)
                        Text(
                          'Maksymalny budżet: do ${wish.maxBudget!.toStringAsFixed(0)} zł',
                          style: TextStyle(
                            fontSize: 11,
                            color: Colors.grey.shade800,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      if (wish.notes != null && wish.notes!.isNotEmpty)
                        Text(
                          'Notatka: "${wish.notes}"',
                          style: TextStyle(
                            fontSize: 11,
                            fontStyle: FontStyle.italic,
                            color: Colors.grey.shade600,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),

            // MATCH RADAR ALERT: If a community offer exists for this book!
            if (matches.isNotEmpty) ...[
              const Divider(height: 18),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.green.shade50,
                  borderRadius: BorderRadius.zero,
                  border: Border.all(color: Colors.green.shade200),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.check_circle,
                        color: Colors.green, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Znaleziono ${matches.length} pasującą ofertę!',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                              color: Colors.green.shade900,
                            ),
                          ),
                          Text(
                            'Użytkownik ${matches.first.sellerName} (${DistanceService.formatDistance(provider.getDistanceFromUser(matches.first))})',
                            style: TextStyle(
                              fontSize: 11,
                              color: Colors.green.shade800,
                            ),
                          ),
                        ],
                      ),
                    ),
                    FilledButton.tonal(
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 6),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (ctx) =>
                                ListingDetailScreen(listing: matches.first),
                          ),
                        );
                      },
                      child: const Text('Zobacz',
                          style: TextStyle(fontSize: 11)),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildPriorityBadge(WishlistPriority priority) {
    Color color;
    switch (priority) {
      case WishlistPriority.high:
        color = Colors.red.shade700;
        break;
      case WishlistPriority.medium:
        color = Colors.orange.shade800;
        break;
      case WishlistPriority.low:
        color = Colors.blueGrey;
        break;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.zero,
      ),
      child: Text(
        'Priorytet: ${priority.label}',
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.bold,
          color: color,
        ),
      ),
    );
  }
}
