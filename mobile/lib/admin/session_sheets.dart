import 'package:material_ui/material_ui.dart';

import '../core/models.dart';
import '../core/pricing.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
import 'admin_actions.dart';
import 'admin_data.dart';

Future<void> runAction(BuildContext context, String label, Future<String> Function() fn) async {
  try {
    final r = await fn();
    if (context.mounted) toast(context, r == 'queued' ? '$label — saved offline, will sync.' : label);
  } catch (e) {
    if (context.mounted) toast(context, '$label failed: $e', error: true);
  }
}

Future<bool> confirmDialog(BuildContext context, String title, String body, String confirm) async =>
    await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: LX.red, foregroundColor: Colors.white, minimumSize: const Size(0, 44)),
            onPressed: () => Navigator.pop(context, true),
            child: Text(confirm),
          ),
        ],
      ),
    ) ??
    false;

Future<void> _sheet(BuildContext context, Widget child) => showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 28), child: child),
      ),
    );

class _SheetHeader extends StatelessWidget {
  const _SheetHeader(this.icon, this.title, this.sub);
  final IconData icon;
  final String title;
  final String? sub;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 18),
        child: Row(children: [
          IconTile(icon, size: 42),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: Theme.of(context).textTheme.titleLarge),
              if (sub != null) Text(sub!, style: const TextStyle(color: LX.muted, fontSize: 13)),
            ]),
          ),
        ]),
      );
}

// ---------------------------------------------------------------- Start Session

Future<void> showStartSession(BuildContext context, AdminData data, {DeviceDoc? device}) =>
    _sheet(context, _StartSession(data: data, initial: device));

class _StartSession extends StatefulWidget {
  const _StartSession({required this.data, this.initial});
  final AdminData data;
  final DeviceDoc? initial;

  @override
  State<_StartSession> createState() => _StartSessionState();
}

