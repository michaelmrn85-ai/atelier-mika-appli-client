import 'package:flutter/material.dart';
import 'api.dart';
import 'etat.dart';
import 'theme.dart';
import 'commun.dart';

/// Ma réception (maquette AB2 validée le 21/12/2026) : pour une commande déjà en production, le client choisit
/// le retrait, la livraison par l'atelier (zone gratuite) ou le point relais Mondial Relay, sans frais en plus.
/// Ouverte par la notification « Comment recevoir votre commande ? » (lien /ma-reception.html?t=…).
class MaReception extends StatefulWidget {
  final String jeton;
  const MaReception(this.jeton, {super.key});
  @override
  State<MaReception> createState() => _MaReceptionState();
}

class _MaReceptionState extends State<MaReception> {
  static const _logoMR = 'assets/logo/mondial-relay-icone.png';
  Map? v; // la commande et les choix possibles, donnés par le serveur
  String? erreurChargement, erreur;
  int etape = 1;
  String mode = '', type = 'Point relais';
  Map? zone; // l'adresse est-elle dans la zone de livraison gratuite ?
  List<Map> points = [];
  bool cherche = false, envoi = false, cherchePts = false;
  Map? pt;
  Map? fini;
  final cp = TextEditingController(), adr = TextEditingController(), tel = TextEditingController();

  String get _base => '/api/reception/t/${Uri.encodeComponent(widget.jeton)}';

  @override
  void initState() {
    super.initState();
    _charger();
  }

  @override
  void dispose() {
    cp.dispose();
    adr.dispose();
    tel.dispose();
    super.dispose();
  }

  Future<void> _charger() async {
    final r = await Api.get(_base);
    if (!mounted) return;
    if (!r.ok) return setState(() => erreurChargement = r.erreur);
    setState(() {
      v = r.m;
      adr.text = '${v!['adresse'] ?? ''}';
      cp.text = RegExp(r'\b(\d{5})\b').firstMatch(adr.text)?.group(1) ?? '';
      final c = v!['choix'];
      if (c is Map) {
        fini = {'mode': c['mode'], 'libelle': c['libelle'], 'deja': true};
        mode = '${c['mode']}';
        etape = 3;
      }
    });
    if (adr.text.trim().length >= 8) _verifierZone(silencieux: true);
  }

  Future<void> _verifierZone({bool silencieux = false}) async {
    final a = adr.text.trim();
    if (a.length < 8) return setState(() => erreur = 'Indiquez votre adresse : numéro, rue, code postal et ville.');
    setState(() {
      cherche = true;
      erreur = null;
    });
    final r = await Api.post('$_base/zone', {'adresse': a});
    if (!mounted) return;
    setState(() {
      cherche = false;
      if (r.ok) {
        zone = r.m;
      } else if (!silencieux) {
        erreur = r.erreur;
      }
    });
  }

  Future<void> _chercher() async {
    final c = cp.text.replaceAll(RegExp(r'\D'), '');
    if (c.length != 5) return setState(() => erreur = 'Indiquez un code postal à 5 chiffres.');
    setState(() {
      cherchePts = true;
      erreur = null;
      pt = null;
    });
    final r = await Api.post('$_base/points', {'cp': c, 'locker': type == 'Locker'});
    if (!mounted) return;
    setState(() {
      cherchePts = false;
      points = r.ok ? [for (final p in (r.m['points'] as List? ?? [])) Map.from(p as Map)] : [];
      if (!r.ok) erreur = r.erreur;
    });
  }

  Future<void> _valider() async {
    if (envoi) return;
    final corps = <String, dynamic>{'mode': mode};
    if (mode == 'atelier') {
      if (zone?['gratuit'] != true) return setState(() => erreur = 'Vérifiez d’abord votre adresse.');
      corps['adresse'] = zone?['adresse'] ?? adr.text.trim();
    }
    if (mode == 'relais') {
      if (pt == null) return setState(() => erreur = 'Choisissez un point relais dans la liste.');
      corps.addAll({'pointId': pt!['id'], 'cp': cp.text.replaceAll(RegExp(r'\D'), ''), 'adresse': adr.text.trim(), 'telephone': '${v?['telephone'] ?? ''}'.isNotEmpty ? v!['telephone'] : tel.text.trim()});
    }
    setState(() {
      envoi = true;
      erreur = null;
    });
    final r = await Api.post('$_base/choisir', corps);
    if (!mounted) return;
    setState(() {
      envoi = false;
      if (r.ok) {
        fini = Map.from(r.m);
        etape = 3;
        etat.actualiserSuivi();
      } else {
        erreur = r.erreur;
      }
    });
  }

