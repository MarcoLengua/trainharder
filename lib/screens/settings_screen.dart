import 'package:material_ui/material_ui.dart';

import '../controllers/hang_controller.dart';
import '../models/settings.dart';
import '../services/phrases.dart';
import '../services/voice/voice_commands.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, required this.hang, required this.voice});

  final HangController hang;
  final VoiceCommandService voice;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late HangSettings s = widget.hang.settings;

  @override
  void initState() {
    super.initState();
    // Words are still recognized here (mic test), but must not start a hang.
    widget.voice.muteCommands = true;
  }

  @override
  void dispose() {
    widget.voice.muteCommands = false;
    super.dispose();
  }

  void _update(HangSettings next) {
    setState(() => s = next);
    widget.hang.updateSettings(next);
    widget.voice.configure(next);
  }

  Future<void> _addHint() async {
    final hint = await showDialog<TrainingHint>(
      context: context,
      builder: (_) => const _HintDialog(),
    );
    if (hint == null) return;
    final hints = [...s.customHints.where((h) => h.seconds != hint.seconds), hint]
      ..sort((a, b) => a.seconds.compareTo(b.seconds));
    _update(s.copyWith(customHints: hints));
  }

  @override
  Widget build(BuildContext context) {
    final schedule = s.hintSchedule().keys.toList()..sort();
    return Scaffold(
      appBar: AppBar(title: const Text('Dead hang settings')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 40),
        children: [
          const _Section('Timer'),
          SwitchListTile(
            title: const Text('Target time'),
            subtitle: Text(s.hasTarget
                ? 'Count down to ${s.targetSeconds} s'
                : 'Open-ended – count up until you say “stop”'),
            value: s.hasTarget,
            onChanged: (v) => _update(s.copyWith(targetSeconds: v ? 60 : 0)),
          ),
          if (s.hasTarget)
            _Stepper(
              label: 'Target',
              value: s.targetSeconds,
              unit: 's',
              min: 5,
              max: 600,
              step: 5,
              onChanged: (v) => _update(s.copyWith(targetSeconds: v)),
            ),
          if (s.hasTarget)
            _Stepper(
              label: 'Final countdown',
              value: s.countdownSeconds,
              unit: 's',
              min: 0,
              max: 30,
              step: 1,
              onChanged: (v) => _update(s.copyWith(countdownSeconds: v)),
            ),
          if (s.hasTarget)
            SwitchListTile(
              title: const Text('Stop automatically at target'),
              subtitle: const Text('Off = keep counting overtime until you say “stop”'),
              value: s.autoStopAtTarget,
              onChanged: (v) => _update(s.copyWith(autoStopAtTarget: v)),
            ),
          _Stepper(
            label: 'Get-ready countdown',
            value: s.leadInSeconds,
            unit: 's',
            min: 0,
            max: 10,
            step: 1,
            onChanged: (v) => _update(s.copyWith(leadInSeconds: v)),
          ),
          const _Section('Training hints'),
          ListTile(
            title: const Text('Announce time every'),
            trailing: DropdownButton<int>(
              value: s.hintIntervalSeconds,
              items: const [0, 5, 10, 15, 20, 30, 60]
                  .map((v) => DropdownMenuItem(
                      value: v, child: Text(v == 0 ? 'off' : '$v s')))
                  .toList(),
              onChanged: (v) => _update(s.copyWith(hintIntervalSeconds: v)),
            ),
          ),
          for (final h in s.customHints)
            ListTile(
              leading: CircleAvatar(child: Text('${h.seconds}')),
              title: Text(h.message.isEmpty ? '(time only)' : h.message),
              subtitle: Text('at ${h.seconds} s'),
              trailing: IconButton(
                icon: const Icon(Icons.delete_outline),
                onPressed: () => _update(s.copyWith(
                    customHints:
                        s.customHints.where((x) => x != h).toList())),
              ),
            ),
          ListTile(
            leading: const Icon(Icons.add),
            title: const Text('Add hint at a specific second'),
            subtitle: const Text('e.g. 20 s – “Shoulders active”'),
            onTap: _addHint,
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              schedule.isEmpty
                  ? 'No hints during the hang.'
                  : 'Hints at: ${schedule.map((x) => '${x}s').join(', ')}'
                      '${s.hasTarget && s.countdownSeconds > 0 ? '  ·  countdown ${s.countdownSeconds}…1' : ''}',
              style: const TextStyle(color: Colors.white60),
            ),
          ),
          const _Section('Voice & audio'),
          SwitchListTile(
            title: const Text('Voice commands'),
            subtitle: const Text('Say “start” / “stop” (also “stopp”, “los”)'),
            value: s.voiceCommands,
            onChanged: (v) => _update(s.copyWith(voiceCommands: v)),
          ),
          if (s.voiceCommands) ...[
            ListTile(
              title: const Text('Recognition'),
              subtitle: Text(s.voiceEngine == VoiceEngineType.offline
                  ? 'Offline, always listening, adjustable sensitivity. '
                      'Downloads a voice model once (~45 MB).'
                  : 'Google speech. No download, but needs to be closer '
                      'and briefly stops listening between phrases.'),
              trailing: SegmentedButton<VoiceEngineType>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(
                      value: VoiceEngineType.offline, label: Text('Offline')),
                  ButtonSegment(
                      value: VoiceEngineType.google, label: Text('Google')),
                ],
                selected: {s.voiceEngine},
                onSelectionChanged: (v) =>
                    _update(s.copyWith(voiceEngine: v.first)),
              ),
            ),
            if (s.voiceEngine == VoiceEngineType.offline)
              ListTile(
                title: Text('Mic sensitivity  ${s.micSensitivity}'),
                subtitle: Slider(
                  value: s.micSensitivity.toDouble(),
                  min: 1,
                  max: 10,
                  divisions: 9,
                  label: '${s.micSensitivity}',
                  onChanged: (v) {
                    setState(() => s = s.copyWith(micSensitivity: v.round()));
                    widget.voice.previewGain(v.roundToDouble());
                  },
                  onChangeEnd: (v) =>
                      _update(s.copyWith(micSensitivity: v.round())),
                ),
              ),
            _MicTest(voice: widget.voice),
          ],
          ListTile(
            title: const Text('Language'),
            subtitle: const Text('For speech recognition and announcements'),
            trailing: SegmentedButton<AppLanguage>(
              segments: AppLanguage.values
                  .map((l) => ButtonSegment(value: l, label: Text(l.label)))
                  .toList(),
              selected: {s.language},
              onSelectionChanged: (v) => _update(s.copyWith(language: v.first)),
            ),
          ),
          ListTile(
            title: const Text('Speech speed'),
            subtitle: Slider(
              value: s.speechRate,
              min: 0.3,
              max: 0.9,
              divisions: 12,
              label: s.speechRate.toStringAsFixed(2),
              onChanged: (v) => setState(() => s = s.copyWith(speechRate: v)),
              onChangeEnd: (v) => _update(s.copyWith(speechRate: v)),
            ),
          ),
          ListTile(
            title: const Text('Voice volume'),
            subtitle: Slider(
              value: s.volume,
              min: 0.2,
              max: 1.0,
              divisions: 8,
              onChanged: (v) => setState(() => s = s.copyWith(volume: v)),
              onChangeEnd: (v) => _update(s.copyWith(volume: v)),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: OutlinedButton.icon(
              icon: const Icon(Icons.volume_up),
              label: const Text('Test voice'),
              onPressed: () => widget.hang.announcer
                  .say(Phrases(s.language).testSentence),
            ),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              'Tip: turn up the phone\'s media volume – announcements play on the media channel.',
              style: TextStyle(color: Colors.white60),
            ),
          ),
          const _Section('History'),
          ListTile(
            title: Text('${widget.hang.history.length} hangs saved'),
            trailing: TextButton(
              onPressed: widget.hang.history.isEmpty
                  ? null
                  : () async {
                      final ok = await showDialog<bool>(
                        context: context,
                        builder: (c) => AlertDialog(
                          title: const Text('Delete history?'),
                          actions: [
                            TextButton(
                                onPressed: () => Navigator.pop(c, false),
                                child: const Text('Cancel')),
                            TextButton(
                                onPressed: () => Navigator.pop(c, true),
                                child: const Text('Delete')),
                          ],
                        ),
                      );
                      if (ok == true) {
                        await widget.hang.clearHistory();
                        setState(() {});
                      }
                    },
              child: const Text('Clear'),
            ),
          ),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section(this.title);

  final String title;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 24, 16, 4),
        child: Text(title.toUpperCase(),
            style: TextStyle(
                color: Theme.of(context).colorScheme.primary,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.5)),
      );
}

