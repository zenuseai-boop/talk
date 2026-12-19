# Mochi Chat — Release Edition

Flutter app (Android + iOS) featuring **Dual Glass Optical Themes** (*Liquid Glass* & *Soft Fluid* with reactive rim light and Impeller GLSL shader), **Exact Mochi Theme** (Light & Dark), **120Hz Container Shape-Transform Animations**, **Mochi Bubble Reactions**, **Shared Shelf**, **Watch Together Cinema (with Fullscreen & Live Voice)**, **Custom Theme-Adaptive In-App Notifications**, **Squishy Profile Avatar Picker**, and **Hybrid Internet + SMS-to-Internet Bridge** support.

## Quick Start (Local Build)
```bash
chmod +x tool/bootstrap.sh
./tool/bootstrap.sh
flutter run
# Or build Release APK:
flutter build apk --release
```

## GitHub Release (CI Auto-Build)
1. Push this repository to GitHub (`main` branch).
2. *(Optional for live Firebase + SMS Bridge)* Add repo secret `GOOGLE_SERVICES_JSON_B64` (`base64 -w0 google-services.json` on Linux, or `base64 -i google-services.json` on macOS).
   > **Note:** GitHub Actions builds cleanly even without `GOOGLE_SERVICES_JSON_B64`!
3. Every push to `main` builds and uploads `MochiChat-release.apk` in the **Actions** artifacts.
4. To publish directly to **GitHub Releases**, push a version tag:
```bash
git tag v1.0.0
git push origin v1.0.0
```

## Project Structure
* `lib/main.dart` — App entry point (edge-to-edge UI, Firebase + SMS Bridge init, `MochiUnifiedApp`)
* `lib/mochi_app.dart` — Complete v49 Mochi Chat UI, physics springs, custom painters, 6 embedded 3D avatars, Dual Glass + Mochi Themes
* `lib/screens/bridge_setup_screen.dart` — Hybrid Internet + SMS Bridge pairing setup (Settings → Account / Devices)
* `lib/services/` & `lib/models/` — Real Firestore, FCM, Connectivity, Presence & Android SMS Bridge services
* `shaders/liquid_glass.frag` — Flutter Impeller GLSL shader supporting both **Liquid Glass** & **Soft Fluid** optical refraction
* `overlay/android/` — Native Android SMS BroadcastReceiver (`SmsReceiver.kt`, `SmsStore.kt`, `MainActivity.kt`), `AndroidManifest.xml`, and Adaptive + Legacy Mochi App Icons
* `assets/icon/app_icon.png` — 1024×1024 Mochi App Icon generated from `mochi_bridge`'s blue Mochi mascot
* `preview/mochi_app_preview.html` — Interactive browser preview
* `functions/`, `firestore.rules`, `storage.rules`, `firebase.json` — Firebase Cloud Functions & security rules
