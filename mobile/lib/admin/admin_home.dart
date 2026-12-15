import 'dart:math';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/audio.dart';
import '../core/models.dart';
import '../core/owner_auth.dart';
import '../core/pin.dart';
import '../core/pricing.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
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

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _data,
      builder: (context, _) => Scaffold(
        appBar: AppBar(
          titleSpacing: 16,
          title: const Row(children: [
            LoyxkyLogo(size: 30),
            SizedBox(width: 10),
            Text('LOYXKY', style: TextStyle(fontWeight: FontWeight.w900)),
          ]),
        ),
        body: IndexedStack(index: _tab, children: [
          DashboardPage(data: _data),
          _RentersPage(data: _data),
          _DevicesPage(data: _data),
          _SettingsPage(data: _data),
        ]),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: (i) => setState(() => _tab = i),
          destinations: const [
            NavigationDestination(icon: Icon(Icons.dashboard_rounded), label: 'Dashboard'),
            NavigationDestination(icon: Icon(Icons.people_alt_rounded), label: 'Renters'),
            NavigationDestination(icon: Icon(Icons.phone_android_rounded), label: 'Devices'),
            NavigationDestination(icon: Icon(Icons.settings_rounded), label: 'Settings'),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- Renters

class _RentersPage extends StatelessWidget {
  const _RentersPage({required this.data});
  final AdminData data;

  @override
  Widget build(BuildContext context) => Scaffold(
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () => _addRenter(context),
          icon: const Icon(Icons.person_add_rounded),
          label: const Text('New renter'),
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
          children: [
            Text('Outstanding utang: ${formatPeso(data.outstanding)}',
                style: const TextStyle(color: LX.amber, fontWeight: FontWeight.w800)),
            const SizedBox(height: 10),
            for (final r in data.renters)
              Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: ListTile(
                  title: Text(r.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text([r.contact, r.idNotes].where((s) => s.isNotEmpty).join(' · ')),
                  trailing: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(formatPeso(r.totalUtang),
                          style: TextStyle(fontWeight: FontWeight.w900, color: r.totalUtang > 0 ? LX.amber : LX.emerald)),
                      if (r.totalUtang > 0)
                        GestureDetector(
                          onTap: () => _payUtang(context, r.name, r.totalUtang, (amt) => AdminActions.payUtang(r, amt)),
                          child: const Text('Pay Utang', style: TextStyle(color: LX.brand, fontWeight: FontWeight.w700)),
                        ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      );

  Future<void> _addRenter(BuildContext context) async {
    final name = TextEditingController(), contact = TextEditingController(), notes = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: LX.ink850,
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
        backgroundColor: LX.ink850,
        title: Text('Pay Utang — $name'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Balance: ${formatPeso(owed)}', style: const TextStyle(color: LX.amber, fontWeight: FontWeight.w800)),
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
  String? _created;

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
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const Text('Provision a rental phone', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              const SizedBox(height: 12),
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
                          await AdminActions.provisionDevice(label: label, email: email, password: _password.text, model: _model.text);
                          setState(() {
                            _created = '$label\n$email\n${_password.text}';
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
                child: Text(_busy ? 'Creating…' : 'Create device account'),
              ),
              const SizedBox(height: 6),
              const Text('Uses a secondary Firebase app ("SecondaryWorker"): you stay signed in.',
                  style: TextStyle(color: LX.faint, fontSize: 12)),
            ]),
          ),
        ),
        if (_created != null)
          Card(
            child: ListTile(
              title: const Text('Sign in on the phone with:', style: TextStyle(color: LX.emerald)),
              subtitle: SelectableText(_created!, style: const TextStyle(fontFamily: 'monospace')),
              trailing: IconButton(
                icon: const Icon(Icons.copy_rounded),
                onPressed: () => Clipboard.setData(ClipboardData(text: _created!)),
              ),
            ),
          ),
        const SizedBox(height: 8),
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
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(d.label, style: const TextStyle(fontWeight: FontWeight.w700)),
                Text('${d.email}\n${d.platform ?? 'never signed in'}${d.deviceOwner ? ' · Device Owner ✓' : ''}',
                    style: const TextStyle(color: LX.muted, fontSize: 12)),
              ]),
            ),
            StatusChip(d.status),
          ]),
          const Divider(height: 20),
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
                    style: const TextStyle(fontFamily: 'monospace', letterSpacing: 4, fontWeight: FontWeight.w800)),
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
              child: Text('Adding "${d.unlockLabel ?? 'Owner'}": open LOYXKY on this phone and type the PIN there.',
                  style: const TextStyle(color: LX.sky, fontSize: 12)),
            ),
          const SizedBox(height: 8),
          Row(mainAxisAlignment: MainAxisAlignment.end, children: [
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
            const Text('PINs can be added only while the unit is not rented.',
                textAlign: TextAlign.end, style: TextStyle(color: LX.faint, fontSize: 11)),
        ]),
      ),
    );
  }
}

/// Name the new PIN, then pick PIN (Fingerprint is shown but disabled, with the reason).
Future<void> _showSetupPicker(BuildContext context, DeviceDoc d) => showModalBottomSheet<void>(
      context: context,
      backgroundColor: LX.ink850,
      showDragHandle: true,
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
            Text('Add owner PIN · ${d.label}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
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
            Card(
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
            const Card(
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
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const Text('Master Device Unlock PIN', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              const Text('Unlocks any rental phone on the phone itself, even offline.', style: TextStyle(color: LX.muted)),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
                    decoration: BoxDecoration(color: LX.ink900, borderRadius: BorderRadius.circular(14)),
                    child: Text(
                      pin == null ? '— —' : (_show ? pin : '•' * pin.length),
                      style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900, letterSpacing: 8),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filledTonal(
                  onPressed: () async {
                    if (_show || await ownerConfirm('Show the LOYXKY master PIN')) setState(() => _show = !_show);
                  },
                  icon: Icon(_show ? Icons.visibility_off_rounded : Icons.visibility_rounded),
                  tooltip: _show ? 'Hide PIN' : 'Show PIN',
                ),
              ]),
              const SizedBox(height: 12),
              TextField(
                controller: _pin,
                keyboardType: TextInputType.number,
                maxLength: 8,
                obscureText: true,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(labelText: 'New PIN (4–8 digits)', counterText: ''),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _pin2,
                keyboardType: TextInputType.number,
                maxLength: 8,
                obscureText: true,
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
        ),
        Card(
          child: ListTile(
            leading: const Icon(Icons.volume_up_rounded, color: LX.amber),
            title: const Text('Preview "Bayad!" alarm on this phone'),
            subtitle: const Text('audioplayers + flutter_tts fallback. To test a rental unit, use "Test Alarm" on its card.'),
            onTap: () => LoyxkyAudio.testAlarm(preferNative: false),
          ),
        ),
        const Card(
          child: ListTile(
            leading: Icon(Icons.payments_rounded, color: LX.brand),
            title: Text('Rate: ₱10.00 = 1 hour'),
            subtitle: Text('Pro-rated per minute. "Test Unit - 1 Min" is always ₱0.00 and excluded from analytics.'),
          ),
        ),
        const Card(
          child: ListTile(
            leading: Icon(Icons.insights_rounded, color: LX.sky),
            title: Text('Analytics'),
            subtitle: Text('Cash vs. unpaid utang and unit-usage charts are in the web dashboard (Vercel).'),
          ),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: () => FirebaseAuth.instance.signOut(),
          icon: const Icon(Icons.logout_rounded),
          label: Text('Sign out ${FirebaseAuth.instance.currentUser?.email ?? ''}'),
        ),
      ],
    );
  }
}
