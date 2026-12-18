import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:labo567/providers/auth_manager.dart';
import 'package:labo567/providers/delivery_notices.dart';
import 'package:labo567/screens/reviews_screen.dart';
import 'package:labo567/services/lan_sync.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets(
    'Chat alert collapses until opened, delivery prompts for both ratings',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      FlutterSecureStorage.setMockInitialValues({});
      final auth = AuthManager();
      final notices = DeliveryNotices();
      final previous = lanServerAddress;
      lanServerAddress = 'http://127.0.0.1:8082';
      addTearDown(() {
        lanServerAddress = previous;
      });
      final login = auth.login('student@narxoz.kz', '123456');
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await login;
      var completed = false;
      String? chat, review;
      final server = MockClient(
        (_) async => http.Response(
          jsonEncode({
            'orders': [
              {
                'id': 'one',
                'seller': 'store',
                'courier': 'driver',
                'incoming': {
                  'id': 5,
                  'unread': 1,
                  'sender': 'driver',
                  'body': 'Hello',
                },
                'order': {
                  'summary': 'phone',
                  'address': 'test',
                  'total': 10,
                  'route': [
                    [1, 1],
                    [2, 2],
                  ],
                  'schematic': true,
                  'arrival': '2025-01-01',
                  'manualDelivery': true,
                  if (completed) 'completedAt': '2025-01-01',
                },
              },
            ],
          }),
          200,
        ),
      );
      await http.runWithClient(() async {
        notices.connect(auth, onExpired: () {});
        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider.value(value: auth),
              ChangeNotifierProvider.value(value: notices),
            ],
            child: MaterialApp(
              home: DeliveryNoticeOverlay(
                openChat: (id, buyer) {
                  chat = id;
                  notices.readChat(id, 5);
                },
                openReviews: (id) {
                  review = id;
                },
                child: const Scaffold(),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(find.text('Hello'), findsOneWidget);
        await tester.pump(const Duration(seconds: 6));
        await tester.pump();
        await tester.tap(find.byTooltip('Непрочитанные сообщения'));
        await tester.pump();
        expect(chat, 'one');
        expect(notices.unreadCount, 0);
        completed = true;
        await tester.pump(const Duration(seconds: 2));
        await tester.pump(const Duration(milliseconds: 20));
        await tester.pump();
        await tester.tap(find.text('Оценить'));
        await tester.pump();
        expect(review, 'one');
        await tester.pumpWidget(
          ChangeNotifierProvider.value(
            value: notices,
            child: const MaterialApp(home: WriteReviewsScreen(orderId: 'one')),
          ),
        );
        expect(find.text('Курьер · driver'), findsOneWidget);
        expect(find.text('Продавец · store'), findsOneWidget);
        await tester.tap(find.text('Продавец · store'));
        await tester.pumpAndSettle();
        expect(find.byTooltip('Оценка 5'), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
        notices.dispose();
      }, () => server);
    },
  );
}
