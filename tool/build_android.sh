#!/usr/bin/env bash
# Local build: requires Flutter (stable, >= 3.27), Android SDK, JDK 17.
set -euo pipefail
cd "$(dirname "$0")/.."
flutter --version
flutter pub get
flutter analyze --no-fatal-infos --no-fatal-warnings
flutter test --reporter expanded | tee test-report.txt
flutter build apk --release
flutter build appbundle --release
echo
echo "APK: build/app/outputs/flutter-apk/app-release.apk"
echo "AAB: build/app/outputs/bundle/release/app-release.aab"
echo "Install on a USB-connected phone: adb install -r build/app/outputs/flutter-apk/app-release.apk"
