import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import 'dart:convert';
import 'dart:ui';

import 'package:http/http.dart' as http;

const depot = Offset(76.8705958, 43.2149423);

Future<dynamic> _get(Uri uri) async {
  final response = await http.get(uri).timeout(const Duration(seconds: 12));
  if (response.statusCode != 200) throw StateError('Delivery API');
  return jsonDecode(response.body);
}

const demoDestination = Offset(76.9468003, 43.2269148);
const deliveryLimit = Duration(seconds: 400);

double _meters(Offset a, Offset b) =>
    const Distance()(LatLng(a.dy, a.dx), LatLng(b.dy, b.dx));

int travelMilliseconds(List<Offset> route) {
  var meters = 0.0;
  for (var i = 1; i < route.length; i++) {
    meters += _meters(route[i - 1], route[i]);
  }
  return math.max(
    1,
    (meters / _meters(depot, demoDestination) * deliveryLimit.inMilliseconds)
        .ceil(),
  );
}

Duration deliveryDuration(List<Offset> route) => Duration(
  milliseconds: math.min(
    travelMilliseconds(route),
    deliveryLimit.inMilliseconds,
  ),
);

const demoAddress = 'Алматы Театр';
typedef DeliveryRoute = ({List<Offset> points, bool schematic});

Future<DeliveryRoute> deliveryRoute(String address) async {
  final Offset destination;
  if (address == demoAddress) {
    destination = demoDestination;
  } else {
    final search = await _get(
      Uri.https('photon.komoot.io', '/api/', {
        'q': 'Алматы, $address',
        'limit': '5',
        'bbox': '76.7,43.13,77.11,43.34',
      }),
    );
    final features = search['features'] as List;
    if (features.isEmpty) return (points: <Offset>[], schematic: false);
    final coordinates = features.first['geometry']['coordinates'] as List;
    destination = Offset(
      (coordinates[0] as num).toDouble(),
      (coordinates[1] as num).toDouble(),
    );
  }
  try {
    final result = await _get(
      Uri.https(
        'routing.openstreetmap.de',
        '/routed-car/route/v1/driving/${depot.dx},${depot.dy};${destination.dx},${destination.dy}',
        {'overview': 'full', 'geometries': 'geojson'},
      ),
    );
    final coordinates = result['routes'][0]['geometry']['coordinates'] as List;
    final points = coordinates
        .map((p) => Offset((p[0] as num).toDouble(), (p[1] as num).toDouble()))
        .toList();
    if (points.length >= 2) return (points: points, schematic: false);
  } catch (_) {
    // Keep the demo usable when the public routing endpoint is offline.
  }
  return (points: [depot, destination], schematic: true);
}
