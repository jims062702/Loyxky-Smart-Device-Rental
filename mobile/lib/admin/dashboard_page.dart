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
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 110),
      children: [
        // ---- Locked phones FIRST ----
        if (locked.isNotEmpty) ...[
          _LockedSection(data: data, devices: locked),
          const SizedBox(height: 14),
        ],
        Row(children: [
          Expanded(child: _Kpi(Icons.timelapse_rounded, 'Active', '$active', LX.brand)),
          const SizedBox(width: 10),
          Expanded(child: _Kpi(Icons.lock_rounded, 'Locked', '${locked.length}', LX.red)),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: _Kpi(Icons.check_circle_outline_rounded, 'Available', '$available', LX.emerald)),
          const SizedBox(width: 10),
          Expanded(child: _Kpi(Icons.receipt_long_rounded, 'Utang', formatPeso(data.outstanding), LX.amber)),
        ]),
        const SizedBox(height: 14),
        FilledButton.icon(
          style: FilledButton.styleFrom(minimumSize: const Size(0, 56)),
          onPressed: available == 0 ? null : () => showStartSession(context, data),
          icon: const Icon(Icons.play_arrow_rounded),
          label: Text(available == 0 ? 'No phone available' : 'Start session'),
        ),
        SectionTitle('Phones', trailing: Text('${data.devices.length}', style: const TextStyle(color: LX.faint))),
        if (!data.loading && data.devices.isEmpty)
          const Panel(
            child: Text('No rental phones yet: add one in the Devices tab.', textAlign: TextAlign.center, style: TextStyle(color: LX.muted)),
          ),
        for (final d in sorted) _DeviceCard(data: data, d: d, now: now),
      ],
    );
  }
}

class _Kpi extends StatelessWidget {
  const _Kpi(this.icon, this.label, this.value, this.color);
  final IconData icon;
  final String label, value;
  final Color color;

  @override
  Widget build(BuildContext context) => Panel(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
        radius: 20,
        child: Row(children: [
          IconTile(icon, color: color, size: 38),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: const TextStyle(color: LX.muted, fontSize: 12.5)),
              const SizedBox(height: 2),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  value,
                  style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w700, fontFeatures: LX.tabular, letterSpacing: -0.3),
                ),
              ),
            ]),
          ),
        ]),
      );
}

class _LockedSection extends StatelessWidget {
  const _LockedSection({required this.data, required this.devices});
  final AdminData data;
  final List<DeviceDoc> devices;

  @override
  Widget build(BuildContext context) => Panel(
        tint: LX.red,
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              const IconTile(Icons.campaign_rounded, color: LX.red, size: 36),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Needs you now (${devices.length})',
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Color(0xFFFFE4E6))),
                  const Text('Locked or out of time', style: TextStyle(color: Color(0xFFFDA4AF), fontSize: 12.5)),
                ]),
              ),
            ]),
            const SizedBox(height: 12),
            for (final d in devices)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Well(
                  color: LX.red,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Row(children: [
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(d.label, style: const TextStyle(fontWeight: FontWeight.w600)),
                          Text(
                            '${d.renterName ?? 'Walk-in'}${d.isTestSession ? ' · test' : ''}',
                            style: const TextStyle(color: LX.muted, fontSize: 12.5),
                          ),
                        ]),
                      ),
                      StatusChip(d.lockReason == 'REMOTE' ? 'LOCKED' : 'EXPIRED'),
                    ]),
                    if (d.status == 'ACTIVE')
                      const Padding(
                        padding: EdgeInsets.only(top: 6),
                        child: Text('Time is up: the phone locked itself and will sync when online.',
                            style: TextStyle(color: LX.amber, fontSize: 12)),
                      ),
                    const SizedBox(height: 12),
                    Row(children: [
                      if (d.sessionId != null) ...[
                        Expanded(
                          child: FilledButton(
                            style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
                            onPressed: () => showExtend(context, data, d),
                            child: const Text('Extend', maxLines: 1),
                          ),
                        ),
                        const SizedBox(width: 8),
                      ],
                      Expanded(
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)),
                          onPressed: () => _unlockOnly(context, d),
                          child: const Text('End session'),
                        ),
                      ),
                      if (d.alarmActive) ...[
                        const SizedBox(width: 8),
                        IconButton.filled(
                          style: IconButton.styleFrom(backgroundColor: LX.amber, foregroundColor: LX.ink950),
                          tooltip: 'Silence alarm',
                          onPressed: () => runAction(context, 'Alarm silenced', () => AdminActions.silence(d)),
                          icon: const Icon(Icons.notifications_off_rounded),
                        ),
                      ],
                    ]),
                  ]),
                ),
              ),
          ],
        ),
      );
}

Future<void> _unlockOnly(BuildContext context, DeviceDoc d) async {
  if (await confirmDialog(context, 'End the session?',
      '${d.label} gets no extra time. The session ends and the phone locks until the next rental.', 'End session')) {
    if (context.mounted) await runAction(context, '${d.label}: session ended', () => AdminActions.unlockOnly(d));
  }
}

