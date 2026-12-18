import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:labo567/screens/checkout_screen.dart';

void main() {
  testWidgets('Demo checkout survives routing outage and opens the game', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(800, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var confirmed = false;
    await http.runWithClient(() async {
      await tester.pumpWidget(
        MaterialApp(
          home: CheckoutScreen(
            summary: 'Test product',
            total: 20,
            onConfirmed: () => confirmed = true,
          ),
        ),
      );
      Future<void> press(String label) async {
        final button = find.text(label);
        if (button.evaluate().isEmpty) {
          await tester.scrollUntilVisible(button, 150);
        }
        await tester.ensureVisible(button);
        await tester.tap(button);
        await tester.pumpAndSettle();
      }

      await press('Заполнить тестовую карту');
      await press('Подставить тестовый адрес');
      await press('Проверить заказ');
      expect(confirmed, isFalse);
      await press('Подтвердить');
      expect(confirmed, isTrue);
      expect(find.textContaining('Курьер в пути'), findsOneWidget);
      await press('Играть в «Птицу»');
      expect(find.text('Птица · 0'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    }, () => MockClient((_) async => http.Response('', 503)));
  });
}
