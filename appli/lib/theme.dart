import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:google_fonts/google_fonts.dart';
import 'etat.dart';
import 'accueil.dart';
import 'recherche.dart';
import 'differe.dart';

const kV = Color(0xFF79FF22);
const kN = Color(0xFF0D0F0D);
const kG = Color(0xFF5B6358);
const kT = Color(0xFFE3E8DF);
const kD = Color(0xFFF1FFE5);

TextStyle titre(double s, {Color c = kN}) =>
    GoogleFonts.outfit(fontSize: s, fontWeight: FontWeight.w700, color: c, height: 1.15);
TextStyle texte(double s, {Color c = kN, FontWeight w = FontWeight.w400}) =>
    GoogleFonts.inter(fontSize: s, fontWeight: w, color: c, height: 1.35);

ThemeData theme() => ThemeData(
      useMaterial3: true,
      scaffoldBackgroundColor: Colors.white,
      colorScheme: ColorScheme.fromSeed(seedColor: kV, primary: kN),
      textTheme: GoogleFonts.interTextTheme(),
      // 25/12/2026 : glissement de droite à gauche, sans fondu transparent ni flash entre deux pages
      pageTransitionsTheme: const PageTransitionsTheme(builders: {
        TargetPlatform.android: CupertinoPageTransitionsBuilder(),
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
      }),
    );

/// Bouton principal de la charte 2027 : pilule noire, texte vert fluo (maquette validée le 12/12/2026)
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
          decoration: BoxDecoration(color: kN, borderRadius: BorderRadius.circular(99)),
          child: Text(label, style: titre(16, c: kV)),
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
              border: Border.all(color: noir ? kN : kT, width: 1.5), borderRadius: BorderRadius.circular(99)),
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

/// Habillage de Noël : du 1er décembre au 6 janvier (disparaît tout seul ensuite)
bool noel() {
  final n = DateTime.now();
  return n.month == 12 || (n.month == 1 && n.day <= 6);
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
    final cols = [kRouge, kV, const Color(0xFFFFD23F)];
    final y0 = haut + 2;
    final chemin = Path()..moveTo(-28, y0);
    var k = 0;
    for (double x = -28; x < s.width + 64; x += 64) {
      chemin.quadraticBezierTo(x + 32, y0 + 16, x + 64, y0);
      final col = cols[k % 3];
      c.drawCircle(Offset(x + 32, y0 + 8), 8, Paint()..color = col.withOpacity(0.22));
      c.drawCircle(Offset(x + 32, y0 + 8), 4.2, Paint()..color = col);
      k++;
    }
    c.drawPath(chemin, fil);
    final neige = Paint()..color = Colors.white;
    for (var i = 0; i < 26; i++) {
      final x = (i * 53 + 17) % s.width;
      final y = haut + 22 + (i * 37) % (s.height - haut - 34).clamp(10, 200);
      c.drawCircle(Offset(x, y), 1.1 + (i % 3) * 0.55, neige..color = Colors.white.withOpacity(0.55 + (i % 4) * 0.1));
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

/// En-tête blanc de la charte 2027 (maquette validée le 12/12/2026).
/// Accueil : logo noir et vert, panier, filet vert dessous. Autres pages : « ‹ / Titre 🛒 » sur une seule ligne (flèche retour, slash vert fluo, titre, panier).
class Haut extends StatelessWidget implements PreferredSizeWidget {
  final String? titreTxt;
  final bool retour, panier;
  const Haut({super.key, this.titreTxt, this.retour = false, this.panier = true});
  @override
  Size get preferredSize => Size.fromHeight(titreTxt == null ? 60 : 56);
  @override
  Widget build(BuildContext context) {
    final haut = MediaQuery.of(context).padding.top;
    final logo = titreTxt == null;
    final h = (logo ? 60.0 : 56.0) + haut;
    return ListenableBuilder(
      listenable: Listenable.merge([AnnonceAppli.i, etat]),
      builder: (_, __) {
        // Maquette AK (22/12/2026) : en-tête toujours noir, charte 2027 ; le thème en ligne colore seulement la bande dessous (accueil)
        const Color? fondT = null;
        const sombre = true;
        const enc = Colors.white;
        final loupe = GestureDetector(onTap: () => ouvrirRecherche(context), child: Padding(padding: const EdgeInsets.all(8), child: Icon(Icons.search, color: enc, size: 26)));
        // Bonhomme : Mon compte (ou la connexion si personne n'est connecté) - maquette I validée le 15/12/2026
        final compteBtn = GestureDetector(
            onTap: () {
              etat.aller(4);
              Navigator.of(context).popUntil((r) => r.isFirst);
            },
            child: Padding(padding: const EdgeInsets.all(8), child: Icon(Icons.person_outline, color: enc, size: 26)));
        // Chariot avec pastille : nombre d'articles du panier (maquette validée le 15/12/2026)
        final panierBtn = GestureDetector(
            onTap: () {
              etat.aller(2);
              Navigator.of(context).popUntil((r) => r.isFirst);
            },
            child: ListenableBuilder(
                listenable: etat,
                builder: (_, __) {
                  final n = etat.lignes.length;
                  return Padding(
                      padding: const EdgeInsets.fromLTRB(6, 8, 2, 8),
                      child: Stack(clipBehavior: Clip.none, children: [
                        // Maquette AK : seul le Panier est plein vert
                        Container(width: 38, height: 38, decoration: BoxDecoration(color: kV, borderRadius: BorderRadius.circular(11)), child: const Icon(Icons.shopping_cart_outlined, color: kN, size: 21)),
                        if (n > 0)
                          Positioned(
                              right: -7,
                              top: -7,
                              child: Container(
                                  constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
                                  padding: const EdgeInsets.symmetric(horizontal: 4),
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(99), border: Border.all(color: kN, width: 2)),
                                  child: Text('$n', style: titre(11, c: kN)))),
                      ]));
                }));
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: SystemUiOverlayStyle.dark.copyWith(
              statusBarColor: Colors.transparent,
              statusBarIconBrightness: sombre ? Brightness.light : Brightness.dark,
              statusBarBrightness: sombre ? Brightness.dark : Brightness.light),
          child: Container(
            height: h,
            decoration: const BoxDecoration(color: kN),
            child: Stack(children: [
              Padding(
                padding: EdgeInsets.fromLTRB(retour ? 6 : 16, haut, 10, 0),
                child: Row(children: [
                  if (retour) IconButton(onPressed: () => Navigator.maybePop(context), icon: Icon(Icons.arrow_back, color: enc)),
                  if (logo)
                    Expanded(child: _Logo(clair: sombre))
                  else
                    Expanded(
                        child: Row(children: [
                      Transform(transform: Matrix4.skewX(-0.25), alignment: Alignment.center, child: Container(width: 6, height: 24, decoration: BoxDecoration(color: kV, borderRadius: BorderRadius.circular(2)))),
                      const SizedBox(width: 10),
                      Expanded(child: Text(titreTxt!, maxLines: 1, overflow: TextOverflow.ellipsis, style: titre(19, c: enc))),
                    ])),
                  // Badge PROS pour tous les comptes pros (maquette H validée le 15/12/2026)
                  if (logo && _pro()) GestureDetector(onTap: () => ouvrirPros(context), child: const Padding(padding: EdgeInsets.only(right: 4), child: PastillePros())),
                  if (panier) ...[loupe, compteBtn, panierBtn],   // en partant de la droite : panier, bonhomme, loupe (maquette I)
                ]),
              ),
            ]),
          ),
        );
      },
    );
  }
}

