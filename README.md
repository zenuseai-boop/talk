# Mochi Chat – Hybrid Chat (Internet + SMS-to-Internet Bridge)

Flutter app (Android + iOS) for **two people**. Online = real-time chat (Firestore + FCM/APNs).
Android loses internet → app switches to **SMS mode** automatically and talks to an SMS gateway;
the gateway puts the message into Firestore and pushes it to the iPhone. Reverse direction works too.

```
Android (offline) --SMS "#APPMSG#|id|toPhone|text"--> Twilio / relay phone
        --webhook--> Cloud Function smsInbound --> Firestore --> FCM/APNs --> iOS

iOS (online) --> Firestore --> onNewMessage --push--> Android
        if Android doesn't ack within ~25 s --SMS "#APPMSG#|id|fromPhone|ts|text"--> Android
        Android SmsReceiver (BroadcastReceiver) --> app chat screen (dedupe by message id)

iOS (offline, optional) --> native SMS composer prefilled with the tagged text --> gateway
```

## 1. Firebase (once)
1. Create a Firebase project. Enable **Firestore**, **Authentication → Anonymous**, **Storage**, **Cloud Messaging**.
2. Add an **Android app** with package `com.mochi.mochi_bridge` → download `google-services.json` → put it in the **project root**.
3. Add an **iOS app** with bundle id `com.mochi.mochiBridge` (check Xcode) → `GoogleService-Info.plist` in the project root. Upload an **APNs key** in Firebase → Cloud Messaging.
4. Edit the phone numbers in `firestore.rules` / `storage.rules` (chat id = both E.164 numbers sorted, joined by `_`).

## 2. Backend
```bash
cd functions && cp .env.example .env     # fill ALLOWED_PHONES + Twilio (or relay) values
npm install
cd .. && firebase deploy --only firestore:rules,storage,functions
```
Twilio: buy a number with SMS → Messaging webhook (HTTP POST) = URL of `smsInbound`.
(Relay-phone alternative: any Android "SMS gateway" app that POSTs `{"from","body"}` JSON to `smsInbound`
and exposes an HTTP endpoint for sending → set `RELAY_*` in `.env`.)

## 3. App
```bash
./tool/bootstrap.sh      # flutter create + native overlay + gradle/plist patches
flutter run              # or: flutter build apk --debug
```
`android/` and `ios/` are generated; **`overlay/` is the source of truth** for native Android code
(`SmsReceiver`, `SmsStore`, `MainActivity`, manifest). They are git-ignored on purpose.
If you prefer committing them, delete the `/android/` and `/ios/` lines in `.gitignore`.

First launch: welcome → pair screen (your name/phone, partner phone, **gateway number** = Twilio/relay number).
Grant SMS permission on Android.

## 4. Git / CI (Android)
```bash
git remote add origin <your repo>
git push -u origin main
```
GitHub Actions (`.github/workflows/android.yml`) builds the debug APK. Add repo secret
`GOOGLE_SERVICES_JSON_B64` = `base64 -w0 google-services.json` (macOS: `base64 -i google-services.json`).

## iOS notes
Xcode → Runner → Signing & Capabilities: add **Push Notifications** and **Background Modes → Remote notifications**;
add `GoogleService-Info.plist` to the Runner target. iOS can never read/send SMS in background, so the
fallback opens the SMS composer (`sms:` URL) with `#APPMSG#|id|to|text` prefilled.

## Known limits
* SMS mode is text only. Burmese text works (Unicode SMS = 70 chars/segment, multipart is handled).
* The in-app glass keyboard is English; tap its grid key (or turn it off in Settings) for the system keyboard (Burmese).
* Phone-number allow-list + Twilio signature protect the webhook; plain SMS from Android can still be spoofed by
  anyone who knows the gateway number AND an allowed phone number (carrier-level spoofing) – fine for a private two-person app.
* Google Play restricts SMS permissions; sideload/GitHub APK is fine.
* Call / video buttons, GIF, stickers, mic are UI placeholders from the mock-up.
* Nunito is loaded through `google_fonts` (needs internet once, then cached). Bundle the TTFs under `assets/fonts` for fully offline first run.
