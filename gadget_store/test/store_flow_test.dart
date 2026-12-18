import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:labo567/providers/cart_manager.dart';
import 'package:labo567/providers/auth_manager.dart';
import 'package:labo567/providers/delivery_notices.dart';
import 'package:labo567/services/lan_sync.dart';
import 'package:labo567/main.dart' as app;
import 'package:labo567/models/product.dart';
import 'package:labo567/providers/seller_catalog.dart';
import 'package:labo567/screens/product_detail_screen.dart';
import 'package:labo567/services/product_links.dart';
import 'package:labo567/providers/vault_manager.dart';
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
    final server = Uri.parse('http://192.168.8.212:8082/?other=1#/old');
    final shared = ProductLinks.webLink(server, 121);
    expect(shared.toString(), 'http://192.168.8.212:8082/?product=121');
    expect(ProductLinks.parse(shared), 121);
    for (final link in [
      'http://192.168.1.2:8082/?product=-7',
      'http://192.168.1.2:8082/?product=5&product=6',
      'narxoz://other/product/1',
      'narxoz://store/product/0',
      'narxoz://store/product/12/path',
      'https://store/product/1',
    ]) {
      expect(ProductLinks.parse(Uri.parse(link)), isNull);
    }
  });

  testWidgets(
    'LAN keeps the session on server outage but returns to login on 401',
    (tester) async {
      final auth = AuthManager();
      final notices = DeliveryNotices();
      final originalAddress = lanServerAddress;
      lanServerAddress = 'http://127.0.0.1:8082';
      addTearDown(() {
        lanServerAddress = originalAddress;
      });
      final signIn = auth.login('student@narxoz.kz', '123456');
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await signIn;
      var status = 503;
      var expired = 0;
      await http.runWithClient(
        () async {
          notices.connect(auth, onExpired: () => expired++);
          await tester.pump();
          expect(auth.isLoggedIn, isTrue);
          status = 401;
          await tester.pump(const Duration(seconds: 2));
          expect(auth.isLoggedIn, isFalse);
          expect(expired, 1);
          notices.dispose();
        },
        () => MockClient(
          (_) async => http.Response('{"error":"Unavailable"}', status),
        ),
      );
    },
  );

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
              RouteInformation(
                uri: Uri.parse('http://192.168.1.5:8082/?product=121'),
              ),
            );
        await tester.tap(demo);
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        await tester.pumpAndSettle();
        offline = false;
        await tester.tap(find.text('Повторить'));
        await tester.pumpAndSettle();
        expect(find.byType(ProductDetailScreen), findsOneWidget);
        final previous = lanServerAddress;
        addTearDown(() => lanServerAddress = previous);
        lanServerAddress = 'http://192.168.1.5:8082';
        await tester.tap(find.byTooltip('Поделиться товаром'));
        await tester.pumpAndSettle();
        expect(
          find.text('http://192.168.1.5:8082/?product=121'),
          findsOneWidget,
        );
        final messenger = tester.binding.defaultBinaryMessenger;
        String? copied;
        messenger.setMockMethodCallHandler(SystemChannels.platform, (
          call,
        ) async {
          if (call.method == 'Clipboard.setData') {
            copied = call.arguments['text'] as String;
          }
          return null;
        });
        addTearDown(
          () =>
              messenger.setMockMethodCallHandler(SystemChannels.platform, null),
        );
        await tester.tap(find.text('Скопировать ссылку'));
        await tester.pumpAndSettle();
        expect(copied, 'http://192.168.1.5:8082/?product=121');
        expect(find.text('Ссылка скопирована'), findsOneWidget);
        await tester.tapAt(const Offset(5, 5));
        await tester.pumpAndSettle();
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
