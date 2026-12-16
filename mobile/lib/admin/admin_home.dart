import 'dart:math';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';

import '../core/audio.dart';
import '../core/login_qr.dart';
import '../core/models.dart';
import '../core/owner_auth.dart';
import '../core/pin.dart';
import '../core/pricing.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
import '../widgets/login_qr_view.dart';
import '../widgets/splash.dart';
import 'admin_actions.dart';
import 'admin_data.dart';
import 'dashboard_page.dart';
import 'session_sheets.dart';

/// Owner / Admin mode of the Flutter app (same Firestore contract as the Vercel web admin).
class AdminHome extends StatefulWidget {
  const AdminHome({super.key});

  @override
  State<AdminHome> createState() => _AdminHomeState();
}

class _AdminHomeState extends State<AdminHome> {
  final _data = AdminData()..start();
  int _tab = 0;

  @override
  void dispose() {
    _data.dispose();
    super.dispose();
  }

  static const _titles = ['Dashboard', 'Renters', 'Devices', 'Settings'];

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _data,
      builder: (context, _) => Backdrop(
        tone: Tone.calm,
        child: Scaffold(
          backgroundColor: Colors.transparent,
          appBar: AppBar(
            titleSpacing: 16,
            toolbarHeight: 64,
            title: Row(children: [
              const AppLogo(size: 36),
              const SizedBox(width: 10),
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Wordmark(size: 16),
                const SizedBox(height: 3),
                Text(_titles[_tab], style: const TextStyle(color: LX.faint, fontSize: 12.5, fontWeight: FontWeight.w500)),
              ]),
            ]),
          ),
          body: IndexedStack(index: _tab, children: [
            DashboardPage(data: _data),
            _RentersPage(data: _data),
            _DevicesPage(data: _data),
            _SettingsPage(data: _data),
          ]),
          bottomNavigationBar: DecoratedBox(
            decoration: BoxDecoration(border: Border(top: BorderSide(color: LX.line))),
            child: NavigationBar(
              selectedIndex: _tab,
              onDestinationSelected: (i) => setState(() => _tab = i),
              destinations: const [
                NavigationDestination(icon: Icon(Icons.space_dashboard_outlined), selectedIcon: Icon(Icons.space_dashboard_rounded), label: 'Dashboard'),
                NavigationDestination(icon: Icon(Icons.people_alt_outlined), selectedIcon: Icon(Icons.people_alt_rounded), label: 'Renters'),
                NavigationDestination(icon: Icon(Icons.smartphone_outlined), selectedIcon: Icon(Icons.smartphone_rounded), label: 'Devices'),
                NavigationDestination(icon: Icon(Icons.settings_outlined), selectedIcon: Icon(Icons.settings_rounded), label: 'Settings'),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- Renters

class _Avatar extends StatelessWidget {
  const _Avatar(this.name);
  final String name;

  @override
  Widget build(BuildContext context) {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    final initials = parts.isEmpty ? '?' : parts.take(2).map((p) => p[0].toUpperCase()).join();
    return Container(
      width: 40,
      height: 40,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [LX.brand.withValues(alpha: 0.30), LX.accent.withValues(alpha: 0.22)],
        ),
        border: Border.all(color: LX.lineStrong),
      ),
      child: Text(initials, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
    );
  }
}

class _RentersPage extends StatelessWidget {
  const _RentersPage({required this.data});
  final AdminData data;

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.transparent,
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () => _addRenter(context),
          icon: const Icon(Icons.person_add_rounded),
          label: const Text('New renter', style: TextStyle(fontWeight: FontWeight.w600)),
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 110),
          children: [
            Panel(
              tint: data.outstanding > 0 ? LX.amber : null,
              child: Row(children: [
                IconTile(Icons.receipt_long_rounded, color: data.outstanding > 0 ? LX.amber : LX.emerald, size: 44),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('Outstanding utang', style: TextStyle(color: LX.muted, fontSize: 13)),
                    Text(
                      formatPeso(data.outstanding),
                      style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700, fontFeatures: LX.tabular, letterSpacing: -0.5),
                    ),
                  ]),
                ),
                Text('${data.renters.where((r) => r.totalUtang > 0).length} owe', style: const TextStyle(color: LX.faint)),
              ]),
            ),
            SectionTitle('Renters', trailing: Text('${data.renters.length}', style: const TextStyle(color: LX.faint))),
            if (data.renters.isEmpty)
              const Panel(
                child: Text('No renters yet. Walk-ins need none; add a renter to track utang.',
                    textAlign: TextAlign.center, style: TextStyle(color: LX.muted)),
              ),
            for (final r in data.renters) _renterCard(context, r),
          ],
        ),
      );

  Widget _renterCard(BuildContext context, Renter r) {
    final phone = data.phoneOf(r.id);
    final now = DateTime.now();
    final left = phone == null ? 0 : (phone.needsAttention(now) ? 0 : phone.liveRemaining(now));
    final small = TextButton.styleFrom(
      minimumSize: const Size(0, 32),
      padding: const EdgeInsets.symmetric(horizontal: 10),
      foregroundColor: LX.brand,
    );
    return Panel(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(14, 12, 12, 8),
      radius: 18,
      child: Column(children: [
        Row(children: [
          _Avatar(r.name),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(r.name, style: const TextStyle(fontWeight: FontWeight.w600)),
              if ([r.contact, r.idNotes].any((x) => x.isNotEmpty))
                Text(
                  [r.contact, r.idNotes].where((x) => x.isNotEmpty).join(' · '),
                  style: const TextStyle(color: LX.faint, fontSize: 12.5),
                  overflow: TextOverflow.ellipsis,
                ),
              // Where their time is: on a phone now, or saved for next time.
              if (phone != null)
                Text('On ${phone.label} · ${formatClock(left)} left',
                    style: const TextStyle(color: LX.brand, fontSize: 12.5, fontFeatures: LX.tabular))
              else if (r.savedSeconds > 0)
                Text('${formatClock(r.savedSeconds)} saved',
                    style: const TextStyle(color: LX.brand, fontSize: 12.5, fontFeatures: LX.tabular)),
            ]),
          ),
          Text(
            formatPeso(r.totalUtang),
            style: TextStyle(
              fontWeight: FontWeight.w700,
              fontFeatures: LX.tabular,
              color: r.totalUtang > 0 ? LX.amber : LX.emerald,
            ),
          ),
        ]),
        const SizedBox(height: 4),
        Row(mainAxisAlignment: MainAxisAlignment.end, children: [
          if (r.totalUtang > 0)
            TextButton(
              style: small,
              onPressed: () => _payUtang(context, r.name, r.totalUtang, (amt) => AdminActions.payUtang(r, amt)),
              child: const Text('Record payment'),
            ),
          if (phone == null && data.devices.any((d) => d.status == 'AVAILABLE'))
            TextButton.icon(
              style: small,
              onPressed: () => showStartSession(context, data, renter: r),
              icon: const Icon(Icons.play_arrow_rounded, size: 18),
              label: const Text('Start'),
            ),
          TextButton.icon(
            style: small,
            onPressed: () => showAddTime(context, data, r),
            icon: const Icon(Icons.more_time_rounded, size: 18),
            label: const Text('Add time'),
          ),
        ]),
      ]),
    );
  }

  Future<void> _addRenter(BuildContext context) async {
    final name = TextEditingController(), contact = TextEditingController(), notes = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('New renter'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: name, decoration: const InputDecoration(labelText: 'Name *')),
          const SizedBox(height: 10),
          TextField(controller: contact, decoration: const InputDecoration(labelText: 'Contact')),
          const SizedBox(height: 10),
          TextField(controller: notes, decoration: const InputDecoration(labelText: 'ID notes')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Save')),
        ],
      ),
    );
    if (ok == true && name.text.trim().isNotEmpty) {
      await AdminActions.createRenter(name.text, contact.text, notes.text);
      if (context.mounted) toast(context, 'Added ${name.text.trim()}');
    }
  }

  Future<void> _payUtang(BuildContext context, String name, double owed, Future<String> Function(double) pay) async {
    final ctrl = TextEditingController(text: owed.toStringAsFixed(2));
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text('Record payment · $name'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Balance: ${formatPeso(owed)}', style: const TextStyle(color: LX.amber, fontWeight: FontWeight.w600)),
          const SizedBox(height: 10),
          TextField(
            controller: ctrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'Amount received (₱)'),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Record payment')),
        ],
      ),
    );
    final amt = double.tryParse(ctrl.text) ?? 0;
    if (ok == true && amt > 0 && context.mounted) {
      await runAction(context, 'Received ${formatPeso(min(amt, owed))} from $name', () => pay(amt));
    }
  }
}

