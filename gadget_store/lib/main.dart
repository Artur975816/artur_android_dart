import 'screens/lan_tools.dart';
import 'screens/reviews_screen.dart';
import 'services/product_links.dart';
import 'services/lan_sync.dart';
import 'models/product.dart';
import 'providers/seller_catalog.dart';
import 'screens/role_screen.dart';
import 'providers/delivery_notices.dart';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:provider/provider.dart';

import 'package:flutter_bloc/flutter_bloc.dart';

import 'providers/auth_cubit.dart';
import 'theme/app_theme.dart';
import 'providers/auth_manager.dart';
import 'providers/cart_manager.dart';
import 'screens/auth_screen.dart';
import 'providers/vault_manager.dart';

final _messenger = GlobalKey<ScaffoldMessengerState>();
final _navigator = GlobalKey<NavigatorState>();

Future<void> main() async {
  // Needed because we talk to plugins (disk, Keychain) BEFORE runApp().
  WidgetsFlutterBinding.ensureInitialized();
  await restoreLanServer();

  // Restore everything BEFORE the first frame: correct theme (no white flash),
  // user still logged in, cart / favorites / notes already there.
  final auth = AuthManager();
  final cart = await CartBloc.restore();
  final favorites = FavoritesManager();
  final settings = SettingsManager();
  final notes = NotesManager();
  final notices = DeliveryNotices();
  final catalog = SellerCatalog();
  await Future.wait([
    auth.restoreSession(),
    favorites.load(),
    settings.load(),
    notes.load(),
    if (!lanSyncEnabled) notices.restore(watch: kIsWeb),
    catalog.load(watch: kIsWeb),
  ]);

  void syncCart() {
    final updates = <int, Product>{};
    for (final item in cart.state.items) {
      final product = catalog.updatedProduct(item.id);
      if (product == null) continue;
      updates[item.id] = product;
      if (item.price != product.price && auth.user?.role == 'Customer') {
        _messenger.currentState?.showSnackBar(
          SnackBar(
            content: Text(
              'Цена «${product.title}» изменилась: '
              '${item.price.toStringAsFixed(2)} → '
              '${product.price.toStringAsFixed(2)}',
            ),
          ),
        );
      }
    }
    if (updates.isNotEmpty) cart.add(UpdateCartProducts(updates));
  }

  catalog.addListener(syncCart);
  syncCart();

  if (lanSyncEnabled) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      notices.connect(
        auth,
        onExpired: () {
          final navigator = _navigator.currentState;
          if (navigator == null || auth.isLoggedIn) return;
          navigator.context.read<AuthCubit>().sessionExpired();
          navigator.pushAndRemoveUntil(
            MaterialPageRoute(builder: (_) => const AuthScreen()),
            (_) => false,
          );
          _messenger.currentState?.showSnackBar(
            const SnackBar(content: Text('Сессия истекла. Войдите снова.')),
          );
        },
      );
    });
  }
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => ProductLinks(), lazy: false),
        ChangeNotifierProvider.value(value: notices),
        ChangeNotifierProvider.value(value: catalog),
        ChangeNotifierProvider<AuthManager>.value(value: auth),
        BlocProvider<CartBloc>.value(value: cart),
        BlocProvider<AuthCubit>(create: (_) => AuthCubit(auth)),
        ChangeNotifierProvider<FavoritesManager>.value(value: favorites),
        ChangeNotifierProvider<SettingsManager>.value(value: settings),
        ChangeNotifierProvider<NotesManager>.value(value: notes),
      ],
      child: GadgetStoreApp(startLoggedIn: auth.isLoggedIn),
    ),
  );
}

class GadgetStoreApp extends StatelessWidget {
  final bool startLoggedIn;
  const GadgetStoreApp({super.key, required this.startLoggedIn});

  @override
  Widget build(BuildContext context) {
    final isDark = context.watch<SettingsManager>().isDarkMode;
    final root = startLoggedIn ? const RoleScreen() : const AuthScreen();
    return MaterialApp(
      navigatorKey: _navigator,
      onGenerateInitialRoutes: (_) => [
        MaterialPageRoute(
          settings: const RouteSettings(name: '/'),
          builder: (_) => root,
        ),
      ],
      scaffoldMessengerKey: _messenger,
      debugShowCheckedModeBanner: false,
      title: 'Gadget Store',
      builder: (context, child) => DeliveryNoticeOverlay(
        child: child!,
        openChat: (id, buyer) => _navigator.currentState?.push(
          MaterialPageRoute(
            builder: (_) => OrderChatScreen(orderId: id, buyer: buyer),
          ),
        ),
        openReviews: (id) => _navigator.currentState?.push(
          MaterialPageRoute(builder: (_) => WriteReviewsScreen(orderId: id)),
        ),
      ),
      theme: buildAppTheme(Brightness.light),
      darkTheme: buildAppTheme(Brightness.dark),
      themeMode: isDark ? ThemeMode.dark : ThemeMode.light,
      routes: {'/': (_) => root},
    );
  }
}
