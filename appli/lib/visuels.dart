// Maquette 2.2-E (validée le 24/12/2026) : des cartes avec un visuel, partout dans les parcours.
// Formats à l'échelle avec le fichier du client (repère : personne de 1,70 m, téléphone, assiette), papier (finition et épaisseur),
// couleur ou noir et blanc, recto verso, finitions (agrafes, spirale, plastification, ourlet…). Utilisé par tous les parcours.
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'theme.dart';

const _bordV = Color(0xFFDFE4DB);
const _gris = Color(0xFF9AA394);

/// Une carte de choix avec son dessin : titre, sous-titre et prix dessous (2 par ligne avec [GrilleV])
class CarteV extends StatelessWidget {
  final bool on, off;
  final Widget visuel;
  final String titreTxt;
  final String? sous, px, puce;
  final VoidCallback? onTap;
  final double haut;
  const CarteV(this.on, this.visuel, this.titreTxt, {super.key, this.sous, this.px, this.onTap, this.off = false, this.puce, this.haut = 104});
  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: off ? null : onTap,
        child: Opacity(
          opacity: off ? .45 : 1,
          child: Container(
            padding: const EdgeInsets.fromLTRB(8, 10, 8, 10),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: on ? kN : _bordV, width: on ? 3 : 1.5), boxShadow: on ? const [BoxShadow(color: kV, spreadRadius: 3)] : null),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              SizedBox(height: haut, child: Center(child: visuel)),
              const SizedBox(height: 6),
              Text(titreTxt, textAlign: TextAlign.center, style: titre(15)),
              if (sous != null && sous!.isNotEmpty) Text(sous!, textAlign: TextAlign.center, style: texte(12, c: kG)),
              if (px != null && px!.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 3), child: Text(px!, style: titre(13.5))),
              if (puce != null) Container(margin: const EdgeInsets.only(top: 4), padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1), decoration: BoxDecoration(color: kD, borderRadius: BorderRadius.circular(99)), child: Text(puce!, style: texte(11, w: FontWeight.w700))),
            ]),
          ),
        ),
      );
}

/// Grille de cartes : [col] par ligne (2 par défaut, 3 pour les petites cartes)
class GrilleV extends StatelessWidget {
  final List<Widget> cartes;
  final int col;
  const GrilleV(this.cartes, {super.key, this.col = 2});
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (_, bc) {
        final n = bc.maxWidth > 560 ? col + 1 : col, w = (bc.maxWidth - 10 * (n - 1)) / n;
        return Padding(padding: const EdgeInsets.only(top: 9), child: Wrap(spacing: 10, runSpacing: 10, children: [for (final c in cartes) SizedBox(width: w, child: c)]));
      });
}

/// Le fichier du client dans un cadre (ou une feuille blanche s'il n'y en a pas)
Widget _feuille(ui.Image? img, double w, double h, {bool nb = false, bool on = true, Color? bord}) {
  Widget im = img == null ? const SizedBox() : RawImage(image: img, fit: BoxFit.cover, width: w, height: h);
  if (nb && img != null) im = ColorFiltered(colorFilter: const ColorFilter.matrix([.2126, .7152, .0722, 0, 0, .2126, .7152, .0722, 0, 0, .2126, .7152, .0722, 0, 0, 0, 0, 0, 1, 0]), child: im);
  return Container(
    width: w,
    height: h,
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(color: Colors.white, border: Border.all(color: bord ?? (on ? kN : const Color(0xFFB7BFB2)), width: on ? 1.6 : 1.2), boxShadow: const [BoxShadow(color: Color(0x22000000), blurRadius: 3, offset: Offset(0, 1))]),
    child: Opacity(opacity: on ? 1 : .55, child: im),
  );
}