// ---------------------------------------------------------------- Devices

class _DevicesPage extends StatefulWidget {
  const _DevicesPage({required this.data});
  final AdminData data;

  @override
  State<_DevicesPage> createState() => _DevicesPageState();
}

class _DevicesPageState extends State<_DevicesPage> {
  final _model = TextEditingController();
  final _label = TextEditingController();
  final _email = TextEditingController();
  late final _password = TextEditingController(text: _genPassword());
  bool _busy = false;
  ({String label, LoginQr login})? _created;

  static String _genPassword() {
    const chars = 'abcdefghjkmnpqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final r = Random.secure();
    return List.generate(12, (_) => chars[r.nextInt(chars.length)]).join();
  }

  @override
  Widget build(BuildContext context) {
    final no = (widget.data.devices.length + 1).toString().padLeft(2, '0');
    final label = _label.text.trim().isNotEmpty
        ? _label.text.trim()
        : 'Unit $no${_model.text.trim().isNotEmpty ? ' - ${_model.text.trim()}' : ''}';
    final email = _email.text.trim().isNotEmpty ? _email.text.trim() : 'unit$no@loyxky.app';
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 110),
      children: [
        Panel(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const Row(children: [
                IconTile(Icons.add_to_home_screen_rounded, size: 40),
                SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Add a rental phone', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                    Text('Creates its account and a sign-in QR.', style: TextStyle(color: LX.faint, fontSize: 12.5)),
                  ]),
                ),
              ]),
              const SizedBox(height: 16),
              TextField(controller: _model, onChanged: (_) => setState(() {}), decoration: const InputDecoration(labelText: 'Model (e.g. Redmi Note 13)')),
              const SizedBox(height: 10),
              TextField(controller: _label, onChanged: (_) => setState(() {}), decoration: InputDecoration(labelText: 'Label', hintText: label)),
              const SizedBox(height: 10),
              TextField(controller: _email, onChanged: (_) => setState(() {}), decoration: InputDecoration(labelText: 'Device email', hintText: email)),
              const SizedBox(height: 10),
              TextField(controller: _password, decoration: const InputDecoration(labelText: 'Device password')),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: _busy
                    ? null
                    : () async {
                        setState(() => _busy = true);
                        try {
                          final login = await AdminActions.provisionDevice(
                              label: label, email: email, password: _password.text, model: _model.text);
                          setState(() {
                            _created = (label: label, login: login);
                            _model.clear();
                            _label.clear();
                            _email.clear();
                            _password.text = _genPassword();
                          });
                        } catch (e) {
                          if (context.mounted) toast(context, 'Provisioning failed: $e', error: true);
                        } finally {
                          if (mounted) setState(() => _busy = false);
                        }
                      },
                child: Text(_busy ? 'Creating…' : 'Create and show QR'),
              ),
            ]),
        ),
        if (_created case final c?)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Panel(
              tint: LX.emerald,
              padding: const EdgeInsets.fromLTRB(16, 8, 8, 12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Row(children: [
                    Expanded(child: Text('${c.label} is ready', style: const TextStyle(fontWeight: FontWeight.w600))),
                    IconButton(
                      tooltip: 'Close',
                      icon: const Icon(Icons.close_rounded, size: 18),
                      onPressed: () => setState(() => _created = null),
                    ),
                  ]),
                  Padding(padding: const EdgeInsets.only(right: 8), child: LoginQrView(login: c.login)),
                ]),
            ),
          ),
        SectionTitle('Phones', trailing: Text('${widget.data.devices.length}', style: const TextStyle(color: LX.faint))),
        for (final d in widget.data.devices) _DeviceTile(key: ValueKey(d.id), d: d),
      ],
    );
  }
}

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
    return Panel(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(16, 14, 12, 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            IconTile(Icons.smartphone_rounded, color: statusColor(d.status), size: 38),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(d.label, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
                Text(d.email, style: const TextStyle(color: LX.faint, fontSize: 12), overflow: TextOverflow.ellipsis),
              ]),
            ),
            StatusChip(d.status),
          ]),
          const SizedBox(height: 10),
          Wrap(spacing: 6, runSpacing: 6, children: [
            if (d.platform == null)
              const Pill('Never signed in', color: LX.faint, dense: true)
            else if (d.deviceOwner)
              const Pill('Device Owner', color: LX.emerald, icon: Icons.verified_user_rounded, dense: true)
            else
              const Pill('Basic lock (not Device Owner)', color: LX.amber, icon: Icons.gpp_maybe_rounded, dense: true),
          ]),
          const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: Divider()),
          Row(children: [
            const Icon(Icons.key_rounded, size: 16, color: LX.brand),
            const SizedBox(width: 6),
            Text('Owner PINs  ${pins.length}/$maxUnlockPins', style: const TextStyle(fontWeight: FontWeight.w700)),
            const Spacer(),
            if (pins.isNotEmpty)
              TextButton.icon(
                onPressed: _toggleReveal,
                icon: Icon(_plain == null ? Icons.visibility_rounded : Icons.visibility_off_rounded, size: 18),
                label: Text(_plain == null ? 'Show' : 'Hide'),
              ),
          ]),
          if (pins.isEmpty)
            const Text('None yet: only the master PIN can unlock this unit.',
                style: TextStyle(color: LX.amber, fontSize: 12))
          else
            for (final e in pins)
              Row(children: [
                Expanded(child: Text(e.value.label, overflow: TextOverflow.ellipsis)),
                Text(_plain == null ? '••••' : (_plain![e.key]?.isNotEmpty == true ? _plain![e.key]! : '—'),
                    style: const TextStyle(fontFamily: 'monospace', letterSpacing: 4, fontWeight: FontWeight.w600)),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  onPressed: () => _remove(e.key, e.value),
                  icon: const Icon(Icons.delete_outline_rounded, size: 18, color: LX.muted),
                  tooltip: 'Remove ${e.value.label}',
                ),
              ]),
          if (d.unlockRequested)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text('Adding "${d.unlockLabel ?? 'Owner'}": open HULAM KO! on this phone and type the PIN there.',
                  style: const TextStyle(color: LX.sky, fontSize: 12)),
            ),
          const SizedBox(height: 8),
          Row(children: [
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
              ),
            const SizedBox(width: 6),
            OutlinedButton.icon(
              onPressed: d.status != 'AVAILABLE' || d.unlockRequested || full ? null : () => _showSetupPicker(context, d),
              icon: const Icon(Icons.add_rounded, size: 16),
              label: const Text('Add PIN'),
            ),
          ]),
          if (d.status != 'AVAILABLE')
            const Text('PINs can be added only while the phone is not rented.',
                textAlign: TextAlign.end, style: TextStyle(color: LX.faint, fontSize: 11)),
        ]),
    );
  }
}

