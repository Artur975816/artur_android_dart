import '../services/lan_sync.dart';
import 'reviews_screen.dart';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/auth_manager.dart';
import '../providers/delivery_notices.dart';
import 'delivery_screen.dart';

class OrdersScreen extends StatelessWidget {
  const OrdersScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthManager>().user;
    final store = context.watch<DeliveryNotices>();
    final orders = user == null ? <StoreOrder>[] : store.orders(user);
    return Scaffold(
      appBar: AppBar(title: const Text('Мои заказы')),
      body: SafeArea(
        child: orders.isEmpty
            ? const Center(child: Text('Заказов пока нет'))
            : ListView.builder(
                padding: const EdgeInsets.all(16),
                itemCount: orders.length,
                itemBuilder: (context, index) {
                  final order = orders[index];
                  final status = order.delivered
                      ? 'Доставлен'
                      : order.deliveryArrival == null
                      ? 'Ожидает курьера'
                      : 'В пути';
                  final id = store.orderId(user!, order);
                  return Card(
                    child: ListTile(
                      leading: Icon(
                        order.delivered
                            ? Icons.check_circle_outline
                            : Icons.delivery_dining,
                      ),
                      title: Text(order.summary),
                      subtitle: Text(
                        '$status · \$${order.total.toStringAsFixed(2)}\n${order.address}',
                      ),
                      trailing:
                          lanSyncEnabled &&
                              order.completedAt != null &&
                              (store.courierFor(id) != null ||
                                  store.sellerFor(id) != null)
                          ? IconButton(
                              icon: const Icon(Icons.rate_review_outlined),
                              tooltip: 'Оставить отзыв',
                              onPressed: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) =>
                                      WriteReviewsScreen(orderId: id),
                                ),
                              ),
                            )
                          : !lanSyncEnabled &&
                                order.delivered &&
                                store.courierFor(id) != null
                          ? PopupMenuButton<int>(
                              tooltip: 'Оценить курьера',
                              icon: Icon(
                                store.ratingFor(id) == null
                                    ? Icons.star_outline
                                    : Icons.star,
                              ),
                              itemBuilder: (_) => [
                                for (var stars = 1; stars <= 5; stars++)
                                  PopupMenuItem(
                                    value: stars,
                                    child: Text('$stars ★'),
                                  ),
                              ],
                              onSelected: (stars) async {
                                try {
                                  await store.rate(user, order, stars);
                                } catch (_) {
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text(
                                          'Не удалось сохранить оценку',
                                        ),
                                      ),
                                    );
                                  }
                                }
                              },
                            )
                          : const Icon(Icons.chevron_right),
                      isThreeLine: true,
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => DeliveryScreen(
                            address: order.address,
                            arrival: order.deliveryArrival,
                            orderId: id,
                            route: order.route,
                            schematic: order.schematic,
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
      ),
    );
  }
}