/// Format à l'échelle : [w]×[h] en mm, tous les formats de la question dessinés à la même échelle ([maxMm] = le plus grand côté de la question).
/// [repere] : 'personne' (1,70 m), 'telephone' (15 cm) ou 'assiette' (27 cm), dessiné à côté à la même échelle.
class VFormat extends StatelessWidget {
  final double w, h, maxMm;
  final ui.Image? img;
  final bool on, rond;
  final String? repere;
  final double boite;
  const VFormat(this.w, this.h, this.maxMm, {super.key, this.img, this.on = false, this.repere, this.boite = 96, this.rond = false});
  @override
  Widget build(BuildContext context) {
    final rep = switch (repere) { 'personne' => (430.0, 1700.0), 'telephone' => (72.0, 150.0), 'assiette' => (270.0, 270.0), _ => null };
    final ref = math.max(maxMm, rep == null ? 0 : rep.$2), k = boite / ref;
    final fw = math.max(6.0, w * k), fh = math.max(6.0, h * k);
    final feuille = rond
        ? Container(width: fw, height: fh, clipBehavior: Clip.antiAlias, decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white, border: Border.all(color: on ? kN : const Color(0xFFB7BFB2), width: 1.4)), child: img == null ? null : Opacity(opacity: on ? 1 : .55, child: RawImage(image: img, fit: BoxFit.cover)))
        : _feuille(img, fw, fh, on: on);
    if (rep == null) return feuille;
    return Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
      feuille,
      SizedBox(width: math.max(6, boite * .08)),
      SizedBox(width: math.max(10, rep.$1 * k), height: rep.$2 * k, child: CustomPaint(painter: _Repere(repere!))),
    ]);
  }
}

class _Repere extends CustomPainter {
  final String sorte;
  _Repere(this.sorte);
  @override
  void paint(Canvas c, Size s) {
    final p = Paint()..color = const Color(0xFF3A3F39);
    if (sorte == 'personne') {
      final r = s.width * .22;
      c.drawCircle(Offset(s.width / 2, r), r, p);
      c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(s.width * .2, r * 2.3, s.width * .6, s.height * .42), Radius.circular(s.width * .18)), p);
      c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(s.width * .22, s.height * .52, s.width * .25, s.height * .48), Radius.circular(s.width * .1)), p);
      c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(s.width * .53, s.height * .52, s.width * .25, s.height * .48), Radius.circular(s.width * .1)), p);
    } else if (sorte == 'telephone') {
      c.drawRRect(RRect.fromRectAndRadius(Offset.zero & s, Radius.circular(s.width * .18)), p);
      c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(s.width * .1, s.height * .07, s.width * .8, s.height * .86), Radius.circular(s.width * .08)), Paint()..color = const Color(0xFF8FA3B5));
    } else {
      c.drawOval(Offset.zero & s, Paint()..color = Colors.white);
      c.drawOval(Offset.zero & s, Paint()..color = _gris..style = PaintingStyle.stroke..strokeWidth = 1.4);
      c.drawOval(Rect.fromCenter(center: s.center(Offset.zero), width: s.width * .62, height: s.height * .62), Paint()..color = _gris..style = PaintingStyle.stroke..strokeWidth = 1);
    }
  }

  @override
  bool shouldRepaint(_Repere o) => o.sorte != sorte;
}

/// Couleur ou noir et blanc : le fichier du client
Widget vCouleur(ui.Image? img, bool nb, {bool on = false, bool mixte = false}) => Stack(clipBehavior: Clip.none, children: [
      _feuille(img, 60, 82, nb: nb, on: on),
      if (mixte) Positioned(right: -14, bottom: -4, child: _feuille(img, 42, 58, nb: true, on: on)),
    ]);

/// Finition du papier : mat (sans reflet), demi-mat, brillant (reflet), satiné
class VPapier extends StatelessWidget {
  final String fin; // mat | demi | brillant | satine
  final ui.Image? img;
  final bool on;
  const VPapier(this.fin, {super.key, this.img, this.on = false});
  @override
  Widget build(BuildContext context) {
    final a = switch (fin) { 'brillant' => .75, 'demi' => .38, 'satine' => .26, _ => 0.0 };
    return Stack(children: [
      _feuille(img, 66, 90, on: on),
      if (a > 0)
        Positioned.fill(
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, stops: const [0, .38, .5, .62, 1], colors: [Colors.white.withValues(alpha: 0), Colors.white.withValues(alpha: a * .3), Colors.white.withValues(alpha: a), Colors.white.withValues(alpha: a * .3), Colors.white.withValues(alpha: 0)]),
              ),
            ),
          ),
        ),
    ]);
  }
}

/// Épaisseur du papier, dessinée de profil : plus le grammage est grand, plus le trait est épais
Widget vEpaisseur(int g, {bool on = false}) {
  final e = (1.2 + (g.clamp(70, 400) - 70) / 330 * 7.5).toDouble(), n = g >= 250 ? 3 : g >= 120 ? 3 : 2;
  return Column(mainAxisSize: MainAxisSize.min, children: [
    for (var i = 0; i < n; i++)
      Container(width: 86, height: e, margin: EdgeInsets.only(bottom: 3, left: i * 4.0, right: (n - 1 - i) * 4.0), decoration: BoxDecoration(color: on ? kN : const Color(0xFF6B7368), borderRadius: BorderRadius.circular(e))),
  ]);
}

