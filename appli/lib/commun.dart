import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter/services.dart';
import 'theme.dart';

/// Carte noire en bas : lignes de total + bouton
/// Barre du bas avec le seul bouton (écrans après le panier : pas de tarif en bas, pour alléger l'écran)
class BarreBouton extends StatelessWidget {
  final Widget bouton;
  const BarreBouton(this.bouton, {super.key});
  @override
  Widget build(BuildContext context) => Container(
        padding: EdgeInsets.fromLTRB(16, 12, 16, 18 + MediaQuery.of(context).padding.bottom),
        decoration: const BoxDecoration(color: Colors.white, border: Border(top: BorderSide(color: kT))),
        child: bouton,
      );
}

class BarreTotal extends StatelessWidget {
  final List<(String, String)> lignes;
  final String total;
  final Widget bouton;
  const BarreTotal(this.lignes, this.total, this.bouton, {super.key});
  @override
  Widget build(BuildContext context) => Container(
        padding: EdgeInsets.fromLTRB(18, 14, 18, 18 + MediaQuery.of(context).padding.bottom),
        decoration: const BoxDecoration(color: kN, borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          for (final l in lignes)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 7),
              decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Color(0xFF2A2F2A)))),
              child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                Text(l.$1, style: texte(14.5, c: const Color(0xFFD9DFD5))),
                Text(l.$2, style: texte(14.5, c: const Color(0xFFD9DFD5))),
              ]),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
              Text('Total TTC', style: texte(15, c: Colors.white)),
              Text(total, style: titre(30, c: Colors.white)),
            ]),
          ),
          bouton,
        ]),
      );
}

class Etape extends StatelessWidget {
  final int n;
  final String t;
  const Etape(this.n, this.t, {super.key});
  @override
  Widget build(BuildContext context) => Row(children: [
        Container(
            width: 30,
            height: 30,
            alignment: Alignment.center,
            decoration: const BoxDecoration(color: kN, shape: BoxShape.circle),
            child: Text('$n', style: titre(14, c: kV))),
        const SizedBox(width: 10),
        Expanded(child: Text(t, style: titre(18))),
        const SizedBox(width: 8),
        Text('Étape $n sur 2', style: texte(13, c: kG, w: FontWeight.w500)),
      ]);
}

class Titre extends StatelessWidget {
  final String t;
  const Titre(this.t, {super.key});
  @override
  Widget build(BuildContext context) => Row(children: [
        Transform(
            transform: Matrix4.skewX(-0.24),
            child: Container(width: 7, height: 24, decoration: BoxDecoration(color: kV, borderRadius: BorderRadius.circular(2)))),
        const SizedBox(width: 10),
        Text(t, style: titre(20)),
      ]);
}

/// Pastille ronde de choix (case radio de la maquette)
class Pastille extends StatelessWidget {
  final bool on;
  const Pastille(this.on, {super.key});
  @override
  Widget build(BuildContext context) => Container(
        width: 22,
        height: 22,
        decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: kN, width: 2)),
        child: on ? Center(child: Container(width: 10, height: 10, decoration: const BoxDecoration(color: kN, shape: BoxShape.circle))) : null,
      );
}

/// Carte d'option : retrait, livraison, point relais…
class Option extends StatelessWidget {
  final bool on;
  final IconData icone;
  final String titreTxt, sous;
  final String? droite;
  final VoidCallback onTap;
  final Widget? plus;
  const Option(this.on, this.icone, this.titreTxt, this.sous, this.onTap, {super.key, this.droite, this.plus});
  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
              color: on ? kD : null, border: Border.all(color: on ? kN : kT, width: on ? 2 : 1.5), borderRadius: BorderRadius.circular(16)),
          child: Column(children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Padding(padding: const EdgeInsets.only(top: 1), child: Pastille(on)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Icon(icone, size: 20),
                    const SizedBox(width: 8),
                    Expanded(child: Text(titreTxt, style: titre(15.5))),
                    if (droite != null) Text(droite!, style: texte(13, w: FontWeight.w700)),
                  ]),
                  const SizedBox(height: 4),
                  Text(sous, style: texte(13, c: kG)),
                ]),
              ),
            ]),
            if (plus != null && on) ...[const SizedBox(height: 12), plus!],
          ]),
        ),
      );
}

/// Choix segmenté (Format, Couleur…)
class Seg extends StatelessWidget {
  final String label;
  final List<String> choix;
  final int sel;
  final ValueChanged<int> onChange;
  const Seg(this.label, this.choix, this.sel, this.onChange, {super.key});
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label.toUpperCase(), style: texte(13, c: kG, w: FontWeight.w700)),
        const SizedBox(height: 8),
        Row(children: [
          for (var i = 0; i < choix.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(
              child: GestureDetector(
                onTap: () => onChange(i),
                child: Container(
                  height: 44,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                      color: i == sel ? kN : null, border: i == sel ? null : Border.all(color: kT, width: 1.5), borderRadius: BorderRadius.circular(12)),
                  child: Text(choix[i], style: texte(14, c: i == sel ? kV : kN, w: FontWeight.w700)),
                ),
              ),
            ),
          ]
        ]),
      ]);
}

