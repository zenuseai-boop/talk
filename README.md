# Mochi Chat – username chat (+ optional SMS backup)

Flutter app (Android + iOS). **Internet chat works on its own**: pick a name + unique `@username`,
add friends by searching their username or scanning their QR code (Telegram style), and chat with as many
friends as you like. **SMS is optional**: if you also enter your phone + a gateway number in Settings, messages
keep flowing by SMS when the internet is down (Android) – otherwise offline messages simply wait in the queue.

```
users/{uid}                 public profile + online status (username, name, avatar)
usernames/{username}        -> uid (unique)
users/{uid}/friends/{fid}   friend list (adding is instant + two-way)
private/{uid}               fcm token + optional phone (owner only)
chats/{uidA_uidB}           last message + unread counters
chats/{...}/messages/{id}   messages
```

Optional SMS path:
```
Android (offline) --SMS "#APPMSG#|id|toUid|text"--> Twilio / relay phone
        --webhook--> smsInbound --> Firestore --> FCM/APNs --> friend
friend online --> Firestore --> onNewMessage --push--> Android
        if Android doesn't ack within ~25 s (and has a phone set) --SMS--> Android SmsReceiver
```

## 1. Firebase (once)
1. Create a Firebase project. Enable **Firestore**, **Authentication → Anonymous**, **Storage**, **Cloud Messaging**.
2. Add an **Android app** with package `com.mochi.mochi_bridge` → download `google-services.json` → put it in the **project root**.
3. Add an **iOS app** with bundle id `com.mochi.mochiBridge` (check Xcode) → `GoogleService-Info.plist` in the project root. Upload an **APNs key** in Firebase → Cloud Messaging.
4. Rules need no editing any more (they are based on user ids). Just deploy them.

## 2. Backend
```bash
cd functions && cp .env.example .env     # only needed for the OPTIONAL SMS backup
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

First launch: welcome → create profile (name + `@username`). SMS backup is an optional switch.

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
* Typing uses the phone's own keyboard (Burmese works). Emoji are the app's own **Mochi Emoji** (drawn in code, see `lib/widgets/mochi_emoji.dart`); each one is a single private-use character (U+E000 + index). Only ever APPEND to `MochiEmojis.all`.
* Phone-number allow-list + Twilio signature protect the webhook; plain SMS from Android can still be spoofed by
  anyone who knows the gateway number AND an allowed phone number (carrier-level spoofing) – fine for a private two-person app.
* Google Play restricts SMS permissions; sideload/GitHub APK is fine.
* Call / video buttons, GIF, mic are UI placeholders from the mock-up.
* Nunito is loaded through `google_fonts` (needs internet once, then cached). Bundle the TTFs under `assets/fonts` for fully offline first run.
