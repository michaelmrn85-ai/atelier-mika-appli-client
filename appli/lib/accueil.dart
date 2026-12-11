import 'package:flutter/material.dart';
import 'theme.dart';
import 'etat.dart';
import 'deposer.dart';
import 'support.dart';
import 'devis.dart';
import 'fichiers.dart';
import 'compte_ecrans.dart';
import 'horaires.dart';
import 'vitrine.dart';
import 'api.dart';
import 'dart:async';
import 'familles.dart';
import 'documents.dart' show eurosDe;

class Accueil extends StatelessWidget {
  const Accueil({super.key});

  Widget _carte(BuildContext context, String img, String titreTxt, Widget Function() ecran, [String? sous]) => GestureDetector(
      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ecran())),
      child: Container(
        decoration: BoxDecoration(border: Border.all(color: kT), borderRadius: BorderRadius.circular(16), color: Colors.white),
        clipBehavior: Clip.antiAlias,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Image.asset(img, height: 84, width: double.infinity, fit: BoxFit.cover),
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
    if (k == 'photos.jpg') return () => MesFichiers(ProdPhoto());
    if (k == 'flyers.jpg') return () => const Support(type: 'flyers');
    if (k == 'plans.jpg') return () => const Deposer(type: 'plans');
    return null;
  }

  Widget _carteVitrine(BuildContext context, CarteVitrine c) {
    final ecran = _ecranDe(c);
    final Widget visuel = c.photo.isNotEmpty
        ? Image.network('${Api.base}/accueil-photo/${c.photo}', height: 84, width: double.infinity, fit: BoxFit.cover, errorBuilder: (_, __, ___) => Container(height: 84, color: kD))
        : Image.asset('assets/img/${c.img}', height: 84, width: double.infinity, fit: BoxFit.cover, errorBuilder: (_, __, ___) => Container(height: 84, color: kD));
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
          visuelTuile(Tuile(nom, t.sub, t.lien, ref: t.ref, photo: t.photo, img: t.img, icone: t.icone), 146, 98, r: 0),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(nom, style: titre(14), maxLines: 2, overflow: TextOverflow.ellipsis),
              const SizedBox(height: 2),
              Text(bas, style: texte(12.5, c: kG), maxLines: 1, overflow: TextOverflow.ellipsis),
            ]),
          ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Column(children: [
        const LigneAnnonce(),
        Expanded(child: _liste(context)),
      ]);

  Widget _liste(BuildContext context) {
    Familles.i.charger();
    return ListView(padding: const EdgeInsets.all(16), children: [
        GestureDetector(
          onTap: () => etat.aller(1),
          child: Container(
          height: 52,
          padding: const EdgeInsets.symmetric(horizontal: 18),
          decoration: BoxDecoration(border: Border.all(color: kN, width: 2), borderRadius: BorderRadius.circular(26)),
          child: Row(children: [
            const Icon(Icons.search, color: Color(0xFF7A8576), size: 20),
            const SizedBox(width: 10),
            Text('On imprime quoi aujourd’hui ?', style: texte(15, c: const Color(0xFF7A8576))),
          ]),
        )),
        ListenableBuilder(listenable: Vitrine.i, builder: (_, __) => Vitrine.i.visuels.isEmpty ? const SizedBox.shrink() : Padding(padding: const EdgeInsets.only(top: 14), child: BanniereVitrine(Vitrine.i.visuels, Vitrine.i.delai))),
        const SizedBox(height: 14),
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
        // Accueil par famille (11/12/2026) : une ligne par famille, dans l'ordre de la Gestion, « Voir tout » en haut, pas de case « + »
        ListenableBuilder(
            listenable: Familles.i,
            builder: (_, __) {
              final F = Familles.i;
              return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                for (final k in familles)
                  if (F.tuiles(k).isNotEmpty) _ligneFamille(context, k, F.tuiles(k)),
              ]);
            }),
        if (enqueteOuverte()) ...[
          const SizedBox(height: 14),
          GestureDetector(
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const EnqueteEcran())),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: kD, border: Border.all(color: kN, width: 2), borderRadius: BorderRadius.circular(16)),
              child: Row(children: [
                const Icon(Icons.rate_review_outlined, size: 26),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Testeur de l’appli ?', style: titre(15.5)),
                    Text('Dites-nous ce qui peut être amélioré.', style: texte(13, c: kG)),
                  ]),
                ),
                const Icon(Icons.chevron_right, size: 20),
              ]),
            ),
          ),
        ],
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
        Image.network('${Api.base}/accueil-photo/${im.cle}', fit: BoxFit.cover, errorBuilder: (_, __, ___) => Container(color: const Color(0xFFEEF1EA))),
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
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(16),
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
  DateTime? _lu;
  Future<void> charger() async {
    if (_lu != null && DateTime.now().difference(_lu!) < const Duration(minutes: 5)) return;
    _lu = DateTime.now();
    final r = await Api.get('/api/appli/annonce');
    final a = r.ok && r.m['annonce'] is Map ? r.m['annonce'] as Map : null;
    final t = '${a?['texte'] ?? ''}'.trim(), c = '${a?['coul'] ?? 'vert'}', l = '${a?['lien'] ?? ''}';
    if (t == texte && c == coul && l == lien) return;
    texte = t;
    coul = c;
    lien = l;
    notifyListeners();
  }
}

class LigneAnnonce extends StatelessWidget {
  const LigneAnnonce({super.key});
  @override
  Widget build(BuildContext context) {
    AnnonceAppli.i.charger();
    return ListenableBuilder(
      listenable: AnnonceAppli.i,
      builder: (_, __) {
        final a = AnnonceAppli.i;
        if (a.texte.isEmpty) return const SizedBox.shrink();
        final fond = a.coul == 'noir' ? kN : a.coul == 'blanc' ? Colors.white : kV;
        final ecrit = a.coul == 'noir' ? kV : kN;
        return GestureDetector(
          onTap: () async {
            if (a.lien.isEmpty) return;
            final ref = RegExp(r'^saison\.html\?ref=([A-Z0-9-]+)').firstMatch(a.lien)?[1];
            if (ref != null) {
              if (Familles.i.produits.isEmpty) await Familles.i.charger();
              final p = Familles.i.produit(ref);
              if (p != null && context.mounted) Navigator.of(context).push(MaterialPageRoute(builder: (_) => FicheProduit(p)));
              return;
            }
            final f = RegExp(r'^famille\.html\?f=([a-z]+)').firstMatch(a.lien)?[1];
            if (f != null && familles.contains(f)) {
              etat.famille = f;
              etat.aller(1);
              return;
            }
            if (context.mounted) ouvrirTuile(context, Tuile('', '', a.lien));
          },
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(color: fond, border: a.coul == 'blanc' ? const Border(bottom: BorderSide(color: kT)) : null),
            child: Text(a.texte, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis, style: texte(12.5, c: ecrit, w: FontWeight.w700)),
          ),
        );
      },
    );
  }
}
