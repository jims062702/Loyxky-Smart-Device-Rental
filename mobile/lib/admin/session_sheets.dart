import 'package:material_ui/material_ui.dart';

import '../core/models.dart';
import '../core/pricing.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
import 'admin_actions.dart';
import 'admin_data.dart';

/// Runs an admin action and reports it at once (saves never wait for the server; see AdminActions).
Future<void> runAction(BuildContext context, String label, Future<String> Function() fn) async {
  try {
    final r = await AdminActions.labeled(label, fn);
    if (context.mounted) toast(context, r == 'queued' ? '$label. Saved offline; it syncs when you are back online.' : label);
  } catch (e) {
    if (context.mounted) toast(context, '$label failed: $e', error: true);
  }
}

/// Red destructive button, for confirmations.
ButtonStyle get dangerButton => FilledButton.styleFrom(
      backgroundColor: LX.redStrong,
      foregroundColor: Colors.white,
      minimumSize: const Size(0, 44),
    );

Future<bool> confirmDialog(BuildContext context, String title, String body, String confirm) async =>
    await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(style: dangerButton, onPressed: () => Navigator.pop(context, true), child: Text(confirm)),
        ],
      ),
    ) ??
    false;

/// Big primary button at the bottom of a sheet.
class SheetButton extends StatelessWidget {
  const SheetButton({super.key, required this.label, required this.onPressed});
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => FilledButton(
        style: FilledButton.styleFrom(minimumSize: const Size(0, 50)),
        onPressed: onPressed,
        child: FittedBox(fit: BoxFit.scaleDown, child: Text(label, maxLines: 1)),
      );
}

// ---------------------------------------------------------------- Start Session

Future<void> showStartSession(BuildContext context, AdminData data, {DeviceDoc? device, Renter? renter}) =>
    showAppSheet(context, _StartSession(data: data, initial: device, initialRenter: renter));

/// A renter coming back with saved time can start on it alone; everyone else buys time.
int _defaultAdd(Renter? r) => (r?.savedSeconds ?? 0) > 0 ? 0 : 3600;

class _StartSession extends StatefulWidget {
  const _StartSession({required this.data, this.initial, this.initialRenter});
  final AdminData data;
  final DeviceDoc? initial;
  final Renter? initialRenter;

  @override
  State<_StartSession> createState() => _StartSessionState();
}

class _StartSessionState extends State<_StartSession> {
  late String? _deviceId = widget.initial?.id;
  late String? _renterId = widget.initialRenter?.id; // null = walk-in

  /// Time bought now, on top of the renter's saved time.
  late int _seconds = _defaultAdd(widget.initialRenter);
  bool _paid = true;
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final available = widget.data.devices.where((d) => d.status == 'AVAILABLE').toList();
    final renter = widget.data.renter(_renterId);
    final saved = renter?.savedSeconds ?? 0;
    final total = saved + _seconds;
    final buying = _seconds > 0;
    final amount = priceFor(_seconds);
    final paid = renter == null ? true : _paid; // walk-ins pay upfront
    final elsewhere = renter == null ? null : widget.data.phoneOf(renter.id);
    DeviceDoc? device;
    for (final d in available) {
      if (d.id == _deviceId) device = d;
    }
    device ??= available.length == 1 ? available.first : null;
    final canStart = device != null && total > 0 && (!buying || _seconds >= 60) && !_busy;

