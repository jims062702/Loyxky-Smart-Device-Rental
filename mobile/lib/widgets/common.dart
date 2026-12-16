import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../core/pricing.dart';
import '../core/theme.dart';

/// List padding for the admin tabs (room at the bottom for the last card's shadow).
const pagePadding = EdgeInsets.fromLTRB(16, 0, 16, 32);

// ---------------------------------------------------------------- surfaces

/// Mood of a screen's top light.
enum Tone { brand, live, warn, danger, calm }

/// Page background: near-black zinc with one soft light from the top (as on the web admin).
/// Status screens (paused, locked) tint that light; nothing else glows.
class Backdrop extends StatelessWidget {
  const Backdrop({super.key, required this.child, this.tone = Tone.calm});
  final Widget child;
  final Tone tone;

  @override
  Widget build(BuildContext context) {
    final (Color c, double a) = switch (tone) {
      Tone.brand => (LX.brand, 0.10),
      Tone.live => (LX.sky, 0.09),
      Tone.warn => (LX.amber, 0.11),
      Tone.danger => (LX.redStrong, 0.30),
      Tone.calm => (LX.brand, 0.06),
    };
    // Two layers: a gradient's shader replaces the box colour, so the base colour sits underneath.
    return ColoredBox(
      color: LX.ink950,
      child: DecoratedBox(
      decoration: BoxDecoration(
        gradient: RadialGradient(
          center: const Alignment(0.15, -1.35),
          radius: 1.25,
          colors: [c.withValues(alpha: a), c.withValues(alpha: 0)],
        ),
      ),
      child: tone == Tone.danger
          ? DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(0, 1.5),
                  radius: 1.2,
                  colors: [LX.redStrong.withValues(alpha: 0.16), LX.redStrong.withValues(alpha: 0)],
                ),
              ),
              child: child,
            )
          : child,
      ),
    );
  }
}

/// Raised card: a faint top-lit gradient, a hairline border, an inner top highlight and a soft shadow.
class Panel extends StatelessWidget {
  const Panel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.margin,
    this.tint,
    this.onTap,
    this.radius = LX.rCard,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;

  /// Status tint (alerts only): colours the border and the top of the card a little.
  final Color? tint;
  final VoidCallback? onTap;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final r = BorderRadius.circular(radius);
    const base = Color(0xFF0F0F12);
    final top = Color.alphaBlend(
      (tint ?? Colors.white).withValues(alpha: tint == null ? 0.045 : 0.07),
      base,
    );
    final bottom = Color.alphaBlend(Colors.white.withValues(alpha: 0.012), base);
    return Container(
      margin: margin,
      decoration: BoxDecoration(
        borderRadius: r,
        gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [top, bottom]),
        border: Border.all(color: tint?.withValues(alpha: 0.28) ?? LX.line),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.4), blurRadius: 2, offset: const Offset(0, 1)),
          BoxShadow(color: Colors.black.withValues(alpha: 0.55), blurRadius: 32, offset: const Offset(0, 18), spreadRadius: -18),
        ],
      ),
      child: ClipRRect(
        borderRadius: r,
        child: Stack(children: [
          // Inner top highlight (the "lit edge").
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: Container(height: 1, color: Colors.white.withValues(alpha: 0.05)),
          ),
          Material(
            type: MaterialType.transparency,
            child: InkWell(onTap: onTap, child: Padding(padding: padding, child: child)),
          ),
        ]),
      ),
    );
  }
}

/// Inset surface inside a card: darker, flat, hairline ring.
class Well extends StatelessWidget {
  const Well({super.key, required this.child, this.padding = const EdgeInsets.all(14), this.color});
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;

  @override
  Widget build(BuildContext context) => Container(
        padding: padding,
        decoration: BoxDecoration(
          color: color?.withValues(alpha: 0.07) ?? Colors.black.withValues(alpha: 0.25),
          borderRadius: BorderRadius.circular(LX.rControl),
          border: Border.all(color: color?.withValues(alpha: 0.22) ?? Colors.white.withValues(alpha: 0.06)),
        ),
        child: child,
      );
}

/// A card of rows separated by hairlines (settings-style list).
class GroupCard extends StatelessWidget {
  const GroupCard({super.key, required this.children, this.indent = 16, this.margin});
  final List<Widget> children;
  final double indent;
  final EdgeInsetsGeometry? margin;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0) rows.add(Divider(indent: indent, height: 1));
      rows.add(children[i]);
    }
    return Panel(padding: EdgeInsets.zero, margin: margin, child: Column(mainAxisSize: MainAxisSize.min, children: rows));
  }
}

