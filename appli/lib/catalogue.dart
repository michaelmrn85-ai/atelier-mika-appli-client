import 'dart:async';
import 'package:flutter/material.dart';
import 'theme.dart';
import 'deposer.dart';
import 'fichiers.dart';
import 'tarifs.dart';

class Catalogue extends StatefulWidget {
  final String filtreInitial;
  const Catalogue({super.key, this.filtreInitial = 'Tout'});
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
    } finally {
      _actualisation = false;
    }
  }

  @override
  void initState() {
    super.initState();
    filtre = widget.filtreInitial;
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

  static const atelier = 'Impression Atelier';
  static const communication = 'Support de com’';

  static const produits = [
    (
      'impression',
      'documents',
      'Impression de documents',
      'A5, A4, A3 en volume'
    ),
    ('photo', 'photos', 'Impression photos', '10×15, 13×18, A4'),
    ('traceur', 'plans', 'Impression de plans', 'A3, A2, A1'),
    ('traceur', 'affiches', 'Impression d’affiches', 'A3, A2, A1'),
    ('livret', 'livret', 'Livret', 'Livret A5 pour vos occasions'),
    ('depliant', 'depliant', 'Dépliant', 'A5 ou A4 plié en deux'),
    (
      'catalogue',
      'catalogue',
      'Brochure et catalogue',
      'Brochure A4 pour vos catalogues et programmes'
    ),
    ('bache', 'baches', 'Bâche', 'PVC 510 g, au m² · sur mesure'),
  ];

  Widget _ligne(
      String nom, String sousTitre, String image, Widget Function() ouvrir) {
    return InkWell(
      onTap: () => Navigator.of(context)
          .push(MaterialPageRoute(builder: (_) => ouvrir())),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration:
            const BoxDecoration(border: Border(bottom: BorderSide(color: kT))),
        child: Row(children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: Image.asset(image, width: 76, height: 76, fit: BoxFit.cover),
          ),
          const SizedBox(width: 14),
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Text(nom, style: titre(16)),
                const SizedBox(height: 3),
                Text(sousTitre, style: texte(13.5, c: kG)),
              ])),
          const Icon(Icons.chevron_right, color: kG, size: 20),
        ]),
      ),
    );
  }

  Widget _produit((String, String, String, String) p) {
    final prod = switch (p.$2) {
      'documents' || 'plans' || 'affiches' => ProdImpression(p.$2),
      'photos' => ProdPhoto(),
      'baches' => ProdBache(),
      'depliant' => ProdDepliant(),
      _ => ProdLivret(p.$2 == 'catalogue'),
    };
    return _ligne(
        p.$3,
        p.$4,
        prod.image,
        () => switch (p.$2) {
              'documents' => const Deposer(),
              'plans' || 'affiches' => Deposer(type: p.$2),
              _ => MesFichiers(prod),
            });
  }

  @override
  Widget build(BuildContext context) {
    final actifs = Tarifs.produitsGestion;
    final extras = [
      for (final g in Tarifs.supportsGestion) ProdGestion(g),
      for (final p in actifs)
        if (p['famille'] == 'ephemere')
          ProdGestion({
            'produit': p['nom'],
            'ephemere': true,
            'variantes': [p]
          }),
    ];
    bool disponible((String, String, String, String) p) => actifs.any((x) =>
        x['famille'] == p.$1 &&
        (p.$1 != 'traceur' ||
            x['papier'] == (p.$2 == 'plans' ? 'plan' : 'affiche')));
    final recherche = q.text.trim().toLowerCase();
    bool cherche(String nom) => nom.toLowerCase().contains(recherche);
    final liste =
        produits.where((p) => disponible(p) && cherche('${p.$3} ${p.$4}'));
    final impressions = filtre == 'Tout' || filtre == atelier
        ? [
            for (final p in liste)
              if (p.$1 != 'bache') _produit(p)
          ]
        : <Widget>[];
    final supports = filtre == atelier
        ? <Widget>[]
        : [
            if (filtre == 'Tout' || filtre == communication)
              for (final p in liste)
                if (p.$1 == 'bache') _produit(p),
            for (final p in extras)
              if (p.vars.isNotEmpty &&
                  cherche(p.libelle) &&
                  (filtre == 'Tout' ||
                      filtre == communication ||
                      Tarifs.categorieSupport(p.g) == filtre))
                _ligne(p.libelle, 'Choisir les options', p.image,
                    () => MesFichiers(p)),
          ];
    return ListView(padding: const EdgeInsets.all(16), children: [
      Container(
        height: 52,
        padding: const EdgeInsets.symmetric(horizontal: 18),
        decoration: BoxDecoration(
            border: Border.all(color: kN, width: 2),
            borderRadius: BorderRadius.circular(26)),
        child: Row(children: [
          const Icon(Icons.search, color: Color(0xFF7A8576), size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              controller: q,
              onChanged: (_) => setState(() {}),
              style: texte(15),
              decoration: InputDecoration(
                  border: InputBorder.none,
                  hintText: 'Chercher un produit',
                  hintStyle: texte(15, c: const Color(0xFF7A8576))),
            ),
          ),
        ]),
      ),
      const SizedBox(height: 14),
      Wrap(spacing: 8, runSpacing: 4, children: [
        for (final f in [
          'Tout',
          atelier,
          communication,
          if (widget.filtreInitial != 'Tout') widget.filtreInitial
        ])
          ChoiceChip(
            label: Text(f,
                style: texte(13, c: f == filtre ? kV : kN, w: FontWeight.w700)),
            selected: f == filtre,
            showCheckmark: false,
            selectedColor: kN,
            backgroundColor: Colors.white,
            side: BorderSide(color: f == filtre ? kN : kT),
            onSelected: (_) => setState(() => filtre = f),
          ),
      ]),
      for (final (nom, lignes) in [
        (atelier, impressions),
        (communication, supports)
      ])
        if (lignes.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.only(top: 18, bottom: 4),
            child: Semantics(header: true, child: Text(nom, style: titre(18))),
          ),
          ...lignes,
        ],
      if (impressions.isEmpty && supports.isEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 16),
          child: Text(
            Tarifs.catalogueCharge
                ? 'Aucun produit disponible pour cette sélection.'
                : 'Catalogue en cours de chargement ou indisponible.',
            style: texte(14, c: kG),
          ),
        ),
    ]);
  }
}
