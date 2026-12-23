import 'parcours_photos.dart';
import 'parcours_grand.dart';
import 'commande_live.dart';
import 'package:flutter/material.dart';
import 'commun.dart';
import 'hivernage.dart';
import 'theme.dart';
import 'etat.dart';
import 'deposer.dart';
import 'devis.dart';
import 'fichiers.dart';
import 'compte_ecrans.dart';
import 'horaires.dart';
import 'vitrine.dart';
import 'api.dart';
import 'dart:async';
import 'familles.dart';
import 'cartouches.dart';
import 'avent.dart';
import 'documents.dart' show eurosDe;

class Accueil extends StatelessWidget {
  const Accueil({super.key});

  Widget _carte(BuildContext context, String img, String titreTxt, Widget Function() ecran, [String? sous]) => GestureDetector(
      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ecran())),
      child: Container(
        decoration: BoxDecoration(border: Border.all(color: kT), borderRadius: BorderRadius.circular(16), color: Colors.white),
        clipBehavior: Clip.antiAlias,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(height: 84, width: double.infinity, color: kD),
          Padding(
            padding: const EdgeInsets.all(10),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(titreTxt, style: titre(14)),
              if (sous != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text(sous, style: texte(12.5, c: kG))),
            ]),
          ),
        ]),
      ));

  // Où mène une carte de la Vitrine : les quatre cartes d'origine gardent leur écran, les autres ouvrent le catalogue
  Widget Function()? _ecranDe(CarteVitrine c) {
    final k = c.photo.isNotEmpty ? '' : c.img;
    if (k == 'documents.jpg') return () => const Deposer();
    if (k == 'photos.jpg') return () => const ParcoursPhotos(); // maquette AG
    if (k == 'flyers.jpg') return () => const PageFamille('supports');
    if (k == 'plans.jpg') return () => const ParcoursGrand(type: 'plan'); // maquette AH
    if (k == 'affiches.jpg') return () => const ParcoursGrand(type: 'affiche');
    return null;
  }

  Widget _carteVitrine(BuildContext context, CarteVitrine c) {
    final ecran = _ecranDe(c);
    final Widget visuel = c.photo.isNotEmpty
        ? ImgSrv('${Api.base}/accueil-photo/${c.photo}?v=${Api.vPhoto}', height: 84, width: double.infinity, fit: BoxFit.cover, errorBuilder: (_, __, ___) => Container(height: 84, color: kD))
        : Container(height: 84, color: kD);
    return GestureDetector(
        onTap: () => ecran != null ? Navigator.of(context).push(MaterialPageRoute(builder: (_) => ecran())) : etat.aller(1),
        child: Container(
          decoration: BoxDecoration(border: Border.all(color: kT), borderRadius: BorderRadius.circular(16), color: Colors.white),
          clipBehavior: Clip.antiAlias,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            visuel,
            Padding(
              padding: const EdgeInsets.all(10),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(c.nom, style: titre(14)),
                if (c.sous.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text(c.sous, style: texte(12.5, c: kG))),
              ]),
            ),
          ]),
        ));
  }


  void _voirTout(String k) {
    etat.famille = k;
    etat.aller(1);
  }

  Widget _ligneFamille(BuildContext context, String k, List<Tuile> L) {
    final nom = Familles.i.nomFamille(k);
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Transform(transform: Matrix4.skewX(-0.24), child: Container(width: 6, height: 20, decoration: BoxDecoration(color: kV, borderRadius: BorderRadius.circular(2)))),
          const SizedBox(width: 9),
          Expanded(child: Text(nom, style: titre(18), maxLines: 1, overflow: TextOverflow.ellipsis)),
          GestureDetector(
            onTap: () => _voirTout(k),
            child: Container(
              padding: const EdgeInsets.only(bottom: 1),
              decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: kV, width: 3))),
              child: Text('Voir tout ›', style: titre(14)),
            ),
          ),
        ]),
        const SizedBox(height: 10),
        SizedBox(
          height: 168,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            itemCount: L.length,
            separatorBuilder: (_, __) => const SizedBox(width: 10),
            itemBuilder: (_, i) => _carteProduit(context, L[i]),
          ),
        ),
      ]),
    );
  }

  Widget _carteProduit(BuildContext context, Tuile t) {
    final p = t.ref.isNotEmpty ? Familles.i.produit(t.ref) : null;
    final nom = t.nom.isNotEmpty ? t.nom : '${p?['nom'] ?? ''}';
    final bas = p != null && p['ttc'] is num ? eurosDe(p['ttc']) : (t.sub.isNotEmpty ? t.sub : 'Voir le produit');
    return GestureDetector(
      onTap: () => ouvrirTuile(context, t),
      child: Container(
        width: 146,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: kT, width: 1.5)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          grisHivernage(t.lien, visuelTuile(Tuile(nom, t.sub, t.lien, ref: t.ref, photo: t.photo, img: t.img, icone: t.icone), 146, 98, r: 0)),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(nom, style: titre(14), maxLines: 2, overflow: TextOverflow.ellipsis),
              const SizedBox(height: 2),
              if (p != null && p['ttc'] is num) prixProduit(p, texte(12.5, c: kG)) else Text(bas, style: texte(12.5, c: kG), maxLines: 1, overflow: TextOverflow.ellipsis),
            ]),
          ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => _liste(context);   // maquette 2.2-A : plus de bande « thème » sous l'en-tête

  Widget _liste(BuildContext context) {
    Familles.i.charger();
    Hivernage.i.charger();
    if (!Vitrine.i.bansLues) Vitrine.i.bannieres(); // le premier essai a échoué : on redemande
    // Maquette 2.2-A (23/12/2026) : Bonjour en premier, une seule bande (promo + hivernage), Commande en live sur une ligne
    return ListView(padding: const EdgeInsets.fromLTRB(16, 14, 16, 16), children: [
        ListenableBuilder(
            listenable: etat,
            builder: (_, __) {
              final prenom = '${etat.profil?['prenom'] ?? ''}'.trim();
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Transform(transform: Matrix4.skewX(-0.25), alignment: Alignment.center, child: Container(width: 6, height: 24, decoration: BoxDecoration(color: kV, borderRadius: BorderRadius.circular(2)))),
                  const SizedBox(width: 10),
                  Flexible(child: Text(prenom.isNotEmpty ? 'Bonjour $prenom' : 'Bonjour', style: titre(23), maxLines: 1, overflow: TextOverflow.ellipsis)),
                  const SizedBox(width: 10),
                  Padding(padding: const EdgeInsets.only(bottom: 3), child: Text('Que voulez-vous faire ?', style: texte(14, c: kG))),
                ]),
              );
            }),
        ListenableBuilder(listenable: Listenable.merge([Vitrine.i, Hivernage.i]), builder: (_, __) => const BandeAccueil()),
        ListenableBuilder(
            listenable: Horaires.i,
            builder: (_, __) => !Horaires.i.infoActive
                ? const SizedBox.shrink()
                : Container(
                    margin: const EdgeInsets.only(bottom: 18),
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(color: kV, borderRadius: BorderRadius.circular(20)),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Container(
                          width: 40,
                          height: 40,
                          decoration: const BoxDecoration(color: kN, shape: BoxShape.circle),
                          child: const Icon(Icons.campaign_outlined, color: kV, size: 22)),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          if (Horaires.i.infoTitre.isNotEmpty) Text(Horaires.i.infoTitre, style: titre(17)),
                          if (Horaires.i.infoTexte.isNotEmpty) Padding(padding: EdgeInsets.only(top: Horaires.i.infoTitre.isNotEmpty ? 3 : 0), child: Text(Horaires.i.infoTexte, style: texte(13.5))),
                        ]),
                      ),
                    ]),
                  )),
        // AE Commande en live (maquette validée le 21/12/2026)
        const CarteCommandeLive(),
        // Accueil de la maquette validée (11/12/2026) : « Que voulez-vous faire ? » et les 4 familles
        ListenableBuilder(
            listenable: Listenable.merge([Familles.i, aventLu]),
            builder: (_, __) {
              final F = Familles.i;
              const noms = {'impression': 'Impression à l’atelier', 'supports': 'Supports com’', 'creation': 'Création atelier', 'saison': 'Saison'};
              const subs = {'impression': 'Impressions, documents, photos', 'supports': 'Flyers, cartes, bâches', 'creation': 'Fait main à l’atelier', 'saison': 'Idées cadeaux'};
              return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                // toutes les familles qui ont des produits, visibles d'un coup d'œil (pas de défilement)
                LayoutBuilder(builder: (ctx, box) {
                  final w = (box.maxWidth - 12) / 2;
                  return Wrap(spacing: 12, runSpacing: 12, children: [
                      for (final k in F.toutes)
                        if (F.tuiles(k).isNotEmpty)
                          GestureDetector(
                            onTap: () => _voirTout(k),
                            child: Container(
                              width: w,
                              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: kT, width: 1.5)),
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                visuelFamille(k, w - 3, w * 0.62, r: 16),
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                    Text((k == 'saison' || k.startsWith('l-')) && F.nomFamille(k).isNotEmpty ? F.nomFamille(k) : noms[k] ?? '', style: titre(15)),
                                    const SizedBox(height: 2),
                                    Text(subs[k] ?? F.ecrans[k]?.sub ?? '', maxLines: 2, overflow: TextOverflow.ellipsis, style: texte(12.5, c: kG)),
                                    // l'offre du jour (calendrier de l'avent) concerne cette famille : on le voit dès l'accueil
                                    if (F.tuiles(k).any((t) => aventVautTuile(t.lien, t.nom))) const BadgeAvent(),
                                  ]),
                                ),
                              ]),
                            ),
                          ),
                      // 5e famille : Cartouches et toners (maquette O, 15/12/2026), sa propre recherche par imprimante
                      GestureDetector(
                        onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const PageCartouches())),
                        child: Container(
                          width: w,
                          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: kT, width: 1.5)),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Container(
                              width: w - 3,
                              height: w * 0.62,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
                              child: Row(mainAxisSize: MainAxisSize.min, children: [iconeCartouche('encre', const ['n'], h: w * .3), SizedBox(width: w * .05), iconeCartouche('flacon', const ['c'], h: w * .3), SizedBox(width: w * .05), iconeCartouche('toner', const ['m'], h: w * .28)]),
                            ),
                            Padding(
                              padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text('Cartouches et toners', style: titre(15)),
                                const SizedBox(height: 2),
                                Text('Jet d’encre, laser, flacons', maxLines: 2, overflow: TextOverflow.ellipsis, style: texte(12.5, c: kG)),
                              ]),
                            ),
                          ]),
                        ),
                      ),
                  ]);
                }),
              ]);
            }),
      ]);
  }
}


