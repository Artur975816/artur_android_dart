import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:labo567/providers/auth_manager.dart';
import 'package:labo567/providers/delivery_notices.dart';

void main() {
  testWidgets('Delivery notices are reserved for the account that ordered', (
    tester,
  ) async {
    const first = AuthUser(
      id: 1,
      username: 'first',
      email: '',
      firstName: '',
      lastName: '',
      image: '',
      role: '',
    );
    const second = AuthUser(
      id: 1,
      username: 'second',
      email: '',
      firstName: '',
      lastName: '',
      image: '',
      role: '',
    );
    SharedPreferences.setMockInitialValues({});
    final notices = DeliveryNotices();
    addTearDown(notices.dispose);
    notices.schedule(first, 'Demo address', DateTime.now());
    await tester.pump(const Duration(seconds: 1));
    expect(notices.message(second), isNull);
    expect(notices.message(first), 'Demo address');
    await notices.dismiss(first);
    expect(notices.message(first), isNull);
  });
}
