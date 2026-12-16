import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../core/pricing.dart';
import '../core/theme.dart';

// ---------------------------------------------------------------- surfaces

/// Mood of a screen's ambient glow.
enum Tone { brand, live, warn, danger, calm }

/// Page background: deep ink with soft light (logo cyan + orange, or a status colour).
class Backdrop extends StatelessWidget {
  const Backdrop({super.key, required this.child, this.tone = Tone.brand});
  final Widget child;
  final Tone tone;

  @override
  Widget build(BuildContext context) {
    final (Color a, Color b, double s) = switch (tone) {
      Tone.brand => (LX.brand, LX.accent, 0.16),
      Tone.live => (LX.brand, LX.sky, 0.16),
      Tone.warn => (LX.amber, LX.accent, 0.20),
      Tone.danger => (LX.red, const Color(0xFFB91C1C), 0.34),
      Tone.calm => (LX.brand, LX.accent, 0.07),
    };
    return DecoratedBox(
      decoration: const BoxDecoration(color: LX.ink950),
      child: Stack(children: [
        Positioned(top: -220, left: -160, child: _Glow(color: a, size: 520, strength: s)),
        Positioned(top: -180, right: -200, child: _Glow(color: b, size: 480, strength: s * 0.75)),
        if (tone == Tone.danger) Positioned(bottom: -260, left: -80, right: -80, child: _Glow(color: a, size: 560, strength: s * 0.5)),
        Positioned.fill(child: child),
      ]),
    );
  }
}

class _Glow extends StatelessWidget {
  const _Glow({required this.color, required this.size, required this.strength});
  final Color color;
  final double size, strength;

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(colors: [color.withValues(alpha: strength), color.withValues(alpha: 0)]),
          ),
        ),
      );
}

/// Raised surface: soft vertical gradient, hairline border, a top highlight and a deep shadow.
class Panel extends StatelessWidget {
  const Panel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.margin,
    this.tint,
    this.onTap,
    this.radius = 22,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final Color? tint;
  final VoidCallback? onTap;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final r = BorderRadius.circular(radius);
    final top = tint == null ? const Color(0xFF191C24) : Color.alphaBlend(tint!.withValues(alpha: 0.12), const Color(0xFF191C24));
    return Container(
      margin: margin,
      decoration: BoxDecoration(
        borderRadius: r,
        gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [top, const Color(0xFF111319)]),
        border: Border.all(color: tint?.withValues(alpha: 0.32) ?? LX.line),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.35), blurRadius: 28, offset: const Offset(0, 14))],
      ),
      child: Stack(children: [
        Positioned(
          top: 0,
          left: radius,
          right: radius,
          child: Container(
            height: 1,
            decoration: BoxDecoration(
              gradient: LinearGradient(colors: [
                Colors.white.withValues(alpha: 0),
                Colors.white.withValues(alpha: 0.16),
                Colors.white.withValues(alpha: 0),
              ]),
            ),
          ),
        ),
        Material(
          type: MaterialType.transparency,
          child: InkWell(borderRadius: r, onTap: onTap, child: Padding(padding: padding, child: child)),
        ),
      ]),
    );
  }
}

/// Inset surface (inside a Panel): darker, flat.
class Well extends StatelessWidget {
  const Well({super.key, required this.child, this.padding = const EdgeInsets.all(14), this.color});
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;

  @override
  Widget build(BuildContext context) => Container(
        padding: padding,
        decoration: BoxDecoration(
          color: color?.withValues(alpha: 0.10) ?? Colors.black.withValues(alpha: 0.22),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: color?.withValues(alpha: 0.28) ?? LX.line),
        ),
        child: child,
      );
}

// ---------------------------------------------------------------- type + labels

class Eyebrow extends StatelessWidget {
  const Eyebrow(this.text, {super.key, this.color = LX.faint});
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Text(
        text.toUpperCase(),
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, letterSpacing: 1.6, color: color),
      );
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.title, {super.key, this.trailing, this.padding = const EdgeInsets.fromLTRB(4, 22, 4, 10)});
  final String title;
  final Widget? trailing;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => Padding(
        padding: padding,
        child: Row(children: [
          Expanded(child: Text(title, style: Theme.of(context).textTheme.titleMedium)),
          ?trailing,
        ]),
      );
}