/// Bannière de l'accueil : visuels de la Vitrine qui défilent (image seule, aucun voile), points en bas
class BanniereVitrine extends StatefulWidget {
  final List<VisuelBan> v;
  final int delai;
  const BanniereVitrine(this.v, this.delai, {super.key});
  @override
  State<BanniereVitrine> createState() => _BanniereVitrineState();
}

class _BanniereVitrineState extends State<BanniereVitrine> {
  final pc = PageController();
  int k = 0;
  Timer? t;

  @override
  void initState() {
    super.initState();
    _go();
  }

  void _go() {
    t?.cancel();
    if (widget.v.length < 2) return;
    t = Timer.periodic(Duration(seconds: widget.delai), (_) {
      if (!mounted || !pc.hasClients) return;
      pc.animateToPage((k + 1) % widget.v.length, duration: const Duration(milliseconds: 450), curve: Curves.easeInOut);
    });
  }

  @override
  void dispose() {
    t?.cancel();
    pc.dispose();
    super.dispose();
  }

  Widget _visuel(VisuelBan im) {
    final fond = im.coul == 'noir' ? kN : im.coul == 'vert' ? kV : Colors.white;
    final ecrit = im.coul == 'noir' ? Colors.white : kN;
    final aTexte = im.titre.isNotEmpty || im.sous.isNotEmpty || im.bouton.isNotEmpty;
    return GestureDetector(
      onTap: () async {
        if (im.ref.isEmpty) return;
        if (Familles.i.produits.isEmpty) await Familles.i.charger();
        if (!mounted) return;
        final p = Familles.i.produit(im.ref);
        if (p != null) Navigator.of(context).push(MaterialPageRoute(builder: (_) => FicheProduit(p)));
      },
      child: Stack(fit: StackFit.expand, children: [
        ImgSrv('${Api.base}/accueil-photo/${im.cle}?v=${Vitrine.i.vBan}', fit: im.dediee ? BoxFit.cover : BoxFit.contain, errorBuilder: (_, __, ___) => Container(color: const Color(0xFFEEF1EA))),
        if (aTexte)
          Align(
            alignment: im.pos == 'd' ? Alignment.centerRight : im.pos == 'c' ? Alignment.center : Alignment.centerLeft,
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 10),
              padding: const EdgeInsets.fromLTRB(10, 7, 10, 7),
              constraints: const BoxConstraints(maxWidth: 200),
              decoration: BoxDecoration(color: fond, borderRadius: BorderRadius.circular(10)),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: im.pos == 'c' ? CrossAxisAlignment.center : CrossAxisAlignment.start, children: [
                if (im.titre.isNotEmpty) Text(im.titre, style: titre(14, c: ecrit), maxLines: 2),
                if (im.sous.isNotEmpty) Text(im.sous, style: texte(11, c: ecrit), maxLines: 2),
                if (im.bouton.isNotEmpty)
                  Container(
                    margin: const EdgeInsets.only(top: 5),
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(color: im.coul == 'vert' ? kN : kV, borderRadius: BorderRadius.circular(6)),
                    child: Text(im.bouton, style: titre(11, c: im.coul == 'vert' ? Colors.white : kN)),
                  ),
              ]),
            ),
          ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24), border: Border.all(color: const Color(0xFFD9DDD2), width: 1.5)),
        clipBehavior: Clip.antiAlias,
        child: SizedBox(
          height: 110,
          child: Stack(children: [
            PageView(controller: pc, onPageChanged: (i) { setState(() => k = i); _go(); }, children: [for (final im in widget.v) _visuel(im)]),
            if (widget.v.length > 1)
              Positioned(
                bottom: 7,
                left: 0,
                right: 0,
                child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  for (var i = 0; i < widget.v.length; i++)
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      width: i == k ? 20 : 7,
                      height: 7,
                      decoration: BoxDecoration(color: i == k ? kV : Colors.white, borderRadius: BorderRadius.circular(4), border: Border.all(color: kN, width: 1.2)),
                    ),
                ]),
              ),
          ]),
        ),
      );
}


