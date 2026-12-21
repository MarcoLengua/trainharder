import 'package:material_ui/material_ui.dart';

import '../controllers/hang_controller.dart';
import '../services/voice_commands.dart';
import 'settings_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.hang, required this.voice});

  final HangController hang;
  final VoiceCommandService voice;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  HangController get hang => widget.hang;
  VoiceCommandService get voice => widget.voice;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _startVoice();
  }

  Future<void> _startVoice() async {
    await voice.init();
    await voice.configure(
      enabled: hang.settings.voiceCommands,
      localeId: hang.settings.language.localeId,
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      voice.resume();
    } else if (state == AppLifecycleState.paused) {
      voice.pause();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _openSettings() async {
    if (hang.isRunning) return;
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => SettingsScreen(hang: hang),
    ));
    await voice.configure(
      enabled: hang.settings.voiceCommands,
      localeId: hang.settings.language.localeId,
    );
  }

  Color _background() {
    switch (hang.phase) {
      case HangPhase.idle:
        return const Color(0xFF121212);
      case HangPhase.leadIn:
        return const Color(0xFF4A3300);
      case HangPhase.hanging:
        final r = hang.remaining;
        if (r != null && r <= 0) return const Color(0xFF5C0A0A);
        return hang.inCountdown ? const Color(0xFF7A1010) : const Color(0xFF0D2A4A);
      case HangPhase.finished:
        return hang.lastReachedTarget
            ? const Color(0xFF0E3B1A)
            : const Color(0xFF1E1E1E);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([hang, voice]),
      builder: (context, _) {
        return AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          color: _background(),
          child: Scaffold(
            backgroundColor: Colors.transparent,
            body: SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                child: Column(
                  children: [
                    _TopBar(
                      voice: voice,
                      voiceEnabled: hang.settings.voiceCommands,
                      onSettings: hang.isRunning ? null : _openSettings,
                    ),
                    Expanded(child: _Display(hang: hang)),
                    _HintBanner(text: hang.hintText),
                    const SizedBox(height: 16),
                    _BigButton(hang: hang),
                    const SizedBox(height: 12),
                    _Footer(hang: hang),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.voice,
    required this.voiceEnabled,
    required this.onSettings,
  });

  final VoiceCommandService voice;
  final bool voiceEnabled;
  final VoidCallback? onSettings;

  @override
  Widget build(BuildContext context) {
    final String label;
    final Color color;
    final IconData icon;
    if (!voiceEnabled) {
      label = 'Voice off';
      color = Colors.white38;
      icon = Icons.mic_off;
    } else if (voice.permissionDenied) {
      label = 'Mic permission needed';
      color = Colors.redAccent;
      icon = Icons.mic_off;
    } else if (!voice.available) {
      label = 'Speech not available';
      color = Colors.redAccent;
      icon = Icons.mic_off;
    } else {
      label = voice.listening
          ? (voice.lastHeard.isEmpty ? 'Listening…' : '“${voice.lastHeard}”')
          : 'Listening…';
      color = voice.listening ? Colors.greenAccent : Colors.white54;
      icon = Icons.mic;
    }
    return Row(
      children: [
        const Text('TRAINHARDER',
            style: TextStyle(
                fontWeight: FontWeight.w900,
                letterSpacing: 3,
                fontSize: 18)),
        const SizedBox(width: 12),
        Expanded(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Icon(icon, color: color, size: 20),
              const SizedBox(width: 4),
              Flexible(
                child: Text(label,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: color, fontSize: 14)),
              ),
            ],
          ),
        ),
        IconButton(
          icon: const Icon(Icons.settings, size: 28),
          onPressed: onSettings,
        ),
      ],
    );
  }
}

const _digits = [FontFeature.tabularFigures()];

class _Display extends StatelessWidget {
  const _Display({required this.hang});

  final HangController hang;

