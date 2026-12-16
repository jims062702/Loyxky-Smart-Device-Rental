import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../core/models.dart';
import '../core/pricing.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
import 'admin_actions.dart';
import 'admin_data.dart';
import 'session_sheets.dart';

class RentersPage extends StatefulWidget {
  const RentersPage({super.key, required this.data});
  final AdminData data;

  @override
  State<RentersPage> createState() => _RentersPageState();
}

class _RentersPageState extends State<RentersPage> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final q = _search.text.trim().toLowerCase();
    final list = q.isEmpty
        ? data.renters
        : data.renters.where((r) => '${r.name} ${r.contact} ${r.idNotes}'.toLowerCase().contains(q)).toList();
    final owing = data.renters.where((r) => r.totalUtang > 0).length;
    final n = data.renters.length;
    return ListView(
      padding: pagePadding,
      children: [
        PageHeader(
          'Renters',
          sub: '$n ${n == 1 ? 'renter' : 'renters'}'
              '${owing > 0 ? ' · ${formatPeso(data.outstanding)} utang from $owing' : ''}',
          trailing: HeaderButton(label: 'New', icon: Icons.add_rounded, onTap: () => showRenterForm(context)),
        ),
        if (n > 6) ...[
          TextField(
            controller: _search,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: 'Search name, contact or notes',
              prefixIcon: const Icon(Icons.search_rounded, size: 20),
              suffixIcon: q.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.close_rounded, size: 18),
                      onPressed: () => setState(_search.clear),
                    ),
            ),
          ),
          const SizedBox(height: 12),
        ],
        if (n == 0)
          const Panel(
            padding: EdgeInsets.symmetric(horizontal: 20, vertical: 28),
            child: Column(children: [
              Text('No renters yet', style: TextStyle(fontWeight: FontWeight.w600)),
              SizedBox(height: 4),
              Text('Walk-ins need none. Add a renter to keep utang and saved time.',
                  textAlign: TextAlign.center, style: TextStyle(color: LX.muted, fontSize: 13)),
            ]),
          )
        else if (list.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Text('No renter matches.', textAlign: TextAlign.center, style: TextStyle(color: LX.muted)),
          )
        else
          GroupCard(indent: 66, children: [for (final r in list) _RenterRow(data: data, r: r)]),
      ],
    );
  }
}

class _RenterRow extends StatelessWidget {
  const _RenterRow({required this.data, required this.r});
  final AdminData data;
  final Renter r;

  @override
  Widget build(BuildContext context) {
    final phone = data.phoneOf(r.id);
    final now = DateTime.now();
    final left = phone == null ? 0 : (phone.needsAttention(now) ? 0 : phone.liveRemaining(now));
    // Where their time is: on a phone now, saved for next time, or nothing.
    final (String line, Color color) = phone != null
        ? ('On ${phone.label} · ${formatClock(left)} left', LX.sky)
        : r.savedSeconds > 0
            ? ('${formatClock(r.savedSeconds)} saved', LX.soft)
            : (r.contact.isNotEmpty ? r.contact : 'No saved time', LX.faint);
    return InkWell(
      onTap: () => showRenterSheet(context, data, r),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 10, 12),
        child: Row(children: [
          Avatar(r.name),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(r.name, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500, letterSpacing: -0.15),
                  overflow: TextOverflow.ellipsis),
              const SizedBox(height: 2),
              Text(line, style: TextStyle(fontSize: 12.5, color: color, fontFeatures: LX.tabular), overflow: TextOverflow.ellipsis),
            ]),
          ),
          const SizedBox(width: 10),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(
              r.totalUtang > 0 ? formatPeso(r.totalUtang) : '—',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                fontFeatures: LX.tabular,
                color: r.totalUtang > 0 ? LX.amber : LX.ghost,
              ),
            ),
            if (r.totalUtang > 0) const Text('utang', style: TextStyle(fontSize: 11.5, color: LX.faint)),
          ]),
          const SizedBox(width: 4),
          const Icon(Icons.chevron_right_rounded, size: 20, color: LX.ghost),
        ]),
      ),
    );
  }
}

// ---------------------------------------------------------------- one renter

