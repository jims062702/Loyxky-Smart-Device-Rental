import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';

import '../core/audio.dart';
import '../core/native.dart';
import '../core/pin.dart';
import '../core/pricing.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
import '../widgets/splash.dart';
import 'device_controller.dart';

/// Rental phone UI. When LOCKED / PAUSED the native side pins this activity in
/// kiosk lock-task mode, so this screen is all the renter can see.
class DeviceHome extends StatelessWidget {
  const DeviceHome({super.key, required this.controller});
  final DeviceController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final s = controller.state;
        if (s.isLockedLike) return _LockScreen(c: controller);
        if (controller.setupRequested) return _SetupOwnerPinScreen(c: controller);
        return Scaffold(
          body: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  _Header(c: controller),
                  Expanded(child: Center(child: s.status == 'ACTIVE' ? _Active(c: controller) : const _Available())),
                  if (controller.reminder != null && s.status == 'ACTIVE') _ReminderBanner(c: controller),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () => showOwnerPanel(context, controller),
                      icon: const Icon(Icons.key_rounded),
                      label: const Text('Owner'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.c});
  final DeviceController c;

  @override
  Widget build(BuildContext context) {
    final owner = c.protections['deviceOwner'] ?? false;
    return Row(
      children: [
        const LoyxkyLogo(size: 40),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('LOYXKY', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
              Text(c.label.isEmpty ? 'Rental unit' : c.label, style: const TextStyle(color: LX.muted, fontSize: 12)),
            ],
          ),
        ),
        Icon(owner ? Icons.verified_user_rounded : Icons.gpp_maybe_rounded, color: owner ? LX.emerald : LX.amber, size: 22),
      ],
    );
  }
}

class _Available extends StatelessWidget {
  const _Available();

  @override
  Widget build(BuildContext context) => const Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.phone_android_rounded, size: 64, color: LX.emerald),
          SizedBox(height: 12),
          Text('Available', style: TextStyle(fontSize: 34, fontWeight: FontWeight.w900, color: LX.emerald)),
          SizedBox(height: 6),
          Text('Waiting for the owner to start a session.', style: TextStyle(color: LX.muted)),
        ],
      );
}

class _Active extends StatelessWidget {
  const _Active({required this.c});
  final DeviceController c;

