import '../widgets/server_status.dart';
import 'reviews_screen.dart';
import '../services/lan_sync.dart';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/auth_cubit.dart';
import '../providers/auth_manager.dart';
import '../providers/delivery_notices.dart';
import 'auth_screen.dart';
import 'delivery_screen.dart';
import 'home_screen.dart';
import 'seller_screen.dart';

class RoleScreen extends StatelessWidget {
  const RoleScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthManager>().user;
    return switch (user?.role) {
      'Seller' => SellerScreen(user: user!),
      'Courier' => CourierScreen(user: user!),
      _ => const HomeScreen(),
    };
  }
}

class RoleLogout extends StatelessWidget {
  const RoleLogout({super.key});

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: 'Выйти',
    icon: const Icon(Icons.logout),
    onPressed: () async {
      final navigator = Navigator.of(context);
      await context.read<AuthCubit>().logout();
      if (navigator.mounted) {
        navigator.pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const AuthScreen()),
          (_) => false,
        );
      }
    },
  );
}

class CourierScreen extends StatefulWidget {
  const CourierScreen({super.key, required this.user});
  final AuthUser user;

  @override
  State<CourierScreen> createState() => _CourierScreenState();
}

class _CourierScreenState extends State<CourierScreen> {
  bool history = false;

  @override
  Widget build(BuildContext context) {
    final user = widget.user;
    final store = context.watch<DeliveryNotices>();
    final entries = store.courierOrders(user).toList()
      ..sort((a, b) => b.order.arrival.compareTo(a.order.arrival));
    final rating = store.courierRating(user);
    final completed = entries.where((entry) => entry.order.delivered).length;
    final visible = entries
        .where((entry) => entry.order.delivered == history)
        .toList();
    if (!history) {
      visible.sort((a, b) {
        final assignedA = store.courierFor(a.id) != null;
        final assignedB = store.courierFor(b.id) != null;
        if (assignedA == assignedB) {
          return b.order.arrival.compareTo(a.order.arrival);
        }
        return assignedA ? -1 : 1;
      });
    }
    return Scaffold(
      appBar: AppBar(
        title: const FittedBox(
          fit: BoxFit.scaleDown,
          child: Text('Кабинет курьера'),
        ),
        bottom: lanSyncEnabled ? const ServerStatus() : null,
        actions: [
          if (lanSyncEnabled) const ReceivedReviewsButton(),
          const RoleLogout(),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: ListTile(
              leading: const Icon(Icons.star_outline),
              title: const Text('Мой рейтинг'),
              subtitle: Text(rating?.toStringAsFixed(1) ?? 'Оценок пока нет'),
            ),
          ),
          const SizedBox(height: 16),
          SegmentedButton<bool>(
            segments: [
              ButtonSegment(
                value: false,
                label: Text('Активные · ${entries.length - completed}'),
              ),
              ButtonSegment(value: true, label: Text('История · $completed')),
            ],
            selected: {history},
            showSelectedIcon: false,
            onSelectionChanged: (values) =>
                setState(() => history = values.single),
          ),
          const SizedBox(height: 14),
          if (visible.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 44),
              child: Column(
                children: [
                  Icon(
                    history ? Icons.history : Icons.local_shipping_outlined,
                    size: 52,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    history
                        ? 'Завершённых доставок пока нет'
                        : store.connected == false
                        ? 'Нет связи с сервером'
                        : 'Ждём новые заказы',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  if (!history && lanSyncEnabled)
                    Text(
                      store.connected == false
                          ? 'Проверьте адрес ПК и общую сеть.'
                          : 'Здесь появятся свободные заказы и ваши доставки. Обновление каждые 2 секунды.',
                      textAlign: TextAlign.center,
                    ),
                ],
              ),
            ),
          for (final entry in visible)
            Card(
              child: ListTile(
                leading: CircleAvatar(
                  child: Icon(
                    history ? Icons.done : Icons.local_shipping_outlined,
                  ),
                ),
                title: Text(entry.order.address),
                isThreeLine: true,
                subtitle: Text(
                  '${entry.order.summary} · \$${entry.order.total.toStringAsFixed(2)}\n'
                  '${entry.order.delivered
                      ? 'Доставлен'
                      : store.courierFor(entry.id) == null
                      ? 'Нажмите, чтобы принять заказ'
                      : 'В пути'}',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () async {
                  if (store.courierFor(entry.id) == null) {
                    try {
                      await store.claim(user, entry.id);
                    } catch (_) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Не удалось принять заказ'),
                          ),
                        );
                      }
                      return;
                    }
                  }
                  if (!context.mounted ||
                      store.courierFor(entry.id) != user.username) {
                    return;
                  }
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => DeliveryScreen(
                        address: entry.order.address,
                        arrival: entry.order.deliveryArrival,
                        orderId: entry.id,
                        route: entry.order.route,
                        schematic: entry.order.schematic,
                        courierView: true,
                      ),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}
