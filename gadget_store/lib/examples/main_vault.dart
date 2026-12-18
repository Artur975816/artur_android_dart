// Standalone entry point for Lab 11 defense (single-screen app):
//   flutter run -t lib/examples/main_vault.dart
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../theme/app_theme.dart';
import '../screens/vault_screen.dart';
import '../providers/vault_manager.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Pre-load BEFORE runApp so the very first frame already has the right theme.
  final settings = SettingsManager();
  final notes = NotesManager();
  await Future.wait([settings.load(), notes.load()]);

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<SettingsManager>.value(value: settings),
        ChangeNotifierProvider<NotesManager>.value(value: notes),
      ],
      child: const VaultApp(),
    ),
  );
}

class VaultApp extends StatelessWidget {
  const VaultApp({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = context.watch<SettingsManager>().isDarkMode;
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Notes & Settings Vault',
      theme: buildAppTheme(Brightness.light),
      darkTheme: buildAppTheme(Brightness.dark),
      themeMode: isDark ? ThemeMode.dark : ThemeMode.light,
      home: const VaultScreen(),
    );
  }
}