/// Ligne d'annonce sous le logo et le panier (Gestion → Paramétrage → Appli). Mise à jour toute seule, sans mise à jour de l'appli.
class AnnonceAppli extends ChangeNotifier {
  static final AnnonceAppli i = AnnonceAppli._();
  AnnonceAppli._();
  String texte = '', coul = 'vert', lien = '';
  // Thème de saison (Paramétrage › Thèmes) : bande montrée quand aucune annonce n'est programmée
  String themeCle = '', themeCourt = '', themeLien = '', themeCoul = '';
  DateTime? _lu;
  Future<void> charger() async {
    if (_lu != null && DateTime.now().difference(_lu!) < const Duration(seconds: 20)) return;
    _lu = DateTime.now();
    final lus = await Future.wait([Api.get('/api/appli/annonce', silencieux: true), Api.get('/api/site/theme', silencieux: true)]);
    final r = lus[0], rt = lus[1];
    final a = r.ok && r.m['annonce'] is Map ? r.m['annonce'] as Map : null;
    final t = '${a?['texte'] ?? ''}'.trim(), c = '${a?['coul'] ?? 'vert'}', l = '${a?['lien'] ?? ''}';
    final th = rt.ok && rt.m['theme'] is Map ? rt.m['theme'] as Map : null;
    final tc = '${th?['cle'] ?? ''}', tt = '${th?['court'] ?? ''}'.trim(), tl = '${th?['lien'] ?? ''}', tco = '${th?['couleur'] ?? ''}';
    if (t == texte && c == coul && l == lien && tc == themeCle && tt == themeCourt && tl == themeLien && tco == themeCoul) return;
    texte = t;
    coul = c;
    lien = l;
    themeCle = tc;
    themeCourt = tt;
    themeLien = tl;
    themeCoul = tco;
    notifyListeners();
  }
}

