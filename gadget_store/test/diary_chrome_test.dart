@TestOn('browser')
library;

import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:idb_shim/idb_browser.dart';
import 'package:labo567/services/diary_store_web.dart';

void main() {
  test(
    'Browser diary reopens and preserves image bytes and coordinates',
    () async {
      const name = 'narxoz_photo_diary';
      await idbFactoryNative.deleteDatabase(name);
      final first = await openDiary();
      final time = DateTime.utc(2026, 1, 1);
      try {
        await first.save(
          DiaryEntry(
            photo: Uint8List.fromList([1, 2, 3]),
            caption: 'Campus',
            timestamp: time,
            latitude: 12.5,
            longitude: 43,
            accuracy: 4,
            altitude: 123,
          ),
        );
      } finally {
        first.close();
      }
      final second = await openDiary();
      try {
        final entry = (await second.load()).single;
        expect(entry.photo, [1, 2, 3]);
        expect(entry.timestamp.toUtc(), time);
        expect(
          [
            entry.caption,
            entry.latitude,
            entry.longitude,
            entry.accuracy,
            entry.altitude,
          ],
          ['Campus', 12.5, 43, 4, 123],
        );
      } finally {
        second.close();
        await idbFactoryNative.deleteDatabase(name);
      }
    },
  );
}
