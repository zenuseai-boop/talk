import 'package:shared_preferences/shared_preferences.dart';

class Profile {
  String myName;
  String myPhone;
  String partnerName;
  String partnerPhone;
  String gatewayPhone;
  String partnerAvatar; // peach|teal|pink|lime|blue
  bool mochiKeyboard;
  bool smsAutoSwitch;

  Profile({
    this.myName = '',
    this.myPhone = '',
    this.partnerName = '',
    this.partnerPhone = '',
    this.gatewayPhone = '',
    this.partnerAvatar = 'blue',
    this.mochiKeyboard = true,
    this.smsAutoSwitch = true,
  });

  bool get isComplete =>
      myPhone.isNotEmpty && partnerPhone.isNotEmpty && myName.isNotEmpty;
}

class ProfileStore {
  static late SharedPreferences _p;
  static Profile profile = Profile();

  static Future<void> init() async {
    _p = await SharedPreferences.getInstance();
    profile = Profile(
      myName: _p.getString('myName') ?? '',
      myPhone: _p.getString('myPhone') ?? '',
      partnerName: _p.getString('partnerName') ?? '',
      partnerPhone: _p.getString('partnerPhone') ?? '',
      gatewayPhone: _p.getString('gatewayPhone') ?? '',
      partnerAvatar: _p.getString('partnerAvatar') ?? 'blue',
      mochiKeyboard: _p.getBool('mochiKeyboard') ?? true,
      smsAutoSwitch: _p.getBool('smsAutoSwitch') ?? true,
    );
  }

  static Future<void> save() async {
    final x = profile;
    await _p.setString('myName', x.myName);
    await _p.setString('myPhone', x.myPhone);
    await _p.setString('partnerName', x.partnerName);
    await _p.setString('partnerPhone', x.partnerPhone);
    await _p.setString('gatewayPhone', x.gatewayPhone);
    await _p.setString('partnerAvatar', x.partnerAvatar);
    await _p.setBool('mochiKeyboard', x.mochiKeyboard);
    await _p.setBool('smsAutoSwitch', x.smsAutoSwitch);
  }

  static SharedPreferences get prefs => _p;

  static int lastRead(String chatId) => _p.getInt('lastRead_$chatId') ?? 0;
  static Future<void> setLastRead(String chatId, int ts) async {
    if (ts > lastRead(chatId)) await _p.setInt('lastRead_$chatId', ts);
  }
}
