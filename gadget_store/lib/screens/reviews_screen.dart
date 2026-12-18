import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/auth_manager.dart';
import '../providers/delivery_notices.dart';
import '../services/lan_sync.dart';

class WriteReviewsScreen extends StatelessWidget {
  const WriteReviewsScreen({super.key, required this.orderId});
  final String orderId;

  @override
  Widget build(BuildContext context) {
    final store = context.watch<DeliveryNotices>();
    return Scaffold(
      appBar: AppBar(title: const Text('Отзывы о заказе')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          for (final (target, label, username) in [
            ('courier', 'Курьер', store.courierFor(orderId)),
            ('seller', 'Продавец', store.sellerFor(orderId) ?? 'Gadget Store'),
          ])
            if (username != null)
              Card(
                child: ListTile(
                  title: Text('$label · $username'),
                  onTap: () => showDialog<void>(
                    context: context,
                    builder: (_) => _ReviewEditor(
                      store: store,
                      id: orderId,
                      target: target,
                      title: label,
                    ),
                  ),
                  subtitle: Text(switch (store.reviewFor(orderId, target)) {
                    null => 'Поставить оценку',
                    final value => '${value.stars} ★ ${value.comment}',
                  }),
                  trailing: const Icon(Icons.chevron_right),
                ),
              ),
          if (store.sellerFor(orderId) == null)
            const ListTile(
              title: Text(
                'У заказа нет отдельного продавца. Оценка останется у магазина.',
              ),
            ),
        ],
      ),
    );
  }
}

class _ReviewEditor extends StatefulWidget {
  const _ReviewEditor({
    required this.store,
    required this.id,
    required this.target,
    required this.title,
  });
  final DeliveryNotices store;
  final String id, target, title;
  @override
  State<_ReviewEditor> createState() => _ReviewEditorState();
}

class _ReviewEditorState extends State<_ReviewEditor> {
  late final existing = widget.store.reviewFor(widget.id, widget.target);
  late final comment = TextEditingController(text: existing?.comment);
  late int stars = existing?.stars ?? 0;
  bool busy = false;
  String? error;

  @override
  void dispose() {
    comment.dispose();
    super.dispose();
  }

  Future<void> save() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.store.review(
        widget.id,
        widget.target,
        stars,
        comment.text.trim(),
      );
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) {
        setState(() {
          busy = false;
          error = 'Не удалось сохранить отзыв';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text('Отзыв · ${widget.title}'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var value = 1; value <= 5; value++)
                  IconButton(
                    tooltip: 'Оценка $value',
                    onPressed: busy
                        ? null
                        : () => setState(() => stars = value),
                    icon: Icon(
                      value <= stars ? Icons.star : Icons.star_outline,
                      color: Colors.amber.shade700,
                      size: 32,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: comment,
            enabled: !busy,
            maxLength: 500,
            maxLines: 3,
            decoration: InputDecoration(
              labelText: 'Комментарий (необязательно)',
              errorText: error,
            ),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: busy ? null : () => Navigator.pop(context),
        child: const Text('Отмена'),
      ),
      FilledButton(
        onPressed: busy || stars == 0 ? null : save,
        child: const Text('Сохранить'),
      ),
    ],
  );
}

class ReceivedReviewsButton extends StatelessWidget {
  const ReceivedReviewsButton({super.key});
  @override
  Widget build(BuildContext context) => IconButton(
    icon: const Icon(Icons.reviews_outlined),
    tooltip: 'Отзывы',
    onPressed: () => Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const _ReceivedReviewsScreen()),
    ),
  );
}

class _ReceivedReviewsScreen extends StatefulWidget {
  const _ReceivedReviewsScreen();
  @override
  State<_ReceivedReviewsScreen> createState() => _ReceivedReviewsScreenState();
}

class _ReceivedReviewsScreenState extends State<_ReceivedReviewsScreen> {
  late Future<Map<String, dynamic>> reviews;
  Future<Map<String, dynamic>> load() =>
      lanRequest('reviews', token: context.read<AuthManager>().accessToken);

  @override
  void initState() {
    super.initState();
    reviews = load();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Полученные отзывы')),
    body: FutureBuilder(
      future: reviews,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(
            child: FilledButton(
              onPressed: () => setState(() => reviews = load()),
              child: const Text('Повторить загрузку'),
            ),
          );
        }
        final items = snapshot.data!['reviews'] as List;
        if (items.isEmpty) return const Center(child: Text('Отзывов пока нет'));
        return RefreshIndicator(
          onRefresh: () async {
            setState(() => reviews = load());
            await reviews;
          },
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(16),
            children: [
              for (final item in items)
                ListTile(
                  title: Text('${item['stars']} ★ · ${item['summary']}'),
                  subtitle: Text(item['comment'] as String),
                ),
            ],
          ),
        );
      },
    ),
  );
}