/// Small rounded label with an optional status dot or icon.
class Pill extends StatelessWidget {
  const Pill(this.label, {super.key, this.color = LX.muted, this.dot = false, this.icon, this.dense = false});
  final String label;
  final Color color;
  final bool dot, dense;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Container(
        padding: EdgeInsets.symmetric(horizontal: dense ? 8 : 10, vertical: dense ? 3 : 5),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(99),
          border: Border.all(color: color.withValues(alpha: 0.28)),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (dot) ...[
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
                boxShadow: [BoxShadow(color: color.withValues(alpha: 0.6), blurRadius: 6)],
              ),
            ),
            const SizedBox(width: 6),
          ],
          if (icon != null) ...[Icon(icon, size: dense ? 12 : 14, color: color), const SizedBox(width: 5)],
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: color, fontSize: dense ? 11 : 12, fontWeight: FontWeight.w600, letterSpacing: 0.1),
            ),
          ),
        ]),
      );
}

Color statusColor(String status) => switch (status) {
      'AVAILABLE' => LX.emerald,
      'ACTIVE' => LX.brand,
      'PAUSED' => LX.amber,
      'LOCKED' || 'EXPIRED' => LX.red,
      _ => LX.muted,
    };

String statusText(String status) => switch (status) {
      'AVAILABLE' => 'Available',
      'ACTIVE' => 'Active',
      'PAUSED' => 'Paused',
      'LOCKED' => 'Locked',
      'EXPIRED' => "Time's up",
      _ => status,
    };

class StatusChip extends StatelessWidget {
  const StatusChip(this.label, {super.key});
  final String label;

  @override
  Widget build(BuildContext context) => Pill(statusText(label), color: statusColor(label), dot: true);
}

/// Rounded icon square with a soft colour wash.
class IconTile extends StatelessWidget {
  const IconTile(this.icon, {super.key, this.color = LX.brand, this.size = 40});
  final IconData icon;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(size * 0.32),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [color.withValues(alpha: 0.24), color.withValues(alpha: 0.06)],
          ),
          border: Border.all(color: color.withValues(alpha: 0.28)),
        ),
        child: Icon(icon, color: color, size: size * 0.5),
      );
}

/// Label on the left, value on the right.
class KeyValue extends StatelessWidget {
  const KeyValue(this.k, this.v, {super.key, this.color, this.strong = false});
  final String k, v;
  final Color? color;
  final bool strong;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: [
          Expanded(child: Text(k, style: const TextStyle(color: LX.muted, fontSize: 13.5))),
          Text(
            v,
            style: TextStyle(
              color: color ?? LX.text,
              fontWeight: strong ? FontWeight.w700 : FontWeight.w600,
              fontSize: strong ? 16 : 14,
              fontFeatures: LX.tabular,
            ),
          ),
        ]),
      );
}

// ---------------------------------------------------------------- countdown ring

/// Circular progress ring with a glowing sweep (time left of the session).
class CountdownRing extends StatelessWidget {
  const CountdownRing({
    super.key,
    required this.progress,
    required this.color,
    required this.child,
    this.size = 280,
    this.stroke = 10,
  });

  final double progress;
  final Color color;
  final Widget child;
  final double size, stroke;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size,
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: progress.clamp(0.0, 1.0)),
          duration: const Duration(milliseconds: 900),
          curve: Curves.easeOutCubic,
          builder: (context, p, _) => CustomPaint(
            painter: _RingPainter(progress: p, color: color, stroke: stroke),
            child: Center(child: child),
          ),
        ),
      );
}

class _RingPainter extends CustomPainter {
  _RingPainter({required this.progress, required this.color, required this.stroke});
  final double progress, stroke;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final arcRect = rect.deflate(stroke / 2 + 6);
    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..color = Colors.white.withValues(alpha: 0.06);
    canvas.drawArc(arcRect, 0, math.pi * 2, false, track);
    // Tick marks (60) for a watch-like finish.
    final tick = Paint()
      ..color = Colors.white.withValues(alpha: 0.08)
      ..strokeWidth = 1.2;
    final c = rect.center;
    final rOuter = arcRect.width / 2 - stroke - 6;
    for (var i = 0; i < 60; i++) {
      final a = i / 60 * math.pi * 2 - math.pi / 2;
      final len = i % 5 == 0 ? 7.0 : 3.0;
      canvas.drawLine(
        c + Offset(math.cos(a), math.sin(a)) * rOuter,
        c + Offset(math.cos(a), math.sin(a)) * (rOuter - len),
        tick,
      );
    }
    if (progress <= 0) return;
    final sweep = math.pi * 2 * progress;
    final gradient = SweepGradient(
      startAngle: 0,
      endAngle: math.pi * 2,
      colors: [color.withValues(alpha: 0.35), color],
      stops: [0, progress.clamp(0.01, 1.0)],
      transform: const GradientRotation(-math.pi / 2),
    );
    final glow = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = stroke + 6
      ..color = color.withValues(alpha: 0.28)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10);
    canvas.drawArc(arcRect, -math.pi / 2, sweep, false, glow);
    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = stroke
      ..shader = gradient.createShader(arcRect);
    canvas.drawArc(arcRect, -math.pi / 2, sweep, false, arc);
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.progress != progress || old.color != color;
}

