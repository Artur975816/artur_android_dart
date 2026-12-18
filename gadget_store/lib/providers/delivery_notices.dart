import 'cart_manager.dart';
import '../services/api_client.dart';
import '../services/lan_sync.dart';
import '../services/delivery_service.dart';

import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'auth_manager.dart';

class StoreOrder {
  const StoreOrder({
    required this.summary,
    required this.total,
    required this.address,
    required this.arrival,
    required this.route,
    required this.schematic,
    this.awaitingCourier = false,
    this.startedAt,
    this.manualDelivery = false,
    this.completedAt,
    this.refundCents = 0,
    this.etaSeconds,
  });
  final String summary, address;
  final double total;
  final DateTime arrival;
  final List<Offset> route;
  final bool schematic;

  final bool awaitingCourier;
  final DateTime? startedAt, completedAt;
  final bool manualDelivery;
  final int refundCents;
  final int? etaSeconds;
  DateTime? get deliveryArrival =>
      startedAt?.add(
        etaSeconds == null
            ? deliveryDuration(route)
            : Duration(seconds: etaSeconds!),
      ) ??
      (awaitingCourier ? null : arrival);
  bool get delivered {
    if (manualDelivery) return completedAt != null;
    final deadline = deliveryArrival;
    return deadline != null && !DateTime.now().isBefore(deadline);
  }

  StoreOrder start(DateTime time) => StoreOrder(
    summary: summary,
    total: total,
    address: address,
    arrival: arrival,
    route: route,
    schematic: schematic,
    awaitingCourier: awaitingCourier,
    startedAt: time,
  );

  Map<String, Object> toJson() => {
    'summary': summary,
    'total': total,
    'address': address,
    'arrival': arrival.toIso8601String(),
    'route': route.map((p) => [p.dx, p.dy]).toList(),
    'schematic': schematic,
    'awaitingCourier': awaitingCourier,
    'etaSeconds': (deliveryDuration(route).inMilliseconds / 1000).ceil(),
    if (startedAt != null) 'startedAt': startedAt!.toIso8601String(),
  };
  factory StoreOrder.fromJson(Map<String, dynamic> json) => StoreOrder(
    summary: json['summary'] as String,
    total: (json['total'] as num).toDouble(),
    address: json['address'] as String,
    arrival: DateTime.parse(json['arrival'] as String),
    route: (json['route'] as List)
        .map((p) => Offset((p[0] as num).toDouble(), (p[1] as num).toDouble()))
        .toList(),
    schematic: json['schematic'] as bool,
    awaitingCourier: json['awaitingCourier'] == true,
    manualDelivery: json['manualDelivery'] == true,
    completedAt: DateTime.tryParse(json['completedAt'] as String? ?? ''),
    refundCents: (json['refundCents'] as num?)?.toInt() ?? 0,
    etaSeconds: (json['etaSeconds'] as num?)?.toInt(),
    startedAt: DateTime.tryParse(json['startedAt'] as String? ?? ''),
  );
}

typedef ChatNotice = ({
  String orderId,
  int id,
  String sender,
  String body,
  int count,
});

class DeliveryNotices extends ChangeNotifier {
  final _incoming = <String, ChatNotice>{};
  final _seenMessages = <String, int>{};
  ChatNotice? get latestMessage {
    final list = _incoming.values.toList()
      ..sort((a, b) => b.id.compareTo(a.id));
    return list.firstOrNull;
  }

  int get unreadCount => _incoming.values.fold(0, (n, m) => n + m.count);
  void readChat(String orderId, int through) {
    _seenMessages[orderId] = through;
    final notice = _incoming[orderId];
    if (notice != null && notice.id <= through) {
      _incoming.remove(orderId);
      notifyListeners();
    }
  }

  final _ready = <String, List<({String address, String id})>>{};
  final _timers = <String, Timer>{};
  final _announced = <String>{};
  Timer? _poll;
  String? _snapshot;
  static const duration = Duration(seconds: 400);

  void schedule(AuthUser owner, String address, DateTime arrival) {
    _schedule(_key(owner), address, arrival);
  }

