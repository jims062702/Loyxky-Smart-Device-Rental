import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../core/audio.dart';
import '../core/native.dart';
import '../core/pin.dart';
import '../core/pricing.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
import '../widgets/splash.dart';
import 'device_controller.dart';
import 'device_sync.dart';

/// Rental phone UI. Whenever no session is running (AVAILABLE / PAUSED / LOCKED) the native
/// side keeps the phone on this screen (Device Owner: lock task; otherwise overlay + bounce),
/// so this is all the renter can use until the owner starts their time.
class DeviceHome extends StatelessWidget {
  const DeviceHome({super.key, required this.controller});
  final DeviceController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final s = controller.state;
        final Widget screen;
        if (s.status == 'LOCKED') {
          screen = _LockedScreen(c: controller);
        } else if (s.status == 'PAUSED') {
          screen = _PausedScreen(c: controller);
        } else if (controller.setupRequested) {
          screen = _SetupOwnerPinScreen(c: controller);
        } else {
          screen = _HomeScreen(c: controller);
        }
        // No back-out of the app while it holds the phone (Home is handled natively).
        return PopScope(canPop: s.status == 'ACTIVE', child: screen);
      },
    );
  }
}

// ---------------------------------------------------------------- available / active

class _HomeScreen extends StatelessWidget {
  const _HomeScreen({required this.c});
  final DeviceController c;

  @override
  Widget build(BuildContext context) {
    final s = c.state;
    final active = s.status == 'ACTIVE';
    return Scaffold(
      body: Backdrop(
        tone: active ? Tone.live : Tone.brand,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
            child: Column(
              children: [
                _TopBar(c: c),
                if (s.inOwnerMode) ...[const SizedBox(height: 14), _OwnerModeBanner(c: c)],
                Expanded(
                  child: Center(
                    child: SingleChildScrollView(
                      child: active ? _ActiveHero(c: c) : _AvailableHero(ownerMode: s.inOwnerMode),
                    ),
                  ),
                ),
                if (c.reminder != null && active) ...[_ReminderBanner(c: c), const SizedBox(height: 12)],
                _OwnerButton(c: c),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.c});
  final DeviceController c;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          const AppLogo(size: 32),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Wordmark(size: 15),
                const SizedBox(height: 4),
                Text(
                  c.label.isEmpty ? 'Rental phone' : c.label,
                  style: const TextStyle(color: LX.faint, fontSize: 12.5),
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          StatusChip(c.state.status),
        ],
      );
}

class _AvailableHero extends StatelessWidget {
  const _AvailableHero({required this.ownerMode});
  final bool ownerMode;

  @override
  Widget build(BuildContext context) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const AppLogo(size: 96),
          const SizedBox(height: 24),
          ownerMode
              ? const Pill('Owner mode · unlocked', icon: Icons.lock_open_rounded, color: LX.brand)
              : const Pill('Locked until your time starts', icon: Icons.lock_outline_rounded, color: LX.muted),
          const SizedBox(height: 16),
          Text('Ready to rent', style: Theme.of(context).textTheme.headlineLarge),
          const SizedBox(height: 10),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 12),
            child: Text(
              'Pay the owner and they start your time. The phone unlocks right away.',
              textAlign: TextAlign.center,
              style: TextStyle(color: LX.muted, fontSize: 15, height: 1.5),
            ),
          ),
          const SizedBox(height: 28),
          Panel(
            padding: EdgeInsets.zero,
            child: IntrinsicHeight(
              child: Row(children: [
                _fact('₱${ratePerHour.toStringAsFixed(0)}', 'per hour'),
                VerticalDivider(width: 1, thickness: 1, color: LX.line),
                _fact('1 min', 'billing step'),
              ]),
            ),
          ),
        ],
      );

  static Widget _fact(String big, String small) => Expanded(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Column(children: [
            Text(big,
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600, letterSpacing: -0.4, fontFeatures: LX.tabular)),
            const SizedBox(height: 2),
            Text(small, style: const TextStyle(color: LX.faint, fontSize: 12)),
          ]),
        ),
      );
}

