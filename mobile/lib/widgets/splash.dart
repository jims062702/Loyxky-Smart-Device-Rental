import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import 'common.dart';

const appName = 'HULAM KO!';

/// The HULAM KO! mascot logo (transparent PNG).
class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.size = 40});
  final double size;

  @override
  Widget build(BuildContext context) => Image.asset(
        'assets/images/logo.png',
        height: size,
        width: size * 0.853, // logo aspect (780 × 914)
        fit: BoxFit.contain,
        filterQuality: FilterQuality.medium,
        semanticLabel: appName,
      );
}

/// "HULAM KO!" set in Inter: plain white, tight and confident.
class Wordmark extends StatelessWidget {
  const Wordmark({super.key, this.size = 22, this.color = LX.text});
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => Text(
        appName,
        style: TextStyle(
          fontSize: size,
          fontWeight: FontWeight.w700,
          letterSpacing: size * 0.01,
          color: color,
          height: 1,
        ),
      );
}

/// Splash: the logo settles in, then the wordmark and tagline fade up.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, required this.onDone});
  final VoidCallback onDone;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1300))
    ..forward().whenComplete(() => Future.delayed(const Duration(milliseconds: 250), widget.onDone));

  Animation<double> _iv(double a, double b) => CurvedAnimation(parent: _c, curve: Interval(a, b, curve: Curves.easeOutCubic));

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final logo = _iv(0.0, 0.55);
    final title = _iv(0.30, 0.80);
    final sub = _iv(0.50, 1.0);
    Widget rise(Animation<double> a, double dy, Widget child) => Opacity(
          opacity: a.value,
          child: Transform.translate(offset: Offset(0, dy * (1 - a.value)), child: child),
        );
    return Scaffold(
      body: Backdrop(
        tone: Tone.brand,
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, _) => Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                rise(logo, 14, Transform.scale(scale: 0.94 + 0.06 * logo.value, child: const AppLogo(size: 112))),
                const SizedBox(height: 22),
                rise(title, 8, const Wordmark(size: 30)),
                const SizedBox(height: 10),
                rise(sub, 6, const Text('Phone rental, on time.', style: TextStyle(color: LX.faint, fontSize: 14))),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