  @override
  Widget build(BuildContext context) {
    final s = c.state;
    final low = s.remainingSeconds <= (s.isTestSession ? 30 : 600);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(s.isTestSession ? 'LOYXKY TEST MODE' : 'LOYXKY ACTIVE',
            style: const TextStyle(letterSpacing: 3, color: LX.muted, fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        FittedBox(
          child: Text(
            formatClock(s.remainingSeconds, compact: s.isTestSession),
            style: TextStyle(
              fontSize: 72,
              fontWeight: FontWeight.w900,
              fontFeatures: const [FontFeature.tabularFigures()],
              color: low ? LX.amber : Colors.white,
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(s.renterName ?? '', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
        if (!s.isTestSession)
          Text('Utang: ${formatPeso(s.utang)}', style: TextStyle(color: s.utang > 0 ? LX.amber : LX.muted)),
        const SizedBox(height: 18),
        const Text(
          'Press Home to use the phone. Time keeps running even offline;\nthe phone locks automatically at 00:00:00.',
          textAlign: TextAlign.center,
          style: TextStyle(color: LX.faint, fontSize: 12),
        ),
      ],
    );
  }
}

class _ReminderBanner extends StatelessWidget {
  const _ReminderBanner({required this.c});
  final DeviceController c;

  @override
  Widget build(BuildContext context) {
    final color = c.reminderUrgent ? LX.red : LX.amber;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Row(
        children: [
          Icon(c.reminderUrgent ? Icons.warning_amber_rounded : Icons.alarm_rounded, color: color),
          const SizedBox(width: 10),
          Expanded(child: Text(c.reminder!, style: const TextStyle(fontWeight: FontWeight.w700))),
          IconButton(onPressed: c.dismissReminder, icon: const Icon(Icons.close)),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- lock screen

class _LockScreen extends StatefulWidget {
  const _LockScreen({required this.c});
  final DeviceController c;

  @override
  State<_LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<_LockScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _pulse =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat(reverse: true);

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.c.state;
    final locked = s.status == 'LOCKED';
    return PopScope(
      canPop: false, // back button does nothing; Home/Recents are blocked by lock task
      child: Scaffold(
        body: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: locked
                  ? const [Color(0xFFB91C1C), Color(0xFF7F1D1D), LX.ink950]
                  : const [Color(0xFFD97706), LX.ink900, LX.ink950],
            ),
          ),
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  Row(children: [
                    const LoyxkyLogo(size: 32),
                    const SizedBox(width: 8),
                    Text(widget.c.label, style: const TextStyle(fontWeight: FontWeight.w700)),
                  ]),
                  const Spacer(),
                  if (locked) ...[
                    ScaleTransition(
                      scale: Tween(begin: 1.0, end: 1.08).animate(_pulse),
                      child: const Text('BAYAD!', style: TextStyle(fontSize: 80, fontWeight: FontWeight.w900, height: 1)),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      s.lockReason == 'REMOTE' ? 'Gi-lock sa tag-iya ang unit.' : 'Nahuman na ang imong oras.',
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      s.isTestSession ? 'TEST MODE: auto-lock works ✓' : (s.renterName ?? ''),
                      style: const TextStyle(color: Colors.white70),
                    ),
                    if (s.alarmActive)
                      const Padding(
                        padding: EdgeInsets.only(top: 14),
                        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                          Icon(Icons.volume_up_rounded, size: 18),
                          SizedBox(width: 6),
                          Text('"Bayad, bayad, bayad, bayad!"'),
                        ]),
                      ),
                  ] else ...[
                    const Icon(Icons.pause_circle_filled_rounded, size: 72),
                    const SizedBox(height: 8),
                    const Text('Session Paused', style: TextStyle(fontSize: 34, fontWeight: FontWeight.w900)),
                    const SizedBox(height: 8),
                    Text(
                      formatClock(s.remainingSeconds, compact: s.isTestSession),
                      style: const TextStyle(fontSize: 56, fontWeight: FontWeight.w900, fontFeatures: [FontFeature.tabularFigures()]),
                    ),
                    const Text('Time is frozen. The owner will resume your session.', style: TextStyle(color: Colors.white70)),
                  ],
                  const Spacer(),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: LX.ink950),
                      onPressed: () => showOwnerPanel(context, widget.c),
                      icon: const Icon(Icons.key_rounded),
                      label: const Text('Owner Unlock'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- owner panel

Future<void> showOwnerPanel(BuildContext context, DeviceController c) => showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => Dialog(
        backgroundColor: LX.ink850,
        insetPadding: const EdgeInsets.all(16),
        child: _OwnerPanel(c: c),
      ),
    );

class _OwnerPanel extends StatefulWidget {
  const _OwnerPanel({required this.c});
  final DeviceController c;

  @override
  State<_OwnerPanel> createState() => _OwnerPanelState();
}

class _OwnerPanelState extends State<_OwnerPanel> {
  String _pin = '';
  bool _ok = false;
  bool _hasCache = true;
  String? _error;
  late int _seconds = widget.c.state.isTestSession ? 60 : 3600;
  bool _paid = true;

  @override
  void initState() {
    super.initState();
    hasAnyOwnerPin().then((v) => mounted ? setState(() => _hasCache = v) : null);
  }

  Future<void> _onPin(String v) async {
    setState(() {
      _pin = v;
      _error = null;
    });
    if (v.length >= 4 && await verifyOwnerPin(v) && mounted) setState(() => _ok = true);
  }

  Future<void> _run(Future<void> Function() action) async {
    await action();
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            const Icon(Icons.key_rounded, color: LX.brand),
            const SizedBox(width: 8),
            Text(_ok ? 'Owner controls' : 'Owner Unlock PIN',
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            const Spacer(),
            IconButton(onPressed: () => Navigator.of(context).pop(), icon: const Icon(Icons.close)),
          ]),
          const SizedBox(height: 8),
          if (!_ok) ..._authStep() else ..._actions(),
        ],
      ),
    );
  }

  List<Widget> _authStep() => [
        const Padding(
          padding: EdgeInsets.only(bottom: 8),
          child: Text("Any of this unit's owner PINs (or the master PIN).",
              textAlign: TextAlign.center, style: TextStyle(color: LX.muted, fontSize: 13)),
        ),
        if (!_hasCache)
          const Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: Text('No owner PIN on this phone yet: connect to the internet once, or ask the owner to tap '
                '"Add PIN" for this unit.', style: TextStyle(color: LX.amber)),
          ),
        PinPad(pin: _pin, onChanged: _onPin),
        const SizedBox(height: 8),
        FilledButton(
          onPressed: _pin.length < 4
              ? null
              : () async {
                  if (await verifyOwnerPin(_pin)) {
                    setState(() => _ok = true);
                  } else {
                    setState(() {
                      _error = 'Wrong PIN';
                      _pin = '';
                    });
                  }
                },
          child: const Text('Unlock'),
        ),
        if (_error != null) Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: LX.red)),
      ];

  List<Widget> _actions() {
    final c = widget.c;
    final s = c.state;
    final hasSession = s.sessionId != null && s.status != 'AVAILABLE';
    final locked = s.status == 'LOCKED';
    return [
      if (hasSession) ...[
        Text(locked ? 'Extend & Continue' : 'Extend time', style: const TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        DurationPicker(
          seconds: _seconds,
          onChanged: (v) => setState(() => _seconds = v),
          presets: s.isTestSession ? [('+1m', 60), ...extendPresets] : extendPresets,
          free: s.isTestSession,
        ),
        if (!s.isTestSession) ...[
          const SizedBox(height: 10),
          PaidToggle(paid: _paid, onChanged: (v) => setState(() => _paid = v)),
        ],
        const SizedBox(height: 10),
        FilledButton.icon(
          onPressed: _seconds < 60 ? null : () => _run(() => c.ownerExtend(_seconds, _paid)),
          icon: const Icon(Icons.more_time_rounded),
          label: Text('${locked ? 'Extend & Continue' : 'Extend'} · '
              '${formatPeso(s.isTestSession ? 0 : priceFor(_seconds))}'),
        ),
        const SizedBox(height: 16),
      ],
      if (s.status == 'PAUSED')
        OutlinedButton.icon(
          onPressed: () => _run(c.ownerResume),
          icon: const Icon(Icons.play_arrow_rounded),
          label: const Text('Resume session'),
        ),
      if (s.status != 'AVAILABLE')
        OutlinedButton.icon(
          onPressed: () => _run(c.ownerUnlockOnly),
          icon: const Icon(Icons.lock_open_rounded),
          label: const Text('Unlock Only (End Session)'),
        ),
      if (s.alarmActive)
        FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: LX.amber),
          onPressed: c.ownerSilence,
          icon: const Icon(Icons.notifications_off_rounded),
          label: const Text('Silence Alarm'),
        ),
      const Divider(height: 28),
      OutlinedButton.icon(
        onPressed: () => LoyxkyAudio.testAlarm(),
        icon: const Icon(Icons.volume_up_rounded),
        label: const Text('Test Alarm (5 s, max volume)'),
      ),
      if (s.status == 'AVAILABLE') ...[
        const SizedBox(height: 8),
        _ProtectionsCard(c: c),
        const SizedBox(height: 8),
        TextButton.icon(
          // Reached only after the owner PIN above: the same credential guards sign-out.
          onPressed: () async {
            Navigator.of(context).pop();
            await UnitPinCache.clear();
            await FirebaseAuth.instance.signOut();
          },
          icon: const Icon(Icons.logout_rounded, color: LX.red),
          label: const Text('Sign out this unit', style: TextStyle(color: LX.red)),
        ),
      ],
    ];
  }
}