class _ActiveHero extends StatelessWidget {
  const _ActiveHero({required this.c});
  final DeviceController c;

  @override
  Widget build(BuildContext context) {
    final s = c.state;
    final secs = s.remainingSeconds;
    final urgent = secs <= (s.isTestSession ? 15 : 300);
    final low = secs <= (s.isTestSession ? 30 : 600);
    final color = urgent ? LX.red : (low ? LX.amber : LX.brand);
    final size = math.min(300.0, MediaQuery.sizeOf(context).width - 56);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        CountdownRing(
          progress: c.progress,
          color: color,
          size: size,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 36),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Eyebrow(s.isTestSession ? 'Test mode' : 'Time left', color: s.isTestSession ? LX.amber : LX.faint),
              const SizedBox(height: 8),
              FittedBox(
                child: Text(
                  formatClock(secs, compact: s.isTestSession),
                  style: TextStyle(
                    fontSize: 54,
                    fontWeight: FontWeight.w400,
                    letterSpacing: -2.2,
                    height: 1,
                    fontFeatures: LX.tabular,
                    color: urgent ? LX.red : LX.text,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                s.renterName ?? 'Walk-in',
                style: const TextStyle(color: LX.muted, fontWeight: FontWeight.w500),
                overflow: TextOverflow.ellipsis,
              ),
            ]),
          ),
        ),
        const SizedBox(height: 18),
        if (!s.isTestSession && s.utang > 0) ...[
          Pill('Utang ${formatPeso(s.utang)}', color: LX.amber, icon: Icons.receipt_long_outlined),
          const SizedBox(height: 14),
        ],
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 16),
          child: Text(
            'Press Home to use the phone. It locks by itself when the time runs out, even offline.',
            textAlign: TextAlign.center,
            style: TextStyle(color: LX.faint, fontSize: 13, height: 1.45),
          ),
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
    return Panel(
      tint: color,
      padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
      child: Row(
        children: [
          Icon(c.reminderUrgent ? Icons.warning_amber_rounded : Icons.alarm_rounded, color: color, size: 22),
          const SizedBox(width: 12),
          Expanded(child: Text(c.reminder!, style: const TextStyle(fontWeight: FontWeight.w600, height: 1.35))),
          IconButton(onPressed: c.dismissReminder, icon: const Icon(Icons.close_rounded)),
        ],
      ),
    );
  }
}

class _OwnerModeBanner extends StatelessWidget {
  const _OwnerModeBanner({required this.c});
  final DeviceController c;

  @override
  Widget build(BuildContext context) => Panel(
        tint: LX.brand,
        padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
        child: Row(children: [
          const LiveDot(color: LX.brand, live: true, size: 7),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Owner mode', style: TextStyle(fontWeight: FontWeight.w600)),
              Text(
                'Home and apps are open · locks again in ${formatClock(c.state.maintenanceMs ~/ 1000, compact: true)}',
                style: const TextStyle(color: LX.muted, fontSize: 12.5),
              ),
            ]),
          ),
          TextButton(onPressed: c.endOwnerMode, child: const Text('Lock now')),
        ]),
      );
}

class _OwnerButton extends StatelessWidget {
  const _OwnerButton({required this.c, this.onDark = false});
  final DeviceController c;
  final bool onDark;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: double.infinity,
        child: onDark
            ? FilledButton.icon(
                onPressed: () => showOwnerPanel(context, c),
                style: FilledButton.styleFrom(minimumSize: const Size(0, 50)),
                icon: const Icon(Icons.key_rounded, size: 19),
                label: const Text('Owner unlock'),
              )
            : OutlinedButton.icon(
                onPressed: () => showOwnerPanel(context, c),
                icon: const Icon(Icons.key_outlined, size: 18, color: LX.muted),
                label: const Text('Owner'),
              ),
      );
}

// ---------------------------------------------------------------- locked (time's up / remote lock)

class _LockedScreen extends StatefulWidget {
  const _LockedScreen({required this.c});
  final DeviceController c;

  @override
  State<_LockedScreen> createState() => _LockedScreenState();
}

