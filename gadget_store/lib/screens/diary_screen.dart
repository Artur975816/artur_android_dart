import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';

import '../services/diary_store.dart'
    if (dart.library.js_interop) '../services/diary_store_web.dart';
import '../services/pick_camera.dart'
    if (dart.library.js_interop) '../services/pick_camera_web.dart';

class DiaryScreen extends StatefulWidget {
  const DiaryScreen({super.key});
  @override
  State<DiaryScreen> createState() => _DiaryScreenState();
}

class _DiaryScreenState extends State<DiaryScreen> {
  final caption = TextEditingController();
  final picker = ImagePicker();
  final entries = <DiaryEntry>[];
  DiaryStore? store;
  DiaryPhoto? photo;
  Position? position;
  bool busy = false;
  bool locating = false;

  @override
  void initState() {
    super.initState();
    initialize();
  }

  @override
  void dispose() {
    store?.close();
    caption.dispose();
    super.dispose();
  }

  Future<void> initialize() async {
    await run(() async {
      final storage = await openDiary();
      late final List<DiaryEntry> saved;
      try {
        saved = await storage.load();
      } catch (_) {
        storage.close();
        rethrow;
      }
      if (!mounted) {
        storage.close();
        return;
      }
      setState(() {
        store = storage;
        entries.addAll(saved);
      });
      if ((!kIsWeb && defaultTargetPlatform == TargetPlatform.android)) {
        final lost = await picker.retrieveLostData();
        if (mounted && lost.files?.isNotEmpty == true) {
          final restored = await pickedPhoto(lost.files!.first);
          if (mounted) setState(() => photo = restored);
        }
      }
    });
  }

