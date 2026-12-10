import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/material.dart';
import 'theme.dart';
import 'etat.dart';
import 'api.dart';
import 'commun.dart';
import 'paiement.dart';
import 'horaires.dart';
import 'delais_commande.dart';

class Livraison extends StatelessWidget {
  const Livraison({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const Haut(
            titreTxt: 'Retrait ou livraison', retour: true, panier: false),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          const Etape(1, 'Retrait ou livraison'),
          espace(14),
          for (final (mode, nom, description, icone) in const [
            (
              'atelier',
              'Retrait à l’atelier',
              'Choisir un jour et un créneau',
              Icons.storefront_outlined
            ),
            (
              'livraison',
              'Livraison locale',
              'Vérifier votre adresse',
              Icons.local_shipping_outlined
            ),
            (
              'mondial',
              'Mondial Relay',
              'Choisir un point relais, un Locker ou le domicile selon disponibilité',
              Icons.inventory_2_outlined
            ),
          ])
            Card(
                child: ListTile(
              leading: Icon(icone),
              title: Text(nom, style: titre(16)),
              subtitle: Text(description),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => _LivraisonMode(mode))),
            )),
        ]),
      );
}

class _LivraisonMode extends StatefulWidget {
  final String mode;
  const _LivraisonMode(this.mode);

  @override
  State<_LivraisonMode> createState() => _LivraisonState();
}

class _LivraisonState extends State<_LivraisonMode> {
  final mobile = TextEditingController();
  final adresse = TextEditingController();
  List<Map<String, dynamic>> dates =
      []; // créneaux de retrait donnés par le serveur
  bool creneauxOk = false;
  Map<String, dynamic>?
      opt; // options de livraison renvoyées par le serveur pour l'adresse
  bool calcul = false;
  int seq = 0;
  Map<String, dynamic> _delais = {};

  Timer? _recherche;
  List<String> _suggestions = [];
  String? _favori, _typeFavori;
  bool _confirmationOuverte = false;
  String get _cleFavori =>
      'relais_prefere:${etat.emailCommande.trim().toLowerCase()}';

  @override
  void initState() {
    super.initState();
    final livraison =
        (etat.profil?['adresseLivraison'] ?? '').toString().trim();
    final compte = livraison.isNotEmpty
        ? livraison
        : (etat.profil?['adresse'] ?? '').toString();
    adresse.text = etat.adresse.isNotEmpty ? etat.adresse : compte;
    mobile.text = etat.mobile.isNotEmpty ? etat.mobile : etat.telCommande;
    if (widget.mode == 'atelier') {
      etat.creneau = -1;
      _chargerRetrait();
    } else {
      _lireDelais();
      WidgetsBinding.instance
          .addPostFrameCallback((_) => _initialiserAdresse());
    }
  }

  Future<void> _initialiserAdresse() async {
    if (widget.mode == 'mondial') {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;
      final valeur = prefs.getStringList(_cleFavori);
      final enCompte = etat.profil?['relaisPrefere'];
      if (enCompte is Map &&
          enCompte['id'] is String &&
          enCompte['type'] is String) {
        _favori = enCompte['id'] as String;
        _typeFavori = enCompte['type'] as String;
      } else if (valeur != null && valeur.length == 2) {
        _typeFavori = valeur[0];
        _favori = valeur[1];
      }
    }
    if (mounted && adresse.text.trim().length >= 8) await _calculer();
  }

  @override
  void dispose() {
    _recherche?.cancel();
    adresse.dispose();
    mobile.dispose();
    super.dispose();
  }

  void _adresseChangee(String texte) {
    final q = texte.trim();
    final n = ++seq;
    _recherche?.cancel();
    setState(() {
      opt = null;
      calcul = false;
      _suggestions = [];
    });
    if (q.length < 5) return;
    _recherche = Timer(const Duration(milliseconds: 350), () async {
      try {
        final uri = Uri.https(
            'data.geopf.fr', '/geocodage/search', {'q': q, 'limit': '5'});
        final r = await http.get(uri).timeout(const Duration(seconds: 5));
        if (!mounted || n != seq || r.statusCode != 200) return;
        final donnees = jsonDecode(r.body);
        final suggestions = <String>[
          for (final f in donnees['features'] as List? ?? [])
            if (f is Map &&
                f['properties'] is Map &&
                f['properties']['label'] is String)
              f['properties']['label'] as String,
        ];
        setState(() => _suggestions = suggestions.toSet().toList());
      } catch (_) {
        // La saisie manuelle reste disponible.
      }
    });
  }