// ---------------------------------------------------------------- inputs

/// A hidden text field (password or PIN) with a show/hide eye button at the end. Hidden by default.
class PasswordField extends StatefulWidget {
  const PasswordField({
    super.key,
    required this.controller,
    this.decoration = const InputDecoration(),
    this.keyboardType,
    this.maxLength,
    this.autofocus = false,
    this.autofillHints,
    this.onChanged,
    this.onSubmitted,
  });

  final TextEditingController controller;
  final InputDecoration decoration;
  final TextInputType? keyboardType;
  final int? maxLength;
  final bool autofocus;
  final Iterable<String>? autofillHints;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  @override
  State<PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<PasswordField> {
  bool _hidden = true;

  @override
  Widget build(BuildContext context) => TextField(
        controller: widget.controller,
        obscureText: _hidden,
        enableSuggestions: false,
        autocorrect: false,
        keyboardType: widget.keyboardType,
        maxLength: widget.maxLength,
        autofocus: widget.autofocus,
        autofillHints: widget.autofillHints,
        onChanged: widget.onChanged,
        onSubmitted: widget.onSubmitted,
        decoration: widget.decoration.copyWith(
          suffixIcon: IconButton(
            tooltip: _hidden ? 'Show' : 'Hide',
            icon: Icon(_hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined, size: 20),
            color: LX.muted,
            onPressed: () => setState(() => _hidden = !_hidden),
          ),
        ),
      );
}

/// Paid vs. Unpaid (add to utang), with a sliding indicator.
class PaidToggle extends StatelessWidget {
  const PaidToggle({super.key, required this.paid, required this.onChanged});
  final bool paid;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget seg(bool v, String text, IconData icon) => Expanded(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => onChanged(v),
            child: SizedBox(
              height: 46,
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(icon, size: 17, color: paid == v ? LX.ink950 : LX.muted),
                const SizedBox(width: 7),
                Text(text, style: TextStyle(fontWeight: FontWeight.w600, color: paid == v ? LX.ink950 : LX.muted)),
              ]),
            ),
          ),
        );
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.25),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: LX.line),
      ),
      child: Stack(children: [
        AnimatedAlign(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          alignment: paid ? Alignment.centerLeft : Alignment.centerRight,
          child: FractionallySizedBox(
            widthFactor: 0.5,
            child: Container(
              height: 46,
              decoration: BoxDecoration(
                color: paid ? LX.emerald : LX.amber,
                borderRadius: BorderRadius.circular(12),
                boxShadow: [BoxShadow(color: (paid ? LX.emerald : LX.amber).withValues(alpha: 0.35), blurRadius: 14)],
              ),
            ),
          ),
        ),
        Row(children: [
          seg(true, 'Paid', Icons.check_circle_rounded),
          seg(false, 'Utang', Icons.receipt_long_rounded),
        ]),
      ]),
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
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final p in presets)
              ChoiceChip(
                label: Text(p.$1),
                selected: seconds == p.$2,
                labelStyle: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: seconds == p.$2 ? LX.ink950 : LX.text,
                ),
                onSelected: (_) => onChanged(p.$2),
              ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            _Stepper(label: 'hours', value: h, max: 72, onChanged: (v) => onChanged(v * 3600 + m * 60)),
            const SizedBox(width: 10),
            _Stepper(label: 'minutes', value: m, max: 59, step: 5, onChanged: (v) => onChanged(h * 3600 + v * 60)),
          ],
        ),
        const SizedBox(height: 12),
        Row(children: [
          Text(seconds == 0 ? 'Nothing added' : formatDuration(seconds), style: const TextStyle(color: LX.muted)),
          const Spacer(),
          Text(
            free ? '₱0.00 · test' : formatPeso(priceFor(seconds)),
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, fontFeatures: LX.tabular, letterSpacing: -0.3),
          ),
        ]),
        const Align(
          alignment: Alignment.centerRight,
          child: Text('₱10 per hour, per minute after', style: TextStyle(color: LX.faint, fontSize: 11.5)),
        ),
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
          height: 62,
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.22),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: LX.line),
          ),
          child: Row(
            children: [
              IconButton(
                onPressed: value > 0 ? () => onChanged((value - step).clamp(0, max)) : null,
                icon: const Icon(Icons.remove_rounded),
              ),
              Expanded(
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Text('$value', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600, fontFeatures: LX.tabular)),
                  Text(label, style: const TextStyle(fontSize: 10.5, color: LX.faint, letterSpacing: 0.4)),
                ]),
              ),
              IconButton(
                onPressed: value < max ? () => onChanged((value + step).clamp(0, max)) : null,
                icon: const Icon(Icons.add_rounded),
              ),
            ],
          ),
        ),
      );
}

