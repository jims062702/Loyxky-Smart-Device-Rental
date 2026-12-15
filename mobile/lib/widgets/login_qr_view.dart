import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../core/login_qr.dart';
import '../core/theme.dart';

/// The sign-in QR for one rental phone, plus its email and (hidden) password.
class LoginQrView extends StatefulWidget {
  const LoginQrView({super.key, required this.login});

  final LoginQr login;

  @override
  State<LoginQrView> createState() => _LoginQrViewState();
}

class _LoginQrViewState extends State<LoginQrView> {
  bool _show = false;

  @override
  Widget build(BuildContext context) {
    final l = widget.login;
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Center(
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8)),
          child: QrImageView(
            data: l.encode(),
            size: 200,
            padding: EdgeInsets.zero,
            backgroundColor: Colors.white,
            errorCorrectionLevel: QrErrorCorrectLevel.M,
            semanticsLabel: 'Sign-in QR',
          ),
        ),
      ),
      const SizedBox(height: 10),
      const Text(
        'On the rental phone, open HULAM KO! and tap "Scan QR to sign in".',
        textAlign: TextAlign.center,
        style: TextStyle(color: LX.muted, fontSize: 12),
      ),
      const SizedBox(height: 12),
      _Field(label: 'Email', value: l.email),
      _Field(
        label: 'Password',
        value: _show ? l.password : '•' * 12,
        trailing: IconButton(
          visualDensity: VisualDensity.compact,
          tooltip: _show ? 'Hide password' : 'Show password',
          icon: Icon(_show ? Icons.visibility_off_rounded : Icons.visibility_rounded, size: 18, color: LX.muted),
          onPressed: () => setState(() => _show = !_show),
        ),
      ),
      Align(
        alignment: Alignment.centerRight,
        child: TextButton.icon(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: '${l.email}\n${l.password}'));
            if (context.mounted) {
              ScaffoldMessenger.maybeOf(context)?.showSnackBar(const SnackBar(content: Text('Email and password copied')));
            }
          },
          icon: const Icon(Icons.copy_rounded, size: 16),
          label: const Text('Copy'),
        ),
      ),
    ]);
  }
}

class _Field extends StatelessWidget {
  const _Field({required this.label, required this.value, this.trailing});

  final String label;
  final String value;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 40,
        child: Row(children: [
          SizedBox(width: 72, child: Text(label, style: const TextStyle(color: LX.faint, fontSize: 12))),
          Expanded(
            child: Text(value, overflow: TextOverflow.ellipsis, style: const TextStyle(fontFamily: 'monospace', fontSize: 13)),
          ),
          ?trailing,
        ]),
      );
}
