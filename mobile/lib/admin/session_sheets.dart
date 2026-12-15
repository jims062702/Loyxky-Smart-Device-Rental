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
        backgroundColor: LX.ink850,
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: LX.red, foregroundColor: Colors.white),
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
      backgroundColor: LX.ink850,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(20, 20, 20, 32), child: child),
      ),
    );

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
  String? _renterId;
  int _seconds = 3600;
  bool _paid = true;
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final available = widget.data.devices.where((d) => d.status == 'AVAILABLE').toList();
    final renter = widget.data.renter(_renterId);
    final amount = priceFor(_seconds);
    DeviceDoc? device;
    for (final d in available) {
      if (d.id == _deviceId) device = d;
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('Start Session', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
        const SizedBox(height: 16),
        DropdownButtonFormField<String>(
          initialValue: device?.id,
          decoration: const InputDecoration(labelText: 'Device'),
          items: [for (final d in available) DropdownMenuItem(value: d.id, child: Text(d.label))],
          onChanged: (v) => setState(() => _deviceId = v),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          initialValue: _renterId,
          decoration: const InputDecoration(labelText: 'Renter'),
          items: [
            for (final r in widget.data.renters)
              DropdownMenuItem(
                value: r.id,
                child: Text(r.totalUtang > 0 ? '${r.name} — utang ${formatPeso(r.totalUtang)}' : r.name),
              ),
          ],
          onChanged: (v) => setState(() => _renterId = v),
        ),
        if (renter != null) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: (renter.totalUtang > 0 ? LX.amber : LX.emerald).withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(children: [
              const Icon(Icons.account_balance_wallet_rounded, size: 18),
              const SizedBox(width: 8),
              const Expanded(child: Text('Previous Balance (total_utang)')),
              Text(formatPeso(renter.totalUtang), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
            ]),
          ),
        ],
        const SizedBox(height: 16),
        DurationPicker(seconds: _seconds, onChanged: (v) => setState(() => _seconds = v)),
        const SizedBox(height: 16),
        PaidToggle(paid: _paid, onChanged: (v) => setState(() => _paid = v)),
        if (renter != null && !_paid)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text('New utang balance: ${formatPeso(renter.totalUtang + amount)}',
                style: const TextStyle(color: LX.amber, fontWeight: FontWeight.w700)),
          ),
        const SizedBox(height: 18),
        FilledButton(
          onPressed: device == null || renter == null || _seconds < 60 || _busy
              ? null
              : () async {
                  setState(() => _busy = true);
                  final nav = Navigator.of(context);
                  await runAction(context, 'Session started on ${device!.label}',
                      () => AdminActions.startSession(device!, renter, _seconds, _paid));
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
    final amount = d.isTestSession ? 0.0 : priceFor(_seconds);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('${wasLocked ? 'Extend & Continue' : 'Extend Time'} — ${d.label}',
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
        const SizedBox(height: 6),
        Text('${d.renterName ?? ''}${renter != null ? ' · utang ${formatPeso(renter.totalUtang)}' : ''}',
            style: const TextStyle(color: LX.muted)),
        const SizedBox(height: 16),
        DurationPicker(
          seconds: _seconds,
          onChanged: (v) => setState(() => _seconds = v),
          presets: d.isTestSession ? [('+1m', 60), ...extendPresets] : extendPresets,
          free: d.isTestSession,
        ),
        if (!d.isTestSession) ...[
          const SizedBox(height: 16),
          PaidToggle(paid: _paid, onChanged: (v) => setState(() => _paid = v)),
        ],
        if (wasLocked)
          const Padding(
            padding: EdgeInsets.only(top: 12),
            child: Text('The phone unlocks and the same renter session continues.', style: TextStyle(color: LX.sky)),
          ),
        const SizedBox(height: 18),
        FilledButton(
          onPressed: _seconds < 60 || _busy
              ? null
              : () async {
                  setState(() => _busy = true);
                  final nav = Navigator.of(context);
                  await runAction(context, '${wasLocked ? 'Extend & Continue' : 'Extended'} ${d.label}',
                      () => AdminActions.extend(d, _seconds, _paid, wasLocked: wasLocked));
                  nav.pop();
                },
          child: Text('${wasLocked ? 'Extend & Continue' : 'Extend'} · ${formatPeso(amount)}'),
        ),
      ],
    );
  }
}
