import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:google_fonts/google_fonts.dart';
import 'etat.dart';

const kV = Color(0xFF79FF22);
const kN = Color(0xFF0D0F0D);
const kG = Color(0xFF5B6358);
const kT = Color(0xFFE3E8DF);
const kD = Color(0xFFF1FFE5);

TextStyle titre(double s, {Color c = kN}) =>
    GoogleFonts.outfit(fontSize: s, fontWeight: FontWeight.w800, color: c, height: 1.15);
TextStyle texte(double s, {Color c = kN, FontWeight w = FontWeight.w400}) =>
    GoogleFonts.inter(fontSize: s, fontWeight: w, color: c, height: 1.35);

ThemeData theme() => ThemeData(
      useMaterial3: true,
      scaffoldBackgroundColor: Colors.white,
      colorScheme: ColorScheme.fromSeed(seedColor: kV, primary: kN),
      textTheme: GoogleFonts.interTextTheme(),
      appBarTheme: AppBarTheme(titleTextStyle: titre(16)),
    );

/// Bouton vert principal (hauteur 54, comme sur la maquette)
class BoutonVert extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  const BoutonVert(this.label, this.onTap, {super.key});
  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: Container(
          height: 54,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: kV, borderRadius: BorderRadius.circular(14)),
          child: Text(label, style: titre(16)),
        ),
      );
}

/// Bouton à contour (invité, Google…)
class BoutonContour extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  final bool noir;
  const BoutonContour(this.label, this.onTap, {super.key, this.noir = false});
  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: Container(
          height: 52,
          alignment: Alignment.center,
          decoration: BoxDecoration(
              border: Border.all(color: noir ? kN : kT, width: 1.5), borderRadius: BorderRadius.circular(14)),
          child: Text(label, style: titre(15)),
        ),
      );
}

/// Champ de saisie (étiquette en gras, bord arrondi)
class Champ extends StatelessWidget {
  final String label;
  final TextEditingController c;
  final bool requis, secret;
  final TextInputType type;
  final VoidCallback? onFin;
  const Champ(this.label, this.c, {super.key, this.requis = false, this.secret = false, this.type = TextInputType.text, this.onFin});
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text.rich(TextSpan(children: [
          TextSpan(text: label, style: texte(13, w: FontWeight.w700)),
          if (requis) TextSpan(text: ' *', style: texte(13, c: const Color(0xFF2F7A06), w: FontWeight.w700)),
        ])),
        const SizedBox(height: 6),
        TextField(
          controller: c,
          obscureText: secret,
          keyboardType: type,
          onEditingComplete: onFin == null ? null : () { FocusManager.instance.primaryFocus?.unfocus(); onFin!(); },
          style: texte(15),
          decoration: InputDecoration(
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
            enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: kT, width: 1.5)),
            focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: kN, width: 1.5)),
          ),
        ),
      ]);
}

/// Habillage du 1er au 25 décembre inclus.
bool noel([DateTime? date]) {
  final jour = date ?? DateTime.now();
  return jour.month == 12 && jour.day < 26;
}

const kRouge = Color(0xFFD8262C);

