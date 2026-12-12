import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/book.dart';
import '../models/user_book.dart';
import '../models/wishlist_book.dart';
import '../providers/czytella_provider.dart';
import '../services/content_filter_service.dart';
import 'auth_dialog.dart';
import 'isbn_scanner_view.dart';

class AddBookDialog extends StatefulWidget {
  final bool isWishlist;

  const AddBookDialog({super.key, required this.isWishlist});

  @override
  State<AddBookDialog> createState() => _AddBookDialogState();
}

class _AddBookDialogState extends State<AddBookDialog> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _authorController = TextEditingController();
  final _isbnController = TextEditingController();
  final _priceOrBudgetController = TextEditingController();
  final _buyNowPriceController = TextEditingController();
  final _rarityNoteController = TextEditingController();
  final _notesController = TextEditingController();

  UserBookType _bookType = UserBookType.both;
  BookCondition _condition = BookCondition.veryGood;
  WishlistPriority _priority = WishlistPriority.medium;
  double _minBidIncrement = 5.0;
  int _auctionDurationDays = 7;

  @override
  void dispose() {
    _titleController.dispose();
    _authorController.dispose();
    _isbnController.dispose();
    _priceOrBudgetController.dispose();
    _buyNowPriceController.dispose();
    _rarityNoteController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final provider = context.read<CzytellaProvider>();

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: widget.isWishlist
                          ? Colors.purple.shade50
                          : Colors.teal.shade50,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(
                      widget.isWishlist
                          ? Icons.favorite_border
                          : Icons.auto_stories,
                      color: widget.isWishlist ? Colors.purple : Colors.teal,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.isWishlist
                              ? 'Dodaj do listy życzeń'
                              : 'Dodaj książkę na półkę',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          widget.isWishlist
                              ? 'Zakładka: Książki których szukam'
                              : 'Zakładka: Moje książki na wymianę/sprzedaż',
                          style: TextStyle(
                              fontSize: 11, color: Colors.grey.shade600),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    tooltip: 'Zamknij',
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // Scanner Shortcut Button
              OutlinedButton.icon(
                icon: const Icon(Icons.qr_code_scanner),
                label: const Text('Zeskanuj kod ISBN zamiast wpisywać'),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(44),
                ),
                onPressed: () async {
                  final provider = context.read<CzytellaProvider>();
                  if (!provider.isAuthenticated) {
                    final loggedIn = await AuthDialog.show(context);
                    if (loggedIn != true || !context.mounted) return;
                  }
                  Navigator.pop(context);
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (ctx) => IsbnScannerView(
                        targetMode: widget.isWishlist
                            ? ScannerTargetMode.wishlist
                            : ScannerTargetMode.myBooks,
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 14),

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

              // ISBN
              TextFormField(
                controller: _isbnController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Numer ISBN (opcjonalnie)',
                  hintText: 'np. 9788308064177',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.qr_code),
                ),
              ),
              const SizedBox(height: 14),

              // Fields specific to Tab 1 (Moje książki)
              if (!widget.isWishlist) ...[
                DropdownButtonFormField<BookCondition>(
                  value: _condition,
                  decoration: const InputDecoration(
                    labelText: 'Stan książki',
                    border: OutlineInputBorder(),
                  ),
                  items: BookCondition.values
                      .map((c) => DropdownMenuItem(
                            value: c,
                            child: Text(c.label),
                          ))
                      .toList(),
                  onChanged: (val) {
                    if (val != null) setState(() => _condition = val);
                  },
                ),
                const SizedBox(height: 12),
                SegmentedButton<UserBookType>(
                  showSelectedIcon: false,
                  style: const ButtonStyle(
                    padding: WidgetStatePropertyAll(
                      EdgeInsets.symmetric(horizontal: 6),
                    ),
                  ),
                  segments: const [
                    ButtonSegment(
                      value: UserBookType.forExchange,
                      label: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text('Wymiana',
                            maxLines: 1,
                            softWrap: false,
                            style: TextStyle(fontSize: 11)),
                      ),
                    ),
                    ButtonSegment(
                      value: UserBookType.forSale,
                      label: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text('Sprzedaż',
                            maxLines: 1,
                            softWrap: false,
                            style: TextStyle(fontSize: 11)),
                      ),
                    ),
                    ButtonSegment(
                      value: UserBookType.both,
                      label: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text('Obie opcje',
                            maxLines: 1,
                            softWrap: false,
                            style: TextStyle(fontSize: 11)),
                      ),
                    ),
                    ButtonSegment(
                      value: UserBookType.auction,
                      label: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text('Aukcja',
                            maxLines: 1,
                            softWrap: false,
                            style: TextStyle(fontSize: 11)),
                      ),
                    ),
                  ],
                  selected: {_bookType},
                  onSelectionChanged: (set) {
                    setState(() => _bookType = set.first);
                  },
                ),
                const SizedBox(height: 12),
                if (_bookType != UserBookType.forExchange)
                  TextFormField(
                    controller: _priceOrBudgetController,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: _bookType == UserBookType.auction
                          ? 'Cena wywoławcza w PLN *'
                          : 'Cena w PLN',
                      border: const OutlineInputBorder(),
                      suffixText: 'zł',
                    ),
                    validator: (val) {
                      if (_bookType == UserBookType.auction) {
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
                  ),
                if (_bookType == UserBookType.auction) ...[
                  const SizedBox(height: 12),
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
                            DropdownMenuItem(
                                value: 1, child: Text('24 godziny')),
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
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                      labelText: 'Cena „Kup teraz” (opcjonalnie)',
                      border: OutlineInputBorder(),
                      suffixText: 'zł',
                    ),
                    validator: (val) {
                      if (_bookType == UserBookType.auction &&
                          val != null &&
                          val.trim().isNotEmpty) {
                        final buyNow = double.tryParse(
                            val.trim().replaceAll(',', '.'));
                        final start = double.tryParse(_priceOrBudgetController
                            .text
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
                    controller: _rarityNoteController,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Nota o rzadkości / wydaniu (opcjonalnie)',
                      border: OutlineInputBorder(),
                    ),
                    validator: ContentFilterService.validateField,
                  ),
                ],
              ],

              // Fields specific to Tab 2 (Wishlist)
              if (widget.isWishlist) ...[
                DropdownButtonFormField<WishlistPriority>(
                  value: _priority,
                  decoration: const InputDecoration(
                    labelText: 'Priorytet poszukiwania',
                    border: OutlineInputBorder(),
                  ),
                  items: WishlistPriority.values
                      .map((p) => DropdownMenuItem(
                            value: p,
                            child: Text(p.label),
                          ))
                      .toList(),
                  onChanged: (val) {
                    if (val != null) setState(() => _priority = val);
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _priceOrBudgetController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Maksymalny budżet (opcjonalnie)',
                    border: OutlineInputBorder(),
                    suffixText: 'zł',
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _notesController,
                  decoration: const InputDecoration(
                    labelText: 'Notatki (np. wydanie, stan)',
                    border: OutlineInputBorder(),
                  ),
                  validator: ContentFilterService.validateField,
                ),
              ],
              const SizedBox(height: 18),

              // Submit Button
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  icon: const Icon(Icons.check),
                  label: Text(
                    widget.isWishlist
                        ? 'Zapisz na liście życzeń'
                        : 'Zapisz na mojej półce',
                  ),
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  onPressed: () {
                    if (_formKey.currentState!.validate()) {
                      final title = _titleController.text.trim();
                      final author = _authorController.text.trim();
                      final isbn = _isbnController.text.trim();
                      final amount = double.tryParse(
                          _priceOrBudgetController.text
                              .trim()
                              .replaceAll(',', '.'));
                      final buyNow = _bookType == UserBookType.auction &&
                              _buyNowPriceController.text.trim().isNotEmpty
                          ? double.tryParse(_buyNowPriceController.text
                              .trim()
                              .replaceAll(',', '.'))
                          : null;
                      final rarityNote = _rarityNoteController.text.trim();
                      final notes = _notesController.text.trim();

                      final coverUrl = isbn.isNotEmpty
                          ? 'https://covers.openlibrary.org/b/isbn/$isbn-M.jpg'
                          : null;

                      if (widget.isWishlist) {
                        provider.addWishlistBook(
                          WishlistBook(
                            id: 'w_${DateTime.now().millisecondsSinceEpoch}',
                            isbn: isbn.isNotEmpty ? isbn : null,
                            title: title,
                            author: author,
                            coverUrl: coverUrl,
                            maxBudget: amount,
                            notes: notes.isNotEmpty ? notes : null,
                            priority: _priority,
                          ),
                        );
                      } else {
                        provider.addUserBook(
                          UserBook(
                            id: 'ub_${DateTime.now().millisecondsSinceEpoch}',
                            book: Book(
                              id: 'b_${DateTime.now().millisecondsSinceEpoch}',
                              isbn: isbn.isNotEmpty ? isbn : '9788300000000',
                              title: title,
                              author: author,
                              condition: _condition,
                              coverUrl: coverUrl,
                            ),
                            type: _bookType,
                            price: _bookType == UserBookType.forExchange
                                ? null
                                : amount,
                            minBidIncrement: _bookType == UserBookType.auction
                                ? _minBidIncrement
                                : 5.0,
                            buyNowPrice: _bookType == UserBookType.auction
                                ? buyNow
                                : null,
                            auctionDurationDays:
                                _bookType == UserBookType.auction
                                    ? _auctionDurationDays
                                    : 7,
                            rarityNote: _bookType == UserBookType.auction &&
                                    rarityNote.isNotEmpty
                                ? rarityNote
                                : null,
                          ),
                        );
                      }

                      Navigator.pop(context);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            'Pomyślnie dodano: "$title" do ${widget.isWishlist ? "listy życzeń!" : "Twojej półki!"}',
                          ),
                        ),
                      );
                    }
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
