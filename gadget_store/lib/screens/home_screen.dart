import 'lan_tools.dart';
import '../services/lan_sync.dart';

import 'dart:async';

import '../providers/seller_catalog.dart';
import 'orders_screen.dart';

import 'package:flutter/foundation.dart';

import '../auth_cubit.dart';
import 'diary_screen.dart';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter/material.dart';

import '../auth_manager.dart';
import '../cart_manager.dart';
import '../models/product.dart';
import '../services/api_service.dart';
import '../widgets/product_image.dart';
import 'auth_screen.dart';
import 'cart_screen.dart';
import 'product_detail_screen.dart';
import 'vault_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _api = ApiService();

  List<Product> _products = [];
  String? _selectedCategory; // null = All
  String searchQuery = '';
  Timer? _searchDebounce;

  @override
  void dispose() {
    _searchDebounce?.cancel();
    super.dispose();
  }

  int _view = 0;

  // The 3 golden UI states: loading -> success -> error with retry
  bool _isLoading = true;
  String? _errorMessage;
  int _requestId = 0; // ignores stale responses when filters change fast

  @override
  void initState() {
    super.initState();
    _fetchProducts();
  }

  Future<void> _fetchProducts({bool showSpinner = true}) async {
    final requestId = ++_requestId;
    if (showSpinner) {
      setState(() {
        _isLoading = true;
        _errorMessage = null;
      });
    }
    try {
      final products = await _api.fetchProducts(category: _selectedCategory);
      if (!mounted || requestId != _requestId) return;
      setState(() {
        _products = products;
        _isLoading = false;
        _errorMessage = null;
      });
    } on ApiException catch (e) {
      if (!mounted || requestId != _requestId) return;
      if (!showSpinner && _products.isNotEmpty) {
        // Pull-to-refresh failed: keep old data, just tell the user.
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(e.message)));
        return;
      }
      setState(() {
        _isLoading = false;
        _errorMessage = e.message;
      });
    }
  }

  Future<void> _refresh() => _fetchProducts(showSpinner: false);

  void _retry() => _fetchProducts();

  Future<void> _logout() async {
    await context.read<AuthCubit>().logout();
    if (!mounted) return;
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => const AuthScreen()),
      (route) => false,
    );
  }

  void _selectCategory(String? category) {
    if (category == _selectedCategory) return;
    setState(() => _selectedCategory = category);
    _fetchProducts();
  }

  void _openDetails(Product p) => Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => ProductDetailScreen(product: p)),
  );

  void _addToCart(Product p) {
    context.read<CartBloc>().add(AddProductEvent(p));
  }

  List<Product> _filter(List<Product> source) {
    final q = searchQuery.trim().toLowerCase();
    if (q.isEmpty) return source;
    return source
        .where(
          (p) =>
              p.title.toLowerCase().contains(q) ||
              p.brand.toLowerCase().contains(q),
        )
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final favorites = context.watch<FavoritesManager>();
    final user = context.watch<AuthManager>().user;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Gadget Store'),
        actions: [
          if (kIsWeb ||
              (defaultTargetPlatform == TargetPlatform.android ||
                  defaultTargetPlatform == TargetPlatform.iOS))
            IconButton(
              tooltip: 'Photo diary',
              icon: const Icon(Icons.photo_library_outlined),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const DiaryScreen()),
              ),
            ),
          PopupMenuButton<String>(
            tooltip: 'Account',
            icon: CircleAvatar(
              radius: 14,
              backgroundColor: Colors.deepPurple.withValues(alpha: .15),
              child: Text(
                (user?.fullName.isNotEmpty ?? false)
                    ? user!.fullName[0].toUpperCase()
                    : '?',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: Colors.deepPurple,
                ),
              ),
            ),
            onSelected: (value) {
              if (value == 'wallet') {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const WalletScreen()),
                );
              }
              if (value == 'orders') {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const OrdersScreen()),
                );
              }
              if (value == 'logout') _logout();
              if (value == 'vault') {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const VaultScreen()),
                );
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem<String>(
                enabled: false,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      user?.fullName ?? 'Guest',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    if ((user?.email ?? '').isNotEmpty)
                      Text(user!.email, style: const TextStyle(fontSize: 12)),
                  ],
                ),
              ),
              const PopupMenuDivider(),
              if (lanSyncEnabled)
                const PopupMenuItem<String>(
                  value: 'wallet',
                  child: Text('Кошелёк'),
                ),
              const PopupMenuItem<String>(
                value: 'orders',
                child: Text('Мои заказы'),
              ),
              const PopupMenuItem<String>(
                value: 'vault',
                child: Row(
                  children: [
                    Icon(Icons.tune, size: 20),
                    SizedBox(width: 12),
                    Text('Notes & Settings'),
                  ],
                ),
              ),
              const PopupMenuItem<String>(
                value: 'logout',
                child: Row(
                  children: [
                    Icon(Icons.logout, size: 20),
                    SizedBox(width: 12),
                    Text('Log out'),
                  ],
                ),
              ),
            ],
          ),
          BlocBuilder<CartBloc, CartState>(
            builder: (context, cart) => IconButton(
              tooltip: 'Cart (${cart.count})',
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const CartScreen()),
              ),
              icon: Badge(
                isLabelVisible: cart.count > 0,
                label: Text('${cart.count}'),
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
                  _view == 2
                      ? '${_filter(favorites.products).length} saved'
                      : _isLoading
                      ? 'Loading...'
                      : '${_filter(_products.map(context.watch<SellerCatalog>().resolve).toList()).length} products • pull down to refresh',
                  style: TextStyle(color: Colors.grey.shade600),
                ),
                const SizedBox(height: 12),
                TextField(
                  onChanged: (value) {
                    _searchDebounce?.cancel();
                    _searchDebounce = Timer(
                      const Duration(milliseconds: 250),
                      () {
                        setState(() => searchQuery = value);
                      },
                    );
                  },
                  decoration: InputDecoration(
                    hintText: 'Search products...',
                    prefixIcon: const Icon(Icons.search),
                    filled: true,
                    fillColor: Theme.of(context)
                        .colorScheme
                        .surfaceContainerHighest,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (_view != 2) _categoryChips(),
          Expanded(child: _body(favorites)),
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
            label: 'Saved (${favorites.count})',
          ),
        ],
      ),
    );
  }

  Widget _categoryChips() => SizedBox(
    height: 48,
    child: ListView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: ChoiceChip(
            label: const Text('All'),
            selected: _selectedCategory == null,
            onSelected: (_) => _selectCategory(null),
          ),
        ),
        for (final c in ApiService.categories)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: ChoiceChip(
              label: Text(c.label),
              selected: _selectedCategory == c.slug,
              onSelected: (_) => _selectCategory(c.slug),
            ),
          ),
      ],
    ),
  );

  Widget _body(FavoritesManager favorites) {
    // Saved tab works offline: favorites are stored on disk.
    if (_view == 2) return _favoritesView(_filter(favorites.products));

    // State 1: Loading
    if (_isLoading) return const Center(child: CircularProgressIndicator());

    // State 3: Error with Retry
    if (_errorMessage != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.wifi_off, size: 64, color: Colors.red),
              const SizedBox(height: 12),
              Text(
                _errorMessage!,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 16),
              ),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                onPressed: _retry,
                icon: const Icon(Icons.refresh),
                label: const Text('Retry Connection'),
              ),
            ],
          ),
        ),
      );
    }

    // State 2: Success (with pull-to-refresh)
    final catalog = context.watch<SellerCatalog>();
    final filtered = _filter(_products.map(catalog.resolve).toList());
    return RefreshIndicator(
      onRefresh: _refresh,
      child: filtered.isEmpty
          ? ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: const [
                SizedBox(height: 140),
                Center(child: Text('No products found')),
              ],
            )
          : _view == 0
          ? _listView(filtered)
          : _gridView(filtered),
    );
  }

  Widget _listView(List<Product> products) => ListView.separated(
    physics: const AlwaysScrollableScrollPhysics(),
    padding: const EdgeInsets.only(bottom: 12),
    itemCount: products.length,
    separatorBuilder: (_, __) => const Divider(height: 1, indent: 84),
    itemBuilder: (context, index) {
      final p = products[index];
      return ListTile(
        onTap: () => _openDetails(p),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        leading: _thumbnail(p, 56),
        title: Text(
          p.title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: Row(
          children: [
            const Icon(Icons.star, size: 14, color: Colors.amber),
            Flexible(
              child: Text(
                ' ${p.rating.toStringAsFixed(1)}  •  ${p.categoryLabel}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 11),
              ),
            ),
          ],
        ),
        trailing: SizedBox(
          width: 84,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                p.priceLabel,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  color: Colors.deepPurple,
                ),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: 'Add to cart',
                onPressed: () => _addToCart(p),
                icon: const Icon(Icons.add_shopping_cart, size: 20),
              ),
            ],
          ),
        ),
      );
    },
  );

  Widget _gridView(List<Product> products) => LayoutBuilder(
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
          return Card(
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
                    Expanded(
                      child: Container(
                        width: double.infinity,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        padding: const EdgeInsets.all(6),
                        child: Hero(
                          tag: 'product_image_${p.id}',
                          child: ProductImage(url: p.image),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      p.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        const Icon(Icons.star, color: Colors.amber, size: 15),
                        Text(' ${p.rating.toStringAsFixed(1)}'),
                      ],
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(
                          child: Text(
                            p.priceLabel,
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
                          tooltip: 'Add to cart',
                          onPressed: () => _addToCart(p),
                          icon: const Icon(Icons.add_shopping_cart, size: 20),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      );
    },
  );

  Widget _thumbnail(Product p, double size) => Container(
    width: size,
    height: size,
    padding: EdgeInsets.all(size * .08),
    decoration: BoxDecoration(
      color: Colors.white,
      border: Border.all(color: Colors.grey.shade200),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Hero(
      tag: 'product_image_${p.id}',
      child: ProductImage(url: p.image),
    ),
  );

  Widget _favoritesView(List<Product> saved) {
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
      separatorBuilder: (_, __) => const Divider(height: 1, indent: 84),
      itemBuilder: (context, index) {
        final product = context.read<SellerCatalog>().resolve(saved[index]);
        return ListTile(
          leading: _thumbnail(product, 56),
          title: Text(
            product.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          subtitle: Text(product.priceLabel),
          trailing: IconButton(
            tooltip: 'Remove from favorites',
            onPressed: () => context.read<FavoritesManager>().toggle(product),
            icon: const Icon(Icons.favorite, color: Colors.red),
          ),
          onTap: () => _openDetails(product),
        );
      },
    );
  }

  Widget _badge(Product p) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
    decoration: BoxDecoration(
      color: Colors.deepPurple.withValues(alpha: .12),
      borderRadius: BorderRadius.circular(8),
    ),
    child: Text(
      p.categoryLabel.toUpperCase(),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(
        color: Colors.deepPurple,
        fontSize: 9,
        fontWeight: FontWeight.bold,
      ),
    ),
  );
}
