import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/models.dart';
import '../core/pricing.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
import 'admin_actions.dart';
import 'admin_data.dart';
import 'session_sheets.dart';

class DashboardPage extends StatefulWidget {
  const DashboardPage({super.key, required this.data});
  final AdminData data;

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  // Local display clock only: never written anywhere.
  late final Timer _t = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));

  @override
  void dispose() {
    _t.cancel();
    super.dispose();
  }

  int _rank(DeviceDoc d, DateTime now) =>
      d.needsAttention(now) ? 0 : (d.status == 'ACTIVE' ? 1 : d.status == 'PAUSED' ? 2 : 3);

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final now = DateTime.now();
    final locked = data.devices.where((d) => d.needsAttention(now)).toList();
    final sorted = [...data.devices.where((d) => !d.needsAttention(now))]
      ..sort((a, b) => _rank(a, now).compareTo(_rank(b, now)));
    final active = data.devices.where((d) => d.status == 'ACTIVE' && !d.needsAttention(now)).length;
    final available = data.devices.where((d) => d.status == 'AVAILABLE').length;
    final n = data.devices.length;
    return ListView(
      padding: pagePadding,
      children: [
        PageHeader(
          'Dashboard',
          sub: data.loading ? 'Loading…' : '$n ${n == 1 ? 'phone' : 'phones'} · $active in use · $available free',
        ),
        // ---- Locked phones FIRST ----
        if (locked.isNotEmpty) ...[
          _LockedSection(data: data, devices: locked),
          const SizedBox(height: 12),
        ],
        _Overview(active: active, locked: locked.length, available: available, utang: data.outstanding),
        const SizedBox(height: 12),
        FilledButton.icon(
          style: FilledButton.styleFrom(minimumSize: const Size(0, 50)),
          onPressed: available == 0 ? null : () => showStartSession(context, data),
          icon: const Icon(Icons.play_arrow_rounded, size: 20),
          label: Text(available == 0 ? 'No phone available' : 'Start session'),
        ),
        SectionTitle('Phones', trailing: Count(n)),
        if (!data.loading && data.devices.isEmpty)
          const Panel(
            padding: EdgeInsets.symmetric(horizontal: 20, vertical: 28),
            child: Column(children: [
              Text('No rental phones yet', style: TextStyle(fontWeight: FontWeight.w600)),
              SizedBox(height: 4),
              Text('Add one in the Devices tab.', style: TextStyle(color: LX.muted, fontSize: 13)),
            ]),
          ),
        for (final d in sorted) _DeviceCard(data: data, d: d, now: now),
      ],
    );
  }
}

/// Four numbers in one card, split by hairlines.
class _Overview extends StatelessWidget {
  const _Overview({required this.active, required this.locked, required this.available, required this.utang});
  final int active, locked, available;
  final double utang;

  @override
  Widget build(BuildContext context) {
    Widget cell(String label, String value, Color dot, {Color? valueColor, bool live = false}) => Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 12, 15),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                LiveDot(color: dot, live: live),
                const SizedBox(width: 8),
                Text(label, style: const TextStyle(color: LX.muted, fontSize: 12.5)),
              ]),
              const SizedBox(height: 8),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  value,
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.7,
                    height: 1.1,
                    fontFeatures: LX.tabular,
                    color: valueColor ?? LX.text,
                  ),
                ),
              ),
            ]),
          ),
        );
    Widget vline() => VerticalDivider(width: 1, thickness: 1, color: LX.line);
    return Panel(
      padding: EdgeInsets.zero,
      child: Column(children: [
        IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            cell('In use', '$active', LX.sky, live: active > 0),
            vline(),
            cell('Locked', '$locked', LX.red, live: locked > 0, valueColor: locked > 0 ? LX.red : null),
          ]),
        ),
        const Divider(height: 1),
        IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            cell('Available', '$available', LX.emerald),
            vline(),
            cell('Utang', formatPeso(utang), LX.amber, valueColor: utang > 0 ? LX.amber : null),
          ]),
        ),
      ]),
    );
  }
}

class _LockedSection extends StatelessWidget {
  const _LockedSection({required this.data, required this.devices});
  final AdminData data;
  final List<DeviceDoc> devices;

