import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/settings.dart';

class Storage {
  Storage(this._prefs);

  static const _settingsKey = 'hang_settings_v1';
  static const _historyKey = 'hang_history_v1';
  static const _maxHistory = 200;

  final SharedPreferences _prefs;

  static Future<Storage> open() async =>
      Storage(await SharedPreferences.getInstance());

  HangSettings loadSettings() {
    final raw = _prefs.getString(_settingsKey);
    if (raw == null) return const HangSettings();
    try {
      return HangSettings.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return const HangSettings();
    }
  }

  Future<void> saveSettings(HangSettings s) =>
      _prefs.setString(_settingsKey, jsonEncode(s.toJson()));

  List<HangRecord> loadHistory() {
    final raw = _prefs.getString(_historyKey);
    if (raw == null) return [];
    try {
      return (jsonDecode(raw) as List)
          .map((e) => HangRecord.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveHistory(List<HangRecord> history) {
    final trimmed = history.length > _maxHistory
        ? history.sublist(history.length - _maxHistory)
        : history;
    return _prefs.setString(
        _historyKey, jsonEncode(trimmed.map((r) => r.toJson()).toList()));
  }
}
