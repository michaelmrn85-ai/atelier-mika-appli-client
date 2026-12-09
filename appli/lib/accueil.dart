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

  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.all(16), children: [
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
        const SizedBox(height: 18),
        ListenableBuilder(
            listenable: Vitrine.i,
            builder: (_, __) {
              final v = Vitrine.i;
              return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Transform(
                      transform: Matrix4.skewX(-0.24),
                      child: Container(width: 7, height: 24, decoration: BoxDecoration(color: kV, borderRadius: BorderRadius.circular(2)))),
                  const SizedBox(width: 10),
                  Expanded(child: Text(v.titre, style: titre(20))),
                ]),
                if (v.sousTitre.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text(v.sousTitre, style: texte(13.5, c: kG))),
                const SizedBox(height: 12),
                GridView.count(
                  crossAxisCount: 2,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  childAspectRatio: 0.98,
                  children: v.cartes != null
                      ? [for (final c in v.cartes!) _carteVitrine(context, c)]
                      : [
                          _carte(context, 'assets/img/documents.jpg', 'Impression de documents', () => const Deposer(), 'A5, A4, A3 en volume'),
                          _carte(context, 'assets/img/photos.jpg', 'Impression photos', () => MesFichiers(ProdPhoto()), '10×15, 13×18, A4'),
                          _carte(context, 'assets/img/flyers.jpg', 'Flyers', () => const Support(type: 'flyers')),
                          _carte(context, 'assets/img/plans.jpg', 'Plans', () => const Deposer(type: 'plans')),
                        ],
                ),
              ]);
            }),
        const SizedBox(height: 14),
        GestureDetector(
          onTap: () => etat.aller(1),
          child: Container(
          height: 48,
          alignment: Alignment.center,
          decoration: BoxDecoration(border: Border.all(color: kN, width: 2), borderRadius: BorderRadius.circular(14)),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Text('Voir tout le catalogue', style: titre(14.5)),
            const Icon(Icons.chevron_right, size: 18),
          ]),
        )),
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
