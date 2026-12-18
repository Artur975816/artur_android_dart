import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/product.dart';
import '../services/lan_sync.dart';

class SellerCatalog extends ChangeNotifier {
  static const _key = 'seller_catalog_v1';
  final _products = <int, ({String seller, Product product})>{};

  Product resolve(Product product) => _products[product.id]?.product ?? product;
  Product? updatedProduct(int id) => _products[id]?.product;
  String? owner(int id) => _products[id]?.seller;

  Timer? _poll;
  String? _snapshot;
  bool _saving = false;
  bool _refreshing = false;
  int _revision = 0;

  Future<void> load({bool watch = false}) async {
    if (!lanSyncEnabled) await _reload();
    if (!watch && !lanSyncEnabled) return;
    if (lanSyncEnabled) unawaited(_pollOnce());
    _poll ??= Timer.periodic(const Duration(seconds: 2), (_) => _pollOnce());
  }

  Future<void> _pollOnce() async {
    try {
      await _reload();
    } catch (_) {
      // Retry on the next poll.
    }
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _reload() async {
    if (_refreshing || _saving) return;
    _refreshing = true;
    try {
      if (lanSyncEnabled) {
        final revision = _revision;
        final server = lanServerAddress;
        final response = await lanRequest('catalog');
        if (revision != _revision || server != lanServerAddress) return;
        _apply(jsonEncode(response['products']));
      } else {
        final prefs = await SharedPreferences.getInstance();
        await prefs.reload();
        _apply(prefs.getString(_key));
      }
    } finally {
      _refreshing = false;
    }
  }

  void _apply(String? raw) {
    if (_saving || raw == _snapshot) return;
    final loaded = <int, ({String seller, Product product})>{};
    try {
      for (final row in jsonDecode(raw ?? '[]') as List) {
        final product = Product.fromJson(
          row['product'] as Map<String, dynamic>,
        );
        loaded[product.id] = (
          seller: row['seller'] as String,
          product: product,
        );
      }
    } on FormatException {
      return;
    } on TypeError {
      return;
    }
    _snapshot = raw;
    _products
      ..clear()
      ..addAll(loaded);
    notifyListeners();
  }

  Future<void> save(String seller, Product product, {String? token}) async {
    if (lanSyncEnabled) {
      await lanRequest(
        'catalog',
        token: token,
        data: {'product': product.toJson()},
      );
      _revision++;
      _products[product.id] = (seller: seller, product: product);
      _snapshot = null;
      notifyListeners();
      return;
    }
    if (_saving) throw StateError('Another save is in progress');
    await _reload();
    final previous = _products[product.id];
    if (previous != null && previous.seller != seller) {
      throw StateError('Product belongs to another seller');
    }
    _saving = true;
    try {
      final next = {
        ..._products,
        product.id: (seller: seller, product: product),
      };
      final raw = jsonEncode([
        for (final entry in next.values)
          {'seller': entry.seller, 'product': entry.product.toJson()},
      ]);
      final prefs = await SharedPreferences.getInstance();
      if (!await prefs.setString(_key, raw)) {
        throw StateError('Unable to save product');
      }
      _snapshot = raw;
      _products
        ..clear()
        ..addAll(next);
      notifyListeners();
    } finally {
      _saving = false;
    }
  }

  List<({String seller, double rating})> get ranking {
    final grouped = <String, List<double>>{};
    for (final entry in _products.values) {
      (grouped[entry.seller] ??= []).add(entry.product.rating);
    }
    return [
      for (final entry in grouped.entries)
        (
          seller: entry.key,
          rating: entry.value.reduce((a, b) => a + b) / entry.value.length,
        ),
    ]..sort((a, b) => b.rating.compareTo(a.rating));
  }
}
