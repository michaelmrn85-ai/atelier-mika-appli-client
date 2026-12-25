import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'api.dart';
import 'theme.dart';
import 'accueil.dart';
import 'photo_disque.dart';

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
  final bool compact;   // barre compacte du panier : total à gauche, petit bouton à droite (maquette B validée le 15/12/2026)
  const BarreTotal(this.lignes, this.total, this.bouton, {super.key, this.compact = false});
  @override
  Widget build(BuildContext context) => Container(
        padding: EdgeInsets.fromLTRB(18, 14, 18, 18 + MediaQuery.of(context).padding.bottom),
        decoration: const BoxDecoration(color: kN, borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
        child: compact
            ? Row(children: [
                Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                    Text('Total TTC', style: texte(15, c: Colors.white)),
                    const SizedBox(width: 10),
                    Flexible(child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(total, style: titre(26, c: Colors.white)))),
                  ]),
                  for (final l in lignes.skip(1)) Text('dont ${l.$1} : ${l.$2}', style: texte(12, c: const Color(0xFFB9C0B5))),
                ])),
                const SizedBox(width: 12),
                bouton,
              ])
            : Column(mainAxisSize: MainAxisSize.min, children: [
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
        Expanded(child: Text(t, style: titre(20), overflow: TextOverflow.ellipsis)),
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
  final String? image; // logo à la place de l'icône (ex. Mondial Relay)
  const Option(this.on, this.icone, this.titreTxt, this.sous, this.onTap, {super.key, this.droite, this.plus, this.image});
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
                    if (image != null) ClipRRect(borderRadius: BorderRadius.circular(5), child: Image.asset(image!, width: 22, height: 22)) else Icon(icone, size: 20),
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


/// En-tête des pages (charte 2027, maquette validée le 12/12/2026) : « ‹ / Titre » sur une ligne, phrase d'accroche en petit dessous
class EnteteM extends StatelessWidget {
  final String titreTxt, sous;
  final bool retour, ligne;
  /// ligne : maquette 2.2-D, nom du produit en gras et « mes … » à côté, plus petit et non gras (parcours)
  const EnteteM(this.titreTxt, this.sous, {super.key, this.retour = true, this.ligne = false});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: AnnonceAppli.i,
        builder: (_, __) {
          // même couleur et mêmes motifs que l'en-tête de l'appli quand un thème est en ligne
          // Maquette AK (22/12/2026) : en-tête toujours noir, le thème reste dans sa bande
          const enc = Colors.white;
          return Container(
            width: double.infinity,
            color: kN,
            child: Stack(children: [
              Padding(
                padding: EdgeInsets.fromLTRB(retour ? 4 : 18, 6 + MediaQuery.of(context).padding.top, 18, 8),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  // même hauteur que tous les autres en-têtes (56 sous la barre d'état), avec ou sans flèche retour (retour de Michaël, 25/12/2026)
                  SizedBox(height: 42, child: Row(children: [
                    if (retour && Navigator.of(context).canPop()) IconButton(padding: EdgeInsets.zero, constraints: const BoxConstraints(minWidth: 42, minHeight: 42), onPressed: () => Navigator.maybePop(context), icon: Icon(Icons.arrow_back, color: enc)),
                    Transform(transform: Matrix4.skewX(-0.25), alignment: Alignment.center, child: Container(width: 6, height: 24, decoration: BoxDecoration(color: kV, borderRadius: BorderRadius.circular(2)))),
                    const SizedBox(width: 10),
                    Expanded(
                        child: ligne
                            ? Text.rich(TextSpan(children: [
                                TextSpan(text: titreTxt, style: GoogleFonts.outfit(fontSize: 21, fontWeight: FontWeight.w800, color: enc, letterSpacing: -0.2)),
                                if (sous.isNotEmpty) TextSpan(text: '  $sous', style: GoogleFonts.outfit(fontSize: 15, fontWeight: FontWeight.w400, color: const Color(0xFFB9C2B4))),
                              ]), maxLines: 1, overflow: TextOverflow.ellipsis)
                            : Text(titreTxt, style: titre(19, c: enc), maxLines: 1, overflow: TextOverflow.ellipsis)),
                  ])),
                  if (sous.isNotEmpty && !ligne) Padding(padding: EdgeInsets.fromLTRB(retour && Navigator.of(context).canPop() ? 52 : 16, 0, 0, 0), child: Text(sous, style: texte(12.5, c: const Color(0xFFB9C2B4), w: FontWeight.w500), maxLines: 1, overflow: TextOverflow.ellipsis)),
                ]),
              ),
            ]),
          );
        },
      );
}

/// Carte du prix des maquettes 2027 : total TTC à gauche, bouton noir à droite
class CartePrix extends StatelessWidget {
  final String total, label;
  final String? barre; // prix plein barré quand une offre est déduite
  final VoidCallback? onTap;
  const CartePrix(this.total, this.label, this.onTap, {this.barre, super.key});
  @override
  Widget build(BuildContext context) => Container(
        margin: EdgeInsets.fromLTRB(16, 8, 16, 12 + MediaQuery.of(context).padding.bottom),
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xFFDFE4DB), width: 1.5)),
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text.rich(TextSpan(children: [if (barre != null) TextSpan(text: '$barre ', style: texte(13.5, c: kG).copyWith(decoration: TextDecoration.lineThrough)), TextSpan(text: total, style: titre(20)), TextSpan(text: ' TTC', style: texte(12, c: kG))])),
          GestureDetector(
            onTap: onTap,
            child: Container(
              height: 44,
              padding: const EdgeInsets.symmetric(horizontal: 18),
              alignment: Alignment.center,
              decoration: BoxDecoration(color: onTap == null ? const Color(0xFF2F342F) : kN, borderRadius: BorderRadius.circular(12)),
              child: Text(label, style: texte(14, c: onTap == null ? const Color(0xFF8A9486) : Colors.white, w: FontWeight.w800)),
            ),
          ),
        ]),
      );
}


