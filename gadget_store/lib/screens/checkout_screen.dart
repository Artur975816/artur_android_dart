import '../services/local_wallet.dart';
import 'lan_tools.dart';
import '../services/api_client.dart';
import '../services/lan_sync.dart';

import 'package:provider/provider.dart';

import '../providers/auth_manager.dart';
import '../providers/cart_manager.dart';
import '../providers/delivery_notices.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/delivery_service.dart';
import 'delivery_screen.dart';

Future<void> checkout(
  BuildContext context, {
  required String summary,
  required double total,
  List<CartItem> items = const [],
  VoidCallback? onConfirmed,
  bool wallet = false,
}) => Navigator.of(context).push<void>(
  MaterialPageRoute(
    builder: (_) => CheckoutScreen(
      summary: summary,
      total: total,
      items: items,
      onConfirmed: onConfirmed,
      wallet: wallet,
    ),
  ),
);

class CheckoutScreen extends StatefulWidget {
  const CheckoutScreen({
    super.key,
    required this.summary,
    required this.total,
    this.items = const [],
    this.onConfirmed,
    this.wallet = false,
  });
  final String summary;
  final double total;
  final List<CartItem> items;
  final VoidCallback? onConfirmed;
  final bool wallet;
  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<CheckoutScreen> {
  final form = GlobalKey<FormState>();
  final address = TextEditingController();
  final card = TextEditingController();
  final expiry = TextEditingController();
  final code = TextEditingController();
  final promo = TextEditingController();
  bool get paysWithWallet => widget.wallet;
  bool busy = false;
  String? error;

  @override
  void dispose() {
    for (final controller in [address, card, expiry, code, promo]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> confirm() async {
    if (busy || !form.currentState!.validate()) return;
    final destination = address.text.trim();
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Подтвердить заказ?'),
        content: Text(
          '${paysWithWallet ? "Оплата из учебного кошелька." : "Тестовая карта прошла проверку."}\n\n${widget.summary}\nСумма: \$${widget.total.toStringAsFixed(2)}\nАдрес: Алматы, $destination\n\nДля построения маршрута адрес будет отправлен в Photon.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Проверить данные'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Подтвердить'),
          ),
        ],
      ),
    );
    if (!mounted || accepted != true) return;
    setState(() {
      busy = true;
      error = null;
    });
    var submitting = false;
    try {
      final route = lanSyncEnabled && destination == demoAddress
          ? (points: [depot, demoDestination], schematic: true)
          : await deliveryRoute(destination);
      if (!mounted) return;
      if (route.points.length < 2) {
        setState(
          () => error = 'Маршрут не найден. Проверьте улицу и номер дома.',
        );
        return;
      }
      final arrival = DateTime.now().add(deliveryDuration(route.points));
      final owner = context.read<AuthManager?>()?.user;
      final notices = context.read<DeliveryNotices?>();
      final order = StoreOrder(
        summary: widget.summary,
        total: widget.total,
        address: destination,
        arrival: arrival,
        route: route.points,
        schematic: route.schematic,
        awaitingCourier: owner != null,
      );
      submitting = true;
      if (lanSyncEnabled && owner == null) {
        throw const ApiException(
          'Войдите как покупатель и повторите оформление.',
        );
      }
      if (owner != null) {
        if (!lanSyncEnabled && paysWithWallet) {
          await localWallet(owner, pay: (widget.total * 100).round());
        }
        await notices!.addOrder(
          owner,
          order,
          items: widget.items,
          wallet: paysWithWallet,
          code: promo.text.trim(),
        );
      }
      final orderId = owner == null ? null : notices!.orderId(owner, order);
      if (!mounted) return;
      widget.onConfirmed?.call();
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => DeliveryScreen(
            address: destination,
            arrival: owner == null ? arrival : null,
            route: route.points,
            schematic: route.schematic,
            orderId: orderId,
          ),
        ),
      );
    } on ApiException catch (failure) {
      if (mounted) {
        setState(
          () => error = failure.statusCode == 401
              ? 'Сессия истекла. Выйдите и снова войдите в аккаунт покупателя.'
              : 'Сервер не сохранил заказ. ${failure.message}',
        );
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => error = submitting
              ? 'Не удалось сохранить заказ. Попробуйте ещё раз.'
              : 'Сервис адресов недоступен. Попробуйте тестовый адрес.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget paymentField(
    TextEditingController controller,
    String label,
    String sample, {
    bool secret = false,
  }) => TextFormField(
    controller: controller,
    enabled: !busy,
    obscureText: secret,
    keyboardType: TextInputType.number,
    inputFormatters: [
      FilteringTextInputFormatter.allow(RegExp(r'[0-9/ ]')),
      LengthLimitingTextInputFormatter(sample.length + 4),
    ],
    decoration: InputDecoration(labelText: label),
    validator: (value) => value?.replaceAll(' ', '') == sample
        ? null
        : 'Введите тестовое значение $sample',
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Оформление заказа')),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: double.infinity),
          child: Form(
            key: form,
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.shopping_bag_outlined),
                    title: Text(
                      widget.summary,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    subtitle: Text(
                      'К оплате: \$${widget.total.toStringAsFixed(2)}',
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                const Text(
                  'Учебная оплата. Используйте тестовую карту и публичный адрес для демонстрации.',
                ),
                if (paysWithWallet)
                  TextButton.icon(
                    onPressed: busy
                        ? null
                        : () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const WalletScreen(),
                            ),
                          ),
                    icon: const Icon(Icons.account_balance_wallet_outlined),
                    label: const Text('Открыть кошелёк'),
                  )
                else ...[
                  TextButton(
                    onPressed: busy
                        ? null
                        : () {
                            card.text = '4242424242424242';
                            expiry.text = '12/30';
                            code.text = '123';
                          },
                    child: const Text('Заполнить тестовую карту'),
                  ),
                  const ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.credit_card),
                    title: Text("Данные карты"),
                  ),
                  paymentField(card, 'Номер карты', '4242424242424242'),
                  paymentField(expiry, 'Срок действия (ММ/ГГ)', '12/30'),
                  paymentField(code, 'CVC', '123', secret: true),
                ],
                if (lanSyncEnabled)
                  TextFormField(
                    controller: promo,
                    enabled: !busy,
                    maxLength: 20,
                    decoration: const InputDecoration(labelText: 'Промокод'),
                  ),
                const ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.location_on_outlined),
                  title: Text("Адрес доставки"),
                ),
                TextFormField(
                  controller: address,
                  enabled: !busy,
                  maxLength: 120,
                  decoration: const InputDecoration(
                    labelText: 'Улица и дом в Алматы',
                    hintText: 'Абая 52',
                  ),
                  validator: (value) => (value?.trim().length ?? 0) < 4
                      ? 'Укажите улицу и номер дома'
                      : null,
                ),
                TextButton(
                  onPressed: busy ? null : () => address.text = demoAddress,
                  child: const Text('Подставить тестовый адрес'),
                ),
                if (error != null)
                  Text(
                    error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: busy ? null : confirm,
                  child: busy
                      ? const SizedBox.square(
                          dimension: 22,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Проверить заказ'),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