class _Stepper extends StatelessWidget {
  const _Stepper({
    required this.label,
    required this.value,
    required this.unit,
    required this.min,
    required this.max,
    required this.step,
    required this.onChanged,
  });

  final String label;
  final int value;
  final String unit;
  final int min;
  final int max;
  final int step;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      title: Text(label),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton.filledTonal(
            icon: const Icon(Icons.remove),
            onPressed: value > min ? () => onChanged((value - step).clamp(min, max)) : null,
          ),
          SizedBox(
            width: 72,
            child: Text(
              value == 0 ? 'off' : '$value $unit',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
            ),
          ),
          IconButton.filledTonal(
            icon: const Icon(Icons.add),
            onPressed: value < max ? () => onChanged((value + step).clamp(min, max)) : null,
          ),
        ],
      ),
    );
  }
}

class _HintDialog extends StatefulWidget {
  const _HintDialog();

  @override
  State<_HintDialog> createState() => _HintDialogState();
}

class _HintDialogState extends State<_HintDialog> {
  final _seconds = TextEditingController();
  final _message = TextEditingController();

  @override
  void dispose() {
    _seconds.dispose();
    _message.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('New hint'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _seconds,
            autofocus: true,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'At second', suffixText: 's'),
          ),
          TextField(
            controller: _message,
            decoration: const InputDecoration(
                labelText: 'Message (optional)', hintText: 'Shoulders active'),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          onPressed: () {
            final sec = int.tryParse(_seconds.text.trim());
            if (sec == null || sec <= 0) return;
            Navigator.pop(context,
                TrainingHint(seconds: sec, message: _message.text.trim()));
          },
          child: const Text('Add'),
        ),
      ],
    );
  }
}