Future<void> showRenterSheet(BuildContext context, AdminData data, Renter r) =>
    showAppSheet(context, _RenterSheet(data: data, renterId: r.id, fallback: r, parent: context));

class _RenterSheet extends StatelessWidget {
  const _RenterSheet({required this.data, required this.renterId, required this.fallback, required this.parent});
  final AdminData data;
  final String renterId;
  final Renter fallback;

  /// The page's context: actions close this sheet first, then open their own.
  final BuildContext parent;

  void _then(BuildContext sheet, void Function() open) {
    Navigator.of(sheet).pop();
    if (parent.mounted) open();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: data,
        builder: (context, _) {
          final r = data.renter(renterId) ?? fallback;
          final phone = data.phoneOf(r.id);
          final now = DateTime.now();
          final timeUp = phone?.needsAttention(now) ?? false;
          final left = phone == null ? r.savedSeconds : (timeUp ? 0 : phone.liveRemaining(now));
          final canStart = phone == null && data.devices.any((d) => d.status == 'AVAILABLE');
          final details = [r.contact, r.idNotes].where((x) => x.isNotEmpty).join(' · ');
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Avatar(r.name, size: 46),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(r.name, style: Theme.of(context).textTheme.titleLarge, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 2),
                  Text(details.isEmpty ? 'No contact or ID notes' : details,
                      style: const TextStyle(color: LX.muted, fontSize: 13), maxLines: 2, overflow: TextOverflow.ellipsis),
                ]),
              ),
            ]),
            const SizedBox(height: 18),
            RenterTimeFacts(
              timeLabel: phone == null ? 'Saved time' : (timeUp ? "Time's up on ${phone.label}" : 'Left on ${phone.label}'),
              seconds: left,
              utang: r.totalUtang,
            ),
            if (phone != null) ...[
              const SizedBox(height: 10),
              Notice('Renting ${phone.label} now. Time you add goes onto that phone.', icon: Icons.smartphone_rounded, color: LX.sky),
            ],
            const SizedBox(height: 16),
            if (phone == null) ...[
              SheetButton(
                label: canStart ? 'Start session' : 'No phone available',
                onPressed: canStart ? () => _then(context, () => showStartSession(parent, data, renter: r)) : null,
              ),
              const SizedBox(height: 8),
            ],
            Row(children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _then(context, () => showAddTime(parent, data, r)),
                  icon: const Icon(Icons.more_time_rounded, size: 18),
                  label: const Text('Add time'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: r.totalUtang > 0 ? () => _then(context, () => showPayUtang(parent, r)) : null,
                  icon: const Icon(Icons.payments_outlined, size: 18),
                  label: const FittedBox(fit: BoxFit.scaleDown, child: Text('Record payment', maxLines: 1)),
                ),
              ),
            ]),
            const SizedBox(height: 16),
            GroupCard(indent: 50, children: [
              ActionRow(
                icon: Icons.edit_outlined,
                title: 'Edit details',
                subtitle: 'Name, contact and ID notes',
                onTap: () => _then(context, () => showRenterForm(parent, renter: r)),
              ),
              ActionRow(
                icon: Icons.delete_outline_rounded,
                title: 'Delete renter',
                subtitle: phone != null ? 'End their session first' : null,
                destructive: true,
                enabled: phone == null,
                onTap: () => _then(context, () => _delete(parent, r)),
              ),
            ]),
          ]);
        },
      );
}

Future<void> _delete(BuildContext context, Renter r) async {
  final parts = [
    '${r.name} will be removed.',
    if (r.totalUtang > 0) 'They still owe ${formatPeso(r.totalUtang)}.',
    if (r.savedSeconds > 0) 'Their ${formatClock(r.savedSeconds)} saved time is lost.',
    'Past rentals stay in Analytics.',
  ];
  if (await confirmDialog(context, 'Delete this renter?', parts.join(' '), 'Delete') && context.mounted) {
    await runAction(context, 'Deleted ${r.name}', () => AdminActions.deleteRenter(r.id));
  }
}

// ---------------------------------------------------------------- add / edit

Future<void> showRenterForm(BuildContext context, {Renter? renter}) =>
    showAppSheet(context, _RenterForm(renter: renter, parent: context));