class _StartSessionState extends State<_StartSession> {
  late String? _deviceId = widget.initial?.id;
  String? _renterId; // null = walk-in
  int _seconds = 3600;
  bool _paid = true;
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final available = widget.data.devices.where((d) => d.status == 'AVAILABLE').toList();
    final renter = widget.data.renter(_renterId);
    final amount = priceFor(_seconds);
    final paid = renter == null ? true : _paid; // walk-ins pay upfront
    DeviceDoc? device;
    for (final d in available) {
      if (d.id == _deviceId) device = d;
    }
    device ??= available.length == 1 ? available.first : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _SheetHeader(Icons.play_arrow_rounded, 'Start session', 'The phone unlocks for the time you pick.'),
        DropdownButtonFormField<String>(
          initialValue: device?.id,
          decoration: const InputDecoration(labelText: 'Phone', prefixIcon: Icon(Icons.smartphone_rounded, size: 20)),
          dropdownColor: LX.ink800,
          borderRadius: BorderRadius.circular(16),
          items: [for (final d in available) DropdownMenuItem(value: d.id, child: Text(d.label))],
          onChanged: (v) => setState(() => _deviceId = v),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String?>(
          initialValue: _renterId,
          decoration: const InputDecoration(labelText: 'Renter', prefixIcon: Icon(Icons.person_rounded, size: 20)),
          dropdownColor: LX.ink800,
          borderRadius: BorderRadius.circular(16),
          items: [
            const DropdownMenuItem<String?>(value: null, child: Text('Walk-in (no renter)')),
            for (final r in widget.data.renters)
              DropdownMenuItem<String?>(
                value: r.id,
                child: Text(r.totalUtang > 0 ? '${r.name} — utang ${formatPeso(r.totalUtang)}' : r.name),
              ),
          ],
          onChanged: (v) => setState(() => _renterId = v),
        ),
        if (renter != null && renter.totalUtang > 0) ...[
          const SizedBox(height: 12),
          Well(
            color: LX.amber,
            child: Row(children: [
              const Icon(Icons.receipt_long_rounded, size: 18, color: LX.amber),
              const SizedBox(width: 10),
              const Expanded(child: Text('Previous balance')),
              Text(formatPeso(renter.totalUtang), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
            ]),
          ),
        ],
        const SizedBox(height: 18),
        const Eyebrow('Duration'),
        const SizedBox(height: 10),
        DurationPicker(seconds: _seconds, onChanged: (v) => setState(() => _seconds = v)),
        const SizedBox(height: 18),
        const Eyebrow('Payment'),
        const SizedBox(height: 10),
        if (renter == null)
          const Well(
            child: Text('Walk-in: paid upfront. To add to utang, pick a renter.', style: TextStyle(color: LX.muted)),
          )
        else
          PaidToggle(paid: _paid, onChanged: (v) => setState(() => _paid = v)),
        if (renter != null && !paid)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text('New utang balance: ${formatPeso(renter.totalUtang + amount)}',
                style: const TextStyle(color: LX.amber, fontWeight: FontWeight.w600)),
          ),
        const SizedBox(height: 20),
        FilledButton(
          onPressed: device == null || _seconds < 60 || _busy
              ? null
              : () async {
                  setState(() => _busy = true);
                  final nav = Navigator.of(context);
                  final d = device!;
                  await runAction(context, 'Session started on ${d.label}',
                      () => AdminActions.startSession(d, renter, _seconds, paid));
                  nav.pop();
                },
          child: Text('Start ${formatDuration(_seconds)} · ${formatPeso(amount)}'),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------- Extend / Extend & Continue

Future<void> showExtend(BuildContext context, AdminData data, DeviceDoc device) =>
    _sheet(context, _Extend(data: data, device: device));

class _Extend extends StatefulWidget {
  const _Extend({required this.data, required this.device});
  final AdminData data;
  final DeviceDoc device;

  @override
  State<_Extend> createState() => _ExtendState();
}

class _ExtendState extends State<_Extend> {
  late int _seconds = widget.device.isTestSession ? 60 : 3600;
  bool _paid = true;
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final d = widget.device;
    final wasLocked = d.needsAttention(DateTime.now());
    final renter = widget.data.renter(d.renterId);
    final walkIn = d.renterId == null;
    final paid = walkIn ? true : _paid;
    final amount = d.isTestSession ? 0.0 : priceFor(_seconds);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SheetHeader(
          Icons.more_time_rounded,
          '${wasLocked ? 'Extend & continue' : 'Extend time'} · ${d.label}',
          '${d.renterName ?? 'Walk-in'}${renter != null ? ' · utang ${formatPeso(renter.totalUtang)}' : ''}',
        ),
        DurationPicker(
          seconds: _seconds,
          onChanged: (v) => setState(() => _seconds = v),
          presets: d.isTestSession ? [('+1m', 60), ...extendPresets] : extendPresets,
          free: d.isTestSession,
        ),
        if (!d.isTestSession) ...[
          const SizedBox(height: 18),
          const Eyebrow('Payment'),
          const SizedBox(height: 10),
          if (walkIn)
            const Well(child: Text('Walk-in: paid upfront.', style: TextStyle(color: LX.muted)))
          else
            PaidToggle(paid: _paid, onChanged: (v) => setState(() => _paid = v)),
        ],
        if (wasLocked)
          const Padding(
            padding: EdgeInsets.only(top: 14),
            child: Text('The phone unlocks and the same session continues.', style: TextStyle(color: LX.brand)),
          ),
        const SizedBox(height: 20),
        FilledButton(
          onPressed: _seconds < 60 || _busy
              ? null
              : () async {
                  setState(() => _busy = true);
                  final nav = Navigator.of(context);
                  await runAction(context, '${wasLocked ? 'Extend & continue' : 'Extended'} ${d.label}',
                      () => AdminActions.extend(d, _seconds, paid, wasLocked: wasLocked));
                  nav.pop();
                },
          child: Text('${wasLocked ? 'Extend & continue' : 'Extend'} · ${formatPeso(amount)}'),
        ),
      ],
    );
  }
}