/// Bloc récapitulatif avec « Modifier »
class Bloc extends StatelessWidget {
  final String t;
  final Widget contenu;
  final VoidCallback? modifier;
  const Bloc(this.t, this.contenu, {super.key, this.modifier});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        decoration: BoxDecoration(border: Border.all(color: kT, width: 1.5), borderRadius: BorderRadius.circular(16)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text(t, style: titre(15))),
            if (modifier != null)
              GestureDetector(
                  onTap: modifier,
                  child: Text('Modifier', style: texte(13, w: FontWeight.w700).copyWith(decoration: TextDecoration.underline))),
          ]),
          const SizedBox(height: 5),
          DefaultTextStyle(style: texte(13.5, c: kG), child: contenu),
        ]),
      );
}

class Note extends StatelessWidget {
  final Widget enfant;
  const Note(this.enfant, {super.key});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        decoration: BoxDecoration(color: kD, borderRadius: BorderRadius.circular(14)),
        child: DefaultTextStyle(style: texte(13, c: const Color(0xFF2D3A28)), child: enfant),
      );
}

Widget espace(double h) => SizedBox(height: h);


/// « Retrait à l'atelier 2026-12-01 12:30 » → « Retrait à l'atelier 1 déc. à 12 h 30 »
String jolieDate(String s) {
  final m = RegExp(r'(\d{4})-(\d{2})-(\d{2})(?:[ T](\d{1,2}):(\d{2}))?').firstMatch(s);
  if (m == null) return s;
  const mois = ['janv.', 'févr.', 'mars', 'avr.', 'mai', 'juin', 'juil.', 'août', 'sept.', 'oct.', 'nov.', 'déc.'];
  final mo = int.parse(m[2]!);
  if (mo < 1 || mo > 12) return s;
  final h = m[4] == null ? '' : ' à ${int.parse(m[4]!)} h${m[5] == '00' ? '' : ' ${m[5]}'}';
  return s.replaceRange(m.start, m.end, '${int.parse(m[3]!)} ${mois[mo - 1]}$h');
}


/// En-tête des maquettes 2027 : « M. », titre et sous-titre, trait vert dessous
class EnteteM extends StatelessWidget {
  final String titreTxt, sous;
  final VoidCallback? retour;
  const EnteteM(this.titreTxt, this.sous, {super.key, this.retour});
  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(value: SystemUiOverlayStyle.light, child: Container(
        width: double.infinity,
        padding: EdgeInsets.fromLTRB(retour == null ? 18 : 4, 12 + MediaQuery.of(context).padding.top, 16, 12),
        decoration: const BoxDecoration(color: kN, border: Border(bottom: BorderSide(color: kV, width: 5))),
        child: Row(children: [
          if (retour != null) BackButton(color: Colors.white, onPressed: retour),
          SizedBox(width: retour == null ? 96 : 78, child: SvgPicture.asset('assets/logo/logo-complet-blanc-vert.svg', fit: BoxFit.contain)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(titreTxt, style: titre(16, c: Colors.white)),
              Text(sous, style: texte(12, c: const Color(0xFFC9D2C4), w: FontWeight.w500)),
            ]),
          ),
        ]),
      ));
}

/// Carte du prix des maquettes 2027 : total TTC à gauche, bouton noir à droite
class CartePrix extends StatelessWidget {
  final String? total;
  final String label;
  final VoidCallback? onTap;
  final VoidCallback? ajouterFichier, voirPanier;
  const CartePrix(this.total, this.label, this.onTap, {super.key, this.ajouterFichier, this.voirPanier});
  @override
  Widget build(BuildContext context) => Container(
        margin: EdgeInsets.fromLTRB(16, 8, 16, 12 + MediaQuery.of(context).padding.bottom),
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xFFDFE4DB), width: 1.5)),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (ajouterFichier != null || voirPanier != null) ...[
            Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 4, children: [
              if (ajouterFichier != null)
                FilledButton.tonalIcon(
                  onPressed: ajouterFichier,
                  style: FilledButton.styleFrom(backgroundColor: kD, foregroundColor: kN),
                  icon: const Icon(Icons.upload_file_outlined, size: 19),
                  label: const Text('Ajouter un fichier'),
                ),
              if (voirPanier != null)
                TextButton.icon(
                  onPressed: voirPanier,
                  style: TextButton.styleFrom(foregroundColor: kN),
                  icon: const Icon(Icons.shopping_cart_outlined, size: 19),
                  label: const Text('Voir le panier'),
                ),
            ]),
            const Divider(height: 12, color: kT),
          ],
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Flexible(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text('Fichiers validés', style: texte(12, c: kG)),
              if (total != null) Text.rich(TextSpan(children: [
                TextSpan(text: total, style: titre(20)),
                TextSpan(text: ' TTC', style: texte(12, c: kG)),
              ])),
            ]),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: FilledButton(
              onPressed: onTap,
              style: FilledButton.styleFrom(
                backgroundColor: kN,
                foregroundColor: Colors.white,
                minimumSize: const Size(0, 44),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: Text(label, textAlign: TextAlign.center, style: titre(14, c: onTap == null ? kG : Colors.white)),
            ),
          ),
        ]),
        ]),
      );
}
