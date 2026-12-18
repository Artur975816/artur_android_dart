import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:labo567/providers/auth_manager.dart';
import 'package:labo567/providers/delivery_notices.dart';
import 'package:labo567/providers/seller_catalog.dart';
import 'package:labo567/screens/role_screen.dart';
import 'package:labo567/screens/seller_screen.dart';
import 'package:provider/provider.dart';

void main() {
  for (final size in [const Size(320, 640), const Size(1366, 768)]) {
    testWidgets('Seller and courier dashboards at $size', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final client = MockClient((request) async {
        final products = [
          if (request.url.path.endsWith('/laptops'))
            for (var i = 0; i < 35; i++)
              {
                'id': i + 1,
                'title': 'Demo laptop $i',
                'price': 1099.99,
                'stock': 20,
              },
        ];
        return http.Response(jsonEncode({'products': products}), 200);
      });
      await http.runWithClient(() async {
        await tester.pumpWidget(
          ChangeNotifierProvider(
            create: (_) => SellerCatalog(),
            child: MaterialApp(
              home: SellerScreen(user: AuthUser.fromJson({'role': 'Seller'})),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Найдено: 35'), findsOneWidget);
        await tester.enterText(find.byType(TextField), 'laptop 31');
        await tester.pumpAndSettle();
        expect(find.text('Найдено: 1'), findsOneWidget);
        await tester.tap(find.byTooltip('Редактировать'));
        await tester.pumpAndSettle();
        await tester.pageBack();
        await tester.pumpAndSettle();
      }, () => client);
      await tester.pumpWidget(
        ChangeNotifierProvider(
          create: (_) => DeliveryNotices(),
          child: MaterialApp(
            home: CourierScreen(user: AuthUser.fromJson({'role': 'Courier'})),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Ждём новые заказы'), findsOneWidget);
      await tester.tap(find.text('История · 0'));
      await tester.pumpAndSettle();
      expect(find.text('Завершённых доставок пока нет'), findsOneWidget);
    });
  }
}
