import 'package:material_ui/material_ui.dart';

import '../core/pricing.dart';
import '../core/theme.dart';

class StatusChip extends StatelessWidget {
  const StatusChip(this.label, {super.key});
  final String label;

  @override
  Widget build(BuildContext context) {
    final c = switch (label) {
      'AVAILABLE' => LX.emerald,
      'ACTIVE' => LX.sky,
      'PAUSED' => LX.amber,
      'LOCKED' || 'EXPIRED' => LX.red,
      _ => LX.muted,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: c.withValues(alpha: 0.35)),
      ),
      child: Text(label, style: TextStyle(color: c, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1)),
    );
  }
}

/// Paid vs. Unpaid (Add to Utang).
class PaidToggle extends StatelessWidget {
  const PaidToggle({super.key, required this.paid, required this.onChanged});
  final bool paid;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget seg(bool v, String text, Color c) => Expanded(
          child: GestureDetector(
            onTap: () => onChanged(v),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.symmetric(vertical: 12),
              decoration: BoxDecoration(color: paid == v ? c : Colors.transparent, borderRadius: BorderRadius.circular(10)),
              alignment: Alignment.center,
              child: Text(
                text,
                style: TextStyle(fontWeight: FontWeight.w700, color: paid == v ? LX.ink950 : LX.muted),
              ),
            ),
          ),
        );
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: LX.ink900, borderRadius: BorderRadius.circular(14)),
      child: Row(children: [seg(true, 'Paid', LX.emerald), seg(false, 'Unpaid (Add to Utang)', LX.amber)]),
    );
  }
}

class DurationPicker extends StatelessWidget {
  const DurationPicker({
    super.key,
    required this.seconds,
    required this.onChanged,
    this.presets = durationPresets,
    this.free = false,
  });

  final int seconds;
  final ValueChanged<int> onChanged;
  final List<(String, int)> presets;
  final bool free;

  @override
  Widget build(BuildContext context) {
    final h = seconds ~/ 3600;
    final m = ((seconds % 3600) / 60).round();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final p in presets)
              ChoiceChip(
                label: Text(p.$1),
                selected: seconds == p.$2,
                onSelected: (_) => onChanged(p.$2),
              ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            _Stepper(label: 'Hours', value: h, max: 72, onChanged: (v) => onChanged(v * 3600 + m * 60)),
            const SizedBox(width: 12),
            _Stepper(label: 'Minutes', value: m, max: 59, step: 5, onChanged: (v) => onChanged(h * 3600 + v * 60)),
          ],
        ),
        const SizedBox(height: 8),
        Text.rich(TextSpan(children: [
          TextSpan(text: '${formatDuration(seconds)} = ', style: const TextStyle(color: LX.muted)),
          TextSpan(
            text: free ? '₱0.00 (test)' : formatPeso(priceFor(seconds)),
            style: const TextStyle(color: LX.brand, fontWeight: FontWeight.w800),
          ),
          const TextSpan(text: '  @ ₱10.00 / hour', style: TextStyle(color: LX.faint, fontSize: 12)),
        ])),
      ],
    );
  }
}

class _Stepper extends StatelessWidget {
  const _Stepper({required this.label, required this.value, required this.max, required this.onChanged, this.step = 1});
  final String label;
  final int value, max, step;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          decoration: BoxDecoration(color: LX.ink900, borderRadius: BorderRadius.circular(12)),
          child: Row(
            children: [
              IconButton(onPressed: value > 0 ? () => onChanged((value - step).clamp(0, max)) : null, icon: const Icon(Icons.remove)),
              Expanded(
                child: Column(children: [
                  Text('$value', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                  Text(label, style: const TextStyle(fontSize: 10, color: LX.muted)),
                ]),
              ),
              IconButton(onPressed: value < max ? () => onChanged((value + step).clamp(0, max)) : null, icon: const Icon(Icons.add)),
            ],
          ),
        ),
      );
}

/// Numeric PIN keypad (no system keyboard, works inside kiosk lock task).
class PinPad extends StatelessWidget {
  const PinPad({super.key, required this.pin, required this.onChanged, this.maxLength = 8});
  final String pin;
  final ValueChanged<String> onChanged;
  final int maxLength;

  @override
  Widget build(BuildContext context) {
    Widget key(String k) => Padding(
          padding: const EdgeInsets.all(6),
          child: SizedBox(
            height: 60,
            child: OutlinedButton(
              onPressed: () {
                if (k == '⌫') {
                  if (pin.isNotEmpty) onChanged(pin.substring(0, pin.length - 1));
                } else if (pin.length < maxLength) {
                  onChanged(pin + k);
                }
              },
              child: Text(k, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
            ),
          ),
        );
    final dots = pin.length < 4 ? 4 : pin.length;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var i = 0; i < dots; i++)
              Container(
                margin: const EdgeInsets.all(5),
                width: 14,
                height: 14,
                decoration: BoxDecoration(shape: BoxShape.circle, color: i < pin.length ? LX.brand : Colors.white24),
              ),
          ],
        ),
        const SizedBox(height: 12),
        for (final row in const [
          ['1', '2', '3'],
          ['4', '5', '6'],
          ['7', '8', '9'],
          ['', '0', '⌫'],
        ])
          Row(children: [for (final k in row) Expanded(child: k.isEmpty ? const SizedBox() : key(k))]),
      ],
    );
  }
}

void toast(BuildContext context, String text, {bool error = false}) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
    content: Text(text),
    backgroundColor: error ? LX.red : LX.ink800,
  ));
}
