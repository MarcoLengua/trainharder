import '../models/settings.dart';

/// Words that control the timer by voice. Kept in one place so the announcer
/// can tell when its own speech would sound like a command (echo guard).
const startWords = {'start', 'starts', 'started', 'starten', 'starte', 'los'};
const stopWords = {'stop', 'stops', 'stopp', 'stopped', 'halt'};

bool containsCommandWord(String text) => text
    .toLowerCase()
    .split(RegExp(r'[^a-zäöüß]+'))
    .any((w) => startWords.contains(w) || stopWords.contains(w));

/// Everything the app says out loud, per language.
class Phrases {
  const Phrases(this.language);

  final AppLanguage language;

  bool get _de => language == AppLanguage.german;

  String duration(int seconds) {
    final m = seconds ~/ 60;
    final s = seconds % 60;
    if (_de) {
      if (m == 0) return s == 1 ? '1 Sekunde' : '$s Sekunden';
      final min = m == 1 ? '1 Minute' : '$m Minuten';
      return s == 0 ? min : '$min $s';
    }
    if (m == 0) return s == 1 ? '1 second' : '$s seconds';
    final min = m == 1 ? '1 minute' : '$m minutes';
    return s == 0 ? min : '$min $s';
  }

  String get go => _de ? 'Los!' : 'Go!';
  String get timeUp => _de ? 'Zeit!' : 'Time!';
  String get cancelled => _de ? 'Abgebrochen.' : 'Cancelled.';
  String get ready => _de ? 'Bereit.' : 'Ready.';

  String hint(int seconds, String message) =>
      message.isEmpty ? duration(seconds) : '${duration(seconds)}. $message';

  String finishedAtTarget(int seconds) => '$timeUp ${duration(seconds)}.';

  String result(int seconds) =>
      _de ? 'Fertig. ${duration(seconds)}.' : 'Done. ${duration(seconds)}.';

  String get testSentence => _de
      ? '10, 9, 8. So klingt dein Trainer.'
      : '10, 9, 8. This is how your coach sounds.';
}
