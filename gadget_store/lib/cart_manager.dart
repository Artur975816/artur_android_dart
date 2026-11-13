import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

class CartItem {
  final String name;
  final double price;
  final IconData icon;
  final Color color;
  int quantity;

  CartItem({
    required this.name,
    required this.price,
    required this.icon,
    required this.color,
    this.quantity = 1,
  });
}

class CartManager extends ChangeNotifier {
  final List<CartItem> _items = [];
  List<CartItem> get items => List.unmodifiable(_items);
  int get itemCount => _items.fold(0, (sum, item) => sum + item.quantity);
  double get total =>
      _items.fold(0, (sum, item) => sum + item.price * item.quantity);

  void addItem({
    required String name,
    required double price,
    required IconData icon,
    required Color color,
  }) {
    final index = _items.indexWhere((item) => item.name == name);
    if (index >= 0) {
      _items[index].quantity++;
    } else {
      _items.add(CartItem(name: name, price: price, icon: icon, color: color));
    }
    notifyListeners();
  }

  void removeItem(CartItem item) {
    _items.remove(item);
    notifyListeners();
  }

  void clearAll() {
    _items.clear();
    notifyListeners();
  }

  void increaseQuantity(CartItem item) {
    item.quantity++;
    notifyListeners();
  }

  void decreaseQuantity(CartItem item) {
    if (item.quantity > 1) {
      item.quantity--;
    } else {
      _items.remove(item);
    }
    notifyListeners();
  }
}

class FavoritesManager extends ChangeNotifier {
  final Set<String> _names = {};
  Set<String> get names => Set.unmodifiable(_names);
  bool contains(String name) => _names.contains(name);
  void toggle(String name) {
    _names.contains(name) ? _names.remove(name) : _names.add(name);
    notifyListeners();
  }
}

CartManager cartOf(BuildContext context) => context.read<CartManager>();