/// The phone's sign-in QR. Gated like the PIN reveal: it carries the phone's password.
Future<void> _showLoginQr(BuildContext context, DeviceDoc d) async {
  if (!await ownerConfirm('Show the sign-in QR of ${d.label}')) return;
  if (!context.mounted) return;
  await showDialog<void>(context: context, builder: (_) => _LoginQrDialog(d: d));
}

class _LoginQrDialog extends StatefulWidget {
  const _LoginQrDialog({required this.d});
  final DeviceDoc d;

  @override
  State<_LoginQrDialog> createState() => _LoginQrDialogState();
}

class _LoginQrDialogState extends State<_LoginQrDialog> {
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
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.d.label, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
        content: SizedBox(
          width: 320,
          child: SingleChildScrollView(
            child: FutureBuilder<LoginQr?>(
              future: _load,
              builder: (context, snap) {
                final login = _saved ?? snap.data;
                if (login != null && !_replace) {
                  return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    LoginQrView(login: login),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton(
                        onPressed: () => setState(() {
                          _replace = true;
                          _password.clear();
                          _error = null;
                        }),
                        child: const Text('Password changed?', style: TextStyle(color: LX.muted)),
                      ),
                    ),
                  ]);
                }
                if (snap.connectionState != ConnectionState.done) {
                  return const SizedBox(height: 120, child: Center(child: CircularProgressIndicator()));
                }
                if (snap.hasError) return Text('Could not load: ${snap.error}', style: const TextStyle(color: LX.red));
                return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text(
                    login != null
                        ? 'If the password for ${widget.d.email} was reset, enter the new one to make a fresh QR.'
                        : 'This phone was added before sign-in QRs. Enter the password for ${widget.d.email} once to make its QR.',
                    style: const TextStyle(color: LX.muted, fontSize: 13),
                  ),
                  const SizedBox(height: 12),
                  PasswordField(
                    controller: _password,
                    decoration: const InputDecoration(labelText: 'Phone account password'),
                    onSubmitted: (_) => _busy ? null : _save(),
                  ),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(_error!, style: const TextStyle(color: LX.red, fontSize: 12)),
                    ),
                  const SizedBox(height: 12),
                  FilledButton(onPressed: _busy ? null : _save, child: Text(_busy ? 'Checking…' : 'Save and show QR')),
                ]);
              },
            ),
          ),
        ),
        actions: [TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Close'))],
      );
}