/// Photo envoyée par le serveur : tant qu'elle n'est pas arrivée, l'écran « M » de chargement reste affiché (comme pour toute lecture du serveur)
class ImgSrv extends StatefulWidget {
  final String url;
  final double? width, height;
  final BoxFit? fit;
  final ImageErrorWidgetBuilder? errorBuilder;
  final Alignment alignment;
  const ImgSrv(this.url, {super.key, this.width, this.height, this.fit, this.errorBuilder, this.alignment = Alignment.center});
  @override
  State<ImgSrv> createState() => _ImgSrvState();
}

class _ImgSrvState extends State<ImgSrv> {
  ImageStream? _flux;
  ImageStreamListener? _l;
  bool _fini = false;
  bool _compte = false; // cette photo compte-t-elle pour l'écran « M » ?

  @override
  void initState() {
    super.initState();
    _suivre();
  }

  @override
  void didUpdateWidget(ImgSrv o) {
    super.didUpdateWidget(o);
    if (o.url != widget.url) {
      _arreter();
      _suivre();
    }
  }

  void _suivre() {
    _fini = false;
    final compte = _compte = Charge.i.imagesDuLancement;
    if (compte) Charge.i.debut();
    void fin() {
      if (_fini) return;
      _fini = true;
      if (compte) Charge.i.fin();
    }

    final flux = PhotoDisque(widget.url).resolve(ImageConfiguration.empty);
    _l = ImageStreamListener((_, __) => fin(), onError: (_, __) => fin());
    _flux = flux;
    flux.addListener(_l!);
  }

  void _arreter() {
    if (_l != null) _flux?.removeListener(_l!);
    if (!_fini) {
      _fini = true;
      if (_compte) Charge.i.fin(); // seulement si elle avait été comptée (sinon on fermait le chargement d'une autre lecture)
    }
  }

  @override
  void dispose() {
    _arreter();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Image(image: PhotoDisque(widget.url), width: widget.width, height: widget.height, fit: widget.fit, alignment: widget.alignment, gaplessPlayback: true, errorBuilder: widget.errorBuilder);
}


/// Maquette 2.2-C (24/12/2026) : barre de progression à la place de « Question X sur Y »
/// vert = étapes faites, orange = étape en cours, gris = à venir ; dessous le nom de l'étape (ou du fichier) et « X / Y »
Widget barreEtapes(int ici, int n, String gauche) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          for (var i = 1; i <= n; i++) ...[
            if (i > 1) const SizedBox(width: 4),
            Expanded(child: Container(height: 7, decoration: BoxDecoration(color: i < ici ? kV : i == ici ? const Color(0xFFFF8A00) : const Color(0xFFD9DED4), borderRadius: BorderRadius.circular(4)))),
          ],
        ]),
        const SizedBox(height: 6),
        Row(children: [
          Expanded(child: Text(gauche, maxLines: 1, overflow: TextOverflow.ellipsis, style: titre(13))),
          Text('$ici / $n', style: texte(12.5, c: kG)),
        ]),
      ]),
    );

// ---------------------------------------------------------------- Maquette 2.2-M (24/12/2026) : espace client comme les parcours
const kFondM = Color(0xFFF4F6F2), kBordM = Color(0xFFE3E8DE);

/// Carte blanche de l'espace client, avec le titre à barre verte si [t] est donné
class CarteM extends StatelessWidget {
  final String? t;
  final Widget child;
  final EdgeInsets padding;
  const CarteM({super.key, this.t, required this.child, this.padding = const EdgeInsets.fromLTRB(14, 14, 14, 14)});
  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 12),
        padding: padding,
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: kBordM, width: 1.5)),
        child: t == null
            ? child
            : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Transform(transform: Matrix4.skewX(-0.24), child: Container(width: 5, height: 18, decoration: BoxDecoration(color: kV, borderRadius: BorderRadius.circular(2)))),
                  const SizedBox(width: 9),
                  Expanded(child: Text(t!, style: titre(17))),
                ]),
                const SizedBox(height: 10),
                child,
              ]),
      );
}

/// Pastille d'état (vert, orange ou gris)
class PastilleM extends StatelessWidget {
  final String t;
  final int ton; // 0 gris, 1 vert, 2 orange
  const PastilleM(this.t, {super.key, this.ton = 0});
  @override
  Widget build(BuildContext context) {
    final (f, b, c) = ton == 1 ? (const Color(0xFFF1FFE5), const Color(0xFFBDF59A), kN) : ton == 2 ? (const Color(0xFFFFF4E0), const Color(0xFFF0C77A), const Color(0xFF7A4B00)) : (const Color(0xFFEEF1EA), const Color(0xFFDCE3D5), kN);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: f, borderRadius: BorderRadius.circular(99), border: Border.all(color: b, width: 1.5)),
      child: Text(t, style: GoogleFonts.outfit(fontSize: 11.5, fontWeight: FontWeight.w800, color: c)),
    );
  }
}
