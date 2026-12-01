import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/czytella_provider.dart';
import '../services/content_filter_service.dart';
import 'admin_panel_dialog.dart';
import 'transaction_data_info_dialog.dart';
import 'buyer_seller_panel_dialog.dart';

class UserProfileDialog extends StatefulWidget {
  final VoidCallback? onNavigateToShelf;
  final VoidCallback? onNavigateToListings;

  const UserProfileDialog({
    super.key,
    this.onNavigateToShelf,
    this.onNavigateToListings,
  });

  static Future<void> show(
    BuildContext context, {
    VoidCallback? onNavigateToShelf,
    VoidCallback? onNavigateToListings,
  }) {
    return showDialog<void>(
      context: context,
      builder: (ctx) => UserProfileDialog(
        onNavigateToShelf: onNavigateToShelf,
        onNavigateToListings: onNavigateToListings,
      ),
    );
  }

  @override
  State<UserProfileDialog> createState() => _UserProfileDialogState();
}

class _UserProfileDialogState extends State<UserProfileDialog> {
  bool _isEditing = false;
  late TextEditingController _nameController;
  late TextEditingController _cityController;
  late TextEditingController _bioController;
  late TextEditingController _phoneController;
  late TextEditingController _shippingAddressController;
  late TextEditingController _bankAccountController;
  late bool _payoutIdentityVerified;

  @override
  void initState() {
    super.initState();
    final profile = context.read<CzytellaProvider>().currentUser;
    _nameController = TextEditingController(text: profile?.name ?? '');
    _cityController = TextEditingController(text: profile?.city ?? '');
    _bioController = TextEditingController(text: profile?.bio ?? '');
    _phoneController = TextEditingController(text: profile?.phone ?? '');
    _shippingAddressController =
        TextEditingController(text: profile?.shippingAddress ?? '');
    _bankAccountController =
        TextEditingController(text: profile?.bankAccountNumber ?? '');
    _payoutIdentityVerified = profile?.payoutIdentityVerified ?? false;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _cityController.dispose();
    _bioController.dispose();
    _phoneController.dispose();
    _shippingAddressController.dispose();
    _bankAccountController.dispose();
    super.dispose();
  }

