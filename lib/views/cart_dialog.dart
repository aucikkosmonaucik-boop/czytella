import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/order.dart';
import '../providers/czytella_provider.dart';
import '../services/api_service.dart';
import '../services/url_launcher_service.dart';
import '../widgets/inpost_geowidget.dart';
import '../widgets/stripe_payment_dialog.dart';
import 'auth_dialog.dart';
import 'notifications_dialog.dart';
import 'transaction_data_info_dialog.dart';
import 'buyer_seller_panel_dialog.dart';

class CartDialog extends StatefulWidget {
  final int initialTab;

  const CartDialog({super.key, this.initialTab = 0});

  static Future<void> show(BuildContext context, {int initialTab = 0}) {
    return showDialog<void>(
      context: context,
      builder: (ctx) => CartDialog(initialTab: initialTab),
    );
  }

  @override
  State<CartDialog> createState() => _CartDialogState();
}

class _CartDialogState extends State<CartDialog>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  DeliveryProviderOption _selectedProvider = DeliveryProviderOption.all.first;
  String _selectedPaymentMethod = 'blik';
  final TextEditingController _buyerNameCtrl = TextEditingController();
  final TextEditingController _buyerEmailCtrl = TextEditingController();
  final TextEditingController _buyerPhoneCtrl = TextEditingController();
  final TextEditingController _buyerPostalCityCtrl = TextEditingController();
  final TextEditingController _paczkomatCtrl = TextEditingController();
  final TextEditingController _addressCtrl = TextEditingController();
  bool _isSubmitting = false;
  String? _advancingOrderId;

  static const List<Map<String, String>> _paymentMethods = [
    {'id': 'blik', 'label': 'BLIK'},
    {'id': 'card', 'label': 'Karta płatnicza (Visa / Mastercard / Discover)'},
    {'id': 'revolut_pay', 'label': 'Płatność Revolut'},
    {'id': 'klarna', 'label': 'Klarna'},
    {'id': 'cod', 'label': 'Płatność przy odbiorze'},
  ];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 2,
      vsync: this,
      initialIndex: widget.initialTab.clamp(0, 1),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final provider = context.read<CzytellaProvider>();
      if (provider.currentUser != null) {
        final user = provider.currentUser!;
        _buyerNameCtrl.text = user.name;
        _buyerEmailCtrl.text = user.email;
        _buyerPhoneCtrl.text = user.phone ?? '';
        _buyerPostalCityCtrl.text = user.city;
        _addressCtrl.text = user.city;
        provider.loadOrders();
      }
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    _buyerNameCtrl.dispose();
    _buyerEmailCtrl.dispose();
    _buyerPhoneCtrl.dispose();
    _buyerPostalCityCtrl.dispose();
    _paczkomatCtrl.dispose();
    _addressCtrl.dispose();
    super.dispose();
  }

  Future<void> _submitOrder(CzytellaProvider provider) async {
    if (!provider.isAuthenticated) {
      final loggedIn = await AuthDialog.show(context);
      if (loggedIn != true || !mounted) return;
    }

    final paczkomat = _paczkomatCtrl.text.trim().toUpperCase();
    final address = _addressCtrl.text.trim();

    if (_selectedProvider.requiresPaczkomatCode &&
        paczkomat.isEmpty &&
        address.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Podaj kod Paczkomatu InPost (np. WAW01M) lub miasto.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    if (_selectedProvider.requiresAddress && address.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Podaj adres dostawy.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    setState(() => _isSubmitting = true);
    final res = await provider.checkoutCart(
      deliveryProvider: _selectedProvider,
      deliveryAddress: address,
      paczkomatCode: paczkomat,
      buyerName: _buyerNameCtrl.text.trim(),
      buyerEmail: _buyerEmailCtrl.text.trim(),
      buyerPhone: _buyerPhoneCtrl.text.trim(),
      buyerPostalCity: _buyerPostalCityCtrl.text.trim(),
      paymentMethod: _selectedPaymentMethod,
    );
    if (!mounted) return;
    setState(() => _isSubmitting = false);

    if (res['success'] == true) {
      final order = res['order'] as MarketplaceOrder?;
      final checkoutUrl = res['checkoutUrl'] as String?;
      final isEmbedded = res['embedded'] == true;
      final clientSecret = res['clientSecret'] as String?;
      final publishableKey = res['publishableKey'] as String?;
      _tabController.animateTo(1);

      bool paidEmbedded = false;
      if (isEmbedded &&
          clientSecret != null &&
          clientSecret.isNotEmpty &&
          publishableKey != null &&
          publishableKey.isNotEmpty &&
          order != null) {
        paidEmbedded = await StripePaymentDialog.show(
          context,
          publishableKey: publishableKey,
          clientSecret: clientSecret,
          orderId: order.id,
        );
        if (paidEmbedded && mounted) {
          await provider.verifyStripeOrder(order.id);
        }
      } else if (checkoutUrl != null && checkoutUrl.isNotEmpty) {
        await UrlLauncherService.openUrl(checkoutUrl);
      }

      if (!mounted) return;
      final String snackMsg;
      if (paidEmbedded) {
        snackMsg =
            'Płatność Stripe zakończona pomyślnie! Zamówienie zostało opłacone.';
      } else if (isEmbedded) {
        snackMsg =
            'Zamówienie utworzone. Możesz dokończyć płatność w zakładce „Moje zakupy”.';
      } else if (checkoutUrl != null) {
        snackMsg =
            'Przekierowano do płatności Stripe (BLIK / karta / Revolut / Klarna). Po opłaceniu status zmieni się automatycznie!';
      } else if (order != null) {
        snackMsg =
            'Kupiono! Przesyłka ${order.deliveryProviderName} (${order.trackingNumber}). Wysłaliśmy powiadomienie o dostawie!';
      } else {
        snackMsg = 'Zamówienie złożone! Wysłaliśmy powiadomienie o dostawie.';
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(snackMsg),
          backgroundColor: const Color(0xFFE4002B),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 5),
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            res['error']?.toString() ?? 'Nie udało się sfinalizować zakupu.',
          ),
          backgroundColor: Colors.red.shade700,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _advanceDelivery(
      CzytellaProvider provider, MarketplaceOrder order) async {
    setState(() => _advancingOrderId = order.id);
    final res = await provider.advanceOrderDelivery(order.id);
    if (!mounted) return;
    setState(() => _advancingOrderId = null);

    if (res['success'] == true) {
      final updated = res['order'] as MarketplaceOrder?;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            updated != null
                ? 'Nowy status dostawy: ${updated.statusLabel}. Sprawdź powiadomienia!'
                : 'Zaktualizowano status dostawy.',
          ),
          backgroundColor: const Color(0xFFE4002B),
          behavior: SnackBarBehavior.floating,
          action: SnackBarAction(
            label: 'Powiadomienia',
            textColor: const Color(0xFFE4002B),
            onPressed: () {
              if (mounted) NotificationsDialog.show(context);
            },
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<CzytellaProvider>();
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final items = provider.cartItems;
    final orders = provider.orders;

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.zero),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 620,
          maxHeight: MediaQuery.of(context).size.height * 0.88,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Header
            Container(
              padding: const EdgeInsets.fromLTRB(20, 16, 12, 10),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF141416) : const Color(0xFF0A0A0B),
                borderRadius:
                    BorderRadius.zero,
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      const Icon(Icons.shopping_bag_rounded,
                          color: Color(0xFFE4002B), size: 22),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Targ Książek – Koszyk i Zakupy',
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                                fontSize: 16,
                              ),
                            ),
                            Text(
                              'Kupuj książki od innych czytelników w całej Polsce',
                              style: TextStyle(
                                color: Colors.white70,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close, color: Colors.white),
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TabBar(
                    controller: _tabController,
                    indicatorColor: const Color(0xFFE4002B),
                    labelColor: Colors.white,
                    unselectedLabelColor: Colors.white70,
                    labelStyle: const TextStyle(
                        fontWeight: FontWeight.bold, fontSize: 12.5),
                    tabs: [
                      Tab(text: 'Koszyk (${items.length})'),
                      Tab(text: 'Moje zakupy (${orders.length})'),
                    ],
                  ),
                ],
              ),
            ),

            // Body
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: [
                  _buildCartTab(context, provider, items, theme, isDark),
                  _buildOrdersTab(context, provider, orders, theme, isDark),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCartTab(
    BuildContext context,
    CzytellaProvider provider,
    List<CartItem> items,
    ThemeData theme,
    bool isDark,
  ) {
    if (items.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.shopping_cart_outlined,
                  size: 56, color: Colors.grey.shade400),
              const SizedBox(height: 12),
              const Text(
                'Twój koszyk jest pusty',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 6),
              Text(
                'Przeglądaj oferty sprzedażowe użytkowników i dodaj wybrane książki do koszyka.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
              ),
            ],
          ),
        ),
      );
    }

    final itemsTotal = provider.cartItemsTotal;
    final deliveryCost = _selectedProvider.cost;
    final grandTotal = itemsTotal + deliveryCost;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Cart items
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Wybrane książki',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
              ),
              TextButton.icon(
                onPressed: () => provider.clearCart(),
                icon: const Icon(Icons.delete_sweep_outlined, size: 16),
                label: const Text('Wyczyść', style: TextStyle(fontSize: 12)),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ...items.map(
            (item) => Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: isDark
                    ? Colors.white.withOpacity(0.04)
                    : const Color(0xFFF6F8F6),
                borderRadius: BorderRadius.zero,
                border: Border.all(
                  color: isDark ? Colors.grey.shade800 : Colors.grey.shade200,
                ),
              ),
              child: Row(
                children: [
                  const Icon(Icons.menu_book_rounded,
                      color: Color(0xFFE4002B), size: 28),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.title,
                          style: const TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 13.5),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          '${item.author} • Sprzedawca: ${item.sellerName} (${item.sellerCity})',
                          style: TextStyle(
                              fontSize: 11.5, color: Colors.grey.shade600),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '${item.price.toStringAsFixed(2)} zł',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 13.5,
                      color: isDark
                          ? const Color(0xFFE4002B)
                          : const Color(0xFFE4002B),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, size: 18),
                    tooltip: 'Usuń z koszyka',
                    onPressed: () => provider.removeFromCart(item.listingId),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 14),
          const Text(
            'Wybierz dostawcę',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
          ),
          const SizedBox(height: 8),
          ...DeliveryProviderOption.all.map((opt) {
            final isSelected = _selectedProvider.id == opt.id;
            return Container(
              margin: const EdgeInsets.only(bottom: 6),
              decoration: BoxDecoration(
                color: isSelected
                    ? (isDark
                        ? const Color(0xFF1B341E)
                        : const Color(0xFFEAF5EA))
                    : Colors.transparent,
                borderRadius: BorderRadius.zero,
                border: Border.all(
                  color: isSelected
                      ? const Color(0xFFE4002B)
                      : (isDark ? Colors.grey.shade800 : Colors.grey.shade300),
                  width: isSelected ? 1.5 : 1,
                ),
              ),
              child: RadioListTile<DeliveryProviderOption>(
                value: opt,
                groupValue: _selectedProvider,
                dense: true,
                activeColor: const Color(0xFFE4002B),
                onChanged: (val) {
                  if (val != null) setState(() => _selectedProvider = val);
                },
                title: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        opt.name,
                        style: const TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 13),
                      ),
                    ),
                    Text(
                      opt.cost == 0
                          ? 'Bezpłatnie'
                          : '${opt.cost.toStringAsFixed(2)} zł',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 12.5,
                        color: isDark
                            ? const Color(0xFFE4002B)
                            : const Color(0xFFE4002B),
                      ),
                    ),
                  ],
                ),
                subtitle: Text(
                  opt.subtitle,
                  style: const TextStyle(fontSize: 11.5),
                ),
              ),
            );
          }),

          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 2,
              children: [
                const Text(
                  'Dane kupującego i dostawa',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                ),
                TextButton.icon(
                  onPressed: () => TransactionDataInfoDialog.show(context),
                  style: TextButton.styleFrom(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  icon: const Icon(Icons.privacy_tip_outlined, size: 15),
                  label: const Text(
                    'Jakie dane i po co?',
                    style: TextStyle(fontSize: 11.5),
                  ),
                ),
              ],
            ),
          ),
          Text(
            'Nie wszystkie pola są wymagane w każdym zakupie.',
            style: TextStyle(fontSize: 11.5, color: Colors.grey.shade600),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _buyerNameCtrl,
            decoration: InputDecoration(
              labelText: 'Imię i nazwisko (identyfikacja i realizacja transakcji)',
              prefixIcon: const Icon(Icons.person_outline),
              border:
                  OutlineInputBorder(borderRadius: BorderRadius.zero),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _buyerEmailCtrl,
                  keyboardType: TextInputType.emailAddress,
                  decoration: InputDecoration(
                    labelText: 'Adres e-mail (powiadomienia)',
                    prefixIcon: const Icon(Icons.email_outlined),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.zero),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _buyerPhoneCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: InputDecoration(
                    labelText: 'Numer telefonu (opcjonalnie)',
                    prefixIcon: const Icon(Icons.phone_outlined),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.zero),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _buyerPostalCityCtrl,
            decoration: InputDecoration(
              labelText: 'Miasto lub kod pocztowy (wybór miejsca dostawy)',
              prefixIcon: const Icon(Icons.location_city_outlined),
              border:
                  OutlineInputBorder(borderRadius: BorderRadius.zero),
            ),
          ),
          const SizedBox(height: 10),
          if (_selectedProvider.requiresPaczkomatCode) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextField(
                    controller: _paczkomatCtrl,
                    textCapitalization: TextCapitalization.characters,
                    decoration: InputDecoration(
                      labelText: 'Kod Paczkomatu InPost (np. WAW01M, KRA12A)',
                      prefixIcon: const Icon(Icons.inventory_2_outlined),
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.zero),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  height: 54,
                  child: OutlinedButton.icon(
                    onPressed: _openPaczkomatPickerDialog,
                    icon: const Icon(Icons.map_outlined, size: 18),
                    label: const Text('Szukaj'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
          ],
          if (_selectedProvider.id != DeliveryProviderId.odbiorOsobisty) ...[
            TextField(
              controller: _addressCtrl,
              decoration: InputDecoration(
                labelText: _selectedProvider.requiresPaczkomatCode
                    ? 'Adres dostawy (opcjonalnie przy Paczkomacie)'
                    : 'Adres dostawy (ulica, numer domu/mieszkania)',
                prefixIcon: const Icon(Icons.location_on_outlined),
                border:
                    OutlineInputBorder(borderRadius: BorderRadius.zero),
              ),
            ),
            const SizedBox(height: 10),
          ],
          DropdownButtonFormField<String>(
            value: _selectedPaymentMethod,
            decoration: InputDecoration(
              labelText: 'Metoda płatności / dane płatnicze',
              prefixIcon: const Icon(Icons.payment_outlined),
              border:
                  OutlineInputBorder(borderRadius: BorderRadius.zero),
            ),
            items: _paymentMethods
                .map(
                  (m) => DropdownMenuItem<String>(
                    value: m['id'],
                    child: Text(m['label']!),
                  ),
                )
                .toList(),
            onChanged: (val) {
              if (val != null) setState(() => _selectedPaymentMethod = val);
            },
          ),

          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: isDark
                  ? Colors.white.withOpacity(0.05)
                  : const Color(0xFFF3F7F3),
              borderRadius: BorderRadius.zero,
              border: Border.all(
                color: isDark ? Colors.grey.shade800 : Colors.green.shade200,
              ),
            ),
            child: Column(
              children: [
                _summaryRow('Książki (${items.length}):',
                    '${itemsTotal.toStringAsFixed(2)} zł'),
                const SizedBox(height: 4),
                _summaryRow(
                  'Dostawa (${_selectedProvider.name}):',
                  deliveryCost == 0
                      ? '0.00 zł'
                      : '${deliveryCost.toStringAsFixed(2)} zł',
                ),
                const Divider(height: 16),
                _summaryRow(
                  'Razem do zapłaty:',
                  '${grandTotal.toStringAsFixed(2)} zł',
                  isBold: true,
                ),
              ],
            ),
          ),

          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: isDark
                    ? const Color(0xFFE4002B)
                    : const Color(0xFFE4002B),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 15),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.zero,
                ),
              ),
              icon: _isSubmitting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.shopping_cart_checkout_rounded),
              label: Text(
                _isSubmitting
                    ? 'Przetwarzanie zakupu...'
                    : 'Kup i zapłać (${grandTotal.toStringAsFixed(2)} zł)',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                ),
              ),
              onPressed: _isSubmitting ? null : () => _submitOrder(provider),
            ),
          ),
        ],
      ),
    );
  }

  Widget _summaryRow(String label, String value, {bool isBold = false}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              fontSize: isBold ? 14 : 12.5,
              fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
            ),
          ),
        ),
        Text(
          value,
          style: TextStyle(
            fontSize: isBold ? 15.5 : 12.5,
            fontWeight: isBold ? FontWeight.w900 : FontWeight.w600,
          ),
        ),
      ],
    );
  }

  Widget _buildOrdersTab(
    BuildContext context,
    CzytellaProvider provider,
    List<MarketplaceOrder> orders,
    ThemeData theme,
    bool isDark,
  ) {
    if (!provider.isAuthenticated) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.lock_outline, size: 48, color: Colors.grey),
              const SizedBox(height: 10),
              const Text(
                'Zaloguj się, aby zobaczyć swoje zakupy i status dostaw.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 14),
              FilledButton(
                onPressed: () => AuthDialog.show(context),
                child: const Text('Zaloguj się'),
              ),
            ],
          ),
        ),
      );
    }

    if (orders.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.local_shipping_outlined,
                  size: 56, color: Colors.grey.shade400),
              const SizedBox(height: 12),
              const Text(
                'Brak zrealizowanych zakupów',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 6),
              Text(
                'Tutaj pojawią się Twoje zamówienia, numery przesyłek oraz powiadomienia o dostawie.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              icon: const Icon(Icons.open_in_new_rounded, size: 16),
              label: const Text('Otwórz pełny Panel Kupującego (zwroty, obserwowane, potwierdzenie)'),
              onPressed: () {
                Navigator.of(context).pop();
                BuyerSellerPanelDialog.show(context, initialRole: 0);
              },
            ),
          ),
        ),
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: orders.length,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (ctx, index) {
        final order = orders[index];
        final isDelivered =
            order.status == 'delivered' || order.status == 'completed';
        final canAdvance = !order.isAwaitingPayment &&
            (order.status == 'paid' ||
                order.status == 'shipped' ||
                order.status == 'in_transit');
        final isAdvancing = _advancingOrderId == order.id;

        return Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: isDark
                ? Colors.white.withOpacity(0.04)
                : const Color(0xFFF8FAF8),
            borderRadius: BorderRadius.zero,
            border: Border.all(
              color: isDelivered
                  ? Colors.green.shade400
                  : (isDark ? Colors.grey.shade800 : Colors.grey.shade300),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      '${order.deliveryProviderName} • ${order.trackingNumber}',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13.5,
                      ),
                    ),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: isDelivered
                          ? Colors.green.withOpacity(0.15)
                          : Colors.amber.withOpacity(0.2),
                      borderRadius: BorderRadius.zero,
                    ),
                    child: Text(
                      order.statusLabel,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: isDelivered
                            ? Colors.green.shade700
                            : Colors.amber.shade900,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ...order.items.map(
                (it) => Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: Text(
                    '• ${it.title} (${it.author}) – ${it.price.toStringAsFixed(2)} zł',
                    style: const TextStyle(fontSize: 12.5),
                  ),
                ),
              ),
              if (order.paczkomatCode.isNotEmpty ||
                  order.deliveryAddress.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  'Dostawa: ${order.paczkomatCode.isNotEmpty ? "Paczkomat ${order.paczkomatCode} " : ""}${order.deliveryAddress}',
                  style: TextStyle(fontSize: 11.5, color: Colors.grey.shade600),
                ),
              ],
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Suma: ${order.totalAmount.toStringAsFixed(2)} zł',
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 13,
                    ),
                  ),
                  if (order.isAwaitingPayment)
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFFE4002B),
                      ),
                      onPressed: isAdvancing
                          ? null
                          : () async {
                              final messenger = ScaffoldMessenger.of(context);
                              setState(() => _advancingOrderId = order.id);
                              final res =
                                  await provider.resumeOrderPayment(order.id);
                              if (!mounted || !context.mounted) return;
                              setState(() => _advancingOrderId = null);
                              final isEmbedded = res['embedded'] == true;
                              final clientSecret =
                                  res['clientSecret'] as String?;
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
                      icon: const Icon(Icons.payment_rounded, size: 15),
                      label: const Text(
                        'Dokończ płatność',
                        style: TextStyle(fontSize: 11.5),
                      ),
                    )
                  else if (canAdvance)
                    OutlinedButton.icon(
                      onPressed: isAdvancing
                          ? null
                          : () => _advanceDelivery(provider, order),
                      icon: isAdvancing
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.local_shipping_outlined, size: 15),
                      label: const Text(
                        'Aktualizuj status dostawy',
                        style: TextStyle(fontSize: 11.5),
                      ),
                    ),
                ],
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

  void _selectPaczkomatPoint(String code, String addressLine) {
    setState(() {
      _paczkomatCtrl.text = code;
      if (_addressCtrl.text.trim().isEmpty && addressLine.isNotEmpty) {
        _addressCtrl.text = addressLine;
      }
    });
  }

  Future<void> _openPaczkomatPickerDialog() async {
    final initialQuery = _paczkomatCtrl.text.trim().isNotEmpty
        ? _paczkomatCtrl.text.trim()
        : (_buyerPostalCityCtrl.text.trim().isNotEmpty
            ? _buyerPostalCityCtrl.text.trim()
            : 'Warszawa');
    final searchCtrl = TextEditingController(text: initialQuery);
    List<Map<String, dynamic>> points = [];
    bool loading = false;
    bool configLoading = true;
    String geowidgetToken = '';
    bool showMap = true;
    String? errorMsg;
    bool initialized = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          Future<void> runSearch() async {
            setDialogState(() {
              loading = true;
              errorMsg = null;
            });
            try {
              final results =
                  await ApiService.searchInpostPoints(searchCtrl.text);
              if (ctx.mounted) {
                setDialogState(() {
                  points = results;
                  loading = false;
                });
              }
            } catch (e) {
              if (ctx.mounted) {
                setDialogState(() {
                  errorMsg = e.toString().replaceFirst('Exception: ', '');
                  loading = false;
                });
              }
            }
          }

          Future<void> loadConfig() async {
            final cfg = await ApiService.getInpostConfig();
            final token = cfg['geowidgetToken']?.toString() ?? '';
            if (ctx.mounted) {
              setDialogState(() {
                geowidgetToken = token;
                configLoading = false;
                if (token.isEmpty) {
                  showMap = false;
                }
              });
            }
            if (token.isEmpty) {
              await runSearch();
            }
          }

          if (!initialized) {
            initialized = true;
            Future.microtask(loadConfig);
          }

          final screenSize = MediaQuery.sizeOf(ctx);
          final dialogWidth = math.min(screenSize.width - 48, 620.0);
          final dialogHeight = math.min(screenSize.height * 0.72, 540.0);

          return AlertDialog(
            insetPadding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
            title: const Row(
              children: [
                Icon(Icons.inventory_2_outlined, color: Color(0xFFE4002B)),
                SizedBox(width: 8),
                Expanded(child: Text('Wybierz Paczkomat InPost')),
              ],
            ),
            content: SizedBox(
              width: dialogWidth,
              height: dialogHeight,
              child: Column(
                children: [
                  if (!configLoading && geowidgetToken.isNotEmpty) ...[
                    SegmentedButton<bool>(
                      segments: const [
                        ButtonSegment<bool>(
                          value: true,
                          icon: Icon(Icons.map_outlined, size: 16),
                          label: Text('Mapa (GeoWidget)'),
                        ),
                        ButtonSegment<bool>(
                          value: false,
                          icon: Icon(Icons.list_rounded, size: 16),
                          label: Text('Lista'),
                        ),
                      ],
                      selected: {showMap},
                      onSelectionChanged: (selection) {
                        final nextMap = selection.first;
                        setDialogState(() => showMap = nextMap);
                        if (!nextMap && points.isEmpty && !loading) {
                          runSearch();
                        }
                      },
                    ),
                    const SizedBox(height: 10),
                  ],
                  if (configLoading)
                    const Expanded(
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (showMap && geowidgetToken.isNotEmpty)
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.zero,
                        child: InpostGeoWidgetView(
                          token: geowidgetToken,
                          onPointSelected: (point) {
                            _selectPaczkomatPoint(
                              point.name,
                              point.addressLine,
                            );
                            Navigator.of(ctx).pop();
                          },
                        ),
                      ),
                    )
                  else ...[
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: searchCtrl,
                            decoration: const InputDecoration(
                              labelText:
                                  'Miasto, kod pocztowy lub kod (np. WAW01M)',
                              border: OutlineInputBorder(),
                              isDense: true,
                            ),
                            onSubmitted: (_) => runSearch(),
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilledButton(
                          onPressed: loading ? null : runSearch,
                          child: const Text('Szukaj'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Expanded(
                      child: loading
                          ? const Center(child: CircularProgressIndicator())
                          : errorMsg != null
                              ? Center(
                                  child: Text(
                                    errorMsg!,
                                    style:
                                        TextStyle(color: Colors.red.shade700),
                                    textAlign: TextAlign.center,
                                  ),
                                )
                              : points.isEmpty
                                  ? const Center(
                                      child: Text(
                                          'Brak Paczkomatów dla podanego zapytania.'),
                                    )
                                  : ListView.separated(
                                      itemCount: points.length,
                                      separatorBuilder: (_, __) =>
                                          const Divider(height: 1),
                                      itemBuilder: (_, idx) {
                                        final pt = points[idx];
                                        final code =
                                            pt['name']?.toString() ?? '';
                                        final addr =
                                            pt['addressLine']?.toString() ?? '';
                                        final desc = pt['locationDescription']
                                                ?.toString() ??
                                            '';
                                        return ListTile(
                                          dense: true,
                                          leading: const Icon(
                                            Icons.location_on_outlined,
                                            color: Color(0xFFE4002B),
                                          ),
                                          title: Text(
                                            code,
                                            style: const TextStyle(
                                                fontWeight: FontWeight.bold),
                                          ),
                                          subtitle: Text(
                                            [addr, desc]
                                                .where((s) => s.isNotEmpty)
                                                .join(' • '),
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                          onTap: () {
                                            _selectPaczkomatPoint(code, addr);
                                            Navigator.of(ctx).pop();
                                          },
                                        );
                                      },
                                    ),
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('Zamknij'),
              ),
            ],
          );
        },
      ),
    );
    searchCtrl.dispose();
  }
}