class LigneAnnonce extends StatelessWidget {
  const LigneAnnonce({super.key});
  Future<void> _ouvrir(BuildContext context, String lien) async {
    if (lien.isEmpty) return;
    final ref = RegExp(r'^saison\.html\?ref=([A-Z0-9-]+)').firstMatch(lien)?[1];
    if (ref != null) {
      if (Familles.i.produits.isEmpty) await Familles.i.charger();
      final p = Familles.i.produit(ref);
      if (p != null && context.mounted) Navigator.of(context).push(MaterialPageRoute(builder: (_) => FicheProduit(p)));
      return;
    }
    final f = RegExp(r'^famille\.html\?f=([a-z0-9-]+)').firstMatch(lien)?[1];
    if (f != null && Familles.i.estFamille(f)) {
      etat.famille = f;
      etat.aller(1);
      return;
    }
    if (context.mounted) ouvrirTuile(context, Tuile('', '', lien));
  }

  @override
  Widget build(BuildContext context) {
    AnnonceAppli.i.charger();
    return ListenableBuilder(
      listenable: AnnonceAppli.i,
      builder: (_, __) {
        final a = AnnonceAppli.i;
        // Bande de la saison toujours montrée quand un thème est actif (11/12/2026), l'annonce de l'atelier vient dessous
        final bande = (a.themeCle.isEmpty || a.themeCourt.isEmpty)
            ? const SizedBox.shrink()
            : GestureDetector(onTap: () => _ouvrir(context, a.themeLien), child: BandeSaison(a.themeCle, a.themeCourt + (a.themeLien.isEmpty ? '' : ' ›'), couleur: a.themeCoul));
        return bande;   // plus de ligne verte d'annonce (12/12/2026) : seule la bande du thème sous l'en-tête
      },
    );
  }
}

