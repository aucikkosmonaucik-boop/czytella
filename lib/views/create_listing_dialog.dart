import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../models/book.dart';
import '../models/listing.dart';
import '../models/order.dart';
import '../providers/czytella_provider.dart';
import '../services/content_filter_service.dart';
import '../services/distance_service.dart';
import '../widgets/cover_image_input.dart';
import '../widgets/exchange_preferences_input.dart';
import 'auth_dialog.dart';

class CreateListingDialog extends StatefulWidget {
  const CreateListingDialog({super.key});

  static Future<void> show(BuildContext context) {
    return showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        alignment: const Alignment(0, -0.25),
        insetPadding: const EdgeInsets.fromLTRB(16, 16, 16, 36),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
        ),
        child: const CreateListingDialog(),
      ),
    );
  }

  @override
  State<CreateListingDialog> createState() => _CreateListingDialogState();
}

class _CreateListingDialogState extends State<CreateListingDialog> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _authorController = TextEditingController();
  final _isbnController = TextEditingController();
  final _coverUrlController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _priceController = TextEditingController();
  final _buyNowPriceController = TextEditingController();
  final _rarityNoteController = TextEditingController();
  final _preferencesController = TextEditingController();
  final _cityController = TextEditingController();
  final _districtController = TextEditingController();
  final _quantityController = TextEditingController(text: '1');
  bool _cityInitialized = false;

  ListingType _type = ListingType.both;
  BookCondition _condition = BookCondition.veryGood;
  double _minBidIncrement = 5.0;
  int _auctionDurationDays = 7;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_cityInitialized) {
      final provider = context.read<CzytellaProvider>();
      _cityController.text =
          provider.currentUser?.city.trim().isNotEmpty == true
              ? provider.currentUser!.city
              : provider.currentCity;
      _cityInitialized = true;
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _authorController.dispose();
    _isbnController.dispose();
    _coverUrlController.dispose();
    _descriptionController.dispose();
    _priceController.dispose();
    _buyNowPriceController.dispose();
    _rarityNoteController.dispose();
    _preferencesController.dispose();
    _cityController.dispose();
    _districtController.dispose();
    _quantityController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<CzytellaProvider>();
    final theme = Theme.of(context);
    final viewInsets = MediaQuery.of(context).viewInsets;
    final viewPadding = MediaQuery.of(context).viewPadding;

    if (provider.isBlocked) {
      return Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.9,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
        child: SafeArea(
          top: false,
          bottom: true,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 24),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.red.shade50,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.block_rounded,
                  size: 40,
                  color: Colors.red,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Konto zablokowane',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: Colors.red.shade800,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Twoje konto zostało zablokowane przez administratora platformy Czytella. Nie możesz dodawać nowych ogłoszeń.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  color: Colors.grey.shade700,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Zamknij'),
              ),
            ],
          ),
        ),
      );
    }

    if (!provider.isAuthenticated) {
      return ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 460,
          maxHeight: MediaQuery.of(context).size.height * 0.84,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
          child: SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Align(
                  alignment: Alignment.topRight,
                  child: IconButton(
                    icon: const Icon(Icons.close),
                    tooltip: 'Zamknij',
                    onPressed: () => Navigator.pop(context),
                  ),
                ),
                const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.green.shade50,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.lock_person_outlined,
                  size: 40,
                  color: Color(0xFFE4002B),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Wymagane logowanie',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: const Color(0xFFE4002B),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Dodawanie ogłoszeń w Czytelli jest dostępne tylko dla zalogowanych użytkowników. Zaloguj się lub załóż darmowe konto, aby móc wymieniać i sprzedawać książki.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  color: Colors.grey.shade700,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF0A0A0B),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  icon: const Icon(Icons.login_rounded),
                  label: const Text(
                    'Zaloguj się lub załóż konto',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  onPressed: () async {
                    final loggedIn = await AuthDialog.show(context);
                    if (loggedIn != true && context.mounted) {
                      Navigator.pop(context);
                    }
                  },
                ),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Anuluj'),
              ),
            ],
          ),
        ),
      ),
    );
    }

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: 600,
        maxHeight: MediaQuery.of(context).size.height * 0.84,
      ),
      child: Padding(
        padding: EdgeInsets.only(
          top: 16,
          left: 20,
          right: 20,
          bottom: viewInsets.bottom > 0
              ? viewInsets.bottom + 16
              : (viewPadding.bottom > 0 ? viewPadding.bottom + 12 : 20),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.green.shade50,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(Icons.campaign, color: Colors.green),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Dodaj nowe ogłoszenie',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close),
                  tooltip: 'Zamknij',
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Flexible(
              child: Form(
                key: _formKey,
                child: SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [

              // Title
              TextFormField(
                controller: _titleController,
                decoration: const InputDecoration(
                  labelText: 'Tytuł książki *',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.title),
                ),
                validator: (val) => (val == null || val.trim().isEmpty)
                    ? 'Podaj tytuł'
                    : ContentFilterService.validateField(val),
              ),
              const SizedBox(height: 12),

              // Author
              TextFormField(
                controller: _authorController,
                decoration: const InputDecoration(
                  labelText: 'Autor *',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.person_outline),
                ),
                validator: (val) => (val == null || val.trim().isEmpty)
                    ? 'Podaj autora'
                    : ContentFilterService.validateField(val),
              ),
              const SizedBox(height: 12),

              // ISBN (Optional)
              TextFormField(
                controller: _isbnController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Numer ISBN (opcjonalnie)',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.qr_code),
                ),
              ),
              const SizedBox(height: 14),

              // Type Selector
              Text('Rodzaj oferty:', style: theme.textTheme.labelMedium),
              const SizedBox(height: 6),
              SegmentedButton<ListingType>(
                showSelectedIcon: false,
                style: const ButtonStyle(
                  padding: WidgetStatePropertyAll(
                    EdgeInsets.symmetric(horizontal: 6),
                  ),
                ),
                segments: const [
                  ButtonSegment(
                    value: ListingType.exchange,
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Wymiana',
                          maxLines: 1,
                          softWrap: false,
                          style: TextStyle(fontSize: 11.5)),
                    ),
                  ),
                  ButtonSegment(
                    value: ListingType.sale,
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Sprzedaż',
                          maxLines: 1,
                          softWrap: false,
                          style: TextStyle(fontSize: 11.5)),
                    ),
                  ),
                  ButtonSegment(
                    value: ListingType.both,
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Obie',
                          maxLines: 1,
                          softWrap: false,
                          style: TextStyle(fontSize: 11.5)),
                    ),
                  ),
                  ButtonSegment(
                    value: ListingType.auction,
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Aukcja',
                          maxLines: 1,
                          softWrap: false,
                          style: TextStyle(fontSize: 11.5)),
                    ),
                  ),
                ],
                selected: {_type},
                onSelectionChanged: (set) {
                  setState(() => _type = set.first);
                },
              ),
              const SizedBox(height: 14),

              // Price (if sale, both, or auction starting price)
              if (_type != ListingType.exchange) ...[
                TextFormField(
                  controller: _priceController,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: _type == ListingType.auction
                        ? 'Cena wywoławcza w PLN *'
                        : 'Cena w PLN *',
                    border: const OutlineInputBorder(),
                    prefixIcon: Icon(_type == ListingType.auction
                        ? Icons.gavel_rounded
                        : Icons.payments_outlined),
                    suffixText: 'zł',
                  ),
                  validator: (val) {
                    if (_type != ListingType.exchange) {
                      if (val == null || val.trim().isEmpty) {
                        return _type == ListingType.auction
                            ? 'Podaj cenę wywoławczą'
                            : 'Podaj cenę sprzedaży';
                      }
                      final parsed = double.tryParse(val.replaceAll(',', '.'));
                      if (parsed == null || parsed <= 0) {
                        return 'Nieprawidłowa kwota';
                      }
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 6),
                ValueListenableBuilder<TextEditingValue>(
                  valueListenable: _priceController,
                  builder: (context, value, _) {
                    final parsed = double.tryParse(value.text.trim().replaceAll(',', '.'));
                    if (parsed != null && parsed > 0) {
                      final fee = MarketplaceOrder.calculatePlatformFee(parsed);
                      final payout = MarketplaceOrder.calculateSellerPayout(parsed);
                      return Text(
                        'Prowizja czytella.pl (5%): ${fee.toStringAsFixed(2)} zł • Otrzymasz po sprzedaży: ${payout.toStringAsFixed(2)} zł',
                        style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
                      );
                    }
                    return Text(
                      'Od każdej sprzedanej książki pobierana jest prowizja 5% na rzecz czytella.pl.',
                      style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                    );
                  },
                ),
                const SizedBox(height: 12),
              ],

              // Auction-specific fields
              if (_type == ListingType.auction) ...[
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<double>(
                        value: _minBidIncrement,
                        decoration: const InputDecoration(
                          labelText: 'Min. postąpienie',
                          border: OutlineInputBorder(),
                        ),
                        items: const [
                          DropdownMenuItem(value: 2.0, child: Text('2 zł')),
                          DropdownMenuItem(value: 5.0, child: Text('5 zł')),
                          DropdownMenuItem(value: 10.0, child: Text('10 zł')),
                          DropdownMenuItem(value: 20.0, child: Text('20 zł')),
                          DropdownMenuItem(value: 50.0, child: Text('50 zł')),
                        ],
                        onChanged: (val) {
                          if (val != null) {
                            setState(() => _minBidIncrement = val);
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: DropdownButtonFormField<int>(
                        value: _auctionDurationDays,
                        decoration: const InputDecoration(
                          labelText: 'Czas trwania',
                          border: OutlineInputBorder(),
                        ),
                        items: const [
                          DropdownMenuItem(value: 1, child: Text('24 godziny')),
                          DropdownMenuItem(value: 3, child: Text('3 dni')),
                          DropdownMenuItem(value: 7, child: Text('7 dni')),
                          DropdownMenuItem(value: 14, child: Text('14 dni')),
                        ],
                        onChanged: (val) {
                          if (val != null) {
                            setState(() => _auctionDurationDays = val);
                          }
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _buyNowPriceController,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'Cena „Kup teraz” (opcjonalnie)',
                    hintText: 'Pozwala zakończyć aukcję natychmiast',
                    border: OutlineInputBorder(),
                    prefixIcon: Icon(Icons.flash_on_outlined),
                    suffixText: 'zł',
                  ),
                  validator: (val) {
                    if (_type == ListingType.auction &&
                        val != null &&
                        val.trim().isNotEmpty) {
                      final buyNow = double.tryParse(val.trim().replaceAll(',', '.'));
                      final start = double.tryParse(
                          _priceController.text.trim().replaceAll(',', '.'));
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
                  controller: _rarityNoteController,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Nota o rzadkości / wydaniu (opcjonalnie)',
                    hintText: 'np. I wydanie z 1968 r., autograf autora, numerowany egzemplarz',
                    border: OutlineInputBorder(),
                    prefixIcon: Icon(Icons.auto_awesome_outlined),
                  ),
                ),
                const SizedBox(height: 12),
              ],

              // Condition dropdown
              DropdownButtonFormField<BookCondition>(
                value: _condition,
                decoration: const InputDecoration(
                  labelText: 'Stan książki',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.grade_outlined),
                ),
                items: BookCondition.values.map((c) {
                  return DropdownMenuItem(
                    value: c,
                    child: Text(c.label),
                  );
                }).toList(),
                onChanged: (val) {
                  if (val != null) setState(() => _condition = val);
                },
              ),
              const SizedBox(height: 12),

              // Quantity
              TextFormField(
                controller: _quantityController,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(
                  labelText: 'Ilość sztuk',
                  hintText: 'np. Dostępne 1 szt.',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.inventory_2_outlined),
                  suffixText: 'szt.',
                ),
                validator: (val) {
                  if (val == null || val.trim().isEmpty) {
                    return 'Podaj ilość sztuk';
                  }
                  final parsed = int.tryParse(val.trim());
                  if (parsed == null || parsed < 1) {
                    return 'Minimalna ilość to 1 szt.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),

              // ── Location Section ──
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: theme.brightness == Brightness.dark
                      ? Colors.green.shade900.withOpacity(0.2)
                      : const Color(0xFFF6F8F5),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                      color: theme.brightness == Brightness.dark
                          ? Colors.green.shade800
                          : Colors.green.shade200),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.location_on,
                            size: 18,
                            color: theme.brightness == Brightness.dark
                                ? Colors.green.shade400
                                : Colors.green.shade800),
                        const SizedBox(width: 6),
                        Text(
                          'Lokalizacja ogłoszenia',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: theme.brightness == Brightness.dark
                                ? Colors.green.shade300
                                : Colors.green.shade900,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),

                    // City input field
                    TextFormField(
                      controller: _cityController,
                      decoration: InputDecoration(
                        labelText: 'Twoje miasto / Miejscowość *',
                        hintText: 'np. Warszawa, Kraków, Wrocław, Gdańsk',
                        border: const OutlineInputBorder(),
                        prefixIcon: const Icon(Icons.location_city),
                        filled: true,
                        fillColor: theme.colorScheme.surface,
                      ),
                      validator: (val) => (val == null || val.trim().isEmpty)
                          ? 'Podaj miasto ogłoszenia'
                          : ContentFilterService.validateField(val),
                      onChanged: (_) => setState(() {}),
                    ),
                    const SizedBox(height: 8),

                    // Quick City selection chips
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          'Warszawa',
                          'Kraków',
                          'Wrocław',
                          'Poznań',
                          'Gdańsk',
                          'Łódź',
                          'Katowice',
                          'Lublin',
                          'Szczecin',
                          DistanceService.foreignCityName,
                        ].map((city) {
                          final isSelected =
                              _cityController.text.trim().toLowerCase() == city.toLowerCase();
                          return Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: ChoiceChip(
                              label: Text(city, style: const TextStyle(fontSize: 12)),
                              selected: isSelected,
                              selectedColor: theme.brightness == Brightness.dark
                                  ? theme.colorScheme.primaryContainer
                                  : const Color(0xFFD6E8D5),
                              onSelected: (_) {
                                setState(() {
                                  _cityController.text = city;
                                });
                              },
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                    const SizedBox(height: 10),

                    // District input field
                    TextFormField(
                      controller: _districtController,
                      decoration: InputDecoration(
                        labelText: _cityController.text.trim().isNotEmpty
                            ? 'Dzielnica / Okolica (${_cityController.text.trim()})'
                            : 'Dzielnica / Okolica (opcjonalnie)',
                        hintText: 'np. Mokotów, Śródmieście, Stare Miasto',
                        border: const OutlineInputBorder(),
                        prefixIcon: const Icon(Icons.place_outlined),
                        filled: true,
                        fillColor: theme.colorScheme.surface,
                      ),
                      validator: ContentFilterService.validateField,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // Photo / Cover URL or upload from disk/camera
              CoverImageInput(
                controller: _coverUrlController,
                labelText: 'Zdjęcie książki / link do okładki (URL, opcjonalnie)',
                hintText: 'https://... (puste = automatyczna okładka po ISBN)',
                validator: ContentFilterService.validateImageUrlField,
              ),
              const SizedBox(height: 12),

              // Book description (optional)
              TextFormField(
                controller: _descriptionController,
                maxLines: 3,
                minLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Opis książki (opcjonalnie)',
                  hintText: 'Krótki opis treści, wydania lub stanu egzemplarza...',
                  border: OutlineInputBorder(),
                  alignLabelWithHint: true,
                ),
                validator: ContentFilterService.validateField,
              ),
              const SizedBox(height: 12),

              // Preferences description
              ExchangePreferencesInput(
                controller: _preferencesController,
                labelText: 'Preferencje wymiany / opis dla czytelników',
                hintText: 'np. Chętnie wymienię na Kinga lub Dukaja',
                maxLines: 2,
                validator: ContentFilterService.validateField,
              ),
              const SizedBox(height: 18),

              // Submit button
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  icon: const Icon(Icons.check),
                  label: const Text('Opublikuj ogłoszenie w Czytelli'),
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  onPressed: () async {
                    if (!provider.isAuthenticated) {
                      final loggedIn = await AuthDialog.show(context);
                      if (loggedIn != true || !context.mounted) {
                        return;
                      }
                    }
                    if (!context.mounted) {
                      return;
                    }
                    if (_formKey.currentState!.validate()) {
                      final title = _titleController.text.trim();
                      final author = _authorController.text.trim();
                      final isbn = _isbnController.text.trim();
                      final price = double.tryParse(
                          _priceController.text.trim().replaceAll(',', '.'));
                      final buyNowPrice = double.tryParse(
                          _buyNowPriceController.text.trim().replaceAll(',', '.'));
                      final rarityNote = _rarityNoteController.text.trim();
                      final city = _cityController.text.trim().isNotEmpty
                          ? _cityController.text.trim()
                          : provider.currentCity;
                      final district = _districtController.text.trim();
                      final prefs = _preferencesController.text.trim();
                      final customCover = _coverUrlController.text.trim();
                      final resolvedCover = customCover.isNotEmpty
                          ? customCover
                          : (isbn.isNotEmpty
                              ? 'https://covers.openlibrary.org/b/isbn/$isbn-M.jpg?default=false'
                              : null);

                      final book = Book(
                        id: 'book_${DateTime.now().millisecondsSinceEpoch}',
                        isbn: isbn.isNotEmpty ? isbn : '9788300000000',
                        title: title,
                        author: author,
                        condition: _condition,
                        coverUrl: resolvedCover,
                        description: _descriptionController.text.trim(),
                      );

                      provider.createDirectListing(
                        book: book,
                        type: _type,
                        price: price,
                        city: city,
                        district: district.isNotEmpty ? district : null,
                        exchangePreferences: prefs.isNotEmpty ? prefs : null,
                        startingPrice: _type == ListingType.auction ? price : null,
                        minBidIncrement: _minBidIncrement,
                        buyNowPrice: _type == ListingType.auction ? buyNowPrice : null,
                        auctionEndsAt: _type == ListingType.auction
                            ? DateTime.now().add(Duration(days: _auctionDurationDays))
                            : null,
                        rarityNote: _type == ListingType.auction && rarityNote.isNotEmpty
                            ? rarityNote
                            : null,
                        quantity:
                            int.tryParse(_quantityController.text.trim()) ?? 1,
                      );

                      if (!context.mounted) {
                        return;
                      }
                      Navigator.pop(context);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content:
                              Text('Pomyślnie dodano ogłoszenie: "$title"!'),
                        ),
                      );
                    }
                  },
                ),
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    ),
          ],
        ),
      ),
    );
  }
}
