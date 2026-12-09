import 'package:czytella/widgets/in_app_notification_banner.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('InAppNotificationBanner renders chat details and handles tap/close',
      (tester) async {
    var tapped = false;
    var closed = false;

    const item = InAppNotificationItem(
      id: 'msg-1',
      title: 'Anna Kowalska',
      subtitle: 'Wiedźmin: Ostatnie życzenie',
      body: 'Cześć, czy książka jest nadal aktualna?',
      conversationId: 'conv-123',
      type: 'chat',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: InAppNotificationBanner(
            item: item,
            onTap: () => tapped = true,
            onClose: () => closed = true,
          ),
        ),
      ),
    );

    expect(find.text('Anna Kowalska'), findsOneWidget);
    expect(find.text('Wiedźmin: Ostatnie życzenie'), findsOneWidget);
    expect(
      find.text('Cześć, czy książka jest nadal aktualna?'),
      findsOneWidget,
    );
    expect(find.text('Czat'), findsOneWidget);

    await tester.tap(find.text('Cześć, czy książka jest nadal aktualna?'));
    await tester.pump();
    expect(tapped, isTrue);

    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pump();
    expect(closed, isTrue);
  });
}