/// Live microphone check: level meter + the words the recognizer hears.
class _MicTest extends StatelessWidget {
  const _MicTest({required this.voice});

  final VoiceCommandService voice;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: voice,
      builder: (context, _) {
        final db = voice.levelDb;
        // -60 dB (silence) .. 0 dB (full scale)
        final level = db == null ? 0.0 : ((db + 60) / 60).clamp(0.0, 1.0);
        final good = db != null && db > -30;
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (db != null) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: level,
                    minHeight: 12,
                    backgroundColor: Colors.white12,
                    color: good ? Colors.greenAccent : Colors.white38,
                  ),
                ),
                const SizedBox(height: 6),
              ],
              Text(
                voice.status ??
                    (voice.lastHeard.isEmpty
                        ? 'Mic test: say “start” from where you hang.'
                        : 'Heard: “${voice.lastHeard}”'),
                style: const TextStyle(color: Colors.white70, fontSize: 16),
              ),
              if (db != null)
                const Text(
                  'Speaking from your hanging spot should push the bar into green. '
                  'If it stays grey, raise the sensitivity. If it triggers on '
                  'noise, lower it.',
                  style: TextStyle(color: Colors.white38, fontSize: 13),
                ),
              if (voice.usingFallback)
                const Text(
                  'Offline recognition unavailable – using Google speech.',
                  style: TextStyle(color: Colors.amberAccent, fontSize: 13),
                ),
            ],
          ),
        );
      },
    );
  }
}