  @override
  Widget build(BuildContext context) {
    final s = hang.settings;
    String big;
    String? fraction;
    String caption;
    Color color = Colors.white;
    double? progress;

    switch (hang.phase) {
      case HangPhase.idle:
        big = s.hasTarget ? '${s.targetSeconds}' : '0';
        caption = s.hasTarget
            ? 'seconds target\nsay “START”'
            : 'open-ended\nsay “START”';
        color = Colors.white70;
      case HangPhase.leadIn:
        big = '${hang.leadInRemaining}';
        caption = 'get ready – grab the bar';
        color = Colors.amberAccent;
      case HangPhase.hanging:
        final ms = hang.elapsed.inMilliseconds;
        final r = hang.remaining;
        if (hang.inCountdown && r != null && r > 0) {
          // Final countdown: show the number that was just spoken, huge.
          big = '${r.ceil()}';
          caption = 'elapsed ${(ms / 1000).toStringAsFixed(1)} s';
          color = Colors.white;
        } else if (r != null && r <= 0) {
          big = '+${(-r).floor()}';
          caption = 'overtime – say “STOP”';
          color = Colors.orangeAccent;
        } else {
          big = '${ms ~/ 1000}';
          fraction = '.${(ms % 1000) ~/ 100}';
          caption = r != null ? '${r.ceil()} s to go' : 'seconds';
        }
        if (s.hasTarget) {
          progress = (ms / 1000 / s.targetSeconds).clamp(0.0, 1.0);
        }
      case HangPhase.finished:
        final ms = hang.lastResult.inMilliseconds;
        big = '${ms ~/ 1000}';
        fraction = '.${(ms % 1000) ~/ 100}';
        caption = hang.lastReachedTarget
            ? 'target reached!\nsay “START” for the next one'
            : 'seconds\nsay “START” for the next one';
        color = hang.lastReachedTarget ? Colors.greenAccent : Colors.white;
    }

    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Expanded(
          child: FittedBox(
            fit: BoxFit.contain,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(big,
                    style: TextStyle(
                      fontSize: 300,
                      height: 1.0,
                      fontWeight: FontWeight.w800,
                      color: color,
                      fontFeatures: _digits,
                    )),
                if (fraction != null)
                  Text(fraction,
                      style: TextStyle(
                        fontSize: 110,
                        fontWeight: FontWeight.w600,
                        color: color.withValues(alpha: 0.6),
                        fontFeatures: _digits,
                      )),
              ],
            ),
          ),
        ),
        if (progress != null) ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 14,
              backgroundColor: Colors.white12,
              color: hang.inCountdown ? Colors.redAccent : Colors.lightBlueAccent,
            ),
          ),
          const SizedBox(height: 12),
        ],
        Text(caption,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 24, color: Colors.white70)),
      ],
    );
  }
}

class _HintBanner extends StatelessWidget {
  const _HintBanner({required this.text});

  final String? text;

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      opacity: text == null ? 0 : 1,
      duration: const Duration(milliseconds: 200),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
        decoration: BoxDecoration(
          color: Colors.white10,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Text(
          text ?? ' ',
          textAlign: TextAlign.center,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }
}

class _BigButton extends StatelessWidget {
  const _BigButton({required this.hang});

  final HangController hang;

  @override
  Widget build(BuildContext context) {
    final running = hang.isRunning;
    return SizedBox(
      width: double.infinity,
      height: 110,
      child: FilledButton(
        style: FilledButton.styleFrom(
          backgroundColor: running ? Colors.redAccent : Colors.greenAccent.shade700,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        ),
        onPressed: hang.toggle,
        child: Text(running ? 'STOP' : 'START',
            style: const TextStyle(
                fontSize: 44, fontWeight: FontWeight.w900, letterSpacing: 4)),
      ),
    );
  }
}

class _Footer extends StatelessWidget {
  const _Footer({required this.hang});

  final HangController hang;

  String _fmt(Duration? d) =>
      d == null ? '–' : '${(d.inMilliseconds / 1000).toStringAsFixed(1)} s';

  @override
  Widget build(BuildContext context) {
    final h = hang.history;
    final last = h.isEmpty ? null : h.last.duration;
    final today = DateTime.now();
    final todayCount = h
        .where((r) =>
            r.at.year == today.year &&
            r.at.month == today.month &&
            r.at.day == today.day)
        .length;
    const style = TextStyle(fontSize: 16, color: Colors.white60);
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text('Last ${_fmt(last)}', style: style),
        Text('Best ${_fmt(hang.best)}', style: style),
        Text('Today $todayCount×', style: style),
      ],
    );
  }
}
