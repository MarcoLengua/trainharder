/// A spoken training hint at a fixed second of the hang, e.g. 20 s "Shoulders active".
class TrainingHint {
  const TrainingHint({required this.seconds, this.message = ''});

  final int seconds;
  final String message;

  Map<String, dynamic> toJson() => {'s': seconds, 'm': message};

  factory TrainingHint.fromJson(Map<String, dynamic> json) => TrainingHint(
        seconds: (json['s'] as num).toInt(),
        message: (json['m'] as String?) ?? '',
      );
}

enum AppLanguage {
  english('en-US', 'English'),
  german('de-DE', 'Deutsch');

  const AppLanguage(this.localeId, this.label);
  final String localeId;
  final String label;
}

enum VoiceEngineType {
  /// Always-on offline keyword spotting with mic gain (recommended).
  offline,

  /// Android/Google speech recognizer (needs no model download).
  google,
}

class HangSettings {
  const HangSettings({
    this.targetSeconds = 60,
    this.countdownSeconds = 10,
    this.hintIntervalSeconds = 15,
    this.customHints = const [],
    this.autoStopAtTarget = true,
    this.leadInSeconds = 0,
    this.voiceCommands = true,
    this.language = AppLanguage.english,
    this.speechRate = 0.55,
    this.volume = 1.0,
    this.voiceEngine = VoiceEngineType.offline,
    this.micSensitivity = 5,
  });

  /// Target hang time. 0 = open-ended (count up until "stop").
  final int targetSeconds;

  /// Spoken countdown in the last N seconds before the target (0 = off).
  final int countdownSeconds;

  /// Announce the elapsed time every N seconds (0 = off).
  final int hintIntervalSeconds;

  /// Hints at specific seconds, optionally with a message.
  final List<TrainingHint> customHints;

  /// Stop automatically when the target is reached; otherwise keep counting (overtime).
  final bool autoStopAtTarget;

  /// "3, 2, 1, go" after saying start, so there is time to grab the bar (0 = start immediately).
  final int leadInSeconds;

  final bool voiceCommands;
  final AppLanguage language;
  final double speechRate;
  final double volume;
  final VoiceEngineType voiceEngine;

  /// 1..10 – microphone gain for the offline engine (1 = none, 10 = 10×).
  final int micSensitivity;

  double get micGain => micSensitivity.toDouble();

  bool get hasTarget => targetSeconds > 0;

  /// Second -> optional message for every hint that should fire during a hang.
  /// Seconds inside the final countdown are skipped (the countdown wins).
  Map<int, String> hintSchedule() {
    final schedule = <int, String>{};
    final limit = hasTarget ? targetSeconds - countdownSeconds : 60 * 60;
    if (hintIntervalSeconds > 0) {
      for (var s = hintIntervalSeconds; s <= limit; s += hintIntervalSeconds) {
        schedule[s] = '';
      }
    }
    for (final h in customHints) {
      if (h.seconds > 0 && h.seconds <= limit) schedule[h.seconds] = h.message;
    }
    if (hasTarget) schedule.remove(targetSeconds);
    return schedule;
  }

  HangSettings copyWith({
    int? targetSeconds,
    int? countdownSeconds,
    int? hintIntervalSeconds,
    List<TrainingHint>? customHints,
    bool? autoStopAtTarget,
    int? leadInSeconds,
    bool? voiceCommands,
    AppLanguage? language,
    double? speechRate,
    double? volume,
    VoiceEngineType? voiceEngine,
    int? micSensitivity,
  }) =>
      HangSettings(
        targetSeconds: targetSeconds ?? this.targetSeconds,
        countdownSeconds: countdownSeconds ?? this.countdownSeconds,
        hintIntervalSeconds: hintIntervalSeconds ?? this.hintIntervalSeconds,
        customHints: customHints ?? this.customHints,
        autoStopAtTarget: autoStopAtTarget ?? this.autoStopAtTarget,
        leadInSeconds: leadInSeconds ?? this.leadInSeconds,
        voiceCommands: voiceCommands ?? this.voiceCommands,
        language: language ?? this.language,
        speechRate: speechRate ?? this.speechRate,
        volume: volume ?? this.volume,
        voiceEngine: voiceEngine ?? this.voiceEngine,
        micSensitivity: micSensitivity ?? this.micSensitivity,
      );

  Map<String, dynamic> toJson() => {
        'targetSeconds': targetSeconds,
        'countdownSeconds': countdownSeconds,
        'hintIntervalSeconds': hintIntervalSeconds,
        'customHints': customHints.map((h) => h.toJson()).toList(),
        'autoStopAtTarget': autoStopAtTarget,
        'leadInSeconds': leadInSeconds,
        'voiceCommands': voiceCommands,
        'language': language.name,
        'speechRate': speechRate,
        'volume': volume,
        'voiceEngine': voiceEngine.name,
        'micSensitivity': micSensitivity,
      };

  factory HangSettings.fromJson(Map<String, dynamic> j) {
    const d = HangSettings();
    return HangSettings(
      targetSeconds: (j['targetSeconds'] as num?)?.toInt() ?? d.targetSeconds,
      countdownSeconds:
          (j['countdownSeconds'] as num?)?.toInt() ?? d.countdownSeconds,
      hintIntervalSeconds:
          (j['hintIntervalSeconds'] as num?)?.toInt() ?? d.hintIntervalSeconds,
      customHints: ((j['customHints'] as List?) ?? const [])
          .map((e) => TrainingHint.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
      autoStopAtTarget: j['autoStopAtTarget'] as bool? ?? d.autoStopAtTarget,
      leadInSeconds: (j['leadInSeconds'] as num?)?.toInt() ?? d.leadInSeconds,
      voiceCommands: j['voiceCommands'] as bool? ?? d.voiceCommands,
      language: AppLanguage.values.firstWhere(
        (l) => l.name == j['language'],
        orElse: () => d.language,
      ),
      speechRate: (j['speechRate'] as num?)?.toDouble() ?? d.speechRate,
      volume: (j['volume'] as num?)?.toDouble() ?? d.volume,
      voiceEngine: VoiceEngineType.values.firstWhere(
        (e) => e.name == j['voiceEngine'],
        orElse: () => d.voiceEngine,
      ),
      micSensitivity:
          ((j['micSensitivity'] as num?)?.toInt() ?? d.micSensitivity).clamp(1, 10),
    );
  }
}

class HangRecord {
  const HangRecord({required this.at, required this.duration, required this.target});

  final DateTime at;
  final Duration duration;
  final int target;

  Map<String, dynamic> toJson() =>
      {'at': at.millisecondsSinceEpoch, 'ms': duration.inMilliseconds, 't': target};

  factory HangRecord.fromJson(Map<String, dynamic> j) => HangRecord(
        at: DateTime.fromMillisecondsSinceEpoch((j['at'] as num).toInt()),
        duration: Duration(milliseconds: (j['ms'] as num).toInt()),
        target: (j['t'] as num?)?.toInt() ?? 0,
      );
}
