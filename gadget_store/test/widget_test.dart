import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:labo567/main.dart' as app;

import 'dart:io';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:labo567/providers/auth_manager.dart';
import 'package:labo567/providers/auth_cubit.dart';
import 'package:labo567/providers/cart_manager.dart';
import 'package:labo567/models/product.dart';
import 'package:labo567/services/diary_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('Small phone: featured products, stock, sorting and favorites', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    final client = MockClient((request) async {
      final products = [
        if (request.url.path.endsWith('/laptops'))
          for (var i = 1; i <= 4; i++)
            {
              'id': i,
              'title': 'Laptop $i',
              'price': 100 - i,
              'stock': i == 4 ? 0 : 5,
              'rating': i,
            },
      ];
      return http.Response(jsonEncode({'products': products}), 200);
    });
    await http.runWithClient(() async {
      await app.main();
      await tester.pumpAndSettle();
      final demo = find.text('Демо для покупателя');
      await tester.ensureVisible(demo);
      await tester.tap(demo);
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.text('Высокий рейтинг'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilterChip, 'В наличии'));
      await tester.pumpAndSettle();
      expect(find.text('Каталог · 3'), findsOneWidget);
      await tester.tap(find.byTooltip('Сортировка'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Сначала дешевле'));
      await tester.pumpAndSettle();
      expect(find.text('Высокий рейтинг'), findsNothing);
      expect(
        tester.getTopLeft(find.text('Laptop 3')).dx,
        lessThan(tester.getTopLeft(find.text('Laptop 2')).dx),
      );
      await tester.tap(find.byTooltip('В избранное').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Избранное (1)'));
      await tester.pumpAndSettle();
      expect(find.text('Laptop 3'), findsOneWidget);
      expect(find.text('Laptop 2'), findsNothing);
    }, () => client);
  });
  testWidgets(
    'Main entry: log in, add from catalog, clear by touch, see live count',
    (tester) async {
      tester.view.physicalSize = const Size(1920, 1080);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({});
      FlutterSecureStorage.setMockInitialValues({});
      final client = MockClient(
        (request) async => http.Response(
          jsonEncode({
            'products': request.url.path.endsWith('/laptops')
                ? [
                    {'id': 5, 'title': 'Test laptop', 'price': 40, 'stock': 2},
                  ]
                : [],
          }),
          200,
        ),
      );
      await http.runWithClient(() async {
        await app.main();
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byType(TextFormField).first,
          'student@narxoz.kz',
        );
        await tester.enterText(find.byType(TextFormField).last, '123456');
        await tester.ensureVisible(find.text('Войти'));
        await tester.tap(find.text('Войти'));
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        await tester.pumpAndSettle();
        expect(find.text('Test laptop'), findsOneWidget);
        expect(tester.getSize(find.byType(CustomScrollView).first).width, 1920);
        await tester.tap(find.byIcon(Icons.add_shopping_cart).first);
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Cart (1)'));
        await tester.pumpAndSettle();
        expect(find.text('Test laptop'), findsOneWidget);
        expect(tester.getSize(find.byType(ListView).first).width, 1920);
        await tester.tap(find.text('Очистить'));
        await tester.pumpAndSettle();
        await tester.pageBack();
        await tester.pumpAndSettle();
        expect(find.byTooltip('Cart (0)'), findsOneWidget);
      }, () => client);
    },
  );
  test(
    'Lab account drives login states and restores an existing session',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      final auth = AuthManager();
      final cubit = AuthCubit(auth);
      final states = <AuthState>[];
      final subscription = cubit.stream.listen(states.add);
      await cubit.login('student@narxoz.kz', 'wrong!');
      await cubit.login('student@narxoz.kz', '123456');
      final restored = AuthManager();
      await restored.restoreSession();
      expect(restored.user?.email, 'student@narxoz.kz');
      await cubit.logout();
      await cubit.close();
      expect(states, [
        isA<AuthLoading>(),
        isA<AuthError>(),
        isA<AuthLoading>(),
        isA<AuthSuccess>(),
        isA<AuthInitial>(),
      ]);
      await subscription.cancel();
    },
  );
  test(
    'Existing cart format survives migration, quantity changes and clearing',
    () async {
      SharedPreferences.setMockInitialValues({
        'cart_items_v2': jsonEncode([
          {'id': 1, 'name': 'Headphones', 'price': 19.5, 'quantity': 2},
        ]),
      });
      final bloc = await CartBloc.restore();
      final initial = bloc.state;
      expect(initial.totalPrice, 39);
      final product = Product.fromJson({
        'id': 1,
        'title': 'Headphones',
        'price': 19.5,
      });
      bloc.add(AddProductEvent(product));
      bloc.add(ChangeQuantityEvent(1, -1));
      bloc.add(
        AddProductEvent(
          Product.fromJson({'id': 2, 'title': 'Mouse', 'price': 20}),
        ),
      );
      bloc.add(RemoveProductEvent(1));
      await bloc.close();
      expect(initial.items.single.quantity, 2);
      final reopened = await CartBloc.restore();
      expect(reopened.state.count, 1);
      expect(reopened.state.totalPrice, 20);
      reopened.add(ClearCartEvent());
      await reopened.close();
      final cleared = await CartBloc.restore();
      expect(cleared.state.items, isEmpty);
      await cleared.close();
    },
  );
  test(
    'Diary restores photo and metadata after original file is removed',
    () async {
      final temp = await Directory.systemTemp.createTemp('diary-test');
      addTearDown(() => temp.delete(recursive: true));
      final dir = Directory('${temp.path}/diary');
      final store = DiaryStore(dir);
      expect(await store.load(), isEmpty);
      final photo = await File('${temp.path}/picked.jpg')
          .writeAsBytes([1, 2, 3]);
      final date = DateTime.utc(2026, 1, 1);
      await store.save(
        DiaryEntry(
          photo: photo,
          caption: 'Тест',
          timestamp: date,
          latitude: 1,
          longitude: 2,
          altitude: 3,
          accuracy: 4,
        ),
      );
      await photo.delete();
      final entry = (await DiaryStore(dir).load()).single;
      expect(await entry.photo.readAsBytes(), [1, 2, 3]);
      expect(entry.timestamp.toUtc(), date);
      expect(
        [
          entry.caption,
          entry.latitude,
          entry.longitude,
          entry.altitude,
          entry.accuracy,
        ],
        ['Тест', 1, 2, 3, 4],
      );
    },
  );
}