  Future<void> _chargerRetrait() async {
    await _lireDelais();
    if (mounted) await _lireCreneaux();
  }

  Future<void> _lireDelais() async {
    final delais = await chargerDelaisCommande(etat.lignes);
    if (mounted) setState(() => _delais = delais);
  }

  String _estimation(String mode, String defaut) =>
      texteEstimation(_delais, mode) ?? defaut;

  String get _retraitEstime =>
      _estimation('retrait', 'Date de disponibilité à confirmer par l’atelier');
  String get _atelierEstime =>
      _estimation('atelier', 'Date de livraison à confirmer');
  String get _mondialEstime =>
      _estimation('relais', 'Date de livraison à confirmer');

  Future<void> _lireCreneaux() async {
    final r = await Api.get('/api/creneaux');
    if (!mounted) return;
    setState(() {
      final retrait = _delais['retrait'];
      final pret = retrait is Map
          ? DateTime.tryParse(
              "${retrait['debut']}T${retrait['heure'] ?? '00:00'}:00")
          : null;
      dates = [];
      if (r.ok) {
        for (final raw in (r.m['dates'] as List? ?? [])) {
          final d = Map<String, dynamic>.from(raw as Map);
          final cr = (d['creneaux'] as List? ?? []).where((c) {
            final instant = DateTime.tryParse('${d['date']}T$c:00');
            return instant != null && (pret == null || !instant.isBefore(pret));
          }).toList();
          if (cr.isNotEmpty) dates.add({...d, 'creneaux': cr});
          if (dates.length == 4) break;
        }
      }
      creneauxOk = true;
      if (etat.jour >= dates.length) etat.jour = 0;
      _horaires();
    });
  }

  static const _sem = ['Lun', 'Mar', 'Mer', 'Jeu', 'Ven', 'Sam', 'Dim'];
  static const _mois = [
    'janv.',
    'févr.',
    'mars',
    'avr.',
    'mai',
    'juin',
    'juil.',
    'août',
    'sept.',
    'oct.',
    'nov.',
    'déc.'
  ];
  DateTime _d(Map<String, dynamic> j) =>
      DateTime.parse('${j['date']}T12:00:00');

  List<(String, String)> get heures {
    if (dates.isEmpty) return [];
    return [
      for (final heure
          in (dates[etat.jour]['creneaux'] as List? ?? []).whereType<String>())
        (heure.replaceFirst(':', ' h '), heure),
    ];
  }

  void _horaires() {
    final h = heures;
    if (h.isEmpty) {
      etat.dateRetrait = null;
      etat.heureRetrait = null;
      return;
    }
    if (etat.creneau < 0 || etat.creneau >= h.length) {
      etat.dateRetrait = null;
      etat.heureRetrait = null;
      return;
    }
    etat.dateRetrait = dates[etat.jour]['date'].toString();
    etat.heureRetrait = h[etat.creneau].$2;
  }

