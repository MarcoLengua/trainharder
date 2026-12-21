import 'package:flutter_test/flutter_test.dart';
import 'package:trainharder/models/settings.dart';
import 'package:trainharder/services/phrases.dart';

void main() {
  test('60 s target, hints every 15 s, 10 s countdown', () {
    const s = HangSettings(targetSeconds: 60, hintIntervalSeconds: 15, countdownSeconds: 10);
    // 60 is the target and 50..59 belong to the countdown, so 45 is the last hint.
    expect(s.hintSchedule().keys.toList()..sort(), [15, 30, 45]);
  });

  test('custom hint messages override interval hints', () {
    const s = HangSettings(
      targetSeconds: 60,
      hintIntervalSeconds: 15,
      customHints: [TrainingHint(seconds: 30, message: 'Breathe')],
    );
    expect(s.hintSchedule()[30], 'Breathe');
  });

  test('settings survive a JSON round trip', () {
    const s = HangSettings(
      targetSeconds: 90,
      language: AppLanguage.german,
      customHints: [TrainingHint(seconds: 20, message: 'Schultern aktiv')],
      voiceEngine: VoiceEngineType.google,
      micSensitivity: 8,
    );
    final back = HangSettings.fromJson(s.toJson());
    expect(back.voiceEngine, VoiceEngineType.google);
    expect(back.micSensitivity, 8);
    expect(back.targetSeconds, 90);
    expect(back.language, AppLanguage.german);
    expect(back.customHints.single.message, 'Schultern aktiv');
  });

  test('old saved settings default to the offline engine', () {
    final s = HangSettings.fromJson({'targetSeconds': 45});
    expect(s.voiceEngine, VoiceEngineType.offline);
    expect(s.micSensitivity, 5);
  });

  test('spoken durations', () {
    const en = Phrases(AppLanguage.english);
    const de = Phrases(AppLanguage.german);
    expect(en.duration(45), '45 seconds');
    expect(en.duration(90), '1 minute 30');
    expect(de.duration(120), '2 Minuten');
  });

  test('echo guard detects command words', () {
    expect(containsCommandWord('Done. 45 seconds.'), isFalse);
    expect(containsCommandWord('Los!'), isTrue);
    expect(containsCommandWord('Stop swinging'), isTrue);
  });
}
