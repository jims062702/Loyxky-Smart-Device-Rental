import 'dart:math';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';

import '../core/login_qr.dart';
import '../core/models.dart';
import '../core/owner_auth.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
import '../widgets/login_qr_view.dart';
import 'admin_actions.dart';
import 'admin_data.dart';
import 'session_sheets.dart';

class DevicesPage extends StatelessWidget {
  const DevicesPage({super.key, required this.data});
  final AdminData data;

  @override
  Widget build(BuildContext context) {
    final n = data.devices.length;
    final full = data.devices.where((d) => d.deviceOwner).length;
    return ListView(
      padding: pagePadding,
      children: [
        PageHeader(
          'Devices',
          sub: n == 0 ? 'No rental phones yet' : '$n ${n == 1 ? 'phone' : 'phones'} · $full with the full lock',
          trailing: HeaderButton(label: 'Add phone', icon: Icons.add_rounded, onTap: () => showAddPhone(context, data)),
        ),
        if (!data.loading && n == 0)
          const Panel(
            padding: EdgeInsets.symmetric(horizontal: 20, vertical: 28),
            child: Column(children: [
              Text('No rental phones yet', style: TextStyle(fontWeight: FontWeight.w600)),
              SizedBox(height: 4),
              Text('Tap "Add phone" to create its account and sign-in QR.',
                  textAlign: TextAlign.center, style: TextStyle(color: LX.muted, fontSize: 13)),
            ]),
          ),
        for (final d in data.devices) _DeviceTile(key: ValueKey(d.id), d: d),
      ],
    );
  }
}

// ---------------------------------------------------------------- add a phone

Future<void> showAddPhone(BuildContext context, AdminData data) => showAppSheet(context, _AddPhone(data: data));

class _AddPhone extends StatefulWidget {
  const _AddPhone({required this.data});
  final AdminData data;

  @override
  State<_AddPhone> createState() => _AddPhoneState();
}

class _AddPhoneState extends State<_AddPhone> {
  final _model = TextEditingController();
  final _label = TextEditingController();
  final _email = TextEditingController();
  late final _password = TextEditingController(text: _genPassword());
  bool _busy = false;
  String? _error;
  ({String label, LoginQr login})? _created;

  static String _genPassword() {
    const chars = 'abcdefghjkmnpqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final r = Random.secure();
    return List.generate(12, (_) => chars[r.nextInt(chars.length)]).join();
  }

  @override
  void dispose() {
    _model.dispose();
    _label.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_created case final c?) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SheetHeader('${c.label} is ready', sub: 'Scan this on the new phone to sign it in.'),
        LoginQrView(login: c.login),
        const SizedBox(height: 16),
        SheetButton(label: 'Done', onPressed: () => Navigator.of(context).pop()),
      ]);
    }
    final no = (widget.data.devices.length + 1).toString().padLeft(2, '0');
    final label = _label.text.trim().isNotEmpty
        ? _label.text.trim()
        : 'Unit $no${_model.text.trim().isNotEmpty ? ' - ${_model.text.trim()}' : ''}';
    final email = _email.text.trim().isNotEmpty ? _email.text.trim() : 'unit$no@loyxky.app';
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SheetHeader('Add a rental phone', sub: 'Creates its account and a sign-in QR.'),
      TextField(
        controller: _model,
        onChanged: (_) => setState(() {}),
        decoration: const InputDecoration(
          labelText: 'Model',
          hintText: 'e.g. Redmi Note 13',
          floatingLabelBehavior: FloatingLabelBehavior.always,
        ),
      ),
      const SizedBox(height: 10),
      TextField(
        controller: _label,
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(labelText: 'Label', hintText: label, floatingLabelBehavior: FloatingLabelBehavior.always),
      ),
      const SizedBox(height: 10),
      TextField(
        controller: _email,
        keyboardType: TextInputType.emailAddress,
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(
          labelText: 'Phone account email',
          hintText: email,
          floatingLabelBehavior: FloatingLabelBehavior.always,
        ),
      ),
      const SizedBox(height: 10),
      TextField(
        controller: _password,
        decoration: const InputDecoration(labelText: 'Phone account password'),
        style: const TextStyle(fontFeatures: LX.tabular),
      ),
      const SizedBox(height: 8),
      const Text('Blank fields use the grey suggestion. Keep the password: the QR carries it.',
          style: TextStyle(color: LX.faint, fontSize: 12)),
      if (_error != null) ...[
        const SizedBox(height: 10),
        Notice(_error!, icon: Icons.error_outline_rounded, color: LX.red),
      ],
      const SizedBox(height: 16),
      SheetButton(
        label: _busy ? 'Creating…' : 'Create and show QR',
        onPressed: _busy
            ? null
            : () async {
                setState(() {
                  _busy = true;
                  _error = null;
                });
                try {
                  final login = await AdminActions.provisionDevice(
                      label: label, email: email, password: _password.text, model: _model.text);
                  if (mounted) setState(() => _created = (label: label, login: login));
                } catch (e) {
                  if (mounted) setState(() => _error = 'Could not add the phone: $e');
                } finally {
                  if (mounted) setState(() => _busy = false);
                }
              },
      ),
    ]);
  }
}