class _LockedScreenState extends State<_LockedScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _pulse =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 850))..repeat(reverse: true);

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.c;
    final s = c.state;
    return Scaffold(
      body: Backdrop(
        tone: Tone.danger,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(22, 12, 22, 18),
            child: Column(
              children: [
                Row(children: [
                  const AppLogo(size: 30),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(c.label, style: const TextStyle(fontWeight: FontWeight.w600), overflow: TextOverflow.ellipsis),
                  ),
                  if (s.alarmActive) _AlarmPill(pulse: _pulse),
                ]),
                const Spacer(),
                AnimatedBuilder(
                  animation: _pulse,
                  builder: (context, child) => Transform.scale(
                    scale: 1 + 0.06 * Curves.easeInOut.transform(_pulse.value),
                    child: child,
                  ),
                  child: Text(
                    'BAYAD!',
                    style: TextStyle(
                      fontSize: 86,
                      fontWeight: FontWeight.w700,
                      height: 1,
                      letterSpacing: -3.5,
                      color: Colors.white,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  s.lockReason == 'REMOTE' ? 'Gi-lock sa tag-iya ang unit.' : 'Nahuman na ang imong oras.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600, letterSpacing: -0.3),
                ),
                const SizedBox(height: 6),
                Text(
                  s.isTestSession ? 'Test mode: the auto-lock works.' : 'Pay the owner to keep using this phone.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Color(0xFFFECDD3)),
                ),
                const SizedBox(height: 26),
                Panel(
                  tint: LX.red,
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                  child: Column(children: [
                    KeyValue('Renter', s.isTestSession ? 'Owner test' : (s.renterName ?? 'Walk-in')),
                    const KeyValue('Time left', '00:00:00', color: LX.red),
                    if (!s.isTestSession && s.utang > 0) KeyValue('Utang', formatPeso(s.utang), color: LX.amber),
                  ]),
                ),
                const Spacer(),
                _OwnerButton(c: c, onDark: true),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Animated "sound bars" while the Bayad! alarm plays.
class _AlarmPill extends StatelessWidget {
  const _AlarmPill({required this.pulse});
  final Animation<double> pulse;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(99),
          border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          AnimatedBuilder(
            animation: pulse,
            builder: (context, _) => Row(children: [
              for (var i = 0; i < 4; i++)
                Container(
                  margin: const EdgeInsets.symmetric(horizontal: 1.2),
                  width: 3,
                  height: 6 + 8 * ((math.sin(pulse.value * math.pi + i * 0.9) + 1) / 2),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(2)),
                ),
            ]),
          ),
          const SizedBox(width: 8),
          const Text('Bayad, bayad!', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
        ]),
      );
}

// ---------------------------------------------------------------- paused

class _PausedScreen extends StatelessWidget {
  const _PausedScreen({required this.c});
  final DeviceController c;

  @override
  Widget build(BuildContext context) {
    final s = c.state;
    final size = math.min(280.0, MediaQuery.sizeOf(context).width - 72);
    return Scaffold(
      body: Backdrop(
        tone: Tone.warn,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
            child: Column(
              children: [
                _TopBar(c: c),
                if (s.inOwnerMode) ...[const SizedBox(height: 14), _OwnerModeBanner(c: c)],
                Expanded(
                  child: Center(
                    child: SingleChildScrollView(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        CountdownRing(
                          progress: c.progress,
                          color: LX.amber,
                          size: size,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 34),
                            child: Column(mainAxisSize: MainAxisSize.min, children: [
                              const Icon(Icons.pause_rounded, color: LX.amber, size: 26),
                              const SizedBox(height: 6),
                              const Eyebrow('Time left', color: LX.amber),
                              const SizedBox(height: 8),
                              FittedBox(
                                child: Text(
                                  formatClock(s.remainingSeconds, compact: s.isTestSession),
                                  style: const TextStyle(
                                    fontSize: 50,
                                    fontWeight: FontWeight.w400,
                                    letterSpacing: -2,
                                    height: 1,
                                    fontFeatures: LX.tabular,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 4),
                              const Text('frozen', style: TextStyle(color: LX.faint, fontSize: 12.5)),
                            ]),
                          ),
                        ),
                        const SizedBox(height: 22),
                        Text('Session paused', style: Theme.of(context).textTheme.headlineMedium),
                        const SizedBox(height: 8),
                        Text(
                          'Your ${formatClock(s.remainingSeconds, compact: s.isTestSession)} is saved. '
                          'Only the owner can resume it.',
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: LX.muted, fontSize: 15, height: 1.45),
                        ),
                        if (s.renterName != null) ...[
                          const SizedBox(height: 14),
                          Pill(s.renterName!, icon: Icons.person_outline_rounded, color: LX.muted),
                        ],
                      ]),
                    ),
                  ),
                ),
                _OwnerButton(c: c),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- owner panel

Future<void> showOwnerPanel(BuildContext context, DeviceController c) => Navigator.of(context).push(
      PageRouteBuilder<void>(
        opaque: true,
        transitionDuration: const Duration(milliseconds: 320),
        reverseTransitionDuration: const Duration(milliseconds: 220),
        pageBuilder: (_, _, _) => _OwnerPanel(c: c),
        transitionsBuilder: (_, a, _, child) {
          final curved = CurvedAnimation(parent: a, curve: Curves.easeOutCubic);
          return FadeTransition(
            opacity: curved,
            child: SlideTransition(
              position: Tween(begin: const Offset(0, 0.06), end: Offset.zero).animate(curved),
              child: child,
            ),
          );
        },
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
  bool _wrong = false;
  late int _seconds = widget.c.state.isTestSession ? 60 : 3600;
  bool _paid = true;
  int _testLeft = 0;
  Timer? _testTimer;
  bool _busy = false;
  late final AppLifecycleListener _life;

  @override
  void initState() {
    super.initState();
    // Back from Android Settings (Device admin, overlay…): refresh the checklist.
    _life = AppLifecycleListener(onResume: () => widget.c.reloadProtections());
    hasAnyOwnerPin().then((v) => mounted ? setState(() => _hasCache = v) : null);
  }

  @override
  void dispose() {
    _testTimer?.cancel();
    _life.dispose();
    super.dispose();
  }

  Future<void> _onPin(String v) async {
    setState(() {
      _pin = v;
      _wrong = false;
    });
    if (v.length >= 4 && await verifyOwnerPin(v) && mounted) {
      setState(() => _ok = true);
      widget.c.reloadProtections();
    }
  }

  Future<void> _submitPin() async {
    if (await verifyOwnerPin(_pin)) {
      setState(() => _ok = true);
      widget.c.reloadProtections();
    } else {
      setState(() {
        _wrong = true;
        _pin = '';
      });
    }
  }

  Future<void> _run(Future<void> Function() action, {bool close = true}) async {
    setState(() => _busy = true);
    try {
      await action();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (close && mounted) Navigator.of(context).pop();
  }

  void _testAlarm() {
    if (_testLeft > 0) {
      _testTimer?.cancel();
      setState(() => _testLeft = 0);
      LoyxkyAudio.stopTest();
      return;
    }
    LoyxkyAudio.testAlarm();
    setState(() => _testLeft = 5);
    _testTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() => _testLeft--);
      if (_testLeft <= 0) t.cancel();
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Backdrop(
          tone: Tone.calm,
          child: SafeArea(
            child: Column(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 8, 0),
                child: Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(_ok ? 'Owner controls' : 'Owner access', style: Theme.of(context).textTheme.titleLarge),
                      Text(widget.c.label, style: const TextStyle(color: LX.faint, fontSize: 12.5)),
                    ]),
                  ),
                  IconButton(onPressed: () => Navigator.of(context).pop(), icon: const Icon(Icons.close_rounded)),
                ]),
              ),
              Expanded(
                child: ListenableBuilder(
                  listenable: widget.c,
                  builder: (context, _) => _ok ? _controls() : _auth(),
                ),
              ),
            ]),
          ),
        ),
      );

  Widget _auth() => Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(28, 8, 28, 24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(
                _wrong ? 'Wrong PIN, try again' : "Enter one of this phone's owner PINs, or the master PIN.",
                textAlign: TextAlign.center,
                style: TextStyle(color: _wrong ? LX.red : LX.muted, height: 1.4),
              ),
              if (!_hasCache)
                const Padding(
                  padding: EdgeInsets.only(top: 12),
                  child: Well(
                    color: LX.amber,
                    child: Text(
                      'No owner PIN on this phone yet. Connect it to the internet once, or tap "Add PIN" for this '
                      'phone in the admin.',
                      style: TextStyle(color: LX.amber, fontSize: 13),
                    ),
                  ),
                ),
              const SizedBox(height: 26),
              PinPad(pin: _pin, onChanged: _onPin, error: _wrong),
              const SizedBox(height: 20),
              FilledButton(onPressed: _pin.length < 4 ? null : _submitPin, child: const Text('Unlock')),
            ]),
          ),
        ),
      );

  Widget _controls() {
    final c = widget.c;
    final s = c.state;
    final hasSession = s.sessionId != null && s.status != 'AVAILABLE';
    final locked = s.status == 'LOCKED';
    final walkIn = s.renterId == null;
    final keep = DeviceSync.leftoverToSave(s);
    final controls = <Widget>[
      if (s.status == 'ACTIVE')
        ActionRow(
          icon: Icons.pause_rounded,
          title: 'Pause',
          subtitle: 'Time stops · works offline',
          onTap: _busy ? null : () => _run(c.ownerPause),
        ),
      if (s.status == 'PAUSED')
        ActionRow(
          icon: Icons.play_arrow_rounded,
          title: 'Resume',
          subtitle: 'Time starts running again',
          onTap: _busy ? null : () => _run(c.ownerResume),
        ),
      if (s.alarmActive)
        ActionRow(
          icon: Icons.notifications_off_outlined,
          title: 'Silence alarm',
          subtitle: 'The phone stays locked',
          onTap: _busy ? null : () => _run(c.ownerSilence, close: false),
        ),
      if (s.status != 'ACTIVE')
        s.inOwnerMode
            ? ActionRow(
                icon: Icons.lock_outline_rounded,
                title: 'Lock now',
                subtitle: 'Owner mode ends in ${formatClock(s.maintenanceMs ~/ 1000, compact: true)}',
                onTap: _busy ? null : () => _run(c.endOwnerMode, close: false),
              )
            : ActionRow(
                icon: Icons.lock_open_rounded,
                title: 'Owner mode',
                subtitle: 'Use the phone for 15 minutes, then it locks',
                onTap: _busy ? null : () => _run(() => c.startOwnerMode(minutes: 15)),
              ),
      ActionRow(
        icon: _testLeft > 0 ? Icons.stop_rounded : Icons.volume_up_outlined,
        title: _testLeft > 0 ? 'Stop test · ${_testLeft}s' : 'Test alarm',
        subtitle: _testLeft > 0 ? 'Ends by itself' : '5 seconds at full volume',
        enabled: !s.alarmActive,
        chevron: false,
        onTap: _testAlarm,
      ),
      if (s.status != 'AVAILABLE')
        ActionRow(
          icon: Icons.stop_circle_outlined,
          title: 'End session',
          subtitle: keep > 0 ? 'Saves ${formatClock(keep, compact: true)} for ${s.renterName ?? 'the renter'}' : 'No extra time · the phone locks',
          destructive: true,
          onTap: _busy ? null : () => _run(c.ownerUnlockOnly),
        ),
    ];

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        if (!c.deviceOwner) _NotProtectedCard(c: c),
        if (hasSession) ...[
          const SectionTitle('Session', padding: EdgeInsets.fromLTRB(4, 10, 4, 10)),
          Panel(
            child: Column(children: [
              Row(children: [
                Expanded(
                  child: Text(
                    s.isTestSession ? 'Owner test' : (s.renterName ?? 'Walk-in'),
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600, letterSpacing: -0.2),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                StatusChip(s.status == 'LOCKED' && s.lockReason != 'REMOTE' ? 'EXPIRED' : s.status),
              ]),
              const SizedBox(height: 10),
              KeyValue('Time left', formatClock(s.remainingSeconds, compact: s.isTestSession)),
              if (!s.isTestSession && !walkIn) KeyValue('Utang', formatPeso(s.utang), color: s.utang > 0 ? LX.amber : null),
            ]),
          ),
          const SectionTitle('Add time'),
          Panel(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              DurationPicker(
                seconds: _seconds,
                onChanged: (v) => setState(() => _seconds = v),
                presets: s.isTestSession ? [('+1m', 60), ...extendPresets] : extendPresets,
                free: s.isTestSession,
              ),
              if (!s.isTestSession) ...[
                const SizedBox(height: 16),
                if (walkIn)
                  const Notice('Walk-ins pay upfront.')
                else
                  PaidToggle(paid: _paid, onChanged: (v) => setState(() => _paid = v)),
              ],
              const SizedBox(height: 16),
              FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size(0, 50)),
                onPressed: _seconds < 60 || _busy ? null : () => _run(() => c.ownerExtend(_seconds, walkIn || _paid)),
                child: Text('${locked ? 'Extend & continue' : 'Extend'} · '
                    '${formatPeso(s.isTestSession ? 0 : priceFor(_seconds))}'),
              ),
            ]),
          ),
        ],
        const SectionTitle('Controls'),
        GroupCard(indent: 50, children: controls),
        const SectionTitle('Protection'),
        _ProtectionsCard(c: c),
        if (s.status == 'AVAILABLE') ...[
          const SizedBox(height: 18),
          GroupCard(indent: 50, children: [
            ActionRow(
              // Reached only after the owner PIN above: the same credential guards sign-out.
              icon: Icons.logout_rounded,
              title: 'Sign out this phone',
              subtitle: 'It stops being a rental phone until it signs in again',
              destructive: true,
              chevron: false,
              onTap: () async {
                Navigator.of(context).pop();
                await c.signOutUnit();
              },
            ),
          ]),
        ],
      ],
    );
  }
}

