import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:czytella/models/book.dart';
import 'package:czytella/models/listing.dart';
import 'package:czytella/widgets/exchange_preferences_input.dart';

void main() {
  testWidgets(
      'ExchangePreferencesInput is unchecked and empty by default, toggles text on check/uncheck',
      (WidgetTester tester) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ExchangePreferencesInput(controller: controller),
        ),
      ),
    );

    final checkboxFinder = find.byType(Checkbox);
    expect(checkboxFinder, findsOneWidget);
    expect(tester.widget<Checkbox>(checkboxFinder).value, isFalse);
    expect(controller.text, isEmpty);

    // Check the box -> fills default exchange text
    await tester.tap(checkboxFinder);
    await tester.pump();
    expect(tester.widget<Checkbox>(checkboxFinder).value, isTrue);
    expect(controller.text, ExchangePreferencesInput.defaultExchangeText);

    // Uncheck the box -> clears text
    await tester.tap(checkboxFinder);
    await tester.pump();
    expect(tester.widget<Checkbox>(checkboxFinder).value, isFalse);
    expect(controller.text, isEmpty);

    // Typing custom text checks the box; clearing unchecks it
    await tester.enterText(find.byType(TextFormField), 'Na kryminał');
    await tester.pump();
    expect(tester.widget<Checkbox>(checkboxFinder).value, isTrue);

    await tester.enterText(find.byType(TextFormField), '');
    await tester.pump();
    expect(tester.widget<Checkbox>(checkboxFinder).value, isFalse);
  });

  test('Listing.copyWith with clearExchangePreferences clears value', () {
    final listing = Listing(
      id: 'l1',
      book: const Book(
        id: 'b1',
        isbn: '9788300000000',
        title: 'Test',
        author: 'Autor',
      ),
      sellerId: 's1',
      sellerName: 'Sprzedający',
      city: 'Warszawa',
      latitude: 52.2297,
      longitude: 21.0122,
      type: ListingType.both,
      exchangePreferences: 'Chętnie wymienię na inną książkę',
      createdAt: DateTime(2026, 1, 1),
    );

    final cleared = listing.copyWith(clearExchangePreferences: true);
    expect(cleared.exchangePreferences, isNull);
  });
}
