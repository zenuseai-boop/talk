#!/usr/bin/env bash
# Generates android/ + ios/ with `flutter create`, then applies everything this
# app needs (SMS receiver, manifest, Firebase gradle plugin, iOS plist keys).
# Safe to re-run.  Usage:  ./tool/bootstrap.sh
set -euo pipefail
cd "$(dirname "$0")/.."

if [ ! -d android ] || [ ! -d ios ]; then
  flutter create --platforms=android,ios --org com.mochi --project-name mochi_bridge .
fi
rm -f test/widget_test.dart

# 1) native overlay (manifest, MainActivity, SmsReceiver, SmsStore)
cp -R overlay/android/. android/
[ -d overlay/ios ] && cp -R overlay/ios/. ios/

# 2) gradle / plist patches + Firebase config files
python3 tool/patch_platforms.py

flutter pub get
echo "Bootstrap done. Next: flutter run   (or flutter build apk --debug)"
