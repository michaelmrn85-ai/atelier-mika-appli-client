import 'package:flutter/material.dart';
import 'theme.dart';
import 'etat.dart';
import 'api.dart';
import 'commun.dart';
import 'paiement.dart';
import 'horaires.dart';

/// Étape 1 : retrait à l'atelier (créneaux réels du serveur), livraison par l'atelier ou Mondial Relay (adresse obligatoire)
class Livraison extends StatefulWidget {
  const Livraison({super.key});
  @override
  State<Livraison> createState() => _LivraisonState();
}

class _LivraisonState extends State<Livraison> {
  final mobile = TextEditingController();
  final adresse = TextEditingController();
  List<Map<String, dynamic>> dates = []; // créneaux de retrait donnés par le serveur
  bool creneauxOk = false;
  Map<String, dynamic>? opt; // options de livraison données par le serveur pour l'adresse
  bool calcul = false;
  int seq = 0;
  final _debutEstimation = DateTime.now();

  @override
  void initState() {
    super.initState();
    adresse.text = etat.adresse.isNotEmpty ? etat.adresse : (etat.profil?['adresseLivraison'] ?? etat.profil?['adresse'] ?? '').toString();
    _lireCreneaux();
    if (etat.mode != 'atelier' && adresse.text.trim().length >= 8) _calculer();
  }

  // Estimation locale : jours ouvrés en France métropolitaine.
  DateTime _jour(DateTime d) => DateTime(d.year, d.month, d.day);
  DateTime _paques(int y) {
    final a = y % 19, b = y ~/ 100, c = y % 100;
    final d = b ~/ 4, e = b % 4, f = (b + 8) ~/ 25;
    final g = (b - f + 1) ~/ 3;
    final h = (19 * a + b - d - g + 15) % 30;
    final l = (32 + 2 * e + 2 * (c ~/ 4) - h - c % 4) % 7;
    final m = (a + 11 * h + 22 * l) ~/ 451;
    final n = h + l - 7 * m + 114;
    return DateTime(y, n ~/ 31, n % 31 + 1);
  }
  bool _ouvre(DateTime d) {
    if (d.weekday >= DateTime.saturday) return false;
    final fixes = [101, 501, 508, 714, 815, 1101, 1111, 1225];
    if (fixes.contains(d.month * 100 + d.day)) return false;
    final p = _paques(d.year);
    return ![1, 39, 50].any((n) => _jour(d) == DateTime(p.year, p.month, p.day + n));
  }
  DateTime _ajouterJours(DateTime d, int n) {
    while (n > 0) {
      d = DateTime(d.year, d.month, d.day + 1, d.hour, d.minute);
      if (_ouvre(d)) n--;
    }
    return d;
  }
  DateTime? get _pret {
    final maintenant = _debutEstimation;
    var max = maintenant;
    for (final l in etat.lignes) {
      final t = l.delaiProduction.toLowerCase();
      final n = int.tryParse(RegExp(r'(\d+)\s*jours?').firstMatch(t)?.group(1) ?? '');
      if (n == null && !t.contains('24 h')) return null;
      final d = n == null ? maintenant.add(const Duration(hours: 24)) : _ajouterJours(maintenant, n);
      if (d.isAfter(max)) max = d;
    }
    return max;
  }
  String _dateTexte(DateTime d) => '${_sem[d.weekday - 1]} ${d.day} ${_mois[d.month - 1]}';
  String get _retraitEstime => _pret == null ? 'Date de disponibilité à confirmer par l’atelier' : 'Disponible à partir du ${_dateTexte(_pret!)} (estimation)';
  String get _atelierEstime => _pret == null ? 'Date de livraison à confirmer' : 'Livraison estimée au plus tard le ${_dateTexte(_pret!.add(const Duration(hours: 24)))}';
  String get _mondialEstime {
    final p = _pret;
    if (p == null) return 'Date de livraison à confirmer';
    final t = ((etat.mondialMode == 'Domicile' ? modeDomicile : modeRelais)?['delai'] ?? '').toString();
    final ns = RegExp(r'\d+').allMatches(t).map((m) => int.parse(m.group(0)!)).toList();
    if (!t.contains('jour') || ns.isEmpty || ns.length > 2 || ns.any((n) => n > 60)) return 'Expédition estimée à partir du ${_dateTexte(p)} ; transport en supplément';
    return 'Livraison estimée : ${_dateTexte(_ajouterJours(p, ns.first))} – ${_dateTexte(_ajouterJours(p, ns.last))}';
  }

