import 'dart:convert';

import 'package:flutter/services.dart';

import 'lan_sync.dart';
import '../models/product.dart';
import 'api_client.dart';

export 'api_client.dart' show ApiException;

class ShopCategory {
  final String slug;
  final String label;
  const ShopCategory(this.slug, this.label);
}

class ApiService {
  /// Our store sells phones, accessories and electronics, so only these
  /// DummyJSON categories are used.
  static const categories = [
    ShopCategory('smartphones', 'Smartphones'),
    ShopCategory('mobile-accessories', 'Accessories'),
    ShopCategory('laptops', 'Laptops'),
    ShopCategory('tablets', 'Tablets'),
  ];

  /// All shop products (4 requests in parallel) or one category.
  Future<List<Product>> fetchProducts({String? category}) async {
    if (category != null) return _fetchCategory(category);
    final lists = await Future.wait(
      categories.map((c) => _fetchCategory(c.slug)),
    );
    return lists.expand((list) => list).toList();
  }

  Future<List<Product>> _fetchCategory(String slug) async {
    // Query parameter: limit=100 (the API returns only 30 items by default)
    dynamic data;
    try {
      data = await requestJson(
        'GET',
        apiUri('/products/category/$slug', {'limit': '100'}),
      );
    } on ApiException {
      if (!lanSyncEnabled || !categories.any((c) => c.slug == slug)) rethrow;
      data = jsonDecode(
        await rootBundle.loadString('assets/catalog/$slug.json'),
      );
    }
    try {
      final items = (data as Map<String, dynamic>)['products'] as List<dynamic>;
      return items
          .map((item) => Product.fromJson(item as Map<String, dynamic>))
          .toList();
    } catch (_) {
      throw const ApiException('Unexpected data format from the server.');
    }
  }
}
