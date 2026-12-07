import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import '../services/account_service.dart';
import '../theme.dart';
import '../widgets/glass.dart';

/// Scans a friend's QR. Pops with the username (String) or null.
class QrScanScreen extends StatefulWidget {
  const QrScanScreen({super.key});
  @override
  State<QrScanScreen> createState() => _QrScanScreenState();
}

class _QrScanScreenState extends State<QrScanScreen> {
  final _c = MobileScannerController(
    detectionSpeed: DetectionSpeed.noDuplicates,
    facing: CameraFacing.back,
    formats: const [BarcodeFormat.qrCode],
  );
  bool _done = false;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture cap) {
    if (_done) return;
    for (final b in cap.barcodes) {
      final raw = b.rawValue;
      if (raw == null) continue;
      final u = AccountService.parseQr(raw);
      if (u != null) {
        _done = true;
        Navigator.of(context).pop(u);
        return;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(children: [
        Positioned.fill(
          child: MobileScanner(
            controller: _c,
            onDetect: _onDetect,
            errorBuilder: (_, e, __) => Center(
              child: Padding(
                padding: const EdgeInsets.all(30),
                child: Text('Camera is not available.\nAllow camera access in your phone settings.',
                    textAlign: TextAlign.center, style: ts(16, FontWeight.w700, Colors.white)),
              ),
            ),
          ),
        ),
        Center(
          child: IgnorePointer(
            child: Container(
              width: 260,
              height: 260,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(40),
                border: Border.all(color: Colors.white, width: 4),
              ),
            ),
          ),
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(children: [
              GlassIconButton(icon: Icons.close_rounded, onTap: () => Navigator.of(context).pop()),
              const SizedBox(width: 14),
              Text('Scan friend\u2019s QR', style: ts(20, FontWeight.w900, Colors.white)),
              const Spacer(),
              GlassIconButton(icon: Icons.flashlight_on_rounded, onTap: () => _c.toggleTorch()),
            ]),
          ),
        ),
      ]),
    );
  }
}
