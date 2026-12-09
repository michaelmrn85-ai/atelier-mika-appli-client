import 'dart:async';
import 'package:flutter/material.dart';
import 'theme.dart';
import 'deposer.dart';
import 'support.dart';
import 'devis.dart';
import 'fichiers.dart';
import 'tarifs.dart';

class Catalogue extends StatefulWidget {
  const Catalogue({super.key});
  @override
  State<Catalogue> createState() => _CatalogueState();
}

class _CatalogueState extends State<Catalogue> with WidgetsBindingObserver {
  String filtre = 'Tout';
  final q = TextEditingController();

  Timer? _veille;
  bool _actualisation = false;
  Future<void> _rafraichir() async {
    if (_actualisation || !mounted) return;
    _actualisation = true;
    try {
      await Tarifs.chargerBache();
      if (mounted) setState(() {});
    } finally { _actualisation = false; }
  }
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _rafraichir();
    _veille = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted && ModalRoute.of(context)?.isCurrent == true) _rafraichir();
    });
  }
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _rafraichir();
  }
  @override
  void dispose() {
    _veille?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    q.dispose();
    super.dispose();
  }

  static const produits = [
    ('Documents', 'documents', 'Impression de documents', 'A5, A4, A3 en volume · sous 24 h'),
    ('Documents', 'photos', 'Impression photos', '10×15, 13×18, A4 · sous 24 h'),
    ('Plans', 'affiches', 'Impression Affiches', 'A3, A2, A1 · sous 24 h'),
    ('Plans', 'plans', 'Impression Plans', 'A3, A2, A1 · sous 24 h'),
    ('Flyers', 'flyers', 'Flyers', 'Choisir les options · délai 5 jours'),
    ('Cartes', 'cartes', 'Carte de visite', 'Choisir les options · délai 3 jours'),
    ('Livrets', 'brochures', 'Livret', 'Livret A5 pour des occasions : messe, baptême… · sous 24 h'),
    ('Livrets', 'brochures', 'Brochure', 'Brochure A4 pour vos catalogues, programmes… · sous 24 h'),
    ('Livrets', 'brochures', 'Dépliant', 'A5 ou A4 plié en deux · sous 24 h'),
    ('Plans', 'baches', 'Bâche', 'PVC 510 g, au m² · sur mesure'),
  ];

  @override
  Widget build(BuildContext context) {
    String nn(String t) => t.toLowerCase().replaceAll(RegExp(r's\b'), '');
    final connus = produits.map((p) => nn(p.$3)).toList();
    final extra = [
      for (final g in Tarifs.supportsGestion)
        if (!connus.any((n) => n.contains(nn(g['produit'].toString()))) && ProdGestion(g).vars.isNotEmpty) g
    ];
    final liste = produits.where((p) => (p.$2 != 'baches' || Tarifs.bacheM2 > 0) && (filtre == 'Tout' || p.$1 == filtre) && (q.text.isEmpty || p.$3.toLowerCase().contains(q.text.toLowerCase()))).toList();
    return ListView(padding: const EdgeInsets.all(16), children: [
      Container(
        height: 52,
        padding: const EdgeInsets.symmetric(horizontal: 18),
        decoration: BoxDecoration(border: Border.all(color: kN, width: 2), borderRadius: BorderRadius.circular(26)),
        child: Row(children: [
          const Icon(Icons.search, color: Color(0xFF7A8576), size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              controller: q,
              onChanged: (_) => setState(() {}),
              style: texte(15),
              decoration: InputDecoration(border: InputBorder.none, hintText: 'Chercher un produit', hintStyle: texte(15, c: const Color(0xFF7A8576))),
            ),
          ),
        ]),
      ),
      const SizedBox(height: 14),
      SizedBox(
        height: 40,
        child: ListView(scrollDirection: Axis.horizontal, children: [
          for (final f in ['Tout', 'Documents', 'Plans', 'Flyers', 'Cartes', 'Livrets'])
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: GestureDetector(
                onTap: () => setState(() => filtre = f),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                      color: f == filtre ? kN : null, border: f == filtre ? null : Border.all(color: kT, width: 1.5), borderRadius: BorderRadius.circular(20)),
                  child: Text(f, style: texte(14, c: f == filtre ? kV : kN, w: FontWeight.w700)),
                ),
              ),
            ),
        ]),
      ),
      const SizedBox(height: 8),
      for (final g in extra.where((g) => filtre == 'Tout' && (q.text.isEmpty || ProdGestion(g).libelle.toLowerCase().contains(q.text.toLowerCase()))))
        GestureDetector(
          onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => MesFichiers(ProdGestion(g)))),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: kT))),
            child: Row(children: [
              ClipRRect(borderRadius: BorderRadius.circular(14), child: Image.asset('assets/img/documents.jpg', width: 72, height: 72, fit: BoxFit.cover)),
              const SizedBox(width: 14),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(ProdGestion(g).libelle, style: titre(16)), const SizedBox(height: 3), Text('Choisir les options', style: texte(13.5, c: kG))])),
              const Icon(Icons.chevron_right, color: kG, size: 20),
            ]),
          ),
        ),
      for (final p in liste)
        GestureDetector(
          onTap: () {
            final Widget? ecran = switch (p.$2) {
              'documents' => const Deposer(),
              'photos' => MesFichiers(ProdPhoto()),
              'plans' => const Deposer(type: 'plans'),
              'affiches' => const Deposer(type: 'affiches'),
              'flyers' => const Support(type: 'flyers'),
              'cartes' => const Support(type: 'cartes'),
              'baches' => MesFichiers(ProdBache()),
              'brochures' => MesFichiers(p.$3 == 'Livret' ? ProdLivret(false) : p.$3 == 'Dépliant' ? ProdDepliant() : ProdLivret(true)),
              _ => Devis(produit: p.$3),
            };
            if (ecran != null) Navigator.of(context).push(MaterialPageRoute(builder: (_) => ecran));
          },
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: kT))),
            child: Row(children: [
              ClipRRect(borderRadius: BorderRadius.circular(14), child: Image.asset('assets/img/${p.$2 == 'baches' ? 'affiches' : p.$2}.jpg', width: 72, height: 72, fit: BoxFit.cover)),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(p.$3, style: titre(16)),
                  const SizedBox(height: 3),
                  Text(p.$4, style: texte(13.5, c: kG)),
                ]),
              ),
              const Icon(Icons.chevron_right, color: kG, size: 20),
            ]),
          ),
        ),
    ]);
  }
}
