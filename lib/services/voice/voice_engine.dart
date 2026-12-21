import 'package:flutter/foundation.dart';

import '../../models/settings.dart';

enum VoiceCommand { start, stop }

/// One way of turning microphone audio into start/stop commands.
abstract class VoiceEngine extends ChangeNotifier {
  VoiceEngine(this.onCommand);

  /// Raw detections. Echo guard and de-duplication happen in VoiceCommandService.
  final void Function(VoiceCommand command) onCommand;

  bool listening = false;
  bool permissionDenied = false;

  /// The engine cannot work on this device (e.g. model download failed).
  bool failed = false;

  /// Last recognized words, for the on-screen "what did it hear" hint.
  String lastHeard = '';

  /// Status worth showing instead of "Listening…", e.g. a model download.
  String? status;

  /// Microphone level after gain in dBFS, if the engine reports it.
  double? levelDb;

  Future<void> start({required AppLanguage language, required double gain});
  Future<void> stop();
  void setGain(double gain) {}
}
