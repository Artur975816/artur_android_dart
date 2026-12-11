import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as path;

import 'package:path_provider/path_provider.dart';

import 'diary_entry.dart';

typedef DiaryPhoto = File;
typedef DiaryEntry = PhotoEntry<File>;
Future<DiaryStore> openDiary() async {
  final docs = await getApplicationDocumentsDirectory();
  return DiaryStore(Directory(path.join(docs.path, 'photo_diary')));
}

class DiaryStore {
  final Directory root;
  const DiaryStore(this.root);
  void close() {}
  Future<List<DiaryEntry>> load() async {
    await root.create(recursive: true);
    final result = <DiaryEntry>[];
    await for (final dir in root.list()) {
      if (dir is Directory && path.basename(dir.path).startsWith('entry-')) {
        final data = jsonDecode(
          await File(path.join(dir.path, 'entry.json')).readAsString(),
        );
        result.add(
          DiaryEntry.fromJson(
            File(path.join(dir.path, data['photo'] as String)),
            data as Map<String, dynamic>,
          ),
        );
      }
    }
    return result..sort((a, b) => b.timestamp.compareTo(a.timestamp));
  }

  Future<DiaryEntry> save(DiaryEntry draft) async {
    final staging = await root.createTemp('draft-');
    try {
      final filename = 'photo${path.extension(draft.photo.path)}';
      await draft.photo.copy(path.join(staging.path, filename));
      final data = {...draft.toJson(), 'photo': filename};
      await File(path.join(staging.path, 'entry.json'))
          .writeAsString(jsonEncode(data), flush: true);
      final dir = await staging.rename(
        path.join(root.path, 'entry-${path.basename(staging.path)}'),
      );
      return DiaryEntry.fromJson(File(path.join(dir.path, filename)), data);
    } catch (_) {
      if (await staging.exists()) await staging.delete(recursive: true);
      rethrow;
    }
  }
}