/// One tappable row: optional icon, title, subtitle, a value on the right and a chevron.
class ActionRow extends StatelessWidget {
  const ActionRow({
    super.key,
    required this.title,
    this.icon,
    this.subtitle,
    this.value,
    this.trailing,
    this.onTap,
    this.destructive = false,
    this.busy = false,
    this.enabled = true,
    this.chevron,
  });

  final String title;
  final IconData? icon;
  final String? subtitle, value;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool destructive, busy;

  /// False dims the row and ignores taps (the subtitle can say why).
  final bool enabled;

  /// Defaults to "shown when tappable".
  final bool? chevron;

  @override
  Widget build(BuildContext context) {
    final tappable = enabled && onTap != null && !busy;
    final color = destructive ? LX.red : LX.text;
    return Opacity(
      opacity: enabled ? 1 : 0.45,
      child: InkWell(
        onTap: tappable ? onTap : null,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 52),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 11, 12, 11),
            child: Row(children: [
              if (icon != null) ...[
                busy
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: Padding(padding: EdgeInsets.all(2), child: CircularProgressIndicator(strokeWidth: 2)),
                      )
                    : Icon(icon, size: 20, color: destructive ? LX.red : LX.muted),
                const SizedBox(width: 14),
              ],
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Text(title, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: color, letterSpacing: -0.15)),
                  if (subtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(subtitle!, style: const TextStyle(fontSize: 12.5, color: LX.faint, height: 1.35)),
                  ],
                ]),
              ),
              if (value != null) ...[
                const SizedBox(width: 10),
                Text(value!, style: const TextStyle(fontSize: 14, color: LX.muted, fontFeatures: LX.tabular)),
              ],
              if (trailing != null) ...[const SizedBox(width: 8), trailing!],
              if (chevron ?? (onTap != null && trailing == null && enabled)) ...[
                const SizedBox(width: 4),
                const Icon(Icons.chevron_right_rounded, size: 20, color: LX.ghost),
              ],
            ]),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- type + labels

class Eyebrow extends StatelessWidget {
  const Eyebrow(this.text, {super.key, this.color = LX.faint});
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Text(
        text.toUpperCase(),
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, letterSpacing: 1.4, color: color),
      );
}

/// Large page title with an optional subline and an action on the right.
class PageHeader extends StatelessWidget {
  const PageHeader(this.title, {super.key, this.sub, this.trailing});
  final String title;
  final String? sub;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 10, 0, 18),
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: Theme.of(context).textTheme.headlineMedium),
              if (sub != null) ...[
                const SizedBox(height: 4),
                Text(sub!, style: const TextStyle(color: LX.muted, fontSize: 13.5, fontFeatures: LX.tabular)),
              ],
            ]),
          ),
          if (trailing != null) ...[const SizedBox(width: 12), trailing!],
        ]),
      );
}

/// Small secondary button for a page header ("+ New").
class HeaderButton extends StatelessWidget {
  const HeaderButton({super.key, required this.label, required this.icon, required this.onTap});
  final String label;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
        style: OutlinedButton.styleFrom(minimumSize: const Size(0, 38), padding: const EdgeInsets.fromLTRB(10, 0, 14, 0)),
        onPressed: onTap,
        icon: Icon(icon, size: 18),
        label: Text(label),
      );
}

/// Group heading: small title and an optional count or action on the right.
class SectionTitle extends StatelessWidget {
  const SectionTitle(this.title, {super.key, this.trailing, this.padding = const EdgeInsets.fromLTRB(4, 26, 4, 10)});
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

/// Muted count next to a section title.
class Count extends StatelessWidget {
  const Count(this.n, {super.key});
  final int n;

  @override
  Widget build(BuildContext context) =>
      Text('$n', style: const TextStyle(color: LX.faint, fontSize: 13, fontFeatures: LX.tabular));
}

/// Small rounded label: a status colour wash, a hairline ring and an optional dot or icon.
class Pill extends StatelessWidget {
  const Pill(this.label, {super.key, this.color = LX.muted, this.dot = false, this.live = false, this.icon, this.dense = false});
  final String label;
  final Color color;
  final bool dot, live, dense;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Container(
        height: dense ? 22 : 26,
        padding: EdgeInsets.symmetric(horizontal: dense ? 8 : 10),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(99),
          border: Border.all(color: color.withValues(alpha: 0.22)),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (dot) ...[LiveDot(color: color, live: live), const SizedBox(width: 7)],
          if (icon != null) ...[Icon(icon, size: dense ? 12 : 13, color: color), const SizedBox(width: 5)],
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: Color.lerp(color, Colors.white, 0.25),
                fontSize: dense ? 11 : 12,
                fontWeight: FontWeight.w500,
                height: 1,
              ),
            ),
          ),
        ]),
      );
}