/// Bande du thème de saison (maquette validée le 11/12/2026), mêmes motifs que sur le site
class BandeSaison extends StatelessWidget {
  final String cle, msg, couleur;
  const BandeSaison(this.cle, this.msg, {this.couleur = '', super.key});
  // fond, couleur du texte, fond de la pastille, texte de la pastille, bordure de la pastille
  static const styles = <String, List<Color?>>{
    'noel': [Color(0xFFB3263A), Colors.white, Color(0xFFB3263A), Colors.white, null],
    'nouvelan': [kN, Colors.white, kN, Colors.white, null],
    'stvalentin': [Color(0xFFE8456B), Colors.white, Color(0xFFE8456B), Colors.white, null],
    'paques': [Color(0xFFF3FBEA), kN, Colors.white, kN, kN],
    'ete': [Color(0xFF2E8FD6), kN, Colors.white, kN, null],
    'rentree': [Colors.white, kN, Colors.white, kN, Color(0xFF2E8FD6)],
    'halloween': [Color(0xFFF07A1A), kN, Color(0xFFF07A1A), kN, null],
    'bf': [kN, kV, kN, kV, null],
  };
  /// Fond du thème en cours (couleur choisie dans la Gestion, sinon celle du thème) ; null si aucun thème n'est en ligne
  static Color? fondTheme(String cle, String couleur) {
    if (cle.isEmpty) return null;
    final n = RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(couleur) ? int.parse(couleur.substring(1), radix: 16) : null;
    return n != null ? Color(0xFF000000 | n) : (styles[cle]?[0] ?? kN);
  }