// ---------------------------------------------------------------- one phone

/// One rental phone + its owner PINs (one or more; any of them unlocks it).
class _DeviceTile extends StatefulWidget {
  const _DeviceTile({super.key, required this.d});
  final DeviceDoc d;

  @override
  State<_DeviceTile> createState() => _DeviceTileState();
}

class _DeviceTileState extends State<_DeviceTile> {
  Map<String, String>? _plain;

  Future<void> _toggleReveal() async {
    if (_plain != null) return setState(() => _plain = null);
    if (!await ownerConfirm('Show the owner PINs of ${widget.d.label}')) return;
    try {
      final p = await AdminActions.fetchDevicePins(widget.d.id);
      if (mounted) setState(() => _plain = p);
    } catch (e) {
      if (mounted) toast(context, 'Could not load PINs: $e', error: true);
    }
  }

  Future<void> _remove(String id, UnlockPin p) async {
    final d = widget.d;
    final last = d.unlockPins.length == 1;
    final ok = await confirmDialog(
      context,
      'Remove "${p.label}"?',
      'This PIN will no longer unlock ${d.label}. The phone drops it the next time it is online.'
          '${last ? ' This is the last PIN: only the master PIN will unlock this unit.' : ''}',
      'Remove PIN',
    );
    if (ok && mounted) await runAction(context, 'Removed PIN "${p.label}"', () => AdminActions.removeUnlockPin(d, id));
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.d;
    final pins = d.unlockPins.entries.toList()
      ..sort((a, b) => (a.value.createdAt ?? DateTime(9999)).compareTo(b.value.createdAt ?? DateTime(9999)));
    final full = pins.length >= maxUnlockPins;
    final canAdd = d.status == 'AVAILABLE' && !d.unlockRequested && !full;
    final (String lockText, IconData lockIcon, Color lockColor) = d.platform == null
        ? ('Never signed in', Icons.hourglass_empty_rounded, LX.faint)
        : d.deviceOwner
            ? ('Full lock (Device Owner)', Icons.verified_user_outlined, LX.emerald)
            : ('Basic lock: not set up as Device Owner', Icons.shield_outlined, LX.amber);
    return Panel(
      margin: const EdgeInsets.only(bottom: 12),
      padding: EdgeInsets.zero,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(d.label,
                      style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15.5, letterSpacing: -0.2),
                      overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 2),
                  Text(d.email, style: const TextStyle(color: LX.faint, fontSize: 12.5), overflow: TextOverflow.ellipsis),
                ]),
              ),
              const SizedBox(width: 10),
              StatusChip(d.status),
            ]),
            const SizedBox(height: 12),
            Notice(lockText, icon: lockIcon, color: lockColor),
          ]),
        ),
        const Divider(height: 1),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
          child: Row(children: [
            const Eyebrow('Owner PINs'),
            const SizedBox(width: 8),
            Text('${pins.length}/$maxUnlockPins', style: const TextStyle(color: LX.faint, fontSize: 12, fontFeatures: LX.tabular)),
            const Spacer(),
            if (pins.isNotEmpty)
              TextButton.icon(
                style: TextButton.styleFrom(minimumSize: const Size(0, 34), foregroundColor: LX.muted),
                onPressed: _toggleReveal,
                icon: Icon(_plain == null ? Icons.visibility_outlined : Icons.visibility_off_outlined, size: 17),
                label: Text(_plain == null ? 'Show' : 'Hide'),
              ),
          ]),
        ),
        if (pins.isEmpty)
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 4, 16, 10),
            child: Notice('None yet: only the master PIN can unlock this phone.', color: LX.amber),
          )
        else
          for (final e in pins)
            Padding(
              padding: const EdgeInsets.only(left: 16, right: 4),
              child: Row(children: [
                Expanded(child: Text(e.value.label, overflow: TextOverflow.ellipsis)),
                Text(
                  _plain == null ? '••••' : (_plain![e.key]?.isNotEmpty == true ? _plain![e.key]! : '—'),
                  style: const TextStyle(letterSpacing: 3, fontWeight: FontWeight.w500, fontFeatures: LX.tabular),
                ),
                IconButton(
                  onPressed: () => _remove(e.key, e.value),
                  icon: const Icon(Icons.delete_outline_rounded, size: 18, color: LX.faint),
                  tooltip: 'Remove ${e.value.label}',
                ),
              ]),
            ),
        if (d.unlockRequested)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
            child: Notice('Adding "${d.unlockLabel ?? 'Owner'}": open HULAM KO! on this phone and type the PIN there.',
                icon: Icons.touch_app_outlined, color: LX.sky),
          ),
        const SizedBox(height: 6),
        const Divider(height: 1),
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 6, 12, 6),
          child: Row(children: [
            TextButton.icon(
              onPressed: () => _showLoginQr(context, d),
              icon: const Icon(Icons.qr_code_2_rounded, size: 18),
              label: const Text('Sign-in QR'),
            ),
            const Spacer(),
            if (d.unlockRequested)
              TextButton(
                onPressed: () => runAction(context, 'Request cancelled', () => AdminActions.cancelUnlockSetup(d)),
                child: const Text('Cancel request'),
              )
            else
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 38), padding: const EdgeInsets.fromLTRB(10, 0, 14, 0)),
                onPressed: canAdd ? () => _showSetupPicker(context, d) : null,
                icon: const Icon(Icons.add_rounded, size: 17),
                label: const Text('Add PIN'),
              ),
          ]),
        ),
        if (d.status != 'AVAILABLE')
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Text('PINs can be added only while the phone is not rented.',
                textAlign: TextAlign.end, style: TextStyle(color: LX.faint, fontSize: 11.5)),
          ),
      ]),
    );
  }
}

