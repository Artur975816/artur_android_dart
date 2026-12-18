import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:labo567/providers/auth_manager.dart';
import 'package:labo567/services/local_wallet.dart';
import 'package:labo567/services/lan_sync.dart';
import 'package:labo567/services/api_client.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('Local deposit and bonus cover a purchase once', () async {
    SharedPreferences.setMockInitialValues({'bonus_dollars:4:buyer': 10});
    final buyer = AuthUser.fromJson({'id': 4, 'username': 'buyer'});
    await localWallet(buyer, deposit: 2000);
    expect(await localWallet(buyer, pay: 1250), {'balance': 1750, 'bonus': 0});
    await expectLater(
      localWallet(buyer, pay: 2000),
      throwsA(isA<ApiException>()),
    );
    expect((await localWallet(buyer))['balance'], 1750);
  });
  test('Only a responding shop replaces the saved server', () async {
    SharedPreferences.setMockInitialValues({});
    final before = lanServerAddress;
    addTearDown(() => lanServerAddress = before);
    await http.runWithClient(
      () async {
        expect(await saveLanServer('192.168.1.22'), isTrue);
        expect(await saveLanServer('192.168.1.33'), isFalse);
        expect(lanServerAddress, 'http://192.168.1.22:8082');
      },
      () => MockClient(
        (request) async => http.Response(
          request.url.host.endsWith('22') ? '{"products":[]}' : '{}',
          200,
        ),
      ),
    );
  });
}
