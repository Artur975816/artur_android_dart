import '../providers/seller_catalog.dart';
import 'checkout_screen.dart';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../cart_manager.dart';
import '../models/product.dart';
import '../widgets/product_image.dart';
import 'cart_screen.dart';

class ProductDetailScreen extends StatefulWidget {
  final Product product;

  const ProductDetailScreen({super.key, required this.product});

  @override
  State<ProductDetailScreen> createState() => _ProductDetailScreenState();
}

class _ProductDetailScreenState extends State<ProductDetailScreen> {
  int _page = 0;

  Product get product => context.read<SellerCatalog>().resolve(widget.product);

  String get _deepLink => 'narxoz://store/product/${product.id}';

  void _showShareSheet() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) {
        final scheme = Theme.of(sheetContext).colorScheme;
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Share product',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 6),
              Text(product.title, maxLines: 2, overflow: TextOverflow.ellipsis),
              const SizedBox(height: 16),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(14, 4, 4, 4),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.link),
                    const SizedBox(width: 10),
                    Expanded(
                      child: SelectableText(
                        _deepLink,
                        style: const TextStyle(fontFamily: 'monospace'),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Copy link',
                      icon: const Icon(Icons.copy),
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(text: _deepLink));
                        if (!sheetContext.mounted) return;
                        Navigator.pop(sheetContext);
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    context.watch<SellerCatalog>();
    final gallery = product.images.isEmpty
        ? <String>[product.imageUrl]
        : product.images;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Product Details'),
        actions: [
          IconButton(
            tooltip: 'Share',
            icon: const Icon(Icons.share_outlined),
            onPressed: _showShareSheet,
          ),
          BlocBuilder<CartBloc, CartState>(
            builder: (context, cart) => IconButton(
              icon: Badge(
                isLabelVisible: cart.count > 0,
                label: Text('${cart.count}'),
                child: const Icon(Icons.shopping_cart_outlined),
              ),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const CartScreen()),
              ),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 20),
        children: [
          SizedBox(
            height: MediaQuery.sizeOf(context).width >= 700 ? 520 : 320,
            child: Center(
              child: Container(
                width: double.infinity,
                constraints: const BoxConstraints(maxWidth: 1100),
                margin: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: Colors.white, // product photos have white background
                  border: Border.all(color: Colors.grey.shade300),
                  borderRadius: BorderRadius.circular(28),
                ),
                clipBehavior: Clip.antiAlias,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    // ---- Photo carousel ----
                    PageView.builder(
                      itemCount: gallery.length,
                      onPageChanged: (i) => setState(() => _page = i),
                      itemBuilder: (_, i) {
                        final image = ProductImage(url: gallery[i]);
                        return Padding(
                          padding: const EdgeInsets.all(18),
                          // Hero only on the first photo (same as the list)
                          child: i == 0
                              ? Hero(
                                  tag: 'product_image_${product.id}',
                                  child: image,
                                )
                              : image,
                        );
                      },
                    ),

                    // ---- Page counter "1 / 3" ----
                    if (gallery.length > 1)
                      Positioned(
                        top: 16,
                        left: 16,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black54,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            '${_page + 1} / ${gallery.length}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w600,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ),

                    // ---- Animated dots ----
                    if (gallery.length > 1)
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 12,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            for (var i = 0; i < gallery.length; i++)
                              AnimatedContainer(
                                duration: const Duration(milliseconds: 250),
                                curve: Curves.easeOut,
                                width: i == _page ? 24 : 8,
                                height: 8,
                                margin: const EdgeInsets.symmetric(
                                  horizontal: 3,
                                ),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(4),
                                  color: i == _page
                                      ? Colors.deepPurple
                                      : Colors.grey.shade300,
                                ),
                              ),
                          ],
                        ),
                      ),

                    // ---- Favorite button ----
                    Positioned(
                      top: 16,
                      right: 16,
                      child: Material(
                        color: Colors.white,
                        elevation: 2,
                        shape: const CircleBorder(),
                        child: Consumer<FavoritesManager>(
                          builder: (context, favorites, _) {
                            final isFav = favorites.contains(product.id);
                            return IconButton(
                              tooltip: isFav
                                  ? 'Remove from favorites'
                                  : 'Add to favorites',
                              onPressed: () => favorites.toggle(product),
                              icon: Icon(
                                isFav ? Icons.favorite : Icons.favorite_border,
                                color: isFav ? Colors.red : Colors.black87,
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  product.title,
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        product.priceLabel,
                        style: const TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.bold,
                          color: Colors.deepPurple,
                        ),
                      ),
                    ),
                    const Icon(Icons.star, color: Colors.amber, size: 22),
                    Text(
                      ' ${product.rating.toStringAsFixed(1)} (${product.reviewCount})',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Chip(
                      label: Text(product.categoryLabel),
                      backgroundColor: Colors.deepPurple.withValues(
                        alpha: 0.12,
                      ),
                      side: BorderSide.none,
                    ),
                    if (product.brand.isNotEmpty) ...[
                      const SizedBox(width: 8),
                      Flexible(
                        child: Chip(
                          label: Text(
                            product.brand,
                            overflow: TextOverflow.ellipsis,
                          ),
                          backgroundColor: scheme.surfaceContainerHighest,
                          side: BorderSide.none,
                        ),
                      ),
                    ],
                    const Spacer(),
                    Text(
                      product.stock > 0
                          ? 'In stock: ${product.stock}'
                          : 'Out of stock',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: product.stock > 0 ? Colors.green : Colors.red,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                const Text(
                  'Description',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                Text(
                  product.description.isEmpty
                      ? 'No description available.'
                      : product.description,
                  style: TextStyle(
                    fontSize: 15,
                    height: 1.6,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),

      // ---- Sticky bottom bar ----
      bottomNavigationBar: SafeArea(
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: scheme.surface,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.08),
                blurRadius: 12,
                offset: const Offset(0, -3),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FilledButton(
                onPressed: product.stock <= 0
                    ? null
                    : () => checkout(
                        context,
                        summary: product.title,
                        total: product.price,
                        items: [
                          CartItem(
                            id: product.id,
                            name: product.title,
                            price: product.price,
                            imageUrl: product.image,
                          ),
                        ],
                      ),
                child: const Text('Buy now'),
              ),
              const SizedBox(height: 6),
              SizedBox(
                height: 54,
                child: ElevatedButton.icon(
                  onPressed: product.stock <= 0
                      ? null
                      : () {
                          context.read<CartBloc>().add(
                            AddProductEvent(product),
                          );
                        },
                  icon: const Icon(Icons.shopping_cart_outlined),
                  label: Text(
                    'Add to Cart • ${product.priceLabel}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.deepPurple,
                    foregroundColor: Colors.white,
                    textStyle: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