/// Shown to the owner on a phone that is not Device Owner: what that means, and the partial fixes.
class _NotProtectedCard extends StatelessWidget {
  const _NotProtectedCard({required this.c});
  final DeviceController c;

  @override
  Widget build(BuildContext context) {
    final admin = c.protections['deviceAdmin'] ?? false;
    final overlay = c.protections['overlay'] ?? false;
    return Panel(
      tint: LX.amber,
      margin: const EdgeInsets.only(bottom: 4),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Row(children: [
          Icon(Icons.shield_outlined, color: LX.amber, size: 20),
          SizedBox(width: 10),
          Expanded(
            child: Text('Not fully protected', style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600)),
          ),
        ]),
        const SizedBox(height: 12),
        const Text(
          'Without Device Owner, a renter can still uninstall, factory reset or slip past the lock '
          'from the notification shade. Set it up once from a computer for the full lock.',
          style: TextStyle(color: LX.muted, fontSize: 13.5, height: 1.45),
        ),
        const SizedBox(height: 6),
        const Text(
          'Guide: docs/DEVICE_OWNER_SETUP.md',
          style: TextStyle(color: LX.faint, fontSize: 12),
        ),
        const SizedBox(height: 14),
        const Eyebrow('Turn these on now'),
        const SizedBox(height: 8),
        _FixRow(
          done: admin,
          title: 'Device admin',
          body: 'Blocks Force stop and Clear storage, and stops a plain uninstall.',
          action: 'Activate',
          onTap: NativeRental.requestDeviceAdmin,
        ),
        _FixRow(
          done: overlay,
          title: 'Display over other apps',
          body: 'Covers other apps and brings the lock screen back by itself.',
          action: 'Allow',
          onTap: NativeRental.requestOverlayPermission,
        ),
      ]),
    );
  }
}

