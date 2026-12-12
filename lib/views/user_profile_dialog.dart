import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../models/user_profile.dart';
import '../models/login_history_entry.dart';
import '../providers/czytella_provider.dart';
import '../services/api_service.dart';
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
  bool _isUploadingAvatar = false;
  bool _section1Expanded = true;
  bool _section2Expanded = false;
  bool _section3Expanded = false;
  final ImagePicker _avatarPicker = ImagePicker();

  // 1. Dane podstawowe użytkownika
  late TextEditingController _nameController;
  late TextEditingController _lastNameController;
  late TextEditingController _usernameController;
  late TextEditingController _avatarUrlController;
  late TextEditingController _cityController;
  late TextEditingController _bioController;
  late TextEditingController _phoneController;

  // 2. Dane kupującego
  late List<DeliveryAddress> _savedAddresses;
  String? _preferredDeliveryMethod;
  String? _preferredPaymentMethod;

  // 3. Dane sprzedającego
  late String _sellerType; // 'private' | 'business'
  late TextEditingController _sellerFullNameController;
  late TextEditingController _sellerDisplayNameController;
  late TextEditingController _sellerEmailController;
  late TextEditingController _sellerPhoneController;
  late TextEditingController _sellerLocationController;
  late TextEditingController _shippingAddressController;
  late TextEditingController _bankAccountController;
  late bool _payoutIdentityVerified;

  // Sprzedawca firmowy
  late TextEditingController _companyNameController;
  late TextEditingController _companyNipController;
  late TextEditingController _companyRegonController;
  late TextEditingController _companyRegisteredAddressController;
  late TextEditingController _companyOperatingAddressController;
  late TextEditingController _companyRepresentativeController;
  late TextEditingController _companyBillingDataController;
  late TextEditingController _companyBankAccountController;

  static const List<String> _deliveryMethods = [
    'Paczkomat InPost',
    'InPost Kurier',
    'Odbiór osobisty',
  ];

  static const List<String> _paymentMethods = [
    'BLIK / Karta / Przelew (Stripe)',
    'Płatność przy odbiorze',
    'Wymiana bezgotówkowa',
  ];

  @override
  void initState() {
    super.initState();
    final profile = context.read<CzytellaProvider>().currentUser;
    _nameController = TextEditingController(text: profile?.name ?? '');
    _lastNameController = TextEditingController(text: profile?.lastName ?? '');
    _usernameController = TextEditingController(text: profile?.username ?? '');
    _avatarUrlController = TextEditingController(text: profile?.avatarUrl ?? '');
    _cityController = TextEditingController(text: profile?.city ?? '');
    _bioController = TextEditingController(text: profile?.bio ?? '');
    _phoneController = TextEditingController(text: profile?.phone ?? '');

    _savedAddresses = List<DeliveryAddress>.from(profile?.savedAddresses ?? const []);
    _preferredDeliveryMethod = profile?.preferredDeliveryMethod;
    _preferredPaymentMethod = profile?.preferredPaymentMethod;

    _sellerType = profile?.sellerType ?? 'private';
    _sellerFullNameController =
        TextEditingController(text: profile?.sellerFullName ?? '');
    _sellerDisplayNameController =
        TextEditingController(text: profile?.sellerDisplayName ?? '');
    _sellerEmailController =
        TextEditingController(text: profile?.sellerEmail ?? profile?.email ?? '');
    _sellerPhoneController =
        TextEditingController(text: profile?.sellerPhone ?? profile?.phone ?? '');
    _sellerLocationController =
        TextEditingController(text: profile?.sellerLocation ?? profile?.city ?? '');
    _shippingAddressController =
        TextEditingController(text: profile?.shippingAddress ?? '');
    _bankAccountController =
        TextEditingController(text: profile?.bankAccountNumber ?? '');
    _payoutIdentityVerified = profile?.payoutIdentityVerified ?? false;

    _companyNameController = TextEditingController(text: profile?.companyName ?? '');
    _companyNipController = TextEditingController(text: profile?.companyNip ?? '');
    _companyRegonController = TextEditingController(text: profile?.companyRegon ?? '');
    _companyRegisteredAddressController =
        TextEditingController(text: profile?.companyRegisteredAddress ?? '');
    _companyOperatingAddressController =
        TextEditingController(text: profile?.companyOperatingAddress ?? '');
    _companyRepresentativeController =
        TextEditingController(text: profile?.companyRepresentative ?? '');
    _companyBillingDataController =
        TextEditingController(text: profile?.companyBillingData ?? '');
    _companyBankAccountController =
        TextEditingController(text: profile?.companyBankAccount ?? '');
  }

  void _syncControllersFromProfile(UserProfile? profile) {
    _nameController.text = profile?.name ?? '';
    _lastNameController.text = profile?.lastName ?? '';
    _usernameController.text = profile?.username ?? '';
    _avatarUrlController.text = profile?.avatarUrl ?? '';
    _cityController.text = profile?.city ?? '';
    _bioController.text = profile?.bio ?? '';
    _phoneController.text = profile?.phone ?? '';
    _savedAddresses = List<DeliveryAddress>.from(profile?.savedAddresses ?? const []);
    _preferredDeliveryMethod = profile?.preferredDeliveryMethod;
    _preferredPaymentMethod = profile?.preferredPaymentMethod;
    _sellerType = profile?.sellerType ?? 'private';
    _sellerFullNameController.text = profile?.sellerFullName ?? '';
    _sellerDisplayNameController.text = profile?.sellerDisplayName ?? '';
    _sellerEmailController.text = profile?.sellerEmail ?? profile?.email ?? '';
    _sellerPhoneController.text = profile?.sellerPhone ?? profile?.phone ?? '';
    _sellerLocationController.text = profile?.sellerLocation ?? profile?.city ?? '';
    _shippingAddressController.text = profile?.shippingAddress ?? '';
    _bankAccountController.text = profile?.bankAccountNumber ?? '';
    _payoutIdentityVerified = profile?.payoutIdentityVerified ?? false;
    _companyNameController.text = profile?.companyName ?? '';
    _companyNipController.text = profile?.companyNip ?? '';
    _companyRegonController.text = profile?.companyRegon ?? '';
    _companyRegisteredAddressController.text =
        profile?.companyRegisteredAddress ?? '';
    _companyOperatingAddressController.text =
        profile?.companyOperatingAddress ?? '';
    _companyRepresentativeController.text = profile?.companyRepresentative ?? '';
    _companyBillingDataController.text = profile?.companyBillingData ?? '';
    _companyBankAccountController.text = profile?.companyBankAccount ?? '';
  }

  @override
  void dispose() {
    _nameController.dispose();
    _lastNameController.dispose();
    _usernameController.dispose();
    _avatarUrlController.dispose();
    _cityController.dispose();
    _bioController.dispose();
    _phoneController.dispose();
    _sellerFullNameController.dispose();
    _sellerDisplayNameController.dispose();
    _sellerEmailController.dispose();
    _sellerPhoneController.dispose();
    _sellerLocationController.dispose();
    _shippingAddressController.dispose();
    _bankAccountController.dispose();
    _companyNameController.dispose();
    _companyNipController.dispose();
    _companyRegonController.dispose();
    _companyRegisteredAddressController.dispose();
    _companyOperatingAddressController.dispose();
    _companyRepresentativeController.dispose();
    _companyBillingDataController.dispose();
    _companyBankAccountController.dispose();
    super.dispose();
  }

  Future<ImageSource?> _chooseAvatarSource() async {
    final supportsCamera = !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS);
    if (!supportsCamera) {
      return ImageSource.gallery;
    }

    return showModalBottomSheet<ImageSource>(
      context: context,
      showDragHandle: true,
      builder: (sheetCtx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Wybierz z galerii lub plików'),
              onTap: () => Navigator.pop(sheetCtx, ImageSource.gallery),
            ),
            ListTile(
              leading: const Icon(Icons.camera_alt_outlined),
              title: const Text('Zrób zdjęcie aparatem'),
              onTap: () => Navigator.pop(sheetCtx, ImageSource.camera),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Future<void> _pickAndUploadAvatar(UserProfile profile) async {
    if (_isUploadingAvatar) return;

    final source = await _chooseAvatarSource();
    if (source == null || !mounted) return;

    try {
      final picked = await _avatarPicker.pickImage(
        source: source,
        maxWidth: 512,
        maxHeight: 512,
        imageQuality: 85,
      );
      if (picked == null || !mounted) return;

      setState(() => _isUploadingAvatar = true);

      final bytes = await picked.readAsBytes();
      final result = await ApiService.uploadCoverImage(
        bytes: bytes,
        filename: picked.name.isNotEmpty ? picked.name : 'avatar.jpg',
        userId: profile.id,
        mimeType: picked.mimeType,
      );

      if (!mounted) return;

      if (result['success'] == true && result['url'] is String) {
        final uploadedUrl = (result['url'] as String).trim();
        _avatarUrlController.text = uploadedUrl;
        await context.read<CzytellaProvider>().updateProfile(
              avatarUrl: uploadedUrl,
            );
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Awatar został zapisany.'),
            backgroundColor: Color(0xFFE4002B),
            behavior: SnackBarBehavior.floating,
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              (result['error'] as String?) ??
                  'Nie udało się przesłać awatara.',
            ),
            backgroundColor: Theme.of(context).colorScheme.error,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Nie udało się wybrać zdjęcia: $e'),
          backgroundColor: Theme.of(context).colorScheme.error,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isUploadingAvatar = false);
      }
    }
  }

  Widget _buildAvatarInitials(UserProfile profile, ThemeData theme) {
    return Text(
      profile.initials,
      style: TextStyle(
        fontSize: 26,
        fontWeight: FontWeight.bold,
        color: theme.colorScheme.primary,
      ),
    );
  }

  Future<void> _saveChanges() async {
    final name = _nameController.text.trim();
    final city = _cityController.text.trim();
    final bio = _bioController.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Imię nie może być puste.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final modResult = ContentFilterService.checkFields([
      name,
      _lastNameController.text.trim(),
      _usernameController.text.trim(),
      city,
      bio,
      _sellerDisplayNameController.text.trim(),
      _companyNameController.text.trim(),
    ]);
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
      lastName: _lastNameController.text.trim(),
      username: _usernameController.text.trim(),
      avatarUrl: _avatarUrlController.text.trim(),
      city: city.isNotEmpty ? city : null,
      bio: bio,
      phone: _phoneController.text.trim(),
      shippingAddress: _shippingAddressController.text.trim(),
      bankAccountNumber: _bankAccountController.text.trim(),
      payoutIdentityVerified: _payoutIdentityVerified,
      savedAddresses: _savedAddresses,
      preferredDeliveryMethod: _preferredDeliveryMethod,
      preferredPaymentMethod: _preferredPaymentMethod,
      sellerType: _sellerType,
      sellerFullName: _sellerFullNameController.text.trim(),
      sellerDisplayName: _sellerDisplayNameController.text.trim(),
      sellerEmail: _sellerEmailController.text.trim(),
      sellerPhone: _sellerPhoneController.text.trim(),
      sellerLocation: _sellerLocationController.text.trim(),
      companyName: _companyNameController.text.trim(),
      companyNip: _companyNipController.text.trim(),
      companyRegon: _companyRegonController.text.trim(),
      companyRegisteredAddress: _companyRegisteredAddressController.text.trim(),
      companyOperatingAddress: _companyOperatingAddressController.text.trim(),
      companyRepresentative: _companyRepresentativeController.text.trim(),
      companyBillingData: _companyBillingDataController.text.trim(),
      companyBankAccount: _companyBankAccountController.text.trim(),
    );
    if (!mounted) return;
    setState(() => _isEditing = false);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Profil został pomyślnie zaktualizowany i zapisany w chmurze!'),
        backgroundColor: Color(0xFFE4002B),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _showAddressDialog({DeliveryAddress? existing, int? index}) async {
    final profile = context.read<CzytellaProvider>().currentUser;
    final labelCtrl = TextEditingController(text: existing?.label ?? 'Dom');
    final recipientCtrl = TextEditingController(
      text: existing?.recipientName ??
          '${_nameController.text} ${_lastNameController.text}'.trim(),
    );
    final phoneCtrl =
        TextEditingController(text: existing?.phone ?? _phoneController.text);
    final emailCtrl =
        TextEditingController(text: existing?.email ?? profile?.email ?? '');
    final countryCtrl = TextEditingController(text: existing?.country ?? 'Polska');
    final cityCtrl =
        TextEditingController(text: existing?.city ?? _cityController.text);
    final postalCtrl = TextEditingController(text: existing?.postalCode ?? '');
    final streetCtrl = TextEditingController(text: existing?.streetAndNumber ?? '');
    final aptCtrl = TextEditingController(text: existing?.apartmentNumber ?? '');
    bool isDefault = existing?.isDefault ?? _savedAddresses.isEmpty;

    final result = await showDialog<DeliveryAddress>(
      context: context,
      builder: (dCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(existing == null ? 'Dodaj adres dostawy' : 'Edytuj adres dostawy'),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: labelCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Etykieta (np. Dom, Praca)',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: recipientCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Imię i nazwisko odbiorcy *',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: phoneCtrl,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(
                      labelText: 'Numer telefonu',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: emailCtrl,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(
                      labelText: 'E-mail *',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: countryCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Kraj *',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: cityCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Miasto *',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: postalCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Kod pocztowy *',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        flex: 2,
                        child: TextField(
                          controller: streetCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Ulica i nr budynku *',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: aptCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Nr lokalu',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    value: isDefault,
                    onChanged: (v) => setDialogState(() => isDefault = v ?? false),
                    title: const Text('Ustaw jako domyślny adres dostawy',
                        style: TextStyle(fontSize: 12.5)),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dCtx),
              child: const Text('Anuluj'),
            ),
            FilledButton(
              onPressed: () {
                if (recipientCtrl.text.trim().isEmpty ||
                    emailCtrl.text.trim().isEmpty ||
                    countryCtrl.text.trim().isEmpty ||
                    cityCtrl.text.trim().isEmpty ||
                    postalCtrl.text.trim().isEmpty ||
                    streetCtrl.text.trim().isEmpty) {
                  ScaffoldMessenger.of(ctx).showSnackBar(
                    const SnackBar(
                      content: Text('Uzupełnij wymagane pola adresu (*).'),
                      behavior: SnackBarBehavior.floating,
                    ),
                  );
                  return;
                }
                Navigator.pop(
                  dCtx,
                  DeliveryAddress(
                    id: existing?.id ??
                        'addr_${DateTime.now().millisecondsSinceEpoch}',
                    label: labelCtrl.text.trim().isNotEmpty
                        ? labelCtrl.text.trim()
                        : 'Adres',
                    recipientName: recipientCtrl.text.trim(),
                    phone: phoneCtrl.text.trim(),
                    email: emailCtrl.text.trim(),
                    country: countryCtrl.text.trim(),
                    city: cityCtrl.text.trim(),
                    postalCode: postalCtrl.text.trim(),
                    streetAndNumber: streetCtrl.text.trim(),
                    apartmentNumber: aptCtrl.text.trim().isNotEmpty
                        ? aptCtrl.text.trim()
                        : null,
                    isDefault: isDefault,
                  ),
                );
              },
              child: const Text('Zapisz adres'),
            ),
          ],
        ),
      ),
    );

    if (result != null && mounted) {
      setState(() {
        if (result.isDefault) {
          _savedAddresses = _savedAddresses
              .map((a) => a.copyWith(isDefault: false))
              .toList();
        }
        if (index != null) {
          _savedAddresses[index] = result;
        } else {
          _savedAddresses.add(result);
        }
      });
    }
  }

  Future<void> _showTwoFactorDialog(UserProfile profile) async {
    if (profile.twoFactorEnabled) {
      await _showDisableTwoFactorDialog(profile);
    } else {
      await _showEnableTwoFactorDialog(profile);
    }
  }

  Future<void> _showEnableTwoFactorDialog(UserProfile profile) async {
    final passwordCtrl = TextEditingController();
    final codeCtrl = TextEditingController();
    bool obscurePassword = true;
    bool isLoading = false;
    String? errorText;
    String? secret;
    String? qrCodeDataUrl;
    bool secretCopied = false;

    final enabled = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final theme = Theme.of(ctx);
          final isDark = theme.brightness == Brightness.dark;
          Uint8List? qrBytes;
          if (qrCodeDataUrl != null && qrCodeDataUrl!.contains(',')) {
            try {
              qrBytes = base64Decode(qrCodeDataUrl!.split(',').last);
            } catch (_) {
              qrBytes = null;
            }
          }

          return AlertDialog(
            shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
            title: const Row(
              children: [
                Icon(Icons.security_rounded, color: Color(0xFFE4002B)),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Weryfikacja dwuetapowa (2FA)',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            content: SizedBox(
              width: 420,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Zabezpiecz konto ${profile.email} kodami jednorazowymi z aplikacji Google Authenticator.',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: isDark
                            ? Colors.grey.shade400
                            : Colors.grey.shade700,
                      ),
                    ),
                    const SizedBox(height: 14),
                    if (secret == null) ...[
                      TextField(
                        controller: passwordCtrl,
                        obscureText: obscurePassword,
                        decoration: InputDecoration(
                          labelText: 'Potwierdź obecne hasło *',
                          border: const OutlineInputBorder(
                              borderRadius: BorderRadius.zero),
                          isDense: true,
                          prefixIcon: const Icon(Icons.lock_outline),
                          suffixIcon: IconButton(
                            icon: Icon(obscurePassword
                                ? Icons.visibility_off_outlined
                                : Icons.visibility_outlined),
                            onPressed: () => setDialogState(
                                () => obscurePassword = !obscurePassword),
                          ),
                        ),
                      ),
                    ] else ...[
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFF1A1A1D)
                              : const Color(0xFFF7F7F8),
                          border: Border.all(
                            color: isDark
                                ? Colors.grey.shade800
                                : const Color(0xFFE2E2E6),
                          ),
                        ),
                        child: Column(
                          children: [
                            const Text(
                              '1. Zeskanuj kod QR w aplikacji Google Authenticator:',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                  fontSize: 12.5, fontWeight: FontWeight.w600),
                            ),
                            const SizedBox(height: 12),
                            if (qrBytes != null)
                              Container(
                                color: Colors.white,
                                padding: const EdgeInsets.all(8),
                                child: Image.memory(
                                  qrBytes,
                                  width: 180,
                                  height: 180,
                                  fit: BoxFit.contain,
                                ),
                              ),
                            const SizedBox(height: 12),
                            const Text(
                              'Lub wpisz klucz ręcznie:',
                              style: TextStyle(fontSize: 11.5),
                            ),
                            const SizedBox(height: 6),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Flexible(
                                  child: SelectableText(
                                    secret!,
                                    style: const TextStyle(
                                      fontFamily: 'monospace',
                                      fontSize: 13,
                                      fontWeight: FontWeight.bold,
                                      letterSpacing: 1.2,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                IconButton(
                                  tooltip: 'Kopiuj klucz',
                                  icon: Icon(
                                    secretCopied
                                        ? Icons.check_rounded
                                        : Icons.copy_rounded,
                                    size: 18,
                                    color: secretCopied
                                        ? Colors.green
                                        : const Color(0xFFE4002B),
                                  ),
                                  onPressed: () async {
                                    await Clipboard.setData(
                                        ClipboardData(text: secret!));
                                    setDialogState(() => secretCopied = true);
                                  },
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      const Text(
                        '2. Wpisz 6-cyfrowy kod wygenerowany w aplikacji:',
                        style: TextStyle(
                            fontSize: 12.5, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: codeCtrl,
                        keyboardType: TextInputType.number,
                        maxLength: 6,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 6,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Kod z Google Authenticator *',
                          hintText: '123456',
                          counterText: '',
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.zero),
                          isDense: true,
                        ),
                      ),
                    ],
                    if (errorText != null) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: isDark
                              ? Colors.red.shade900.withOpacity(0.25)
                              : Colors.red.shade50,
                          border: Border.all(color: Colors.red.shade300),
                        ),
                        child: Text(
                          errorText!,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: isDark
                                ? Colors.red.shade200
                                : Colors.red.shade800,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: isLoading ? null : () => Navigator.of(dCtx).pop(false),
                child: const Text('Anuluj'),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFFE4002B),
                  foregroundColor: Colors.white,
                  shape: const RoundedRectangleBorder(
                      borderRadius: BorderRadius.zero),
                ),
                onPressed: isLoading
                    ? null
                    : () async {
                        final provider = context.read<CzytellaProvider>();
                        if (secret == null) {
                          if (passwordCtrl.text.isEmpty) {
                            setDialogState(
                                () => errorText = 'Podaj obecne hasło.');
                            return;
                          }
                          setDialogState(() {
                            isLoading = true;
                            errorText = null;
                          });
                          final setup = await provider.setupTwoFactor(
                            password: passwordCtrl.text,
                          );
                          if (!ctx.mounted) return;
                          if (setup.success && setup.secret != null) {
                            setDialogState(() {
                              isLoading = false;
                              secret = setup.secret;
                              qrCodeDataUrl = setup.qrCodeDataUrl;
                            });
                          } else {
                            setDialogState(() {
                              isLoading = false;
                              errorText = setup.error ??
                                  'Nie udało się wygenerować klucza 2FA.';
                            });
                          }
                        } else {
                          final code =
                              codeCtrl.text.replaceAll(RegExp(r'\s+'), '');
                          if (code.length != 6) {
                            setDialogState(() => errorText =
                                'Wpisz 6-cyfrowy kod z Google Authenticator.');
                            return;
                          }
                          setDialogState(() {
                            isLoading = true;
                            errorText = null;
                          });
                          final ok = await provider.enableTwoFactor(code: code);
                          if (!ctx.mounted) return;
                          if (ok) {
                            Navigator.of(dCtx).pop(true);
                          } else {
                            setDialogState(() {
                              isLoading = false;
                              errorText = provider.lastAuthError ??
                                  'Nieprawidłowy kod z Google Authenticator.';
                            });
                          }
                        }
                      },
                child: isLoading
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white),
                      )
                    : Text(secret == null ? 'Dalej' : 'Aktywuj 2FA'),
              ),
            ],
          );
        },
      ),
    );

    passwordCtrl.dispose();
    codeCtrl.dispose();

    if (enabled == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Weryfikacja dwuetapowa (Google Authenticator) została włączona.'),
          backgroundColor: Color(0xFF0A0A0B),
        ),
      );
    }
  }

  Future<void> _showDisableTwoFactorDialog(UserProfile profile) async {
    final passwordCtrl = TextEditingController();
    final codeCtrl = TextEditingController();
    bool obscurePassword = true;
    bool isLoading = false;
    String? errorText;

    final disabled = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final theme = Theme.of(ctx);
          final isDark = theme.brightness == Brightness.dark;
          return AlertDialog(
            shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
            title: const Row(
              children: [
                Icon(Icons.no_encryption_gmailerrorred_outlined,
                    color: Color(0xFFE4002B)),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Wyłącz weryfikację 2FA',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            content: SizedBox(
              width: 400,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Aby wyłączyć Google Authenticator dla konta ${profile.email}, podaj obecne hasło oraz aktualny 6-cyfrowy kod z aplikacji.',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: isDark
                            ? Colors.grey.shade400
                            : Colors.grey.shade700,
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: passwordCtrl,
                      obscureText: obscurePassword,
                      decoration: InputDecoration(
                        labelText: 'Obecne hasło *',
                        border: const OutlineInputBorder(
                            borderRadius: BorderRadius.zero),
                        isDense: true,
                        prefixIcon: const Icon(Icons.lock_outline),
                        suffixIcon: IconButton(
                          icon: Icon(obscurePassword
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined),
                          onPressed: () => setDialogState(
                              () => obscurePassword = !obscurePassword),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: codeCtrl,
                      keyboardType: TextInputType.number,
                      maxLength: 6,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 6,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Kod z Google Authenticator *',
                        hintText: '123456',
                        counterText: '',
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.zero),
                        isDense: true,
                      ),
                    ),
                    if (errorText != null) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: isDark
                              ? Colors.red.shade900.withOpacity(0.25)
                              : Colors.red.shade50,
                          border: Border.all(color: Colors.red.shade300),
                        ),
                        child: Text(
                          errorText!,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: isDark
                                ? Colors.red.shade200
                                : Colors.red.shade800,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: isLoading ? null : () => Navigator.of(dCtx).pop(false),
                child: const Text('Anuluj'),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFFE4002B),
                  foregroundColor: Colors.white,
                  shape: const RoundedRectangleBorder(
                      borderRadius: BorderRadius.zero),
                ),
                onPressed: isLoading
                    ? null
                    : () async {
                        if (passwordCtrl.text.isEmpty) {
                          setDialogState(
                              () => errorText = 'Podaj obecne hasło.');
                          return;
                        }
                        final code =
                            codeCtrl.text.replaceAll(RegExp(r'\s+'), '');
                        if (code.length != 6) {
                          setDialogState(() => errorText =
                              'Wpisz 6-cyfrowy kod z Google Authenticator.');
                          return;
                        }
                        setDialogState(() {
                          isLoading = true;
                          errorText = null;
                        });
                        final provider = context.read<CzytellaProvider>();
                        final ok = await provider.disableTwoFactor(
                          password: passwordCtrl.text,
                          code: code,
                        );
                        if (!ctx.mounted) return;
                        if (ok) {
                          Navigator.of(dCtx).pop(true);
                        } else {
                          setDialogState(() {
                            isLoading = false;
                            errorText = provider.lastAuthError ??
                                'Nie udało się wyłączyć 2FA.';
                          });
                        }
                      },
                child: isLoading
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white),
                      )
                    : const Text('Wyłącz 2FA'),
              ),
            ],
          );
        },
      ),
    );

    passwordCtrl.dispose();
    codeCtrl.dispose();

    if (disabled == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Weryfikacja dwuetapowa (2FA) została wyłączona.'),
          backgroundColor: Color(0xFF0A0A0B),
        ),
      );
    }
  }

  Future<void> _showChangePasswordDialog(UserProfile profile) async {
    final currentCtrl = TextEditingController();
    final newCtrl = TextEditingController();
    final confirmCtrl = TextEditingController();
    bool obscureCurrent = true;
    bool obscureNew = true;
    bool obscureConfirm = true;
    bool isSubmitting = false;
    String? errorText;

    final changed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final theme = Theme.of(ctx);
          return AlertDialog(
            shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
            title: const Row(
              children: [
                Icon(Icons.lock_reset_outlined, color: Color(0xFFE4002B)),
                SizedBox(width: 8),
                Text(
                  'Zmiana hasła',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
              ],
            ),
            content: SizedBox(
              width: 400,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Konto: ${profile.email}',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: theme.brightness == Brightness.dark
                            ? Colors.grey.shade400
                            : Colors.grey.shade600,
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: currentCtrl,
                      obscureText: obscureCurrent,
                      decoration: InputDecoration(
                        labelText: 'Obecne hasło *',
                        border: const OutlineInputBorder(
                            borderRadius: BorderRadius.zero),
                        isDense: true,
                        suffixIcon: IconButton(
                          icon: Icon(
                            obscureCurrent
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                            size: 19,
                          ),
                          onPressed: () => setDialogState(
                              () => obscureCurrent = !obscureCurrent),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: newCtrl,
                      obscureText: obscureNew,
                      decoration: InputDecoration(
                        labelText: 'Nowe hasło (min. 6 znaków) *',
                        border: const OutlineInputBorder(
                            borderRadius: BorderRadius.zero),
                        isDense: true,
                        suffixIcon: IconButton(
                          icon: Icon(
                            obscureNew
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                            size: 19,
                          ),
                          onPressed: () =>
                              setDialogState(() => obscureNew = !obscureNew),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: confirmCtrl,
                      obscureText: obscureConfirm,
                      decoration: InputDecoration(
                        labelText: 'Powtórz nowe hasło *',
                        border: const OutlineInputBorder(
                            borderRadius: BorderRadius.zero),
                        isDense: true,
                        suffixIcon: IconButton(
                          icon: Icon(
                            obscureConfirm
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                            size: 19,
                          ),
                          onPressed: () => setDialogState(
                              () => obscureConfirm = !obscureConfirm),
                        ),
                      ),
                    ),
                    if (errorText != null) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Colors.red.withOpacity(0.08),
                          border: Border.all(color: const Color(0xFFE4002B)),
                        ),
                        child: Text(
                          errorText!,
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: Color(0xFFE4002B),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: isSubmitting ? null : () => Navigator.pop(dCtx, false),
                child: const Text('Anuluj'),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFFE4002B),
                  shape: const RoundedRectangleBorder(
                      borderRadius: BorderRadius.zero),
                ),
                onPressed: isSubmitting
                    ? null
                    : () async {
                        final cur = currentCtrl.text;
                        final next = newCtrl.text;
                        final confirm = confirmCtrl.text;
                        if (cur.isEmpty) {
                          setDialogState(
                              () => errorText = 'Podaj obecne hasło.');
                          return;
                        }
                        if (next.length < 6) {
                          setDialogState(() => errorText =
                              'Nowe hasło musi mieć minimum 6 znaków.');
                          return;
                        }
                        if (next != confirm) {
                          setDialogState(() => errorText =
                              'Nowe hasła nie są identyczne.');
                          return;
                        }
                        if (cur == next) {
                          setDialogState(() => errorText =
                              'Nowe hasło musi różnić się od obecnego.');
                          return;
                        }

                        setDialogState(() {
                          isSubmitting = true;
                          errorText = null;
                        });
                        final provider = context.read<CzytellaProvider>();
                        final ok = await provider.changePassword(
                          currentPassword: cur,
                          newPassword: next,
                        );
                        if (!dCtx.mounted) return;
                        if (ok) {
                          Navigator.pop(dCtx, true);
                        } else {
                          setDialogState(() {
                            isSubmitting = false;
                            errorText = provider.lastAuthError ??
                                'Nie udało się zmienić hasła.';
                          });
                        }
                      },
                child: isSubmitting
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white),
                      )
                    : const Text('Zapisz nowe hasło'),
              ),
            ],
          );
        },
      ),
    );

    currentCtrl.dispose();
    newCtrl.dispose();
    confirmCtrl.dispose();

    if (changed == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Hasło zostało pomyślnie zmienione.'),
          backgroundColor: Color(0xFF0A0A0B),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  String _formatLoginTimestamp(DateTime dt) {
    final d = dt.day.toString().padLeft(2, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final y = dt.year.toString();
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return '$d.$m.$y, $hh:$mm';
  }

  Future<void> _showLoginHistoryDialog(UserProfile profile) async {
    final provider = context.read<CzytellaProvider>();
    Future<List<LoginHistoryEntry>> historyFuture =
        provider.fetchLoginHistory();

    await showDialog<void>(
      context: context,
      builder: (dCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final theme = Theme.of(ctx);
          final isDark = theme.brightness == Brightness.dark;
          return Dialog(
            shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: 480,
                maxHeight: MediaQuery.of(ctx).size.height * 0.78,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    color: isDark
                        ? const Color(0xFF141416)
                        : const Color(0xFF0A0A0B),
                    padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
                    child: Row(
                      children: [
                        const Icon(Icons.history_rounded,
                            color: Color(0xFFE4002B), size: 22),
                        const SizedBox(width: 8),
                        const Expanded(
                          child: Text(
                            'Historia logowania',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Odśwież',
                          icon: const Icon(Icons.refresh, color: Colors.white),
                          onPressed: () {
                            setDialogState(() {
                              historyFuture = provider.fetchLoginHistory();
                            });
                          },
                        ),
                        IconButton(
                          tooltip: 'Zamknij',
                          icon: const Icon(Icons.close, color: Colors.white),
                          onPressed: () => Navigator.pop(dCtx),
                        ),
                      ],
                    ),
                  ),
                  Flexible(
                    child: FutureBuilder<List<LoginHistoryEntry>>(
                      future: historyFuture,
                      builder: (context, snapshot) {
                        if (snapshot.connectionState ==
                            ConnectionState.waiting) {
                          return const Padding(
                            padding: EdgeInsets.all(32),
                            child: Center(child: CircularProgressIndicator()),
                          );
                        }
                        final items = snapshot.data ?? const [];
                        if (items.isEmpty) {
                          return Padding(
                            padding: const EdgeInsets.all(28),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.security_outlined,
                                    size: 40, color: Colors.grey.shade500),
                                const SizedBox(height: 10),
                                const Text(
                                  'Brak zapisanych logowań dla tego konta.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(fontWeight: FontWeight.w600),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Kolejne logowania dla ${profile.email} pojawią się tutaj automatycznie.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Colors.grey.shade600,
                                  ),
                                ),
                              ],
                            ),
                          );
                        }
                        return ListView.separated(
                          shrinkWrap: true,
                          padding: const EdgeInsets.all(14),
                          itemCount: items.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 8),
                          itemBuilder: (_, index) {
                            final entry = items[index];
                            final ok = entry.isSuccess;
                            final statusColor = ok
                                ? (isDark
                                    ? Colors.green.shade400
                                    : Colors.green.shade800)
                                : const Color(0xFFE4002B);
                            return Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: isDark
                                    ? theme.colorScheme.surfaceContainer
                                    : const Color(0xFFF9FAF8),
                                border: Border.all(
                                  color: isDark
                                      ? Colors.grey.shade800
                                      : Colors.grey.shade300,
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 7, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: statusColor.withOpacity(0.12),
                                          border: Border.all(
                                              color:
                                                  statusColor.withOpacity(0.5)),
                                        ),
                                        child: Text(
                                          ok
                                              ? 'Udane logowanie'
                                              : 'Nieudana próba',
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.bold,
                                            color: statusColor,
                                          ),
                                        ),
                                      ),
                                      const Spacer(),
                                      Text(
                                        _formatLoginTimestamp(entry.createdAt),
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          color: Colors.grey.shade600,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  Row(
                                    children: [
                                      Icon(Icons.devices_outlined,
                                          size: 15,
                                          color: Colors.grey.shade600),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: Text(
                                          entry.deviceLabel,
                                          style: const TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Row(
                                    children: [
                                      Icon(Icons.public_outlined,
                                          size: 14,
                                          color: Colors.grey.shade500),
                                      const SizedBox(width: 6),
                                      Text(
                                        'IP: ${entry.ipAddress}',
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          color: Colors.grey.shade600,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            );
                          },
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          );
        },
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
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.zero),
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
    final isDark = theme.brightness == Brightness.dark;
    const panelFonts = [
      'Plus Jakarta Sans',
      'Inter',
      'Segoe UI',
      'Roboto',
      'Helvetica Neue',
      'Arial',
      'sans-serif',
    ];
    final panelInk = isDark ? const Color(0xFFF1F6F1) : const Color(0xFF152218);
    final panelSubInk = isDark ? const Color(0xFFB5C4B6) : const Color(0xFF475748);
    final panelTheme = theme.copyWith(
      textTheme: theme.textTheme.apply(
        fontFamilyFallback: panelFonts,
        bodyColor: panelInk,
        displayColor: panelInk,
      ),
      inputDecorationTheme: theme.inputDecorationTheme.copyWith(
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        labelStyle: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w500,
          color: panelSubInk,
          fontFamilyFallback: panelFonts,
        ),
        floatingLabelStyle: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: isDark ? const Color(0xFFE4002B) : const Color(0xFFE4002B),
          fontFamilyFallback: panelFonts,
        ),
        hintStyle: TextStyle(
          fontSize: 13.5,
          color: panelSubInk.withOpacity(0.75),
          fontFamilyFallback: panelFonts,
        ),
      ),
    );

    return Theme(
      data: panelTheme,
      child: DefaultTextStyle.merge(
        style: TextStyle(
          fontFamilyFallback: panelFonts,
          letterSpacing: 0.12,
          height: 1.35,
          color: panelInk,
        ),
        child: Dialog(
      insetPadding: EdgeInsets.symmetric(
        horizontal: MediaQuery.sizeOf(context).width < 600 ? 12 : 40,
        vertical: 20,
      ),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
      elevation: 0,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 520,
          maxHeight: MediaQuery.of(context).size.height * 0.9,
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.zero,
          child: Material(
            color: theme.scaffoldBackgroundColor,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  color: isDark
                      ? const Color(0xFF141416)
                      : const Color(0xFF0A0A0B),
                  padding: const EdgeInsets.fromLTRB(20, 8, 8, 8),
                  child: Row(
                    children: [
                      const Icon(Icons.account_circle_outlined,
                          color: Color(0xFFE4002B), size: 24),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          'Panel czytelnika',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                            color: Colors.white,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.close, color: Colors.white),
                        tooltip: 'Zamknij',
                      ),
                    ],
                  ),
                ),
                Flexible(
                  child: SingleChildScrollView(
                    padding: EdgeInsets.fromLTRB(
                      MediaQuery.sizeOf(context).width < 600 ? 14 : 20,
                      18,
                      MediaQuery.sizeOf(context).width < 600 ? 14 : 20,
                      20,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                  // Profile Header with Avatar & Details
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Tooltip(
                        message: 'Zmień awatar',
                        child: InkWell(
                          borderRadius: BorderRadius.zero,
                          onTap: _isUploadingAvatar
                              ? null
                              : () => _pickAndUploadAvatar(profile),
                          child: Stack(
                            clipBehavior: Clip.none,
                            children: [
                              CircleAvatar(
                                radius: 36,
                                backgroundColor:
                                    theme.brightness == Brightness.dark
                                        ? theme.colorScheme.primaryContainer
                                        : const Color(0xFFFCE8EC),
                                child: Builder(
                                  builder: (_) {
                                    final avatarUrl =
                                        ApiService.resolveImageUrl(
                                            profile.avatarUrl);
                                    if (avatarUrl == null) {
                                      return _buildAvatarInitials(
                                          profile, theme);
                                    }
                                    return ClipOval(
                                      child: Image.network(
                                        avatarUrl,
                                        width: 72,
                                        height: 72,
                                        fit: BoxFit.cover,
                                        errorBuilder: (_, __, ___) =>
                                            _buildAvatarInitials(
                                                profile, theme),
                                      ),
                                    );
                                  },
                                ),
                              ),
                              if (_isUploadingAvatar)
                                Positioned.fill(
                                  child: Container(
                                    decoration: BoxDecoration(
                                      color: Colors.black.withOpacity(0.45),
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Center(
                                      child: SizedBox(
                                        width: 24,
                                        height: 24,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2.5,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                  ),
                                )
                              else
                                Positioned(
                                  right: -2,
                                  bottom: -2,
                                  child: Container(
                                    width: 24,
                                    height: 24,
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFE4002B),
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: theme.scaffoldBackgroundColor,
                                        width: 2,
                                      ),
                                    ),
                                    child: const Icon(
                                      Icons.camera_alt_rounded,
                                      size: 13,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                            ],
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
                                      color: const Color(0xFFE4002B).withOpacity(0.18),
                                      borderRadius: BorderRadius.zero,
                                      border: Border.all(
                                          color: const Color(0xFFE4002B), width: 1.2),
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
                                    borderRadius: BorderRadius.zero,
                                    border: Border.all(
                                        color: theme.brightness == Brightness.dark
                                            ? Colors.green.shade800
                                            : const Color(0xFFE4002B)),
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
                                    borderRadius: BorderRadius.zero,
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
                        borderRadius: BorderRadius.zero,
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
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final isNarrow = constraints.maxWidth < 430;
                        return Container(
                          padding: EdgeInsets.all(isNarrow ? 12 : 16),
                          decoration: BoxDecoration(
                            color: theme.brightness == Brightness.dark
                                ? theme.colorScheme.surfaceContainer
                                : const Color(0xFFF6F8F5),
                            borderRadius: BorderRadius.zero,
                            border: Border.all(
                                color: theme.brightness == Brightness.dark
                                    ? Colors.grey.shade700
                                    : Colors.grey.shade300),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              // ── 1. Dane podstawowe użytkownika ──────────────
                              _buildCollapsibleSection(
                                theme: theme,
                                isDark: isDark,
                                title: '1. Dane podstawowe użytkownika',
                                isExpanded: _section1Expanded,
                                onToggle: () => setState(
                                    () => _section1Expanded = !_section1Expanded),
                                children: [
                                  _buildResponsivePair(
                                    isNarrow,
                                    TextFormField(
                                      controller: _nameController,
                                      decoration: const InputDecoration(
                                        labelText: 'Imię *',
                                        border: OutlineInputBorder(),
                                        isDense: true,
                                      ),
                                    ),
                                    TextFormField(
                                      controller: _lastNameController,
                                      decoration: const InputDecoration(
                                        labelText: 'Nazwisko (opcjonalnie)',
                                        border: OutlineInputBorder(),
                                        isDense: true,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  TextFormField(
                                    initialValue: profile.email,
                                    readOnly: true,
                                    decoration: const InputDecoration(
                                      labelText:
                                          'Adres e-mail * (logowanie i powiadomienia)',
                                      border: OutlineInputBorder(),
                                      isDense: true,
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  _buildResponsivePair(
                                    isNarrow,
                                    TextFormField(
                                      controller: _phoneController,
                                      keyboardType: TextInputType.phone,
                                      decoration: const InputDecoration(
                                        labelText:
                                            'Numer telefonu (weryfikacja SMS)',
                                        border: OutlineInputBorder(),
                                        isDense: true,
                                      ),
                                    ),
                                    TextFormField(
                                      controller: _usernameController,
                                      decoration: const InputDecoration(
                                        labelText: 'Login / nazwa użytkownika',
                                        border: OutlineInputBorder(),
                                        isDense: true,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  TextFormField(
                                    controller: _avatarUrlController,
                                    decoration: const InputDecoration(
                                      labelText:
                                          'Zdjęcie profilowe (URL, opcjonalnie)',
                                      border: OutlineInputBorder(),
                                      isDense: true,
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  TextFormField(
                                    controller: _cityController,
                                    decoration: const InputDecoration(
                                      labelText:
                                          'Miasto / Dzielnica (lub Zagranica)',
                                      border: OutlineInputBorder(),
                                      isDense: true,
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  TextFormField(
                                    controller: _bioController,
                                    maxLines: 2,
                                    decoration: const InputDecoration(
                                      labelText: 'Krótki opis o mnie',
                                      border: OutlineInputBorder(),
                                      isDense: true,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Wrap(
                                    spacing: 12,
                                    runSpacing: 4,
                                    alignment: WrapAlignment.spaceBetween,
                                    crossAxisAlignment: WrapCrossAlignment.center,
                                    children: [
                                      Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            'Hasło: ••••••••',
                                            style: TextStyle(
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w500,
                                              color: panelSubInk,
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          TextButton(
                                            style: TextButton.styleFrom(
                                              padding: const EdgeInsets.symmetric(
                                                  horizontal: 8, vertical: 2),
                                              minimumSize: Size.zero,
                                              tapTargetSize:
                                                  MaterialTapTargetSize.shrinkWrap,
                                            ),
                                            onPressed: () =>
                                                _showChangePasswordDialog(profile),
                                            child: const Text(
                                              'Zmień hasło',
                                              style: TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      Text(
                                        'Rejestracja: ${profile.createdAt.day.toString().padLeft(2, '0')}.${profile.createdAt.month.toString().padLeft(2, '0')}.${profile.createdAt.year}',
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w500,
                                          color: panelSubInk,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),

                              // ── 2. Dane kupującego ──────────────────────────
                              _buildCollapsibleSection(
                                theme: theme,
                                isDark: isDark,
                                title: '2. Dane kupującego',
                                isExpanded: _section2Expanded,
                                onToggle: () => setState(
                                    () => _section2Expanded = !_section2Expanded),
                                children: [
                                  Align(
                                    alignment: Alignment.centerRight,
                                    child: TextButton.icon(
                                      onPressed: () => _showAddressDialog(),
                                      icon: const Icon(
                                          Icons.add_location_alt_outlined,
                                          size: 16),
                                      label: const Text(
                                        'Dodaj adres',
                                        style: TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w600),
                                      ),
                                    ),
                                  ),
                                  if (_savedAddresses.isEmpty)
                                    Padding(
                                      padding: const EdgeInsets.only(bottom: 10),
                                      child: Text(
                                        'Brak zapisanych adresów dostawy. Możesz zapisać kilka adresów (np. Dom, Praca).',
                                        style: TextStyle(
                                            fontSize: 12.5, color: panelSubInk),
                                      ),
                                    )
                                  else
                                    ...List.generate(_savedAddresses.length, (i) {
                                      final addr = _savedAddresses[i];
                                      return Card(
                                        margin: const EdgeInsets.only(bottom: 8),
                                        child: ListTile(
                                          dense: true,
                                          title: Text(
                                            '${addr.label}${addr.isDefault ? " (Domyślny)" : ""} — ${addr.recipientName}',
                                            style: const TextStyle(
                                                fontSize: 12.5,
                                                fontWeight: FontWeight.bold),
                                          ),
                                          subtitle: Text(
                                            '${addr.formattedAddress}\nTel: ${addr.phone.isEmpty ? "-" : addr.phone} • ${addr.email}',
                                            style:
                                                const TextStyle(fontSize: 11.5),
                                          ),
                                          isThreeLine: true,
                                          trailing: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              IconButton(
                                                visualDensity:
                                                    VisualDensity.compact,
                                                icon: const Icon(
                                                    Icons.edit_outlined,
                                                    size: 17),
                                                tooltip: 'Edytuj adres',
                                                onPressed: () =>
                                                    _showAddressDialog(
                                                        existing: addr,
                                                        index: i),
                                              ),
                                              IconButton(
                                                visualDensity:
                                                    VisualDensity.compact,
                                                icon: const Icon(
                                                    Icons.delete_outline,
                                                    size: 17),
                                                tooltip: 'Usuń adres',
                                                onPressed: () => setState(() =>
                                                    _savedAddresses.removeAt(i)),
                                              ),
                                            ],
                                          ),
                                        ),
                                      );
                                    }),
                                  const SizedBox(height: 6),
                                  DropdownButtonFormField<String>(
                                    isExpanded: true,
                                    value: _deliveryMethods
                                            .contains(_preferredDeliveryMethod)
                                        ? _preferredDeliveryMethod
                                        : null,
                                    decoration: const InputDecoration(
                                      labelText: 'Preferowana metoda dostawy',
                                      border: OutlineInputBorder(),
                                      isDense: true,
                                    ),
                                    items: _deliveryMethods
                                        .map((m) => DropdownMenuItem(
                                            value: m,
                                            child: Text(m,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                    fontSize: 13))))
                                        .toList(),
                                    onChanged: (val) => setState(
                                        () => _preferredDeliveryMethod = val),
                                  ),
                                  const SizedBox(height: 10),
                                  DropdownButtonFormField<String>(
                                    isExpanded: true,
                                    value: _paymentMethods
                                            .contains(_preferredPaymentMethod)
                                        ? _preferredPaymentMethod
                                        : null,
                                    decoration: const InputDecoration(
                                      labelText: 'Preferowana metoda płatności',
                                      border: OutlineInputBorder(),
                                      isDense: true,
                                    ),
                                    items: _paymentMethods
                                        .map((m) => DropdownMenuItem(
                                            value: m,
                                            child: Text(m,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                    fontSize: 13))))
                                        .toList(),
                                    onChanged: (val) => setState(
                                        () => _preferredPaymentMethod = val),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),

                              // ── 3. Dane sprzedającego ───────────────────────
                              _buildCollapsibleSection(
                                theme: theme,
                                isDark: isDark,
                                title: '3. Dane sprzedającego',
                                isExpanded: _section3Expanded,
                                onToggle: () => setState(
                                    () => _section3Expanded = !_section3Expanded),
                                children: [
                                  _buildSellerTypeHeader(
                                      constraints.maxWidth < 480),
                                  const SizedBox(height: 10),
                                  if (_sellerType != 'business') ...[
                                    TextFormField(
                                      controller: _sellerFullNameController,
                                      decoration: const InputDecoration(
                                        labelText:
                                            'Imię i nazwisko (do transakcji)',
                                        border: OutlineInputBorder(),
                                        isDense: true,
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    TextFormField(
                                      controller: _sellerDisplayNameController,
                                      decoration: const InputDecoration(
                                        labelText: 'Nazwa wyświetlana profilu',
                                        border: OutlineInputBorder(),
                                        isDense: true,
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    _buildResponsivePair(
                                      isNarrow,
                                      TextFormField(
                                        controller: _sellerEmailController,
                                        keyboardType:
                                            TextInputType.emailAddress,
                                        decoration: const InputDecoration(
                                          labelText: 'Adres e-mail sprzedawcy',
                                          border: OutlineInputBorder(),
                                          isDense: true,
                                        ),
                                      ),
                                      TextFormField(
                                        controller: _sellerPhoneController,
                                        keyboardType: TextInputType.phone,
                                        decoration: const InputDecoration(
                                          labelText:
                                              'Numer telefonu (opcjonalnie)',
                                          border: OutlineInputBorder(),
                                          isDense: true,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    TextFormField(
                                      controller: _sellerLocationController,
                                      decoration: const InputDecoration(
                                        labelText:
                                            'Lokalizacja (miasto lub region)',
                                        border: OutlineInputBorder(),
                                        isDense: true,
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    TextFormField(
                                      controller: _bankAccountController,
                                      decoration: const InputDecoration(
                                        labelText: 'Dane do wypłaty środków',
                                        hintText:
                                            'Rachunek bankowy / operator płatności',
                                        border: OutlineInputBorder(),
                                        isDense: true,
                                      ),
                                    ),
                                  ] else ...[
                                    TextFormField(
                                      controller: _companyNameController,
                                      decoration: const InputDecoration(
                                        labelText: 'Nazwa firmy *',
                                        border: OutlineInputBorder(),
                                        isDense: true,
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    _buildResponsivePair(
                                      isNarrow,
                                      TextFormField(
                                        controller: _companyNipController,
                                        decoration: const InputDecoration(
                                          labelText: 'NIP *',
                                          border: OutlineInputBorder(),
                                          isDense: true,
                                        ),
                                      ),
                                      TextFormField(
                                        controller: _companyRegonController,
                                        decoration: const InputDecoration(
                                          labelText: 'REGON (opcjonalnie)',
                                          border: OutlineInputBorder(),
                                          isDense: true,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    TextFormField(
                                      controller:
                                          _companyRegisteredAddressController,
                                      decoration: const InputDecoration(
                                        labelText: 'Adres siedziby *',
                                        border: OutlineInputBorder(),
                                        isDense: true,
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    TextFormField(
                                      controller:
                                          _companyOperatingAddressController,
                                      decoration: const InputDecoration(
                                        labelText:
                                            'Adres działalności (jeśli inny)',
                                        border: OutlineInputBorder(),
                                        isDense: true,
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    TextFormField(
                                      controller:
                                          _companyRepresentativeController,
                                      decoration: const InputDecoration(
                                        labelText:
                                            'Dane osoby reprezentującej firmę',
                                        border: OutlineInputBorder(),
                                        isDense: true,
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    TextFormField(
                                      controller: _companyBillingDataController,
                                      decoration: const InputDecoration(
                                        labelText: 'Dane do rozliczeń',
                                        border: OutlineInputBorder(),
                                        isDense: true,
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    TextFormField(
                                      controller: _companyBankAccountController,
                                      decoration: const InputDecoration(
                                        labelText:
                                            'Rachunek bankowy / operator płatności',
                                        border: OutlineInputBorder(),
                                        isDense: true,
                                      ),
                                    ),
                                  ],
                                  const SizedBox(height: 8),
                                  CheckboxListTile(
                                    contentPadding: EdgeInsets.zero,
                                    dense: true,
                                    value: _payoutIdentityVerified,
                                    onChanged: (val) => setState(() =>
                                        _payoutIdentityVerified = val ?? false),
                                    title: const Text(
                                      'Dane do weryfikacji tożsamości przez operatora płatności przekazane',
                                      style: TextStyle(fontSize: 12),
                                    ),
                                  ),
                                ],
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
                                      backgroundColor:
                                          theme.colorScheme.primary,
                                    ),
                                    onPressed: _saveChanges,
                                    child: const Text('Zapisz zmiany'),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        );
                      },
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
                          borderRadius: BorderRadius.zero,
                          border: Border.all(
                              color: const Color(0xFFE4002B), width: 1.5),
                        ),
                        child: ListTile(
                          contentPadding:
                              const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                          leading: Container(
                            padding: const EdgeInsets.all(8),
                            decoration: const BoxDecoration(
                              color: Color(0xFFE4002B),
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
                        borderRadius: BorderRadius.zero,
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
                          borderRadius: BorderRadius.zero,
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
                        borderRadius: BorderRadius.zero,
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
                          borderRadius: BorderRadius.zero,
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
                        _syncControllersFromProfile(provider.currentUser);
                        setState(() => _isEditing = true);
                      },
                    ),
                    const SizedBox(height: 10),
                    ListTile(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.zero,
                        side: BorderSide(
                            color: theme.brightness == Brightness.dark
                                ? Colors.grey.shade800
                                : Colors.grey.shade200),
                      ),
                      leading: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: theme.brightness == Brightness.dark
                              ? Colors.red.shade900.withOpacity(0.28)
                              : const Color(0xFFFCE8EC),
                          borderRadius: BorderRadius.zero,
                        ),
                        child: const Icon(Icons.lock_reset_outlined,
                            color: Color(0xFFE4002B)),
                      ),
                      title: const Text('Zmień hasło',
                          style: TextStyle(fontWeight: FontWeight.bold)),
                      subtitle: const Text('Ustaw nowe hasło do swojego konta',
                          style: TextStyle(fontSize: 12)),
                      trailing: const Icon(Icons.arrow_forward_ios_rounded,
                          size: 14),
                      onTap: () => _showChangePasswordDialog(profile),
                    ),
                    const SizedBox(height: 10),
                    ListTile(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.zero,
                        side: BorderSide(
                            color: theme.brightness == Brightness.dark
                                ? Colors.grey.shade800
                                : Colors.grey.shade200),
                      ),
                      leading: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: profile.twoFactorEnabled
                              ? (theme.brightness == Brightness.dark
                                  ? Colors.green.shade900.withOpacity(0.35)
                                  : Colors.green.shade50)
                              : (theme.brightness == Brightness.dark
                                  ? Colors.grey.shade900
                                  : Colors.grey.shade100),
                          borderRadius: BorderRadius.zero,
                        ),
                        child: Icon(
                          profile.twoFactorEnabled
                              ? Icons.verified_user_rounded
                              : Icons.security_rounded,
                          color: profile.twoFactorEnabled
                              ? Colors.green.shade600
                              : const Color(0xFFE4002B),
                        ),
                      ),
                      title: const Text('Weryfikacja dwuetapowa (2FA)',
                          style: TextStyle(fontWeight: FontWeight.bold)),
                      subtitle: Text(
                          profile.twoFactorEnabled
                              ? 'Włączona • Google Authenticator'
                              : 'Wyłączona • Zabezpiecz konto aplikacją Google Authenticator',
                          style: const TextStyle(fontSize: 12)),
                      trailing: const Icon(Icons.arrow_forward_ios_rounded,
                          size: 14),
                      onTap: () => _showTwoFactorDialog(profile),
                    ),
                    const SizedBox(height: 10),
                    ListTile(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.zero,
                        side: BorderSide(
                            color: theme.brightness == Brightness.dark
                                ? Colors.grey.shade800
                                : Colors.grey.shade200),
                      ),
                      leading: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: theme.brightness == Brightness.dark
                              ? Colors.blueGrey.shade900.withOpacity(0.4)
                              : Colors.grey.shade100,
                          borderRadius: BorderRadius.zero,
                        ),
                        child: Icon(Icons.history_rounded,
                            color: theme.brightness == Brightness.dark
                                ? Colors.grey.shade300
                                : const Color(0xFF0A0A0B)),
                      ),
                      title: const Text('Historia logowania',
                          style: TextStyle(fontWeight: FontWeight.bold)),
                      subtitle: const Text(
                          'Sprawdź ostatnie logowania i urządzenia',
                          style: TextStyle(fontSize: 12)),
                      trailing: const Icon(Icons.arrow_forward_ios_rounded,
                          size: 14),
                      onTap: () => _showLoginHistoryDialog(profile),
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
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.gavel_rounded, size: 17),
                      label: Text(
                        'Moje Aukcje (${provider.myParticipatingAuctions.length})',
                        style: const TextStyle(
                            fontSize: 12, fontWeight: FontWeight.bold),
                      ),
                      onPressed: () {
                        Navigator.of(context).pop();
                        BuyerSellerPanelDialog.show(
                          context,
                          initialRole: 0,
                          initialSubTab: 4,
                        );
                      },
                    ),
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
                        borderRadius: BorderRadius.zero,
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
                            backgroundColor: const Color(0xFF0A0A0B),
                            behavior: SnackBarBehavior.floating,
                            elevation: 8,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.zero,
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
              ],
            ),
          ),
        ),
      ),
    ),
    ),
    );
  }

  Widget _buildSellerTypeHeader(bool stackInfoButton) {
    final chips = Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        ChoiceChip(
          label: const Text(
            'Sprzedawca prywatny',
            style: TextStyle(fontSize: 12),
          ),
          selected: _sellerType != 'business',
          onSelected: (_) => setState(() => _sellerType = 'private'),
        ),
        ChoiceChip(
          label: const Text(
            'Sprzedawca firmowy',
            style: TextStyle(fontSize: 12),
          ),
          selected: _sellerType == 'business',
          onSelected: (_) => setState(() => _sellerType = 'business'),
        ),
      ],
    );
    final infoButton = TextButton(
      onPressed: () => TransactionDataInfoDialog.show(context),
      child: const Text(
        'Info o danych',
        style: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
        ),
      ),
    );

    if (stackInfoButton) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          chips,
          const SizedBox(height: 4),
          infoButton,
        ],
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(child: chips),
        const SizedBox(width: 8),
        infoButton,
      ],
    );
  }

  Widget _buildCollapsibleSection({
    required ThemeData theme,
    required bool isDark,
    required String title,
    required bool isExpanded,
    required VoidCallback onToggle,
    required List<Widget> children,
  }) {
    final borderColor =
        isDark ? Colors.grey.shade700 : Colors.grey.shade300;
    final headerBg = isDark
        ? theme.colorScheme.surfaceContainerHigh
        : Colors.white;
    return Container(
      decoration: BoxDecoration(
        color: headerBg,
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: onToggle,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.15,
                        color: isDark
                            ? const Color(0xFFE4002B)
                            : theme.colorScheme.primary,
                      ),
                    ),
                  ),
                  Icon(
                    isExpanded
                        ? Icons.keyboard_arrow_up
                        : Icons.keyboard_arrow_down,
                    color: isDark
                        ? const Color(0xFFE4002B)
                        : theme.colorScheme.primary,
                  ),
                ],
              ),
            ),
          ),
          if (isExpanded) ...[
            Divider(height: 1, thickness: 1, color: borderColor),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: children,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildResponsivePair(bool isNarrow, Widget first, Widget second) {
    if (isNarrow) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          first,
          const SizedBox(height: 10),
          second,
        ],
      );
    }
    return Row(
      children: [
        Expanded(child: first),
        const SizedBox(width: 8),
        Expanded(child: second),
      ],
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
        borderRadius: BorderRadius.zero,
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