    String renterLabel(Renter r) => [
          r.name,
          if (r.savedSeconds > 0) '${formatDuration(r.savedSeconds)} saved',
          if (r.totalUtang > 0) 'utang ${formatPeso(r.totalUtang)}',
        ].join(' · ');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SheetHeader('Start session', sub: 'The phone unlocks for the time you pick.'),
        DropdownButtonFormField<String>(
          initialValue: device?.id,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Phone'),
          dropdownColor: LX.ink800,
          borderRadius: BorderRadius.circular(LX.rControl),
          hint: Text(available.isEmpty ? 'No phone available' : 'Pick a phone'),
          items: [for (final d in available) DropdownMenuItem(value: d.id, child: Text(d.label, overflow: TextOverflow.ellipsis))],
          onChanged: (v) => setState(() => _deviceId = v),
        ),
        const SizedBox(height: 10),
        DropdownButtonFormField<String?>(
          initialValue: _renterId,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Renter'),
          dropdownColor: LX.ink800,
          borderRadius: BorderRadius.circular(LX.rControl),
          items: [
            const DropdownMenuItem<String?>(value: null, child: Text('Walk-in (no renter)')),
            for (final r in widget.data.renters)
              DropdownMenuItem<String?>(value: r.id, child: Text(renterLabel(r), overflow: TextOverflow.ellipsis)),
          ],
          onChanged: (v) => setState(() {
            _renterId = v;
            _seconds = _defaultAdd(widget.data.renter(v));
          }),
        ),
        if (renter != null) ...[
          const SizedBox(height: 10),
          RenterTimeFacts(timeLabel: 'Saved time', seconds: saved, utang: renter.totalUtang),
        ],
        if (elsewhere != null) ...[
          const SizedBox(height: 10),
          Notice('${renter!.name} is using ${elsewhere.label} right now. Their time is on that phone until it ends.',
              icon: Icons.info_outline_rounded, color: LX.amber),
        ],
        const SizedBox(height: 22),
        Eyebrow(saved > 0 ? 'Add more time (optional)' : 'Duration'),
        const SizedBox(height: 10),
        DurationPicker(
          seconds: _seconds,
          onChanged: (v) => setState(() => _seconds = v),
          presets: saved > 0 ? [('None', 0), ...durationPresets] : durationPresets,
        ),
        if (renter != null && saved == 0 && !buying) ...[
          const SizedBox(height: 10),
          Notice('${renter.name} has no saved time. Add time (paid or utang) to start.', color: LX.amber),
        ],
        if (buying) ...[
          const SizedBox(height: 22),
          const Eyebrow('Payment'),
          const SizedBox(height: 10),
          if (renter == null)
            const Notice('Walk-ins pay upfront. To add to utang or keep unused time, pick a renter.')
          else
            PaidToggle(paid: _paid, onChanged: (v) => setState(() => _paid = v)),
        ],
        const SizedBox(height: 20),
        Well(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Column(children: [
            if (saved > 0) KeyValue('Saved time used', formatClock(saved)),
            KeyValue('Phone starts with', formatClock(total), strong: true),
            KeyValue('Charge', formatPeso(amount)),
            if (renter != null && buying && !paid)
              KeyValue('New utang balance', formatPeso(renter.totalUtang + amount), color: LX.amber),
          ]),
        ),
        const SizedBox(height: 16),
        SheetButton(
          label: total == 0 ? 'Add time to start' : 'Start ${formatDuration(total)} · ${formatPeso(amount)}',
          onPressed: !canStart
              ? null
              : () async {
                  setState(() => _busy = true);
                  final nav = Navigator.of(context);
                  final d = device!;
                  await runAction(context, 'Session started on ${d.label}',
                      () => AdminActions.startSession(d, renter, _seconds, paid));
                  nav.pop();
                },
        ),
      ],
    );
  }
}

/// "Saved time | Utang" (or "Left on Phone 2 | Utang") side by side.
class RenterTimeFacts extends StatelessWidget {
  const RenterTimeFacts({super.key, required this.timeLabel, required this.seconds, required this.utang});
  final String timeLabel;
  final int seconds;
  final double utang;

  @override
  Widget build(BuildContext context) {
    Widget fact(String k, String v, Color color) => Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(k, style: const TextStyle(color: LX.faint, fontSize: 12), overflow: TextOverflow.ellipsis),
            const SizedBox(height: 4),
            Text(v,
                style: TextStyle(
                    fontSize: 18, fontWeight: FontWeight.w600, fontFeatures: LX.tabular, letterSpacing: -0.4, color: color)),
          ]),
        );
    return Well(
      child: IntrinsicHeight(
        child: Row(children: [
          fact(timeLabel, formatClock(seconds), seconds > 0 ? LX.text : LX.faint),
          VerticalDivider(width: 28, thickness: 1, color: LX.line),
          fact('Utang', formatPeso(utang), utang > 0 ? LX.amber : LX.faint),
        ]),
      ),
    );
  }
}

// ---------------------------------------------------------------- Add time to a renter

Future<void> showAddTime(BuildContext context, AdminData data, Renter renter) =>
    showAppSheet(context, _AddTime(data: data, renter: renter));

/// Adds time to a renter, paid or as utang: saved for their next rental, or, if they are on a
/// phone right now, put straight onto that phone.
class _AddTime extends StatefulWidget {
  const _AddTime({required this.data, required this.renter});
  final AdminData data;
  final Renter renter;

  @override
  State<_AddTime> createState() => _AddTimeState();
}