  String _vers(String? t) {
    final m = RegExp(r'le ((?:lundi|mardi|mercredi|jeudi|vendredi|samedi|dimanche) \d+ \S+)').firstMatch(t ?? '');
    return m == null ? '' : ' · vers le ${m.group(1)}';
  }

  String _eur(dynamic n) => '${(num.tryParse('$n') ?? 0).toStringAsFixed(2).replaceAll('.', ',')} €';

  Widget _commande() {
    final l = [for (final x in (v!['lignes'] as List? ?? [])) Map.from(x as Map)];
    final prod = l.map((x) => '${x['nom']}${(num.tryParse('${x['qte']}') ?? 1) > 1 ? ' × ${x['qte']}' : ''}').join(', ');
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: kD, borderRadius: BorderRadius.circular(16)),
      child: Row(children: [
        Container(width: 44, height: 44, decoration: BoxDecoration(color: kN, borderRadius: BorderRadius.circular(12)), child: const Icon(Icons.print_outlined, color: kV)),
        const SizedBox(width: 12),
        Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Commande ${v!['commande']}', style: titre(16)),
          if (prod.isNotEmpty) Text(prod, style: texte(13, c: kG), maxLines: 2, overflow: TextOverflow.ellipsis),
          Text('En production · déjà payée${v!['total'] != null ? ' · ${_eur(v!['total'])}' : ''}', style: texte(13, c: const Color(0xFF2E6B00), w: FontWeight.w700)),
        ])),
      ]),
    );
  }

  Widget _err() => erreur == null
      ? const SizedBox.shrink()
      : Padding(padding: const EdgeInsets.only(top: 10), child: Text(erreur!, style: texte(13.5, c: const Color(0xFFB3261E), w: FontWeight.w700)));

  Widget _etape1() {
    final R = Map.from(v!['retrait'] as Map? ?? {});
    final note = '${R['note'] ?? ''}';
    final enZone = zone?['gratuit'] == true;
    return ListView(padding: const EdgeInsets.all(16), children: [
      const Etape(1, 'Mode de réception'),
      espace(12),
      _commande(),
      espace(12),
      Text('Choisissez comment la récupérer : aucun frais en plus, même en point relais.', style: texte(14, c: kG)),
      espace(14),
      Option(mode == 'retrait', Icons.place_outlined, '${R['titre'] ?? 'Retrait à l’atelier'}', '${R['court'] ?? ''}\n${note.isEmpty ? '' : note[0].toUpperCase() + note.substring(1)}',
          () => setState(() => mode = 'retrait'), droite: 'Gratuit'),
      if (zone == null || enZone) ...[
        espace(12),
        Option(mode == 'atelier', Icons.local_shipping_outlined, 'Livraison par l’atelier',
            enZone ? 'Vous êtes dans notre zone gratuite${_vers('${zone!['estimation'] ?? ''}')}' : 'Si vous habitez à moins de 15 km de Chauché', () => setState(() => mode = 'atelier'),
            droite: 'Gratuite'),
      ],
      espace(12),
      Option(mode == 'relais', Icons.local_shipping_outlined, 'Mondial Relay', 'Point relais ou Locker · 3 à 4 jours ouvrés', () => setState(() => mode = 'relais'),
          droite: 'Offerte', image: _logoMR),
      _err(),
    ]);
  }

  Widget _etape2Relais() => ListView(padding: const EdgeInsets.all(16), children: [
        const Etape(2, 'Lieu de réception'),
        espace(12),
        Row(children: [
          Image.asset(_logoMR, width: 34, height: 34),
          const SizedBox(width: 10),
          Expanded(child: Text('Mondial Relay vous prévient par SMS quand votre colis est arrivé.', style: texte(13, c: kG))),
        ]),
        espace(12),
        Seg('Mode de livraison', const ['Point relais', 'Locker'], type == 'Locker' ? 1 : 0, (i) {
          setState(() => type = i == 1 ? 'Locker' : 'Point relais');
          if (cp.text.replaceAll(RegExp(r'\D'), '').length == 5) _chercher();
        }),
        espace(12),
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(child: Champ('Code postal', cp, type: TextInputType.number, onFin: _chercher)),
          const SizedBox(width: 8),
          SizedBox(
              height: 50,
              child: TextButton(
                  style: TextButton.styleFrom(backgroundColor: kN, foregroundColor: kV, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)), padding: const EdgeInsets.symmetric(horizontal: 16)),
                  onPressed: cherchePts ? null : _chercher,
                  child: Text(cherchePts ? '…' : 'Rechercher', style: titre(14, c: kV)))),
        ]),
        espace(12),
        if (points.isNotEmpty) Text('Autour de ${cp.text}', style: texte(13, c: kG, w: FontWeight.w700)),
        espace(8),
        for (final p in points)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: GestureDetector(
              onTap: () => setState(() => pt = p),
              child: Container(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                decoration: BoxDecoration(
                    color: pt?['id'] == p['id'] ? kD : null,
                    border: Border.all(color: pt?['id'] == p['id'] ? kN : kT, width: pt?['id'] == p['id'] ? 2 : 1.5),
                    borderRadius: BorderRadius.circular(16)),
                child: Row(children: [
                  Pastille(pt?['id'] == p['id']),
                  const SizedBox(width: 12),
                  Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${p['nom']}', style: titre(15)),
                    Text([p['adresse'], [p['cp'], p['ville']].where((x) => x != null && '$x'.isNotEmpty).join(' ')].where((x) => x != null && '$x'.isNotEmpty).join(' '), style: texte(13, c: kG)),
                  ])),
                  if (p['distanceM'] != null) Text(_dist(p['distanceM']), style: texte(13, w: FontWeight.w700)),
                ]),
              ),
            ),
          ),
        if ('${v?['telephone'] ?? ''}'.isEmpty) ...[espace(6), Champ('Votre portable (06 ou 07), pour le SMS de Mondial Relay', tel, requis: true, type: TextInputType.phone)],
        espace(10),
        Note(Text.rich(TextSpan(children: [
          const TextSpan(text: 'Livraison offerte', style: TextStyle(fontWeight: FontWeight.w700)),
          const TextSpan(text: ' pour cette commande. Mondial Relay vous prévient par SMS à l’arrivée du colis.'),
        ]))),
        _err(),
      ]);

  String _dist(dynamic m) {
    final x = num.tryParse('$m') ?? 0;
    return x < 1000 ? '${x.round()} m' : '${(x / 1000).toStringAsFixed(1).replaceAll('.', ',')} km';
  }

  Widget _etape2Atelier() => ListView(padding: const EdgeInsets.all(16), children: [
        const Etape(2, 'Lieu de réception'),
        espace(12),
        Champ('Adresse de livraison (numéro, rue, code postal, ville)', adr, requis: true, type: TextInputType.streetAddress, onFin: _verifierZone),
        espace(10),
        SizedBox(height: 46, child: BoutonContour(cherche ? 'Vérification…' : 'Vérifier mon adresse', _verifierZone)),
        espace(12),
        if (zone != null)
          Note(Text(zone!['gratuit'] == true
              ? 'Vous êtes dans notre zone de livraison gratuite${_vers('${zone!['estimation'] ?? ''}')}.'
              : 'Cette adresse est en dehors de notre zone de livraison gratuite : choisissez le point relais (offert) ou le retrait.')),
        _err(),
      ]);

  Widget _etape2Retrait() {
    final R = Map.from(v!['retrait'] as Map? ?? {});
    final note = '${R['note'] ?? ''}';
    return ListView(padding: const EdgeInsets.all(16), children: [
      const Etape(2, 'Lieu de réception'),
      espace(12),
      Note(Text.rich(TextSpan(children: [
        TextSpan(text: '${R['titre']}\n', style: const TextStyle(fontWeight: FontWeight.w700)),
        TextSpan(text: '${R['adresse']}\n${note.isEmpty ? '' : note[0].toUpperCase() + note.substring(1)}\n'),
        const TextSpan(text: 'Vous recevez un e-mail avec votre code de retrait quand la commande est prête.'),
      ]))),
      _err(),
    ]);
  }

  Widget _etape3() {
    final m = '${fini?['mode'] ?? mode}';
    final R = Map.from(v!['retrait'] as Map? ?? {});
    final lieu = fini?['deja'] == true
        ? 'Votre choix est enregistré : ${fini!['libelle']}.'
        : m == 'relais'
            ? 'Votre commande ${v!['commande']} sera livrée au ${pt?['nom'] ?? 'point relais choisi'}${pt != null ? ', ${[pt!['adresse'], pt!['ville']].where((x) => x != null && '$x'.isNotEmpty).join(', ')}' : ''}.'
            : m == 'atelier'
                ? 'Votre commande ${v!['commande']} sera livrée chez vous par l’atelier : ${zone?['adresse'] ?? adr.text}.'
                : 'Votre commande ${v!['commande']} sera à retirer : ${R['titre']}, ${R['adresse']}.';
    final note = m == 'relais'
        ? 'Livraison offerte. Vous suivez la commande ici, dans Mes commandes, et Mondial Relay vous envoie un SMS à l’arrivée du colis.'
        : m == 'atelier'
            ? 'Livraison gratuite. Vous suivez la commande ici, dans Mes commandes.'
            : 'Vous recevez un e-mail avec votre code de retrait quand la commande est prête ; vous la suivez aussi ici, dans Mes commandes.';
    return ListView(padding: const EdgeInsets.fromLTRB(20, 40, 20, 20), children: [
      Center(child: Container(width: 84, height: 84, decoration: const BoxDecoration(color: kV, shape: BoxShape.circle), child: const Icon(Icons.check_rounded, size: 46, color: kN))),
      espace(18),
      Center(child: Text('C’est noté !', style: titre(26))),
      espace(10),
      Text(lieu, textAlign: TextAlign.center, style: texte(15)),
      espace(10),
      Text(note, textAlign: TextAlign.center, style: texte(13.5, c: kG)),
    ]);
  }

  String get _libBouton {
    if (etape == 3) return 'Voir le suivi de ma commande';
    if (etape == 1) return 'Continuer';
    if (envoi) return 'Enregistrement…';
    return mode == 'relais' ? 'Choisir ce ${type == 'Locker' ? 'Locker' : 'point relais'}' : mode == 'atelier' ? 'Valider la livraison' : 'Valider le retrait';
  }

  void _bouton() {
    if (etape == 3) {
      final nav = Navigator.of(context);
      nav.popUntil((r) => r.isFirst);
      etat.aller(4);
      return;
    }
    if (etape == 1) {
      if (mode.isEmpty) return setState(() => erreur = 'Choisissez un mode de réception.');
      setState(() {
        erreur = null;
        etape = 2;
      });
      if (mode == 'relais' && points.isEmpty && cp.text.length == 5) _chercher();
      return;
    }
    _valider();
  }

  @override
  Widget build(BuildContext context) {
    final Widget corps;
    if (erreurChargement != null) {
      corps = Padding(padding: const EdgeInsets.all(24), child: Center(child: Text(erreurChargement!, textAlign: TextAlign.center, style: texte(15))));
    } else if (v == null) {
      corps = const Center(child: CircularProgressIndicator(color: kN));
    } else if (v!['expedie'] == true && etape != 3) {
      corps = Padding(padding: const EdgeInsets.all(24), child: Center(child: Text('Votre colis est déjà expédié : contactez l’atelier au 02 59 15 42 75 pour tout changement.', textAlign: TextAlign.center, style: texte(15))));
    } else {
      corps = etape == 1
          ? _etape1()
          : etape == 2
              ? (mode == 'relais' ? _etape2Relais() : mode == 'atelier' ? _etape2Atelier() : _etape2Retrait())
              : _etape3();
    }
    return PopScope(
      canPop: etape != 2,
      onPopInvokedWithResult: (fait, _) {
        if (!fait && etape == 2) setState(() => etape = 1);
      },
      child: Scaffold(
        appBar: const Haut(titreTxt: 'Ma réception', retour: true, panier: false),
        body: corps,
        bottomNavigationBar: v == null || erreurChargement != null || (v!['expedie'] == true && etape != 3) ? null : BarreBouton(BoutonVert(_libBouton, _bouton)),
      ),
    );
  }
}
