import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:labo567/cart_manager.dart';
import 'package:labo567/main.dart' as app;
import 'package:labo567/models/product.dart';
import 'package:labo567/providers/seller_catalog.dart';
import 'package:labo567/screens/product_detail_screen.dart';
import 'package:labo567/services/product_links.dart';
import 'package:labo567/vault_manager.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final json = {
    'id': 121,
    'title': 'Test phone',
    'price': 40,
    'stock': 3,
    'brand': 'A very long manufacturer name',
    'category': 'mobile-accessories',
  };
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  test('Only links to positive product IDs are accepted', () {
    expect(ProductLinks.parse(Uri.parse('narxoz://store/product/121')), 121);
    for (final link in [
      'narxoz://other/product/1',
      'narxoz://store/product/0',
      'narxoz://store/product/12/path',
      'https://store/product/1',
    ]) {
      expect(ProductLinks.parse(Uri.parse(link)), isNull);
    }
  });

  testWidgets(
    'Retry loads a pending link, then cart and saved state survive app recreation',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var offline = true;
      final client = MockClient((request) async {
        if (offline) return http.Response('{}', 503);
        return http.Response(
          jsonEncode({
            'products': [if (request.url.path.endsWith('smartphones')) json],
          }),
          200,
        );
      });
      await http.runWithClient(() async {
        await app.main();
        await tester.pumpAndSettle();
        final demo = find.text('Демо для покупателя');
        await tester.ensureVisible(demo);
        await tester
            .element(demo)
            .read<ProductLinks>()
            .didPushRouteInformation(
              RouteInformation(uri: Uri.parse('narxoz://store/product/121')),
            );
        await tester.tap(demo);
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        await tester.pumpAndSettle();
        offline = false;
        await tester.tap(find.text('Повторить'));
        await tester.pumpAndSettle();
        expect(find.byType(ProductDetailScreen), findsOneWidget);
        await tester.tap(find.textContaining('Add to Cart'));
        await tester.pumpAndSettle();
        await tester.pageBack();
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Cart (1)'));
        await tester.pumpAndSettle();
        final context = tester.element(find.text('Корзина'));
        await context.read<SellerCatalog>().save(
          'test',
          Product.fromJson({...json, 'price': 35.5}),
        );
        await tester.pumpAndSettle();
        expect(find.textContaining('40.00 → 35.50'), findsOneWidget);
        expect(find.text('Итого · \$35.50'), findsOneWidget);
        context.read<FavoritesManager>().toggle(Product.fromJson(json));
        await context.read<SettingsManager>().setDarkMode(true);
        await context.read<NotesManager>().addNote('restart');
        await tester.pumpAndSettle();
        await tester.pumpWidget(const SizedBox());
        await app.main();
        await tester.pumpAndSettle();
        expect(
          tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
          ThemeMode.dark,
        );
        final restored = tester.element(find.byTooltip('Cart (1)'));
        expect(restored.read<CartBloc>().state.totalPrice, 35.5);
        expect(restored.read<NotesManager>().notes.single.title, 'restart');
        expect(restored.read<FavoritesManager>().contains(121), isTrue);
      }, () => client);
    },
  );
}
