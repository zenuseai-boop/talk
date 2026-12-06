import 'dart:io';
import 'package:flutter/material.dart';
import '../services/connectivity_service.dart';
import '../theme.dart';
import 'glass.dart';

/// Shown only while the app is in SMS mode (internet lost).
class ModeBanner extends StatelessWidget {
  const ModeBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final c = ConnectivityService.instance;
    return ListenableBuilder(
      listenable: c,
      builder: (_, __) {
        if (!c.smsMode) return const SizedBox.shrink();
        final txt = Platform.isIOS
            ? 'Offline \u00b7 Send opens the SMS composer'
            : 'Offline \u00b7 messages are sent by SMS';
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Glass(
            radius: 22,
            fill: const Color(0xB3FFE9B8),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.sms_rounded, size: 18, color: Color(0xFF8A5A00)),
              const SizedBox(width: 8),
              Flexible(child: Text(txt, style: ts(13.5, FontWeight.w800, const Color(0xFF6B4300)))),
            ]),
          ),
        );
      },
    );
  }
}