/// Name the new PIN, then pick PIN (Fingerprint is shown but disabled, with the reason).
Future<void> _showSetupPicker(BuildContext context, DeviceDoc d) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheet) => _SetupPicker(d: d, parent: context),
    );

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
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Add owner PIN · ${d.label}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            const Text(
              'A unit can have several owner PINs (for example you and each staff member). Any of them unlocks the '
              'phone when it is locked or out of time, and is required to sign the unit out. You type the PIN on the '
              'rental phone itself (it must be signed in).',
              style: TextStyle(color: LX.muted),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _label,
              maxLength: 24,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(labelText: 'Name for this PIN', hintText: 'Staff - Ana', counterText: ''),
            ),
            const SizedBox(height: 8),
            Panel(
              padding: EdgeInsets.zero,
              radius: 18,
              child: ListTile(
                enabled: _label.text.trim().isNotEmpty,
                leading: const Icon(Icons.pin_rounded, color: LX.brand),
                title: const Text('PIN', style: TextStyle(fontWeight: FontWeight.w700)),
                subtitle: const Text('4–8 digits, typed by you on the rental phone. Works offline.'),
                onTap: () async {
                  Navigator.of(context).pop();
                  await runAction(widget.parent, 'Sent to ${d.label}: type the PIN on the phone',
                      () => AdminActions.requestUnlockSetup(d, _label.text));
                },
              ),
            ),
            const SizedBox(height: 10),
            const Panel(
              padding: EdgeInsets.zero,
              radius: 18,
              child: ListTile(
                enabled: false,
                leading: Icon(Icons.fingerprint_rounded),
                title: Text('Fingerprint'),
                subtitle: Text('Not available on rental phones: Android only keeps fingerprints while a system '
                    'screen lock is set, and that would lock the renter out of the phone.'),
              ),
            ),
            const SizedBox(height: 4),
            const Text('The master PIN (Settings) still unlocks every unit as a backup.',
                style: TextStyle(color: LX.faint, fontSize: 12)),
          ]),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- Settings