class _FixRow extends StatelessWidget {
  const _FixRow({required this.done, required this.title, required this.body, required this.action, required this.onTap});
  final bool done;
  final String title, body, action;
  final Future<bool> Function() onTap;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(children: [
          Icon(done ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
              size: 19, color: done ? LX.emerald : LX.ghost),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
              Text(body, style: const TextStyle(color: LX.faint, fontSize: 12)),
            ]),
          ),
          const SizedBox(width: 8),
          if (done)
            const Pill('On', color: LX.emerald, dense: true)
          else
            OutlinedButton(
              style: OutlinedButton.styleFrom(minimumSize: const Size(0, 36), padding: const EdgeInsets.symmetric(horizontal: 14)),
              onPressed: () => onTap(),
              child: Text(action),
            ),
        ]),
      );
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
      _SetupStep.enter => 'Choose a new owner PIN',
      _SetupStep.confirm => 'Repeat the new PIN',
    };
    return Scaffold(
      body: Backdrop(
        tone: Tone.calm,
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(28),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 360),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Center(child: IconTile(Icons.key_outlined, size: 48)),
                    const SizedBox(height: 16),
                    Text(title, textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineMedium),
                    if (_step != _SetupStep.verify) ...[
                      const SizedBox(height: 10),
                      Center(child: Pill(widget.c.setupLabel, icon: Icons.person_outline_rounded)),
                    ],
                    const SizedBox(height: 10),
                    const Text(
                      "Requested by the owner. Any of this phone's owner PINs unlocks it when it is locked "
                      'or out of time, and is needed to sign it out.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: LX.muted, height: 1.4),
                    ),
                    const SizedBox(height: 26),
                    PinPad(pin: _pin, onChanged: (v) => setState(() => _pin = v), error: _error != null),
                    if (_error != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: LX.red)),
                      ),
                    const SizedBox(height: 18),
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
      ),
    );
  }
}

