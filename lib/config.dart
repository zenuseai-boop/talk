/// Central place for constants. Everything user-specific (phones, gateway)
/// is entered in the Setup screen and stored in SharedPreferences.
class AppConfig {
  /// Tag that starts every SMS that belongs to the app.
  static const String smsTag = '#APPMSG#';
  static const String smsSep = '|';

  /// Heartbeat while the app is in foreground + has internet.
  static const Duration heartbeat = Duration(seconds: 40);

  /// Partner is shown "Online" if last heartbeat is newer than this.
  static const Duration onlineWindow = Duration(seconds: 100);

  /// Connectivity real-check interval + failures needed before SMS mode.
  static const Duration netProbeEvery = Duration(seconds: 8);
  static const int netFailuresToSwitch = 2;

  /// Local cache cap per chat (SMS-only messages).
  static const int localCap = 500;
}

/// Texts copied from the mock-ups. Edit here if you want different wording.
class Strings {
  static const welcomeTitle = 'Love Compatibility';
  static const welcomeBadge = 'MBTI Version';
  static const welcomeHead1 = 'Test Your';
  static const welcomeHead2 = 'Love Style';
  static const welcomeBody =
      'This test will help you uncover your love style,\nso you\u2019ll never be the same as your MBTI again~';
  static const pill1 = 'Your Love Style';
  static const pill2 = 'Your Soulmate Type';
  static const pill3 = 'Perfect Match';
  static const startBtn = 'Start Chat Test';
  static const welcomeFoot = 'Discover Your Love Personality with Myers\u2013Briggs';
}