/// The phone's sign-in QR. Gated like the PIN reveal: it carries the phone's password.
Future<void> _showLoginQr(BuildContext context, DeviceDoc d) async {
  if (!await ownerConfirm('Show the sign-in QR of ${d.label}')) return;
  if (!context.mounted) return;
  await showAppSheet<void>(context, _LoginQrSheet(d: d));
}

class _LoginQrSheet extends StatefulWidget {
  const _LoginQrSheet({required this.d});
  final DeviceDoc d;

  @override
  State<_LoginQrSheet> createState() => _LoginQrSheetState();
}

class _LoginQrSheetState extends State<_LoginQrSheet> {
  late final Future<LoginQr?> _load = AdminActions.fetchDeviceLogin(widget.d.id);
  final _password = TextEditingController();
  LoginQr? _saved;
  bool _replace = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final login = await AdminActions.saveDeviceLogin(widget.d, _password.text);
      if (mounted) {
        setState(() {
          _saved = login;
          _replace = false;
        });
      }
    } on FirebaseAuthException catch (e) {
      if (mounted) {
        setState(() => _error = e.code == 'invalid-credential' || e.code == 'wrong-password'
            ? 'That password is wrong for ${widget.d.email}.'
            : e.message ?? e.code);
      }
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<LoginQr?>(
        future: _load,
        builder: (context, snap) {
          final login = _saved ?? snap.data;
          final header = SheetHeader('Sign-in QR', sub: widget.d.label);
          if (login != null && !_replace) {
            return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              header,
              LoginQrView(login: login),
              const SizedBox(height: 4),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  style: TextButton.styleFrom(foregroundColor: LX.muted),
                  onPressed: () => setState(() {
                    _replace = true;
                    _password.clear();
                    _error = null;
                  }),
                  child: const Text('Password changed?'),
                ),
              ),
            ]);
          }
          if (snap.connectionState != ConnectionState.done) {
            return Column(children: [header, const SizedBox(height: 120, child: Center(child: CircularProgressIndicator()))]);
          }
          if (snap.hasError) {
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              header,
              Notice('Could not load: ${snap.error}', icon: Icons.error_outline_rounded, color: LX.red),
            ]);
          }
          return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            header,
            Text(
              login != null
                  ? 'If the password for ${widget.d.email} was reset, enter the new one to make a fresh QR.'
                  : 'This phone was added before sign-in QRs. Enter the password for ${widget.d.email} once to make its QR.',
              style: const TextStyle(color: LX.muted, fontSize: 13.5),
            ),
            const SizedBox(height: 14),
            PasswordField(
              controller: _password,
              decoration: const InputDecoration(labelText: 'Phone account password'),
              onSubmitted: (_) => _busy ? null : _save(),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Notice(_error!, icon: Icons.error_outline_rounded, color: LX.red),
            ],
            const SizedBox(height: 16),
            SheetButton(label: _busy ? 'Checking…' : 'Save and show QR', onPressed: _busy ? null : _save),
          ]);
        },
      );
}