/// Anti-tamper checklist + one-tap fixes (owner only: inside the PIN-protected panel).
class _ProtectionsCard extends StatelessWidget {
  const _ProtectionsCard({required this.c});
  final DeviceController c;

  /// Lifts every policy (and Device Owner / Device Admin) so the phone can be uninstalled or reset.
  /// Needs the protection password (not an owner PIN), so staff can't remove HULAM KO!.
  Future<void> _removeProtection(BuildContext context) async {
    final removed = await showDialog<bool>(context: context, builder: (_) => const _RemoveProtectionDialog());
    if (removed == true) await c.reloadProtections();
  }

  static const _labels = {
    'deviceOwner': 'Device Owner (full lock)',
    'deviceAdmin': 'Device admin (no force stop / clear storage)',
    'overlay': 'Display over other apps',
    'uninstallBlocked': 'Uninstall blocked',
    'appsControlLocked': 'App settings locked (no clear cache / data)',
    'safeBootBlocked': 'Safe mode blocked',
    'factoryResetBlocked': 'Factory reset blocked',
    'dateTimeLocked': 'Date & time locked',
    'lockTaskAllowed': 'Silent kiosk (lock task)',
    'exactAlarms': 'Exact alarms (on time in sleep mode)',
    'batteryUnrestricted': 'Battery unrestricted',
    'dndAccess': 'Alarm rings through Do Not Disturb',
  };

