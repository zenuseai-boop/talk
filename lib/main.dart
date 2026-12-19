import 'dart:ui' show PlatformDispatcher;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart' show kReleaseMode;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'mochi_app.dart';
import 'screens/bridge_setup_screen.dart';
import 'services/connectivity_service.dart';
import 'services/presence_service.dart';
import 'services/profile_store.dart';

/// Runs in a background isolate when a push arrives. Acks delivery so the
/// Cloud Function does NOT send the SMS fallback to this reachable phone.
@pragma('vm:entry-point')
Future<void> firebaseBackgroundHandler(RemoteMessage m) async {
  try {
    await Firebase.initializeApp();
    final chatId = m.data['chatId'];
    final msgId = m.data['msgId'];
    if (chatId == null || msgId == null) return;
    await FirebaseFirestore.instance
        .collection('chats')
        .doc(chatId)
        .collection('messages')
        .doc(msgId)
        .update({'deliveredAt': FieldValue.serverTimestamp()});
  } catch (_) {}
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Never let a stray exception leave the UI frozen or show gray error boxes in release.
  FlutterError.onError = (details) {
    FlutterError.presentError(details);
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    debugPrint('Uncaught async error: $error');
    return true;
  };
  if (kReleaseMode) {
    ErrorWidget.builder = (details) => const SizedBox.shrink();
  }
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarDividerColor: Colors.transparent,
    ),
  );

  await ProfileStore.init();
  ConnectivityService.instance.start();

  try {
    await Firebase.initializeApp();
    FirebaseMessaging.onBackgroundMessage(firebaseBackgroundHandler);
    if (ProfileStore.profile.isComplete) {
      PresenceService.instance.start();
    }
  } catch (e) {
    debugPrint('Firebase optional init skipped (add google-services.json when ready): $e');
  }

  runApp(const MochiChatApp());
}

class MochiChatApp extends StatelessWidget {
  const MochiChatApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Mochi Chat',
      debugShowCheckedModeBanner: false,
      themeMode: ThemeMode.system,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.light,
        colorSchemeSeed: const Color(0xFF7B46FA),
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        colorSchemeSeed: const Color(0xFF7B46FA),
      ),
      home: Builder(
        builder: (navCtx) => MochiUnifiedApp(
          initialAppStyle: MochiAppThemeStyle.glass,
          initialColorMode: MochiColorModePref.auto,
          initialSpringFeel: MochiSpringFeel.silky,
          onOpenBridgeSetup: () => Navigator.of(navCtx).push<void>(
            MaterialPageRoute<void>(builder: (_) => const BridgeSetupScreen()),
          ),
        ),
      ),
    );
  }
}