  static const _prefix = 'gadget_orders_v1:';
  final _orders = <String, List<StoreOrder>>{};
  Future<void> _writes = Future.value();

  AuthManager? _auth;
  final _remote = <String, StoreOrder>{};
  final _sellers = <String, String>{};
  final _reviews = <String, Map>{};
  String? sellerFor(String id) => _sellers[id];
  ({int stars, String comment})? reviewFor(String id, String target) {
    final review = _reviews[id]?[target] as Map?;
    return review == null
        ? null
        : (stars: review['stars'] as int, comment: review['comment'] as String);
  }

  Future<void> review(String id, String target, int stars, String comment) =>
      _remoteWrite('reviews', {
        'id': id,
        'target': target,
        'stars': stars,
        'comment': comment,
      });
  String? _remoteSnapshot;
  String? _remoteToken;

  VoidCallback? _onExpired;

  void connect(AuthManager auth, {required VoidCallback onExpired}) {
    _onExpired = onExpired;
    _auth = auth;
    auth.addListener(_sessionChanged);
    _sessionChanged();
    _poll = Timer.periodic(const Duration(seconds: 2), (_) => _refreshSafely());
  }

  void _sessionChanged() {
    _incoming.clear();
    _seenMessages.clear();
    connected = null;
    _remote.clear();
    _sellers.clear();
    _reviews.clear();
    _courierByOrder.clear();
    _deliveryRatings.clear();
    _remoteSnapshot = null;
    _remoteToken = null;
    notifyListeners();
    unawaited(_refreshSafely());
  }

  bool? connected;
  int _sequence = 0;
  int _completed = 0;
  Future<void> _refreshSafely() async {
    final token = _auth?.accessToken;
    if (token == null) return;
    final sequence = ++_sequence;
    bool ok = false;
    try {
      await _refreshRemote(sequence);
      ok = true;
    } on ApiException catch (e) {
      // A late response from a previous account must not log out a new user.
      if (e.statusCode == 401 && token == _auth?.accessToken) {
        await _auth!.clearSession();
        _onExpired?.call();
      }
    } catch (_) {
      // The next poll retries if the LAN server is temporarily unavailable.
    } finally {
      if (sequence > _completed && token == _auth?.accessToken) {
        _completed = sequence;
        if (connected != ok) {
          connected = ok;
          notifyListeners();
        }
      }
    }
  }

  Future<void> _refreshRemote(int sequence) async {
    final auth = _auth;
    final user = auth?.user;
    final token = auth?.accessToken;
    if (user == null || token == null) return;
    final response = await lanRequest('orders', token: token);
    if (_auth?.accessToken != token || sequence < _completed) return;
    final snapshot = jsonEncode(response);
    if (_remoteSnapshot == snapshot && _remoteToken == token) return;
    final prefs = await SharedPreferences.getInstance();
    if (_auth?.accessToken != token || sequence < _completed) return;
    _remote.clear();
    _sellers.clear();
    _reviews.clear();
    _courierByOrder.clear();
    _deliveryRatings.clear();
    _incoming.clear();
    for (final row in response['orders'] as List) {
      final id = row['id'] as String;
      if (row['incoming'] case final Map msg) {
        final mid = msg['id'] as int;
        if (mid > (_seenMessages[id] ?? 0)) {
          _incoming[id] = (
            orderId: id,
            id: mid,
            sender: msg['sender'] as String,
            body: msg['body'] as String,
            count: msg['unread'] as int,
          );
        }
      }
      final order = StoreOrder.fromJson(row['order'] as Map<String, dynamic>);
      _remote[id] = order;
      if (row['seller'] case final String seller) _sellers[id] = seller;
      if (row['reviews'] case final Map reviews) _reviews[id] = reviews;

      if (row['courier'] case final String courier) {
        _courierByOrder[id] = courier;
      }
      if (row['rating'] case final int rating) _deliveryRatings[id] = rating;
      final deadline = order.manualDelivery
          ? order.completedAt
          : order.deliveryArrival;
      if (user.role == 'Customer' &&
          deadline != null &&
          prefs.getBool('lan_seen:$id') != true) {
        _schedule(_key(user), order.address, deadline, id: 'lan_seen:$id');
      }
    }
    _remoteSnapshot = snapshot;
    _remoteToken = token;
    notifyListeners();
  }

