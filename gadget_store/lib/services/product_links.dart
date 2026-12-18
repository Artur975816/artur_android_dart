import 'package:flutter/widgets.dart';

/// Keep a cold-start link until the buyer has signed in and loaded the store.
class ProductLinks extends ChangeNotifier with WidgetsBindingObserver {
  ProductLinks() {
    final binding = WidgetsBinding.instance;
    _pending = parse(Uri.tryParse(binding.platformDispatcher.defaultRouteName));
    binding.addObserver(this);
  }

  int? _pending;

  static int? parse(Uri? uri) {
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
