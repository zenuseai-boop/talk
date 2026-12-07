import 'package:shared_preferences/shared_preferences.dart';

class Profile {
  String uid; // Firebase (anonymous) uid
  String username; // unique, lowercase, used for search + QR
  String myName;
  String myAvatar; // peach|teal|pink|lime|blue
  String myPhone; // OPTIONAL - only for the SMS backup
  String gatewayPhone; // OPTIONAL
  bool mochiKeyboard;
  bool smsAutoSwitch;

  Profile({
    this.uid = '',
    this.username = '',
    this.myName = '',
    this.myAvatar = 'blue',
    this.myPhone = '',
    this.gatewayPhone = '',
    this.mochiKeyboard = true,
    this.smsAutoSwitch = true,
  });

  bool get isComplete => uid.isNotEmpty && username.isNotEmpty && myName.isNotEmpty;

  /// SMS backup is optional: it only works when both numbers are filled in.
  bool get smsConfigured => myPhone.isNotEmpty && gatewayPhone.isNotEmpty;
}

class ProfileStore {
  static late SharedPreferences _p;
  static Profile profile = Profile();

  static Future<void> init() async {
    _p = await SharedPreferences.getInstance();
    profile = Profile(
      uid: _p.getString('uid') ?? '',
      username: _p.getString('username') ?? '',
      myName: _p.getString('myName') ?? '',
      myAvatar: _p.getString('myAvatar') ?? 'blue',
      myPhone: _p.getString('myPhone') ?? '',
      gatewayPhone: _p.getString('gatewayPhone') ?? '',
      mochiKeyboard: _p.getBool('mochiKeyboard') ?? true,
      smsAutoSwitch: _p.getBool('smsAutoSwitch') ?? true,
    );
  }

  static Future<void> save() async {
    final x = profile;
    await _p.setString('uid', x.uid);
    await _p.setString('username', x.username);
    await _p.setString('myName', x.myName);
    await _p.setString('myAvatar', x.myAvatar);
    await _p.setString('myPhone', x.myPhone);
    await _p.setString('gatewayPhone', x.gatewayPhone);
    await _p.setBool('mochiKeyboard', x.mochiKeyboard);
    await _p.setBool('smsAutoSwitch', x.smsAutoSwitch);
  }

  static SharedPreferences get prefs => _p;
}
