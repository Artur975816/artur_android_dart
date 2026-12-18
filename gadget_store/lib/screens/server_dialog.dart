import 'package:flutter/material.dart';

import '../services/discovery_stub.dart'
    if (dart.library.io) '../services/discovery_io.dart';
import '../services/lan_sync.dart';

class ServerDialog extends StatefulWidget {
  const ServerDialog({super.key});
  @override
  State<ServerDialog> createState() => _ServerDialogState();
}

class _ServerDialogState extends State<ServerDialog> {
  final field = TextEditingController(text: lanServerAddress);
  bool busy = false;
  String? error;
  List<String> servers = [];
  @override
  void dispose() {
    field.dispose();
    super.dispose();
  }

  Future<void> search() async {
    setState(() {
      busy = true;
      error = null;
      servers = [];
    });
    List<String> result = [];
    try {
      result = await findStores();
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      busy = false;
      servers = result;
      if (result.isEmpty) {
        error = 'Поиск не нашёл ПК. Введите IPv4 из окна START.cmd.';
      }
      if (result.length == 1) field.text = result.single;
    });
  }

  Future<void> save() async {
    setState(() {
      busy = true;
      error = null;
    });
    final ok = await saveLanServer(field.text);
    if (!mounted) return;
    if (ok) {
      Navigator.pop(context, true);
      return;
    }
    setState(() {
      busy = false;
      error = 'Нет ответа магазина. Проверьте IP, запуск START.cmd и доступ к порту 8082.';
    });
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Сервер магазина'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'Сверьте IP с окном на своём ноутбуке. Подключайтесь только к знакомому серверу.',
          ),
          OutlinedButton.icon(
            onPressed: busy ? null : search,
            icon: const Icon(Icons.wifi_find),
            label: const Text('Найти в сети'),
          ),
          for (final ip in servers)
            TextButton(
              onPressed: busy
                  ? null
                  : () {
                      field.text = ip;
                    },
              child: Text(ip),
            ),
          TextField(
            controller: field,
            enabled: !busy,
            keyboardType: TextInputType.url,
            decoration: const InputDecoration(
              labelText: 'IPv4 компьютера',
              hintText: '192.168.1.10',
            ),
          ),
          if (busy) const LinearProgressIndicator(),
          if (error != null)
            Text(
              error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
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
        onPressed: busy ? null : save,
        child: const Text('Проверить и подключить'),
      ),
    ],
  );
}
