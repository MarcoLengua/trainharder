import 'package:flutter/foundation.dart';

import '../../models/settings.dart';
import 'google_engine.dart';
import 'offline_engine.dart';
import 'voice_engine.dart';

export 'voice_engine.dart' show VoiceCommand;

/// Picks the voice engine from the settings, falls back to Google speech if the
/// offline engine fails, and filters commands (echo guard, de-duplication).
class VoiceCommandService extends ChangeNotifier {
  VoiceCommandService({required this.onCommand, required this.isEchoGuarded}) {
    _offline = OfflineVoiceEngine(_raw)..addListener(_onEngineChanged);
    _google = GoogleVoiceEngine(_raw)..addListener(_onEngineChanged);
  }

  final void Function(VoiceCommand command) onCommand;
  final bool Function() isEchoGuarded;

  late final OfflineVoiceEngine _offline;
  late final GoogleVoiceEngine _google;
  VoiceEngine? _running;

  bool _enabled = false;
  bool _paused = false;
  VoiceEngineType _type = VoiceEngineType.offline;
  AppLanguage _language = AppLanguage.english;
  double _gain = 5;

  /// While true, words are still recognized and shown, but no command fires
  /// (used by the settings screen to test the microphone).
  bool muteCommands = false;

  DateTime _lastCommandAt = DateTime.fromMillisecondsSinceEpoch(0);
  VoiceCommand? _lastCommand;

  bool get enabled => _enabled;

  /// True when the offline engine failed and Google speech is used instead.
  bool get usingFallback =>
      _type == VoiceEngineType.offline && _engineFor(_type) == _google;

  VoiceEngine get _current => _running ?? _engineFor(_type);
  bool get listening => _current.listening;
  bool get permissionDenied => _current.permissionDenied;
  String get lastHeard => _current.lastHeard;
  String? get status => _current.status;
  double? get levelDb => _current.levelDb;

  VoiceEngine _engineFor(VoiceEngineType t) =>
      t == VoiceEngineType.offline && !_offline.failed ? _offline : _google;

  Future<void> configure(HangSettings s) async {
    final restart = s.voiceEngine != _type || s.language != _language;
    _enabled = s.voiceCommands;
    _type = s.voiceEngine;
    _language = s.language;
    if (s.micGain != _gain) {
      _gain = s.micGain;
      _running?.setGain(_gain);
    }
    await _apply(forceRestart: restart);
  }

  /// Live gain change while dragging the sensitivity slider.
  void previewGain(double gain) => _running?.setGain(gain);

  void pause() {
    _paused = true;
    _apply();
  }

  void resume() {
    _paused = false;
    _apply();
  }

  Future<void> _apply({bool forceRestart = false}) async {
    final want = _enabled && !_paused ? _engineFor(_type) : null;
    if (_running != null && (_running != want || forceRestart)) {
      final old = _running!;
      _running = null;
      await old.stop();
    }
    if (want != null && _running == null) {
      _running = want;
      await want.start(language: _language, gain: _gain);
    }
    notifyListeners();
  }

  void _onEngineChanged() {
    // Offline engine broke (no model / no internet for the first download):
    // switch to Google speech so voice control keeps working.
    if (_running == _offline && _offline.failed) {
      _apply(forceRestart: true);
      return;
    }
    notifyListeners();
  }

  void _raw(VoiceCommand cmd) {
    if (muteCommands || isEchoGuarded()) return;
    final now = DateTime.now();
    if (cmd == _lastCommand &&
        now.difference(_lastCommandAt) < const Duration(milliseconds: 1200)) {
      return;
    }
    _lastCommand = cmd;
    _lastCommandAt = now;
    onCommand(cmd);
  }

  @override
  void dispose() {
    _offline.dispose();
    _google.dispose();
    super.dispose();
  }
}
