import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';

class LoyxkyLogo extends StatelessWidget {
  const LoyxkyLogo({super.key, this.size = 40});
  final double size;

  @override
  Widget build(BuildContext context) =>
      SvgPicture.asset('assets/images/logo.svg', width: size, height: size, semanticsLabel: 'LOYXKY');
}

/// Animated splash: centered horizontal split —
/// logo LEFT of center, "LOYXKY" + "SMART DEVICE RENTAL" RIGHT of center.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, required this.onDone});
  final VoidCallback onDone;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1900))
    ..forward().whenComplete(() => Future.delayed(const Duration(milliseconds: 250), widget.onDone));

  Animation<double> _iv(double a, double b, [Curve curve = Curves.easeOutCubic]) =>
      CurvedAnimation(parent: _c, curve: Interval(a, b, curve: curve));

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final logo = _iv(0.0, 0.45, Curves.elasticOut);
    final logoFade = _iv(0.0, 0.25);
    final divider = _iv(0.25, 0.5);
    final title = _iv(0.3, 0.7);
    final sub = _iv(0.55, 0.9);
    return Scaffold(
      backgroundColor: LX.ink950,
      body: AnimatedBuilder(
        animation: _c,
        builder: (context, _) => Stack(
          alignment: Alignment.center,
          children: [
            Opacity(
              opacity: logoFade.value * 0.9,
              child: Container(
                width: 320 * (0.5 + 0.5 * logoFade.value),
                height: 320 * (0.5 + 0.5 * logoFade.value),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(colors: [LX.brand.withValues(alpha: 0.18), Colors.transparent]),
                ),
              ),
            ),
            Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Opacity(
                    opacity: logoFade.value,
                    child: Transform.translate(
                      offset: Offset(-32 * (1 - logoFade.value), 0),
                      child: Transform.scale(scale: 0.6 + 0.4 * logo.value, child: const LoyxkyLogo(size: 84)),
                    ),
                  ),
                  const SizedBox(width: 18),
                  Container(
                    width: 1.5,
                    height: 64 * divider.value,
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Colors.transparent, LX.brand, Colors.transparent],
                      ),
                    ),
                  ),
                  const SizedBox(width: 18),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Opacity(
                        opacity: title.value,
                        child: Transform.translate(
                          offset: Offset(32 * (1 - title.value), 0),
                          child: ShaderMask(
                            shaderCallback: (r) =>
                                const LinearGradient(colors: [Colors.white, LX.brand, LX.sky]).createShader(r),
                            child: Text(
                              'LOYXKY',
                              style: TextStyle(
                                fontSize: 48,
                                fontWeight: FontWeight.w900,
                                color: Colors.white,
                                letterSpacing: 8 * (1 - title.value),
                                height: 1,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Opacity(
                        opacity: sub.value,
                        child: const Text(
                          'SMART DEVICE RENTAL',
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 3.5, color: LX.muted),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