/// Grammage lu dans le nom d'un papier (« 135 g », « gloss_135g ») ; 0 si inconnu
int grammageDe(String s) => int.tryParse(RegExp(r'(\d{2,3})\s*g').firstMatch(s)?.group(1) ?? '') ?? 0;

/// Recto seul ou recto verso : une feuille, ou deux faces qui se suivent
Widget vRecto(ui.Image? img, bool rv, {bool on = false}) => rv
    ? Stack(clipBehavior: Clip.none, children: [
        Transform.translate(offset: const Offset(14, -8), child: Transform.rotate(angle: .08, child: _feuille(img, 54, 74, on: on, nb: false))),
        _feuille(img, 54, 74, on: on),
        Positioned(right: -22, top: -14, child: Container(padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1), decoration: BoxDecoration(color: kN, borderRadius: BorderRadius.circular(6)), child: Text('2 faces', style: texte(9.5, c: Colors.white, w: FontWeight.w700)))),
      ])
    : _feuille(img, 56, 78, on: on);

/// Finitions : aucune, agrafes, spirale, plastification, pliage, coins arrondis, ourlet…
class VFinition extends StatelessWidget {
  final String sorte; // aucune | agrafe | spirale | plastif | pli | coins | piqure
  final ui.Image? img;
  final bool on;
  const VFinition(this.sorte, {super.key, this.img, this.on = false});
  @override
  Widget build(BuildContext context) {
    const w = 64.0, h = 88.0;
    final base = _feuille(sorte == 'aucune' ? null : img, w, h, on: on, bord: sorte == 'plastif' ? const Color(0xFF7FB3E0) : null);
    return SizedBox(
      width: w + 18,
      height: h + 6,
      child: Stack(alignment: Alignment.center, children: [
        if (sorte == 'plastif') Container(width: w + 10, height: h + 10, decoration: BoxDecoration(color: const Color(0x337FB3E0), borderRadius: BorderRadius.circular(5), border: Border.all(color: const Color(0xFF7FB3E0), width: 1.5))),
        base,
        if (sorte == 'aucune') Container(width: 22, height: 2, color: _gris),
        Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: _Fin(sorte, w, h)))),
      ]),
    );
  }
}

class _Fin extends CustomPainter {
  final String sorte;
  final double w, h;
  _Fin(this.sorte, this.w, this.h);
  @override
  void paint(Canvas c, Size s) {
    final x0 = (s.width - w) / 2, y0 = (s.height - h) / 2;
    final p = Paint()..color = kN..strokeWidth = 2.4..style = PaintingStyle.stroke..strokeCap = StrokeCap.round;
    switch (sorte) {
      case 'agrafe':
        c.drawLine(Offset(x0 + 7, y0 + h * .2), Offset(x0 + 7, y0 + h * .2 + 10), p);
        c.drawLine(Offset(x0 + 7, y0 + h * .7), Offset(x0 + 7, y0 + h * .7 + 10), p);
      case 'piqure':
        c.drawLine(Offset(x0 + w / 2, y0 + h * .22), Offset(x0 + w / 2, y0 + h * .22 + 10), p);
        c.drawLine(Offset(x0 + w / 2, y0 + h * .68), Offset(x0 + w / 2, y0 + h * .68 + 10), p);
        c.drawLine(Offset(x0 + w / 2, y0), Offset(x0 + w / 2, y0 + h), Paint()..color = _gris..strokeWidth = 1);
      case 'spirale':
        final q = Paint()..color = kN..strokeWidth = 1.6..style = PaintingStyle.stroke;
        for (var y = y0 + 5; y < y0 + h - 3; y += 6.2) {
          c.drawOval(Rect.fromLTWH(x0 - 5, y, 9, 5), q);
        }
      case 'pli':
        c.drawLine(Offset(x0 + w / 2, y0), Offset(x0 + w / 2, y0 + h), Paint()..color = _gris..strokeWidth = 1.2);
      case 'pli3':
        for (final f in [1 / 3, 2 / 3]) {
          c.drawLine(Offset(x0 + w * f, y0), Offset(x0 + w * f, y0 + h), Paint()..color = _gris..strokeWidth = 1.2);
        }
    }
  }

  @override
  bool shouldRepaint(_Fin o) => o.sorte != sorte;
}
