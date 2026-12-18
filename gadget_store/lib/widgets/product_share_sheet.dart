import 'package:flutter/material.dart';

import '../services/product_links.dart';
import '../services/share_native.dart'
    if (dart.library.js_interop) '../services/share_web.dart';

class ProductShareSheet extends StatefulWidget {
  const ProductShareSheet({super.key, required this.title, required this.id});
  final String title;
  final int id;
  @override
  State<ProductShareSheet> createState() => _ProductShareSheetState();
}

class _ProductShareSheetState extends State<ProductShareSheet> {
  late final links = ProductLinks.shareLinks(widget.id);
  int index = 0;
  String? status;

  Future<void> send(String url, {required bool copy}) async {
    var ok = false;
    try {
      ok = await (copy ? copyLink(url) : shareProduct(widget.title, url));
    } catch (_) {}
    if (!mounted) return;
    setState(
      () => status = ok
          ? (copy ? 'Ссылка скопирована' : null)
          : 'Выделите ссылку и скопируйте её вручную.',
    );
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Поделиться товаром',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 6),
          Text(widget.title, maxLines: 2, overflow: TextOverflow.ellipsis),
          const SizedBox(height: 14),
          FutureBuilder<List<Uri>>(
            future: links,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return const Text('Не удалось получить адрес магазина.');
              }
              final options = snapshot.data;
              if (options == null) return const LinearProgressIndicator();
              final uri = options[index];
              final url = uri.toString();
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (options.length > 1)
                    DropdownButton<int>(
                      value: index,
                      isExpanded: true,
                      items: [
                        for (var i = 0; i < options.length; i++)
                          DropdownMenuItem(
                            value: i,
                            child: Text(options[i].host),
                          ),
                      ],
                      onChanged: (i) => setState(() {
                        index = i ?? 0;
                        status = null;
                      }),
                    ),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Theme.of(context)
                          .colorScheme
                          .surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: SelectableText(url),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    uri.scheme == 'narxoz'
                        ? 'Эта ссылка открывается в установленном приложении.'
                        : ProductLinks.localOnly(uri)
                        ? 'Ссылка доступна только на этом устройстве. Для отправки на телефон откройте сайт по адресу Phone из окна сервера.'
                        : 'Получатель должен быть в той же сети. После входа покупателем откроется карточка товара.',
                  ),
                  const SizedBox(height: 14),
                  if (canShare)
                    FilledButton.icon(
                      onPressed: () => send(url, copy: false),
                      icon: const Icon(Icons.share_outlined),
                      label: const Text('Поделиться'),
                    ),
                  OutlinedButton.icon(
                    onPressed: () => send(url, copy: true),
                    icon: const Icon(Icons.copy),
                    label: const Text('Скопировать ссылку'),
                  ),
                  if (status != null)
                    Semantics(
                      liveRegion: true,
                      child: Text(status!, textAlign: TextAlign.center),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    ),
  );
}