  static bool estClair(Color c) => (0.299 * c.red + 0.587 * c.green + 0.114 * c.blue) / 255 > 0.6;

  /// Motifs du thème, à poser derrière l'en-tête de l'appli
  static Widget motifs(String cle, Color fond) => ClipRect(child: CustomPaint(painter: _MotifsSaison(cle, fond)));

  @override
  Widget build(BuildContext context) {
    var st = styles[cle] ?? styles['nouvelan']!;   // thème inconnu de cette version de l'appli : bande unie à la couleur choisie dans la Gestion
    final n = RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(couleur) ? int.parse(couleur.substring(1), radix: 16) : null;
    if (n != null) {
      // couleur choisie dans la Gestion : texte noir ou blanc selon la luminosité
      final c = Color(0xFF000000 | n), clair = (0.299 * ((n >> 16) & 255) + 0.587 * ((n >> 8) & 255) + 0.114 * (n & 255)) / 255 > 0.6;
      st = [c, clair ? kN : Colors.white, c, clair ? kN : Colors.white, null];
    }
    return SizedBox(
      height: 30,
      width: double.infinity,
      child: Stack(alignment: Alignment.center, children: [
        Positioned.fill(child: ClipRect(child: CustomPaint(painter: _MotifsSaison(cle, st[0]!)))),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
          decoration: BoxDecoration(color: st[2], borderRadius: BorderRadius.circular(99), border: st[4] == null ? null : Border.all(color: st[4]!, width: 1.5)),
          child: Text(msg, maxLines: 1, overflow: TextOverflow.ellipsis, style: texte(11.5, c: st[3]!, w: FontWeight.w700)),
        ),
      ]),
    );
  }
}

class _MotifsSaison extends CustomPainter {
  final String cle;
  final Color fond;
  _MotifsSaison(this.cle, this.fond);
  int _g = 4;
  double _alea() {
    _g = (_g * 16807) % 2147483647;
    return (_g - 1) / 2147483646;
  }

  void _texte(Canvas c, String t, double x, double y, double taille, Color col) {
    final tp = TextPainter(text: TextSpan(text: t, style: TextStyle(fontSize: taille, color: col, fontWeight: FontWeight.w800)), textDirection: TextDirection.ltr)..layout();
    tp.paint(c, Offset(x, y - tp.height / 2));
  }

