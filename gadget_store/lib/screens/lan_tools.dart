import '../providers/delivery_notices.dart';
import '../services/local_wallet.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/auth_manager.dart';
import '../services/api_client.dart';
import '../services/lan_sync.dart';

class WalletScreen extends StatefulWidget {
  const WalletScreen({super.key});
  @override
  State<WalletScreen> createState() => _WalletScreenState();
}

class _WalletScreenState extends State<WalletScreen> {
  Map<String, dynamic>? wallet;
  bool busy = false;
  String? error;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load([int? cents]) async {
    if (busy) return;
    final token = context.read<AuthManager>().accessToken;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final result = !lanSyncEnabled
          ? await localWallet(
              context.read<AuthManager>().user!,
              deposit: cents ?? 0,
            )
          : await lanRequest(
              'wallet',
              token: token,
              data: cents == null ? null : {'cents': cents},
            );
      if (mounted) setState(() => wallet = result);
    } on ApiException catch (e) {
      if (mounted) setState(() => error = e.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  String money(String key) =>
      ((wallet?[key] as num? ?? 0) / 100).toStringAsFixed(2);

  @override
  Widget build(BuildContext context) {
    final used = (wallet?['used'] as List?) ?? [];
    return Scaffold(
      appBar: AppBar(title: const Text('Учебный кошелёк')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              lanSyncEnabled
                  ? 'Общий учебный баланс'
                  : 'Баланс на этом устройстве',
            ),
            if (wallet != null) ...[
              ListTile(
                leading: const Icon(Icons.account_balance_wallet_outlined),
                title: Text('Баланс: \$${money('balance')}'),
                subtitle: Text('Бонусы игры: \$${money('bonus')}'),
              ),
              Wrap(
                spacing: 8,
                children: [
                  for (final amount in [10, 50, 100, 500, 1000])
                    FilledButton(
                      onPressed: busy ? null : () => load(amount * 100),
                      child: Text('Пополнить на \$$amount'),
                    ),
                ],
              ),
            ],
            if (busy) const LinearProgressIndicator(),
            if (error != null) ...[
              Text(error!),
              TextButton(
                onPressed: () => load(),
                child: const Text('Повторить'),
              ),
            ],
            const Divider(),
            if (lanSyncEnabled) const Text('Промокоды и купоны'),
            if (lanSyncEnabled)
              for (final (code, discount) in [
                ('ARTUR20', 20),
                ('WELCOME10', 10),
              ])
                ListTile(
                  title: Text(code),
                  subtitle: Text(
                    used.contains(code)
                        ? 'Использован'
                        : 'Скидка $discount% на один заказ',
                  ),
                ),
          ],
        ),
      ),
    );
  }
}

class OrderChatScreen extends StatefulWidget {
  const OrderChatScreen({super.key, required this.orderId, this.buyer = false});
  final String orderId;
  final bool buyer;
  @override
  State<OrderChatScreen> createState() => _OrderChatScreenState();
}

class _OrderChatScreenState extends State<OrderChatScreen> {
  final input = TextEditingController();
  late final Timer poll;
  late final String? token;
  List messages = [];
  bool completed = false;
  String? seller;
  String? error;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    token = context.read<AuthManager>().accessToken;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(load());
    });
    poll = Timer.periodic(const Duration(seconds: 2), (_) => load());
  }

  @override
  void dispose() {
    poll.cancel();
    input.dispose();
    super.dispose();
  }

  Future<void> load([String? message]) async {
    if (busy) return;
    final visible =
        ModalRoute.of(context)?.isCurrent == true &&
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    if (!visible && message == null) return;
    busy = true;
    try {
      final result = await lanRequest(
        'chat',
        token: token,
        data: {'id': widget.orderId, 'message': ?message, 'visible': visible},
      );
      if (!mounted) return;
      setState(() {
        messages = result['messages'] as List;
        completed = result['completed'] == true;
        seller = result['seller'] as String?;
        error = null;
        if (message != null && input.text.trim() == message) input.clear();
      });
      if (visible &&
          messages.isNotEmpty &&
          messages.last['id'] is int &&
          context.read<AuthManager>().accessToken == token) {
        context.read<DeliveryNotices>().readChat(
          widget.orderId,
          messages.last['id'] as int,
        );
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => error = e.message);
    } finally {
      busy = false;
    }
  }

  Future<void> invite() async {
    try {
      final result = await lanRequest('sellers', token: token);
      if (!mounted) return;
      final sellers = (result['sellers'] as List).cast<String>();
      final selected = await showDialog<String>(
        context: context,
        builder: (context) => SimpleDialog(
          title: const Text('Пригласить продавца'),
          children: [
            if (sellers.isEmpty)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text('Продавцов пока нет'),
              ),
            for (final name in sellers)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(context, name),
                child: Text(name),
              ),
          ],
        ),
      );
      if (selected == null || !mounted) return;
      await lanRequest(
        'invite-seller',
        token: token,
        data: {'id': widget.orderId, 'seller': selected},
      );
      if (mounted) await load();
    } on ApiException catch (e) {
      if (mounted) setState(() => error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Чат заказа'),
      actions: [
        if (widget.buyer && seller == null && !completed)
          IconButton(
            onPressed: invite,
            tooltip: 'Пригласить продавца',
            icon: const Icon(Icons.person_add_alt),
          ),
      ],
    ),
    body: SafeArea(
      child: Column(
        children: [
          if (error != null) Text(error!),
          Expanded(
            child: ListView.builder(
              reverse: true,
              itemCount: messages.length,
              itemBuilder: (_, index) {
                final message = messages[messages.length - index - 1];
                return ListTile(
                  title: Text(message['sender'] as String),
                  subtitle: Text(message['body'] as String),
                );
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: input,
                    maxLength: 500,
                    decoration: const InputDecoration(
                      hintText: 'Сообщение',
                      counterText: '',
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Отправить',
                  icon: const Icon(Icons.send),
                  onPressed: () {
                    final text = input.text.trim();
                    if (text.isNotEmpty) load(text);
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
