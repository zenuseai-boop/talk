#!/usr/bin/env bash
# Generates android/ + ios/ with `flutter create`, applies native overlay
# (Mochi App Icons, SMS Receiver, MainActivity, AndroidManifest), patches
# Gradle & iOS Info.plist, and fetches pub dependencies. Safe to re-run.
set -euo pipefail
cd "$(dirname "$0")/.."

if [ ! -d android ] || [ ! -d ios ]; then
  flutter create --platforms=android,ios --org com.mochi --project-name mochi_bridge .
fi
rm -f test/widget_test.dart

# 1) Native Android overlay (App Icons, AndroidManifest, MainActivity, SmsReceiver, SmsStore)
cp -R overlay/android/. android/

# 2) Gradle / iOS plist / AppIcon / optional Firebase config patches
python3 tool/patch_platforms.py

flutter pub get
echo "Bootstrap done. Next: flutter run  (or flutter build apk --release)"
