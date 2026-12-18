
import 'package:flutter_test/flutter_test.dart';
import 'package:labo567/providers/auth_manager.dart';
import 'package:labo567/providers/delivery_notices.dart';
import 'package:labo567/models/product.dart';
import 'package:labo567/providers/seller_catalog.dart';
import 'package:shared_preferences/shared_preferences.dart';

const buyer = AuthUser(
  id: 1,
  username: 'buyer',
  email: '',
  firstName: '',
  lastName: '',
  image: '',
  role: 'Customer',
);
const courier = AuthUser(
  id: 2,
  username: 'courier',
  email: '',
  firstName: '',
  lastName: '',
  image: '',
  role: 'Courier',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test(
    'LAN demo registers and restores a courier without Web Crypto',
    () async {
      final auth = AuthManager.lanDemo();
      addTearDown(auth.dispose);
      await auth.register(
        fullName: 'Test Courier',
        username: 'demo_courier',
        email: 'courier@example.com',
        password: 'DemoPass123~',
        role: 'Courier',
      );
      await auth.login('demo_courier', 'DemoPass123~');
      expect(auth.user?.role, 'Courier');
      final restored = AuthManager.lanDemo();
      addTearDown(restored.dispose);
      await restored.restoreSession();
      expect(restored.user?.username, 'demo_courier');
    },
  );

  test('Seller edits replace the API card and survive reload', () async {
    final original = Product.fromJson({'id': 3, 'price': 10, 'rating': 4});
    final updated = Product.fromJson({...original.toJson(), 'price': 12});
    final catalog = SellerCatalog();
    addTearDown(catalog.dispose);
    await catalog.save('seller', updated);
    expect(catalog.resolve(original).price, 12);
    await expectLater(catalog.save('other', original), throwsStateError);
    final restored = SellerCatalog();
    addTearDown(restored.dispose);
    await restored.load();
    expect(restored.resolve(original).price, 12);
    expect(restored.ranking.single.rating, 4);
  });

  test('Courier assignment persists and buyer history stays private', () async {
    final store = DeliveryNotices();
    addTearDown(store.dispose);
    final order = StoreOrder(
      summary: 'Phone',
      total: 15,
      address: 'Test',
      arrival: DateTime.now().subtract(const Duration(minutes: 3)),
      awaitingCourier: true,
      route: const [Offset.zero, Offset(1, 1)],
      schematic: true,
    );
    await store.addOrder(buyer, order);
    expect(order.deliveryArrival, isNull);
    expect(store.courierOrders(courier).single.order.delivered, isFalse);
    await store.claim(courier, store.orderId(buyer, order));
    expect(store.orders(buyer).single.deliveryArrival, isNotNull);
    final restored = DeliveryNotices();
    addTearDown(restored.dispose);
    await restored.restore();
    expect(restored.orders(courier), isEmpty);
    expect(restored.courierOrders(courier).single.order.address, 'Test');
  });
}