  List<StoreOrder> orders(AuthUser owner) => List.unmodifiable(
    lanSyncEnabled
        ? (_auth?.user == owner && owner.role == 'Customer'
              ? (_remote.values.toList()
                  ..sort((a, b) => b.arrival.compareTo(a.arrival)))
              : [])
        : _orders[_key(owner)] ?? [],
  );

  final _courierByOrder = <String, String>{};
  final _deliveryRatings = <String, int>{};

  Iterable<({String id, StoreOrder order})> get deliveries sync* {
    if (lanSyncEnabled) {
      for (final entry in _remote.entries) {
        yield (id: entry.key, order: entry.value);
      }
      return;
    }
    for (final account in _orders.entries) {
      for (final order in account.value) {
        yield (id: _receipt(account.key, order.arrival), order: order);
      }
    }
  }

  Iterable<({String id, StoreOrder order})> courierOrders(AuthUser courier) =>
      deliveries.where(
        (entry) =>
            _courierByOrder[entry.id] == courier.username ||
            (_courierByOrder[entry.id] == null && !entry.order.delivered),
      );

  String? courierFor(String id) => _courierByOrder[id];
  int? ratingFor(String id) => _deliveryRatings[id];
  String orderId(AuthUser buyer, StoreOrder order) => lanSyncEnabled
      ? '${buyer.id}:${order.arrival.toIso8601String()}'
      : _receipt(_key(buyer), order.arrival);

  double? courierRating(AuthUser courier) {
    final ratings = _deliveryRatings.entries
        .where((entry) => _courierByOrder[entry.key] == courier.username)
        .map((entry) => entry.value)
        .toList();
    return ratings.isEmpty
        ? null
        : ratings.reduce((a, b) => a + b) / ratings.length;
  }

  Future<void> claim(AuthUser courier, String id) {
    if (lanSyncEnabled) return _remoteWrite('claim', {'id': id});
    final write = _writes.then((_) async {
      await _reload();
      if (courier.role != 'Courier' || _courierByOrder.containsKey(id)) return;
      for (final account in _orders.entries) {
        final index = account.value.indexWhere(
          (order) =>
              _receipt(account.key, order.arrival) == id && !order.delivered,
        );
        if (index < 0) continue;
        final previous = account.value[index];
        final order = previous.awaitingCourier
            ? previous.start(DateTime.now())
            : previous;
        final prefs = await SharedPreferences.getInstance();
        if (!await prefs.setString(
          'courier:$id',
          jsonEncode({
            'user': courier.username,
            'startedAt': order.startedAt?.toIso8601String(),
          }),
        )) {
          throw StateError('Save failed');
        }
        account.value[index] = order;
        _courierByOrder[id] = courier.username;
        if (previous.awaitingCourier) {
          _schedule(account.key, order.address, order.deliveryArrival!, id: id);
        }
        notifyListeners();
        return;
      }
    });
    _writes = write.then<void>((_) {}, onError: (Object _) {});
    return write;
  }

