import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:provider/provider.dart';

import '../providers/delivery_notices.dart';
import '../services/lan_sync.dart';

class ServerStatus extends StatelessWidget implements PreferredSizeWidget {
  const ServerStatus({super.key});
  @override
  Size get preferredSize => const Size.fromHeight(42);
  @override
  Widget build(BuildContext context) {
    final state = context.select<DeliveryNotices?, bool?>(
      (store) => store?.connected,
    );
    final address = kIsWeb ? Uri.base.authority : lanServerAddress;
    final label = state == null
        ? 'Подключение…'
        : state
        ? 'В сети'
        : 'Нет связи';
    return SizedBox(
      height: 42,
      child: Center(
        child: TextButton.icon(
          onPressed: () => showDialog<void>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: Text(label),
              content: Text(
                'Сервер $address\n\nЗапустите START.cmd на ПК. Для смены сети выйдите из аккаунта и выберите «Найти в сети» на экране входа. В браузере откройте адрес из окна сервера.',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Понятно'),
                ),
              ],
            ),
          ),
          icon: Icon(
            state == true ? Icons.wifi : Icons.sync,
            color: state == false ? Theme.of(context).colorScheme.error : null,
            size: 18,
          ),
          label: Text(
            '$label · $address',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ),
    );
  }
}
