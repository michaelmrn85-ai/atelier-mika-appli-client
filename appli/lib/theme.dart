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

/// Petite scène enneigée en arrière-plan du bandeau.
class _DecoHaut extends CustomPainter {
  final double haut;
  const _DecoHaut(this.haut);

  void _sapin(Canvas c, Offset pied, double taille, Color couleur) {
    final x = pied.dx, y = pied.dy;
    final arbre = Path()
      ..moveTo(x, y - taille)
      ..lineTo(x + taille * .25, y - taille * .53)
      ..lineTo(x + taille * .13, y - taille * .53)
      ..lineTo(x + taille * .34, y - taille * .24)
      ..lineTo(x + taille * .19, y - taille * .24)
      ..lineTo(x + taille * .42, y)
      ..lineTo(x - taille * .42, y)
      ..lineTo(x - taille * .19, y - taille * .24)
      ..lineTo(x - taille * .34, y - taille * .24)
      ..lineTo(x - taille * .13, y - taille * .53)
      ..lineTo(x - taille * .25, y - taille * .53)
      ..close();
    c.drawPath(arbre, Paint()..color = couleur);
    c.drawLine(
      Offset(x - taille * .09, y - taille * .78),
      Offset(x + taille * .13, y - taille * .75),
      Paint()
        ..color = Colors.white.withValues(alpha: .64)
        ..strokeWidth = 1.6
        ..strokeCap = StrokeCap.round,
    );
  }

  void _etoile(Canvas c, Offset centre, double rayon) {
    final x = centre.dx, y = centre.dy, creux = rayon * .25;
    final etoile = Path()
      ..moveTo(x, y - rayon)
      ..lineTo(x + creux, y - creux)
      ..lineTo(x + rayon, y)
      ..lineTo(x + creux, y + creux)
      ..lineTo(x, y + rayon)
      ..lineTo(x - creux, y + creux)
      ..lineTo(x - rayon, y)
      ..lineTo(x - creux, y - creux)
      ..close();
    c.drawPath(etoile, Paint()..color = const Color(0xFFFFD488));
  }

  @override
  void paint(Canvas c, Size s) {
    if (s.width == 0) return;
    final sol = s.height - 4;
    _sapin(c, Offset(s.width - 30, sol), 24, const Color(0xFF375940));
    _sapin(c, Offset(s.width - 10, sol), 19, const Color(0xFF284232));
    _sapin(c, Offset(s.width - 51, sol), 14, const Color(0xFF526D4E));
    _etoile(c, Offset(s.width * .68, haut + 13), 5);
    _etoile(c, Offset(s.width - 21, haut + 12), 3.5);

    final neige = Paint()..color = Colors.white.withValues(alpha: .38);
    for (var i = 0; i < (s.width / 22).ceil(); i++) {
      final x = (i * 43 + 54) % s.width;
      final y = haut + 7 + (i * 13) % 17;
      c.drawCircle(Offset(x, y), i.isEven ? 1.2 : .8, neige);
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
  final String? titreTxt, sousTitre;
  final bool retour, panier;
  final VoidCallback? onRetour;
  const Haut({
    super.key,
    this.titreTxt,
    this.sousTitre,
    this.retour = false,
    this.panier = true,
    this.onRetour,
  });

  @override
  Size get preferredSize => Size.fromHeight(noel() ? 68 : 60);

  @override
  Widget build(BuildContext context) {
    final fete = noel();
    final haut = MediaQuery.paddingOf(context).top;
    final h = preferredSize.height + haut;
    final avecRetour = retour || onRetour != null;
    final gauche = avecRetour ? 6.0 : 16.0;
    final barre = Padding(
      padding: EdgeInsets.fromLTRB(gauche, haut + (fete ? 8 : 0), 16, 0),
      child: Row(children: [
        if (avecRetour)
          BackButton(color: Colors.white, onPressed: onRetour),
        if (titreTxt == null)
          const Expanded(child: _Logo())
        else ...[
          SizedBox(
            width: 84,
            child: _svg('assets/logo/logo-complet-blanc-vert.svg'),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(titreTxt!, style: titre(16, c: Colors.white), maxLines: 2, overflow: TextOverflow.ellipsis),
                if (sousTitre case final sous?)
                  Text(sous, style: texte(11.5, c: const Color(0xFFC9D2C4)), maxLines: 1, overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
        ],
        if (panier)
          IconButton(
            tooltip: 'Voir le panier',
            onPressed: () {
              etat.aller(2);
              Navigator.of(context).popUntil((r) => r.isFirst);
            },
            icon: const Icon(Icons.shopping_cart_outlined, color: Colors.white),
          ),
      ]),
    );
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: SizedBox(
        height: h,
        child: ClipRect(
          child: Stack(fit: StackFit.expand, children: [
            const ColoredBox(color: kN),
            if (fete)
              IgnorePointer(child: CustomPaint(painter: _DecoHaut(haut))),
            barre,
            if (fete)
              Positioned(
                left: gauche + (avecRetour ? 48 : 0),
                top: haut + (titreTxt == null ? 0 : 8),
                child: IgnorePointer(
                  child: Transform.rotate(
                    angle: -.17,
                    child: Transform.scale(
                      scale: titreTxt == null ? 1 : .58,
                      alignment: Alignment.topLeft,
                      child: CustomPaint(size: const Size(40, 32), painter: _Bonnet()),
                    ),
                  ),
                ),
              ),
          ]),
        ),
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