/// A small status dot; when [live] it softly pulses (something is happening right now).
class LiveDot extends StatefulWidget {
  const LiveDot({super.key, required this.color, this.live = false, this.size = 6});
  final Color color;
  final bool live;
  final double size;

  @override
  State<LiveDot> createState() => _LiveDotState();
}

class _LiveDotState extends State<LiveDot> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600));

  @override
  void initState() {
    super.initState();
    if (widget.live) _c.repeat();
  }

  @override
  void didUpdateWidget(LiveDot old) {
    super.didUpdateWidget(old);
    if (widget.live && !_c.isAnimating) _c.repeat();
    if (!widget.live && _c.isAnimating) _c.stop();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dot = Container(
      width: widget.size,
      height: widget.size,
      decoration: BoxDecoration(color: widget.color, shape: BoxShape.circle),
    );
    if (!widget.live) return dot;
    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
        AnimatedBuilder(
          animation: _c,
          builder: (context, _) {
            final t = Curves.easeOut.transform(_c.value);
            return Transform.scale(
              scale: 1 + 1.6 * t,
              child: Container(
                width: widget.size,
                height: widget.size,
                decoration: BoxDecoration(color: widget.color.withValues(alpha: 0.55 * (1 - t)), shape: BoxShape.circle),
              ),
            );
          },
        ),
        dot,
      ]),
    );
  }
}

Color statusColor(String status) => switch (status) {
      'AVAILABLE' => LX.emerald,
      'ACTIVE' => LX.sky,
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
  Widget build(BuildContext context) => Pill(
        statusText(label),
        color: statusColor(label),
        dot: true,
        live: label == 'ACTIVE' || label == 'LOCKED' || label == 'EXPIRED',
      );
}

/// Neutral icon square (as the web's .icon-tile). Colour is for the glyph only, and rarely.
class IconTile extends StatelessWidget {
  const IconTile(this.icon, {super.key, this.color = LX.soft, this.size = 40});
  final IconData icon;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(size * 0.28),
          color: LX.fill,
          border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
        ),
        child: Icon(icon, color: color, size: size * 0.48),
      );
}

/// Initials in a neutral circle.
class Avatar extends StatelessWidget {
  const Avatar(this.name, {super.key, this.size = 38});
  final String name;
  final double size;

  @override
  Widget build(BuildContext context) {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    final initials = parts.isEmpty ? '?' : parts.take(2).map((p) => p[0].toUpperCase()).join();
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.white.withValues(alpha: 0.06),
        border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
      ),
      child: Text(initials, style: TextStyle(fontWeight: FontWeight.w600, fontSize: size * 0.34, color: LX.soft)),
    );
  }
}

/// Label on the left, value on the right.
class KeyValue extends StatelessWidget {
  const KeyValue(this.k, this.v, {super.key, this.color, this.strong = false});
  final String k, v;
  final Color? color;
  final bool strong;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(children: [
          Expanded(child: Text(k, style: const TextStyle(color: LX.muted, fontSize: 13.5))),
          const SizedBox(width: 12),
          Text(
            v,
            style: TextStyle(
              color: color ?? LX.text,
              fontWeight: strong ? FontWeight.w600 : FontWeight.w500,
              fontSize: strong ? 16 : 14,
              letterSpacing: strong ? -0.2 : 0,
              fontFeatures: LX.tabular,
            ),
          ),
        ]),
      );
}

/// One line of status or warning: a small icon and text in the status colour. No box.
class Notice extends StatelessWidget {
  const Notice(this.text, {super.key, this.icon = Icons.info_outline_rounded, this.color = LX.muted});
  final String text;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(padding: const EdgeInsets.only(top: 1.5), child: Icon(icon, size: 15, color: color)),
        const SizedBox(width: 8),
        Expanded(
          child: Text(text, style: TextStyle(color: Color.lerp(color, Colors.white, 0.15), fontSize: 12.5, height: 1.4)),
        ),
      ]);
}

/// Bottom-sheet header: title, optional subline, and a close button.
class SheetHeader extends StatelessWidget {
  const SheetHeader(this.title, {super.key, this.sub});
  final String title;
  final String? sub;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 20),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: Theme.of(context).textTheme.titleLarge),
              if (sub != null) ...[
                const SizedBox(height: 4),
                Text(sub!, style: const TextStyle(color: LX.muted, fontSize: 13.5, height: 1.4)),
              ],
            ]),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 32,
            height: 32,
            child: IconButton(
              padding: EdgeInsets.zero,
              style: IconButton.styleFrom(backgroundColor: LX.fill, shape: const CircleBorder()),
              tooltip: 'Close',
              onPressed: () => Navigator.of(context).maybePop(),
              icon: const Icon(Icons.close_rounded, size: 17),
            ),
          ),
        ]),
      );
}

