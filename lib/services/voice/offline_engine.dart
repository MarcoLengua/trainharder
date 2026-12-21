import 'dart:async';

import 'package:flutter/services.dart';

import '../../models/settings.dart';
import 'voice_engine.dart';

/// Always-on offline keyword spotting (Vosk, see KeywordSpotter.kt).
/// Listens continuously with adjustable microphone gain – works from a distance.
class OfflineVoiceEngine extends VoiceEngine {
  OfflineVoiceEngine(super.onCommand);

  static const _method = MethodChannel('trainharder/keywords');
  static const _events = EventChannel('trainharder/keywords/events');

  StreamSubscription<dynamic>? _sub;
  bool _wanted = false;

  @override
  Future<void> start({required AppLanguage language, required double gain}) async {
    _wanted = true;
    _sub ??= _events.receiveBroadcastStream().listen(_onEvent);
    final granted =
        await _method.invokeMethod<bool>('requestPermission') ?? false;
    permissionDenied = !granted;
    if (!granted || !_wanted) {
      notifyListeners();
      return;
    }
    failed = false;
    status = null;
    notifyListeners();
    try {
      await _method.invokeMethod('start', {
        'language': language == AppLanguage.german ? 'de' : 'en',
        'gain': gain,
      });
    } on PlatformException catch (e) {
      status = e.message;
      failed = true;
      notifyListeners();
    }
  }

  @override
  Future<void> stop() async {
    _wanted = false;
    await _method.invokeMethod('stop');
    listening = false;
    levelDb = null;
    notifyListeners();
  }

  @override
  void setGain(double gain) {
    _method.invokeMethod('setGain', {'gain': gain});
  }

  void _onEvent(dynamic event) {
    if (event is! Map) return;
    switch (event['type']) {
      case 'level':
        levelDb = (event['db'] as num).toDouble();
      case 'heard':
        lastHeard = event['text'] as String;
      case 'command':
        onCommand(event['command'] == 'start'
            ? VoiceCommand.start
            : VoiceCommand.stop);
        return;
      case 'state':
        listening = event['listening'] == true;
        if (!listening) levelDb = null;
      case 'model':
        switch (event['state']) {
          case 'downloading':
            final p = ((event['progress'] as num?) ?? 0) * 100;
            status = 'Downloading voice model ${p.round()}%';
          case 'unpacking':
            status = 'Unpacking voice model…';
          case 'loading':
            status = 'Loading voice model…';
          case 'ready':
            status = null;
          case 'error':
            status = 'Voice model download failed';
            failed = true;
        }
      case 'error':
        status = event['message'] as String?;
        failed = true;
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }
}
