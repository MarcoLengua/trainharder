import 'package:flutter_tts/flutter_tts.dart';

import '../models/settings.dart';
import 'phrases.dart';

/// Text-to-speech output. Every new announcement interrupts the previous one,
/// so the countdown numbers always land on time.
class Announcer {
  final FlutterTts _tts = FlutterTts();
  DateTime _echoGuardUntil = DateTime.fromMillisecondsSinceEpoch(0);

  /// True while the app itself is saying something that contains "start"/"stop",
  /// so the microphone does not react to the phone's own speaker.
  bool get isEchoGuarded => DateTime.now().isBefore(_echoGuardUntil);

  Future<void> init() async {
    await _tts.awaitSpeakCompletion(false);
    try {
      await _tts.setQueueMode(0); // 0 = flush (Android)
    } catch (_) {}
    // Prefer Google's engine on Pixel – best quality, works offline.
    try {
      final engines = await _tts.getEngines;
      if (engines is List && engines.contains('com.google.android.tts')) {
        await _tts.setEngine('com.google.android.tts');
      }
    } catch (_) {}
  }

  Future<void> apply(HangSettings s) async {
    await _tts.setLanguage(s.language.localeId);
    await _tts.setSpeechRate(s.speechRate);
    await _tts.setVolume(s.volume);
    await _tts.setPitch(1.0);
  }

  Future<void> say(String text) async {
    if (containsCommandWord(text)) {
      _echoGuardUntil =
          DateTime.now().add(Duration(milliseconds: 1200 + text.length * 90));
    }
    await _tts.stop();
    await _tts.speak(text);
  }

  Future<void> stop() => _tts.stop();
}