  @override
  Widget build(BuildContext context) => Panel(
        tint: LX.red,
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              const LiveDot(color: LX.red, live: true, size: 7),
              const SizedBox(width: 10),
              const Expanded(child: Text('Needs you now', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600))),
              Count(devices.length),
            ]),
            const Padding(
              padding: EdgeInsets.only(left: 17, top: 2),
              child: Text('Locked or out of time', style: TextStyle(color: LX.muted, fontSize: 12.5)),
            ),
            for (final d in devices) ...[
              const SizedBox(height: 12),
              Well(
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(d.label, style: const TextStyle(fontWeight: FontWeight.w600), overflow: TextOverflow.ellipsis),
                        const SizedBox(height: 2),
                        Text(
                          '${d.renterName ?? 'Walk-in'}${d.isTestSession ? ' · test' : ''}',
                          style: const TextStyle(color: LX.muted, fontSize: 12.5),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ]),
                    ),
                    const SizedBox(width: 8),
                    StatusChip(d.lockReason == 'REMOTE' ? 'LOCKED' : 'EXPIRED'),
                  ]),
                  if (d.status == 'ACTIVE') ...[
                    const SizedBox(height: 10),
                    const Notice('Time is up. The phone locked itself and syncs when it is online.',
                        icon: Icons.schedule_rounded, color: LX.amber),
                  ],
                  const SizedBox(height: 12),
                  Row(children: [
                    if (d.sessionId != null) ...[
                      Expanded(child: _Btn.primary('Extend', () => showExtend(context, data, d))),
                      const SizedBox(width: 8),
                    ],
                    Expanded(child: _Btn.secondary('End session', () => endSession(context, d))),
                    if (d.alarmActive) ...[
                      const SizedBox(width: 8),
                      _IconBtn(
                        icon: Icons.notifications_off_outlined,
                        tooltip: 'Silence alarm',
                        onTap: () => runAction(context, 'Alarm silenced', () => AdminActions.silence(d)),
                      ),
                    ],
                  ]),
                ]),
              ),
            ],
          ],
        ),
      );
}

Future<void> _lock(BuildContext context, DeviceDoc d) async {
  if (await confirmDialog(context, 'Lock ${d.label} now?',
      'It locks right away and the alarm plays at full volume until you silence it.', 'Lock now')) {
    if (context.mounted) await runAction(context, 'Lock sent to ${d.label}', () => AdminActions.remoteLock(d));
  }
}

/// Readable names for the commands a phone has not picked up yet.
String commandText(String? type) => switch (type) {
      'START' => 'Start session',
      'EXTEND' => 'Extend',
      'PAUSE' => 'Pause',
      'RESUME' => 'Resume',
      'LOCK' => 'Lock',
      'SILENCE' => 'Silence alarm',
      'TEST_ALARM' => 'Test alarm',
      'UNLOCK_END' => 'End session',
      final String t when t.isNotEmpty => t[0] + t.substring(1).toLowerCase().replaceAll('_', ' '),
      _ => 'A command',
    };

class _DeviceCard extends StatelessWidget {
  const _DeviceCard({required this.data, required this.d, required this.now});
  final AdminData data;
  final DeviceDoc d;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final rem = d.liveRemaining(now);
    final utang = data.renter(d.renterId)?.totalUtang ?? 0;
    final available = d.status == 'AVAILABLE';
    final paused = d.status == 'PAUSED';
    final sub = d.model.isNotEmpty && d.model != d.label ? d.model : d.email;
    final notices = <Widget>[
      if (d.hasPendingCommand)
        Notice('${commandText(d.lastCommandType)} is waiting for the phone. It may be offline.',
            icon: Icons.schedule_rounded, color: LX.amber),
      if (d.platform == 'android' && !d.deviceOwner)
        const Notice('Basic lock only: this phone is not set up as Device Owner.',
            icon: Icons.shield_outlined, color: LX.amber),
    ];
    return Panel(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Flexible(
                    child: Text(d.label,
                        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15.5, letterSpacing: -0.2),
                        overflow: TextOverflow.ellipsis),
                  ),
                  if (d.isTestSession && !available) ...[
                    const SizedBox(width: 8),
                    const Pill('Test', dense: true),
                  ],
                ]),
                if (sub.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(sub, style: const TextStyle(color: LX.faint, fontSize: 12.5), overflow: TextOverflow.ellipsis),
                ],
              ]),
            ),
            const SizedBox(width: 10),
            StatusChip(d.statusLabel(now)),
          ]),
          const SizedBox(height: 14),
          if (available)
            const Text('Ready for the next renter.', style: TextStyle(color: LX.muted, fontSize: 13.5))
          else
            Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(
                  formatClock(rem, compact: d.isTestSession),
                  style: TextStyle(
                    fontSize: 32,
                    fontWeight: FontWeight.w500,
                    letterSpacing: -1.2,
                    height: 1,
                    fontFeatures: LX.tabular,
                    color: paused ? LX.amber : LX.text,
                  ),
                ),
                const SizedBox(height: 5),
                Text(paused ? 'Paused · time frozen' : 'Time left',
                    style: const TextStyle(color: LX.faint, fontSize: 12)),
              ]),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Text(d.renterName ?? 'Walk-in',
                      style: const TextStyle(fontWeight: FontWeight.w500), overflow: TextOverflow.ellipsis),
                  if (!d.isTestSession && d.renterId != null) ...[
                    const SizedBox(height: 3),
                    Text(utang > 0 ? 'Utang ${formatPeso(utang)}' : 'No utang',
                        style: TextStyle(fontSize: 12.5, color: utang > 0 ? LX.amber : LX.faint, fontFeatures: LX.tabular)),
                  ],
                ]),
              ),
            ]),
          for (final n in notices) ...[const SizedBox(height: 10), n],
          const SizedBox(height: 16),
          _Actions(data: data, d: d),
        ],
      ),
    );
  }
}

