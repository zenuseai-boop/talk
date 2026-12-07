import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../theme.dart';
import 'glass.dart';

class DayChip extends StatelessWidget {
  final DateTime day;
  const DayChip({super.key, required this.day});

  String _label() {
    final now = DateTime.now();
    final d0 = DateTime(now.year, now.month, now.day);
    final d1 = DateTime(day.year, day.month, day.day);
    final diff = d0.difference(d1).inDays;
    if (diff == 0) return 'Today';
    if (diff == 1) return 'Yesterday';
    return DateFormat('EEE, d MMM').format(day);
  }

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Glass(
            radius: 20,
            blur: 0,
            fill: const Color(0x66FFFFFF),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 7),
            child: Text(_label(), style: ts(15, FontWeight.w700, C.violetDeep)),
          ),
        ),
      );
}