/// Numeric PIN keypad (no system keyboard, works inside the kiosk).
class PinPad extends StatelessWidget {
  const PinPad({super.key, required this.pin, required this.onChanged, this.maxLength = 8, this.error = false});
  final String pin;
  final ValueChanged<String> onChanged;
  final int maxLength;
  final bool error;

  void _tap(String k) {
    if (k == '⌫') {
      if (pin.isNotEmpty) onChanged(pin.substring(0, pin.length - 1));
    } else if (pin.length < maxLength) {
      onChanged(pin + k);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dots = pin.length < 4 ? 4 : pin.length;
    return LayoutBuilder(builder: (context, box) {
      final key = math.min(76.0, (box.maxWidth - 48) / 3);
      Widget button(String k) => SizedBox(
            width: key,
            height: key,
            child: k.isEmpty
                ? null
                : Material(
                    color: Colors.transparent,
                    shape: const CircleBorder(),
                    child: Ink(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: k == '⌫'
                            ? null
                            : const LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [Color(0xFF20232C), Color(0xFF15171E)],
                              ),
                        border: k == '⌫' ? null : Border.all(color: LX.line),
                      ),
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: () => _tap(k),
                        child: Center(
                          child: k == '⌫'
                              ? const Icon(Icons.backspace_outlined, color: LX.muted, size: 22)
                              : Text(k, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w500)),
                        ),
                      ),
                    ),
                  ),
          );
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: 24,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < dots; i++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    margin: const EdgeInsets.symmetric(horizontal: 6),
                    width: i < pin.length ? 13 : 11,
                    height: i < pin.length ? 13 : 11,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: i < pin.length ? (error ? LX.red : LX.text) : Colors.transparent,
                      border: Border.all(color: i < pin.length ? Colors.transparent : Colors.white.withValues(alpha: 0.3), width: 1.4),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          for (final row in const [
            ['1', '2', '3'],
            ['4', '5', '6'],
            ['7', '8', '9'],
            ['', '0', '⌫'],
          ])
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [for (final k in row) button(k)],
              ),
            ),
        ],
      );
    });
  }
}

/// Square-ish action button for grids (owner controls, quick actions).
class ActionTile extends StatelessWidget {
  const ActionTile({
    super.key,
    required this.icon,
    required this.label,
    this.sub,
    this.color = LX.text,
    this.onTap,
    this.busy = false,
  });

  final IconData icon;
  final String label;
  final String? sub;
  final Color color;
  final VoidCallback? onTap;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null && !busy;
    return Opacity(
      opacity: enabled || busy ? 1 : 0.4,
      child: Panel(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
        radius: 18,
        onTap: enabled ? onTap : null,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          busy
              ? SizedBox(
                  width: 34,
                  height: 34,
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: CircularProgressIndicator(strokeWidth: 2, color: color == LX.text ? LX.brand : color),
                  ),
                )
              : IconTile(icon, color: color == LX.text ? LX.brand : color, size: 34),
          const SizedBox(height: 12),
          Text(label, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
          if (sub != null) ...[
            const SizedBox(height: 2),
            Text(sub!, style: const TextStyle(color: LX.faint, fontSize: 11.5), maxLines: 2),
          ],
        ]),
      ),
    );
  }
}

/// Two-column grid of [ActionTile]s that keeps equal heights per row.
class TileGrid extends StatelessWidget {
  const TileGrid({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i += 2) {
      rows.add(Padding(
        padding: EdgeInsets.only(bottom: i + 2 < children.length ? 10 : 0),
        child: IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(child: children[i]),
            const SizedBox(width: 10),
            Expanded(child: i + 1 < children.length ? children[i + 1] : const SizedBox()),
          ]),
        ),
      ));
    }
    return Column(children: rows);
  }
}

void toast(BuildContext context, String text, {bool error = false}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Row(children: [
        Icon(error ? Icons.error_outline_rounded : Icons.check_circle_rounded, size: 18, color: error ? LX.red : LX.emerald),
        const SizedBox(width: 10),
        Expanded(child: Text(text)),
      ]),
    ));
}