class _SettingsPage extends StatefulWidget {
  const _SettingsPage({required this.data});
  final AdminData data;

  @override
  State<_SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<_SettingsPage> {
  bool _show = false;
  final _pin = TextEditingController();
  final _pin2 = TextEditingController();

  @override
  Widget build(BuildContext context) {
    final pin = widget.data.masterPin;
    final valid = isValidPin(_pin.text) && _pin.text == _pin2.text;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 110),
      children: [
        Panel(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const _CardHead(Icons.pin_rounded, 'Master unlock PIN', 'Unlocks any rental phone on the phone itself, even offline.'),
              const SizedBox(height: 14),
              Row(children: [
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.22),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: LX.line),
                    ),
                    child: Text(
                      pin == null ? '— —' : (_show ? pin : '•' * pin.length),
                      style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w600, letterSpacing: 8),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filledTonal(
                  onPressed: () async {
                    if (_show || await ownerConfirm('Show the master PIN')) setState(() => _show = !_show);
                  },
                  icon: Icon(_show ? Icons.visibility_off_rounded : Icons.visibility_rounded),
                  tooltip: _show ? 'Hide PIN' : 'Show PIN',
                ),
              ]),
              const SizedBox(height: 12),
              PasswordField(
                controller: _pin,
                keyboardType: TextInputType.number,
                maxLength: 8,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(labelText: 'New PIN (4–8 digits)', counterText: ''),
              ),
              const SizedBox(height: 8),
              PasswordField(
                controller: _pin2,
                keyboardType: TextInputType.number,
                maxLength: 8,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(labelText: 'Repeat new PIN', counterText: ''),
              ),
              const SizedBox(height: 10),
              FilledButton(
                onPressed: !valid
                    ? null
                    : () async {
                        await runAction(context, 'Master PIN updated', () => AdminActions.saveMasterPin(_pin.text));
                        _pin.clear();
                        _pin2.clear();
                        setState(() => _show = true);
                      },
                child: const Text('Save PIN'),
              ),
            ]),
        ),
        const SizedBox(height: 12),
        _ProtectionPasswordCard(data: widget.data),
        const SizedBox(height: 12),
        Panel(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(children: [
            ListTile(
              leading: const IconTile(Icons.volume_up_rounded, color: LX.accent, size: 36),
              title: const Text('Preview the "Bayad!" alarm'),
              subtitle: const Text('Plays 5 seconds on this phone. To test a rental phone, use Test alarm on its card.'),
              onTap: () => LoyxkyAudio.testAlarm(preferNative: false),
            ),
            const ListTile(
              leading: IconTile(Icons.payments_rounded, color: LX.emerald, size: 36),
              title: Text('Rate: ₱10.00 = 1 hour'),
              subtitle: Text('Per minute. "Test · 1 min" is always ₱0.00 and left out of analytics.'),
            ),
            const ListTile(
              leading: IconTile(Icons.insights_rounded, color: LX.sky, size: 36),
              title: Text('Analytics'),
              subtitle: Text('Cash vs. utang and phone-usage charts are on the web admin.'),
            ),
          ]),
        ),
        const SizedBox(height: 16),
        OutlinedButton.icon(
          onPressed: () => FirebaseAuth.instance.signOut(),
          icon: const Icon(Icons.logout_rounded),
          label: Text('Sign out ${FirebaseAuth.instance.currentUser?.email ?? ''}'),
        ),
      ],
    );
  }
}