  Future<void> _saveChanges() async {
    final name = _nameController.text.trim();
    final city = _cityController.text.trim();
    final bio = _bioController.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Imię / pseudonim nie może być puste.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final modResult = ContentFilterService.checkFields([name, city, bio]);
    if (!modResult.isAllowed) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(modResult.reason ?? 'Wykryto niedozwolone treści w profilu.'),
          backgroundColor: Theme.of(context).colorScheme.error,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final provider = context.read<CzytellaProvider>();
    await provider.updateProfile(
      name: name,
      city: city.isNotEmpty ? city : null,
      bio: bio,
      phone: _phoneController.text.trim(),
      shippingAddress: _shippingAddressController.text.trim(),
      bankAccountNumber: _bankAccountController.text.trim(),
      payoutIdentityVerified: _payoutIdentityVerified,
    );
    if (!mounted) return;
    setState(() => _isEditing = false);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Profil został pomyślnie zaktualizowany i zapisany w chmurze!'),
        backgroundColor: Color(0xFF1E5128),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final provider = context.watch<CzytellaProvider>();
    final profile = provider.currentUser;

    if (profile == null) {
      return Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.person_off_outlined,
                  size: 48, color: Colors.grey),
              const SizedBox(height: 12),
              const Text(
                'Nie jesteś zalogowany',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              const Text(
                'Zaloguj się lub załóż konto, aby korzystać ze swojego panelu.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: Colors.grey),
              ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Zamknij'),
              ),
            ],
          ),
        ),
      );
    }

    final userListingsCount =
        provider.allListings.where((l) => l.isUserListing).length;

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      elevation: 10,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 520,
          maxHeight: MediaQuery.of(context).size.height * 0.9,
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: Scaffold(
            backgroundColor: theme.scaffoldBackgroundColor,
            appBar: AppBar(
              backgroundColor: const Color(0xFF1E5128),
              elevation: 0,
              automaticallyImplyLeading: false,
              title: const Row(
                children: [
                  Icon(Icons.account_circle_outlined,
                      color: Colors.white, size: 24),
                  SizedBox(width: 8),
                  Text(
                    'Panel czytelnika',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
              actions: [
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close, color: Colors.white),
                  tooltip: 'Zamknij',
                ),
              ],
            ),
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Profile Header with Avatar & Details
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      CircleAvatar(
                        radius: 36,
                        backgroundColor: theme.brightness == Brightness.dark
                            ? theme.colorScheme.primaryContainer
                            : const Color(0xFFE8F5E9),
                        child: Text(
                          profile.initials,
                          style: TextStyle(
                            fontSize: 26,
                            fontWeight: FontWeight.bold,
                            color: theme.colorScheme.primary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 18),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              profile.name,
                              style: const TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.bold,
                                letterSpacing: -0.4,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              profile.email,
                              style: TextStyle(
                                fontSize: 13,
                                color: theme.brightness == Brightness.dark
                                    ? Colors.grey.shade400
                                    : Colors.grey.shade600,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              children: [
                                if (profile.isSuperAdmin)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFFFC107).withOpacity(0.18),
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(
                                          color: const Color(0xFFFFC107), width: 1.2),
                                    ),
                                    child: const Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(Icons.shield_rounded,
                                            size: 13, color: Color(0xFFB78103)),
                                        SizedBox(width: 4),
                                        Text(
                                          'Administrator Czytelli',
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.bold,
                                            color: Color(0xFF8C6000),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                if (profile.isVerified)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: theme.brightness == Brightness.dark
                                        ? Colors.green.shade900.withOpacity(0.3)
                                        : Colors.green.shade50,
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(
                                        color: theme.brightness == Brightness.dark
                                            ? Colors.green.shade800
                                            : Colors.green.shade300),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Icons.verified_user_rounded,
                                          size: 13,
                                          color: theme.brightness == Brightness.dark
                                              ? Colors.green.shade400
                                              : Colors.green.shade800),
                                      const SizedBox(width: 4),
                                      Text(
                                        'Zweryfikowany czytelnik',
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.bold,
                                          color: theme.brightness == Brightness.dark
                                              ? Colors.green.shade400
                                              : Colors.green.shade800,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: theme.brightness == Brightness.dark
                                        ? theme.colorScheme.surfaceContainerHighest
                                        : Colors.grey.shade100,
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(
                                        color: theme.brightness == Brightness.dark
                                            ? Colors.grey.shade700
                                            : Colors.grey.shade300),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Icons.location_on_outlined,
                                          size: 13,
                                          color: theme.brightness == Brightness.dark
                                              ? Colors.grey.shade400
                                              : Colors.grey.shade700),
                                      const SizedBox(width: 3),
                                      Text(
                                        profile.city,
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: theme.brightness == Brightness.dark
                                              ? Colors.grey.shade300
                                              : Colors.grey.shade800,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),

                  // Bio / About section
                  if (profile.bio != null && profile.bio!.isNotEmpty) ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: theme.brightness == Brightness.dark
                            ? theme.colorScheme.surfaceContainer
                            : const Color(0xFFF9FAF8),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                            color: theme.brightness == Brightness.dark
                                ? Colors.grey.shade800
                                : Colors.grey.shade200),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(Icons.format_quote_rounded,
                              size: 18, color: Colors.grey.shade500),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              profile.bio!,
                              style: TextStyle(
                                fontSize: 13,
                                fontStyle: FontStyle.italic,
                                color: Colors.grey.shade800,
                                height: 1.4,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                  ],

                  // Activity Stats Grid
                  Text(
                    'Twoja aktywność',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: _buildStatCard(
                          theme: theme,
                          icon: Icons.auto_stories_rounded,
                          color: theme.colorScheme.primary,
                          value: provider.userBooks.length.toString(),
                          label: 'Na Twojej półce',
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _buildStatCard(
                          theme: theme,
                          icon: Icons.storefront_rounded,
                          color: Colors.teal.shade700,
                          value: userListingsCount.toString(),
                          label: 'Wystawione',
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _buildStatCard(
                          theme: theme,
                          icon: Icons.favorite_rounded,
                          color: Colors.redAccent.shade700,
                          value: (provider.wishlist.length +
                                  provider.favoritedListings.length)
                              .toString(),
                          label: 'Poszukiwane',
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),

                  // Edit form or actions
                  if (_isEditing) ...[
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: theme.brightness == Brightness.dark
                            ? theme.colorScheme.surfaceContainer
                            : const Color(0xFFF6F8F5),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                            color: theme.brightness == Brightness.dark
                                ? Colors.grey.shade700
                                : Colors.grey.shade300),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Edytuj dane profilu',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                              color: theme.colorScheme.primary,
                            ),
                          ),
                          const SizedBox(height: 14),
                          TextFormField(
                            controller: _nameController,
                            decoration: const InputDecoration(
                              labelText: 'Imię / Pseudonim',
                              border: OutlineInputBorder(),
                              isDense: true,
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _cityController,
                            decoration: const InputDecoration(
                              labelText: 'Miasto / Dzielnica',
                              border: OutlineInputBorder(),
                              isDense: true,
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _bioController,
                            maxLines: 2,
                            decoration: const InputDecoration(
                              labelText: 'Krótki opis o mnie',
                              border: OutlineInputBorder(),
                              isDense: true,
                            ),
                          ),
                          const SizedBox(height: 16),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'Dane sprzedającego (opcjonalnie)',
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.bold,
                                  color: theme.colorScheme.primary,
                                ),
                              ),
                              TextButton(
                                onPressed: () =>
                                    TransactionDataInfoDialog.show(context),
                                child: const Text('Info o danych',
                                    style: TextStyle(fontSize: 11.5)),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          TextFormField(
                            controller: _phoneController,
                            keyboardType: TextInputType.phone,
                            decoration: const InputDecoration(
                              labelText: 'Numer telefonu',
                              border: OutlineInputBorder(),
                              isDense: true,
                            ),
                          ),
                          const SizedBox(height: 10),
                          TextFormField(
                            controller: _shippingAddressController,
                            decoration: const InputDecoration(
                              labelText: 'Adres zamieszkania lub nadania paczki',
                              border: OutlineInputBorder(),
                              isDense: true,
                            ),
                          ),
                          const SizedBox(height: 10),
                          TextFormField(
                            controller: _bankAccountController,
                            decoration: const InputDecoration(
                              labelText:
                                  'Numer rachunku bankowego do otrzymywania pieniędzy',
                              border: OutlineInputBorder(),
                              isDense: true,
                            ),
                          ),
                          const SizedBox(height: 8),
                          CheckboxListTile(
                            contentPadding: EdgeInsets.zero,
                            dense: true,
                            value: _payoutIdentityVerified,
                            onChanged: (val) => setState(
                                () => _payoutIdentityVerified = val ?? false),
                            title: const Text(
                              'Dane do weryfikacji tożsamości przez operatora płatności przekazane',
                              style: TextStyle(fontSize: 12),
                            ),
                          ),
                          const SizedBox(height: 14),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              TextButton(
                                onPressed: () =>
                                    setState(() => _isEditing = false),
                                child: const Text('Anuluj'),
                              ),
                              const SizedBox(width: 8),
                              FilledButton(
                                style: FilledButton.styleFrom(
                                  backgroundColor: theme.colorScheme.primary,
                                ),
                                onPressed: _saveChanges,
                                child: const Text('Zapisz zmiany'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ] else ...[
                    // Admin Panel button if superadmin
                    if (profile.isSuperAdmin) ...[
                      Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: theme.brightness == Brightness.dark
                                ? [const Color(0xFF2E2405), const Color(0xFF1F1A05)]
                                : [const Color(0xFFFFF9E6), const Color(0xFFFFF3CD)],
                          ),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                              color: const Color(0xFFFFC107), width: 1.5),
                        ),
                        child: ListTile(
                          contentPadding:
                              const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                          leading: Container(
                            padding: const EdgeInsets.all(8),
                            decoration: const BoxDecoration(
                              color: Color(0xFFFFC107),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(Icons.admin_panel_settings_rounded,
                                color: Colors.black87, size: 20),
                          ),
                          title: const Text(
                            'Panel Administratora Platformy',
                            style: TextStyle(
                                fontWeight: FontWeight.bold, fontSize: 13),
                          ),
                          subtitle: const Text(
                            'Zarządzaj kontami, blokuj użytkowników i moderuj ogłoszenia',
                            style: TextStyle(fontSize: 11),
                          ),
                          trailing: const Icon(Icons.arrow_forward_ios_rounded,
                              size: 14, color: Color(0xFFB78103)),
                          onTap: () {
                            AdminPanelDialog.show(context);
                          },
                        ),
                      ),
                    ],

                    // Quick Navigation actions
                    ListTile(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: BorderSide(
                            color: theme.brightness == Brightness.dark
                                ? Colors.grey.shade800
                                : Colors.grey.shade200),
                      ),
                      leading: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: theme.brightness == Brightness.dark
                              ? Colors.green.shade900.withOpacity(0.3)
                              : Colors.green.shade50,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Icon(Icons.library_books,
                            color: theme.colorScheme.primary),
                      ),
                      title: const Text('Przejdź do Mojej Półki',
                          style: TextStyle(fontWeight: FontWeight.bold)),
                      subtitle: Text(
                          'Książki na wymianę (${provider.userBooks.length}) oraz szukane (${provider.wishlist.length + provider.favoritedListings.length})',
                          style: const TextStyle(fontSize: 12)),
                      trailing: const Icon(Icons.arrow_forward_ios_rounded,
                          size: 14),
                      onTap: () {
                        Navigator.of(context).pop();
                        widget.onNavigateToShelf?.call();
                      },
                    ),
                    const SizedBox(height: 10),
                    ListTile(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: BorderSide(
                            color: theme.brightness == Brightness.dark
                                ? Colors.grey.shade800
                                : Colors.grey.shade200),
                      ),
                      leading: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: theme.brightness == Brightness.dark
                              ? Colors.teal.shade900.withOpacity(0.3)
                              : Colors.teal.shade50,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Icon(Icons.edit_outlined,
                            color: theme.brightness == Brightness.dark
                                ? Colors.teal.shade300
                                : Colors.teal.shade800),
                      ),
                      title: const Text('Edytuj dane profilu',
                          style: TextStyle(fontWeight: FontWeight.bold)),
                      subtitle: const Text('Zmień imię, miasto lub opis',
                          style: TextStyle(fontSize: 12)),
                      trailing: const Icon(Icons.arrow_forward_ios_rounded,
                          size: 14),
                      onTap: () {
                        final current = provider.currentUser;
                        _nameController.text = current?.name ?? '';
                        _cityController.text = current?.city ?? '';
                        _bioController.text = current?.bio ?? '';
                        setState(() => _isEditing = true);
                      },
                    ),

                  ],

                  const SizedBox(height: 20),

                  // Buyer & Seller Panels
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.tonalIcon(
                          icon: const Icon(Icons.shopping_bag_outlined, size: 17),
                          label: const Text('Panel Kupującego',
                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                          onPressed: () {
                            Navigator.of(context).pop();
                            BuyerSellerPanelDialog.show(context, initialRole: 0);
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: FilledButton.tonalIcon(
                          icon: const Icon(Icons.storefront_outlined, size: 17),
                          label: const Text('Panel Sprzedawcy',
                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                          onPressed: () {
                            Navigator.of(context).pop();
                            BuyerSellerPanelDialog.show(context, initialRole: 1);
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),

                  // Theme Mode Selector
                  Row(
                    children: [
                      Icon(Icons.palette_outlined,
                          size: 18, color: theme.colorScheme.primary),
                      const SizedBox(width: 8),
                      Text(
                        'Motyw aplikacji',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: theme.colorScheme.primary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  SegmentedButton<ThemeMode>(
                    segments: const [
                      ButtonSegment(
                        value: ThemeMode.system,
                        icon: Icon(Icons.brightness_auto_outlined, size: 16),
                        label: Text('System', style: TextStyle(fontSize: 12)),
                      ),
                      ButtonSegment(
                        value: ThemeMode.light,
                        icon: Icon(Icons.light_mode_outlined, size: 16),
                        label: Text('Jasny', style: TextStyle(fontSize: 12)),
                      ),
                      ButtonSegment(
                        value: ThemeMode.dark,
                        icon: Icon(Icons.dark_mode_outlined, size: 16),
                        label: Text('Ciemny', style: TextStyle(fontSize: 12)),
                      ),
                    ],
                    selected: {provider.themeMode},
                    onSelectionChanged: (Set<ThemeMode> newSelection) {
                      provider.setThemeMode(newSelection.first);
                    },
                  ),

                  const SizedBox(height: 24),
                  const Divider(),
                  const SizedBox(height: 12),

                  // Logout action
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.red.shade700,
                      side: BorderSide(color: Colors.red.shade200),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: const Icon(Icons.logout_rounded, size: 18),
                    label: const Text(
                      'Wyloguj się z Czytelli',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    onPressed: () async {
                      final confirm = await showDialog<bool>(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          title: const Text('Wylogowanie'),
                          content: const Text(
                              'Czy na pewno chcesz się wylogować ze swojego konta?'),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.of(ctx).pop(false),
                              child: const Text('Anuluj'),
                            ),
                            FilledButton(
                              style: FilledButton.styleFrom(
                                  backgroundColor: Colors.red.shade700),
                              onPressed: () => Navigator.of(ctx).pop(true),
                              child: const Text('Wyloguj'),
                            ),
                          ],
                        ),
                      );

                      if (confirm == true) {
                        await provider.logout();
                        if (!context.mounted) return;
                        Navigator.of(context).pop();
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: const Row(
                              children: [
                                Icon(Icons.check_circle_rounded,
                                    color: Colors.white, size: 22),
                                SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    'Pomyślnie wylogowano.',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            backgroundColor: const Color(0xFF2E7D32),
                            behavior: SnackBarBehavior.floating,
                            elevation: 8,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                              side: const BorderSide(
                                  color: Color(0xFF66BB6A), width: 1.5),
                            ),
                          ),
                        );
                      }
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStatCard({
    required ThemeData theme,
    required IconData icon,
    required Color color,
    required String value,
    required String label,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
      decoration: BoxDecoration(
        color: theme.brightness == Brightness.dark
            ? theme.colorScheme.surfaceContainer
            : const Color(0xFFF9FAF8),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
            color: theme.brightness == Brightness.dark
                ? Colors.grey.shade800
                : Colors.grey.shade200),
      ),
      child: Column(
        children: [
          Icon(icon, size: 20, color: color),
          const SizedBox(height: 6),
          Text(
            value,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w900,
              color: color,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 10,
              color: theme.brightness == Brightness.dark
                  ? Colors.grey.shade400
                  : Colors.grey.shade600,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}
