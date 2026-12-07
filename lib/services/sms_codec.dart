import '../config.dart';

/// Wire format (kept ASCII-safe, text is last so it may contain '|'):
///   phone -> gateway : #APPMSG#|<id>|<toUid>|<text>
///   gateway -> phone : #APPMSG#|<id>|<fromUid>|<tsMillis>|<text>
/// (user ids, not phone numbers - friends never see each other's phone)
class SmsOut {
  final String id, toUid, text;
  SmsOut(this.id, this.toUid, this.text);
}

class SmsIn {
  final String id, fromUid, text;
  final int ts;
  SmsIn(this.id, this.fromUid, this.ts, this.text);
}

class SmsCodec {
  static String encodeOut(String id, String toUid, String text) =>
      [AppConfig.smsTag, id, toUid, text].join(AppConfig.smsSep);

  static SmsIn? decodeIn(String body) {
    if (!body.startsWith(AppConfig.smsTag + AppConfig.smsSep)) return null;
    final p = body.split(AppConfig.smsSep);
    if (p.length < 5) return null;
    final ts = int.tryParse(p[3]);
    if (ts == null) return null;
    return SmsIn(p[1], p[2], ts, p.sublist(4).join(AppConfig.smsSep));
  }
}
