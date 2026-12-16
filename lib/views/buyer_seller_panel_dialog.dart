import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../models/book.dart';
import '../models/listing.dart';
import '../models/order.dart';
import '../providers/czytella_provider.dart';
import '../services/api_service.dart';
import '../services/content_filter_service.dart';
import '../services/url_launcher_service.dart';
import '../widgets/stripe_payment_dialog.dart';
import '../widgets/book_cover_widget.dart';
import '../widgets/user_avatar.dart';
import 'auth_dialog.dart';
import 'create_listing_dialog.dart';
import 'listing_detail_screen.dart';

class BuyerSellerPanelDialog extends StatefulWidget {
  final int initialRole; // 0 = Kupujący, 1 = Sprzedawca
  final int initialSubTab;

  const BuyerSellerPanelDialog({
    super.key,
    this.initialRole = 0,
    this.initialSubTab = 0,
  });

  static Future<void> show(
    BuildContext context, {
    int initialRole = 0,
    int initialSubTab = 0,
  }) {
    return showDialog<void>(
      context: context,
      builder: (ctx) => BuyerSellerPanelDialog(
        initialRole: initialRole,
        initialSubTab: initialSubTab,
      ),
    );
  }

  @override
  State<BuyerSellerPanelDialog> createState() => _BuyerSellerPanelDialogState();
}

class _BuyerSellerPanelDialogState extends State<BuyerSellerPanelDialog> {
  late int _roleIndex; // 0 = Kupujący, 1 = Sprzedawca
  late int _buyerTab; // 0 = Historia zakupów, 1 = Obserwowane, 2 = Sprzedawcy, 3 = Oglądane, 4 = Moje Aukcje
  late int _sellerTab; // 0 = Zamówienia, 1 = Ogłoszenia, 2 = Zwroty, 3 = Rozliczenia, 4 = Moje aukcje
  String _settlementFilter = 'all'; // 'all' | 'payments' | 'fees'
  String? _busyOrderId;
  Map<String, dynamic>? _stripeConnectStatus;
  bool _loadingStripeStatus = false;