Future<void> _lock(BuildContext context, DeviceDoc d) async {
  if (await confirmDialog(context, 'Lock this phone now?',
      '${d.label} locks right away and plays the max-volume "Bayad, bayad, bayad, bayad!" alarm.', 'Lock now')) {
    if (context.mounted) await runAction(context, 'Lock sent to ${d.label}', () => AdminActions.remoteLock(d));
  }
}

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
    final color = statusColor(d.statusLabel(now));
    return Panel(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            IconTile(Icons.smartphone_rounded, color: color, size: 38),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Flexible(
                    child: Text(d.label, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15.5), overflow: TextOverflow.ellipsis),
                  ),
                  if (d.isTestSession && !available) ...[
                    const SizedBox(width: 6),
                    const Pill('TEST', color: LX.fuchsia, dense: true),
                  ],
                ]),
                Text(d.model.isEmpty ? d.email : d.model,
                    style: const TextStyle(color: LX.faint, fontSize: 12), overflow: TextOverflow.ellipsis),
              ]),
            ),
            StatusChip(d.statusLabel(now)),
          ]),
          const SizedBox(height: 14),
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(
              available ? '—' : formatClock(rem, compact: d.isTestSession),
              style: TextStyle(
                fontSize: 32,
                fontWeight: FontWeight.w300,
                letterSpacing: -0.8,
                fontFeatures: LX.tabular,
                color: available ? LX.faint : (d.status == 'PAUSED' ? LX.amber : LX.text),
              ),
            ),
            if (d.status == 'PAUSED')
              const Padding(
                padding: EdgeInsets.only(left: 8, bottom: 7),
                child: Text('paused', style: TextStyle(color: LX.amber, fontSize: 12.5)),
              ),
            const Spacer(),
            if (!available)
              Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text(d.renterName ?? 'Walk-in', style: const TextStyle(fontWeight: FontWeight.w600)),
                if (!d.isTestSession && d.renterId != null)
                  Text('Utang ${formatPeso(utang)}', style: TextStyle(fontSize: 12, color: utang > 0 ? LX.amber : LX.faint)),
              ]),
          ]),
          if (d.hasPendingCommand)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Pill('${d.lastCommandType} waiting for the phone (offline?)', color: LX.amber, icon: Icons.schedule_rounded, dense: true),
            ),
          if (d.platform == 'android' && !d.deviceOwner)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Pill('Not Device Owner: basic lock only', color: LX.amber, icon: Icons.gpp_maybe_rounded, dense: true),
            ),
          const SizedBox(height: 14),
          _Actions(data: data, d: d),
        ],
      ),
    );
  }
}

class _Actions extends StatelessWidget {
  const _Actions({required this.data, required this.d});
  final AdminData data;
  final DeviceDoc d;

  @override
  Widget build(BuildContext context) {
    Widget primary(String l, VoidCallback f) => Expanded(
          child: FilledButton(style: FilledButton.styleFrom(minimumSize: const Size(0, 44)), onPressed: f, child: Text(l)),
        );
    Widget secondary(String l, VoidCallback f) => Expanded(
          child: OutlinedButton(style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)), onPressed: f, child: Text(l)),
        );
    Widget more(List<(IconData, String, VoidCallback)> items) => PopupMenuButton<int>(
          tooltip: 'More',
          color: LX.ink800,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: LX.line)),
          onSelected: (i) => items[i].$3(),
          itemBuilder: (_) => [
            for (var i = 0; i < items.length; i++)
              PopupMenuItem(
                value: i,
                child: Row(children: [Icon(items[i].$1, size: 18, color: LX.muted), const SizedBox(width: 10), Text(items[i].$2)]),
              ),
          ],
          child: Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.03),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: LX.lineStrong),
            ),
            child: const Icon(Icons.more_horiz_rounded, color: LX.muted),
          ),
        );
    const gap = SizedBox(width: 8);
    switch (d.status) {
      case 'AVAILABLE':
        return Row(children: [
          primary('Start session', () => showStartSession(context, data, device: d)),
          gap,
          secondary('Test · 1 min', () => runAction(context, 'Test session started on ${d.label}', () => AdminActions.startTest(d))),
          gap,
          more([
            (Icons.volume_up_rounded, 'Test alarm (5 s)', () => runAction(context, 'Test alarm sent', () => AdminActions.testAlarm(d))),
            (Icons.lock_rounded, 'Lock now', () => _lock(context, d)),
          ]),
        ]);
      case 'ACTIVE':
        return Row(children: [
          primary('Extend', () => showExtend(context, data, d)),
          gap,
          secondary('Pause', () => runAction(context, '${d.label} paused', () => AdminActions.pause(d))),
          gap,
          more([
            (Icons.lock_rounded, 'Lock now', () => _lock(context, d)),
            (Icons.stop_circle_outlined, 'End session', () => _unlockOnly(context, d)),
          ]),
        ]);
      case 'PAUSED':
        return Row(children: [
          primary('Resume', () => runAction(context, '${d.label} resumed', () => AdminActions.resume(d))),
          gap,
          secondary('Extend', () => showExtend(context, data, d)),
          gap,
          more([(Icons.stop_circle_outlined, 'End session', () => _unlockOnly(context, d))]),
        ]);
    }
    return const SizedBox.shrink();
  }
}