/// Name the new PIN, then pick PIN (Fingerprint is shown but disabled, with the reason).
Future<void> _showSetupPicker(BuildContext context, DeviceDoc d) => showAppSheet<void>(context, _SetupPicker(d: d, parent: context));

class _SetupPicker extends StatefulWidget {
  const _SetupPicker({required this.d, required this.parent});
  final DeviceDoc d;
  final BuildContext parent;

  @override
  State<_SetupPicker> createState() => _SetupPickerState();
}

class _SetupPickerState extends State<_SetupPicker> {
  late final _label = TextEditingController(
    text: widget.d.unlockPins.isEmpty ? 'Owner' : 'Staff ${widget.d.unlockPins.length}',
  );

  @override
  void dispose() {
    _label.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.d;
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SheetHeader(
        'Add owner PIN · ${d.label}',
        sub: 'Give each person their own PIN (you, each staff member). Any of them unlocks the phone when it is '
            'locked or out of time, and is needed to sign it out.',
      ),
      TextField(
        controller: _label,
        maxLength: 24,
        onChanged: (_) => setState(() {}),
        decoration: const InputDecoration(labelText: 'Name for this PIN', hintText: 'Staff - Ana', counterText: ''),
      ),
      const SizedBox(height: 14),
      GroupCard(indent: 50, children: [
        ActionRow(
          icon: Icons.pin_outlined,
          title: 'PIN',
          subtitle: '4–8 digits, typed by you on the rental phone. Works offline.',
          enabled: _label.text.trim().isNotEmpty,
          onTap: () async {
                  Navigator.of(context).pop();
                  await runAction(widget.parent, 'Sent to ${d.label}: type the PIN on the phone',
                      () => AdminActions.requestUnlockSetup(d, _label.text));
                },
        ),
        const ActionRow(
          icon: Icons.fingerprint_rounded,
          title: 'Fingerprint',
          subtitle: 'Not available on rental phones: Android keeps fingerprints only while a screen lock is set, '
              'and that would lock the renter out.',
          enabled: false,
        ),
      ]),
      const SizedBox(height: 12),
      const Text('The master PIN (Settings) still unlocks every phone as a backup.',
          style: TextStyle(color: LX.faint, fontSize: 12)),
    ]);
  }
}