/// Card-sized buttons that never wrap their label.
class _Btn extends StatelessWidget {
  const _Btn.primary(this.label, this.onTap) : primary = true;
  const _Btn.secondary(this.label, this.onTap) : primary = false;
  final String label;
  final VoidCallback onTap;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final text = FittedBox(fit: BoxFit.scaleDown, child: Text(label, maxLines: 1));
    const pad = EdgeInsets.symmetric(horizontal: 10);
    return primary
        ? FilledButton(style: FilledButton.styleFrom(minimumSize: const Size(0, 44), padding: pad), onPressed: onTap, child: text)
        : OutlinedButton(style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44), padding: pad), onPressed: onTap, child: text);
  }
}

class _IconBtn extends StatelessWidget {
  const _IconBtn({required this.icon, required this.tooltip, required this.onTap});
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 44,
        height: 44,
        child: OutlinedButton(
          style: OutlinedButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(44, 44)),
          onPressed: onTap,
          child: Tooltip(message: tooltip, child: Icon(icon, size: 19, color: LX.soft)),
        ),
      );
}

class _Actions extends StatelessWidget {
  const _Actions({required this.data, required this.d});
  final AdminData data;
  final DeviceDoc d;

  @override
  Widget build(BuildContext context) {
    Widget more(List<(IconData, String, VoidCallback)> items) => PopupMenuButton<int>(
          tooltip: 'More',
          position: PopupMenuPosition.under,
          onSelected: (i) => items[i].$3(),
          itemBuilder: (_) => [
            for (var i = 0; i < items.length; i++)
              PopupMenuItem(
                value: i,
                height: 44,
                child: Row(children: [
                  Icon(items[i].$1, size: 18, color: LX.muted),
                  const SizedBox(width: 12),
                  Text(items[i].$2),
                ]),
              ),
          ],
          child: Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: LX.fill,
              borderRadius: BorderRadius.circular(LX.rControl),
              border: Border.all(color: Colors.white.withValues(alpha: 0.09)),
            ),
            child: const Icon(Icons.more_horiz_rounded, color: LX.soft, size: 20),
          ),
        );
    Widget row(Widget a, Widget b, Widget c) => Row(children: [
          Expanded(flex: 11, child: a),
          const SizedBox(width: 8),
          Expanded(flex: 9, child: b),
          const SizedBox(width: 8),
          c,
        ]);
    switch (d.status) {
      case 'AVAILABLE':
        return row(
          _Btn.primary('Start session', () => showStartSession(context, data, device: d)),
          _Btn.secondary('Test 1 min', () => runAction(context, 'Test session started on ${d.label}', () => AdminActions.startTest(d))),
          more([
            (Icons.volume_up_outlined, 'Test alarm (5 s)', () => runAction(context, 'Test alarm sent', () => AdminActions.testAlarm(d))),
            (Icons.lock_outline_rounded, 'Lock now', () => _lock(context, d)),
          ]),
        );
      case 'ACTIVE':
        return row(
          _Btn.primary('Extend', () => showExtend(context, data, d)),
          _Btn.secondary('Pause', () => runAction(context, '${d.label} paused', () => AdminActions.pause(d))),
          more([
            (Icons.lock_outline_rounded, 'Lock now', () => _lock(context, d)),
            (Icons.stop_circle_outlined, 'End session', () => endSession(context, d)),
          ]),
        );
      case 'PAUSED':
        return row(
          _Btn.primary('Resume', () => runAction(context, '${d.label} resumed', () => AdminActions.resume(d))),
          _Btn.secondary('Extend', () => showExtend(context, data, d)),
          more([(Icons.stop_circle_outlined, 'End session', () => endSession(context, d))]),
        );
    }
    return const SizedBox.shrink();
  }
}
