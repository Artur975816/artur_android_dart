import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

import '../providers/auth_manager.dart';
import 'api_client.dart';

Future<Map<String, dynamic>> localWallet(
  AuthUser user, {
  int deposit = 0,
  int pay = 0,
}) async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.reload();
  final id = '${user.id}:${user.username.toLowerCase()}';
  final key = 'wallet_cents:$id';
  final saved = prefs.getStringList(key) ?? ['0', '0'];
  var cash = int.parse(saved.first) + deposit;
  var spent = int.parse(saved.last);
  final earned = (prefs.getInt('bonus_dollars:$id') ?? 0) * 100;
  if (pay > cash + earned - spent) {
    throw const ApiException('Недостаточно средств. Пополните кошелёк.');
  }
  final bonus = min(pay, earned - spent);
  cash -= pay - bonus;
  spent += bonus;
  if ((deposit != 0 || pay != 0) &&
      !await prefs.setStringList(key, ['$cash', '$spent'])) {
    throw const ApiException('Не удалось сохранить баланс.');
  }
  return {'balance': cash, 'bonus': earned - spent};
}
