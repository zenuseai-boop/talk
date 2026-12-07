import 'package:flutter/material.dart';
import '../theme.dart';
import 'glass.dart';

class GlassField extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final String? hint;
  final IconData? icon;
  final TextInputType? keyboardType;
  const GlassField({super.key, required this.controller, required this.label, this.hint, this.icon, this.keyboardType});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Glass(
        radius: 22,
        blur: 0,
        fill: const Color(0x80FFFFFF),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        child: TextField(
          controller: controller,
          keyboardType: keyboardType,
          style: ts(17, FontWeight.w700, C.ink),
          cursorColor: C.violet,
          decoration: InputDecoration(
            border: InputBorder.none,
            labelText: label,
            hintText: hint,
            labelStyle: ts(14, FontWeight.w700, C.inkSoft),
            hintStyle: ts(15, FontWeight.w600, C.inkSoft.withOpacity(0.6)),
            icon: icon == null ? null : Icon(icon, color: C.violet),
          ),
        ),
      ),
    );
  }
}