class _RenterForm extends StatefulWidget {
  const _RenterForm({this.renter, required this.parent});
  final Renter? renter;
  final BuildContext parent;

  @override
  State<_RenterForm> createState() => _RenterFormState();
}

class _RenterFormState extends State<_RenterForm> {
  late final _name = TextEditingController(text: widget.renter?.name);
  late final _contact = TextEditingController(text: widget.renter?.contact);
  late final _notes = TextEditingController(text: widget.renter?.idNotes);

  @override
  void dispose() {
    _name.dispose();
    _contact.dispose();
    _notes.dispose();
    super.dispose();
  }

  bool get _isNew => widget.renter == null;

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty) return;
    Navigator.of(context).pop();
    final parent = widget.parent;
    if (_isNew) {
      await runAction(parent, 'Added $name', () async {
        await AdminActions.createRenter(name, _contact.text, _notes.text);
        return AdminActions.online ? 'saved' : 'queued';
      });
    } else {
      await runAction(parent, 'Saved $name', () => AdminActions.updateRenter(widget.renter!.id, name, _contact.text, _notes.text));
    }
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SheetHeader(_isNew ? 'New renter' : 'Edit renter',
            sub: _isNew ? 'Keeps their utang and saved time between rentals.' : null),
        TextField(
          controller: _name,
          autofocus: _isNew,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.next,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(labelText: 'Name'),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _contact,
          keyboardType: TextInputType.phone,
          textInputAction: TextInputAction.next,
          decoration: const InputDecoration(labelText: 'Contact (optional)', hintText: '0917 123 4567'),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _notes,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _save(),
          decoration: const InputDecoration(labelText: 'ID notes (optional)', hintText: 'e.g. School ID'),
        ),
        const SizedBox(height: 18),
        SheetButton(label: _isNew ? 'Add renter' : 'Save changes', onPressed: _name.text.trim().isEmpty ? null : _save),
      ]);
}

// ---------------------------------------------------------------- record payment

Future<void> showPayUtang(BuildContext context, Renter r) =>
    showAppSheet(context, _PayUtang(renter: r, parent: context));

class _PayUtang extends StatefulWidget {
  const _PayUtang({required this.renter, required this.parent});
  final Renter renter;
  final BuildContext parent;

  @override
  State<_PayUtang> createState() => _PayUtangState();
}

class _PayUtangState extends State<_PayUtang> {
  late final _amount = TextEditingController(text: widget.renter.totalUtang.toStringAsFixed(2));

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  double get _value => double.tryParse(_amount.text.replaceAll(',', '')) ?? 0;

  @override
  Widget build(BuildContext context) {
    final r = widget.renter;
    final paid = min(_value, r.totalUtang);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SheetHeader('Record payment', sub: '${r.name} owes ${formatPeso(r.totalUtang)}.'),
      TextField(
        controller: _amount,
        autofocus: true,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        onChanged: (_) => setState(() {}),
        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600, fontFeatures: LX.tabular),
        decoration: const InputDecoration(labelText: 'Amount received', prefixText: '₱ '),
      ),
      const SizedBox(height: 10),
      Wrap(spacing: 6, children: [
        ActionChip(
          label: Text('Full ${formatPeso(r.totalUtang)}'),
          onPressed: () => setState(() => _amount.text = r.totalUtang.toStringAsFixed(2)),
        ),
        if (r.totalUtang > 20)
          ActionChip(
            label: Text('Half ${formatPeso((r.totalUtang / 2 * 100).roundToDouble() / 100)}'),
            onPressed: () => setState(() => _amount.text = (r.totalUtang / 2).toStringAsFixed(2)),
          ),
      ]),
      const SizedBox(height: 16),
      Well(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: KeyValue('Utang after', formatPeso(max(0, r.totalUtang - paid)), strong: true),
      ),
      const SizedBox(height: 16),
      SheetButton(
        label: paid > 0 ? 'Record ${formatPeso(paid)}' : 'Enter an amount',
        onPressed: paid <= 0
            ? null
            : () async {
                Navigator.of(context).pop();
                await runAction(widget.parent, 'Received ${formatPeso(paid)} from ${r.name}', () => AdminActions.payUtang(r, paid));
              },
      ),
    ]);
  }
}
