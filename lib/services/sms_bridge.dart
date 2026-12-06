import 'dart:async';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:url_launcher/url_launcher.dart';

/// Thin wrapper over the native Android SMS code (see overlay/android) and
/// the iOS native SMS composer fallback.
class SmsBridge {
  static const _method = MethodChannel('mochi/sms');
  static const _events = EventChannel('mochi/sms_events');

  static Future<bool> ensurePermissions() async {
    if (!Platform.isAndroid) return false;
    final r = await [Permission.sms, Permission.notification].request();
    return r[Permission.sms]?.isGranted ?? false;
  }

  static Future<bool> hasSmsPermission() async =>
      Platform.isAndroid && await Permission.sms.isGranted;

  /// Android: send silently through SmsManager (multipart-safe, Unicode ok).
  static Future<void> send(String to, String body) async {
    await _method.invokeMethod('send', {'to': to, 'body': body});
  }

  /// Android: messages caught by the BroadcastReceiver while Flutter was not
  /// running. Each map: {id, from, ts, text}.
  static Future<List<Map<String, dynamic>>> drainInbox() async {
    if (!Platform.isAndroid) return [];
    try {
      final r = await _method.invokeMethod<List<dynamic>>('drainInbox') ?? [];
      return r.map((e) => Map<String, dynamic>.from(e as Map)).toList();
    } catch (_) {
      return [];
    }
  }

  /// Android: live stream while the app is running.
  static Stream<Map<String, dynamic>> get incoming {
    if (!Platform.isAndroid) return const Stream.empty();
    return _events.receiveBroadcastStream().map((e) => Map<String, dynamic>.from(e as Map));
  }

  /// iOS cannot send SMS in the background: open the composer prefilled.
  static Future<bool> openComposer(String to, String body) {
    final sep = Platform.isIOS ? '&' : '?';
    final uri = Uri.parse('sms:$to${sep}body=${Uri.encodeComponent(body)}');
    return launchUrl(uri);
  }
}
