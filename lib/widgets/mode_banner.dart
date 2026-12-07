import 'dart:io';
import 'package:flutter/material.dart';
import '../services/connectivity_service.dart';
import '../theme.dart';
import 'glass.dart';

/// Shown only while the internet is lost.
class ModeBanner extends StatelessWidget {
  const ModeBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final c = ConnectivityService.instance;
    return ListenableBuilder(
      listenable: c,
      builder: (_, __) {
        if (c.online) return const SizedBox.shrink();
        final sms = c.smsMode;
        final txt = sms
            ? (Platform.isIOS ? 'Offline \u00b7 Send opens the SMS composer' : 'Offline \u00b7 messages are sent by SMS')
            : 'Offline \u00b7 messages will be sent when you are back online';
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Glass(
            radius: 22,
            blur: 0,
            fill: const Color(0xE6FFE9B8),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(sms ? Icons.sms_rounded : Icons.cloud_off_rounded, size: 18, color: const Color(0xFF8A5A00)),
              const SizedBox(width: 8),
              Flexible(child: Text(txt, style: ts(13.5, FontWeight.w800, const Color(0xFF6B4300)))),
            ]),
          ),
        );
      },
    );
  }
}
