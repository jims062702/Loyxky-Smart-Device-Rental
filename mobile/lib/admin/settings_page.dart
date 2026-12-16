import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';

import '../core/audio.dart';
import '../core/owner_auth.dart';
import '../core/pin.dart';
import '../core/pricing.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
import 'account.dart';
import 'admin_actions.dart';
import 'admin_data.dart';
import 'session_sheets.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key, required this.data});
  final AdminData data;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  bool _showPin = false;

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final pin = data.masterPin;
    final hasProtection = data.protectionPassword != null;
    return ListView(
      padding: pagePadding,
      children: [
        const PageHeader('Settings', sub: 'Your account, security and the shop.'),
        const _GroupLabel('Account'),
        GroupCard(indent: 50, children: [
          ActionRow(
            icon: Icons.alternate_email_rounded,
            title: 'Email',
            subtitle: Account.email,
            onTap: () => showAppSheet(context, _ChangeEmail(parent: context)),
          ),
          ActionRow(
            icon: Icons.password_rounded,
            title: 'Password',
            subtitle: 'Change the password you sign in with',
            onTap: () => showAppSheet(context, _ChangePassword(parent: context)),
          ),
          ActionRow(
            icon: Icons.logout_rounded,
            title: 'Sign out',
            chevron: false,
            onTap: () async {
              if (await confirmDialog(context, 'Sign out?', 'You can sign in again with ${Account.email}.', 'Sign out')) {
                await FirebaseAuth.instance.signOut();
              }
            },
          ),
        ]),
        const Padding(
          padding: EdgeInsets.fromLTRB(4, 10, 4, 0),
          child: Text(
            'Handing the shop to a new owner? Change the email and password here, then the master PIN and the '
            'protection password below.',
            style: TextStyle(color: LX.faint, fontSize: 12.5, height: 1.45),
          ),
        ),
        const _GroupLabel('Security'),
        GroupCard(indent: 50, children: [
          ActionRow(
            icon: Icons.dialpad_rounded,
            title: 'Master unlock PIN',
            subtitle: 'Unlocks every rental phone, even offline',
            value: pin == null ? 'Not set' : (_showPin ? pin : '•' * pin.length),
            trailing: pin == null
                ? null
                : SizedBox(
                    width: 36,
                    height: 36,
                    child: IconButton(
                      padding: EdgeInsets.zero,
                      tooltip: _showPin ? 'Hide PIN' : 'Show PIN',
                      onPressed: () async {
                        if (_showPin || await ownerConfirm('Show the master PIN')) setState(() => _showPin = !_showPin);
                      },
                      icon: Icon(_showPin ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 19),
                    ),
                  ),
            onTap: () => showAppSheet(context, _MasterPinSheet(data: data, parent: context)),
          ),
          ActionRow(
            icon: Icons.shield_outlined,
            title: 'Protection password',
            subtitle: 'Needed to uninstall or factory reset a rental phone',
            value: hasProtection ? 'Set' : 'Not set',
            onTap: () => showAppSheet(context, _ProtectionSheet(data: data, parent: context)),
          ),
        ]),
        const _GroupLabel('Shop'),
        GroupCard(indent: 50, children: [
          ActionRow(
            icon: Icons.payments_outlined,
            title: 'Rate',
            subtitle: 'Billed per minute. Tests are free.',
            value: '${formatPeso(ratePerHour)} / hr',
            chevron: false,
          ),
          ActionRow(
            icon: Icons.volume_up_outlined,
            title: 'Alarm sound',
            subtitle: 'Play it on this phone for 5 seconds',
            trailing: const Icon(Icons.play_arrow_rounded, size: 20, color: LX.muted),
            onTap: () => LoyxkyAudio.testAlarm(preferNative: false),
          ),
          const ActionRow(
            icon: Icons.insights_outlined,
            title: 'Analytics',
            subtitle: 'Cash vs. utang and phone usage are on the web admin',
            chevron: false,
          ),
        ]),
      ],
    );
  }
}

class _GroupLabel extends StatelessWidget {
  const _GroupLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) =>
      Padding(padding: const EdgeInsets.fromLTRB(4, 22, 4, 8), child: Eyebrow(text));
}

/// Inline error under a form.
Widget _errorLine(String? e) => e == null
    ? const SizedBox.shrink()
    : Padding(padding: const EdgeInsets.only(top: 12), child: Notice(e, icon: Icons.error_outline_rounded, color: LX.red));

