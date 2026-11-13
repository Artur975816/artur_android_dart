import 'dart:math';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../cart_manager.dart';
import 'auth_screen.dart';
import 'cart_screen.dart';
import 'product_detail_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  String searchQuery = '';
  int _view = 0;
  late final List<Map<String, dynamic>> _products = _createProducts();

  List<Map<String, dynamic>> _createProducts() {
    const bases = [
      (
        'Wireless Headphones',
        24990.0,
        Icons.headphones,
        Colors.deepPurple,
        'https://images.unsplash.com/photo-1505740420928-5e560c06d30e?auto=format&fit=crop&w=600&q=80',
      ),
      (
        'Smart Watch',
        39990.0,
        Icons.watch,
        Colors.teal,
        'https://images.unsplash.com/photo-1523275335684-37898b6baf30?auto=format&fit=crop&w=600&q=80',
      ),
      (
        'Smartphone',
        199990.0,
        Icons.smartphone,
        Colors.blue,
        'https://images.unsplash.com/photo-1511707171634-5f897ff02aa9?auto=format&fit=crop&w=600&q=80',
      ),
      (
        'Bluetooth Speaker',
        14990.0,
        Icons.speaker,
        Colors.orange,
        'https://images.unsplash.com/photo-1608043152269-423dbba4e7e1?auto=format&fit=crop&w=600&q=80',
      ),
      (
        'Laptop Pro',
        549990.0,
        Icons.laptop_mac,
        Colors.indigo,
        'https://images.unsplash.com/photo-1496181133206-80ce9b88a853?auto=format&fit=crop&w=600&q=80',
      ),
      (
        'Wireless Earbuds',
        19990.0,
        Icons.earbuds,
        Colors.pink,
        'https://images.unsplash.com/photo-1606220945770-b5b6c2c55bf1?auto=format&fit=crop&w=600&q=80',
      ),
      (
        'Gaming Keyboard',
        32990.0,
        Icons.keyboard,
        Colors.cyan,
        'https://images.unsplash.com/photo-1587829741301-dc798b83add3?auto=format&fit=crop&w=600&q=80',
      ),
      (
        '4K Monitor',
        179990.0,
        Icons.monitor,
        Colors.green,
        'https://images.unsplash.com/photo-1527443224154-c4a3942d3acf?auto=format&fit=crop&w=600&q=80',
      ),
    ];
    final colors = bases.map((item) => item.$4).toList();
    final products = <Map<String, dynamic>>[];
    for (var i = 0; i < 32; i++) {
      final base = bases[i % bases.length];
      final generation = i ~/ bases.length;
      products.add({
        'id': 'product-$i',
        'name': generation == 0 ? base.$1 : '${base.$1} ${generation + 1}',
        'price': base.$2 * (1 + generation * .08),
        'icon': base.$3,
        'color': colors[i % colors.length],
        'image': base.$5,
        'rating': 4.4 + ((i * 7) % 6) / 10,
        'badge': i % 4 == 0 ? 'BESTSELLER' : (i % 4 == 1 ? 'NEW' : 'POPULAR'),
      });
    }
    return products;
  }

  Future<void> _refresh() async {
    await Future.delayed(const Duration(milliseconds: 1500));
    final random = Random();
    final item = {
      'id': 'fresh-${DateTime.now().microsecondsSinceEpoch}',
      'name': 'Fresh Gadget ${_products.length + 1}',
      'price': 9900.0 + random.nextInt(100000),
      'icon': Icons.fiber_new,
      'color': Colors.green,
      'image': '',
      'rating': 4.8,
      'badge': 'JUST ADDED',
    };
    if (!mounted) return;
    setState(() => _products.insert(0, item));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Catalog refreshed — a new gadget was added'),
      ),
    );
  }

  void _delete(int index) {
    final product = _products[index];
    setState(() => _products.removeAt(index));
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('${product['name']} removed'),
        action: SnackBarAction(
          label: 'UNDO',
          onPressed: () => setState(
            () => _products.insert(index.clamp(0, _products.length), product),
          ),
        ),
      ),
    );
  }

  void _openDetails(Map<String, dynamic> p) => Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => ProductDetailScreen(
        productName: p['name'],
        price: '${(p['price'] as double).toStringAsFixed(0)} ₸',
        icon: p['icon'],
        color: p['color'],
        imageUrl: p['image'],
      ),
    ),
  );

  void _addToCart(Map<String, dynamic> p) {
    context.read<CartManager>().addItem(
      name: p['name'],
      price: p['price'],
      icon: p['icon'],
      color: p['color'],
    );
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('${p['name']} added to cart')));
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _products
        .where(
          (p) => (p['name'] as String).toLowerCase().contains(
            searchQuery.trim().toLowerCase(),
          ),
        )
        .toList();
    return Scaffold(
      appBar: AppBar(
        title: InkWell(
          onTap: () => Navigator.pushReplacement(
            context,
            MaterialPageRoute(builder: (_) => const AuthScreen()),
          ),
          child: const Text('Gadget Store'),
        ),
        actions: [
          Consumer<CartManager>(
            builder: (context, cart, _) => IconButton(
              tooltip: 'Cart (${cart.itemCount})',
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const CartScreen()),
              ),
              icon: Badge(
                isLabelVisible: cart.itemCount > 0,
                label: Text('${cart.itemCount}'),
                child: const Icon(Icons.shopping_cart_outlined),
              ),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Find your next gadget',
                  style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 4),
                Text(
                  '${filtered.length} products • swipe left to remove',
                  style: TextStyle(color: Colors.grey.shade600),
                ),
                const SizedBox(height: 12),
                TextField(
                  onChanged: (value) => setState(() => searchQuery = value),
                  decoration: InputDecoration(
                    hintText: 'Search products...',
                    prefixIcon: const Icon(Icons.search),
                    filled: true,
                    fillColor: Colors.grey.shade100,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _refresh,
              child: filtered.isEmpty
                  ? ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: const [
                        SizedBox(height: 140),
                        Center(child: Text('No products found')),
                      ],
                    )
                  : _view == 2
                  ? _favoritesView(filtered)
                  : _view == 0
                  ? _listView(filtered)
                  : _gridView(filtered),
            ),
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _view,
        onDestinationSelected: (i) => setState(() => _view = i),
        destinations: [
          const NavigationDestination(
            icon: Icon(Icons.view_list),
            label: 'List Feed',
          ),
          const NavigationDestination(
            icon: Icon(Icons.grid_view),
            label: 'Grid Catalog',
          ),
          NavigationDestination(
            icon: const Icon(Icons.favorite_border),
            label: 'Saved (${context.watch<FavoritesManager>().names.length})',
          ),
        ],
      ),
    );
  }

  Widget _listView(List<Map<String, dynamic>> products) => ListView.separated(
    physics: const AlwaysScrollableScrollPhysics(),
    padding: const EdgeInsets.only(bottom: 12),
    itemCount: products.length,
    separatorBuilder: (_, __) => const Divider(height: 1, indent: 76),
    itemBuilder: (context, index) {
      final p = products[index];
      final actualIndex = _products.indexOf(p);
      return Dismissible(
        key: ValueKey(p['id']),
        direction: DismissDirection.endToStart,
        background: Container(
          color: Colors.red,
          alignment: Alignment.centerRight,
          padding: const EdgeInsets.only(right: 24),
          child: const Icon(Icons.delete, color: Colors.white),
        ),
        onDismissed: (_) => _delete(actualIndex),
        child: ListTile(
          onTap: () => _openDetails(p),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 4,
          ),
          leading: _thumbnail(p, 52),
          title: Text(
            p['name'],
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          subtitle: Row(
            children: [
              const Icon(Icons.star, size: 14, color: Colors.amber),
              Text(
                ' ${(p['rating'] as double).toStringAsFixed(1)}  •  ${p['badge']}',
                style: const TextStyle(fontSize: 11),
              ),
            ],
          ),
          trailing: SizedBox(
            width: 126,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '${(p['price'] as double).toStringAsFixed(0)} ₸',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    color: Colors.deepPurple,
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  onPressed: () => _addToCart(p),
                  icon: const Icon(Icons.add_shopping_cart, size: 20),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );

  Widget _gridView(List<Map<String, dynamic>> products) => LayoutBuilder(
    builder: (context, constraints) {
      return GridView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(12),
        itemCount: products.length,
        gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 320,
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
          mainAxisExtent: constraints.maxWidth < 600 ? 300 : 390,
        ),
        itemBuilder: (context, index) {
          final p = products[index];
          final actualIndex = _products.indexOf(p);
          return Dismissible(
            key: ValueKey(p['id']),
            direction: DismissDirection.endToStart,
            background: Container(
              decoration: BoxDecoration(
                color: Colors.red,
                borderRadius: BorderRadius.circular(16),
              ),
              alignment: Alignment.centerRight,
              padding: const EdgeInsets.only(right: 18),
              child: const Icon(Icons.delete, color: Colors.white),
            ),
            onDismissed: (_) => _delete(actualIndex),
            child: Card(
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => _openDetails(p),
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Align(alignment: Alignment.topLeft, child: _badge(p)),
                      const SizedBox(height: 8),
                      Expanded(child: _catalogPhoto(p)),
                      Text(
                        p['name'],
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          const Icon(Icons.star, color: Colors.amber, size: 15),
                          Text(
                            ' ${(p['rating'] as double).toStringAsFixed(1)}',
                          ),
                        ],
                      ),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Flexible(
                            child: Text(
                              '${(p['price'] as double).toStringAsFixed(0)} ₸',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                color: Colors.deepPurple,
                              ),
                            ),
                          ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            onPressed: () => _addToCart(p),
                            icon: const Icon(Icons.add_shopping_cart, size: 20),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      );
    },
  );

  Widget _thumbnail(Map<String, dynamic> p, double size) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: (p['color'] as Color).withValues(alpha: .12),
      borderRadius: BorderRadius.circular(12),
    ),
    child: (p['image'] as String).isEmpty
        ? Icon(p['icon'], color: p['color'], size: size * .52)
        : ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: EdgeInsets.all(size * .08),
              child: Image.network(
                p['image'],
                fit: BoxFit.contain,
                errorBuilder: (_, __, ___) =>
                    Icon(p['icon'], color: p['color'], size: size * .52),
              ),
            ),
          ),
  );

  Widget _catalogPhoto(Map<String, dynamic> p) => Container(
    width: double.infinity,
    decoration: BoxDecoration(
      color: (p['color'] as Color).withValues(alpha: .08),
      borderRadius: BorderRadius.circular(14),
    ),
    clipBehavior: Clip.antiAlias,
    child: (p['image'] as String).isEmpty
        ? Center(child: Icon(p['icon'], color: p['color'], size: 72))
        : Padding(
            padding: const EdgeInsets.all(4),
            child: Image.network(
              p['image'],
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) =>
                  Center(child: Icon(p['icon'], color: p['color'], size: 72)),
            ),
          ),
  );

  Widget _favoritesView(List<Map<String, dynamic>> products) {
    final favorites = context.watch<FavoritesManager>();
    final saved = products
        .where((product) => favorites.contains(product['name'] as String))
        .toList();
    if (saved.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: const [
          SizedBox(height: 140),
          Center(
            child: Icon(Icons.favorite_border, size: 48, color: Colors.grey),
          ),
          Center(
            child: Text('No favorites yet. Open a product and tap the heart.'),
          ),
        ],
      );
    }
    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      itemCount: saved.length,
      separatorBuilder: (_, __) => const Divider(height: 1, indent: 76),
      itemBuilder: (context, index) {
        final product = saved[index];
        return ListTile(
          leading: _thumbnail(product, 52),
          title: Text(product['name'] as String),
          subtitle: Text(
            '${(product['price'] as double).toStringAsFixed(0)} ₸',
          ),
          trailing: IconButton(
            tooltip: 'Remove from favorites',
            onPressed: () => context.read<FavoritesManager>().toggle(
              product['name'] as String,
            ),
            icon: const Icon(Icons.favorite, color: Colors.red),
          ),
          onTap: () => _openDetails(product),
        );
      },
    );
  }

  Widget _badge(Map<String, dynamic> p) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
    decoration: BoxDecoration(
      color: (p['color'] as Color).withValues(alpha: .12),
      borderRadius: BorderRadius.circular(8),
    ),
    child: Text(
      p['badge'],
      style: TextStyle(
        color: p['color'],
        fontSize: 9,
        fontWeight: FontWeight.bold,
      ),
    ),
  );
}