  Widget _creneaux() {
    if (!creneauxOk)
      return Padding(
          padding: const EdgeInsets.all(12),
          child: Text('Chargement des créneaux…', style: texte(13, c: kG)));
    if (dates.isEmpty)
      return Padding(
          padding: const EdgeInsets.all(12),
          child: Text(
              'Aucun créneau compatible avec la production pour le moment. Contactez l’atelier.',
              style: texte(13, c: kG)));
    final cr = heures;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('CHOISIR MON CRÉNEAU', style: texte(13, c: kG, w: FontWeight.w700)),
      espace(8),
      Row(children: [
        for (var i = 0; i < dates.length; i++) ...[
          if (i > 0) const SizedBox(width: 6),
          Expanded(
            child: GestureDetector(
              onTap: () => setState(() {
                etat.jour = i;
                etat.creneau = -1;
                _horaires();
              }),
              child: Container(
                height: 54,
                decoration: BoxDecoration(
                    color: i == etat.jour ? kN : null,
                    border: i == etat.jour
                        ? null
                        : Border.all(color: kT, width: 1.5),
                    borderRadius: BorderRadius.circular(12)),
                child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(_sem[_d(dates[i]).weekday - 1],
                          style: texte(12,
                              c: i == etat.jour ? kV : kG, w: FontWeight.w500)),
                      Text(
                          '${_d(dates[i]).day} ${_mois[_d(dates[i]).month - 1]}',
                          style: titre(13.5, c: i == etat.jour ? kV : kN)),
                    ]),
              ),
            ),
          ),
        ]
      ]),
      espace(8),
      GridView.count(
        crossAxisCount: 3,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        childAspectRatio: 3.1,
        children: [
          for (var i = 0; i < cr.length; i++)
            GestureDetector(
              onTap: () => setState(() {
                etat.creneau = i;
                _horaires();
              }),
              child: Container(
                alignment: Alignment.center,
                decoration: BoxDecoration(
                    color: i == etat.creneau ? kV : null,
                    border: Border.all(
                        color: i == etat.creneau ? kN : kT,
                        width: i == etat.creneau ? 2 : 1.5),
                    borderRadius: BorderRadius.circular(12)),
                child: Text(cr[i].$1, style: texte(13.5, w: FontWeight.w700)),
              ),
            ),
        ],
      ),
    ]);
  }

  // ---------- livraison : options réelles du serveur selon l'adresse ----------
  Future<void> _calculer() async {
    final a = adresse.text.trim();
    _recherche?.cancel();
    if (calcul || _confirmationOuverte) return;
    if (a.length < 8 || etat.lignes.isEmpty) {
      setState(() => opt = null);
      return;
    }
    final n = ++seq;
    setState(() {
      calcul = true;
      _suggestions = [];
      opt = null;
    });
    final r = await Api.post('/api/livraison/options', {
      'orderId': etat.lignes.first.id,
      'adresse': a,
      'liens': [for (final l in etat.lignes.skip(1)) l.id],
      'serviceChoisi': widget.mode == 'mondial' ? 'mondial' : 'local',
    });
    if (!mounted || n != seq) return;
    setState(() {
      calcul = false;
      opt = r.ok ? Map<String, dynamic>.from(r.m) : {'erreur': r.erreur};
      if (widget.mode == 'mondial') {
        if (modeDomicile == null && etat.mondialMode == 'Domicile')
          etat.mondialMode = 'Point relais';
        if (_typeFavori != null &&
            _tousLesPoints.any((p) => p['id'].toString() == _favori)) {
          final point =
              _tousLesPoints.firstWhere((p) => p['id'].toString() == _favori);
          etat.mondialMode = _estLocker(point) ? 'Locker' : 'Point relais';
          etat.relaisId = _favori!;
        }
        _appliquerOptions();
      }
    });
    if (widget.mode == 'livraison' &&
        (gratuit || relais || opt?['mode'] == 'hors_zone'))
      await _confirmerZone(a);
  }

  Future<void> _confirmerZone(String a) async {
    _confirmationOuverte = true;
    final disponible = gratuit;
    final choix = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(disponible ? 'Livraison disponible' : 'Adresse hors zone'),
        content: Text(disponible
            ? '$a\n$_atelierEstime'
            : 'Choisissez Mondial Relay pour cette adresse.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Modifier l’adresse')),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(
                disponible ? 'Confirmer l’adresse' : 'Choisir Mondial Relay'),
          ),
        ],
      ),
    );
    _confirmationOuverte = false;
    if (!mounted || choix != true) return;
    if (disponible) {
      _continuer();
    } else {
      etat.adresse = a;
      Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => const _LivraisonMode('mondial')));
    }
  }

  List<Map<String, dynamic>> get modes => [
        for (final m in (opt?['modes'] as List? ?? []))
          Map<String, dynamic>.from(m as Map)
      ];
  bool get gratuit => opt?['mode'] == 'gratuit';
  bool get relais => opt?['mode'] == 'relais';
  Map<String, dynamic>? get modeRelais => modes
      .cast<Map<String, dynamic>?>()
      .firstWhere((m) => m!['domicile'] != true, orElse: () => null);
  Map<String, dynamic>? get modeDomicile => modes
      .cast<Map<String, dynamic>?>()
      .firstWhere((m) => m!['domicile'] == true, orElse: () => null);

  bool _estLocker(Map<String, dynamic> point) =>
      point['locker'] == true ||
      RegExp(r'^(locker|consigne)\b', caseSensitive: false)
          .hasMatch((point['nom'] ?? '').toString().trimLeft());

  List<Map<String, dynamic>> get _tousLesPoints {
    final src = modeRelais != null ? modeRelais!['points'] : opt?['points'];
    final poids = opt?['poidsKg'];
    final limiteLocker = poids is num && poids > 25;
    return [
      for (final p in (src as List? ?? []).whereType<Map>())
        Map<String, dynamic>.from(p),
    ].where((p) => !limiteLocker || !_estLocker(p)).toList();
  }

  List<Map<String, dynamic>> get points {
    final casier = etat.mondialMode == 'Locker';
    return _tousLesPoints.where((p) => _estLocker(p) == casier).toList();
  }

  void _appliquerOptions() {
    if (gratuit) {
      etat.fraisLiv = 0;
      etat.relaisId = '';
      etat.modeLivId = '';
      return;
    }
    if (!relais) return;
    final dom = etat.mondialMode == 'Domicile' && modeDomicile != null;
    final m = dom ? modeDomicile : modeRelais;
    etat.modeLivId = (m?['id'] ?? '').toString();
    final offert = m != null ? m['offert'] == true : opt?['offert'] == true;
    etat.fraisLiv =
        offert ? 0 : centimes(m != null ? m['frais'] : opt?['frais']);
    if (dom) {
      etat.relaisId = '';
    } else if (!points.any((p) => p['id'].toString() == etat.relaisId)) {
      etat.relaisId = points.isNotEmpty ? points.first['id'].toString() : '';
    }
  }

  Widget _adresse() =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        espace(12),
        TextField(
          controller: adresse,
          keyboardType: TextInputType.streetAddress,
          textInputAction: TextInputAction.search,
          autofillHints: const [AutofillHints.fullStreetAddress],
          onChanged: _adresseChangee,
          onSubmitted: (_) => _calculer(),
          decoration: const InputDecoration(
            labelText: 'Adresse de livraison',
            hintText: 'Numéro, rue, code postal, ville',
            prefixIcon: Icon(Icons.location_on_outlined),
            border: OutlineInputBorder(),
          ),
        ),
        for (final suggestion in _suggestions)
          ListTile(
            leading: const Icon(Icons.place_outlined),
            title: Text(suggestion),
            onTap: () {
              adresse.text = suggestion;
              FocusManager.instance.primaryFocus?.unfocus();
              _calculer();
            },
          ),
        if (!calcul)
          TextButton.icon(
            onPressed: () {
              FocusManager.instance.primaryFocus?.unfocus();
              _calculer();
            },
            icon: const Icon(Icons.search),
            label: Text(widget.mode == 'mondial'
                ? 'Rechercher des relais'
                : 'Vérifier l’adresse'),
          ),
        espace(8),
        if (calcul) Text('Calcul de la livraison…', style: texte(13, c: kG)),
        if (!calcul && opt != null && opt!['erreur'] != null)
          Text(
              (opt!['erreur'] ??
                      'Livraison impossible pour cette adresse : vérifiez-la.')
                  .toString(),
              style: texte(13, c: const Color(0xFFB3261E), w: FontWeight.w700)),
        if (!calcul && gratuit && widget.mode == 'mondial')
          const Note(Text(
              'Cette adresse est éligible à la livraison locale. Les relais ne sont pas proposés pour cette adresse par le serveur actuel.')),
        if (!calcul && gratuit && widget.mode == 'livraison')
          Note(Text.rich(TextSpan(children: [
            const TextSpan(
                text: 'Livraison gratuite',
                style: TextStyle(fontWeight: FontWeight.w700)),
            TextSpan(text: ' à cette adresse (moins de 15 km de l’atelier).'),
          ]))),
      ]);

  Widget _mondial() {
    final segs = [
      'Point relais',
      'Locker',
      if (modeDomicile != null) 'Domicile'
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _adresse(),
      if (relais) ...[
        espace(12),
        Seg(
            'Mode de livraison',
            segs,
            segs.indexOf(etat.mondialMode),
            (i) => setState(() {
                  etat.mondialMode = segs[i];
                  _appliquerOptions();
                })),
        if (etat.mondialMode != 'Domicile') ...[
          espace(12),
          if (points.isEmpty)
            Text(
                etat.mondialMode == 'Locker'
                    ? 'Aucun Locker disponible pour cette adresse et ce colis.'
                    : 'Aucun Point Relais disponible pour cette adresse et ce colis.',
                style: texte(13, c: kG)),
          for (final p in points)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: GestureDetector(
                onTap: () => setState(() => etat.relaisId = p['id'].toString()),
                child: Container(
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                  decoration: BoxDecoration(
                      color: etat.relaisId == p['id'].toString() ? kD : null,
                      border: Border.all(
                          color: etat.relaisId == p['id'].toString() ? kN : kT,
                          width: etat.relaisId == p['id'].toString() ? 2 : 1.5),
                      borderRadius: BorderRadius.circular(16)),
                  child: Row(children: [
                    Pastille(etat.relaisId == p['id'].toString()),
                    const SizedBox(width: 12),
                    Expanded(
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                          Text((p['nom'] ?? '').toString(), style: titre(15)),
                          if (p['id'].toString() == _favori)
                            Text('Mon relais préféré',
                                style: texte(12, w: FontWeight.w700)),
                          Text(
                              '${p['adresse'] ?? ''} ${p['cp'] ?? ''} ${p['ville'] ?? ''}'
                                  .trim(),
                              style: texte(13, c: kG)),
                        ])),
                    if (p['distanceM'] is num)
                      Text(
                          (p['distanceM'] as num) >= 1000
                              ? '${((p['distanceM'] as num) / 1000).toStringAsFixed(1).replaceAll('.', ',')} km'
                              : '${p['distanceM']} m',
                          style: texte(13, w: FontWeight.w700)),
                  ]),
                ),
              ),
            ),
        ],
        if (etat.mondialMode != 'Domicile' && etat.relaisId.isNotEmpty)
          OutlinedButton.icon(
            onPressed: etat.relaisId == _favori ? null : _enregistrerFavori,
            icon:
                Icon(etat.relaisId == _favori ? Icons.star : Icons.star_border),
            label: Text(etat.relaisId == _favori
                ? 'Relais préféré enregistré'
                : 'Définir comme relais préféré'),
          ),
        espace(4),
        Note(Text.rich(TextSpan(children: [
          if (etat.fraisLiv == 0)
            const TextSpan(
                text: 'Livraison offerte',
                style: TextStyle(fontWeight: FontWeight.w700)),
          if (etat.fraisLiv > 0)
            TextSpan(
                text: 'Frais de livraison ${euros(etat.fraisLiv)}',
                style: const TextStyle(fontWeight: FontWeight.w700)),
          TextSpan(
              text:
                  ' · délai : ${(etat.mondialMode == 'Domicile' ? modeDomicile : modeRelais)?['delai'] ?? '3 à 5 jours ouvrés'} après l’expédition.'),
        ]))),
      ],
      espace(12),
      Champ('Mon mobile (pour être prévenu de l’arrivée du colis)', mobile,
          requis: true, type: TextInputType.phone),
    ]);
  }

  Future<void> _enregistrerFavori() async {
    final id = etat.relaisId, type = etat.mondialMode;
    if (!points.any((p) => p['id'].toString() == id)) return;
    final profil = etat.profil;
    if (profil != null) {
      final r = await Api.post(
          '/api/compte/relais-prefere', {'id': id, 'type': type});
      if (!mounted) return;
      if (!r.ok) {
        _msg(r.erreur);
        return;
      }
      profil['relaisPrefere'] = r.m['relaisPrefere'];
    } else {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_cleFavori, [type, id]);
    }
    if (mounted)
      setState(() {
        _favori = id;
        _typeFavori = type;
      });
  }

  void _msg(String t) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

  void _continuer() {
    final mode = widget.mode;
    String lib;
    if (mode == 'atelier') {
      if (etat.dateRetrait == null || etat.heureRetrait == null)
        return _msg('Choisissez votre créneau de retrait.');
      etat.fraisLiv = 0;
      etat.relaisId = '';
      etat.modeLivId = '';
      final j = dates[etat.jour];
      lib =
          '${_sem[_d(j).weekday - 1]}. ${_d(j).day} ${_mois[_d(j).month - 1]} · ${heures[etat.creneau].$1}';
    } else {
      if (adresse.text.trim().length < 8)
        return _msg('Indiquez votre adresse de livraison complète.');
      if (calcul || opt == null || opt!['mode'] == null)
        return _msg((opt?['erreur'] ??
                'Attendez le calcul de la livraison, ou vérifiez l’adresse.')
            .toString());
      if (mode == 'livraison' && !gratuit)
        return _msg(
            'Votre adresse est hors de la zone de livraison de l’atelier : choisissez Mondial Relay ou le retrait à l’atelier.');
      if (mode == 'mondial' &&
          relais &&
          etat.mondialMode != 'Domicile' &&
          !points.any((p) => p['id'].toString() == etat.relaisId)) {
        return _msg(etat.mondialMode == 'Locker'
            ? 'Choisissez un Locker disponible.'
            : 'Choisissez un Point Relais disponible.');
      }
      if (mode == 'mondial' &&
          relais &&
          !RegExp(r'^(\+33|0033|0)[67]\d{8}$')
              .hasMatch(mobile.text.replaceAll(RegExp(r'[\s.()\-]'), '')))
        return _msg('Indiquez votre mobile pour la livraison Mondial Relay.');
      if (mode == 'mondial' && !relais)
        return _msg('Mondial Relay est indisponible pour cette adresse.');
      if (mode == 'livraison') _appliquerOptions();
      etat.adresse = adresse.text.trim();
      etat.cpRelais = '';
      if (mobile.text.trim().isNotEmpty) etat.mobile = mobile.text.trim();
      final point =
          points.where((p) => p['id'].toString() == etat.relaisId).firstOrNull;
      lib = mode == 'livraison'
          ? 'Livraison par l’atelier · ${adresse.text.trim()}'
          : point == null
              ? 'Mondial Relay · ${adresse.text.trim()}'
              : '${point['nom']} · ${point['adresse']} ${point['cp']} ${point['ville']}';
    }
    etat.mode = mode;
    Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => Paiement(
            libelle: lib,
            estimation: switch (mode) {
              'atelier' => null,
              'livraison' => _atelierEstime,
              _ => _mondialEstime,
            })));
  }

  @override
  Widget build(BuildContext context) {
    final (titreMode, estimation, contenu) = switch (widget.mode) {
      'atelier' => (
          'Retrait à l’atelier',
          _retraitEstime,
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Note(Text(
                '3 rue de la Fragonnette, Chauché\n${Horaires.i.texteAtelier}')),
            espace(16),
            _creneaux(),
          ])
        ),
      'livraison' => ('Livraison locale', _atelierEstime, _adresse()),
      _ => ('Mondial Relay', _mondialEstime, _mondial()),
    };
    return Scaffold(
      appBar: Haut(titreTxt: titreMode, retour: true, panier: false),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text(estimation, style: texte(13, c: kG)),
        contenu,
      ]),
      bottomNavigationBar: widget.mode == 'livraison'
          ? null
          : BarreBouton(
              BoutonVert(
                  widget.mode == 'atelier'
                      ? 'Confirmer le créneau'
                      : 'Continuer',
                  _continuer),
            ),
    );
  }
}