/// Opens [child] in a scrollable bottom sheet that moves up with the keyboard.
Future<T?> showAppSheet<T>(BuildContext context, Widget child) => showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      // useSafeArea guards only the top and sides: the bottom keeps clear of the keyboard and the
      // system navigation bar here.
      builder: (sheet) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(sheet).bottom),
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            20,
            0,
            20,
            24 + (MediaQuery.viewInsetsOf(sheet).bottom > 0 ? 0 : MediaQuery.viewPaddingOf(sheet).bottom),
          ),
          child: child,
        ),
      ),
    );

// ---------------------------------------------------------------- countdown ring

/// Thin progress ring around the time left.
class CountdownRing extends StatelessWidget {
  const CountdownRing({
    super.key,
    required this.progress,
    required this.color,
    required this.child,
    this.size = 280,
    this.stroke = 6,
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
    final arcRect = (Offset.zero & size).deflate(stroke / 2 + 2);
    canvas.drawArc(
      arcRect,
      0,
      math.pi * 2,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..color = Colors.white.withValues(alpha: 0.06),
    );
    if (progress <= 0) return;
    canvas.drawArc(
      arcRect,
      -math.pi / 2,
      math.pi * 2 * progress,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = stroke
        ..color = color,
    );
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
    this.textInputAction,
  });

  final TextEditingController controller;
  final InputDecoration decoration;
  final TextInputType? keyboardType;
  final int? maxLength;
  final bool autofocus;
  final Iterable<String>? autofillHints;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final TextInputAction? textInputAction;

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
        textInputAction: widget.textInputAction,
        decoration: widget.decoration.copyWith(
          suffixIcon: IconButton(
            tooltip: _hidden ? 'Show' : 'Hide',
            icon: Icon(_hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined, size: 19),
            color: LX.faint,
            onPressed: () => setState(() => _hidden = !_hidden),
          ),
        ),
      );
}

/// Paid vs. Unpaid (add to utang): a two-way segmented control.
class PaidToggle extends StatelessWidget {
  const PaidToggle({super.key, required this.paid, required this.onChanged});
  final bool paid;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => Segmented<bool>(
        value: paid,
        onChanged: onChanged,
        options: const [(true, 'Paid', LX.emerald), (false, 'Utang', LX.amber)],
      );
}

/// Segmented control with a sliding thumb; each option can carry a status dot colour.
class Segmented<T> extends StatelessWidget {
  const Segmented({super.key, required this.value, required this.onChanged, required this.options});
  final T value;
  final ValueChanged<T> onChanged;
  final List<(T, String, Color?)> options;

