import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import 'controllers/hang_controller.dart';
import 'screens/home_screen.dart';
import 'services/announcer.dart';
import 'services/storage.dart';
import 'services/voice/voice_commands.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  // Keep the screen on while the app is open.
  WakelockPlus.enable();

  final storage = await Storage.open();
  final announcer = Announcer();
  await announcer.init();

  final hang = HangController(storage: storage, announcer: announcer);
  await announcer.apply(hang.settings);

  final voice = VoiceCommandService(
    isEchoGuarded: () => announcer.isEchoGuarded,
    onCommand: (cmd) =>
        cmd == VoiceCommand.start ? hang.start() : hang.stop(),
  );

  runApp(TrainHarderApp(hang: hang, voice: voice));
}

class TrainHarderApp extends StatelessWidget {
  const TrainHarderApp({super.key, required this.hang, required this.voice});

  final HangController hang;
  final VoiceCommandService voice;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'TrainHarder',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        colorSchemeSeed: Colors.orange,
        useMaterial3: true,
      ),
      home: HomeScreen(hang: hang, voice: voice),
    );
  }
}
