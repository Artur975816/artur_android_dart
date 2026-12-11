import 'reviews_screen.dart';
import '../services/lan_sync.dart';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../auth_cubit.dart';
import '../auth_manager.dart';
import '../delivery_notices.dart';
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

class CourierScreen extends StatelessWidget {
  const CourierScreen({super.key, required this.user});
  final AuthUser user;

  @override
  Widget build(BuildContext context) {
    final store = context.watch<DeliveryNotices>();
    final entries = store.courierOrders(user).toList()
      ..sort((a, b) => b.order.arrival.compareTo(a.order.arrival));
    final rating = store.courierRating(user);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Кабинет курьера'),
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
          Text(
            'Доставки и история',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          if (entries.isEmpty) const ListTile(title: Text('Заказов пока нет')),
          for (final entry in entries)
            Card(
              child: ListTile(
                title: Text(entry.order.address),
                subtitle: Text(
                  entry.order.delivered
                      ? 'Доставлен'
                      : store.courierFor(entry.id) == null
                      ? 'Нажмите, чтобы принять заказ'
                      : 'В пути',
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
                      store.courierFor(entry.id) != user.username)
                    return;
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