/// Guirlande lumineuse, neige qui tombe et bord enneigé sur le bandeau noir
class _DecoHaut extends CustomPainter {
  final double haut;
  const _DecoHaut(this.haut);
  @override
  void paint(Canvas c, Size s) {
    final fil = Paint()
      ..color = const Color(0xFF4A4F4A)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    if (s.width == 0) return;
    final couleurs = [const Color(0xFFFF685D), kV, const Color(0xFFFFD488)];
    final y0 = haut + 1;
    final chemin = Path()..moveTo(-18, y0);
    for (double x = -18; x < s.width; x += 74) {
      chemin.quadraticBezierTo(x + 37, y0 + 19, x + 74, y0);
    }
    c.drawPath(chemin, fil);
    for (var i = 0; i * 74 - 18 < s.width; i++) {
      final centre = Offset(19.0 + i * 74, y0 + 10);
      final couleur = couleurs[i % couleurs.length];
      c.drawCircle(centre, 12, Paint()
        ..shader = RadialGradient(colors: [couleur.withValues(alpha: 0.52), couleur.withValues(alpha: 0)])
            .createShader(Rect.fromCircle(center: centre, radius: 12)));
      c.drawRRect(
        RRect.fromRectAndRadius(Rect.fromCenter(center: centre.translate(0, 3), width: 7, height: 10), const Radius.circular(4)),
        Paint()..color = couleur,
      );
      c.drawCircle(centre.translate(-1, 1), 1.2, Paint()..color = Colors.white);
    }
    final neige = Paint();
    for (var i = 0; i < (s.width / 21).ceil(); i++) {
      final x = (i * 43 + 17) % s.width;
      final y = haut + 24 + i * 31 % (s.height - haut - 36).clamp(10, 200);
      neige.color = Colors.white.withValues(alpha: i % 5 == 0 ? 0.46 : 0.24);
      if (i % 5 == 0) {
        c.drawLine(Offset(x - 3, y), Offset(x + 3, y), neige);
        c.drawLine(Offset(x, y - 3), Offset(x, y + 3), neige);
      } else {
        c.drawCircle(Offset(x, y), 0.9 + (i % 3) * 0.35, neige);
      }
    }
    final bord = Path()..moveTo(0, s.height);
    for (double x = 0; x <= s.width + 40; x += 40) {
      bord.quadraticBezierTo(x + 10, s.height - 9, x + 20, s.height - 4);
      bord.quadraticBezierTo(x + 30, s.height + 1, x + 40, s.height - 5);
    }
    bord
      ..lineTo(s.width + 40, s.height + 2)
      ..lineTo(0, s.height + 2)
      ..close();
    c.drawPath(bord, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(_DecoHaut o) => o.haut != haut;
}

/// Bonnet de Père Noël posé sur le sommet du « A » du logo
class _Bonnet extends CustomPainter {
  @override
  void paint(Canvas c, Size s) {
    final rouge = Path()
      ..moveTo(3, 21)
      ..cubicTo(5, 7, 15, 1, 24, 3)
      ..cubicTo(31, 5, 35, 14, 34, 25)
      ..cubicTo(31, 24, 30, 22, 29, 21)
      ..close();
    c.drawPath(rouge, Paint()..color = kRouge);
    final pli = Path()
      ..moveTo(3, 21)
      ..cubicTo(6, 12, 12, 8, 18, 8)
      ..cubicTo(14, 12, 12, 16, 12, 21)
      ..close();
    c.drawPath(pli, Paint()..color = const Color(0xFFA81C22));
    final blanc = Paint()..color = Colors.white;
    c.drawCircle(const Offset(34, 26), 4.6, blanc);
    c.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(0, 19, 36, 9), const Radius.circular(4.5)), blanc);
    c.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(2, 25.5, 32, 2.5), const Radius.circular(1.2)), Paint()..color = const Color(0xFFE3E8DF));
  }

  @override
  bool shouldRepaint(_Bonnet o) => false;
}

/// Bandeau noir du haut (logo ou titre, flèche retour, panier)
class Haut extends StatelessWidget implements PreferredSizeWidget {
  final String? titreTxt;
  final bool retour, panier;
  const Haut({super.key, this.titreTxt, this.retour = false, this.panier = true});
  @override
  Size get preferredSize => Size.fromHeight(noel() ? 68 : 60);
  @override
  Widget build(BuildContext context) {
    final fete = noel(), haut = MediaQuery.of(context).padding.top;
    final h = (fete ? 68.0 : 60.0) + haut;
    final barre = Container(
      color: fete ? null : kN,
      height: h,
      padding: EdgeInsets.fromLTRB(retour ? 6 : 16, haut + (fete ? 8 : 0), 16, 0),
      child: Row(children: [
        if (retour) IconButton(onPressed: () => Navigator.maybePop(context), icon: const Icon(Icons.arrow_back, color: Colors.white)),
        Expanded(child: titreTxt != null ? Text(titreTxt!, style: titre(16, c: Colors.white), maxLines: 2, overflow: TextOverflow.ellipsis) : const _Logo()),
        if (panier)
          GestureDetector(
              onTap: () {
                etat.aller(2);
                Navigator.of(context).popUntil((r) => r.isFirst);
              },
              child: const Padding(padding: EdgeInsets.all(8), child: Icon(Icons.shopping_cart_outlined, color: Colors.white, size: 24))),
      ]),
    );
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: !fete ? barre : SizedBox(
      height: h,
      child: Stack(children: [
        const Positioned.fill(child: ColoredBox(color: kN)),
        Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: _DecoHaut(haut)))),
        barre,
        if (titreTxt == null && !retour)
          Positioned(left: 17, top: haut, child: IgnorePointer(child: Transform.rotate(angle: -0.17, child: CustomPaint(size: const Size(40, 32), painter: _Bonnet())))),
      ]),
      ),
    );
  }
}

class _Logo extends StatelessWidget {
  const _Logo();
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: etat,
        builder: (_, __) {
          // Badge à droite du logo pour les comptes professionnels, associations et administrations
          final t = (etat.profil?['type'] ?? 'particulier').toString().toLowerCase();
          final badge = t == 'particulier' ? null : t.startsWith('asso') ? 'ASSO' : t.startsWith('admin') ? 'ADMIN' : 'PRO';
          return Align(
            alignment: Alignment.centerLeft,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              SizedBox(height: 28, child: _svg('assets/logo/logo-complet-blanc-vert.svg')),
              if (badge != null) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(color: kV, borderRadius: BorderRadius.circular(8)),
                  child: Text(badge, style: texte(11.5, c: kN, w: FontWeight.w800)),
                ),
              ],
            ]),
          );
        },
      );
}

Widget _svg(String a, {double? h}) => SvgPicture.asset(a, height: h, fit: BoxFit.contain);