  @override
  Widget build(BuildContext context) {
    final p = c.protections;
    final on = _labels.keys.where((k) => p[k] == true).length;
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            Expanded(
              child: Text('$on of ${_labels.length} on', style: const TextStyle(fontWeight: FontWeight.w600)),
            ),
            Pill(
              c.deviceOwner ? 'Device Owner' : 'Basic',
              color: c.deviceOwner ? LX.emerald : LX.amber,
              dot: true,
            ),
          ]),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: on / _labels.length,
              minHeight: 4,
              backgroundColor: Colors.white.withValues(alpha: 0.06),
              color: c.deviceOwner ? LX.emerald : LX.amber,
            ),
          ),
          const SizedBox(height: 12),
          for (final e in _labels.entries)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(children: [
                Icon(
                  p[e.key] == true ? Icons.check_rounded : Icons.remove_rounded,
                  size: 16,
                  color: p[e.key] == true ? LX.emerald : LX.ghost,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    e.value,
                    style: TextStyle(fontSize: 13.5, color: p[e.key] == true ? LX.text : LX.muted),
                  ),
                ),
              ]),
            ),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            _small('Re-apply', () => c.refreshProtections()),
            _small('Battery', NativeRental.requestBatteryExemption),
            _small('Exact alarms', NativeRental.openExactAlarmSettings),
            _small('Do Not Disturb', NativeRental.openDndAccessSettings),
          ]),
          if (!c.deviceOwner)
            const Padding(
              padding: EdgeInsets.only(top: 14),
              child: Well(
                child: SelectableText(
                  'adb shell dpm set-device-owner app.loyxky.rental/.LoyxkyDeviceAdminReceiver',
                  style: TextStyle(fontSize: 11.5, color: LX.muted, fontFamily: 'monospace'),
                ),
              ),
            ),
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => _removeProtection(context),
              icon: const Icon(Icons.no_encryption_outlined, color: LX.red, size: 18),
              label: const Text('Remove protection (to uninstall or reset)', style: TextStyle(color: LX.red, fontSize: 13)),
            ),
          ),
        ],
      ),
    );
  }

  static Widget _small(String label, Future<void> Function() onTap) => OutlinedButton(
        style: OutlinedButton.styleFrom(minimumSize: const Size(0, 36), padding: const EdgeInsets.symmetric(horizontal: 12)),
        onPressed: () => onTap(),
        child: Text(label),
      );
}

