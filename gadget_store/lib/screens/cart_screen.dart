import 'checkout_screen.dart';

import 'package:flutter/gestures.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../cart_manager.dart';
import '../widgets/product_image.dart';

class CartScreen extends StatefulWidget {
  const CartScreen({super.key});

  @override
  State<CartScreen> createState() => _CartScreenState();
}

class _CartScreenState extends State<CartScreen> {
  final _clearButtonKey = GlobalKey<_DodgingClearAllButtonState>();

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<CartBloc, CartState>(
      builder: (context, cart) {
        final items = cart.items;
        return Scaffold(
          appBar: AppBar(
            title: const Text('My Cart'),
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 18),
                child: Center(child: Text('${cart.count} items')),
              ),
            ],
          ),
          body: LayoutBuilder(
            builder: (context, constraints) {
              final screenSize = constraints.biggest;
              return MouseRegion(
                onHover: (event) => _clearButtonKey.currentState?._onHover(
                  event.localPosition,
                  screenSize,
                ),
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: items.isEmpty
                          ? const Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.shopping_cart_outlined,
                                    size: 80,
                                    color: Colors.grey,
                                  ),
                                  SizedBox(height: 16),
                                  Text(
                                    'Your cart is empty',
                                    style: TextStyle(fontSize: 20),
                                  ),
                                ],
                              ),
                            )
                          : Column(
                              children: [
                                Expanded(
                                  child: ListView.separated(
                                    padding: const EdgeInsets.all(12),
                                    itemCount: items.length,
                                    separatorBuilder: (_, _) =>
                                        const Divider(height: 1),
                                    itemBuilder: (context, index) {
                                      final item = items[index];
                                      return ListTile(
                                        key: ValueKey(item.id),
                                        leading: SizedBox(
                                          width: 48,
                                          height: 48,
                                          child: ProductImage(
                                            url: item.imageUrl,
                                          ),
                                        ),
                                        title: Text(
                                          item.name,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        subtitle: Text(
                                          '\$${item.price.toStringAsFixed(2)} each',
                                        ),
                                        trailing: SizedBox(
                                          width: 170,
                                          child: Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.end,
                                            children: [
                                              IconButton(
                                                visualDensity:
                                                    VisualDensity.compact,
                                                onPressed: () => context
                                                    .read<CartBloc>()
                                                    .add(
                                                      ChangeQuantityEvent(
                                                        item.id,
                                                        -1,
                                                      ),
                                                    ),
                                                icon: const Icon(
                                                  Icons.remove_circle_outline,
                                                ),
                                              ),
                                              Text('${item.quantity}'),
                                              IconButton(
                                                visualDensity:
                                                    VisualDensity.compact,
                                                onPressed: () => context
                                                    .read<CartBloc>()
                                                    .add(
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
                                                onPressed: () => context
                                                    .read<CartBloc>()
                                                    .add(
                                                      RemoveProductEvent(
                                                        item.id,
                                                      ),
                                                    ),
                                                icon: const Icon(
                                                  Icons.delete_outline,
                                                  color: Colors.red,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                ),
                                SafeArea(
                                  top: false,
                                  child: Padding(
                                    padding: const EdgeInsets.all(16),
                                    child: Column(
                                      children: [
                                        Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.spaceBetween,
                                          children: [
                                            const Text(
                                              'Total',
                                              style: TextStyle(
                                                fontSize: 20,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                            Text(
                                              '\$${cart.totalPrice.toStringAsFixed(2)}',
                                              style: const TextStyle(
                                                fontSize: 22,
                                                fontWeight: FontWeight.bold,
                                                color: Colors.deepPurple,
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 28),
                                        SizedBox(
                                          width: double.infinity,
                                          height: 52,
                                          child: ElevatedButton(
                                            onPressed: () {
                                              final bloc = context
                                                  .read<CartBloc>();
                                              checkout(
                                                context,
                                                wallet: true,
                                                items: cart.items,
                                                summary: '${cart.count} items',
                                                total: cart.totalPrice,
                                                onConfirmed: () =>
                                                    bloc.add(ClearCartEvent()),
                                              );
                                            },
                                            child: const Text('Buy cart'),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                    ),
                    if (items.isNotEmpty)
                      _DodgingClearAllButton(
                        key: _clearButtonKey,
                        screenSize: screenSize,
                        onClear: () =>
                            context.read<CartBloc>().add(ClearCartEvent()),
                      ),
                  ],
                ),
              );
            },
          ),
        );
      },
    );
  }
}

class _DodgingClearAllButton extends StatefulWidget {
  const _DodgingClearAllButton({
    super.key,
    required this.screenSize,
    required this.onClear,
  });

  final Size screenSize;
  final VoidCallback onClear;

  @override
  State<_DodgingClearAllButton> createState() => _DodgingClearAllButtonState();
}

class _DodgingClearAllButtonState extends State<_DodgingClearAllButton> {
  static const _buttonWidth = 132.0;
  static const _buttonHeight = 48.0;
  static const _hintHeight = 18.0;
  static const _widgetHeight = _buttonHeight + _hintHeight;
  static const _edgePadding = 16.0;
  static const _triggerRadius = _buttonWidth * 1.5;

  final _random = math.Random();
  Offset? _position;
  bool _triggerArmed = true;

  Offset _initialPosition(Size size) => Offset(
    math.max(0, size.width - _buttonWidth - _edgePadding),
    math.max(0, size.height - _widgetHeight - _edgePadding),
  );

  void _onHover(Offset pointerPosition, Size size) {
    final position = _position ?? _initialPosition(size);
    final center = position + const Offset(_buttonWidth / 2, _buttonHeight / 2);
    final inInvisibleCircle =
        (pointerPosition - center).distance <= _triggerRadius;

    if (!inInvisibleCircle) {
      _triggerArmed = true;
      return;
    }

    // (гуд гейм) Невидимый круг диаметром в 3 раза больше кнопки запускает побег.
    // Кнопка выбирает позицию по всему экрану; Ctrl останавливает её для нажатия.
    if (!_triggerArmed || HardwareKeyboard.instance.isControlPressed) return;
    _triggerArmed = false;
    _dodge(pointerPosition, size, position);
  }

  void _dodge(Offset pointerPosition, Size size, Offset currentPosition) {
    final maxLeft = math.max(0.0, size.width - _buttonWidth);
    final maxTop = math.max(0.0, size.height - _widgetHeight);
    Offset? destination;
    var farthestDistance = -1.0;

    for (var attempt = 0; attempt < 40; attempt++) {
      final candidate = Offset(
        _random.nextDouble() * maxLeft,
        _random.nextDouble() * maxTop,
      );
      final candidateCenter =
          candidate + const Offset(_buttonWidth / 2, _buttonHeight / 2);
      final distance = (candidateCenter - pointerPosition).distance;
      final movedEnough = (candidate - currentPosition).distance > 100;

      if (distance > farthestDistance) {
        farthestDistance = distance;
        destination = candidate;
      }
      if (distance > _triggerRadius + 32 && movedEnough) {
        destination = candidate;
        break;
      }
    }

    setState(() => _position = destination ?? Offset.zero);
  }

  PointerDeviceKind _pointerKind = PointerDeviceKind.mouse;

  void _press(BuildContext context) {
    if ((_pointerKind == PointerDeviceKind.mouse ||
            _pointerKind == PointerDeviceKind.trackpad) &&
        !HardwareKeyboard.instance.isControlPressed) {
      return;
    }
    widget.onClear();
  }

  @override
  Widget build(BuildContext context) {
    final maxLeft = math.max(0.0, widget.screenSize.width - _buttonWidth);
    final maxTop = math.max(0.0, widget.screenSize.height - _widgetHeight);
    final savedPosition = _position ?? _initialPosition(widget.screenSize);
    final position = Offset(
      savedPosition.dx.clamp(0.0, maxLeft),
      savedPosition.dy.clamp(0.0, maxTop),
    );
    return AnimatedPositioned(
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
      left: position.dx,
      top: position.dy,
      width: _buttonWidth,
      height: _widgetHeight,
      child: Column(
        children: [
          SizedBox(
            width: _buttonWidth,
            height: _buttonHeight,
            child: Listener(
              onPointerDown: (event) => _pointerKind = event.kind,
              child: OutlinedButton.icon(
                onPressed: () => _press(context),
                icon: const Icon(Icons.delete_sweep_outlined),
                label: const Text('Clear All'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.red.shade700,
                  backgroundColor: Theme.of(context).colorScheme.surface,
                  side: BorderSide(color: Colors.red.shade300),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