class _AddTimeState extends State<_AddTime> {
  int _seconds = 3600;
  bool _paid = true;
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final r = widget.data.renter(widget.renter.id) ?? widget.renter;
    final phone = widget.data.phoneOf(r.id);
    final now = DateTime.now();
    final timeUp = phone?.needsAttention(now) ?? false;
    final before = phone == null ? r.savedSeconds : (timeUp ? 0 : phone.liveRemaining(now));
    final amount = priceFor(_seconds);
    final sub = phone == null
        ? 'Saved for their next rental.'
        : timeUp
            ? "Time's up on ${phone.label}: adding time unlocks it."
            : 'Using ${phone.label} now: the time goes onto that phone.';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetHeader('Add time · ${r.name}', sub: sub),
        RenterTimeFacts(
          timeLabel: phone == null ? 'Saved time' : 'Left on ${phone.label}',
          seconds: before,
          utang: r.totalUtang,
        ),
        const SizedBox(height: 22),
        const Eyebrow('Add'),
        const SizedBox(height: 10),
        DurationPicker(seconds: _seconds, onChanged: (v) => setState(() => _seconds = v)),
        const SizedBox(height: 22),
        const Eyebrow('Payment'),
        const SizedBox(height: 10),
        PaidToggle(paid: _paid, onChanged: (v) => setState(() => _paid = v)),
        const SizedBox(height: 20),
        Well(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Column(children: [
            KeyValue(phone == null ? 'Saved time after' : '${phone.label} after', formatClock(before + _seconds), strong: true),
            if (!_paid && amount > 0) KeyValue('New utang balance', formatPeso(r.totalUtang + amount), color: LX.amber),
          ]),
        ),
        const SizedBox(height: 16),
        SheetButton(
          label: 'Add ${formatDuration(_seconds)} · ${formatPeso(amount)}',
          onPressed: _seconds < 60 || _busy
              ? null
              : () async {
                  setState(() => _busy = true);
                  final nav = Navigator.of(context);
                  await runAction(
                    context,
                    phone == null ? 'Saved ${formatDuration(_seconds)} for ${r.name}' : 'Added ${formatDuration(_seconds)} to ${phone.label}',
                    () => AdminActions.addRenterTime(r, _seconds, _paid, phone),
                  );
                  nav.pop();
                },
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------- End session

/// "End session": the phone locks until the next rental. A renter's time left goes back to their saved
/// time (the phone counts it exactly when it gets the command). Walk-ins have no record to keep it on.
Future<void> endSession(BuildContext context, DeviceDoc d) async {
  final left = d.liveRemaining(DateTime.now());
  final canSave = !d.isTestSession && d.renterId != null && left > 0;
  final walkInLoses = !d.isTestSession && d.renterId == null && left > 0;
  final name = d.renterName ?? 'The renter';
  var save = true;
  final ok = await showDialog<bool>(
    context: context,
    builder: (_) => StatefulBuilder(
      builder: (context, setLocal) => AlertDialog(
        title: const Text('End the session?'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${d.label} gets no extra time and locks until the next rental.'),
          if (canSave) ...[
            const SizedBox(height: 14),
            Well(
              padding: const EdgeInsets.fromLTRB(2, 2, 10, 2),
              // Own Material so the tile's tap ripple shows on top of the well's background.
              child: Material(
                type: MaterialType.transparency,
                child: CheckboxListTile(
                  value: save,
                  onChanged: (v) => setLocal(() => save = v ?? true),
                  controlAffinity: ListTileControlAffinity.leading,
                  contentPadding: EdgeInsets.zero,
                  title: Text("Save $name's time left", style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w500)),
                  subtitle: Text('About ${formatClock(left)} goes back to their saved time for the next rental.'),
                ),
              ),
            ),
          ],
          if (walkInLoses) ...[
            const SizedBox(height: 12),
            Notice('Walk-in: the ${formatClock(left)} left is not kept (no renter record).'),
          ],
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(style: dangerButton, onPressed: () => Navigator.pop(context, true), child: const Text('End session')),
        ],
      ),
    ),
  );
  if (ok != true || !context.mounted) return;
  final keep = canSave && save;
  await runAction(context, '${d.label}: session ended${keep ? " · $name's time saved" : ''}',
      () => AdminActions.unlockOnly(d, saveTime: keep));
}

// ---------------------------------------------------------------- Extend / Extend & Continue

Future<void> showExtend(BuildContext context, AdminData data, DeviceDoc device) =>
    showAppSheet(context, _Extend(data: data, device: device));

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
        SheetHeader(
          '${wasLocked ? 'Extend & continue' : 'Extend time'} · ${d.label}',
          sub: '${d.renterName ?? 'Walk-in'}${renter != null ? ' · utang ${formatPeso(renter.totalUtang)}' : ''}',
        ),
        DurationPicker(
          seconds: _seconds,
          onChanged: (v) => setState(() => _seconds = v),
          presets: d.isTestSession ? [('+1m', 60), ...extendPresets] : extendPresets,
          free: d.isTestSession,
        ),
        if (!d.isTestSession) ...[
          const SizedBox(height: 22),
          const Eyebrow('Payment'),
          const SizedBox(height: 10),
          if (walkIn) const Notice('Walk-ins pay upfront.') else PaidToggle(paid: _paid, onChanged: (v) => setState(() => _paid = v)),
        ],
        if (wasLocked) ...[
          const SizedBox(height: 14),
          const Notice('The phone unlocks and the same session continues.', icon: Icons.lock_open_rounded, color: LX.brand),
        ],
        const SizedBox(height: 20),
        SheetButton(
          label: '${wasLocked ? 'Extend & continue' : 'Extend'} · ${formatPeso(amount)}',
          onPressed: _seconds < 60 || _busy
              ? null
              : () async {
                  setState(() => _busy = true);
                  final nav = Navigator.of(context);
                  await runAction(context, '${wasLocked ? 'Extend & continue' : 'Extended'} ${d.label}',
                      () => AdminActions.extend(d, _seconds, paid, wasLocked: wasLocked));
                  nav.pop();
                },
        ),
      ],
    );
  }
}