/// Step 1: the protection password. Step 2: confirm. Step 3: protection is off; offer uninstall.
class _RemoveProtectionDialog extends StatefulWidget {
  const _RemoveProtectionDialog();

  @override
  State<_RemoveProtectionDialog> createState() => _RemoveProtectionDialogState();
}

class _RemoveProtectionDialogState extends State<_RemoveProtectionDialog> {
  final _password = TextEditingController();
  bool _hasPassword = true;
  bool _verified = false;
  bool _removed = false;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    ProtectionCache.has().then((v) => mounted ? setState(() => _hasPassword = v) : null);
  }

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _check() async {
    setState(() => _error = null);
    if (await verifyProtectionPassword(_password.text)) {
      if (mounted) setState(() => _verified = true);
    } else if (mounted) {
      setState(() {
        _error = 'Wrong password.';
        _password.clear();
      });
    }
  }

  Future<void> _remove() async {
    setState(() => _busy = true);
    await NativeRental.removeHardening(releaseDeviceOwner: true);
    // Keep the kiosk out of the way while the owner uninstalls or resets.
    await NativeRental.startMaintenance(minutes: 30);
    if (mounted) {
      setState(() {
        _busy = false;
        _removed = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_removed) {
      return AlertDialog(
        title: const Text('Protection removed'),
        content: const Text(
          'HULAM KO! can now be uninstalled, and the phone can be factory reset from Settings → System → Reset. '
          'To protect this phone again later, set it up with the computer again (Device Owner setup).',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Done')),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
            onPressed: () async {
              Navigator.pop(context, true);
              await NativeRental.requestUninstall();
            },
            child: const Text('Uninstall HULAM KO!'),
          ),
        ],
      );
    }
    if (_verified) {
      return AlertDialog(
        title: const Text('Remove protection?'),
        content: const Text(
          'Uninstall, factory reset, safe mode and the kiosk lock will all be allowed again on this phone. '
          'Do this only when you are taking the phone out of rental.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: LX.redStrong, foregroundColor: Colors.white, minimumSize: const Size(0, 44)),
            onPressed: _busy ? null : _remove,
            child: Text(_busy ? 'Removing…' : 'Remove protection'),
          ),
        ],
      );
    }
    return AlertDialog(
      title: const Text('Protection password'),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(
          _hasPassword
              ? 'Enter the protection password set in the admin (Settings).'
              : 'No protection password has reached this phone yet. Enter the master PIN instead.',
          style: const TextStyle(color: LX.muted, fontSize: 13.5),
        ),
        const SizedBox(height: 14),
        PasswordField(
          controller: _password,
          autofocus: true,
          keyboardType: _hasPassword ? TextInputType.visiblePassword : TextInputType.number,
          decoration: InputDecoration(labelText: _hasPassword ? 'Protection password' : 'Master PIN'),
          onSubmitted: (_) => _check(),
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(_error!, style: const TextStyle(color: LX.red, fontSize: 12.5)),
          ),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
          onPressed: _check,
          child: const Text('Continue'),
        ),
      ],
    );
  }
}
