import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';

import 'phrases.dart';

enum VoiceCommand { start, stop }

/// Keeps the Android speech recognizer running in a loop while the app is open
/// and fires [onCommand] when "start" or "stop" is heard.
///
/// Android ends every recognition session after a few seconds of silence,
/// so the service restarts it automatically.
class VoiceCommandService extends ChangeNotifier {
  VoiceCommandService({required this.onCommand, required this.isEchoGuarded});

  final void Function(VoiceCommand command) onCommand;
  final bool Function() isEchoGuarded;

  final SpeechToText _stt = SpeechToText();

  bool available = false;
  bool listening = false;
  bool permissionDenied = false;
  String lastHeard = '';

  bool _wanted = false; // user setting
  bool _paused = false; // app in background
  String _localeId = 'en-US';
  int _consumedWords = 0;
  Timer? _restartTimer;
  DateTime _lastCommandAt = DateTime.fromMillisecondsSinceEpoch(0);
  VoiceCommand? _lastCommand;

  bool get active => _wanted && !_paused && available;

  Future<void> init() async {
    try {
      available = await _stt.initialize(
        onStatus: _onStatus,
        onError: _onError,
        debugLogging: false,
      );
    } catch (_) {
      available = false;
    }
    if (!available) {
      permissionDenied = !(await _stt.hasPermission);
    }
    notifyListeners();
  }

  Future<void> configure({required bool enabled, required String localeId}) async {
    final localeChanged = localeId != _localeId;
    _localeId = localeId;
    _wanted = enabled;
    if (!enabled) {
      await _halt();
    } else if (!available) {
      await init();
      _scheduleRestart(0);
    } else if (localeChanged && _stt.isListening) {
      await _stt.cancel(); // restarts with the new language via _onStatus
    } else {
      _scheduleRestart(0);
    }
    notifyListeners();
  }

  void pause() {
    _paused = true;
    _halt();
  }

  void resume() {
    _paused = false;
    _scheduleRestart(300);
  }

  Future<void> _halt() async {
    _restartTimer?.cancel();
    if (_stt.isListening) await _stt.cancel();
    listening = false;
    notifyListeners();
  }

  void _scheduleRestart(int ms) {
    if (!active) return;
    _restartTimer?.cancel();
    _restartTimer = Timer(Duration(milliseconds: ms), _listen);
  }

  Future<void> _listen() async {
    if (!active || _stt.isListening) return;
    _consumedWords = 0;
    try {
      await _stt.listen(
        onResult: _onResult,
        listenOptions: SpeechListenOptions(
          localeId: _localeId,
          listenFor: const Duration(minutes: 5),
          pauseFor: const Duration(minutes: 1),
          partialResults: true,
          cancelOnError: false,
          listenMode: ListenMode.dictation,
        ),
      );
    } catch (_) {
      _scheduleRestart(1000);
    }
  }

  void _onStatus(String status) {
    final nowListening = status == SpeechToText.listeningStatus;
    if (nowListening != listening) {
      listening = nowListening;
      notifyListeners();
    }
    if (status == SpeechToText.doneStatus ||
        status == SpeechToText.notListeningStatus) {
      _scheduleRestart(150);
    }
  }

  void _onError(SpeechRecognitionError error) {
    if (error.errorMsg == 'error_permission' ||
        error.errorMsg == 'error_insufficient_permissions') {
      permissionDenied = true;
      _wanted = false;
      notifyListeners();
      return;
    }
    // error_no_match / error_speech_timeout are normal "silence" endings.
    _scheduleRestart(error.errorMsg == 'error_busy' ? 800 : 200);
  }

  void _onResult(SpeechRecognitionResult result) {
    final words = result.recognizedWords
        .toLowerCase()
        .split(RegExp(r'[^a-zäöüß]+'))
        .where((w) => w.isNotEmpty)
        .toList();
    if (words.isNotEmpty) {
      lastHeard = words.sublist(max(0, words.length - 3)).join(' ');
      notifyListeners();
    }
    // Partial results grow ("start" -> "start now"), so only look at words
    // after the last command we already acted on.
    if (_consumedWords > words.length) _consumedWords = 0;
    for (var i = _consumedWords; i < words.length; i++) {
      final w = words[i];
      final cmd = startWords.contains(w)
          ? VoiceCommand.start
          : stopWords.contains(w)
              ? VoiceCommand.stop
              : null;
      if (cmd != null) {
        _consumedWords = i + 1;
        _fire(cmd);
      }
    }
    if (result.finalResult) _consumedWords = 0;
  }

  void _fire(VoiceCommand cmd) {
    if (isEchoGuarded()) return;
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
    _restartTimer?.cancel();
    _stt.cancel();
    super.dispose();
  }
}