// ---------------------------------------------------------------- account: email

class _ChangeEmail extends StatefulWidget {
  const _ChangeEmail({required this.parent});
  final BuildContext parent;

  @override
  State<_ChangeEmail> createState() => _ChangeEmailState();
}

class _ChangeEmailState extends State<_ChangeEmail> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;
  String? _sentTo;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  bool get _valid =>
      Account.isValidEmail(_email.text) &&
      _email.text.trim().toLowerCase() != Account.email.toLowerCase() &&
      _password.text.isNotEmpty;

  Future<void> _send() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await Account.changeEmail(_password.text, _email.text);
      if (mounted) setState(() => _sentTo = _email.text.trim());
    } catch (e) {
      if (mounted) setState(() => _error = Account.errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_sentTo case final to?) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const SheetHeader('Check the new inbox'),
        Text('We sent a confirmation link to $to. Open it to finish the change.',
            style: const TextStyle(color: LX.soft, fontSize: 14.5, height: 1.5)),
        const SizedBox(height: 10),
        Text(
          'Until then, keep signing in with ${Account.email}. After the change you will be signed out; '
          'sign in again with the new email. Your shop and admin access stay the same.',
          style: const TextStyle(color: LX.muted, fontSize: 13.5, height: 1.5),
        ),
        const SizedBox(height: 10),
        const Notice("No email after a few minutes? Check spam, or try again.", color: LX.faint),
        const SizedBox(height: 18),
        SheetButton(label: 'Done', onPressed: () => Navigator.of(context).pop()),
      ]);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SheetHeader('Change email', sub: Account.email.isEmpty ? null : 'You sign in with ${Account.email}.'),
      TextField(
        controller: _email,
        autofocus: true,
        keyboardType: TextInputType.emailAddress,
        autocorrect: false,
        textInputAction: TextInputAction.next,
        onChanged: (_) => setState(() {}),
        decoration: const InputDecoration(labelText: 'New email'),
      ),
      const SizedBox(height: 10),
      PasswordField(
        controller: _password,
        autofillHints: const [AutofillHints.password],
        onChanged: (_) => setState(() {}),
        onSubmitted: (_) => _valid && !_busy ? _send() : null,
        decoration: const InputDecoration(labelText: 'Current password'),
      ),
      const SizedBox(height: 12),
      const Notice(
        'We email a confirmation link to the new address. The email changes only when that link is opened.',
        icon: Icons.mark_email_unread_outlined,
      ),
      _errorLine(_error),
      const SizedBox(height: 18),
      SheetButton(label: _busy ? 'Sending…' : 'Send confirmation link', onPressed: _valid && !_busy ? _send : null),
    ]);
  }
}

// ---------------------------------------------------------------- account: password

class _ChangePassword extends StatefulWidget {
  const _ChangePassword({required this.parent});
  final BuildContext parent;

  @override
  State<_ChangePassword> createState() => _ChangePasswordState();
}

class _ChangePasswordState extends State<_ChangePassword> {
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _repeat = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _repeat.dispose();
    super.dispose();
  }

  bool get _valid => _current.text.isNotEmpty && _next.text.length >= 6 && _next.text == _repeat.text;

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await Account.changePassword(_current.text, _next.text);
      if (!mounted) return;
      Navigator.of(context).pop();
      if (widget.parent.mounted) {
        toast(widget.parent, 'Password changed. Other devices on this account must sign in again.');
      }
    } catch (e) {
      if (mounted) setState(() => _error = Account.errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final mismatch = _repeat.text.isNotEmpty && _next.text != _repeat.text;
    final short = _next.text.isNotEmpty && _next.text.length < 6;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SheetHeader('Change password', sub: Account.email),
      PasswordField(
        controller: _current,
        autofocus: true,
        textInputAction: TextInputAction.next,
        onChanged: (_) => setState(() {}),
        decoration: const InputDecoration(labelText: 'Current password'),
      ),
      const SizedBox(height: 10),
      PasswordField(
        controller: _next,
        textInputAction: TextInputAction.next,
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(labelText: 'New password', errorText: short ? 'Use at least 6 characters' : null),
      ),
      const SizedBox(height: 10),
      PasswordField(
        controller: _repeat,
        onChanged: (_) => setState(() {}),
        onSubmitted: (_) => _valid && !_busy ? _save() : null,
        decoration: InputDecoration(labelText: 'Repeat new password', errorText: mismatch ? "The passwords don't match" : null),
      ),
      _errorLine(_error),
      const SizedBox(height: 18),
      SheetButton(label: _busy ? 'Saving…' : 'Change password', onPressed: _valid && !_busy ? _save : null),
    ]);
  }
}

