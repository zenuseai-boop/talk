import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class C {
  static const ink = Color(0xFF1B0E4A); // dark navy-violet text
  static const inkSoft = Color(0xFF5B4A99); // muted violet text
  static const violet = Color(0xFF7B4DFF);
  static const violetDeep = Color(0xFF5A2BD8);
  static const periwinkle = Color(0xFF6D8BF5);
  static const online = Color(0xFF2ED573);
  static const glassFill = Color(0x8CFFFFFF); // ~55% white
  static const glassFillSoft = Color(0x5CFFFFFF);
  static const glassBorder = Color(0xB3FFFFFF);
  static const sentGradient = LinearGradient(
    colors: [Color(0xFF8E5CF7), Color(0xFF6A86F2)],
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
  );
}

TextStyle ts(double size, FontWeight w, Color c, {double? h, double? ls}) =>
    GoogleFonts.nunito(fontSize: size, fontWeight: w, color: c, height: h, letterSpacing: ls);

ThemeData buildTheme() {
  final base = ThemeData(useMaterial3: true, colorSchemeSeed: C.violet);
  return base.copyWith(
    textTheme: GoogleFonts.nunitoTextTheme(base.textTheme),
    scaffoldBackgroundColor: Colors.transparent,
  );
}