  Future<void> rate(AuthUser buyer, StoreOrder order, int stars) async {
    final id = orderId(buyer, order);
    if (lanSyncEnabled) return _remoteWrite('rate', {'id': id, 'stars': stars});
    if (!orders(buyer).contains(order) ||
        !order.delivered ||
        !_courierByOrder.containsKey(id) ||
        stars < 1 ||
        stars > 5) {
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    if (!await prefs.setInt('rating:$id', stars)) {
      throw StateError('Save failed');
    }
    _deliveryRatings[id] = stars;
    notifyListeners();
  }

  Future<void> restore({bool watch = false}) async {
    await _reload();
    if (watch) {
      _poll ??= Timer.periodic(const Duration(seconds: 2), (_) async {
        try {
          await _writes;
          await _reload();
        } catch (_) {
          // Retry on the next poll.
        }
      });
    }
  }

  Future<void> _reload() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    final keys =
        prefs
            .getKeys()
            .where(
              (key) =>
                  key.startsWith(_prefix) ||
                  key.startsWith('courier:') ||
                  key.startsWith('rating:'),
            )
            .toList()
          ..sort();
    final snapshot = jsonEncode([
      for (final key in keys) [key, prefs.get(key)],
    ]);
    if (_snapshot == snapshot) return;
    _snapshot = snapshot;
    final starts = <String, DateTime>{};
    for (final key in prefs.getKeys()) {
      if (key.startsWith('courier:')) {
        final id = key.substring(8);
        final raw = prefs.getString(key);
        if (raw == null) continue;
        if (raw.startsWith('{')) {
          final data = jsonDecode(raw) as Map;
          _courierByOrder[id] = data['user'] as String;
          final start = DateTime.tryParse(data['startedAt'] as String? ?? '');
          if (start != null) starts[id] = start;
        } else {
          _courierByOrder[id] = raw;
        }
      }
      if (key.startsWith('rating:')) {
        final rating = prefs.getInt(key);
        if (rating != null) _deliveryRatings[key.substring(7)] = rating;
      }
    }
    for (final key in prefs.getKeys().where((key) => key.startsWith(_prefix))) {
      try {
        final rows = jsonDecode(prefs.getString(key)!) as List;
        final orders = rows.map((row) {
          final order = StoreOrder.fromJson(row as Map<String, dynamic>);
          final start = starts[_receipt(key, order.arrival)];
          return start == null ? order : order.start(start);
        }).toList();
        _orders[key] = orders;
        for (final order in orders.reversed) {
          final deadline = order.deliveryArrival;
          final id = _receipt(key, order.arrival);
          if (deadline != null && prefs.getBool(id) != true) {
            _schedule(key, order.address, deadline, id: id);
          }
        }
      } catch (_) {
        // A malformed history must not prevent opening the store.
      }
    }
    notifyListeners();
  }

  Future<void> complete(String id) => _remoteWrite('delivered', {'id': id});

  Future<void> _remoteWrite(String endpoint, Map<String, dynamic> data) async {
    await lanRequest(endpoint, token: _auth?.accessToken, data: data);
    await _refreshSafely();
  }

  Future<void> addOrder(
    AuthUser owner,
    StoreOrder order, {
    List<CartItem> items = const [],
    bool wallet = false,
    String code = "",
  }) {
    if (lanSyncEnabled) {
      return _remoteWrite('orders', {
        'order': order.toJson(),
        'items': items.map((item) => item.toJson()).toList(),
        'wallet': wallet,
        'code': code,
      });
    }
    final key = _key(owner);
    final write = _writes.then((_) async {
      await _reload();
      final updated = [order, ...?_orders[key]];
      final prefs = await SharedPreferences.getInstance();
      if (!await prefs.setString(
        key,
        jsonEncode(updated.map((order) => order.toJson()).toList()),
      )) {
        throw StateError('Could not save order');
      }
      _orders[key] = updated;
      final deadline = order.deliveryArrival;
      if (deadline != null) {
        _schedule(
          key,
          order.address,
          deadline,
          id: _receipt(key, order.arrival),
        );
      }
      notifyListeners();
    });
    _writes = write.then<void>((_) {}, onError: (Object _) {});
    return write;
  }

  void _schedule(String key, String address, DateTime arrival, {String? id}) {
    final receipt = id ?? _receipt(key, arrival);
    if (_announced.contains(receipt) || _timers.containsKey(receipt)) return;
    _timers[receipt] = Timer(arrival.difference(DateTime.now()), () {
      _timers.remove(receipt);
      _announced.add(receipt);
      (_ready[key] ??= []).add((address: address, id: receipt));
      notifyListeners();
    });
  }

  String _key(AuthUser user) =>
      _prefix +
      jsonEncode([
        user.id,
        user.username.toLowerCase(),
        user.email.toLowerCase(),
      ]);
  String _receipt(String key, DateTime arrival) =>
      'seen_delivery:$key:${arrival.microsecondsSinceEpoch}';
  String? message(AuthUser user) => _ready[_key(user)]?.firstOrNull?.address;
  String? reviewOrder(AuthUser user) {
    final key = _ready[_key(user)]?.firstOrNull?.id;
    if (key == null || !key.startsWith('lan_seen:')) return null;
    final id = key.substring('lan_seen:'.length);
    return _remote[id]?.completedAt != null ? id : null;
  }

