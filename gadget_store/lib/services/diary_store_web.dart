import 'dart:typed_data';

import 'package:idb_shim/idb_browser.dart';

import 'diary_entry.dart';

typedef DiaryPhoto = Uint8List;
typedef DiaryEntry = PhotoEntry<Uint8List>;
Future<DiaryStore> openDiary() async {
  final db = await idbFactoryNative.open(
    'narxoz_photo_diary',
    version: 1,
    onUpgradeNeeded: (event) =>
        event.database.createObjectStore('entries', autoIncrement: true),
  );
  return DiaryStore(db);
}

class DiaryStore {
  final Database db;
  DiaryStore(this.db);
  void close() => db.close();
  Future<List<DiaryEntry>> load() async {
    final txn = db.transaction('entries', idbModeReadOnly);
    final records = await txn.objectStore('entries').getAll();
    final entries = records.cast<Map>().map((row) {
      final data = Map<String, dynamic>.from(row);
      return DiaryEntry.fromJson(
        Uint8List.fromList((data['photo'] as List).cast<int>()),
        data,
      );
    }).toList();
    return entries..sort((a, b) => b.timestamp.compareTo(a.timestamp));
  }

  Future<DiaryEntry> save(DiaryEntry draft) async {
    final txn = db.transaction('entries', idbModeReadWrite);
    await txn.objectStore('entries').add({
      ...draft.toJson(),
      'photo': draft.photo,
    });
    await txn.completed;
    return draft;
  }
}
