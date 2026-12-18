import '../widgets/server_status.dart';
import 'reviews_screen.dart';
import '../widgets/product_image.dart';
import 'lan_tools.dart';
import '../providers/delivery_notices.dart';
import '../services/lan_sync.dart';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/auth_manager.dart';
import '../models/product.dart';
import '../providers/seller_catalog.dart';
import '../services/api_service.dart';
import 'role_screen.dart';

class SellerScreen extends StatefulWidget {
  const SellerScreen({super.key, required this.user});
  final AuthUser user;

  @override
  State<SellerScreen> createState() => _SellerScreenState();
}

class _SellerScreenState extends State<SellerScreen> {
  String query = '';
  bool onlyMine = false;
  late Future<List<Product>> products = ApiService().fetchProducts();

  Future<void> edit(Product product, SellerCatalog catalog) async {
    final updated = await Navigator.of(context).push<Product>(
      MaterialPageRoute(builder: (_) => _ProductEditor(product: product)),
    );
    if (updated == null || !mounted) return;
    try {
      await catalog.save(
        widget.user.username,
        updated,
        token: context.read<AuthManager>().accessToken,
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Не удалось сохранить карточку')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final catalog = context.watch<SellerCatalog>();
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const FittedBox(
            fit: BoxFit.scaleDown,
            child: Text('Кабинет продавца'),
          ),
          actions: [
            if (lanSyncEnabled)
              IconButton(
                icon: const Icon(Icons.chat_outlined),
                tooltip: 'Чаты заказов',
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const SellerChats()),
                ),
              ),
            if (lanSyncEnabled) const ReceivedReviewsButton(),
            const RoleLogout(),
          ],
          bottom: PreferredSize(
            preferredSize: Size.fromHeight(lanSyncEnabled ? 90 : 48),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (lanSyncEnabled) const ServerStatus(),
                const TabBar(
                  tabs: [
                    Tab(text: 'Карточки'),
                    Tab(text: 'Рейтинг'),
                  ],
                ),
              ],
            ),
          ),
        ),
        body: TabBarView(
          children: [
            FutureBuilder(
              future: products,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  return Center(
                    child: FilledButton(
                      onPressed: () => setState(
                        () => products = ApiService().fetchProducts(),
                      ),
                      child: const Text('Ошибка загрузки · Повторить'),
                    ),
                  );
                }
                final items = snapshot.data!.map(catalog.resolve).toList();
                if (items.isEmpty) {
                  return const Center(child: Text('Карточек пока нет'));
                }
                final mine = items.where(
                  (item) => catalog.owner(item.id) == widget.user.username,
                );
                final matches = (onlyMine ? mine : items)
                    .where(
                      (item) =>
                          item.title.toLowerCase().contains(query) ||
                          item.brand.toLowerCase().contains(query),
                    )
                    .toList();
                return Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 960),
                    child: Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                          child: TextField(
                            onChanged: (value) => setState(
                              () => query = value.trim().toLowerCase(),
                            ),
                            decoration: const InputDecoration(
                              prefixIcon: Icon(Icons.search),
                              hintText: 'Название или бренд',
                              filled: true,
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 12,
                            children: [
                              FilterChip(
                                label: Text('Мои товары · ${mine.length}'),
                                selected: onlyMine,
                                onSelected: (value) =>
                                    setState(() => onlyMine = value),
                              ),
                              Text('Найдено: ${matches.length}'),
                            ],
                          ),
                        ),
                        Expanded(
                          child: matches.isEmpty
                              ? Center(
                                  child: Text(
                                    onlyMine && mine.isEmpty
                                        ? 'Отредактируйте свободный товар, чтобы закрепить его за собой.'
                                        : 'Попробуйте другой запрос',
                                    textAlign: TextAlign.center,
                                  ),
                                )
                              : ListView.builder(
                                  itemCount: matches.length,
                                  itemBuilder: (context, index) {
                                    final product = matches[index];
                                    final owner = catalog.owner(product.id);
                                    return ListTile(
                                      leading: SizedBox.square(
                                        dimension: 54,
                                        child: ProductImage(url: product.image),
                                      ),
                                      title: Text(product.title),
                                      isThreeLine: true,
                                      subtitle: Text(
                                        '${product.priceLabel} · Остаток: ${product.stock} шт.\n${owner ?? "Свободная карточка"}',
                                      ),
                                      trailing: IconButton(
                                        icon: const Icon(Icons.edit_outlined),
                                        tooltip: 'Редактировать',
                                        onPressed:
                                            owner == null ||
                                                owner == widget.user.username
                                            ? () => edit(product, catalog)
                                            : null,
                                      ),
                                    );
                                  },
                                ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
            ListView(
              children: [
                const ListTile(
                  title: Text('Рейтинг продавцов'),
                  subtitle: Text('Средняя оценка закреплённых товаров'),
                ),
                if (catalog.ranking.isEmpty)
                  const ListTile(title: Text('Оценок пока нет')),
                for (final (index, entry) in catalog.ranking.indexed)
                  ListTile(
                    leading: Text('${index + 1}'),
                    title: Text(entry.seller),
                    trailing: Text('★ ${entry.rating.toStringAsFixed(2)}'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ProductEditor extends StatefulWidget {
  const _ProductEditor({required this.product});
  final Product product;

  @override
  State<_ProductEditor> createState() => _ProductEditorState();
}

class _ProductEditorState extends State<_ProductEditor> {
  final form = GlobalKey<FormState>();
  late final title = TextEditingController(text: widget.product.title);
  late final description = TextEditingController(
    text: widget.product.description,
  );
  late final price = TextEditingController(
    text: widget.product.price.toString(),
  );
  late final stock = TextEditingController(
    text: widget.product.stock.toString(),
  );
  double? get parsedPrice =>
      double.tryParse(price.text.trim().replaceAll(',', '.'));

  @override
  void dispose() {
    for (final controller in [title, description, price, stock]) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Редактирование карточки')),
    body: SafeArea(
      child: Form(
        key: form,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextFormField(
              controller: title,
              decoration: const InputDecoration(labelText: 'Название'),
              validator: (value) =>
                  value!.trim().isEmpty ? 'Введите название' : null,
            ),
            TextFormField(
              controller: description,
              maxLines: 4,
              decoration: const InputDecoration(labelText: 'Описание'),
            ),
            TextFormField(
              controller: price,
              decoration: const InputDecoration(labelText: 'Цена'),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              validator: (_) {
                final value = parsedPrice;
                return value != null && value.isFinite && value >= 0
                    ? null
                    : 'Введите корректную цену';
              },
            ),
            TextFormField(
              controller: stock,
              decoration: const InputDecoration(labelText: 'Остаток'),
              keyboardType: TextInputType.number,
              validator: (value) => (int.tryParse(value!.trim()) ?? -1) >= 0
                  ? null
                  : 'Введите целое число от 0',
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () {
                if (!form.currentState!.validate()) return;
                Navigator.pop(
                  context,
                  Product.fromJson({
                    ...widget.product.toJson(),
                    'title': title.text.trim(),
                    'description': description.text.trim(),
                    'price': parsedPrice!,
                    'stock': int.parse(stock.text.trim()),
                  }),
                );
              },
              child: const Text('Сохранить'),
            ),
          ],
        ),
      ),
    ),
  );
}

class SellerChats extends StatelessWidget {
  const SellerChats({super.key});
  @override
  Widget build(BuildContext context) {
    final entries = context.watch<DeliveryNotices>().deliveries.toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Чаты заказов')),
      body: entries.isEmpty
          ? const Center(child: Text('Покупатели пока не пригласили вас в чат'))
          : ListView(
              children: [
                for (final entry in entries)
                  ListTile(
                    title: Text(entry.order.summary),
                    trailing: const Icon(Icons.chat_outlined),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => OrderChatScreen(orderId: entry.id),
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}
