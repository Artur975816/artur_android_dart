import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../providers/cart_manager.dart';
import '../providers/seller_catalog.dart';
import '../widgets/product_image.dart';
import 'checkout_screen.dart';

class CartScreen extends StatelessWidget {
  const CartScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final cart = context.watch<CartBloc>().state;
    final bloc = context.read<CartBloc>();
    final catalog = context.watch<SellerCatalog>();
    final unavailable = cart.items.any((item) {
      final stock = catalog.updatedProduct(item.id)?.stock;
      return stock != null && stock < item.quantity;
    });
    return Scaffold(
      appBar: AppBar(
        title: const Text('Корзина'),
        actions: [
          if (cart.items.isNotEmpty)
            TextButton(
              onPressed: () => bloc.add(ClearCartEvent()),
              child: const Text('Очистить'),
            ),
        ],
      ),
      body: cart.items.isEmpty
          ? const Center(child: Text('Корзина пуста'))
          : SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: double.infinity),
                  child: Column(
                    children: [
                      Expanded(
                        child: ListView.separated(
                          padding: const EdgeInsets.all(16),
                          itemCount: cart.items.length,
                          separatorBuilder: (_, _) => const Divider(height: 28),
                          itemBuilder: (context, index) {
                            final item = cart.items[index];
                            final stock = catalog
                                .updatedProduct(item.id)
                                ?.stock;
                            return Row(
                              key: ValueKey(item.id),
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                SizedBox.square(
                                  dimension: 64,
                                  child: ProductImage(url: item.imageUrl),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        item.name,
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleMedium,
                                      ),
                                      Text(
                                        '\$${item.price.toStringAsFixed(2)} × ${item.quantity}',
                                      ),
                                      if (stock != null &&
                                          stock < item.quantity)
                                        Text(
                                          'Осталось на складе: $stock',
                                          style: TextStyle(
                                            color: Theme.of(context)
                                                .colorScheme
                                                .error,
                                          ),
                                        ),
                                      Wrap(
                                        crossAxisAlignment:
                                            WrapCrossAlignment.center,
                                        children: [
                                          IconButton(
                                            tooltip: 'Уменьшить',
                                            onPressed: () => bloc.add(
                                              ChangeQuantityEvent(item.id, -1),
                                            ),
                                            icon: const Icon(
                                              Icons.remove_circle_outline,
                                            ),
                                          ),
                                          Text('${item.quantity}'),
                                          IconButton(
                                            tooltip: 'Добавить',
                                            onPressed:
                                                stock != null &&
                                                    item.quantity >= stock
                                                ? null
                                                : () => bloc.add(
                                                    ChangeQuantityEvent(
                                                      item.id,
                                                      1,
                                                    ),
                                                  ),
                                            icon: const Icon(
                                              Icons.add_circle_outline,
                                            ),
                                          ),
                                          IconButton(
                                            tooltip: 'Удалить',
                                            onPressed: () => bloc.add(
                                              RemoveProductEvent(item.id),
                                            ),
                                            icon: const Icon(
                                              Icons.delete_outline,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              'Итого · \$${cart.totalPrice.toStringAsFixed(2)}',
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                            const SizedBox(height: 12),
                            FilledButton(
                              onPressed: unavailable
                                  ? null
                                  : () => checkout(
                                      context,
                                      wallet: true,
                                      items: cart.items,
                                      summary: 'Товаров: ${cart.count}',
                                      total: cart.totalPrice,
                                      onConfirmed: () =>
                                          bloc.add(ClearCartEvent()),
                                    ),
                              child: const Text('Оформить заказ'),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}
