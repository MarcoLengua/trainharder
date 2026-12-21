import 'dart:async';
import 'dart:math';

import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../../models/settings.dart';
import '../phrases.dart';
import 'voice_engine.dart';

/// Fallback: Android's (Google) speech recognizer, restarted in a loop.
/// Android ends every session after a few seconds of silence, so the mic is
/// briefly off between sessions – less reliable than the offline engine.
class GoogleVoiceEngine extends VoiceEngine {
  GoogleVoiceEngine(super.onCommand);

  /// Near-misses the recognizer often returns for a single word said from afar.
  static const _start = {...startWords, 'starting', 'startet', 'star', 'stars'};
  static const _stop = {...stopWords, 'stopping', 'stoppt', 'stob', 'stopper'};

  final SpeechToText _stt = SpeechToText();
  bool _initialized = false;
  bool _wanted = false;
  String _localeId = 'en-US';
  int _consumedWords = 0;
  Timer? _restartTimer;

  @override
  Future<void> start({required AppLanguage language, required double gain}) async {
    _localeId = language.localeId;
    _wanted = true;
    if (!_initialized) {
      try {
        _initialized = await _stt.initialize(
          onStatus: _onStatus,
          onError: _onError,
          debugLogging: false,
        );
      } catch (_) {
        _initialized = false;
      }
      if (!_initialized) {
        permissionDenied = !(await _stt.hasPermission);
        failed = !permissionDenied;
        status = failed ? 'Speech recognition not available' : null;
        notifyListeners();
        return;
      }
    }
    if (_stt.isListening) await _stt.cancel(); // picks up a new language
    _scheduleRestart(0);
  }

  @override
  Future<void> stop() async {
    _wanted = false;
    _restartTimer?.cancel();
    if (_stt.isListening) await _stt.cancel();
    listening = false;
    notifyListeners();
  }

  void _scheduleRestart(int ms) {
    if (!_wanted) return;
    _restartTimer?.cancel();
    _restartTimer = Timer(Duration(milliseconds: ms), _listen);
  }

  Future<void> _listen() async {
    if (!_wanted || _stt.isListening) return;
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

  void _onStatus(String s) {
    final now = s == SpeechToText.listeningStatus;
    if (now != listening) {
      listening = now;
      notifyListeners();
    }
    if (s == SpeechToText.doneStatus || s == SpeechToText.notListeningStatus) {
      _scheduleRestart(100);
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
    _scheduleRestart(error.errorMsg == 'error_busy' ? 800 : 100);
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
    // Partial results grow ("start" -> "start now"): only look at words after
    // the last command we already acted on.
    if (_consumedWords > words.length) _consumedWords = 0;
    for (var i = _consumedWords; i < words.length; i++) {
      final w = words[i];
      final cmd = _start.contains(w)
          ? VoiceCommand.start
          : _stop.contains(w)
              ? VoiceCommand.stop
              : null;
      if (cmd != null) {
        _consumedWords = i + 1;
        onCommand(cmd);
      }
    }
    if (result.finalResult) _consumedWords = 0;
  }

  @override
  void dispose() {
    _restartTimer?.cancel();
    _stt.cancel();
    super.dispose();
  }
}