// ---------------------------------------------------------------- security: master PIN

class _MasterPinSheet extends StatefulWidget {
  const _MasterPinSheet({required this.data, required this.parent});
  final AdminData data;
  final BuildContext parent;

  @override
  State<_MasterPinSheet> createState() => _MasterPinSheetState();
}

class _MasterPinSheetState extends State<_MasterPinSheet> {
  final _pin = TextEditingController();
  final _pin2 = TextEditingController();

  @override
  void dispose() {
    _pin.dispose();
    _pin2.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final valid = isValidPin(_pin.text) && _pin.text == _pin2.text;
    final mismatch = _pin2.text.isNotEmpty && _pin.text != _pin2.text;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SheetHeader(
        'Master unlock PIN',
        sub: 'Unlocks any rental phone on the phone itself, even offline. Phones get a new PIN the next time they are online.',
      ),
      PasswordField(
        controller: _pin,
        autofocus: true,
        keyboardType: TextInputType.number,
        maxLength: 8,
        onChanged: (_) => setState(() {}),
        decoration: const InputDecoration(labelText: 'New PIN (4–8 digits)', counterText: ''),
      ),
      const SizedBox(height: 10),
      PasswordField(
        controller: _pin2,
        keyboardType: TextInputType.number,
        maxLength: 8,
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(
          labelText: 'Repeat new PIN',
          counterText: '',
          errorText: mismatch ? "The PINs don't match" : null,
        ),
      ),
      const SizedBox(height: 18),
      SheetButton(
        label: 'Save PIN',
        onPressed: !valid
            ? null
            : () async {
                Navigator.of(context).pop();
                await runAction(widget.parent, 'Master PIN updated', () => AdminActions.saveMasterPin(_pin.text));
              },
      ),
    ]);
  }
}

// ---------------------------------------------------------------- security: protection password

/// The password that removes LOYXKY's protection on a rental phone (to uninstall or factory reset).
class _ProtectionSheet extends StatefulWidget {
  const _ProtectionSheet({required this.data, required this.parent});
  final AdminData data;
  final BuildContext parent;

  @override
  State<_ProtectionSheet> createState() => _ProtectionSheetState();
}

class _ProtectionSheetState extends State<_ProtectionSheet> {
  final _new = TextEditingController();
  final _repeat = TextEditingController();
  bool _show = false;

  @override
  void dispose() {
    _new.dispose();
    _repeat.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final current = widget.data.protectionPassword;
    final valid = isValidProtectionPassword(_new.text) && _new.text == _repeat.text;
    final mismatch = _repeat.text.isNotEmpty && _new.text != _repeat.text;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SheetHeader(
        'Protection password',
        sub: "Renters can't uninstall HULAM KO! or factory reset a rental phone. To do either, open HULAM KO! on the "
            'phone → Owner → Remove protection, and enter this password. Owner PINs alone cannot.',
      ),
      Well(
        padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
        child: Row(children: [
          Expanded(
            child: current == null
                ? const Text('Not set: the master PIN works until you set one.', style: TextStyle(color: LX.amber, fontSize: 13))
                : Text(_show ? current : '•' * 10, style: const TextStyle(fontSize: 15, letterSpacing: 1)),
          ),
          if (current != null)
            IconButton(
              tooltip: _show ? 'Hide' : 'Show',
              onPressed: () async {
                if (_show || await ownerConfirm('Show the protection password')) setState(() => _show = !_show);
              },
              icon: Icon(_show ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 19),
            )
          else
            const SizedBox(height: 40),
        ]),
      ),
      const SizedBox(height: 14),
      PasswordField(
        controller: _new,
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(labelText: current == null ? 'New password (6+ characters)' : 'Change to (6+ characters)'),
      ),
      const SizedBox(height: 10),
      PasswordField(
        controller: _repeat,
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(labelText: 'Repeat password', errorText: mismatch ? "The passwords don't match" : null),
      ),
      const SizedBox(height: 18),
      SheetButton(
        label: 'Save password',
        onPressed: !valid
            ? null
            : () async {
                Navigator.of(context).pop();
                await runAction(widget.parent, 'Protection password saved. Phones get it the next time they are online.',
                    () => AdminActions.saveProtectionPassword(_new.text));
              },
      ),
    ]);
  }
}