  @override
  void paint(Canvas c, Size s) {
    _g = 4;
    c.drawRect(Offset.zero & s, Paint()..color = fond);
    final w = s.width, h = s.height, n = (w / 22).round();
    if (cle == 'ete') {
      final p = Path()..moveTo(0, h - 8);
      for (double x = 0; x < w + 30; x += 30) {
        p.quadraticBezierTo(x + 15, h - 16, x + 30, h - 8);
      }
      p
        ..lineTo(w, h)
        ..lineTo(0, h)
        ..close();
      c.drawPath(p, Paint()..color = Colors.white.withOpacity(0.25));
      c.drawCircle(Offset(w - 30, h / 2), 9, Paint()..color = const Color(0xFFF5C542));
      return;
    }
    if (cle == 'rentree') {
      final l = Paint()..color = const Color(0xFFBFE3FF);
      for (double x = 0; x < w; x += 14) {
        c.drawLine(Offset(x, 0), Offset(x, h), l);
      }
      for (double y = 0; y < h; y += 14) {
        c.drawLine(Offset(0, y), Offset(w, y), l);
      }
      c.drawLine(const Offset(30, 0), Offset(30, h), Paint()
        ..color = const Color(0xFFE8456B)
        ..strokeWidth = 1.5);
      return;
    }
    for (var i = 0; i < n; i++) {
      final x = _alea() * w, y = 4 + _alea() * (h - 8), k = 0.7 + _alea() * 0.6;
      switch (cle) {
        case 'noel': {
          _texte(c, '✻', x, y, 12 * k, Colors.white.withOpacity(0.85));
        }
        case 'stvalentin': {
          _texte(c, '♥', x, y, 13 * k, Colors.white.withOpacity(0.8));
        }
        case 'bf': {
          _texte(c, '%', x, y, 10 * k, kV.withOpacity(0.35));
        }
        case 'nouvelan': {
          final col = [kV, const Color(0xFFF5C542), Colors.white][(_alea() * 3).floor() % 3];
          c.save();
          c.translate(x, y);
          c.rotate((_alea() * 100 - 50) * 3.14159 / 180);
          c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(0, 0, 4.5 * k, 8 * k), const Radius.circular(1.5)), Paint()..color = col);
          c.restore();
        }
        case 'paques': {
          final col = [const Color(0xFFFFE38A), const Color(0xFFB8F08E), const Color(0xFFFFC2D6), const Color(0xFFBFE3FF)][(_alea() * 4).floor() % 4];
          final r = Rect.fromCenter(center: Offset(x, y), width: 9 * k, height: 12 * k);
          c.drawOval(r, Paint()..color = col);
          c.drawOval(r, Paint()
            ..color = kN
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1);
        }
        case 'halloween': {
          c.save();
          c.translate(x, y);
          c.scale(k);
          final p = Path()
            ..moveTo(-9, 0)
            ..quadraticBezierTo(-6, -5, -4, -1)
            ..quadraticBezierTo(-2, -4, 0, -1)
            ..quadraticBezierTo(2, -4, 4, -1)
            ..quadraticBezierTo(6, -5, 9, 0)
            ..quadraticBezierTo(5, 0, 4, 3)
            ..quadraticBezierTo(2, 1, 0, 3)
            ..quadraticBezierTo(-2, 1, -4, 3)
            ..quadraticBezierTo(-5, 0, -9, 0)
            ..close();
          c.drawPath(p, Paint()..color = kN);
          c.restore();
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _MotifsSaison o) => o.cle != cle || o.fond != fond;
}


/// Maquette 2.2-A : une seule bande fine sous « Bonjour » (promo du moment, puis hivernage), qui tourne toutes les 5 s
class BandeAccueil extends StatefulWidget {
  const BandeAccueil({super.key});
  @override
  State<BandeAccueil> createState() => _BandeAccueilState();
}

class _BandeAccueilState extends State<BandeAccueil> {
  final pc = PageController();
  int k = 0;
  Timer? t;

  // promo -26 % : jusqu'au 31/12/2026 inclus (heure de Paris)
  bool get _promo => DateTime.now().toUtc().add(const Duration(hours: 1)).isBefore(DateTime.utc(2027, 1, 1));

  List<String> get _slides => [if (_promo) 'promo', if (Hivernage.i.actif) 'hiver'];

  @override
  void initState() {
    super.initState();
    t = Timer.periodic(const Duration(seconds: 5), (_) {
      final n = _slides.length;
      if (!mounted || n < 2 || !pc.hasClients) return;
      pc.animateToPage((k + 1) % n, duration: const Duration(milliseconds: 450), curve: Curves.easeInOut);
    });
  }