// ---------------------------------------------------------------- setup owner unlock PIN

/// Appears on THIS phone after the admin taps "Add PIN" for it. The owner types
/// the new PIN here. If the unit already has PINs, one of them (or the master
/// PIN) is asked first, so a renter can never add their own.
class _SetupOwnerPinScreen extends StatefulWidget {
  const _SetupOwnerPinScreen({required this.c});
  final DeviceController c;

  @override
  State<_SetupOwnerPinScreen> createState() => _SetupOwnerPinScreenState();
}

enum _SetupStep { verify, enter, confirm }

class _SetupOwnerPinScreenState extends State<_SetupOwnerPinScreen> {
  _SetupStep _step = _SetupStep.enter;
  String _pin = '';
  String _first = '';
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    UnitPinCache.has().then((has) {
      if (mounted && (has || widget.c.unitPinConfigured)) setState(() => _step = _SetupStep.verify);
    });
  }

  Future<void> _next() async {
    final pin = _pin;
    setState(() {
      _pin = '';
      _error = null;
    });
    switch (_step) {
      case _SetupStep.verify:
        if (await verifyOwnerPin(pin)) {
          setState(() => _step = _SetupStep.enter);
        } else {
          setState(() => _error = 'Wrong PIN');
        }
      case _SetupStep.enter:
        if (!isValidPin(pin)) return setState(() => _error = 'Use 4–8 digits');
        setState(() {
          _first = pin;
          _step = _SetupStep.confirm;
        });
      case _SetupStep.confirm:
        if (pin != _first) {
          setState(() {
            _error = 'PINs do not match, try again';
            _step = _SetupStep.enter;
          });
          return;
        }
        setState(() => _saving = true);
        await widget.c.addOwnerPin(pin);
        if (mounted) toast(context, 'Owner PIN "${widget.c.setupLabel}" saved');
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = switch (_step) {
      _SetupStep.verify => 'Enter an existing owner PIN',
      _SetupStep.enter => 'New owner PIN: ${widget.c.setupLabel}',
      _SetupStep.confirm => 'Repeat the PIN for ${widget.c.setupLabel}',
    };
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 380),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Icon(Icons.key_rounded, size: 44, color: LX.brand),
                  const SizedBox(height: 10),
                  Text(title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 6),
                  const Text(
                    "Requested by the owner. Any of this unit's owner PINs unlocks it when it is locked "
                    'or out of time, and is required to sign this unit out.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: LX.muted),
                  ),
                  const SizedBox(height: 16),
                  PinPad(pin: _pin, onChanged: (v) => setState(() => _pin = v)),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: LX.red)),
                    ),
                  const SizedBox(height: 12),
                  Row(children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _saving ? null : widget.c.cancelOwnerPinSetup,
                        child: const Text('Cancel'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton(
                        onPressed: _saving || _pin.length < 4 ? null : _next,
                        child: Text(_step == _SetupStep.confirm ? 'Save PIN' : 'Next'),
                      ),
                    ),
                  ]),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Anti-tamper checklist + one-tap fixes (shown only to the owner, only when AVAILABLE).