/// Compte professionnel, association ou administration : le badge PROS s'affiche dans l'en-tête
bool _pro() => (etat.profil?['type'] ?? 'particulier').toString().toLowerCase() != 'particulier';

class _Logo extends StatelessWidget {
  final bool clair;
  const _Logo({this.clair = false});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: etat,
        builder: (_, __) {
          return Align(
            alignment: Alignment.centerLeft,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              SizedBox(height: 28, child: _svg(clair ? 'assets/logo/logo-complet-blanc-vert.svg' : 'assets/logo/logo-complet-noir-vert.svg')),
            ]),
          );
        },
      );
}

Widget _svg(String a, {double? h}) => SvgPicture.asset(a, height: h, fit: BoxFit.contain);

/// Logo complet « Atelier Mika » (blanc et vert) pour les bandeaux noirs : jamais le « M. » seul (réservé à l'icône de l'appli)
class LogoBlanc extends StatelessWidget {
  final double h;
  const LogoBlanc({super.key, this.h = 24});
  @override
  Widget build(BuildContext context) => SizedBox(height: h, child: _svg('assets/logo/logo-complet-blanc-vert.svg'));
}

/// Titre de section de la charte 2027 : petit trait vert penché devant
class TitreSection extends StatelessWidget {
  final String t;
  final double s;
  const TitreSection(this.t, {super.key, this.s = 20});
  @override
  Widget build(BuildContext context) => Row(children: [
        Transform(transform: Matrix4.skewX(-0.25), alignment: Alignment.center, child: Container(width: 6, height: s + 2, decoration: BoxDecoration(color: kV, borderRadius: BorderRadius.circular(2)))),
        const SizedBox(width: 10),
        Expanded(child: Text(t, style: titre(s))),
      ]);
}
