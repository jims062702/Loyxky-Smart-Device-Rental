import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../core/login_qr.dart';
import '../core/theme.dart';

/// Full-screen camera. Pops with the first LOYXKY sign-in QR it sees.
class QrScanScreen extends StatefulWidget {
  const QrScanScreen({super.key});

  @override
  State<QrScanScreen> createState() => _QrScanScreenState();
}

class _QrScanScreenState extends State<QrScanScreen> {
  final _controller = MobileScannerController(
    formats: const [BarcodeFormat.qrCode],
    detectionSpeed: DetectionSpeed.noDuplicates,
  );
  bool _done = false;
  String? _hint;

  void _onDetect(BarcodeCapture capture) {
    if (_done) return;
    for (final b in capture.barcodes) {
      final qr = LoginQr.parse(b.rawValue);
      if (qr != null) {
        _done = true;
        Navigator.of(context).pop(qr);
        return;
      }
    }
    setState(() => _hint = "That isn't a HULAM KO! sign-in QR.");
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(backgroundColor: Colors.black, title: const Text('Scan sign-in QR')),
        body: Stack(fit: StackFit.expand, children: [
          MobileScanner(
            controller: _controller,
            onDetect: _onDetect,
            errorBuilder: (context, error) => _ScanError(error),
          ),
          IgnorePointer(
            child: Center(
              child: Container(
                width: 240,
                height: 240,
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.white.withValues(alpha: 0.8), width: 2),
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
          Positioned(
            left: 24,
            right: 24,
            bottom: 40,
            child: Text(
              _hint ?? 'On the admin, open Devices, tap Sign-in QR for this phone, and point the camera at it.',
              textAlign: TextAlign.center,
              style: TextStyle(color: _hint == null ? Colors.white.withValues(alpha: 0.75) : LX.amber, fontSize: 13),
            ),
          ),
        ]),
      );
}

class _ScanError extends StatelessWidget {
  const _ScanError(this.error);

  final MobileScannerException error;

  @override
  Widget build(BuildContext context) => ColoredBox(
        color: Colors.black,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              error.errorCode == MobileScannerErrorCode.permissionDenied
                  ? 'Camera access is off. Allow the camera for HULAM KO! in Settings, or go back and sign in with email and password.'
                  : 'The camera could not start (${error.errorCode.name}). Go back and sign in with email and password.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: LX.muted),
            ),
          ),
        ),
      );
}
