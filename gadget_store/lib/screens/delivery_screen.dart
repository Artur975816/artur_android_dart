import 'reviews_screen.dart';
import 'lan_tools.dart';
import '../services/lan_sync.dart';
import '../services/api_client.dart';

import 'package:provider/provider.dart';

import '../providers/delivery_notices.dart';

import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../services/delivery_service.dart';

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'bird_game_screen.dart';

class DeliveryScreen extends StatefulWidget {
  const DeliveryScreen({
    super.key,
    required this.address,
    this.courierView = false,
    required this.arrival,
    this.orderId,
    required this.route,
    required this.schematic,
  });
  final String address;
  final bool courierView;
  final DateTime? arrival;
  final String? orderId;
  final bool schematic;
  final List<Offset> route;
  @override
  State<DeliveryScreen> createState() => _DeliveryScreenState();
}

class _DeliveryScreenState extends State<DeliveryScreen> {
  late final Timer timer;
  bool completing = false;
  String? completionError;
  @override
  void initState() {
    super.initState();
    timer = Timer.periodic(const Duration(milliseconds: 80), (timer) {
      setState(() {});
    });
  }

  @override
  void dispose() {
    timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<DeliveryNotices?>();
    final order = store?.deliveries
        .where((entry) => entry.id == widget.orderId)
        .firstOrNull
        ?.order;
    final arrival = order?.deliveryArrival ?? widget.arrival;
    final waiting = arrival == null;
    final remaining =
        arrival?.difference(DateTime.now()).inMilliseconds ??
        deliveryLimit.inMilliseconds;
    final travel = travelMilliseconds(widget.route);
    final budget = math.min(travel, deliveryLimit.inMilliseconds);
    final elapsed = (budget - remaining).clamp(0, budget);
    final manual = order?.manualDelivery == true;
    final left = manual
        ? math.max(0, (remaining / 1000).ceil())
        : remaining <= 0
        ? 0
        : ((deliveryLimit.inMilliseconds - elapsed) / 1000).ceil();
    final progress = waiting
        ? 0.0
        : remaining <= 0 || order?.completedAt != null
        ? 1.0
        : elapsed / travel;
    final delivered = manual ? order!.delivered : !waiting && left == 0;
    final lateSeconds = manual && !delivered && !waiting && remaining < 0
        ? (-remaining / 1000).floor()
        : null;
    final canChat = lanSyncEnabled && widget.orderId != null;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.courierView ? 'Маршрут курьера' : 'Доставка заказа'),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: double.infinity),
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Card(
                  color: theme.colorScheme.primaryContainer,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(
                            waiting
                                ? Icons.hourglass_empty
                                : delivered
                                ? Icons.check_circle
                                : Icons.delivery_dining,
                          ),
                          title: Text(
                            waiting
                                ? 'Ожидаем курьера'
                                : delivered
                                ? 'Заказ доставлен'
                                : lateSeconds != null
                                ? 'Опоздание · +$lateSeconds сек.'
                                : 'Курьер в пути · $left сек.',
                            style: theme.textTheme.titleLarge,
                          ),
                          subtitle: const Text('Учебная доставка · Алматы'),
                        ),
                        LinearProgressIndicator(value: progress),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  height: 340,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(20),
                    child: _DeliveryMap(
                      route: widget.route,
                      progress: progress,
                      schematic: widget.schematic,
                    ),
                  ),
                ),
                Text(
                  widget.schematic
                      ? 'Прямая линия · дорожный маршрут недоступен · © OpenStreetMap contributors'
                      : 'Схема маршрута · © OpenStreetMap contributors · OSRM',
                ),
                const ListTile(
                  leading: Icon(Icons.storefront),
                  title: Text('Жандосова, 55'),
                ),
                ListTile(
                  leading: const Icon(Icons.location_on),
                  title: Text(widget.address),
                ),
                if (manual)
                  const ListTile(
                    leading: Icon(Icons.discount_outlined),
                    title: Text('Если курьер опоздает, вернём 20% в кошелёк'),
                  ),
                if ((order?.refundCents ?? 0) > 0)
                  Text(
                    'Возврат в кошелёк: \$${(order!.refundCents / 100).toStringAsFixed(2)}',
                  ),
                if (canChat &&
                    !widget.courierView &&
                    order?.completedAt != null)
                  FilledButton.icon(
                    icon: const Icon(Icons.star_outline),
                    label: const Text('Оценить продавца и курьера'),
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) =>
                            WriteReviewsScreen(orderId: widget.orderId!),
                      ),
                    ),
                  ),
                if (canChat)
                  OutlinedButton.icon(
                    icon: const Icon(Icons.chat_outlined),
                    label: const Text('Связаться по заказу'),
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => OrderChatScreen(
                          orderId: widget.orderId!,
                          buyer: !widget.courierView,
                        ),
                      ),
                    ),
                  ),
                if (widget.courierView && manual && !delivered && !waiting)
                  FilledButton(
                    onPressed: completing
                        ? null
                        : () async {
                            setState(() {
                              completing = true;
                              completionError = null;
                            });
                            try {
                              await store!.complete(widget.orderId!);
                            } on ApiException catch (e) {
                              if (mounted) {
                                setState(() => completionError = e.message);
                              }
                            } finally {
                              if (mounted) setState(() => completing = false);
                            }
                          },
                    child: const Text('Доставлено'),
                  ),
                if (completionError != null) Text(completionError!),
                if (!widget.courierView)
                  FilledButton.icon(
                    icon: const Icon(Icons.sports_esports),
                    label: const Text('Играть в «Птицу»'),
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const BirdGameScreen()),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DeliveryMap extends StatelessWidget {
  const _DeliveryMap({
    required this.route,
    required this.progress,
    required this.schematic,
  });
  final List<Offset> route;
  final double progress;
  final bool schematic;

  @override
  Widget build(BuildContext context) {
    final points = route.map((point) => LatLng(point.dy, point.dx)).toList();
    final distance = const Distance();
    final lengths = [
      for (var i = 1; i < points.length; i++)
        distance(points[i - 1], points[i]),
    ];
    var remaining = lengths.fold(0.0, (sum, meters) => sum + meters) * progress;
    var courier = points.last;
    for (var i = 0; i < lengths.length; i++) {
      final length = lengths[i];
      if (length > 0 && remaining <= length) {
        final part = remaining / length;
        courier = LatLng(
          points[i].latitude +
              (points[i + 1].latitude - points[i].latitude) * part,
          points[i].longitude +
              (points[i + 1].longitude - points[i].longitude) * part,
        );
        break;
      }
      remaining -= length;
    }
    return FlutterMap(
      options: MapOptions(
        initialCameraFit: CameraFit.bounds(
          bounds: LatLngBounds.fromPoints(points),
          padding: const EdgeInsets.all(44),
          maxZoom: 17,
        ),
      ),
      children: [
        TileLayer(
          urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
          userAgentPackageName: 'com.example.labo567',
          maxNativeZoom: 19,
        ),
        PolylineLayer(
          polylines: [
            Polyline(
              points: points,
              color: const Color(0xff4933c4),
              strokeWidth: 5,
              borderStrokeWidth: 2,
              borderColor: Colors.white,
              pattern: schematic
                  ? const StrokePattern.dotted()
                  : const StrokePattern.solid(),
            ),
          ],
        ),
        MarkerLayer(
          markers: [
            Marker(
              point: points.first,
              child: const Icon(Icons.storefront, color: Color(0xff214c62)),
            ),
            Marker(
              point: points.last,
              child: const Icon(Icons.location_pin, color: Color(0xffa22640)),
            ),
            Marker(
              point: courier,
              child: const CircleAvatar(
                backgroundColor: Color(0xff4933c4),
                child: Icon(Icons.delivery_dining, color: Colors.white),
              ),
            ),
          ],
        ),
        const Align(
          alignment: Alignment.bottomRight,
          child: ColoredBox(
            color: Colors.white,
            child: Padding(
              padding: EdgeInsets.all(4),
              child: Text(
                '© OpenStreetMap contributors',
                style: TextStyle(color: Colors.black87, fontSize: 10),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
