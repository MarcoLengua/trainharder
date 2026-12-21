# TrainHarder

A dead hang timer for Android (tested target: Google Pixel 8 Pro) that you control by voice.

- Say **“start”** to start and **“stop”** to stop. German “stopp” and “los” also work. The big button works too.
- **Training hints:** the app can announce the time every N seconds (5/10/15/20/30/60). You can also add hints at a specific second with your own message, e.g. 20 s “Shoulders active”.
- **Final countdown:** with a 60 s target and a 10 s countdown, it counts *10, 9, … 1* aloud from second 50. At 60 it says “Time!” and either stops or keeps counting overtime (your choice).
- **Optional get-ready countdown** (3‑2‑1‑Go) gives you time to grab the bar after saying start.
- Huge numbers on screen, and the background color changes by phase (blue = hanging, red = countdown, green = target reached). The screen stays on while the app is open, and the phone vibrates on every countdown tick.
- Spoken output in English or German. It keeps your last time, your best time and today's count.

## Build & install

Requirements: the Flutter SDK (stable) and the Android SDK (Android Studio or the command-line tools).

```bash
./setup.sh                 # generates android/ scaffolding, keeps lib/ and the manifest
flutter test               # unit tests
flutter run --release      # with the Pixel connected via USB (developer options → USB debugging)
```

On first launch, allow microphone access.

## Notes for the Pixel

- **Volume:** announcements play on the *media* volume channel, so turn the media volume up.
- **Voice recognition (default: Offline):** an offline keyword spotter (Vosk) listens continuously on the raw microphone. It only has to choose between "start", "stop" and a few distractor words, which makes it reliable from several metres away. On first launch it downloads a voice model once (about 41 MB for English, 46 MB for German), so you need internet that first time.
- **Mic sensitivity** (Settings → Voice & audio): sets the microphone gain, from 1× to 10×. Use the live level meter in Settings, which mutes commands while it's open. Speak from where you hang: the bar should turn green. Raise the sensitivity if it doesn't. Lower it if noise triggers commands.
- **Google fallback:** you can choose the Android/Google recognizer in Settings instead. The app also switches to it automatically if the offline model can't be loaded. It needs you to be closer, briefly stops listening between phrases, and may play a "ding" on each restart.
- **Echo guard:** the app ignores “start”/“stop” while its own voice is saying one of those words, so the speaker can't trigger itself.

## Code layout

| File | Purpose |
|---|---|
| `lib/controllers/hang_controller.dart` | Timer state machine: lead-in, hints, countdown, result, history |
| `lib/services/voice/` | Voice command engines (offline Vosk + Google fallback), echo guard, de-duplication |
| `android/app/src/main/kotlin/.../KeywordSpotter.kt` | Native offline keyword spotting: mic + gain + Vosk grammar, model download |
| `lib/services/announcer.dart` | Text-to-speech (flush mode so countdown numbers are on time) |
| `lib/services/phrases.dart` | All spoken text (EN/DE) + command words |
| `lib/models/settings.dart` | Settings, hint schedule, history record |
| `lib/screens/` | Home (big display) and settings UI |