  Future<void> run(Future<void> Function() task) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await task();
    } on PermissionDeniedException {
      message('Разрешите геолокацию в настройках сайта и повторите запрос.');
    } on TimeoutException {
      message('Не удалось определить координаты вовремя. Повторите запрос.');
    } catch (_) {
      message('Не удалось выполнить действие. Попробуйте ещё раз.');
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
          locating = false;
        });
      }
    }
  }

  void message(String text, [Future<bool> Function()? settings]) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(text),
        action: settings == null
            ? null
            : SnackBarAction(
                label: 'Настройки',
                onPressed: () async {
                  await settings();
                },
              ),
      ),
    );
  }

  Future<void> pick(ImageSource source) => run(() async {
    // The system gallery picker grants access only to the selected image.
    if (source == ImageSource.camera &&
        (!kIsWeb && defaultTargetPlatform == TargetPlatform.android)) {
      final status = await Permission.camera.request();
      if (!status.isGranted) {
        message(
          'Для съёмки нужен доступ к камере.',
          status.isPermanentlyDenied ? openAppSettings : null,
        );
        return;
      }
    }
    try {
      if (!mounted) return;
      final picked = source == ImageSource.camera
          ? await pickCamera(context, picker)
          : await picker.pickImage(
              source: source,
              imageQuality: 80,
              maxWidth: 1080,
              requestFullMetadata: false,
            );
      if (picked != null) {
        final selected = await pickedPhoto(picked);
        if (!mounted) return;
        setState(() {
          photo = selected;
          position = null;
        });
      }
    } on PlatformException catch (e) {
      if (e.code.contains('access_denied') || e.code.contains('restricted')) {
        message(
          'Проверьте разрешение на доступ к камере или фото.',
          openAppSettings,
        );
      } else {
        rethrow;
      }
    }
  });
  Future<void> fetchGps() => run(() async {
    setState(() => locating = true);
    if (!kIsWeb && !await Geolocator.isLocationServiceEnabled()) {
      message(
        'Включите геолокацию устройства.',
        Geolocator.openLocationSettings,
      );
      return;
    }
    if (!kIsWeb) {
      var grant = await Geolocator.checkPermission();
      if (grant == LocationPermission.denied) {
        grant = await Geolocator.requestPermission();
      }
      if (grant != LocationPermission.whileInUse &&
          grant != LocationPermission.always) {
        message(
          'Для геометки нужен доступ к местоположению.',
          grant == LocationPermission.deniedForever
              ? Geolocator.openAppSettings
              : null,
        );
        return;
      }
    }
    final result = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        timeLimit: Duration(seconds: 30),
      ),
    );
    if (mounted) setState(() => position = result);
  });
  Future<void> save() => run(() async {
    final gps = position!;
    final entry = await store!.save(
      DiaryEntry(
        photo: photo!,
        caption: caption.text.trim(),
        timestamp: gps.timestamp,
        latitude: gps.latitude,
        longitude: gps.longitude,
        altitude: gps.altitude,
        accuracy: gps.accuracy,
      ),
    );
    if (!mounted) return;
    setState(() {
      entries.insert(0, entry);
      photo = null;
      position = null;
      caption.clear();
    });
  });
  String time(DateTime value) => value.toLocal().toString().split('.').first;
  String coords(double lat, double lon) =>
      '${lat.toStringAsFixed(6)}°, ${lon.toStringAsFixed(6)}°';
  @override
  Widget build(BuildContext context) {
    final gps = position;
    final canSave =
        !busy &&
        store != null &&
        photo != null &&
        gps != null &&
        caption.text.trim().isNotEmpty;
    return Scaffold(
      appBar: AppBar(title: const Text('Фотодневник Narxoz')),
      body: SafeArea(
        child: ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: entries.length + 1,
          itemBuilder: (context, i) {
            if (i > 0) {
              final entry = entries[i - 1];
              return ListTile(
                contentPadding: EdgeInsets.zero,
                leading: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image(
                    image: ResizeImage(diaryImage(entry.photo), width: 160),
                    width: 56,
                    height: 56,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => const Icon(Icons.broken_image),
                  ),
                ),
                title: Text(entry.caption),
                subtitle: Text(
                  '${coords(entry.latitude, entry.longitude)}\n${time(entry.timestamp)}',
                ),
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: Container(
                    height: 210,
                    color: Theme.of(context)
                        .colorScheme
                        .surfaceContainerHighest,
                    child: photo == null
                        ? const Icon(Icons.add_a_photo_outlined, size: 48)
                        : Image(image: diaryImage(photo!), fit: BoxFit.contain),
                  ),
                ),
                Wrap(
                  spacing: 8,
                  children: [
                    TextButton.icon(
                      onPressed: busy ? null : () => pick(ImageSource.camera),
                      icon: const Icon(Icons.camera_alt),
                      label: const Text('Снять фото'),
                    ),
                    TextButton.icon(
                      onPressed: busy ? null : () => pick(ImageSource.gallery),
                      icon: const Icon(Icons.photo_library),
                      label: Text(kIsWeb ? 'Выбрать файл' : 'Из галереи'),
                    ),
                  ],
                ),
                OutlinedButton(
                  onPressed: busy ? null : fetchGps,
                  child: locating
                      ? const SizedBox.square(
                          dimension: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Получить GPS'),
                ),
                if (gps != null)
                  Text(
                    'Широта, долгота: ${coords(gps.latitude, gps.longitude)}\nВысота: ${gps.altitude.toStringAsFixed(1)} м · Точность: ±${gps.accuracy.toStringAsFixed(1)} м\nВремя замера: ${time(gps.timestamp)}',
                  ),
                TextField(
                  controller: caption,
                  enabled: !busy,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(labelText: 'Подпись'),
                ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: canSave ? save : null,
                  child: const Text('Сохранить запись'),
                ),
                if (!busy && store == null)
                  TextButton(
                    onPressed: initialize,
                    child: const Text('Повторить загрузку дневника'),
                  ),
                const Divider(height: 32),
                Text(
                  'Записи (${entries.length})',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