  Future<void> dismiss(AuthUser user) async {
    final queue = _ready[_key(user)];
    if (queue == null || queue.isEmpty) return;
    final notice = queue.removeAt(0);
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(notice.id, true);
  }

  @override
  void dispose() {
    _poll?.cancel();
    _auth?.removeListener(_sessionChanged);
    for (final timer in _timers.values) {
      timer.cancel();
    }
    super.dispose();
  }
}

class DeliveryNoticeOverlay extends StatelessWidget {
  const DeliveryNoticeOverlay({
    super.key,
    required this.child,
    required this.openChat,
    required this.openReviews,
  });
  final Widget child;
  final void Function(String, bool) openChat;
  final ValueChanged<String> openReviews;
  @override
  Widget build(BuildContext context) {
    final owner = context.watch<AuthManager>().user;
    final notices = context.watch<DeliveryNotices>();
    final address = owner == null ? null : notices.message(owner);
    final review = owner == null ? null : notices.reviewOrder(owner);
    final incoming = notices.latestMessage;
    return Stack(
      children: [
        child,
        if (incoming != null && owner != null && address == null)
          Positioned(
            top: MediaQuery.paddingOf(context).top + 58,
            right: 10,
            child: _ChatPreview(
              key: ValueKey(incoming.id),
              onOpen: () =>
                  openChat(incoming.orderId, owner.role == 'Customer'),
              count: notices.unreadCount,
              child: Material(
                elevation: 6,
                color: Theme.of(context).colorScheme.primaryContainer,
                borderRadius: BorderRadius.circular(18),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () =>
                      openChat(incoming.orderId, owner.role == 'Customer'),
                  child: Container(
                    constraints: BoxConstraints(
                      maxWidth:
                          MediaQuery.sizeOf(context).width
                              .clamp(0, 344)
                              .toDouble() -
                          24,
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Badge(
                          label: Text('${notices.unreadCount}'),
                          child: const Icon(Icons.chat_bubble_outline),
                        ),
                        const SizedBox(width: 14),
                        Flexible(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${incoming.sender} · Чат заказа',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Text(
                                incoming.body,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                        const Icon(Icons.chevron_right),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        if (address != null) ...[
          const Positioned.fill(child: ModalBarrier(color: Colors.black54)),
          Positioned.fill(
            child: SafeArea(
              child: Center(
                child: AlertDialog(
                  icon: const Icon(Icons.check_circle_outline),
                  title: const Text('Заказ доставлен'),
                  content: Text(
                    review == null
                        ? address
                        : '$address\n\nОцените продавца и курьера',
                  ),
                  actions: [
                    if (review != null)
                      TextButton(
                        onPressed: () => notices.dismiss(owner!),
                        child: const Text('Позже'),
                      ),
                    FilledButton(
                      onPressed: () {
                        notices.dismiss(owner!);
                        if (review != null) openReviews(review);
                      },
                      child: Text(review == null ? 'Понятно' : 'Оценить'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _ChatPreview extends StatefulWidget {
  const _ChatPreview({
    super.key,
    required this.child,
    required this.count,
    required this.onOpen,
  });
  final Widget child;
  final int count;
  final VoidCallback onOpen;
  @override
  State<_ChatPreview> createState() => _ChatPreviewState();
}

class _ChatPreviewState extends State<_ChatPreview> {
  bool expanded = true;
  late final Timer timer;
  @override
  void initState() {
    super.initState();
    timer = Timer(
      const Duration(seconds: 5),
      () => setState(() => expanded = false),
    );
  }

  @override
  void dispose() {
    timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => expanded
      ? widget.child
      : IconButton.filledTonal(
          tooltip: 'Непрочитанные сообщения',
          onPressed: widget.onOpen,
          icon: Badge(
            label: Text('${widget.count}'),
            child: const Icon(Icons.chat_outlined),
          ),
        );
}
