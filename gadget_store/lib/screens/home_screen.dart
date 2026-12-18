import '../widgets/server_status.dart';
import '../services/product_links.dart';
import 'lan_tools.dart';
import '../services/lan_sync.dart';

import 'dart:async';

import '../providers/seller_catalog.dart';
import 'orders_screen.dart';

import 'package:flutter/foundation.dart';

import '../providers/auth_cubit.dart';
import 'diary_screen.dart';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter/material.dart';

import '../providers/auth_manager.dart';
import '../providers/cart_manager.dart';
import '../models/product.dart';
import '../services/api_service.dart';
import '../widgets/product_image.dart';
import 'auth_screen.dart';
import 'cart_screen.dart';
import 'product_detail_screen.dart';
import 'vault_screen.dart';

enum _Sort {
  standard('По умолчанию'),
  cheaper('Сначала дешевле'),
  higher('Сначала дороже'),
  rating('По рейтингу');

  const _Sort(this.label);
  final String label;
}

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
  late final ProductLinks _links;
  int? _pendingId;

  void _openPendingProduct() {
    _pendingId = _links.take() ?? _pendingId;
    if (_pendingId == null || _isLoading || _errorMessage != null) return;
    if (_selectedCategory != null) {
      _selectCategory(null);
      return;
    }
    final product = _products.where((p) => p.id == _pendingId).firstOrNull;
    _pendingId = null;
    if (product != null) {
      _openDetails(product);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Товар не найден в каталоге')),
      );
    }
  }

  @override
  void dispose() {
    _links.removeListener(_openPendingProduct);
    _searchDebounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  int _view = 1;
  _Sort _sort = _Sort.standard;
  bool _available = false;
  final _search = TextEditingController();

  void _reset() {
    _searchDebounce?.cancel();
    _search.clear();
    setState(() {
      searchQuery = '';
      _available = false;
      _sort = _Sort.standard;
    });
    _selectCategory(null);
  }

  // The 3 golden UI states: loading -> success -> error with retry
  bool _isLoading = true;
  String? _errorMessage;
  int _requestId = 0; // ignores stale responses when filters change fast

  @override
  void initState() {
    super.initState();
    _links = context.read<ProductLinks>()..addListener(_openPendingProduct);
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
      _openPendingProduct();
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
    final result = source.where((product) {
      if (_view != 2 && _available && product.stock <= 0) return false;
      return product.title.toLowerCase().contains(q) ||
          product.brand.toLowerCase().contains(q);
    }).toList();
    switch (_sort) {
      case _Sort.cheaper:
        result.sort((a, b) => a.price.compareTo(b.price));
      case _Sort.higher:
        result.sort((a, b) => b.price.compareTo(a.price));
      case _Sort.rating:
        result.sort((a, b) => b.rating.compareTo(a.rating));
      case _Sort.standard:
        break;
    }
    return result;
  }

  @override
  Widget build(BuildContext context) {
    final favorites = context.watch<FavoritesManager>();
    final user = context.watch<AuthManager>().user;
    return Scaffold(
      appBar: AppBar(
        title: const FittedBox(
          fit: BoxFit.scaleDown,
          child: Text('Gadget Store'),
        ),
        bottom: lanSyncEnabled ? const ServerStatus() : null,
        actions: [
          IconButton(
            tooltip: 'Баланс и бонусы',
            icon: const Icon(Icons.account_balance_wallet_outlined),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const WalletScreen()),
            ),
          ),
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
              const PopupMenuItem<String>(
                value: 'wallet',
                child: Text('Кошелёк и бонусы'),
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
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1240),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _search,
                        onChanged: (value) {
                          _searchDebounce?.cancel();
                          _searchDebounce = Timer(
                            const Duration(milliseconds: 250),
                            () => setState(() => searchQuery = value),
                          );
                        },
                        decoration: InputDecoration(
                          hintText: 'Поиск по названию или бренду',
                          prefixIcon: const Icon(Icons.search),
                          suffixIcon: searchQuery.isEmpty
                              ? null
                              : IconButton(
                                  tooltip: 'Очистить поиск',
                                  icon: const Icon(Icons.close),
                                  onPressed: () {
                                    _searchDebounce?.cancel();
                                    _search.clear();
                                    setState(() => searchQuery = '');
                                  },
                                ),
                          filled: true,
                          fillColor: Theme.of(context)
                              .colorScheme
                              .surfaceContainer,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    PopupMenuButton<_Sort>(
                      tooltip: 'Сортировка',
                      initialValue: _sort,
                      icon: Icon(
                        Icons.sort_rounded,
                        color: _sort == _Sort.standard
                            ? null
                            : Theme.of(context).colorScheme.primary,
                      ),
                      onSelected: (value) => setState(() => _sort = value),
                      itemBuilder: (_) => [
                        for (final sort in _Sort.values)
                          PopupMenuItem(value: sort, child: Text(sort.label)),
                      ],
                    ),
                  ],
                ),
              ),
              if (_view != 2) _categoryChips(),
              Expanded(child: _body(favorites)),
            ],
          ),
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _view,
        onDestinationSelected: (i) => setState(() => _view = i),
        destinations: [
          const NavigationDestination(
            icon: Icon(Icons.view_list),
            label: 'Список',
          ),
          const NavigationDestination(
            icon: Icon(Icons.grid_view),
            label: 'Витрина',
          ),
          NavigationDestination(
            icon: const Icon(Icons.favorite_border),
            label: 'Избранное (${favorites.count})',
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
            label: const Text('Все'),
            selected: _selectedCategory == null,
            onSelected: (_) => _selectCategory(null),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: FilterChip(
            label: const Text('В наличии'),
            selected: _available,
            onSelected: (value) => setState(() => _available = value),
          ),
        ),
        for (final c in ApiService.categories)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: ChoiceChip(
              label: Text(switch (c.slug) {
                'smartphones' => 'Смартфоны',
                'mobile-accessories' => 'Аксессуары',
                'laptops' => 'Ноутбуки',
                'tablets' => 'Планшеты',
                _ => c.label,
              }),
              selected: _selectedCategory == c.slug,
              onSelected: (_) => _selectCategory(c.slug),
            ),
          ),
      ],
    ),
  );

  Widget _body(FavoritesManager favorites) {
    // Saved tab works offline: favorites are stored on disk.
    final catalog = context.watch<SellerCatalog>();
    if (_view == 2) {
      final saved = favorites.products.map(catalog.resolve).toList();
      return _favoritesView(_filter(saved));
    }

    // State 1: Loading
    if (_isLoading) return const Center(child: CircularProgressIndicator());

    // State 3: Error with Retry
    if (_errorMessage != null) {
      return SingleChildScrollView(
        child: Center(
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
                  label: const Text('Повторить'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    // State 2: Success (with pull-to-refresh)
    final filtered = _filter(_products.map(catalog.resolve).toList());
    return RefreshIndicator(
      onRefresh: _refresh,
      child: filtered.isEmpty
          ? _noResults()
          : _view == 0
          ? _listView(filtered)
          : _gridView(filtered),
    );
  }

  Widget _listView(List<Product> products) => ListView.separated(
    physics: const AlwaysScrollableScrollPhysics(),
    padding: const EdgeInsets.only(bottom: 12),
    itemCount: products.length,
    separatorBuilder: (_, _) => const Divider(height: 1, indent: 84),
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
                constraints: const BoxConstraints.tightFor(
                  width: 40,
                  height: 32,
                ),
                padding: EdgeInsets.zero,
                style: IconButton.styleFrom(
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                tooltip: 'Add to cart',
                onPressed: p.stock > 0 ? () => _addToCart(p) : null,
                icon: const Icon(Icons.add_shopping_cart, size: 20),
              ),
            ],
          ),
        ),
      );
    },
  );

  Widget _noResults() => ListView(
    physics: const AlwaysScrollableScrollPhysics(),
    padding: const EdgeInsets.all(24),
    children: [
      const Icon(Icons.search_off, size: 48),
      const Center(child: Text('Ничего не найдено')),
      Center(
        child: TextButton(
          onPressed: _reset,
          child: const Text('Сбросить фильтры'),
        ),
      ),
    ],
  );

  Widget _gridView(List<Product> products) {
    final favorites = context.watch<FavoritesManager>();
    final featured = products.where((p) => p.stock > 0 && p.rating > 0).toList()
      ..sort((a, b) => b.rating.compareTo(a.rating));
    final showTop =
        searchQuery.trim().isEmpty &&
        _sort == _Sort.standard &&
        featured.length >= 3;
    return CustomScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        if (showTop)
          SliverToBoxAdapter(
            child: _TopPicks(
              products: featured.take(3).toList(),
              onOpen: _openDetails,
            ),
          ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Каталог · ${products.length}',
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                if (_sort != _Sort.standard)
                  TextButton.icon(
                    onPressed: () => setState(() => _sort = _Sort.standard),
                    label: Text(_sort.label),
                    icon: const Icon(Icons.close, size: 16),
                  ),
              ],
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 20),
          sliver: SliverGrid.builder(
            itemCount: products.length,
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: (MediaQuery.sizeOf(context).width / 185)
                  .floor()
                  .clamp(2, 5),
              crossAxisSpacing: 10,
              mainAxisSpacing: 12,
              mainAxisExtent:
                  (MediaQuery.sizeOf(context).width < 600 ? 279 : 325) +
                  (MediaQuery.textScalerOf(context).scale(14) - 14).clamp(
                        0,
                        40,
                      ) *
                      5,
            ),
            itemBuilder: (context, index) {
              final product = products[index];
              final saved = favorites.contains(product.id);
              final colors = Theme.of(context).colorScheme;
              return Card(
                margin: EdgeInsets.zero,
                elevation: 0,
                color: colors.surfaceContainerLow,
                clipBehavior: Clip.antiAlias,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                  side: BorderSide(
                    color: colors.outlineVariant.withValues(alpha: .55),
                  ),
                ),
                child: InkWell(
                  onTap: () => _openDetails(product),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            ColoredBox(
                              color: Colors.white,
                              child: Padding(
                                padding: const EdgeInsets.all(14),
                                child: Hero(
                                  tag: 'product_image_${product.id}',
                                  child: ProductImage(url: product.image),
                                ),
                              ),
                            ),
                            Positioned(
                              top: 2,
                              right: 2,
                              child: IconButton(
                                style: IconButton.styleFrom(
                                  backgroundColor: Colors.white.withValues(
                                    alpha: .9,
                                  ),
                                ),
                                tooltip: saved
                                    ? 'Убрать из избранного'
                                    : 'В избранное',
                                onPressed: () => favorites.toggle(product),
                                icon: Icon(
                                  saved
                                      ? Icons.favorite
                                      : Icons.favorite_border,
                                  color: saved ? Colors.pink : Colors.black87,
                                  size: 20,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 10, 10, 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Icon(
                                  Icons.star_rounded,
                                  color: Color(0xFFF3A307),
                                  size: 17,
                                ),
                                Text(
                                  product.rating.toStringAsFixed(1),
                                  style: const TextStyle(fontSize: 12),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    product.stock > 0
                                        ? 'В наличии'
                                        : 'Нет в наличии',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: colors.onSurfaceVariant,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              product.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                                height: 1.2,
                              ),
                            ),
                            Row(
                              children: [
                                Expanded(
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: Alignment.centerLeft,
                                    child: Text(
                                      product.priceLabel,
                                      style: const TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                ),
                                IconButton.filled(
                                  tooltip: 'В корзину',
                                  onPressed: product.stock > 0
                                      ? () => _addToCart(product)
                                      : null,
                                  icon: const Icon(
                                    Icons.add_shopping_cart,
                                    size: 19,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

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
    if (saved.isEmpty && searchQuery.trim().isNotEmpty) return _noResults();
    if (saved.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: const [
          SizedBox(height: 140),
          Center(
            child: Icon(Icons.favorite_border, size: 48, color: Colors.grey),
          ),
          Center(child: Text('Нажмите на сердце, чтобы сохранить товар.')),
        ],
      );
    }
    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      itemCount: saved.length,
      separatorBuilder: (_, _) => const Divider(height: 1, indent: 84),
      itemBuilder: (context, index) {
        final product = saved[index];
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
}

class _TopPicks extends StatelessWidget {
  const _TopPicks({required this.products, required this.onOpen});
  final List<Product> products;
  final ValueChanged<Product> onOpen;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(left: 4, bottom: 10),
            child: Text(
              'Высокий рейтинг',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
            ),
          ),
          LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              final count = width >= 900
                  ? 3
                  : width >= 600
                  ? 2
                  : 1;
              final cardWidth = count == 3
                  ? (width - 24) / 3
                  : (width - 26) / count;
              return SizedBox(
                height: 140,
                child: Scrollbar(
                  child: ListView.separated(
                    primary: false,
                    scrollDirection: Axis.horizontal,
                    itemCount: products.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 12),
                    itemBuilder: (context, index) {
                      final product = products[index];
                      return SizedBox(
                        width: cardWidth,
                        child: Material(
                          color: const [
                            Color(0xff392578),
                            Color(0xff154e52),
                            Color(0xff73314a),
                          ][index],
                          clipBehavior: Clip.antiAlias,
                          borderRadius: BorderRadius.circular(20),
                          child: InkWell(
                            onTap: () => onOpen(product),
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            const Icon(
                                              Icons.star_rounded,
                                              color: Color(0xffffd257),
                                              size: 18,
                                            ),
                                            Text(
                                              ' ${product.rating.toStringAsFixed(2)}',
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ],
                                        ),
                                        Flexible(
                                          child: Text(
                                            product.title,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontWeight: FontWeight.w700,
                                              fontSize: 17,
                                              height: 1.15,
                                            ),
                                          ),
                                        ),
                                        FittedBox(
                                          fit: BoxFit.scaleDown,
                                          child: Row(
                                            children: [
                                              Text(
                                                product.priceLabel,
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                              const SizedBox(width: 10),
                                              const Icon(
                                                Icons.arrow_forward_rounded,
                                                color: Colors.white,
                                                size: 18,
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  SizedBox(
                                    width: cardWidth * .34,
                                    child: ProductImage(url: product.image),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}