  Future<void> _lireCreneaux() async {
    final r = await Api.get('/api/creneaux');
    if (!mounted) return;
    setState(() {
      final pret = _pret;
      dates = [];
      if (pret != null) {
        for (final raw in (r.m['dates'] as List? ?? [])) {
          final d = Map<String, dynamic>.from(raw as Map);
          final cr = (d['creneaux'] as List? ?? []).where((c) {
            final instant = DateTime.tryParse('${d['date']}T$c:00');
            return instant != null && !instant.isBefore(pret);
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
  static const _mois = ['janv.', 'févr.', 'mars', 'avr.', 'mai', 'juin', 'juil.', 'août', 'sept.', 'oct.', 'nov.', 'déc.'];
  DateTime _d(Map<String, dynamic> j) => DateTime.parse('${j['date']}T12:00:00');

  /// Les créneaux du serveur (tous les quarts d'heure) regroupés par heure : « 9 h – 10 h »
  List<(String, String)> get heures {
    if (dates.isEmpty) return [];
    final cr = [for (final c in (dates[etat.jour]['creneaux'] as List? ?? [])) c.toString()];
    final r = <(String, String)>[];
    final vus = <int>{};
    for (final c in cr) {
      final h = int.tryParse(c.split(':').first) ?? 0;
      if (vus.add(h)) r.add(('$h h – ${h + 1} h', c));
    }
    return r;
  }

  void _horaires() {
    final h = heures;
    if (h.isEmpty) {
      etat.dateRetrait = null;
      etat.heureRetrait = null;
      return;
    }
    if (etat.creneau >= h.length) etat.creneau = 0;
    etat.dateRetrait = dates[etat.jour]['date'].toString();
    etat.heureRetrait = h[etat.creneau].$2;
  }

  Widget _creneaux() {
    if (!creneauxOk) return Padding(padding: const EdgeInsets.all(12), child: Text('Chargement des créneaux…', style: texte(13, c: kG)));
    if (dates.isEmpty) return Padding(padding: const EdgeInsets.all(12), child: Text('Aucun créneau compatible avec la production pour le moment. Contactez l’atelier.', style: texte(13, c: kG)));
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
                etat.creneau = 0;
                _horaires();
              }),
              child: Container(
                height: 54,
                decoration: BoxDecoration(
                    color: i == etat.jour ? kN : null,
                    border: i == etat.jour ? null : Border.all(color: kT, width: 1.5),
                    borderRadius: BorderRadius.circular(12)),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Text(_sem[_d(dates[i]).weekday - 1], style: texte(12, c: i == etat.jour ? kV : kG, w: FontWeight.w500)),
                  Text('${_d(dates[i]).day} ${_mois[_d(dates[i]).month - 1]}', style: titre(13.5, c: i == etat.jour ? kV : kN)),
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
                    border: Border.all(color: i == etat.creneau ? kN : kT, width: i == etat.creneau ? 2 : 1.5),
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
    etat.adresse = a;
    if (a.length < 8 || etat.lignes.isEmpty) {
      setState(() => opt = null);
      return;
    }
    final n = ++seq;
    setState(() => calcul = true);
    final r = await Api.post('/api/livraison/options', {
      'orderId': etat.lignes.first.id,
      'adresse': a,
      'liens': [for (final l in etat.lignes.skip(1)) l.id],
      'cp': etat.cpRelais,
    });
    if (!mounted || n != seq) return;
    setState(() {
      calcul = false;
      opt = r.ok ? Map<String, dynamic>.from(r.m) : {'erreur': r.erreur};
      _appliquerOptions();
    });
  }

  List<Map<String, dynamic>> get modes => [for (final m in (opt?['modes'] as List? ?? [])) Map<String, dynamic>.from(m as Map)];
  bool get gratuit => opt?['mode'] == 'gratuit';
  bool get relais => opt?['mode'] == 'relais';
  Map<String, dynamic>? get modeRelais => modes.cast<Map<String, dynamic>?>().firstWhere((m) => m!['domicile'] != true, orElse: () => null);
  Map<String, dynamic>? get modeDomicile => modes.cast<Map<String, dynamic>?>().firstWhere((m) => m!['domicile'] == true, orElse: () => null);

  List<Map<String, dynamic>> get points {
    final src = modeRelais != null ? modeRelais!['points'] : opt?['points'];
    var l = [for (final p in (src as List? ?? [])) Map<String, dynamic>.from(p as Map)];
    if (etat.mondialMode == 'Locker') l = l.where((p) => p['locker'] == true).toList();
    if (etat.mondialMode == 'Point relais') l = l.where((p) => p['locker'] != true).toList();
    return l;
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
    etat.fraisLiv = offert ? 0 : centimes(m != null ? m['frais'] : opt?['frais']);
    if (dom) {
      etat.relaisId = '';
    } else if (!points.any((p) => p['id'].toString() == etat.relaisId)) {
      etat.relaisId = points.isNotEmpty ? points.first['id'].toString() : '';
    }
  }

  Widget _adresse() => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        espace(12),
        Champ('Adresse de livraison (numéro, rue, code postal, ville)', adresse, requis: true, type: TextInputType.streetAddress, onFin: _calculer),
        espace(8),
        if (calcul) Text('Calcul de la livraison…', style: texte(13, c: kG)),
        if (!calcul && opt != null && opt!['mode'] == null) Text((opt!['erreur'] ?? 'Livraison impossible pour cette adresse : vérifiez-la.').toString(), style: texte(13, c: const Color(0xFFB3261E), w: FontWeight.w700)),
        if (!calcul && gratuit)
          Note(Text.rich(TextSpan(children: [
            const TextSpan(text: 'Livraison gratuite', style: TextStyle(fontWeight: FontWeight.w700)),
            TextSpan(text: ' à cette adresse (moins de 15 km de l’atelier).'),
          ]))),
      ]);

  Widget _mondial() {
    final segs = ['Point relais', 'Locker', if (modeDomicile != null) 'Domicile'];
    if (!segs.contains(etat.mondialMode)) etat.mondialMode = 'Point relais';
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _adresse(),
      if (relais) ...[
        espace(12),
        Seg('Mode de livraison', segs, segs.indexOf(etat.mondialMode), (i) => setState(() {
              etat.mondialMode = segs[i];
              _appliquerOptions();
            })),
        if (etat.mondialMode != 'Domicile') ...[
          espace(12),
          if (points.isEmpty) Text('Aucun point trouvé : essayez un autre code postal.', style: texte(13, c: kG)),
          for (final p in points)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: GestureDetector(
                onTap: () => setState(() => etat.relaisId = p['id'].toString()),
                child: Container(
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                  decoration: BoxDecoration(
                      color: etat.relaisId == p['id'].toString() ? kD : null,
                      border: Border.all(color: etat.relaisId == p['id'].toString() ? kN : kT, width: etat.relaisId == p['id'].toString() ? 2 : 1.5),
                      borderRadius: BorderRadius.circular(16)),
                  child: Row(children: [
                    Pastille(etat.relaisId == p['id'].toString()),
                    const SizedBox(width: 12),
                    Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text((p['nom'] ?? '').toString(), style: titre(15)),
                      Text('${p['adresse'] ?? ''} ${p['cp'] ?? ''} ${p['ville'] ?? ''}'.trim(), style: texte(13, c: kG)),
                    ])),
                    if (p['distanceM'] is num) Text((p['distanceM'] as num) >= 1000 ? '${((p['distanceM'] as num) / 1000).toStringAsFixed(1).replaceAll('.', ',')} km' : '${p['distanceM']} m', style: texte(13, w: FontWeight.w700)),
                  ]),
                ),
              ),
            ),
        ],
        espace(4),
        Note(Text.rich(TextSpan(children: [
          if (etat.fraisLiv == 0) const TextSpan(text: 'Livraison offerte', style: TextStyle(fontWeight: FontWeight.w700)),
          if (etat.fraisLiv > 0) TextSpan(text: 'Frais de livraison ${euros(etat.fraisLiv)}', style: const TextStyle(fontWeight: FontWeight.w700)),
          TextSpan(text: ' · délai : ${(etat.mondialMode == 'Domicile' ? modeDomicile : modeRelais)?['delai'] ?? '3 à 5 jours ouvrés'} après l’expédition.'),
        ]))),
      ],
      espace(12),
      Champ('Mon mobile (pour être prévenu de l’arrivée du colis)', mobile, requis: true, type: TextInputType.phone),
    ]);
  }

  void _msg(String t) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

  void _continuer() {
    String lib;
    if (etat.mode == 'atelier') {
      if (etat.dateRetrait == null || etat.heureRetrait == null) return _msg('Choisissez votre créneau de retrait.');
      final j = dates[etat.jour];
      lib = '${_sem[_d(j).weekday - 1]}. ${_d(j).day} ${_mois[_d(j).month - 1]} · ${heures[etat.creneau].$1}';
    } else {
      if (adresse.text.trim().length < 8) return _msg('Indiquez votre adresse de livraison complète.');
      if (calcul || opt == null || opt!['mode'] == null) return _msg((opt?['erreur'] ?? 'Attendez le calcul de la livraison, ou vérifiez l’adresse.').toString());
      if (etat.mode == 'livraison' && !gratuit) return _msg('Votre adresse est hors de la zone de livraison de l’atelier : choisissez Mondial Relay ou le retrait à l’atelier.');
      if (etat.mode == 'mondial' && relais && etat.mondialMode != 'Domicile' && etat.relaisId.isEmpty) return _msg('Choisissez votre point relais.');
      if (etat.mode == 'mondial' && relais && mobile.text.replaceAll(RegExp(r'\D'), '').length < 10) return _msg('Indiquez votre mobile pour la livraison Mondial Relay.');
      if (mobile.text.trim().isNotEmpty) etat.mobile = mobile.text.trim();
      lib = etat.mode == 'livraison' ? 'Livraison par l’atelier · ${adresse.text.trim()}' : 'Mondial Relay · ${etat.mondialMode} · ${adresse.text.trim()}';
    }
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => Paiement(libelle: lib)));
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: etat,
        builder: (_, __) => Scaffold(
          appBar: const Haut(titreTxt: 'Retrait ou livraison', retour: true, panier: false),
          body: ListView(padding: const EdgeInsets.all(16), children: [
            const Etape(1, 'Retrait ou livraison'),
            espace(14),
            Option(etat.mode == 'atelier', Icons.place_outlined, 'Retrait à l’atelier',
                '3 rue de la Fragonnette, Chauché\n${Horaires.i.texteAtelier}\n$_retraitEstime', () => setState(() => etat.mode = 'atelier'),
                droite: 'Gratuit', plus: _creneaux()),
            espace(12),
            Option(etat.mode == 'livraison', Icons.local_shipping_outlined, 'Livraison par l’atelier',
                'Gratuite à moins de 15 km de Chauché · sous 24 h après la préparation\n$_atelierEstime', () {
              setState(() => etat.mode = 'livraison');
              if (adresse.text.trim().length >= 8) _calculer();
            }, plus: etat.mode == 'livraison' ? _adresse() : null),
            espace(12),
            Option(etat.mode == 'mondial', Icons.local_shipping_outlined, 'Mondial Relay',
                'Point relais, Locker ou domicile · offerte dès 30 € en point relais ou Locker\n$_mondialEstime', () {
              setState(() => etat.mode = 'mondial');
              if (adresse.text.trim().length >= 8) _calculer();
            }, plus: _mondial()),
          ]),
          bottomNavigationBar: BarreBouton(BoutonVert('Continuer', _continuer)),
        ),
      );
}
