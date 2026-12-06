import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'screens/home_shell.dart';
import 'screens/welcome_screen.dart';
import 'services/profile_store.dart';
import 'theme.dart';

/// Runs in a background isolate when a push arrives. It acks delivery so the
/// server does NOT send the SMS fallback to this (reachable) phone.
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
  await ProfileStore.init();
  try {
    await Firebase.initializeApp();
    FirebaseMessaging.onBackgroundMessage(firebaseBackgroundHandler);
  } catch (e) {
    debugPrint('Firebase init failed (missing google-services config?): $e');
  }
  runApp(const MochiApp());
}

class MochiApp extends StatelessWidget {
  const MochiApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Mochi Chat',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      home: ProfileStore.profile.isComplete ? const HomeShell() : const WelcomeScreen(),
    );
  }
}