/// The password that removes LOYXKY's protection on a rental phone (to uninstall or factory reset).
class _ProtectionPasswordCard extends StatefulWidget {
  const _ProtectionPasswordCard({required this.data});
  final AdminData data;

  @override
  State<_ProtectionPasswordCard> createState() => _ProtectionPasswordCardState();
}

class _ProtectionPasswordCardState extends State<_ProtectionPasswordCard> {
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
    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const _CardHead(
            Icons.shield_rounded,
            'Protection password',
            "Renters can't uninstall HULAM KO! or factory reset a rental phone. To do either, open HULAM KO! on the "
                "phone → Owner → Remove protection, and enter this password. Staff with owner PINs can't do it without it.",
          ),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(
              child: Text(
                current == null ? 'Not set: the master PIN works until you set one' : (_show ? current : '•' * 10),
                style: TextStyle(
                  color: current == null ? LX.amber : LX.text,
                  fontFamily: current == null ? null : 'monospace',
                  fontSize: current == null ? 13 : 16,
                ),
              ),
            ),
            if (current != null)
              IconButton(
                onPressed: () async {
                  if (_show || await ownerConfirm('Show the protection password')) setState(() => _show = !_show);
                },
                icon: Icon(_show ? Icons.visibility_off_rounded : Icons.visibility_rounded, size: 20),
                tooltip: _show ? 'Hide' : 'Show',
              ),
          ]),
          const SizedBox(height: 12),
          PasswordField(
            controller: _new,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(labelText: current == null ? 'New password (6+ characters)' : 'Change to (6+ characters)'),
          ),
          const SizedBox(height: 8),
          PasswordField(
            controller: _repeat,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(labelText: 'Repeat password'),
          ),
          if (_repeat.text.isNotEmpty && _new.text != _repeat.text)
            const Padding(
              padding: EdgeInsets.only(top: 6),
              child: Text("The passwords don't match.", style: TextStyle(color: LX.red, fontSize: 12)),
            ),
          const SizedBox(height: 10),
          FilledButton(
            onPressed: !valid
                ? null
                : () async {
                    await runAction(context, 'Protection password saved. Phones get it the next time they are online.',
                        () => AdminActions.saveProtectionPassword(_new.text));
                    _new.clear();
                    _repeat.clear();
                    if (mounted) setState(() {});
                  },
            child: const Text('Save password'),
          ),
        ]),
    );
  }
}

class _CardHead extends StatelessWidget {
  const _CardHead(this.icon, this.title, this.body);
  final IconData icon;
  final String title, body;

  @override
  Widget build(BuildContext context) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        IconTile(icon, size: 40),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            const SizedBox(height: 3),
            Text(body, style: const TextStyle(color: LX.muted, fontSize: 13, height: 1.4)),
          ]),
        ),
      ]);
}
