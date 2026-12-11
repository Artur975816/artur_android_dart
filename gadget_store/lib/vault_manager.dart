import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Domain model for one note (Lab 11).
class NoteItem {
  final String id;
  final String title;
  final String dateText;
  bool isCompleted;

  NoteItem({
    required this.id,
    required this.title,
    required this.dateText,
    this.isCompleted = false,
  });

  // Model -> Map
  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'dateText': dateText,
    'isCompleted': isCompleted,
  };

  // Map -> Model
  factory NoteItem.fromJson(Map<String, dynamic> json) => NoteItem(
    id: json['id'] as String,
    title: json['title'] as String,
    dateText: (json['dateText'] as String?) ?? '',
    isCompleted: json['isCompleted'] as bool? ?? false,
  );
}

/// Dark mode + username, stored as primitives in SharedPreferences.
class SettingsManager extends ChangeNotifier {
  static const darkModeKey = 'app_theme_dark_mode';
  static const userNameKey = 'user_display_name';
  static const defaultName = 'Guest User';

  bool _isDarkMode = false;
  String _userName = defaultName;

  bool get isDarkMode => _isDarkMode;
  String get userName => _userName;
  bool get hasCustomName => _userName != defaultName;

  /// Called in main() BEFORE runApp() -> no white flash in dark mode.
  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    // First install: keys do not exist and return null -> use fallbacks.
    _isDarkMode = prefs.getBool(darkModeKey) ?? false;
    _userName = prefs.getString(userNameKey) ?? defaultName;
  }

  Future<void> setDarkMode(bool value) async {
    _isDarkMode = value;
    notifyListeners(); // UI switches theme instantly
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(darkModeKey, value);
  }

  Future<void> saveUserName(String name) async {
    _userName = name.trim().isEmpty ? defaultName : name.trim();
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(userNameKey, _userName);
  }
}

/// Notes list: the whole List<NoteItem> is saved as ONE JSON string.
class NotesManager extends ChangeNotifier {
  static const storageKey = 'saved_notes';

  final List<NoteItem> _notes = [];
  List<NoteItem> get notes => List.unmodifiable(_notes);

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final rawJson = prefs.getString(storageKey);
      if (rawJson == null) return;
      final List<dynamic> decoded = jsonDecode(rawJson);
      _notes
        ..clear()
        ..addAll(
          decoded.map((item) => NoteItem.fromJson(item as Map<String, dynamic>)),
        );
    } catch (e) {
      debugPrint('Failed to load notes: $e');
      _notes.clear();
    }
  }

  Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonString = jsonEncode(_notes.map((n) => n.toJson()).toList());
      await prefs.setString(storageKey, jsonString);
    } catch (e) {
      debugPrint('Failed to save notes: $e');
    }
  }

  static String _two(int v) => v.toString().padLeft(2, '0');

  Future<void> addNote(String title) async {
    final now = DateTime.now();
    _notes.insert(
      0, // prepend: newest note on top
      NoteItem(
        id: now.microsecondsSinceEpoch.toString(),
        title: title.trim(),
        dateText:
            '${_two(now.day)}.${_two(now.month)}.${now.year}  ${_two(now.hour)}:${_two(now.minute)}',
      ),
    );
    notifyListeners();
    await _persist();
  }

  Future<void> toggle(String id) async {
    final index = _notes.indexWhere((n) => n.id == id);
    if (index < 0) return;
    _notes[index].isCompleted = !_notes[index].isCompleted;
    notifyListeners();
    await _persist();
  }

  Future<void> delete(String id) async {
    _notes.removeWhere((n) => n.id == id);
    notifyListeners();
    await _persist();
  }
}
