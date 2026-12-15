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
    final sorted = [...data.devices]..sort((a, b) => _rank(a, now).compareTo(_rank(b, now)));
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
      children: [
        // ---- Locked phones FIRST ----
        if (locked.isNotEmpty) _LockedSection(data: data, devices: locked),
        const SizedBox(height: 8),
        Wrap(spacing: 10, runSpacing: 10, children: [
          _Kpi('Active', '${data.devices.where((d) => d.status == 'ACTIVE' && !d.needsAttention(now)).length}', LX.sky),
          _Kpi('Locked', '${locked.length}', LX.red),
          _Kpi('Available', '${data.devices.where((d) => d.status == 'AVAILABLE').length}', LX.emerald),
          _Kpi('Utang', formatPeso(data.outstanding), LX.amber),
        ]),
        const SizedBox(height: 14),
        FilledButton.icon(
          onPressed: () => showStartSession(context, data),
          icon: const Icon(Icons.play_arrow_rounded),
          label: const Text('Start Session'),
        ),
        const SizedBox(height: 14),
        if (!data.loading && data.devices.isEmpty)
          const Padding(
            padding: EdgeInsets.all(32),
            child: Text('No rental units yet: add one in the Devices tab.', textAlign: TextAlign.center),
          ),
        for (final d in sorted) _DeviceCard(data: data, d: d, now: now),
      ],
    );
  }
}

class _Kpi extends StatelessWidget {
  const _Kpi(this.label, this.value, this.color);
  final String label, value;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        width: (MediaQuery.of(context).size.width - 42) / 2,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: LX.ink850, borderRadius: BorderRadius.circular(16)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: const TextStyle(color: LX.muted, fontSize: 12)),
          const SizedBox(height: 4),
          Text(value, style: TextStyle(color: color, fontSize: 22, fontWeight: FontWeight.w900)),
        ]),
      );
}

class _LockedSection extends StatelessWidget {
  const _LockedSection({required this.data, required this.devices});
  final AdminData data;
  final List<DeviceDoc> devices;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: LX.red.withValues(alpha: 0.5)),
          gradient: LinearGradient(colors: [LX.red.withValues(alpha: 0.18), LX.red.withValues(alpha: 0.04)]),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              const Icon(Icons.campaign_rounded, color: LX.red),
              const SizedBox(width: 8),
              Text('Locked / Expired Units (${devices.length})',
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: Color(0xFFFECACA))),
            ]),
            const SizedBox(height: 10),
            for (final d in devices)
              Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: LX.ink900, borderRadius: BorderRadius.circular(16)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(d.label, style: const TextStyle(fontWeight: FontWeight.w800)),
                        Text(
                          '${d.renterName ?? 'No renter'}${d.isTestSession ? ' · TEST' : ''}',
                          style: const TextStyle(color: LX.muted, fontSize: 12),
                        ),
                      ]),
                    ),
                    StatusChip(d.lockReason == 'REMOTE' ? 'LOCKED' : 'EXPIRED'),
                  ]),
                  if (d.status == 'ACTIVE')
                    const Padding(
                      padding: EdgeInsets.only(top: 6),
                      child: Text('Time is up: the phone locked itself offline and will sync later.',
                          style: TextStyle(color: LX.amber, fontSize: 12)),
                    ),
                  const SizedBox(height: 8),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    if (d.sessionId != null)
                      FilledButton.icon(
                        onPressed: () => showExtend(context, data, d),
                        icon: const Icon(Icons.more_time_rounded, size: 18),
                        label: const Text('Extend & Continue'),
                      ),
                    OutlinedButton.icon(
                      onPressed: () => _unlockOnly(context, d),
                      icon: const Icon(Icons.lock_open_rounded, size: 18),
                      label: const Text('Unlock Only'),
                    ),
                    if (d.alarmActive || d.status == 'ACTIVE')
                      FilledButton.icon(
                        style: FilledButton.styleFrom(backgroundColor: LX.amber),
                        onPressed: () => runAction(context, 'Alarm silenced', () => AdminActions.silence(d)),
                        icon: const Icon(Icons.notifications_off_rounded, size: 18),
                        label: const Text('Silence Alarm'),
                      ),
                  ]),
                ]),
              ),
          ],
        ),
      );
}

Future<void> _unlockOnly(BuildContext context, DeviceDoc d) async {
  if (await confirmDialog(context, 'Unlock Only (End Session)?',
      '${d.label} unlocks with no additional time. The session ends and the phone becomes Available.', 'Unlock & End')) {
    if (context.mounted) await runAction(context, '${d.label} unlocked', () => AdminActions.unlockOnly(d));
  }
}

