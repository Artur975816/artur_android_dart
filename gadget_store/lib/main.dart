import 'services/lan_sync.dart';
import 'providers/seller_catalog.dart';
import 'screens/role_screen.dart';
import 'delivery_notices.dart';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:provider/provider.dart';

import 'package:flutter_bloc/flutter_bloc.dart';

import 'auth_cubit.dart';
import 'app_theme.dart';
import 'auth_manager.dart';
import 'cart_manager.dart';
import 'screens/auth_screen.dart';
import 'vault_manager.dart';

Future<void> main() async {
  // Needed because we talk to plugins (disk, Keychain) BEFORE runApp().
  WidgetsFlutterBinding.ensureInitialized();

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

  if (lanSyncEnabled) notices.connect(auth);
  runApp(
    MultiProvider(
      providers: [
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
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Gadget Store',
      builder: (context, child) => DeliveryNoticeOverlay(child: child!),
      theme: buildAppTheme(Brightness.light),
      darkTheme: buildAppTheme(Brightness.dark),
      themeMode: isDark ? ThemeMode.dark : ThemeMode.light,
      home: startLoggedIn ? const RoleScreen() : const AuthScreen(),
    );
  }
}
