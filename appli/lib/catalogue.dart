import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'api.dart';
import 'etat.dart';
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
  static const saison = 'Produits éphémères';
  static const creationAtelier = 'Création à l’atelier';

  static const saisons = <String, (String, Color)>{
    'noel': ('Noël', Color(0xFFA32039)),
    'paques': ('Pâques', Color(0xFF9B64B4)),
    'ete': ('Été', Color(0xFFD59C14)),
    'halloween': ('Halloween', Color(0xFFCE681B)),
    'black-friday': ('Black Friday', Color(0xFF171717)),
  };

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

  Widget _ligne(String nom, String sousTitre, String image, VoidCallback ouvrir,
      {String? photoUrl, Color? accent}) {
    return InkWell(
      onTap: ouvrir,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
            border: Border(
                bottom: BorderSide(
                    color: accent ?? kT, width: accent == null ? 1 : 2))),
        child: Row(children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: photoUrl == null
                ? Image.asset(image, width: 76, height: 76, fit: BoxFit.cover)
                : Image.network('${Api.base}$photoUrl',
                    width: 76,
                    height: 76,
                    fit: BoxFit.cover,
                    errorBuilder: (context, erreur, trace) => Image.asset(image,
                        width: 76, height: 76, fit: BoxFit.cover)),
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

  void _naviguer(Widget Function() page) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => page()));
  }

  bool _ajoutEnCours = false;

  Future<void> _ajouterProduit(ProdGestion produit) async {
    if (_ajoutEnCours) return;
    final fiche = produit.vars.single;
    final ref = fiche['ref'].toString();
    final creation = fiche['creation'];
    final promo = fiche['promo'];
    final prix = (promo is Map ? promo['ttc'] : null) ?? fiche['ttc'];
    final centimes = ((prix as num) * 100).round();
    final confirme = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(produit.libelle),
        content: SingleChildScrollView(
            child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if ((fiche['description'] ?? '').toString().isNotEmpty) ...[
              Text(fiche['description'].toString()),
              const SizedBox(height: 8),
            ],
            Text(
                '${(centimes / 100).toStringAsFixed(2).replaceAll('.', ',')} € TTC'),
            if (creation is Map)
              Text(
                  'Lot de ${creation['quantite']} pièces · ${creation['largeur']} × ${creation['hauteur']} mm'),
            if (fiche['ecoParticipationTtc'] is num)
              Text(
                  'Dont ${(fiche['ecoParticipationTtc'] as num).toStringAsFixed(2).replaceAll('.', ',')} € d’éco-participation TTC'),
          ],
        )),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Annuler')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Ajouter au panier')),
        ],
      ),
    );
    if (!mounted || confirme != true || _ajoutEnCours) return;
    _ajoutEnCours = true;
    try {
      final r = await Api.post('/api/commande-v2/creer', {
        'lignes': jsonEncode([
          {'ref': ref, 'qte': 1}
        ]),
        'panierId': await Api.panierId(),
        'canal': 'appli',
        'prixAttenduCentimes': centimes,
      });
      if (!mounted) return;
      if (r.ok && r.m['id'] is String && r.m['total'] is num) {
        etat.ajouter(Ligne(produit.libelle, ref, produit.image,
            ((r.m['total'] as num) * 100).round(),
            id: r.m['id'] as String, references: [ref]));
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Produit ajouté au panier.')));
      } else {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(r.erreur)));
        await _rafraichir();
      }
    } finally {
      _ajoutEnCours = false;
    }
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
        () => _naviguer(() => switch (p.$2) {
              'documents' => const Deposer(),
              'plans' || 'affiches' => Deposer(type: p.$2),
              _ => MesFichiers(prod),
            }));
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
    final livresPhoto = actifs.where((p) =>
        p['famille'] == 'livre' &&
        p['ref'] == 'LIV-0001' &&
        cherche((p['nom'] ?? '').toString()));
    final impressions = filtre == 'Tout' || filtre == atelier
        ? [
            for (final p in liste)
              if (p.$1 != 'bache') _produit(p),
            for (final livre in livresPhoto)
              _ligne(
                livre['nom'].toString(),
                'Créer mon livre photo',
                ProdPhoto().image,
                () async {
                  final ouvert = await launchUrl(
                    Uri.parse('${Api.base}/livre-photo.html?appli=1'),
                    mode: LaunchMode.externalApplication,
                  );
                  if (!ouvert && context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                      content:
                          Text('Impossible d’ouvrir l’éditeur du livre photo.'),
                    ));
                  }
                },
              )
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
                  !p.ephemere &&
                  cherche(p.libelle) &&
                  (filtre == 'Tout' ||
                      filtre == communication ||
                      Tarifs.categorieSupport(p.g) == filtre))
                _ligne(p.libelle, 'Choisir les options', p.image,
                    () => _naviguer(() => MesFichiers(p))),
          ];
    final creations = filtre != 'Tout' && filtre != creationAtelier
        ? <Widget>[]
        : [
            for (final p in actifs)
              if (p['famille'] == 'creation' &&
                  p['creation'] is Map &&
                  p['ttc'] is num &&
                  cherche(p['nom'].toString()))
                _ligne(
                    p['nom'].toString(),
                    'Lot de ${p['creation']['quantite']} pièces',
                    'assets/img/accueil-ephemere.jpg',
                    () => _ajouterProduit(ProdGestion({
                          'produit': p['nom'],
                          'ephemere': true,
                          'variantes': [p]
                        })),
                    photoUrl: p['photoUrl'] as String?),
          ];
    final saisonniers = filtre != 'Tout' && filtre != saison
        ? <Widget>[]
        : [
            for (final p in extras)
              if (p.ephemere && p.vars.isNotEmpty && cherche(p.libelle))
                _ligne(
                    p.libelle,
                    saisons[p.vars.single['saison']]?.$1 ?? 'Voir le produit',
                    p.image,
                    () => _ajouterProduit(p),
                    photoUrl: p.vars.single['photoUrl'] as String?,
                    accent: saisons[p.vars.single['saison']]?.$2),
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
          creationAtelier,
          saison,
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
        (communication, supports),
        (creationAtelier, creations),
        (saison, saisonniers)
      ])
        if (lignes.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.only(top: 18, bottom: 4),
            child: Semantics(header: true, child: Text(nom, style: titre(18))),
          ),
          ...lignes,
        ],
      if (impressions.isEmpty &&
          supports.isEmpty &&
          creations.isEmpty &&
          saisonniers.isEmpty)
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