Future<void> _lock(BuildContext context, DeviceDoc d) async {
  if (await confirmDialog(context, 'Remote lock?',
      '${d.label} locks now and plays the max-volume "Bayad, bayad, bayad, bayad!" alarm.', 'Lock Now')) {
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
    final attention = d.needsAttention(now);
    final utang = data.renter(d.renterId)?.totalUtang ?? 0;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Flexible(child: Text(d.label, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
                    if (d.isTestSession && d.status != 'AVAILABLE')
                      const Padding(
                        padding: EdgeInsets.only(left: 6),
                        child: Text('TEST', style: TextStyle(color: LX.fuchsia, fontWeight: FontWeight.w900, fontSize: 11)),
                      ),
                  ]),
                  Text(d.model.isEmpty ? d.email : d.model, style: const TextStyle(color: LX.faint, fontSize: 12)),
                ]),
              ),
              StatusChip(d.statusLabel(now)),
            ]),
            const SizedBox(height: 10),
            Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text(
                formatClock(rem, compact: d.isTestSession),
                style: TextStyle(
                  fontSize: 30,
                  fontWeight: FontWeight.w900,
                  fontFeatures: const [FontFeature.tabularFigures()],
                  color: attention ? LX.red : (d.status == 'AVAILABLE' ? LX.faint : Colors.white),
                ),
              ),
              const Spacer(),
              if (d.status != 'AVAILABLE' && d.renterName != null)
                Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Text(d.renterName!, style: const TextStyle(fontWeight: FontWeight.w700)),
                  if (!d.isTestSession)
                    Text('Utang ${formatPeso(utang)}', style: TextStyle(fontSize: 12, color: utang > 0 ? LX.amber : LX.faint)),
                ]),
            ]),
            if (d.hasPendingCommand)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text('⏳ ${d.lastCommandType} waiting for the phone (offline?)',
                    style: const TextStyle(color: LX.amber, fontSize: 12)),
              ),
            if (d.platform == 'android' && !d.deviceOwner)
              const Text('⚠ Not Device Owner: soft enforcement only', style: TextStyle(color: LX.amber, fontSize: 12)),
            const SizedBox(height: 10),
            Wrap(spacing: 8, runSpacing: 8, children: _actions(context, attention)),
          ],
        ),
      ),
    );
  }

  List<Widget> _actions(BuildContext context, bool attention) {
    Widget btn(IconData i, String l, VoidCallback f, {bool primary = false}) => primary
        ? FilledButton.icon(onPressed: f, icon: Icon(i, size: 18), label: Text(l))
        : OutlinedButton.icon(onPressed: f, icon: Icon(i, size: 18), label: Text(l));
    if (attention) {
      return [
        if (d.sessionId != null) btn(Icons.more_time_rounded, 'Extend & Continue', () => showExtend(context, data, d), primary: true),
        btn(Icons.lock_open_rounded, 'Unlock Only', () => _unlockOnly(context, d)),
        if (d.alarmActive)
          btn(Icons.notifications_off_rounded, 'Silence', () => runAction(context, 'Alarm silenced', () => AdminActions.silence(d))),
      ];
    }
    switch (d.status) {
      case 'AVAILABLE':
        return [
          btn(Icons.play_arrow_rounded, 'Start Session', () => showStartSession(context, data, device: d), primary: true),
          btn(Icons.science_rounded, 'Test Unit - 1 Min',
              () => runAction(context, 'Test session started on ${d.label}', () => AdminActions.startTest(d))),
          btn(Icons.volume_up_rounded, 'Test Alarm',
              () => runAction(context, 'Test alarm sent', () => AdminActions.testAlarm(d))),
          btn(Icons.lock_rounded, 'Lock', () => _lock(context, d)),
        ];
      case 'ACTIVE':
        return [
          btn(Icons.more_time_rounded, 'Extend', () => showExtend(context, data, d), primary: true),
          btn(Icons.pause_rounded, 'Pause', () => runAction(context, '${d.label} paused', () => AdminActions.pause(d))),
          btn(Icons.lock_rounded, 'Lock', () => _lock(context, d)),
          btn(Icons.lock_open_rounded, 'Unlock Only', () => _unlockOnly(context, d)),
        ];
      case 'PAUSED':
        return [
          btn(Icons.play_arrow_rounded, 'Resume', () => runAction(context, '${d.label} resumed', () => AdminActions.resume(d)),
              primary: true),
          btn(Icons.more_time_rounded, 'Extend', () => showExtend(context, data, d)),
          btn(Icons.lock_open_rounded, 'Unlock Only', () => _unlockOnly(context, d)),
        ];
    }
    return const [];
  }
}
