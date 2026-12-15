import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import 'common.dart';

const appName = 'HULAM KO!';

/// The HULAM KO! mascot logo (transparent PNG), with an optional cyan/orange halo.
class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.size = 40, this.glow = false});
  final double size;
  final bool glow;

  @override
  Widget build(BuildContext context) {
    final img = Image.asset(
      'assets/images/logo.png',
      height: size,
      width: size * 0.853, // logo aspect (780 × 914)
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
      semanticLabel: appName,
    );
    if (!glow) return img;
    return SizedBox(
      width: size * 1.5,
      height: size * 1.3,
      child: Stack(alignment: Alignment.center, children: [
        Positioned(
          left: 0,
          child: _Halo(color: LX.brand, size: size * 0.95),
        ),
        Positioned(
          right: 0,
          child: _Halo(color: LX.accent, size: size * 0.95),
        ),
        img,
      ]),
    );
  }
}

class _Halo extends StatelessWidget {
  const _Halo({required this.color, required this.size});
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(colors: [color.withValues(alpha: 0.30), color.withValues(alpha: 0)]),
        ),
      );
}

/// "HULAM KO!" wordmark with the brand gradient.
class Wordmark extends StatelessWidget {
  const Wordmark({super.key, this.size = 22, this.spacing = 0.5});
  final double size, spacing;

  @override
  Widget build(BuildContext context) => ShaderMask(
        shaderCallback: (r) => const LinearGradient(colors: [Colors.white, Color(0xFFE0F7FB), Color(0xFFFFE3CC)]).createShader(r),
        child: Text(
          appName,
          style: TextStyle(
            fontSize: size,
            fontWeight: FontWeight.w800,
            letterSpacing: spacing,
            color: Colors.white,
            height: 1,
          ),
        ),
      );
}

/// Animated splash: logo rises in with its halo, then the wordmark and tagline.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, required this.onDone});
  final VoidCallback onDone;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1700))
    ..forward().whenComplete(() => Future.delayed(const Duration(milliseconds: 200), widget.onDone));

  Animation<double> _iv(double a, double b, [Curve curve = Curves.easeOutCubic]) =>
      CurvedAnimation(parent: _c, curve: Interval(a, b, curve: curve));

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final logo = _iv(0.0, 0.5, Curves.easeOutBack);
    final fade = _iv(0.0, 0.3);
    final title = _iv(0.35, 0.75);
    final sub = _iv(0.55, 0.95);
    return Scaffold(
      body: Backdrop(
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, _) => Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Opacity(
                  opacity: fade.value,
                  child: Transform.translate(
                    offset: Offset(0, 24 * (1 - logo.value)),
                    child: Transform.scale(scale: 0.82 + 0.18 * logo.value, child: const AppLogo(size: 150, glow: true)),
                  ),
                ),
                const SizedBox(height: 18),
                Opacity(
                  opacity: title.value,
                  child: Transform.translate(
                    offset: Offset(0, 12 * (1 - title.value)),
                    child: Wordmark(size: 40, spacing: 1 + 5 * (1 - title.value)),
                  ),
                ),
                const SizedBox(height: 10),
                Opacity(
                  opacity: sub.value,
                  child: const Eyebrow('Phone rental · On time, every time', color: LX.muted),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