  @override
  void initState() {
    super.initState();
    _roleIndex = widget.initialRole.clamp(0, 1);
    _buyerTab = _roleIndex == 0 ? widget.initialSubTab.clamp(0, 4) : 0;
    _sellerTab = _roleIndex == 1 ? widget.initialSubTab.clamp(0, 4) : 0;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final provider = context.read<CzytellaProvider>();
      if (provider.isAuthenticated) {
        provider.loadOrders();
        _refreshStripeStatus(provider);
      }
    });
  }

  Future<void> _refreshStripeStatus(CzytellaProvider provider) async {
    final user = provider.currentUser;
    if (user == null) return;
    setState(() => _loadingStripeStatus = true);
    final status = await ApiService.fetchStripeConnectStatus(
      userId: user.id,
      email: user.email,
    );
    if (!mounted) return;
    setState(() {
      _stripeConnectStatus = status;
      _loadingStripeStatus = false;
    });
  }

  Future<void> _startStripeOnboarding(CzytellaProvider provider) async {
    final user = provider.currentUser;
    if (user == null) return;
    setState(() => _loadingStripeStatus = true);
    final res = await ApiService.createStripeConnectOnboarding(
      userId: user.id,
      email: user.email,
    );
    if (!mounted) return;
    setState(() => _loadingStripeStatus = false);
    if (res['success'] == true && res['url'] != null) {
      await UrlLauncherService.openUrl(res['url'] as String);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Otwarto formularz Stripe Connect. Po zakończeniu kliknij „Odśwież status”.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res['error']?.toString() ?? 'Stripe Connect nie jest jeszcze skonfigurowany.'),
          backgroundColor: Colors.orange.shade800,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _runBusyOrderAction(
    String orderId,
    Future<Map<String, dynamic>> Function() fn,
    String successMsg,
  ) async {
    setState(() => _busyOrderId = orderId);
    final res = await fn();
    if (!mounted) return;
    setState(() => _busyOrderId = null);

    if (res['success'] == true) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(successMsg),
          backgroundColor: const Color(0xFFE4002B),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res['error']?.toString() ?? 'Wystąpił błąd.'),
          backgroundColor: Colors.red.shade700,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  void _copyTracking(String tracking) {
    Clipboard.setData(ClipboardData(text: tracking));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Skopiowano numer przesyłki: $tracking'),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  String _formatDate(DateTime dt) {
    final l = dt.toLocal();
    final d = l.day.toString().padLeft(2, '0');
    final m = l.month.toString().padLeft(2, '0');
    final h = l.hour.toString().padLeft(2, '0');
    final min = l.minute.toString().padLeft(2, '0');
    return '$d.$m.${l.year} $h:$min';
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<CzytellaProvider>();
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 20),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.zero),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 780,
          maxHeight: MediaQuery.of(context).size.height * 0.9,
        ),
        child: Column(
          children: [
            _buildHeader(context, provider, isDark),
            if (!provider.isAuthenticated)
              Expanded(child: _buildUnauthenticated(context))
            else if (_roleIndex == 0)
              Expanded(
                child: _buildResponsiveVerticalTabLayout(
                  items: _buyerTabItems(provider),
                  selectedIndex: _buyerTab,
                  onSelect: (i) => setState(() => _buyerTab = i),
                  body: _buildBuyerTabBody(context, provider, theme, isDark),
                  theme: theme,
                  isDark: isDark,
                ),
              )
            else
              Expanded(
                child: _buildResponsiveVerticalTabLayout(
                  items: _sellerTabItems(provider),
                  selectedIndex: _sellerTab,
                  onSelect: (i) => setState(() => _sellerTab = i),
                  body: _buildSellerTabBody(context, provider, theme, isDark),
                  theme: theme,
                  isDark: isDark,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(
    BuildContext context,
    CzytellaProvider provider,
    bool isDark,
  ) {
    final pendingSeller = provider.pendingSellerActionsCount;
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 14, 12, 14),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF141416) : const Color(0xFF0A0A0B),
        borderRadius: BorderRadius.zero,
      ),
      child: Column(
        children: [
          Row(
            children: [
              const Icon(Icons.storefront_rounded,
                  color: Color(0xFFE4002B), size: 24),
              const SizedBox(width: 10),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Centrum Transakcji Czytella',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 16.5,
                      ),
                    ),
                    Text(
                      'Panel Kupującego i Panel Sprzedawcy',
                      style: TextStyle(color: Colors.white70, fontSize: 11.5),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Odśwież',
                icon: const Icon(Icons.refresh_rounded, color: Colors.white),
                onPressed: provider.isAuthenticated
                    ? () => provider.loadOrders()
                    : null,
              ),
              IconButton(
                icon: const Icon(Icons.close, color: Colors.white),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
          const SizedBox(height: 10),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: _rolePill(
                    label: 'Panel Kupującego (${provider.orders.length})',
                    icon: Icons.shopping_bag_outlined,
                    selected: _roleIndex == 0,
                    onTap: () => setState(() => _roleIndex = 0),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _rolePill(
                    label: 'Panel Sprzedawcy (${provider.sellerOrders.length})',
                    icon: Icons.sell_outlined,
                    selected: _roleIndex == 1,
                    badgeCount: pendingSeller,
                    onTap: () => setState(() => _roleIndex = 1),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _rolePill({
    required String label,
    required IconData icon,
    required bool selected,
    int badgeCount = 0,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.zero,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 8),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFFE4002B) : Colors.white12,
          borderRadius: BorderRadius.zero,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 16,
              color: Colors.white,
            ),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                label,
                textAlign: TextAlign.center,
                softWrap: true,
                maxLines: 2,
                style: const TextStyle(
                  fontSize: 12,
                  height: 1.2,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
            ),
            if (badgeCount > 0) ...[
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(
                  color: Colors.red.shade600,
                  borderRadius: BorderRadius.zero,
                ),
                child: Text(
                  '$badgeCount',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  List<({String label, IconData icon, int? count})> _buyerTabItems(
    CzytellaProvider provider,
  ) {
    return [
      (
        label: 'Historia zakupów',
        icon: Icons.shopping_bag_outlined,
        count: provider.orders.length,
      ),
      (
        label: 'Obserwowane',
        icon: Icons.favorite_border_rounded,
        count: provider.favoritedListings.length,
      ),
      (
        label: 'Sprzedawcy',
        icon: Icons.person_outline_rounded,
        count: provider.followedSellers.length,
      ),
      (
        label: 'Oglądane',
        icon: Icons.history_rounded,
        count: provider.recentlyViewedListings.length,
      ),
      (
        label: 'Moje Aukcje',
        icon: Icons.gavel_rounded,
        count: provider.myParticipatingAuctions.length,
      ),
    ];
  }

  List<({String label, IconData icon, int? count})> _sellerTabItems(
    CzytellaProvider provider,
  ) {
    return [
      (
        label: 'Zamówienia i wysyłki',
        icon: Icons.local_shipping_outlined,
        count: provider.sellerOrders.length,
      ),
      (
        label: 'Moje ogłoszenia',
        icon: Icons.menu_book_outlined,
        count: provider.userListings.length,
      ),
      (
        label: 'Zwroty i problemy',
        icon: Icons.report_problem_outlined,
        count: provider.sellerDisputeOrders.length,
      ),
      (
        label: 'Rozliczenia',
        icon: Icons.account_balance_wallet_outlined,
        count: null,
      ),
      (
        label: 'Moje aukcje',
        icon: Icons.gavel_rounded,
        count: provider.mySellerAuctions.length,
      ),
    ];
  }

  Widget _buildBuyerTabBody(
    BuildContext context,
    CzytellaProvider provider,
    ThemeData theme,
    bool isDark,
  ) {
    return switch (_buyerTab) {
      0 => _buildBuyerOrdersTab(context, provider, theme, isDark),
      1 => _buildWatchedListingsTab(context, provider, theme, isDark),
      2 => _buildFollowedSellersTab(context, provider, theme, isDark),
      3 => _buildRecentlyViewedTab(context, provider, theme, isDark),
      _ => _buildMyAuctionsTab(context, provider, theme, isDark),
    };
  }

  Widget _buildResponsiveVerticalTabLayout({
    required List<({String label, IconData icon, int? count})> items,
    required int selectedIndex,
    required ValueChanged<int> onSelect,
    required Widget body,
    required ThemeData theme,
    required bool isDark,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 620;
        if (isWide) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                width: 225,
                child: _buildVerticalTabBar(
                  items: items,
                  selectedIndex: selectedIndex,
                  onSelect: onSelect,
                  theme: theme,
                  isDark: isDark,
                  isSidebar: true,
                ),
              ),
              Expanded(child: body),
            ],
          );
        }
        return Column(
          children: [
            _buildVerticalTabBar(
              items: items,
              selectedIndex: selectedIndex,
              onSelect: onSelect,
              theme: theme,
              isDark: isDark,
              isSidebar: false,
            ),
            Expanded(child: body),
          ],
        );
      },
    );
  }

  Widget _buildVerticalTabBar({
    required List<({String label, IconData icon, int? count})> items,
    required int selectedIndex,
    required ValueChanged<int> onSelect,
    required ThemeData theme,
    required bool isDark,
    required bool isSidebar,
  }) {
    final tilesColumn = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (int i = 0; i < items.length; i++) ...[
          if (i > 0) const SizedBox(height: 6),
          _subTabTile(
            label: items[i].label,
            icon: items[i].icon,
            count: items[i].count,
            selected: selectedIndex == i,
            isDark: isDark,
            onTap: () => onSelect(i),
          ),
        ],
      ],
    );

    return Container(
      width: isSidebar ? null : double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: isDark ? Colors.white.withOpacity(0.03) : Colors.grey.shade100,
        border: isSidebar
            ? Border(right: BorderSide(color: theme.dividerColor))
            : Border(bottom: BorderSide(color: theme.dividerColor)),
      ),
      child: isSidebar ? SingleChildScrollView(child: tilesColumn) : tilesColumn,
    );
  }

  Widget _subTabTile({
    required String label,
    required IconData icon,
    required int? count,
    required bool selected,
    required bool isDark,
    required VoidCallback onTap,
  }) {
    final activeColor =
        isDark ? const Color(0xFFE4002B) : const Color(0xFFE4002B);
    final textColor = selected
        ? activeColor
        : (isDark ? Colors.grey.shade300 : Colors.grey.shade800);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.zero,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8),
          decoration: BoxDecoration(
            color: selected
                ? const Color(0xFFE4002B).withOpacity(isDark ? 0.30 : 0.12)
                : (isDark ? Colors.white.withOpacity(0.04) : Colors.white),
            borderRadius: BorderRadius.zero,
            border: Border.all(
              color: selected
                  ? const Color(0xFFE4002B)
                  : (isDark ? Colors.grey.shade800 : Colors.grey.shade300),
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Row(
            children: [
              Icon(icon, size: 17, color: textColor),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                    color: textColor,
                  ),
                ),
              ),
              if (count != null) ...[
                const SizedBox(width: 6),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: selected
                        ? const Color(0xFFE4002B)
                        : (isDark
                            ? Colors.white.withOpacity(0.08)
                            : Colors.grey.shade200),
                    borderRadius: BorderRadius.zero,
                  ),
                  child: Text(
                    '$count',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.bold,
                      color: selected
                          ? Colors.white
                          : (isDark
                              ? Colors.grey.shade300
                              : Colors.grey.shade700),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildUnauthenticated(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.lock_outline, size: 52, color: Colors.grey),
            const SizedBox(height: 12),
            const Text(
              'Zaloguj się, aby zarządzać zakupami i sprzedażą',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              icon: const Icon(Icons.login),
              label: const Text('Zaloguj się'),
              onPressed: () => AuthDialog.show(context),
            ),
          ],
        ),
      ),
    );
  }

  // ── BUYER: PURCHASE HISTORY & ORDERS ────────────────────────────────────────

  Widget _buildBuyerOrdersTab(
    BuildContext context,
    CzytellaProvider provider,
    ThemeData theme,
    bool isDark,
  ) {
    final orders = provider.orders;
    if (orders.isEmpty) {
      return _emptyState(
        icon: Icons.shopping_bag_outlined,
        title: 'Brak zakupionych książek',
        subtitle:
            'Gdy kupisz książkę przyciskiem „Kup teraz”, tutaj zobaczysz status zamówienia, płatność, numer przesyłki oraz opcje zwrotu.',
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: orders.length,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (ctx, i) =>
          _buildBuyerOrderCard(context, provider, orders[i], isDark),
    );
  }

  Widget _buildBuyerOrderCard(
    BuildContext context,
    CzytellaProvider provider,
    MarketplaceOrder order,
    bool isDark,
  ) {
    final isBusy = _busyOrderId == order.id;
    final canAdvance = !order.isAwaitingPayment &&
        (order.status == 'paid' ||
            order.status == 'shipped' ||
            order.status == 'in_transit');
    final canConfirm = !order.isAwaitingPayment &&
        (order.status == 'delivered' || order.status == 'in_transit');

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? Colors.white.withOpacity(0.04) : Colors.white,
        borderRadius: BorderRadius.zero,
        border: Border.all(
          color: isDark ? Colors.grey.shade800 : Colors.grey.shade300,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Zamówienie ${order.id}',
                      style: const TextStyle(
                          fontWeight: FontWeight.w800, fontSize: 13),
                    ),
                    Text(
                      _formatDate(order.createdAt),
                      style:
                          TextStyle(fontSize: 11, color: Colors.grey.shade600),
                    ),
                  ],
                ),
              ),
              _statusBadge(order.statusLabel, _statusColor(order.status)),
            ],
          ),
          const SizedBox(height: 10),
          if (order.isAwaitingPayment)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: isDark
                    ? Colors.amber.withOpacity(0.14)
                    : Colors.amber.shade50,
                borderRadius: BorderRadius.zero,
                border: Border.all(color: Colors.amber.shade600),
              ),
              child: const Row(
                children: [
                  Icon(Icons.hourglass_top_rounded,
                      size: 16, color: Colors.amber),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Zamówienie nie zostało jeszcze opłacone. Dokończ płatność, aby rozpocząć realizację i śledzenie przesyłki.',
                      style:
                          TextStyle(fontSize: 11.5, fontWeight: FontWeight.w500),
                    ),
                  ),
                ],
              ),
            )
          else
            _buildOrderStepper(
              order.statusStepIndex,
              isCodPending: order.paymentStatus == 'cod_pending',
            ),
          const SizedBox(height: 12),
          ...order.items.map((item) => Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  children: [
                    BookCoverWidget(
                      book: Book(
                        id: item.listingId,
                        isbn: '',
                        title: item.title,
                        author: item.author,
                        coverUrl: item.coverUrl,
                      ),
                      width: 36,
                      height: 50,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.title,
                            style: const TextStyle(
                                fontWeight: FontWeight.bold, fontSize: 13),
                          ),
                          Text(
                            'Sprzedający: ${item.sellerName} (${item.sellerCity})',
                            style: TextStyle(
                                fontSize: 11.5, color: Colors.grey.shade600),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      '${item.price.toStringAsFixed(2)} zł',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              )),
          const Divider(height: 18),
          // Payment & Tracking info
          Wrap(
            spacing: 12,
            runSpacing: 8,
            children: [
              _infoPill(
                icon: Icons.payment_outlined,
                label:
                    'Płatność: ${order.paymentMethodLabel} (${order.paymentStatusLabel})',
                color: Colors.blue.shade700,
              ),
              _infoPill(
                icon: Icons.receipt_long_outlined,
                label:
                    'Razem: ${order.totalAmount.toStringAsFixed(2)} zł (w tym dostawa ${order.deliveryCost.toStringAsFixed(2)} zł)',
                color: const Color(0xFFE4002B),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: isDark
                  ? Colors.white.withOpacity(0.05)
                  : Colors.grey.shade100,
              borderRadius: BorderRadius.zero,
            ),
            child: Row(
              children: [
                const Icon(Icons.local_shipping_outlined, size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${order.deliveryProviderName} • ${order.paczkomatCode.isNotEmpty ? 'Paczkomat ${order.paczkomatCode}' : (order.deliveryAddress.isNotEmpty ? order.deliveryAddress : 'Odbiór osobisty')}',
                        style: const TextStyle(
                            fontSize: 12, fontWeight: FontWeight.w600),
                      ),
                      Text(
                        'Nr przesyłki: ${order.trackingNumber}',
                        style: TextStyle(
                            fontSize: 11.5, color: Colors.grey.shade600),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Kopiuj numer przesyłki',
                  icon: const Icon(Icons.copy_rounded, size: 17),
                  onPressed: () => _copyTracking(order.trackingNumber),
                ),
              ],
            ),
          ),
          if (order.issueStatus != null || order.returnStatus != null) ...[
            const SizedBox(height: 8),
            _buildDisputeBanner(order, isDark),
          ],
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (order.isAwaitingPayment)
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFE4002B),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 8),
                  ),
                  icon: const Icon(Icons.payment_rounded, size: 16),
                  label: const Text('Dokończ płatność',
                      style: TextStyle(fontSize: 12)),
                  onPressed: isBusy
                      ? null
                      : () async {
                          final messenger = ScaffoldMessenger.of(context);
                          setState(() => _busyOrderId = order.id);
                          final res =
                              await provider.resumeOrderPayment(order.id);
                          if (!mounted || !context.mounted) return;
                          setState(() => _busyOrderId = null);
                          final isEmbedded = res['embedded'] == true;
                          final clientSecret = res['clientSecret'] as String?;
                          final publishableKey =
                              res['publishableKey'] as String?;
                          final url = res['checkoutUrl'] as String?;
                          if (res['success'] == true &&
                              isEmbedded &&
                              clientSecret != null &&
                              clientSecret.isNotEmpty &&
                              publishableKey != null &&
                              publishableKey.isNotEmpty) {
                            final paid = await StripePaymentDialog.show(
                              context,
                              publishableKey: publishableKey,
                              clientSecret: clientSecret,
                              orderId: order.id,
                            );
                            if (paid && mounted) {
                              await provider.verifyStripeOrder(order.id);
                              messenger.showSnackBar(
                                const SnackBar(
                                  content: Text(
                                      'Płatność Stripe zakończona pomyślnie!'),
                                  backgroundColor: Color(0xFFE4002B),
                                  behavior: SnackBarBehavior.floating,
                                ),
                              );
                            }
                          } else if (res['success'] == true &&
                              url != null &&
                              url.isNotEmpty) {
                            await UrlLauncherService.openUrl(url);
                          } else {
                            messenger.showSnackBar(
                              SnackBar(
                                content: Text(res['error']?.toString() ??
                                    'Nie udało się otworzyć płatności Stripe.'),
                                backgroundColor: Colors.red.shade700,
                                behavior: SnackBarBehavior.floating,
                              ),
                            );
                          }
                        },
                ),
              if (canConfirm)
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFE4002B),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 8),
                  ),
                  icon: const Icon(Icons.check_circle_outline, size: 16),
                  label: const Text('Potwierdź odbiór',
                      style: TextStyle(fontSize: 12)),
                  onPressed: isBusy
                      ? null
                      : () => _runBusyOrderAction(
                            order.id,
                            () => provider.confirmOrderReceipt(order.id),
                            'Potwierdzono odbiór! Transakcja została rozliczona.',
                          ),
                ),
              if (canAdvance)
                OutlinedButton.icon(
                  icon: const Icon(Icons.fast_forward_rounded, size: 16),
                  label: const Text('Symuluj etap dostawy',
                      style: TextStyle(fontSize: 12)),
                  onPressed: isBusy
                      ? null
                      : () => _runBusyOrderAction(
                            order.id,
                            () => provider.advanceOrderDelivery(order.id),
                            'Zaktualizowano status przesyłki.',
                          ),
                ),
              if (order.deliveryProvider.startsWith('inpost_') &&
                  order.inpostShipmentId != null &&
                  order.inpostShipmentId!.isNotEmpty &&
                  !order.isAwaitingPayment &&
                  order.status != 'completed' &&
                  order.status != 'cancelled')
                OutlinedButton.icon(
                  icon: const Icon(Icons.sync_rounded, size: 16),
                  label: const Text('Odśwież InPost',
                      style: TextStyle(fontSize: 12)),
                  onPressed: isBusy
                      ? null
                      : () => _runBusyOrderAction(
                            order.id,
                            () => provider.syncInpostOrderStatus(order.id),
                            'Zsynchronizowano status przesyłki z InPost.',
                          ),
                ),
              if (order.issueStatus != 'open')
                OutlinedButton.icon(
                  icon: const Icon(Icons.report_problem_outlined, size: 16),
                  label: const Text('Zgłoś problem',
                      style: TextStyle(fontSize: 12)),
                  onPressed: isBusy
                      ? null
                      : () => _openReportIssueDialog(context, provider, order),
                ),
              if (order.returnStatus == null && !order.isAwaitingPayment)
                OutlinedButton.icon(
                  icon: const Icon(Icons.assignment_return_outlined, size: 16),
                  label: const Text('Zwrot / Reklamacja',
                      style: TextStyle(fontSize: 12)),
                  onPressed: isBusy
                      ? null
                      : () =>
                          _openRequestReturnDialog(context, provider, order),
                ),
            ],
          ),
        ],
      ),
    );
  }

  // ── BUYER: WATCHED PRODUCTS ─────────────────────────────────────────────────

  Widget _buildWatchedListingsTab(
    BuildContext context,
    CzytellaProvider provider,
    ThemeData theme,
    bool isDark,
  ) {
    final watched = provider.favoritedListings;
    if (watched.isEmpty) {
      return _emptyState(
        icon: Icons.favorite_border_rounded,
        title: 'Brak obserwowanych produktów',
        subtitle:
            'Kliknij ikonę serca przy dowolnym ogłoszeniu, aby dodać książkę do listy obserwowanych.',
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: watched.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (ctx, i) {
        final listing = watched[i];
        return Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: isDark ? Colors.white.withOpacity(0.04) : Colors.white,
            borderRadius: BorderRadius.zero,
            border: Border.all(
              color: isDark ? Colors.grey.shade800 : Colors.grey.shade300,
            ),
          ),
          child: Row(
            children: [
              BookCoverWidget(
                book: listing.book,
                width: 48,
                height: 68,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      listing.book.title,
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 14),
                    ),
                    Text(
                      '${listing.book.author} • ${listing.city}',
                      style:
                          TextStyle(fontSize: 12, color: Colors.grey.shade600),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      listing.price != null
                          ? '${listing.price!.toStringAsFixed(2)} zł (${listing.type.shortBadge})'
                          : listing.type.shortBadge,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        color: Color(0xFFE4002B),
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Usuń z obserwowanych',
                icon: const Icon(Icons.favorite, color: Colors.red),
                onPressed: () => provider.toggleListingFavorite(listing.id),
              ),
              FilledButton(
                onPressed: () {
                  Navigator.of(context).pop();
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => ListingDetailScreen(listing: listing),
                    ),
                  );
                },
                child: const Text('Zobacz'),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildFollowedSellersTab(
    BuildContext context,
    CzytellaProvider provider,
    ThemeData theme,
    bool isDark,
  ) {
    final sellers = provider.followedSellers;
    if (sellers.isEmpty) {
      return _emptyState(
        icon: Icons.person_add_alt_1_outlined,
        title: 'Brak obserwowanych sprzedawców',
        subtitle:
            'Wejdź na ofertę wybranego sprzedawcy i kliknij „Obserwuj”, aby otrzymywać powiadomienia o jego nowych książkach.',
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: sellers.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (ctx, i) {
        final seller = sellers[i];
        final sellerListings = provider.listingsBySeller(seller.sellerId);
        final listingAvatar = sellerListings
            .map((l) => l.sellerAvatarUrl)
            .firstWhere(
              (url) => url != null && url.trim().isNotEmpty,
              orElse: () => null,
            );
        final avatarUrl =
            (seller.sellerAvatarUrl != null &&
                    seller.sellerAvatarUrl!.trim().isNotEmpty)
                ? seller.sellerAvatarUrl
                : listingAvatar;
        return Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: isDark ? Colors.white.withOpacity(0.04) : Colors.white,
            borderRadius: BorderRadius.zero,
            border: Border.all(
              color: isDark ? Colors.grey.shade800 : Colors.grey.shade300,
            ),
          ),
          child: Row(
            children: [
              UserAvatar(
                avatarUrl: avatarUrl,
                name: seller.sellerName.isNotEmpty ? seller.sellerName : 'S',
                radius: 22,
                backgroundColor: isDark
                    ? const Color(0xFF1C3A35)
                    : Colors.teal.shade100,
                textColor: isDark
                    ? const Color(0xFF80CBC4)
                    : Colors.teal.shade800,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      seller.sellerName,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Aktywnych ofert: ${sellerListings.length}',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey.shade600,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Przestań obserwować',
                icon: const Icon(
                  Icons.notifications_off_outlined,
                  color: Color(0xFFE4002B),
                ),
                onPressed: () => provider.toggleFollowSeller(
                  sellerId: seller.sellerId,
                  sellerName: seller.sellerName,
                ),
              ),
              if (sellerListings.isNotEmpty)
                FilledButton(
                  onPressed: () {
                    Navigator.of(context).pop();
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) =>
                            ListingDetailScreen(listing: sellerListings.first),
                      ),
                    );
                  },
                  child: const Text('Oferta'),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildRecentlyViewedTab(
    BuildContext context,
    CzytellaProvider provider,
    ThemeData theme,
    bool isDark,
  ) {
    final recent = provider.recentlyViewedListings;
    if (recent.isEmpty) {
      return _emptyState(
        icon: Icons.history_rounded,
        title: 'Brak historii oglądania',
        subtitle:
            'Otwarte oferty pojawią się tutaj, abyś mógł szybko wrócić do wcześniejszych książek.',
      );
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
          child: Row(
            children: [
              Text(
                'Ostatnio przeglądane (${recent.length})',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: Colors.grey.shade600,
                ),
              ),
              const Spacer(),
              TextButton.icon(
                onPressed: provider.clearRecentlyViewed,
                icon: const Icon(Icons.delete_outline_rounded, size: 16),
                label: const Text('Wyczyść historię'),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: recent.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (ctx, i) {
              final listing = recent[i];
              return Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: isDark ? Colors.white.withOpacity(0.04) : Colors.white,
                  borderRadius: BorderRadius.zero,
                  border: Border.all(
                    color: isDark ? Colors.grey.shade800 : Colors.grey.shade300,
                  ),
                ),
                child: Row(
                  children: [
                    BookCoverWidget(
                      book: listing.book,
                      width: 48,
                      height: 68,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            listing.book.title,
                            style: const TextStyle(
                                fontWeight: FontWeight.bold, fontSize: 14),
                          ),
                          Text(
                            '${listing.book.author} • ${listing.city}',
                            style: TextStyle(
                                fontSize: 12, color: Colors.grey.shade600),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            listing.price != null
                                ? '${listing.price!.toStringAsFixed(2)} zł (${listing.type.shortBadge})'
                                : listing.type.shortBadge,
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              color: Color(0xFFE4002B),
                              fontSize: 12.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Usuń z historii',
                      icon: const Icon(Icons.close, size: 18),
                      onPressed: () =>
                          provider.removeFromRecentlyViewed(listing.id),
                    ),
                    FilledButton(
                      onPressed: () {
                        Navigator.of(context).pop();
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) =>
                                ListingDetailScreen(listing: listing),
                          ),
                        );
                      },
                      child: const Text('Wróć'),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  // ── SELLER PANEL ────────────────────────────────────────────────────────────

  Future<void> _confirmAndClearSellerSection(
    BuildContext context,
    CzytellaProvider provider, {
    required String scope,
    required String title,
    required String message,
  }) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Anuluj'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFE4002B),
            ),
            child: const Text('Wyczyść'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await provider.clearSellerSection(scope);
    if (!mounted) return;
    ScaffoldMessenger.of(this.context).showSnackBar(
      const SnackBar(
        content: Text('Sekcja została wyczyszczona.'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  String _formatAuctionRemaining(Listing listing) {
    if (listing.auctionStatus == 'sold') return 'Sprzedana';
    if (listing.isAuctionEnded) return 'Zakończona';
    final rem = listing.auctionTimeRemaining;
    if (rem == null) return 'Aktywna';
    if (rem.inDays >= 1) return 'Do końca: ${rem.inDays}d ${rem.inHours % 24}h';
    if (rem.inHours >= 1) return 'Do końca: ${rem.inHours}h ${rem.inMinutes % 60}m';
    return 'Do końca: ${rem.inMinutes.clamp(1, 59)} min';
  }

  Widget _buildMyAuctionsTab(
    BuildContext context,
    CzytellaProvider provider,
    ThemeData theme,
    bool isDark,
  ) {
    final auctions = provider.myParticipatingAuctions;
    final userId = provider.currentUser?.id;

    if (auctions.isEmpty) {
      return _emptyState(
        icon: Icons.gavel_rounded,
        title: 'Brak aktywnych aukcji',
        subtitle:
            'Złóż ofertę w dowolnej aukcji książkowej, aby śledzić tutaj jej przebieg, status licytacji oraz wygrane.',
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: auctions.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (ctx, i) {
        final listing = auctions[i];
        final isHighest = userId != null && listing.highestBidderId == userId;
        final isSold = listing.auctionStatus == 'sold';
        final isWon = listing.isAuctionEnded && isHighest && !isSold;
        final isOutbid = listing.isAuctionActive && !isHighest;

        final String statusLabel;
        final Color statusColor;
        if (isWon) {
          statusLabel = 'Wygrałeś aukcję!';
          statusColor = Colors.green.shade700;
        } else if (isSold) {
          statusLabel = isHighest ? 'Wygrana • Opłacona' : 'Zakończona (Kup Teraz)';
          statusColor = isHighest ? Colors.green.shade700 : Colors.grey.shade600;
        } else if (listing.isAuctionEnded) {
          statusLabel = 'Aukcja zakończona';
          statusColor = Colors.grey.shade600;
        } else if (isHighest) {
          statusLabel = 'Prowadzisz';
          statusColor = Colors.teal.shade700;
        } else {
          statusLabel = 'Przebito Cię';
          statusColor = Colors.orange.shade800;
        }

        return Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: isDark ? Colors.white.withOpacity(0.04) : Colors.white,
            borderRadius: BorderRadius.zero,
            border: Border.all(
              color: isWon
                  ? Colors.green.shade600
                  : (isOutbid
                      ? Colors.orange.shade400
                      : (isDark ? Colors.grey.shade800 : Colors.grey.shade300)),
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              BookCoverWidget(
                book: listing.book,
                width: 48,
                height: 68,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 7, vertical: 2),
                          color: statusColor.withOpacity(0.14),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.gavel_rounded,
                                  size: 12, color: statusColor),
                              const SizedBox(width: 4),
                              Text(
                                statusLabel,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  color: statusColor,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          _formatAuctionRemaining(listing),
                          style: TextStyle(
                            fontSize: 11,
                            color: Colors.grey.shade600,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      listing.book.title,
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 14),
                    ),
                    Text(
                      '${listing.book.author} • ${listing.city}',
                      style:
                          TextStyle(fontSize: 12, color: Colors.grey.shade600),
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 10,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          'Aktualna cena: ${listing.effectiveCurrentPrice.toStringAsFixed(2)} zł',
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            color: Color(0xFFE4002B),
                            fontSize: 12.5,
                          ),
                        ),
                        Text(
                          'Ofert: ${listing.bidsCount}',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: Colors.grey.shade600,
                          ),
                        ),
                        if (listing.buyNowPrice != null)
                          Text(
                            'Kup Teraz: ${listing.buyNowPrice!.toStringAsFixed(2)} zł',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: Colors.grey.shade600,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: isWon
                      ? Colors.green.shade700
                      : (isOutbid
                          ? const Color(0xFFE4002B)
                          : theme.colorScheme.primary),
                ),
                onPressed: () {
                  Navigator.of(context).pop();
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => ListingDetailScreen(listing: listing),
                    ),
                  );
                },
                child: Text(
                  isWon
                      ? 'Opłać'
                      : (isOutbid ? 'Podbij' : 'Zobacz'),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildSellerTabBody(
    BuildContext context,
    CzytellaProvider provider,
    ThemeData theme,
    bool isDark,
  ) {
    switch (_sellerTab) {
      case 0:
        return _buildSellerOrdersTab(context, provider, isDark);
      case 1:
        return _buildSellerListingsTab(context, provider, isDark);
      case 2:
        return _buildSellerReturnsTab(context, provider, isDark);
      case 3:
        return _buildSellerSettlementsTab(context, provider, isDark);
      case 4:
      default:
        return _buildSellerAuctionsTab(context, provider, isDark);
    }
  }

  Widget _buildSellerAuctionsTab(
    BuildContext context,
    CzytellaProvider provider,
    bool isDark,
  ) {
    final auctions = provider.mySellerAuctions;
    if (auctions.isEmpty) {
      return _emptyState(
        icon: Icons.gavel_rounded,
        title: 'Brak wystawionych aukcji',
        subtitle:
            'Wystaw książkę jako aukcję w „Dodaj ogłoszenie”, aby śledzić tutaj złożone oferty i czas do zakończenia.',
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: auctions.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (ctx, i) {
        final l = auctions[i];
        final isSold = l.auctionStatus == 'sold';
        final isEnded = l.isAuctionEnded;
        final statusText = isSold
            ? 'Sprzedana'
            : (isEnded ? 'Zakończona' : _formatAuctionRemaining(l));
        final statusColor = isSold
            ? Colors.green.shade700
            : (isEnded ? Colors.grey.shade600 : const Color(0xFFE4002B));

        return Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: isDark ? Colors.white.withOpacity(0.04) : Colors.white,
            borderRadius: BorderRadius.zero,
            border: Border.all(
              color: isDark ? Colors.grey.shade800 : Colors.grey.shade300,
            ),
          ),
          child: Row(
            children: [
              BookCoverWidget(
                book: l.book,
                width: 44,
                height: 64,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 7, vertical: 2),
                          color: statusColor.withOpacity(0.14),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.gavel_rounded,
                                  size: 12, color: statusColor),
                              const SizedBox(width: 4),
                              Text(
                                statusText,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  color: statusColor,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Ofert: ${l.bidsCount}',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: Colors.grey.shade600,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    Text(
                      l.book.title,
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 13.5),
                    ),
                    Text(
                      'Aktualna cena: ${l.effectiveCurrentPrice.toStringAsFixed(2)} zł'
                      '${l.highestBidderName != null ? ' • Prowadzi: ${l.highestBidderName}' : ''}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFFE4002B),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Otwórz aukcję',
                icon: const Icon(Icons.open_in_new_rounded),
                onPressed: () {
                  Navigator.of(context).pop();
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => ListingDetailScreen(listing: l),
                    ),
                  );
                },
              ),
              IconButton(
                tooltip: 'Usuń aukcję',
                icon: Icon(Icons.delete_outline, color: Colors.red.shade600),
                onPressed: () async {
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (dCtx) => AlertDialog(
                      title: const Text('Usunąć aukcję?'),
                      content: Text(
                        'Czy na pewno chcesz usunąć aukcję „${l.book.title}”?',
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(dCtx, false),
                          child: const Text('Anuluj'),
                        ),
                        FilledButton(
                          style: FilledButton.styleFrom(
                              backgroundColor: Colors.red.shade700),
                          onPressed: () => Navigator.pop(dCtx, true),
                          child: const Text('Usuń'),
                        ),
                      ],
                    ),
                  );
                  if (ok == true) {
                    final deleted = await provider.removeListing(l.id);
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          deleted
                              ? 'Usunięto aukcję „${l.book.title}”.'
                              : 'Nie udało się usunąć aukcji. Spróbuj ponownie.',
                        ),
                        backgroundColor: deleted ? null : Colors.red,
                      ),
                    );
                  }
                },
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildSellerOrdersTab(
    BuildContext context,
    CzytellaProvider provider,
    bool isDark,
  ) {
    final orders = provider.sellerOrders;
    if (orders.isEmpty) {
      return _emptyState(
        icon: Icons.inventory_2_outlined,
        title: 'Brak zamówień od kupujących',
        subtitle:
            'Gdy ktoś kupi Twoją książkę, otrzymasz powiadomienie i instrukcję wysyłki. Tutaj wygenerujesz etykietę i nadasz paczkę.',
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: orders.length + 1,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (ctx, i) {
        if (i == 0) {
          return Row(
            children: [
              Expanded(
                child: Text(
                  'Zamówienia (${orders.length})',
                  style: const TextStyle(
                      fontWeight: FontWeight.bold, fontSize: 13.5),
                ),
              ),
              TextButton.icon(
                onPressed: () => _confirmAndClearSellerSection(
                  context,
                  provider,
                  scope: 'orders',
                  title: 'Wyczyścić zamówienia i wysyłki?',
                  message:
                      'Obecna lista zamówień i wysyłek zostanie wyczyszczona. Nowe zamówienia pojawią się tutaj normalnie.',
                ),
                icon: const Icon(Icons.delete_sweep_outlined,
                    size: 16, color: Color(0xFFE4002B)),
                label: const Text(
                  'Wyczyść',
                  style: TextStyle(color: Color(0xFFE4002B), fontSize: 12.5),
                ),
              ),
            ],
          );
        }
        return _buildSellerOrderCard(context, provider, orders[i - 1], isDark);
      },
    );
  }

  Widget _buildSellerOrderCard(
    BuildContext context,
    CzytellaProvider provider,
    MarketplaceOrder order,
    bool isDark,
  ) {
    final isBusy = _busyOrderId == order.id;
    final destination = order.paczkomatCode.isNotEmpty
        ? 'Paczkomat ${order.paczkomatCode}${order.deliveryAddress.isNotEmpty ? ' (${order.deliveryAddress})' : ''}'
        : (order.deliveryAddress.isNotEmpty
            ? order.deliveryAddress
            : 'Odbiór osobisty');

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? Colors.white.withOpacity(0.04) : Colors.white,
        borderRadius: BorderRadius.zero,
        border: Border.all(
          color: order.status == 'paid'
              ? Colors.amber.shade700
              : (isDark ? Colors.grey.shade800 : Colors.grey.shade300),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Zamówienie ${order.id}',
                      style: const TextStyle(
                          fontWeight: FontWeight.w800, fontSize: 13),
                    ),
                    Text(
                      'Kupujący: ${order.buyerName} (${order.buyerEmail})',
                      style:
                          TextStyle(fontSize: 11.5, color: Colors.grey.shade600),
                    ),
                  ],
                ),
              ),
              _statusBadge(order.statusLabel, _statusColor(order.status)),
            ],
          ),
          const SizedBox(height: 8),
          ...order.items.map((it) => Text(
                '• ${it.title} — ${it.price.toStringAsFixed(2)} zł',
                style:
                    const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
              )),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              _infoPill(
                icon: Icons.payments_outlined,
                label:
                    'Płatność: ${order.paymentMethodLabel} (${order.paymentStatusLabel})',
                color: Colors.blue.shade700,
              ),
              _infoPill(
                icon: Icons.account_balance_wallet_outlined,
                label: 'Rozliczenie: ${order.settlementStatusLabel}',
                color: Colors.teal.shade700,
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (order.isAwaitingPayment)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: isDark
                    ? Colors.amber.withOpacity(0.14)
                    : Colors.amber.shade50,
                borderRadius: BorderRadius.zero,
                border: Border.all(color: Colors.amber.shade600),
              ),
              child: const Text(
                'Oczekuje na opłacenie przez kupującego – nie generuj etykiety i nie wysyłaj paczki przed potwierdzeniem płatności.',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
              ),
            )
          else ...[
            // Shipping instructions
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: isDark
                    ? Colors.green.withOpacity(0.10)
                    : const Color(0xFFF3F8F3),
                borderRadius: BorderRadius.zero,
                border: Border.all(color: const Color(0xFFE4002B)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Instrukcja wysyłki',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Przewoźnik: ${order.deliveryProviderName}\n'
                    'Cel dostawy: $destination\n'
                    'Telefon kupującego: ${order.buyerPhone.isNotEmpty ? order.buyerPhone : 'brak'}\n'
                    'Numer przesyłki: ${order.trackingNumber}',
                    style: const TextStyle(fontSize: 11.5, height: 1.4),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  icon: Icon(
                    order.labelGenerated
                        ? Icons.qr_code_2_rounded
                        : Icons.print_outlined,
                    size: 16,
                  ),
                  label: Text(
                    order.labelGenerated
                        ? 'Zobacz etykietę'
                        : 'Generuj etykietę',
                    style: const TextStyle(fontSize: 12),
                  ),
                  onPressed: isBusy
                      ? null
                      : () async {
                          if (!order.labelGenerated) {
                            await _runBusyOrderAction(
                              order.id,
                              () => provider.generateOrderLabel(order.id),
                              'Wygenerowano etykietę nadawczą!',
                            );
                          }
                          if (context.mounted) {
                            _showShippingLabelDialog(context, order);
                          }
                        },
                ),
                if (order.deliveryProvider.startsWith('inpost_') &&
                    order.inpostShipmentId != null &&
                    order.inpostShipmentId!.isNotEmpty &&
                    !order.isAwaitingPayment &&
                    order.status != 'completed' &&
                    order.status != 'cancelled')
                  OutlinedButton.icon(
                    icon: const Icon(Icons.sync_rounded, size: 16),
                    label: const Text('Odśwież InPost',
                        style: TextStyle(fontSize: 12)),
                    onPressed: isBusy
                        ? null
                        : () => _runBusyOrderAction(
                              order.id,
                              () => provider.syncInpostOrderStatus(order.id),
                              'Zsynchronizowano status przesyłki z InPost.',
                            ),
                  ),
                if (order.status == 'paid')
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFFE4002B),
                    ),
                    icon: const Icon(Icons.local_shipping_outlined, size: 16),
                    label: const Text('Nadaj paczkę',
                        style: TextStyle(fontSize: 12)),
                    onPressed: isBusy
                        ? null
                        : () => _runBusyOrderAction(
                              order.id,
                              () => provider.advanceOrderDelivery(order.id),
                              'Paczka oznaczona jako nadana! Kupujący otrzymał powiadomienie.',
                            ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSellerListingsTab(
    BuildContext context,
    CzytellaProvider provider,
    bool isDark,
  ) {
    final listings = provider.userListings;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 8,
              children: [
                Text(
                  'Twoje ogłoszenia (${listings.length})',
                  style: const TextStyle(
                      fontWeight: FontWeight.bold, fontSize: 14),
                ),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFE4002B),
                  ),
                  icon: const Icon(Icons.add, size: 16),
                  label: const Text('Dodaj ogłoszenie i zdjęcia'),
                  onPressed: () {
                    CreateListingDialog.show(context);
                  },
                ),
              ],
            ),
          ),
        ),
        Expanded(
          child: listings.isEmpty
              ? _emptyState(
                  icon: Icons.menu_book_outlined,
                  title: 'Nie masz jeszcze aktywnych ogłoszeń',
                  subtitle:
                      'Kliknij „Dodaj ogłoszenie i zdjęcia”, ustal cenę i wystaw książkę na sprzedaż lub wymianę.',
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: listings.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (ctx, i) {
                    final l = listings[i];
                    return Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: isDark
                            ? Colors.white.withOpacity(0.04)
                            : Colors.white,
                        borderRadius: BorderRadius.zero,
                        border: Border.all(
                          color: isDark
                              ? Colors.grey.shade800
                              : Colors.grey.shade300,
                        ),
                      ),
                      child: Row(
                        children: [
                          BookCoverWidget(
                            book: l.book,
                            width: 44,
                            height: 64,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  l.book.title,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 13.5),
                                ),
                                Text(
                                  '${l.type.shortBadge} • ${l.price != null ? '${l.price!.toStringAsFixed(2)} zł' : 'Wymiana'}',
                                  style: const TextStyle(
                                    color: Color(0xFFE4002B),
                                    fontWeight: FontWeight.w700,
                                    fontSize: 12,
                                  ),
                                ),
                                Text(
                                  'Wyświetlenia: ${l.viewsCount} • Obserwujących: ${l.favoritesCount}',
                                  style: TextStyle(
                                      fontSize: 11,
                                      color: Colors.grey.shade600),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'Edytuj ogłoszenie i cenę',
                            icon: const Icon(Icons.edit_outlined),
                            onPressed: () =>
                                _openQuickEditListingDialog(context, provider, l),
                          ),
                          IconButton(
                            tooltip: 'Usuń ogłoszenie',
                            icon: Icon(Icons.delete_outline,
                                color: Colors.red.shade600),
                            onPressed: () async {
                              final ok = await showDialog<bool>(
                                context: context,
                                builder: (dCtx) => AlertDialog(
                                  title: const Text('Usunąć ogłoszenie?'),
                                  content: Text(
                                      'Czy na pewno chcesz usunąć ogłoszenie „${l.book.title}”?'),
                                  actions: [
                                    TextButton(
                                      onPressed: () =>
                                          Navigator.pop(dCtx, false),
                                      child: const Text('Anuluj'),
                                    ),
                                    FilledButton(
                                      style: FilledButton.styleFrom(
                                          backgroundColor: Colors.red.shade700),
                                      onPressed: () =>
                                          Navigator.pop(dCtx, true),
                                      child: const Text('Usuń'),
                                    ),
                                  ],
                                ),
                              );
                              if (ok == true) {
                                final deleted =
                                    await provider.removeListing(l.id);
                                if (!context.mounted) return;
                                if (!deleted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                        'Nie udało się usunąć ogłoszenia. Spróbuj ponownie.',
                                      ),
                                      backgroundColor: Colors.red,
                                    ),
                                  );
                                }
                              }
                            },
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildSellerReturnsTab(
    BuildContext context,
    CzytellaProvider provider,
    bool isDark,
  ) {
    final disputes = provider.sellerDisputeOrders;
    if (disputes.isEmpty) {
      return _emptyState(
        icon: Icons.verified_user_outlined,
        title: 'Brak zwrotów i zgłoszonych problemów',
        subtitle:
            'Wszystkie Twoje transakcje przebiegają bezproblemowo. Ewentualne wnioski o zwrot lub reklamację pojawią się tutaj.',
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: disputes.length + 1,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (ctx, i) {
        if (i == 0) {
          return Row(
            children: [
              Expanded(
                child: Text(
                  'Zwroty i problemy (${disputes.length})',
                  style: const TextStyle(
                      fontWeight: FontWeight.bold, fontSize: 13.5),
                ),
              ),
              TextButton.icon(
                onPressed: () => _confirmAndClearSellerSection(
                  context,
                  provider,
                  scope: 'disputes',
                  title: 'Wyczyścić zwroty i problemy?',
                  message:
                      'Obecna lista zwrotów i zgłoszeń zostanie wyczyszczona. Nowe zgłoszenia pojawią się tutaj normalnie.',
                ),
                icon: const Icon(Icons.delete_sweep_outlined,
                    size: 16, color: Color(0xFFE4002B)),
                label: const Text(
                  'Wyczyść',
                  style: TextStyle(color: Color(0xFFE4002B), fontSize: 12.5),
                ),
              ),
            ],
          );
        }
        final order = disputes[i - 1];
        final isBusy = _busyOrderId == order.id;
        return Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: isDark ? Colors.white.withOpacity(0.04) : Colors.white,
            borderRadius: BorderRadius.zero,
            border: Border.all(color: Colors.orange.shade400),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Zamówienie ${order.id} • ${order.buyerName}',
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 13),
                    ),
                  ),
                  Text(
                    '${order.sellerPayout.toStringAsFixed(2)} zł',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              _buildDisputeBanner(order, isDark),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (order.returnStatus == 'requested') ...[
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFFE4002B)),
                      icon: const Icon(Icons.check, size: 16),
                      label: const Text('Zaakceptuj zwrot'),
                      onPressed: isBusy
                          ? null
                          : () => _manageDisputeWithNote(
                              context, provider, order, 'approve'),
                    ),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.close, size: 16),
                      label: const Text('Odrzuć'),
                      onPressed: isBusy
                          ? null
                          : () => _manageDisputeWithNote(
                              context, provider, order, 'reject'),
                    ),
                  ],
                  if (order.returnStatus == 'approved')
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                          backgroundColor: Colors.teal.shade700),
                      icon: const Icon(Icons.currency_exchange, size: 16),
                      label: const Text('Oznacz jako zwrócone (zwrot środków)'),
                      onPressed: isBusy
                          ? null
                          : () => _manageDisputeWithNote(
                              context, provider, order, 'complete'),
                    ),
                  if (order.issueStatus == 'open')
                    FilledButton.icon(
                      icon: const Icon(Icons.task_alt, size: 16),
                      label: const Text('Rozwiąż problem'),
                      onPressed: isBusy
                          ? null
                          : () => _manageDisputeWithNote(
                              context, provider, order, 'resolve_issue'),
                    ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildSellerSettlementsTab(
    BuildContext context,
    CzytellaProvider provider,
    bool isDark,
  ) {
    final orders = List<MarketplaceOrder>.from(provider.sellerSettlementOrders)
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

    final activeOrders = orders
        .where((o) =>
            o.paymentStatus != 'pending_payment' &&
            o.paymentStatus != 'refunded')
        .toList();

    final totalBuyerPayments =
        activeOrders.fold<double>(0.0, (s, o) => s + o.itemsTotal);
    final totalSalesFees =
        activeOrders.fold<double>(0.0, (s, o) => s + o.platformFee);
    final settledNet = activeOrders
        .where((o) => o.settlementStatus == 'settled')
        .fold<double>(0.0, (s, o) => s + o.sellerPayout);
    final pendingNet = activeOrders
        .where((o) =>
            o.settlementStatus == 'pending' || o.settlementStatus == 'on_hold')
        .fold<double>(0.0, (s, o) => s + o.sellerPayout);

    final transactions = <({
      bool isFee,
      String title,
      String amountText,
      String subtitle,
      String badgeText,
      Color badgeColor,
      DateTime date,
    })>[];

    for (final o in orders) {
      final itemTitles = o.items.map((e) => e.title).join(', ');
      final isRefunded = o.paymentStatus == 'refunded';
      final isPendingPayment = o.paymentStatus == 'pending_payment';

      if (_settlementFilter != 'fees') {
        transactions.add((
          isFee: false,
          title: 'Sprzedaż produktu',
          amountText: '+${o.itemsTotal.toStringAsFixed(2)} zł',
          subtitle:
              '${_formatDate(o.createdAt)} • $itemTitles • Kupujący: ${o.buyerName} • ${o.paymentMethodLabel}',
          badgeText: o.paymentStatusLabel,
          badgeColor: isRefunded
              ? Colors.orange.shade800
              : (isPendingPayment ? Colors.blueGrey : Colors.green.shade700),
          date: o.createdAt,
        ));
      }

      if (_settlementFilter != 'payments' && o.platformFee > 0) {
        transactions.add((
          isFee: true,
          title: 'Prowizja platformy',
          amountText: '-${o.platformFee.toStringAsFixed(2)} zł',
          subtitle:
              '${_formatDate(o.createdAt)} • Opłata od sprzedaży (5%) • czytella.pl • $itemTitles',
          badgeText: o.settlementStatusLabel,
          badgeColor: o.settlementStatus == 'settled'
              ? Colors.teal.shade700
              : (o.settlementStatus == 'refunded' ||
                      o.settlementStatus == 'on_hold'
                  ? Colors.orange.shade800
                  : Colors.blue.shade700),
          date: o.createdAt,
        ));
      }
    }

    final myListings = provider.userListings;
    final totalViews = myListings.fold<int>(0, (s, l) => s + l.viewsCount);
    final totalFavorites =
        myListings.fold<int>(0, (s, l) => s + l.favoritesCount);
    final totalMessages =
        provider.conversations.fold<int>(0, (s, c) => s + c.messages.length);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _buildStripeConnectCard(provider, isDark),
        const SizedBox(height: 12),
        _buildSalesPerformanceCard(
          totalViews: totalViews,
          totalFavorites: totalFavorites,
          totalMessages: totalMessages,
          isDark: isDark,
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, constraints) {
            final cards = [
              _kpiCard(
                'Wpłaty od kupujących',
                '${totalBuyerPayments.toStringAsFixed(2)} zł',
                Icons.payments_outlined,
                Colors.green.shade700,
                isDark,
              ),
              _kpiCard(
                'Opłaty od sprzedaży',
                '-${totalSalesFees.toStringAsFixed(2)} zł',
                Icons.percent_rounded,
                const Color(0xFFE4002B),
                isDark,
              ),
              _kpiCard(
                'Rozliczone do wypłaty',
                '${settledNet.toStringAsFixed(2)} zł',
                Icons.account_balance_wallet,
                Colors.teal.shade700,
                isDark,
              ),
              _kpiCard(
                'Oczekujące na rozliczenie',
                '${pendingNet.toStringAsFixed(2)} zł',
                Icons.hourglass_bottom,
                Colors.orange.shade700,
                isDark,
              ),
            ];
            if (constraints.maxWidth >= 600) {
              return Row(
                children: [
                  for (int i = 0; i < cards.length; i++) ...[
                    if (i > 0) const SizedBox(width: 10),
                    Expanded(child: cards[i]),
                  ],
                ],
              );
            }
            return Column(
              children: [
                Row(
                  children: [
                    Expanded(child: cards[0]),
                    const SizedBox(width: 10),
                    Expanded(child: cards[1]),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(child: cards[2]),
                    const SizedBox(width: 10),
                    Expanded(child: cards[3]),
                  ],
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            const Icon(Icons.receipt_long_outlined,
                size: 18, color: Color(0xFFE4002B)),
            const SizedBox(width: 6),
            const Expanded(
              child: Text(
                'Historia transakcji',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
              ),
            ),
            if (orders.isNotEmpty)
              TextButton.icon(
                onPressed: () => _confirmAndClearSellerSection(
                  context,
                  provider,
                  scope: 'settlements',
                  title: 'Wyczyścić historię transakcji?',
                  message:
                      'Obecna historia transakcji w rozliczeniach zostanie wyczyszczona. Nowe transakcje pojawią się tutaj normalnie.',
                ),
                icon: const Icon(Icons.delete_sweep_outlined,
                    size: 16, color: Color(0xFFE4002B)),
                label: const Text(
                  'Wyczyść',
                  style: TextStyle(color: Color(0xFFE4002B), fontSize: 12.5),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _settlementFilterChip(
              label: 'Wszystkie',
              selected: _settlementFilter == 'all',
              isDark: isDark,
              onTap: () => setState(() => _settlementFilter = 'all'),
            ),
            _settlementFilterChip(
              label: 'Wpłaty od kupujących',
              selected: _settlementFilter == 'payments',
              isDark: isDark,
              onTap: () => setState(() => _settlementFilter = 'payments'),
            ),
            _settlementFilterChip(
              label: 'Opłaty od sprzedaży',
              selected: _settlementFilter == 'fees',
              isDark: isDark,
              onTap: () => setState(() => _settlementFilter = 'fees'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (transactions.isEmpty)
          _emptyState(
            icon: Icons.account_balance_wallet_outlined,
            title: 'Brak transakcji w rozliczeniach',
            subtitle:
                'Gdy kupujący opłacą Twoje ogłoszenia, zobaczysz tutaj wpłaty od kupujących oraz opłaty od sprzedaży (prowizję platformy).',
          )
        else
          ...transactions.map((tx) => Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: isDark ? Colors.white.withOpacity(0.04) : Colors.white,
                  borderRadius: BorderRadius.zero,
                  border: Border.all(
                    color: isDark ? Colors.grey.shade800 : Colors.grey.shade300,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          tx.isFee
                              ? Icons.remove_circle_outline
                              : Icons.add_circle_outline,
                          size: 18,
                          color: tx.isFee
                              ? const Color(0xFFE4002B)
                              : Colors.green.shade700,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            tx.title,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 13.5,
                            ),
                          ),
                        ),
                        Text(
                          tx.amountText,
                          style: TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 13.5,
                            color: tx.isFee
                                ? const Color(0xFFE4002B)
                                : Colors.green.shade700,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      tx.subtitle,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: Colors.grey.shade600,
                      ),
                    ),
                    const SizedBox(height: 6),
                    _statusBadge(tx.badgeText, tx.badgeColor),
                  ],
                ),
              )),
      ],
    );
  }

  Widget _settlementFilterChip({
    required String label,
    required bool selected,
    required bool isDark,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.zero,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: selected
              ? const Color(0xFFE4002B).withOpacity(isDark ? 0.28 : 0.12)
              : (isDark ? Colors.white.withOpacity(0.04) : Colors.white),
          border: Border.all(
            color: selected
                ? const Color(0xFFE4002B)
                : (isDark ? Colors.grey.shade800 : Colors.grey.shade300),
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
            color: selected
                ? const Color(0xFFE4002B)
                : (isDark ? Colors.grey.shade300 : Colors.grey.shade800),
          ),
        ),
      ),
    );
  }

  // ── DIALOGS & HELPERS ───────────────────────────────────────────────────────

  Future<void> _openReportIssueDialog(
    BuildContext context,
    CzytellaProvider provider,
    MarketplaceOrder order,
  ) async {
    String reason = 'Paczka nie dotarła';
    final descCtrl = TextEditingController();
    const reasons = [
      'Paczka nie dotarła',
      'Książka uszkodzona w transporcie',
      'Niezgodność z opisem / inne wydanie',
      'Problem z płatnością lub przesyłką',
    ];

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('Zgłoś problem z zamówieniem'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                value: reason,
                decoration: const InputDecoration(
                  labelText: 'Powód zgłoszenia',
                  border: OutlineInputBorder(),
                ),
                items: reasons
                    .map((r) => DropdownMenuItem(value: r, child: Text(r)))
                    .toList(),
                onChanged: (v) {
                  if (v != null) setS(() => reason = v);
                },
              ),
              const SizedBox(height: 12),
              TextField(
                controller: descCtrl,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Opis problemu',
                  hintText: 'Opisz krótko sytuację...',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Anuluj'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Wyślij zgłoszenie'),
            ),
          ],
        ),
      ),
    );

    final description = descCtrl.text.trim();
    descCtrl.dispose();
    if (confirmed == true) {
      await _runBusyOrderAction(
        order.id,
        () => provider.reportOrderIssue(
          order.id,
          reason: reason,
          description: description,
        ),
        'Zgłoszono problem. Sprzedawca otrzymał powiadomienie.',
      );
    }
  }

  Future<void> _openRequestReturnDialog(
    BuildContext context,
    CzytellaProvider provider,
    MarketplaceOrder order,
  ) async {
    String type = 'return';
    String reason = 'Odstąpienie od zakupu';
    final descCtrl = TextEditingController();
    const reasons = [
      'Odstąpienie od zakupu',
      'Książka uszkodzona / wady ukryte',
      'Otrzymano inną książkę',
      'Brakujące strony lub zalania',
    ];

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('Rozpocznij zwrot lub reklamację'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'return', label: Text('Zwrot')),
                  ButtonSegment(value: 'complaint', label: Text('Reklamacja')),
                ],
                selected: {type},
                onSelectionChanged: (s) => setS(() => type = s.first),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value: reason,
                decoration: const InputDecoration(
                  labelText: 'Powód',
                  border: OutlineInputBorder(),
                ),
                items: reasons
                    .map((r) => DropdownMenuItem(value: r, child: Text(r)))
                    .toList(),
                onChanged: (v) {
                  if (v != null) setS(() => reason = v);
                },
              ),
              const SizedBox(height: 12),
              TextField(
                controller: descCtrl,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Dodatkowe informacje',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Anuluj'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Wyślij wniosek'),
            ),
          ],
        ),
      ),
    );

    final description = descCtrl.text.trim();
    descCtrl.dispose();
    if (confirmed == true) {
      await _runBusyOrderAction(
        order.id,
        () => provider.requestOrderReturn(
          order.id,
          type: type,
          reason: reason,
          description: description,
        ),
        'Wysłano wniosek o ${type == 'complaint' ? 'reklamację' : 'zwrot'}.',
      );
    }
  }

  Future<void> _manageDisputeWithNote(
    BuildContext context,
    CzytellaProvider provider,
    MarketplaceOrder order,
    String action,
  ) async {
    final noteCtrl = TextEditingController();
    final titles = {
      'approve': 'Zaakceptować zwrot / reklamację?',
      'reject': 'Odrzucić wniosek?',
      'complete': 'Zakończyć zwrot i zwrócić środki?',
      'resolve_issue': 'Oznaczyć problem jako rozwiązany?',
    };

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(titles[action] ?? 'Decyzja'),
        content: TextField(
          controller: noteCtrl,
          maxLines: 2,
          decoration: const InputDecoration(
            labelText: 'Wiadomość dla kupującego (opcjonalnie)',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Anuluj'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Potwierdź'),
          ),
        ],
      ),
    );

    final note = noteCtrl.text.trim();
    noteCtrl.dispose();
    if (ok == true) {
      await _runBusyOrderAction(
        order.id,
        () => provider.manageOrderReturn(order.id, action: action, note: note),
        'Zaktualizowano status zgłoszenia.',
      );
    }
  }

  Future<void> _openQuickEditListingDialog(
    BuildContext context,
    CzytellaProvider provider,
    Listing listing,
  ) async {
    final titleCtrl = TextEditingController(text: listing.book.title);
    final authorCtrl = TextEditingController(text: listing.book.author);
    final priceCtrl = TextEditingController(
      text: (listing.isAuction
                  ? listing.startingPrice ?? listing.price
                  : listing.price) !=
              null
          ? (listing.isAuction
                  ? listing.startingPrice ?? listing.price
                  : listing.price)!
              .toStringAsFixed(2)
          : '',
    );
    final buyNowCtrl = TextEditingController(
      text: listing.buyNowPrice != null
          ? listing.buyNowPrice!.toStringAsFixed(2)
          : '',
    );
    final rarityNoteCtrl = TextEditingController(text: listing.rarityNote ?? '');
    final coverCtrl = TextEditingController(text: listing.book.coverUrl ?? '');
    final prefsCtrl =
        TextEditingController(text: listing.exchangePreferences ?? '');
    final quantityCtrl = TextEditingController(text: '${listing.quantity}');
    var type = listing.type;
    var condition = listing.book.condition;
    double minBidIncrement = const [2.0, 5.0, 10.0, 20.0, 50.0]
            .contains(listing.minBidIncrement)
        ? listing.minBidIncrement
        : 5.0;
    int auctionDurationDays = 7;
    final formKey = GlobalKey<FormState>();

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('Edytuj ogłoszenie'),
          content: SingleChildScrollView(
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: titleCtrl,
                    decoration: const InputDecoration(
                        labelText: 'Tytuł', border: OutlineInputBorder()),
                    validator: (v) =>
                        (v == null || v.trim().isEmpty) ? 'Podaj tytuł' : null,
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: authorCtrl,
                    decoration: const InputDecoration(
                        labelText: 'Autor', border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<ListingType>(
                    value: type,
                    decoration: const InputDecoration(
                        labelText: 'Typ ogłoszenia',
                        border: OutlineInputBorder()),
                    items: ListingType.values
                        .map((t) =>
                            DropdownMenuItem(value: t, child: Text(t.label)))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setS(() => type = v);
                    },
                  ),
                  const SizedBox(height: 10),
                  if (type != ListingType.exchange) ...[
                    TextFormField(
                      controller: priceCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: type == ListingType.auction
                            ? 'Cena wywoławcza (PLN) *'
                            : 'Cena (PLN)',
                        border: const OutlineInputBorder(),
                      ),
                      validator: (v) {
                        if (type == ListingType.auction) {
                          if (v == null || v.trim().isEmpty) {
                            return 'Podaj cenę wywoławczą';
                          }
                          final p =
                              double.tryParse(v.replaceAll(',', '.').trim());
                          if (p == null || p <= 0) {
                            return 'Nieprawidłowa kwota';
                          }
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 10),
                  ],
                  if (type == ListingType.auction) ...[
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
                              DropdownMenuItem(value: 2.0, child: Text('2 zł')),
                              DropdownMenuItem(value: 5.0, child: Text('5 zł')),
                              DropdownMenuItem(
                                  value: 10.0, child: Text('10 zł')),
                              DropdownMenuItem(
                                  value: 20.0, child: Text('20 zł')),
                              DropdownMenuItem(
                                  value: 50.0, child: Text('50 zł')),
                            ],
                            onChanged: (v) {
                              if (v != null) setS(() => minBidIncrement = v);
                            },
                          ),
                        ),
                        if (listing.auctionEndsAt == null) ...[
                          const SizedBox(width: 8),
                          Expanded(
                            child: DropdownButtonFormField<int>(
                              value: auctionDurationDays,
                              decoration: const InputDecoration(
                                labelText: 'Czas trwania',
                                border: OutlineInputBorder(),
                              ),
                              items: const [
                                DropdownMenuItem(
                                    value: 1, child: Text('24 godz.')),
                                DropdownMenuItem(
                                    value: 3, child: Text('3 dni')),
                                DropdownMenuItem(
                                    value: 7, child: Text('7 dni')),
                                DropdownMenuItem(
                                    value: 14, child: Text('14 dni')),
                              ],
                              onChanged: (v) {
                                if (v != null) {
                                  setS(() => auctionDurationDays = v);
                                }
                              },
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: buyNowCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        labelText: 'Cena „Kup teraz” (opcjonalnie)',
                        border: OutlineInputBorder(),
                      ),
                      validator: (v) {
                        if (type == ListingType.auction &&
                            v != null &&
                            v.trim().isNotEmpty) {
                          final buyNow =
                              double.tryParse(v.replaceAll(',', '.').trim());
                          final start = double.tryParse(
                              priceCtrl.text.replaceAll(',', '.').trim());
                          if (buyNow == null || buyNow <= 0) {
                            return 'Nieprawidłowa kwota';
                          }
                          if (start != null && buyNow <= start) {
                            return 'Musi być wyższa niż wywoławcza';
                          }
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: rarityNoteCtrl,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText: 'Nota o rzadkości / wydaniu (opcjonalnie)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                  DropdownButtonFormField<BookCondition>(
                    value: condition,
                    decoration: const InputDecoration(
                        labelText: 'Stan książki',
                        border: OutlineInputBorder()),
                    items: BookCondition.values
                        .map((c) =>
                            DropdownMenuItem(value: c, child: Text(c.label)))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setS(() => condition = v);
                    },
                  ),
                  const SizedBox(height: 10),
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
                    validator: (v) {
                      final parsed = int.tryParse((v ?? '').trim());
                      if (parsed == null || parsed < 1) {
                        return 'Minimalna ilość to 1 szt.';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: coverCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Zdjęcie / okładka (URL)',
                      border: OutlineInputBorder(),
                    ),
                    validator: ContentFilterService.validateImageUrlField,
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: prefsCtrl,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Opis / preferencje',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Anuluj'),
            ),
            FilledButton(
              onPressed: () {
                if (formKey.currentState?.validate() == true) {
                  Navigator.pop(ctx, true);
                }
              },
              child: const Text('Zapisz zmiany'),
            ),
          ],
        ),
      ),
    );

    if (saved == true) {
      final newPrice = type == ListingType.exchange
          ? null
          : double.tryParse(priceCtrl.text.replaceAll(',', '.').trim());
      final buyNowVal = type == ListingType.auction &&
              buyNowCtrl.text.trim().isNotEmpty
          ? double.tryParse(buyNowCtrl.text.replaceAll(',', '.').trim())
          : null;
      final rarityNote = rarityNoteCtrl.text.trim();
      final updatedBook = listing.book.copyWith(
        title: titleCtrl.text.trim(),
        author: authorCtrl.text.trim(),
        condition: condition,
        coverUrl: coverCtrl.text.trim().isNotEmpty
            ? coverCtrl.text.trim()
            : listing.book.coverUrl,
        description: prefsCtrl.text.trim(),
      );
      provider.updateListing(listing.copyWith(
        book: updatedBook,
        type: type,
        price: newPrice,
        clearPrice: type == ListingType.exchange,
        exchangePreferences: prefsCtrl.text.trim(),
        startingPrice: type == ListingType.auction
            ? (listing.bidsCount > 0 ? listing.startingPrice : newPrice)
            : null,
        minBidIncrement: type == ListingType.auction ? minBidIncrement : 5.0,
        buyNowPrice: buyNowVal,
        clearBuyNowPrice: type != ListingType.auction || buyNowVal == null,
        auctionEndsAt: type == ListingType.auction
            ? (listing.auctionEndsAt ??
                DateTime.now().add(Duration(days: auctionDurationDays)))
            : null,
        rarityNote: type == ListingType.auction && rarityNote.isNotEmpty
            ? rarityNote
            : null,
        auctionStatus: type == ListingType.auction
            ? (listing.auctionStatus ?? 'active')
            : null,
        quantity: int.tryParse(quantityCtrl.text.trim()) ?? listing.quantity,
      ));
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Zaktualizowano ogłoszenie.'),
            backgroundColor: Color(0xFFE4002B),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }

    titleCtrl.dispose();
    authorCtrl.dispose();
    priceCtrl.dispose();
    coverCtrl.dispose();
    prefsCtrl.dispose();
  }

  void _showShippingLabelDialog(BuildContext context, MarketplaceOrder order) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.qr_code_2_rounded, color: Color(0xFFE4002B)),
            SizedBox(width: 8),
            Text('Etykieta nadawcza'),
          ],
        ),
        content: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            border: Border.all(color: Colors.black87, width: 1.5),
            borderRadius: BorderRadius.zero,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                order.deliveryProviderName.toUpperCase(),
                style:
                    const TextStyle(fontWeight: FontWeight.w900, fontSize: 14),
              ),
              const Divider(),
              Text('Numer przesyłki: ${order.trackingNumber}',
                  style: const TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 6),
              Text('Odbiorca: ${order.buyerName}'),
              if (order.buyerPhone.isNotEmpty)
                Text('Tel: ${order.buyerPhone}'),
              if (order.paczkomatCode.isNotEmpty)
                Text('Paczkomat: ${order.paczkomatCode}',
                    style: const TextStyle(fontWeight: FontWeight.bold)),
              if (order.deliveryAddress.isNotEmpty)
                Text('Adres: ${order.deliveryAddress}'),
              const SizedBox(height: 10),
              Center(
                child: Column(
                  children: [
                    const Icon(Icons.barcode_reader, size: 42),
                    Text(
                      '||| || |||| | ||| ${order.trackingNumber} |||',
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 11,
                        letterSpacing: 1.2,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        actions: [
          if (order.deliveryProvider.startsWith('inpost_') &&
              order.inpostShipmentId != null &&
              order.inpostShipmentId!.isNotEmpty)
            OutlinedButton.icon(
              icon: const Icon(Icons.picture_as_pdf_outlined, size: 16),
              label: const Text('Pobierz PDF (InPost)'),
              onPressed: () {
                UrlLauncherService.openUrl(
                  ApiService.getOrderLabelPdfUrl(order.id),
                );
              },
            ),
          TextButton.icon(
            icon: const Icon(Icons.copy),
            label: const Text('Kopiuj numer'),
            onPressed: () => _copyTracking(order.trackingNumber),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Zamknij'),
          ),
        ],
      ),
    );
  }

  Widget _buildDisputeBanner(MarketplaceOrder order, bool isDark) {
    final parts = <String>[];
    if (order.issueStatus != null) {
      parts.add(
          '${order.issueStatusLabel}: ${order.issueReason ?? ''}${order.issueDescription?.isNotEmpty == true ? ' (${order.issueDescription})' : ''}');
    }
    if (order.returnStatus != null) {
      parts.add(
          '${order.returnStatusLabel}: ${order.returnReason ?? ''}${order.returnDescription?.isNotEmpty == true ? ' (${order.returnDescription})' : ''}');
    }
    if (order.returnResolutionNote?.isNotEmpty == true) {
      parts.add('Odpowiedź sprzedawcy: ${order.returnResolutionNote}');
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.orange.withOpacity(0.14)
            : Colors.orange.shade50,
        borderRadius: BorderRadius.zero,
        border: Border.all(color: Colors.orange.shade400),
      ),
      child: Text(
        parts.join('\n'),
        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
      ),
    );
  }

  Widget _buildOrderStepper(int stepIndex, {bool isCodPending = false}) {
    final labels = [
      isCodPending ? 'Przyjęte' : 'Opłacone',
      'Nadane',
      'W drodze',
      'Dostarczone',
      'Odebrane',
    ];
    return Row(
      children: List.generate(labels.length, (i) {
        final active = stepIndex >= 0 && i <= stepIndex;
        return Expanded(
          child: Column(
            children: [
              Container(
                height: 4,
                margin: const EdgeInsets.symmetric(horizontal: 2),
                decoration: BoxDecoration(
                  color: active ? const Color(0xFFE4002B) : Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 3),
              Text(
                labels[i],
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 9.5,
                  fontWeight: active ? FontWeight.bold : FontWeight.normal,
                  color: active ? const Color(0xFFE4002B) : Colors.grey,
                ),
              ),
            ],
          ),
        );
      }),
    );
  }

  Widget _buildStripeConnectCard(CzytellaProvider provider, bool isDark) {
    final configured = _stripeConnectStatus?['configured'] == true;
    final completed = _stripeConnectStatus?['onboardingCompleted'] == true;
    final connected = _stripeConnectStatus?['connected'] == true;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.indigo.withOpacity(0.12)
            : const Color(0xFFF3F6FF),
        borderRadius: BorderRadius.zero,
        border: Border.all(
          color: completed ? Colors.green.shade400 : Colors.indigo.shade200,
        ),
      ),
      child: Row(
        children: [
          Icon(
            completed ? Icons.verified_rounded : Icons.account_balance_rounded,
            color: completed ? Colors.green.shade700 : Colors.indigo.shade700,
            size: 26,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  completed
                      ? 'Wypłaty Stripe Connect aktywne'
                      : 'Wypłaty na konto bankowe (Stripe Connect)',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                ),
                const SizedBox(height: 2),
                Text(
                  !configured
                      ? 'Dodaj STRIPE_SECRET_KEY na serwerze, aby aktywować automatyczne przelewy na konto sprzedawcy.'
                      : (completed
                          ? 'Twoje konto bankowe jest zweryfikowane. Środki (pomniejszone o 5% prowizji czytella.pl) trafiają bezpośrednio po potwierdzeniu odbioru.'
                          : (connected
                              ? 'Dokończ weryfikację danych w Stripe, aby otrzymywać wypłaty.'
                              : 'Połącz konto bankowe w Stripe Express, aby otrzymywać środki ze sprzedaży.')),
                  style: TextStyle(fontSize: 11.5, color: Colors.grey.shade700),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (_loadingStripeStatus)
            const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          else ...[
            IconButton(
              tooltip: 'Odśwież status',
              icon: const Icon(Icons.refresh, size: 18),
              onPressed: () => _refreshStripeStatus(provider),
            ),
            if (!completed)
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.indigo.shade700,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                ),
                onPressed: () => _startStripeOnboarding(provider),
                child: Text(
                  connected ? 'Dokończ' : 'Połącz konto',
                  style: const TextStyle(fontSize: 12),
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildSalesPerformanceCard({
    required int totalViews,
    required int totalFavorites,
    required int totalMessages,
    required bool isDark,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? Colors.white.withOpacity(0.04) : Colors.white,
        borderRadius: BorderRadius.zero,
        border: Border.all(
          color: isDark ? Colors.grey.shade800 : Colors.grey.shade300,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.insights_rounded,
                size: 18,
                color: isDark ? Colors.green.shade400 : const Color(0xFFE4002B),
              ),
              const SizedBox(width: 8),
              const Text(
                'Jak mi idzie sprzedaż?',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _performanceStatTile(
                  icon: Icons.visibility_outlined,
                  color: Colors.blue.shade600,
                  value: '$totalViews',
                  label: 'Wyświetlenia',
                  isDark: isDark,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _performanceStatTile(
                  icon: Icons.favorite,
                  color: Colors.red.shade500,
                  value: '$totalFavorites',
                  label: 'Obserwowane',
                  isDark: isDark,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _performanceStatTile(
                  icon: Icons.chat_bubble_outline,
                  color: Colors.teal.shade600,
                  value: '$totalMessages',
                  label: 'Wiadomości',
                  isDark: isDark,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _performanceStatTile({
    required IconData icon,
    required Color color,
    required String value,
    required String label,
    required bool isDark,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withOpacity(0.03)
            : color.withOpacity(0.05),
        borderRadius: BorderRadius.zero,
        border: Border.all(color: color.withOpacity(0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: color, size: 18),
              const SizedBox(width: 6),
              Text(
                value,
                style: TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: 16,
                  color: color,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  Widget _kpiCard(
      String title, String value, IconData icon, Color color, bool isDark) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark ? Colors.white.withOpacity(0.05) : Colors.white,
        borderRadius: BorderRadius.zero,
        border: Border.all(color: color.withOpacity(0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(height: 6),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontWeight: FontWeight.w900,
              fontSize: 15,
              color: color,
            ),
          ),
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
          ),
        ],
      ),
    );
  }

  Widget _statusBadge(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withOpacity(0.14),
        borderRadius: BorderRadius.zero,
        border: Border.all(color: color.withOpacity(0.45)),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Widget _infoPill({
    required IconData icon,
    required String label,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.08),
        borderRadius: BorderRadius.zero,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'completed':
        return Colors.green.shade700;
      case 'delivered':
        return Colors.teal.shade700;
      case 'in_transit':
      case 'shipped':
        return Colors.blue.shade700;
      default:
        return Colors.amber.shade800;
    }
  }

  Widget _emptyState({
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 52, color: Colors.grey.shade400),
            const SizedBox(height: 10),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12.5, color: Colors.grey.shade600),
            ),
          ],
        ),
      ),
    );
  }
}
