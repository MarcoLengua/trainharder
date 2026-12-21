#!/usr/bin/env bash
# Generates the Android platform scaffolding around the existing lib/ code.
# Existing files (lib/, pubspec.yaml, AndroidManifest.xml) are kept.
set -euo pipefail
cd "$(dirname "$0")"
flutter create --org com.trainharder --project-name trainharder --platforms android .
grep -q RECORD_AUDIO android/app/src/main/AndroidManifest.xml \
  || { echo "AndroidManifest.xml lost the RECORD_AUDIO permission – restore it from git/README"; exit 1; }
# Remove the template's counter-app test (it references a MyApp class we don't have).
grep -q MyApp test/widget_test.dart 2>/dev/null && rm test/widget_test.dart
flutter pub get
echo "Done. Connect the Pixel (USB debugging on) and run: flutter run --release"
