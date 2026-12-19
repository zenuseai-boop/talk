import '../config.dart';

/// Wire format (kept ASCII-safe, text is last so it may contain '|'):
///   phone -> gateway : #APPMSG#|<id>|<toPhone>|<text>
///   gateway -> phone : #APPMSG#|<id>|<fromPhone>|<tsMillis>|<text>
class SmsOut {
  final String id, toPhone, text;
  SmsOut(this.id, this.toPhone, this.text);
}

class SmsIn {
  final String id, fromPhone, text;
  final int ts;
  SmsIn(this.id, this.fromPhone, this.ts, this.text);
}

class SmsCodec {
  static String encodeOut(String id, String toPhone, String text) =>
      [AppConfig.smsTag, id, toPhone, text].join(AppConfig.smsSep);

  static SmsIn? decodeIn(String body) {
    if (!body.startsWith(AppConfig.smsTag + AppConfig.smsSep)) return null;
    final p = body.split(AppConfig.smsSep);
    if (p.length < 5) return null;
    final ts = int.tryParse(p[3]);
    if (ts == null) return null;
    return SmsIn(p[1], p[2], ts, p.sublist(4).join(AppConfig.smsSep));
  }
}
