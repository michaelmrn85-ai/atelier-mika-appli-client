import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'theme.dart';

/// Écran de lancement : le M apparaît, « Atelier Mika » juste dessous, barre de chargement en bas
class Splash extends StatefulWidget {
  const Splash({super.key});
  @override
  State<Splash> createState() => _SplashState();
}

class _SplashState extends State<Splash> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 4400))..forward();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Animation<double> _i(double a, double b) =>
      CurvedAnimation(parent: _c, curve: Interval(a, b, curve: Curves.easeOutCubic));

  @override
  Widget build(BuildContext context) {
    final m = _i(0.0, 0.25), txt = _i(0.3, 0.5), barre = _i(0.5, 1.0);
    return Scaffold(
      backgroundColor: Colors.white,
      body: AnimatedBuilder(
        animation: _c,
        builder: (_, __) => Stack(children: [
          Align(
            alignment: const Alignment(0, -0.1),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Opacity(
                opacity: m.value,
                child: Transform.scale(
                    scale: 0.85 + 0.15 * m.value,
                    child: SvgPicture.asset('assets/logo/m-noir-vert.svg', width: 170, height: 91)),
              ),
              const SizedBox(height: 20),
              Opacity(
                opacity: txt.value,
                child: Transform.translate(
                  offset: Offset(0, 14 * (1 - txt.value)),
                  // « Atelier Mika » : partie basse du logo complet, comme sur la maquette
                  child: SizedBox(
                    width: 220,
                    height: 76,
                    child: Stack(clipBehavior: Clip.hardEdge, children: [
                      Positioned(
                          left: -172,
                          top: 0,
                          width: 392,
                          child: SvgPicture.asset('assets/logo/logo-complet-noir-vert.svg', fit: BoxFit.fitWidth)),
                    ]),
                  ),
                ),
              ),
            ]),
          ),
          Positioned(
            bottom: 48,
            left: 0,
            right: 0,
            child: Center(
              child: Container(
                width: 180,
                height: 6,
                decoration: BoxDecoration(color: const Color(0xFFE6EAE0), borderRadius: BorderRadius.circular(3)),
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(
                  widthFactor: barre.value,
                  child: Container(decoration: BoxDecoration(color: kV, borderRadius: BorderRadius.circular(3))),
                ),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}