class _ProtectionsCard extends StatelessWidget {
  const _ProtectionsCard({required this.c});
  final DeviceController c;

  /// Lifts every policy and removes Device Owner so the phone can be reset / sold / uninstalled.
  Future<void> _decommission(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: LX.ink850,
        title: const Text('Release Device Owner?'),
        content: const Text(
          'All anti-tamper protections are removed (uninstall, factory reset, safe mode, kiosk). '
          'Use this only when retiring this phone from rental. Re-enabling needs ADB again.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: LX.red, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Release'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await NativeRental.removeHardening(releaseDeviceOwner: true);
      await c.refreshProtections();
    }
  }

  static const _labels = {
    'deviceOwner': 'Device Owner (required for hard lock)',
    'userControlDisabled': 'Anti force-stop / clear-data',
    'uninstallBlocked': 'Anti-uninstall',
    'safeBootBlocked': 'Safe mode blocked',
    'factoryResetBlocked': 'Factory reset blocked',
    'dateTimeLocked': 'Date/time locked',
    'lockTaskAllowed': 'Kiosk lock task',
    'exactAlarms': 'Exact alarms (Doze-proof)',
    'batteryUnrestricted': 'Battery unrestricted',
    'dndAccess': 'Alarm overrides Do Not Disturb',
  };

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: LX.ink900, borderRadius: BorderRadius.circular(14)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Anti-tamper protections', style: TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            for (final e in _labels.entries)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(children: [
                  Icon(c.protections[e.key] == true ? Icons.check_circle_rounded : Icons.cancel_rounded,
                      size: 16, color: c.protections[e.key] == true ? LX.emerald : LX.red),
                  const SizedBox(width: 6),
                  Expanded(child: Text(e.value, style: const TextStyle(fontSize: 13))),
                ]),
              ),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              OutlinedButton(onPressed: () => c.refreshProtections(), child: const Text('Re-apply')),
              OutlinedButton(onPressed: NativeRental.requestBatteryExemption, child: const Text('Battery')),
              OutlinedButton(onPressed: NativeRental.openExactAlarmSettings, child: const Text('Exact alarms')),
              OutlinedButton(onPressed: NativeRental.openDndAccessSettings, child: const Text('DND access')),
            ]),
            if (c.protections['deviceOwner'] != true)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text(
                  'Not Device Owner: run\nadb shell dpm set-device-owner app.loyxky.rental/.LoyxkyDeviceAdminReceiver',
                  style: TextStyle(fontSize: 11, color: LX.amber, fontFamily: 'monospace'),
                ),
              )
            else
              TextButton.icon(
                onPressed: () => _decommission(context),
                icon: const Icon(Icons.no_encryption_gmailerrorred_rounded, color: LX.red, size: 18),
                label: const Text('Decommission: release Device Owner', style: TextStyle(color: LX.red, fontSize: 12)),
              ),
          ],
        ),
      ),
    );
  }
}