  @override
  void dispose() {
    t?.cancel();
    pc.dispose();
    super.dispose();
  }

  void _detail(String s) => showModalBottomSheet(
        context: context,
        backgroundColor: Colors.white,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
        builder: (_) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: s == 'promo'
                ? [
                    TitreSection('−26 % sur tout le site', s: 21),
                    const SizedBox(height: 10),
                    Text('Jusqu’au 31 décembre, −26 % sur tout le site et l’appli. Livraison offerte dès 9 € d’achat.', style: texte(14.5)),
                  ]
                : [
                    TitreSection('❄ Mode hivernage · 22 déc. → 3 janv.', s: 19),
                    const SizedBox(height: 10),
                    Text('On imprime toujours. Retrait à l’atelier provisoire de Montréverd, paiement par carte dans l’appli.', style: texte(14.5)),
                  ]),
          ),
        ),
      );

  Widget _barre(Color c) => Transform(transform: Matrix4.skewX(-0.25), alignment: Alignment.center, child: Container(width: 5, height: 36, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(2))));

  Widget _slide(String s) {
    if (s == 'hiver') {
      return GestureDetector(
        onTap: () => _detail(s),
        child: Container(
          decoration: BoxDecoration(color: kN, borderRadius: BorderRadius.circular(14)),
          padding: const EdgeInsets.only(left: 12, right: 12),
          child: Row(children: [
            _barre(kV),
            const SizedBox(width: 10),
            Expanded(
              child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('❄ Hivernage · 22 déc. → 3 janv.', style: titre(15, c: kV), maxLines: 1, overflow: TextOverflow.ellipsis),
                Text('Retrait à Montréverd, paiement par carte dans l’appli', style: texte(12, c: Colors.white), maxLines: 1, overflow: TextOverflow.ellipsis),
              ]),
            ),
          ]),
        ),
      );
    }
    final v = Vitrine.i.visuels;
    return GestureDetector(
      onTap: () => _detail(s),
      child: Container(
        decoration: BoxDecoration(gradient: const LinearGradient(colors: [Color(0xFFFBF6E6), Color(0xFFF3E7C2)]), borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xFFEADBA6))),
        clipBehavior: Clip.antiAlias,
        padding: const EdgeInsets.only(left: 12),
        child: Row(children: [
          _barre(const Color(0xFFD9A92A)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('−26 % sur tout le site', style: titre(15.5), maxLines: 1, overflow: TextOverflow.ellipsis),
              FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text('Jusqu’au 31 décembre · livraison offerte dès 9 €', style: texte(12, c: const Color(0xFF5D4A10)), maxLines: 1)),
            ]),
          ),
          if (v.isNotEmpty)
            SizedBox(
              width: 76,
              height: double.infinity,
              child: ImgSrv('${Api.base}/accueil-photo/${v.first.cle}?v=${Vitrine.i.vBan}', fit: BoxFit.cover, alignment: Alignment.centerRight, errorBuilder: (_, __, ___) => const SizedBox.shrink()),
            ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final L = _slides;
    if (L.isEmpty) return const SizedBox.shrink();
    if (k >= L.length) k = 0;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(children: [
        SizedBox(height: 62, child: PageView(controller: pc, onPageChanged: (i) => setState(() => k = i), children: [for (final s in L) _slide(s)])),
        if (L.length > 1)
          Padding(
            padding: const EdgeInsets.only(top: 7),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              for (var i = 0; i < L.length; i++)
                AnimatedContainer(duration: const Duration(milliseconds: 200), margin: const EdgeInsets.symmetric(horizontal: 2.5), width: i == k ? 18 : 6, height: 6, decoration: BoxDecoration(color: i == k ? kN : const Color(0xFFC9CFC4), borderRadius: BorderRadius.circular(3))),
            ]),
          ),
      ]),
    );
  }
}
