import 'package:flutter/widgets.dart';
import 'package:flutter/foundation.dart';

import 'lan_sync.dart';

/// Keep a cold-start link until the buyer has signed in and loaded the store.
class ProductLinks extends ChangeNotifier with WidgetsBindingObserver {
  ProductLinks() {
    final binding = WidgetsBinding.instance;
    _pending = parse(
      kIsWeb
          ? Uri.base
          : Uri.tryParse(binding.platformDispatcher.defaultRouteName),
    );
    binding.addObserver(this);
  }

  int? _pending;

  static Uri webLink(Uri server, int id) =>
      Uri.parse(server.origin)
          .replace(path: '/', queryParameters: {'product': '$id'});

  static bool localOnly(Uri uri) =>
      const {'127.0.0.1', 'localhost', '::1', '0.0.0.0'}.contains(uri.host);

  static Future<List<Uri>> shareLinks(int id) async {
    final server = kIsWeb ? Uri.base : Uri.tryParse(lanServerAddress);
    if (server == null ||
        !server.hasAuthority ||
        !{'http', 'https'}.contains(server.scheme)) {
      return [Uri.parse('narxoz://store/product/$id')];
    }
    if (kIsWeb && lanSyncEnabled && localOnly(server)) {
      try {
        final response = await lanRequest('share-hosts');
        final hosts = (response['hosts'] as List).cast<String>();
        if (hosts.isNotEmpty) {
          return [
            for (final host in hosts) webLink(server.replace(host: host), id),
          ];
        }
      } catch (_) {
        // Offer the local URL with a warning if the LAN adapter is unavailable.
      }
    }
    return [webLink(server, id)];
  }

  static int? parse(Uri? uri) {
    if (uri != null &&
        (uri.scheme == 'http' || uri.scheme == 'https') &&
        uri.path == '/' &&
        uri.queryParametersAll['product']?.length == 1) {
      final value = uri.queryParameters['product']!;
      if (!RegExp(r'^[1-9][0-9]*$').hasMatch(value)) return null;
      return int.tryParse(value);
    }
    if (uri == null ||
        uri.scheme != 'narxoz' ||
        uri.authority != 'store' ||
        uri.pathSegments.length != 2 ||
        uri.pathSegments.first != 'product') {
      return null;
    }
    final id = int.tryParse(uri.pathSegments.last, radix: 10);
    return id != null && id > 0 ? id : null;
  }

  int? take() {
    final id = _pending;
    _pending = null;
    return id;
  }

  @override
  Future<bool> didPushRouteInformation(
    RouteInformation routeInformation,
  ) async {
    final id = parse(routeInformation.uri);
    if (id == null) return false;
    _pending = id;
    notifyListeners();
    return true;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}