  @override
  Widget build(BuildContext context) {
    final i = math.max(0, options.indexWhere((o) => o.$1 == value));
    return Container(
      height: 44,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.30),
        borderRadius: BorderRadius.circular(LX.rControl),
        border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
      ),
      child: LayoutBuilder(builder: (context, box) {
        final w = box.maxWidth / options.length;
        return Stack(children: [
          AnimatedPositioned(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            left: w * i,
            top: 0,
            bottom: 0,
            width: w,
            child: Container(
              decoration: BoxDecoration(
                color: const Color(0xFF26262B),
                borderRadius: BorderRadius.circular(9),
                border: Border.all(color: Colors.white.withValues(alpha: 0.09)),
                boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.4), blurRadius: 3, offset: const Offset(0, 1))],
              ),
            ),
          ),
          Row(children: [
            for (final o in options)
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onChanged(o.$1),
                  child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    if (o.$3 != null) ...[
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: o.$1 == value ? o.$3 : o.$3!.withValues(alpha: 0.35),
                        ),
                      ),
                      const SizedBox(width: 8),
                    ],
                    AnimatedDefaultTextStyle(
                      duration: const Duration(milliseconds: 180),
                      style: TextStyle(
                        fontFamily: LX.font,
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: o.$1 == value ? LX.text : LX.faint,
                      ),
                      child: Text(o.$2),
                    ),
                  ]),
                ),
              ),
          ]),
        ]);
      }),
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
        // One scrolling row of presets (a wrapped second row looks accidental on small phones).
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          clipBehavior: Clip.none,
          child: Row(
            children: [
              for (final (i, p) in presets.indexed) ...[
                if (i > 0) const SizedBox(width: 6),
                ChoiceChip(
                  label: Text(p.$1),
                  selected: seconds == p.$2,
                  labelStyle: TextStyle(
                    fontWeight: seconds == p.$2 ? FontWeight.w600 : FontWeight.w500,
                    color: seconds == p.$2 ? LX.ink950 : LX.soft,
                    fontFeatures: LX.tabular,
                  ),
                  onSelected: (_) => onChanged(p.$2),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            _Stepper(label: 'Hours', value: h, max: 72, onChanged: (v) => onChanged(v * 3600 + m * 60)),
            const SizedBox(width: 8),
            _Stepper(label: 'Minutes', value: m, max: 59, step: 5, onChanged: (v) => onChanged(h * 3600 + v * 60)),
          ],
        ),
        const SizedBox(height: 14),
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(seconds == 0 ? 'Nothing added' : formatDuration(seconds),
                  style: const TextStyle(color: LX.soft, fontWeight: FontWeight.w500)),
              const SizedBox(height: 2),
              Text(free ? 'Test time is free' : '₱${ratePerHour.toStringAsFixed(0)} per hour · billed per minute',
                  style: const TextStyle(color: LX.faint, fontSize: 12)),
            ]),
          ),
          Text(
            free ? '₱0.00' : formatPeso(priceFor(seconds)),
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600, fontFeatures: LX.tabular, letterSpacing: -0.5),
          ),
        ]),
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
  Widget build(BuildContext context) {
    Widget btn(IconData icon, VoidCallback? onTap) => SizedBox(
          width: 40,
          height: 40,
          child: IconButton(
            padding: EdgeInsets.zero,
            onPressed: onTap,
            icon: Icon(icon, size: 18),
            color: LX.soft,
            disabledColor: LX.ghost,
          ),
        );
    return Expanded(
      child: Container(
        height: 56,
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.30),
          borderRadius: BorderRadius.circular(LX.rControl),
          border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
        ),
        child: Row(
          children: [
            btn(Icons.remove_rounded, value > 0 ? () => onChanged((value - step).clamp(0, max)) : null),
            Expanded(
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Text('$value',
                    style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w600, fontFeatures: LX.tabular, height: 1.1)),
                Text(label, style: const TextStyle(fontSize: 11, color: LX.faint)),
              ]),
            ),
            btn(Icons.add_rounded, value < max ? () => onChanged((value + step).clamp(0, max)) : null),
          ],
        ),
      ),
    );
  }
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
      final key = math.min(72.0, (box.maxWidth - 48) / 3);
      Widget button(String k) => SizedBox(
            width: key,
            height: key,
            child: k.isEmpty
                ? null
                : Material(
                    color: k == '⌫' ? Colors.transparent : Colors.white.withValues(alpha: 0.045),
                    shape: CircleBorder(
                      side: k == '⌫' ? BorderSide.none : BorderSide(color: Colors.white.withValues(alpha: 0.07)),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => _tap(k),
                      child: Center(
                        child: k == '⌫'
                            ? const Icon(Icons.backspace_outlined, color: LX.muted, size: 22)
                            : Text(k,
                                style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w400, fontFeatures: LX.tabular)),
                      ),
                    ),
                  ),
          );
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: 22,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < dots; i++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 140),
                    margin: const EdgeInsets.symmetric(horizontal: 7),
                    width: 11,
                    height: 11,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: i < pin.length ? (error ? LX.red : LX.text) : Colors.transparent,
                      border: Border.all(
                        color: i < pin.length ? Colors.transparent : Colors.white.withValues(alpha: 0.28),
                        width: 1.3,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 22),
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

/// The app's ScaffoldMessenger (set on MaterialApp), for toasts that have no BuildContext.
final toastKey = GlobalKey<ScaffoldMessengerState>();

/// A toast from anywhere, e.g. for a save the server refused after the screen moved on.
void toastGlobal(String text, {bool error = false}) {
  final m = toastKey.currentState;
  if (m != null) _showToast(m, text, error);
}

void toast(BuildContext context, String text, {bool error = false}) =>
    _showToast(ScaffoldMessenger.of(context), text, error);

void _showToast(ScaffoldMessengerState messenger, String text, bool error) {
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      duration: Duration(milliseconds: error ? 6000 : 3200),
      content: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: Icon(error ? Icons.error_outline_rounded : Icons.check_circle_outline_rounded,
              size: 17, color: error ? LX.red : LX.emerald),
        ),
        const SizedBox(width: 10),
        Expanded(child: Text(text)),
      ]),
    ));
}
