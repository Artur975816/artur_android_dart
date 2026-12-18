import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/product.dart';

class CartItem extends Equatable {
  final int id;
  final String name;
  final double price;
  final String imageUrl;
  final int quantity;
  @override
  List<Object> get props => [id, name, price, imageUrl, quantity];

  CartItem withQuantity(int value) => CartItem(
    id: id,
    name: name,
    price: price,
    imageUrl: imageUrl,
    quantity: value,
  );

  const CartItem({
    required this.id,
    required this.name,
    required this.price,
    required this.imageUrl,
    this.quantity = 1,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'price': price,
    'imageUrl': imageUrl,
    'quantity': quantity,
  };

  factory CartItem.fromJson(Map<String, dynamic> json) => CartItem(
    id: (json['id'] as num).toInt(),
    name: json['name'] as String,
    price: (json['price'] as num).toDouble(),
    imageUrl: (json['imageUrl'] as String?) ?? '',
    quantity: (json['quantity'] as num?)?.toInt() ?? 1,
  );
}

sealed class CartEvent {}

final class AddProductEvent extends CartEvent {
  final Product product;
  AddProductEvent(this.product);
}

final class RemoveProductEvent extends CartEvent {
  final int productId;
  RemoveProductEvent(this.productId);
}

final class ChangeQuantityEvent extends CartEvent {
  final int productId, delta;
  ChangeQuantityEvent(this.productId, this.delta);
}

final class UpdateCartProducts extends CartEvent {
  final Map<int, Product> products;
  UpdateCartProducts(this.products);
}

final class ClearCartEvent extends CartEvent {}

class CartState extends Equatable {
  final List<CartItem> items;
  CartState(Iterable<CartItem> items) : items = List.unmodifiable(items);
  int get count => items.fold(0, (sum, item) => sum + item.quantity);
  double get totalPrice =>
      items.fold(0.0, (sum, item) => sum + item.quantity * item.price);
  @override
  List<Object> get props => [items];
}

class CartBloc extends Bloc<CartEvent, CartState> {
  static const _storageKey = 'cart_items_v2';
  Future<void> _pendingSave = Future.value();

  CartBloc([Iterable<CartItem> initial = const []])
    : super(CartState(initial)) {
    on<AddProductEvent>((event, emit) {
      final p = event.product;
      if (state.items.any((item) => item.id == p.id)) {
        emit(_changeQuantity(p.id, 1));
      } else {
        emit(
          CartState([
            ...state.items,
            CartItem(
              id: p.id,
              name: p.title,
              price: p.price,
              imageUrl: p.image,
            ),
          ]),
        );
      }
    });
    on<ChangeQuantityEvent>(
      (event, emit) => emit(_changeQuantity(event.productId, event.delta)),
    );
    on<RemoveProductEvent>(
      (event, emit) => emit(
        CartState(state.items.where((item) => item.id != event.productId)),
      ),
    );
    on<UpdateCartProducts>((event, emit) {
      emit(
        CartState(
          state.items.map((item) {
            final product = event.products[item.id];
            if (product == null) return item;
            return CartItem(
              id: item.id,
              name: product.title,
              price: product.price,
              imageUrl: product.image,
              quantity: item.quantity,
            );
          }),
        ),
      );
    });
    on<ClearCartEvent>((event, emit) => emit(CartState([])));
  }

  CartState _changeQuantity(int id, int delta) => CartState([
    for (final item in state.items)
      if (item.id != id)
        item
      else if (item.quantity + delta > 0)
        item.withQuantity(item.quantity + delta),
  ]);

  static Future<CartBloc> restore() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKey);
      if (raw != null) {
        final rows = jsonDecode(raw) as List;
        return CartBloc(
          rows
              .map((e) => CartItem.fromJson(e as Map<String, dynamic>))
              .where((item) => item.quantity > 0),
        );
      }
    } catch (e) {
      debugPrint('Failed to load cart: $e');
    }
    return CartBloc();
  }

  @override
  void onTransition(Transition<CartEvent, CartState> transition) {
    super.onTransition(transition);
    final snapshot = transition.nextState;
    _pendingSave = _pendingSave.then((_) async {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(
          _storageKey,
          jsonEncode(snapshot.items.map((item) => item.toJson()).toList()),
        );
      } catch (e) {
        debugPrint('Failed to save cart: $e');
      }
    });
  }

  @override
  Future<void> close() async {
    await super.close();
    await _pendingSave;
  }
}

class FavoritesManager extends ChangeNotifier {
  static const _storageKey = 'favorite_products_v2';

  final Map<int, Product> _products = {};
  List<Product> get products => List.unmodifiable(_products.values);
  int get count => _products.length;
  bool contains(int id) => _products.containsKey(id);

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKey);
      if (raw == null) return;
      final decoded = jsonDecode(raw) as List<dynamic>;
      for (final e in decoded) {
        final p = Product.fromJson(e as Map<String, dynamic>);
        _products[p.id] = p;
      }
      notifyListeners();
    } catch (e) {
      debugPrint('Failed to load favorites: $e');
      _products.clear();
    }
  }

  Future<void> _save() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _storageKey,
        jsonEncode(_products.values.map((p) => p.toJson()).toList()),
      );
    } catch (e) {
      debugPrint('Failed to save favorites: $e');
    }
  }

  void toggle(Product product) {
    if (_products.containsKey(product.id)) {
      _products.remove(product.id);
    } else {
      _products[product.id] = product;
    }
    notifyListeners();
    _save();
  }
}
