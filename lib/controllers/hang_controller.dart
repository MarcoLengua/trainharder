import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../models/settings.dart';
import '../services/announcer.dart';
import '../services/phrases.dart';
import '../services/storage.dart';

enum HangPhase { idle, leadIn, hanging, finished }

/// The dead hang timer: lead-in, elapsed time, hints, final countdown, result.
class HangController extends ChangeNotifier {
  HangController({required this.storage, required this.announcer})
      : _settings = storage.loadSettings(),
        _history = storage.loadHistory();

  final Storage storage;
  final Announcer announcer;

  HangSettings _settings;
  final List<HangRecord> _history;

  HangPhase phase = HangPhase.idle;
  int leadInRemaining = 0;
  Duration lastResult = Duration.zero;
  bool lastReachedTarget = false;
  String? hintText;

  final Stopwatch _stopwatch = Stopwatch();
  Timer? _ticker;
  Timer? _leadInTimer;
  Timer? _hintClearTimer;
  int _lastSecond = 0;
  Map<int, String> _schedule = const {};

  HangSettings get settings => _settings;
  List<HangRecord> get history => List.unmodifiable(_history);
  Phrases get phrases => Phrases(_settings.language);
  Duration get elapsed => _stopwatch.elapsed;
  bool get isRunning => phase == HangPhase.leadIn || phase == HangPhase.hanging;

  /// Seconds left to the target (negative = overtime). Null if open-ended.
  double? get remaining => _settings.hasTarget
      ? _settings.targetSeconds - elapsed.inMilliseconds / 1000
      : null;

  /// True during the final spoken countdown (and in overtime).
  bool get inCountdown {
    final r = remaining;
    return phase == HangPhase.hanging &&
        r != null &&
        _settings.countdownSeconds > 0 &&
        r <= _settings.countdownSeconds;
  }

  Duration? get best => _history.isEmpty
      ? null
      : _history.map((r) => r.duration).reduce((a, b) => a > b ? a : b);

  Future<void> updateSettings(HangSettings s) async {
    _settings = s;
    await announcer.apply(s);
    await storage.saveSettings(s);
    notifyListeners();
  }

  void toggle() => isRunning ? stop() : start();

  void start() {
    if (isRunning) return;
    hintText = null;
    if (_settings.leadInSeconds > 0) {
      phase = HangPhase.leadIn;
      leadInRemaining = _settings.leadInSeconds;
      announcer.say('$leadInRemaining');
      HapticFeedback.mediumImpact();
      _leadInTimer = Timer.periodic(const Duration(seconds: 1), (t) {
        leadInRemaining--;
        if (leadInRemaining <= 0) {
          t.cancel();
          _beginHang();
        } else {
          announcer.say('$leadInRemaining');
          HapticFeedback.mediumImpact();
          notifyListeners();
        }
      });
      notifyListeners();
    } else {
      _beginHang();
    }
  }

  void _beginHang() {
    phase = HangPhase.hanging;
    _schedule = _settings.hintSchedule();
    _lastSecond = 0;
    _stopwatch
      ..reset()
      ..start();
    announcer.say(phrases.go);
    HapticFeedback.heavyImpact();
    _ticker = Timer.periodic(const Duration(milliseconds: 50), (_) => _tick());
    notifyListeners();
  }

  void _tick() {
    final s = _stopwatch.elapsed.inSeconds;
    if (s > _lastSecond) {
      _lastSecond = s;
      _onSecond(s);
    }
    if (phase == HangPhase.hanging) notifyListeners();
  }

  void _onSecond(int s) {
    final target = _settings.targetSeconds;
    if (_settings.hasTarget) {
      final left = target - s;
      if (left == 0) {
        HapticFeedback.heavyImpact();
        if (_settings.autoStopAtTarget) {
          _finish(Duration(seconds: target), reachedTarget: true);
        } else {
          announcer.say(phrases.timeUp);
          _showHint(phrases.timeUp);
        }
        return;
      }
      if (left > 0 && left <= _settings.countdownSeconds) {
        announcer.say('$left');
        HapticFeedback.lightImpact();
        return;
      }
      // Overtime: call out every 5 seconds past the target.
      if (left < 0 && (-left) % 5 == 0) {
        announcer.say('+${-left}');
        return;
      }
    }
    final message = _schedule[s];
    if (message != null) {
      announcer.say(phrases.hint(s, message));
      HapticFeedback.selectionClick();
      _showHint(message.isEmpty ? phrases.duration(s) : message);
    }
  }

  void _showHint(String text) {
    hintText = text;
    _hintClearTimer?.cancel();
    _hintClearTimer = Timer(const Duration(seconds: 4), () {
      hintText = null;
      notifyListeners();
    });
  }

  void stop() {
    if (phase == HangPhase.leadIn) {
      _leadInTimer?.cancel();
      phase = HangPhase.idle;
      announcer.say(phrases.cancelled);
      notifyListeners();
      return;
    }
    if (phase != HangPhase.hanging) return;
    final d = _stopwatch.elapsed;
    _finish(d,
        reachedTarget:
            _settings.hasTarget && d.inSeconds >= _settings.targetSeconds);
  }

  void _finish(Duration d, {required bool reachedTarget}) {
    _ticker?.cancel();
    _stopwatch.stop();
    phase = HangPhase.finished;
    lastResult = d;
    lastReachedTarget = reachedTarget;
    hintText = null;
    HapticFeedback.heavyImpact();
    if (reachedTarget && _settings.autoStopAtTarget && d.inSeconds == _settings.targetSeconds) {
      announcer.say(phrases.finishedAtTarget(d.inSeconds));
    } else {
      announcer.say(phrases.result(d.inSeconds));
    }
    // Ignore accidental taps / false triggers under 1 s.
    if (d.inMilliseconds >= 1000) {
      _history.add(HangRecord(
          at: DateTime.now(), duration: d, target: _settings.targetSeconds));
      storage.saveHistory(_history);
    }
    notifyListeners();
  }

  /// Back to the idle screen without starting.
  void reset() {
    if (isRunning) return;
    phase = HangPhase.idle;
    notifyListeners();
  }

  Future<void> clearHistory() async {
    _history.clear();
    await storage.saveHistory(_history);
    notifyListeners();
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _leadInTimer?.cancel();
    _hintClearTimer?.cancel();
    super.dispose();
  }
}
