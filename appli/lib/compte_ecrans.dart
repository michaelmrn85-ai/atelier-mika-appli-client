import 'dart:io';
import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'api.dart';
import 'apercu_bat.dart';
import 'theme.dart';
import 'etat.dart';
import 'commun.dart';
import 'adresse.dart';

String _dateFr(dynamic v) {
  final d = DateTime.tryParse('${v ?? ''}');
  if (d == null) return '';
  final l = d.toLocal();
  return '${l.day.toString().padLeft(2, '0')}/${l.month.toString().padLeft(2, '0')}/${l.year}';
}

// ---------------------------------------------------------------- Mes commandes : suivi

class CommandesEcran extends StatefulWidget {
  const CommandesEcran({super.key});
  @override
  State<CommandesEcran> createState() => _CommandesEcranState();
}

class _CommandesEcranState extends State<CommandesEcran> {
  @override
  void initState() {
    super.initState();
    etat.charger();
  }

  // Maquette 2.2-M : en-tête des parcours, fond gris clair, une carte blanche par commande avec son état en pastille
  static IconData _icone(String p) {
    final t = p.toLowerCase();
    if (t.contains('photo')) return Icons.photo_camera_outlined;
    if (t.contains('carte')) return Icons.style_outlined;
    if (t.contains('bâche') || t.contains('bache')) return Icons.flag_outlined;
    if (t.contains('cartouche') || t.contains('toner')) return Icons.water_drop_outlined;
    if (t.contains('affiche') || t.contains('plan')) return Icons.crop_portrait_outlined;
    return Icons.print_outlined;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: etat,
        builder: (c, _) {
          final l = etat.commandesWeb;
          return Scaffold(
            backgroundColor: kFondM,
            body: Column(children: [
              EnteteM('Mes commandes', etat.charge && l.isNotEmpty ? '${l.length} commande${l.length > 1 ? 's' : ''}' : '', ligne: true),
              Expanded(
                child: !etat.charge
                    ? const Center(child: CircularProgressIndicator(color: kN))
                    : l.isEmpty
                        ? Center(child: Padding(padding: const EdgeInsets.all(32), child: Text('Aucune commande pour le moment.', textAlign: TextAlign.center, style: texte(14.5, c: kG))))
                        : RefreshIndicator(
                            onRefresh: etat.charger,
                            child: ListView(padding: const EdgeInsets.fromLTRB(14, 12, 14, 24), children: [
                              for (final o in l) _carte(context, o),
                            ]),
                          ),
              ),
            ]),
          );
        },
      );

  Widget _carte(BuildContext context, Map o) {
    final ref = '${o['ref'] ?? ''}', produit = '${o['produit'] ?? ''}', n = (o['nbLignes'] as num?)?.toInt() ?? 0;
    final b = o['bat'] is Map ? '${(o['bat'] as Map)['statut']}' : '';
    final st = '${o['statut'] ?? 'En cours'}', fini = o['termine'] == true;
    return GestureDetector(
      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => CommandeDetail(Map<String, dynamic>.from(o)))),
      child: Opacity(
        opacity: fini ? 0.8 : 1,
        child: CarteM(
          padding: const EdgeInsets.fromLTRB(12, 12, 8, 12),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(width: 40, height: 40, decoration: BoxDecoration(color: const Color(0xFFF1FFE5), borderRadius: BorderRadius.circular(12)), child: Icon(fini ? Icons.check_rounded : _icone(produit), size: 21, color: kN)),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [Flexible(child: Text(ref.isNotEmpty ? '$ref · ${_dateCourte(o['date'])}' : 'Commande du ${_dateFr(o['date'])}', style: titre(15))), if (o['test'] == true) ...[const SizedBox(width: 8), const BadgeTest()]]),
                if (produit.isNotEmpty) Text(n > 1 ? '$produit · $n lignes' : produit, style: texte(12.5, c: kG), maxLines: 1, overflow: TextOverflow.ellipsis),
                if ((o['retrait'] ?? '').toString().isNotEmpty) Text(jolieDate('${o['retrait']}'), style: texte(12.5, c: kG)),
                const SizedBox(height: 6),
                if (o['annulee'] is Map) ...[
                  const PastilleAnnulee(),
                  Padding(padding: const EdgeInsets.only(top: 4), child: Text('Motif : ${(o['annulee'] as Map)['motif'] ?? ''}', style: texte(12.5, c: kG))),
                ] else
                  Wrap(spacing: 5, runSpacing: 5, children: [
                    if (b == 'attente') const PastilleM('BAT à valider', ton: 2),
                    if (b == 'accepte' && !fini) const PastilleM('BAT accepté', ton: 1),
                    if (b == 'refuse') const PastilleM('Corrections demandées', ton: 2),
                    PastilleM(st, ton: RegExp(r'^Prête', caseSensitive: false).hasMatch(st) ? 1 : 0),
                  ]),
              ]),
            ),
            const Icon(Icons.chevron_right, color: Color(0xFF9AA394), size: 20),
          ]),
        ),
      ),
    );
  }
}

String _dateCourte(dynamic d) {
  final x = _dateFr(d);
  return x.length >= 5 ? x.substring(0, 5) : x;
}

class CommandeDetail extends StatefulWidget {
  final Map<String, dynamic> o;
  const CommandeDetail(this.o, {super.key});
  @override
  State<CommandeDetail> createState() => _CommandeDetailState();
}

class _CommandeDetailState extends State<CommandeDetail> {
  final texteRefus = TextEditingController();
  bool refus = false, occupe = false;
  String? erreur;
  // La commande à jour (et non la copie prise à l'ouverture de la page)
  Map get o => etat.commandesWeb.where((w) => w['cle'] == widget.o['cle']).firstOrNull ?? widget.o;
  String _vu = '';
  Map? batV2;
  List detailsBat = const [];
  String get _idCmd => '${o['cle'] ?? ''}'.replaceFirst(RegExp(r'^\w+:'), '');
  Map? get bat => batV2;

  @override
  void initState() {
    super.initState();
    _vu = '${o['statut']}|${o['bat']}';
    etat.addListener(_suivre);
    _chargerBat();
  }

  @override
  void dispose() {
    etat.removeListener(_suivre);
    texteRefus.dispose();
    super.dispose();
  }

  void _suivre() {
    if (!mounted) return;
    final v = '${o['statut']}|${o['bat']}';
    if (v != _vu) {
      _vu = v;
      _chargerBat(silencieux: true);
    }
    setState(() {});
  }

  // Circuit BAT neuf : /api/bat-v2 (le BAT de cette commande, s'il y en a un)
  Future<void> _chargerBat({bool silencieux = false}) async {
    final r = await Api.get('/api/bat-v2/mes', silencieux: silencieux);
    if (!mounted || !r.ok || r.json is! Map) return;
    final l = (r.json['bats'] is List) ? r.json['bats'] as List : const [];
    for (final x in l) {
      if (x is Map && '${x['id']}' == _idCmd && x['bat'] is Map) {
        setState(() {
          batV2 = x['bat'] as Map;
          detailsBat = x['details'] is List ? x['details'] as List : const [];
        });
        return;
      }
    }
  }

  Future<void> _voirBat() async {
    final signe = bat?['signe'] == true && bat?['statut'] == 'accepte';
    final r = await Api.get('/api/bat-v2/${Uri.encodeComponent(_idCmd)}/fichier${signe ? '?signe=1' : ''}');
    if (!mounted) return;
    if (!r.ok) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Le BAT n’est pas disponible pour le moment.')));
      return;
    }
    final nom = signe ? 'BAT-signe.pdf' : (bat?['nomFichier'] ?? 'bat.pdf').toString();
    final f = File('${(await getTemporaryDirectory()).path}/${nom.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_')}');
    await f.writeAsBytes(r.octets);
    await OpenFilex.open(f.path);
  }

  Future<void> _decider(bool accepte) async {
    if (!accepte && !refus) {
      setState(() => refus = true);
      return;
    }
    setState(() {
      occupe = true;
      erreur = null;
    });
    final r = await Api.post('/api/bat-v2/decision', {'id': _idCmd, 'decision': accepte ? 'accepte' : 'refuse', 'texte': texteRefus.text.trim()});
    if (!mounted) return;
    setState(() => occupe = false);
    if (!r.ok) {
      setState(() => erreur = r.erreur);
      return;
    }
    await etat.charger();
    if (mounted) Navigator.of(context).pop();
  }

  /// Carte « Où est mon colis » (maquette 30/12/2026) : trajet détaillé avec date, heure et ville, le plus récent en haut
  Widget _colis(Map c) {
    final ev = [for (final e in (c['evenements'] is List ? c['evenements'] as List : const [])) if (e is Map) e];
    String hh(String iso) { final d = DateTime.tryParse(iso)?.toLocal(); return d == null ? '' : '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}'; }
    String jj(String iso) { final d = DateTime.tryParse(iso)?.toLocal(); return d == null ? '' : '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}'; }
    String quand(Map e) {
      final le = '${e['le'] ?? ''}';
      if (le.isNotEmpty) return [jj(le), hh(le)].where((x) => x.isNotEmpty).join(' à ');
      return ['${e['date'] ?? ''}', '${e['heure'] ?? ''}'].where((x) => x.isNotEmpty).join(' à ');
    }
    final verif = hh('${c['verifieLe'] ?? ''}');
    final url = '${c['url'] ?? ''}';
    return Container(   // posée dans une CarteM : pas de second cadre
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: Text('${c['transporteur'] ?? 'Colis'}${'${c['numero'] ?? ''}'.isNotEmpty ? ' · n° ${c['numero']}' : ''}', style: titre(15))),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
            decoration: BoxDecoration(color: kD, border: Border.all(color: kN, width: 1.5), borderRadius: BorderRadius.circular(99)),
            child: Text('En direct', style: titre(11)),
          ),
        ]),
        if (verif.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text('Vérifié à $verif', style: texte(12.5, c: kG))),
        const SizedBox(height: 10),
        if (ev.isEmpty)
          Text('${c['statut'] ?? ''}'.isNotEmpty ? '${c['statut']}' : 'Le transporteur n’a pas encore donné d’étape.', style: texte(13.5, c: kG))
        else
          for (final (i, e) in ev.indexed)
            IntrinsicHeight(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                SizedBox(
                  width: 24,
                  child: Column(children: [
                    Container(width: 14, height: 14, margin: const EdgeInsets.only(top: 3), decoration: BoxDecoration(color: i == 0 ? kV : Colors.white, shape: BoxShape.circle, border: Border.all(color: kN, width: 2))),
                    if (i < ev.length - 1) Expanded(child: Container(width: 2, color: kT)),
                  ]),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${e['lib'] ?? ''}', style: texte(13.5, w: FontWeight.w700)),
                      if (quand(e).isNotEmpty || '${e['lieu'] ?? ''}'.isNotEmpty)
                        Text.rich(TextSpan(style: texte(12.5, c: kG), children: [
                          TextSpan(text: quand(e)),
                          if (quand(e).isNotEmpty && '${e['lieu'] ?? ''}'.isNotEmpty) const TextSpan(text: ' · '),
                          if ('${e['lieu'] ?? ''}'.isNotEmpty) TextSpan(text: '${e['lieu']}', style: texte(12.5, w: FontWeight.w600)),
                        ])),
                    ]),
                  ),
                ),
              ]),
            ),
        if (url.startsWith('https://')) ...[
          const SizedBox(height: 4),
          GestureDetector(
            onTap: () => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication),
            child: Container(
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: Colors.white, border: Border.all(color: kN, width: 2), borderRadius: BorderRadius.circular(13), boxShadow: const [BoxShadow(color: kN, offset: Offset(3, 3))]),
              child: Text('Voir sur le site de ${c['transporteur'] ?? 'du transporteur'}', style: titre(13.5)),
            ),
          ),
        ],
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final etapes = [for (final e in ((o['suivi'] is Map ? (o['suivi'] as Map)['etapes'] : null) as List? ?? [])) e as Map];
    final attente = bat != null && bat!['statut'] == 'attente';
    final ref = '${o['ref'] ?? ''}', annulee = o['annulee'] is Map;
    final dateRep = bat != null && bat!['reponse'] is Map ? _dateFr((bat!['reponse'] as Map)['le']) : '';
    // Maquette 2.2-M : en-tête des parcours, fond gris clair, une carte blanche par partie
    return Scaffold(
      backgroundColor: kFondM,
      body: Column(children: [
        EnteteM(ref.isNotEmpty ? 'Commande $ref' : 'Commande', 'du ${_dateCourte(o['date'])}', ligne: true),
        Expanded(
          child: ListView(padding: const EdgeInsets.fromLTRB(14, 12, 14, 24), children: [
            if (o['test'] == true) ...[const Align(alignment: Alignment.centerLeft, child: BadgeTest()), espace(8)],
            if (annulee)
              CarteM(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const PastilleAnnulee(grand: true),
                  espace(8),
                  Text('Motif : ${(o['annulee'] as Map)['motif'] ?? ''}', style: texte(14.5, w: FontWeight.w600)),
                  if (_dateFr((o['annulee'] as Map)['le']).isNotEmpty) Text('le ${_dateFr((o['annulee'] as Map)['le'])}', style: texte(13, c: kG)),
                  espace(6),
                  Text('Une question ? Écrivez-nous dans le chat Atelier live.', style: texte(13.5, c: kG)),
                ]),
              )
            else
              CarteM(
                child: Row(children: [
                  if ((o['code'] ?? '').toString().isNotEmpty) ...[
                    Container(padding: const EdgeInsets.all(5), decoration: BoxDecoration(color: Colors.white, border: Border.all(color: kBordM, width: 1.5), borderRadius: BorderRadius.circular(10)), child: QrImageView(data: '${o['code']}', size: 96, padding: EdgeInsets.zero)),
                    const SizedBox(width: 12),
                  ],
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${o['statut'] ?? 'En cours'}', style: titre(16)),
                      if ((o['retrait'] ?? '').toString().isNotEmpty) Text(jolieDate('${o['retrait']}'), style: texte(13, c: kG)),
                      if ((o['code'] ?? '').toString().isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(color: const Color(0xFFF1FFE5), borderRadius: BorderRadius.circular(8), border: Border.all(color: const Color(0xFFBDF59A), width: 1.5)),
                            child: Text('code ${o['code']}', style: titre(13))),
                        const SizedBox(height: 4),
                        Text('À présenter à l’atelier au retrait', style: texte(11.5, c: kG)),
                      ],
                    ]),
                  ),
                ]),
              ),
            if (o['suivi'] is Map && (o['suivi'] as Map)['colis'] is Map && !annulee) CarteM(child: _colis((o['suivi'] as Map)['colis'] as Map)),
            if (!annulee && etapes.isNotEmpty)
              CarteM(
                t: 'Suivi',
                child: Column(children: [
                  for (final (i, e) in etapes.indexed)
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: e['noter'] == true
                          ? () async {
                              await Navigator.of(context).push(MaterialPageRoute(builder: (_) => AvisCommandeEcran('${o['cle']}')));
                              await etat.charger();
                              if (mounted) Navigator.of(context).pop();
                            }
                          : null,
                      child: IntrinsicHeight(
                        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Column(children: [
                            Container(
                                width: 24,
                                height: 24,
                                decoration: BoxDecoration(
                                    color: e['fait'] == true ? kV : Colors.white,
                                    shape: BoxShape.circle,
                                    border: Border.all(color: e['fait'] == true || e['actif'] == true ? kV : const Color(0xFFDFE4DB), width: 2),
                                    boxShadow: e['actif'] == true && e['fait'] != true ? const [BoxShadow(color: Color(0xFFE4FFD0), spreadRadius: 4)] : null),
                                child: e['fait'] == true ? const Icon(Icons.check, size: 15, color: kN) : null),
                            if (i < etapes.length - 1) Expanded(child: Container(width: 2, constraints: const BoxConstraints(minHeight: 12), color: e['fait'] == true ? kV : kBordM)),
                          ]),
                          const SizedBox(width: 11),
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.only(top: 2, bottom: 12),
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text('${e['nom']}', style: texte(14, c: e['fait'] == true || e['actif'] == true ? kN : const Color(0xFF9AA394), w: e['fait'] == true || e['actif'] == true ? FontWeight.w700 : FontWeight.w600)),
                                if (_dateFr(e['date']).isNotEmpty) Text(_dateFr(e['date']), style: texte(12.5, c: kG)),
                                if (e['noter'] == true && e['fait'] != true) Padding(padding: const EdgeInsets.only(top: 4), child: Text('Appuyez pour noter votre commande', style: texte(12.5, c: kN, w: FontWeight.w700))),
                              ]),
                            ),
                          ),
                        ]),
                      ),
                    ),
                ]),
              ),
            if (bat != null && !annulee)
              CarteM(
                t: 'Bon à tirer (BAT)',
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: bat!['statut'] == 'accepte'
                        ? PastilleM(dateRep.length >= 5 ? '✓ Accepté le ${dateRep.substring(0, 5)}' : '✓ Accepté', ton: 1)
                        : bat!['statut'] == 'refuse'
                            ? const PastilleM('Corrections demandées', ton: 2)
                            : attente
                                ? const PastilleM('À valider', ton: 2)
                                : const PastilleM('Envoyé'),
                  ),
                  espace(6),
                  Text(attente ? 'Vérifiez le texte, les couleurs et le format avant l’impression.' : (bat!['statut'] == 'accepte' ? 'Vous avez accepté ce BAT.' : bat!['statut'] == 'refuse' ? 'Vous avez demandé des corrections.' : 'BAT envoyé.'), style: texte(13.5, c: kG)),
                  if ((bat!['commentaire'] ?? '').toString().isNotEmpty) ...[espace(6), Text('Message de l’atelier : ${bat!['commentaire']}', style: texte(13.5))],
                  if (bat!['fichier'] == true || bat!['signe'] == true) ...[
                    espace(10),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: ApercuBat(key: ValueKey('${_idCmd}|${bat!['n']}|${bat!['statut']}'), idCommande: _idCmd, nomFichier: '${bat!['nomFichier'] ?? ''}', signe: bat!['signe'] == true && bat!['statut'] == 'accepte', onVoir: _voirBat),
                    ),
                  ],
                  espace(10),
                  DetailsBat(detailsBat),
                  if (!attente && (bat!['fichier'] == true || bat!['signe'] == true)) BoutonVert(bat!['signe'] == true && bat!['statut'] == 'accepte' ? 'Voir mon BAT signé' : 'Voir le BAT', _voirBat),
                  if (attente) ...[
                    if (bat!['fichier'] == true) BoutonContour('Voir le BAT', _voirBat, noir: true),
                    espace(12),
                    if (refus) ...[
                      TextField(controller: texteRefus, maxLines: 3, style: texte(14.5), decoration: InputDecoration(hintText: 'Dites-nous ce qu’il faut corriger', border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)))),
                      espace(10),
                    ],
                    if (erreur != null) ...[Text(erreur!, style: texte(13, c: const Color(0xFFB3261E), w: FontWeight.w700)), espace(10)],
                    occupe
                        ? const SizedBox(height: 54, child: Center(child: CircularProgressIndicator(color: kN)))
                        : Column(children: [
                            if (!refus) BoutonVert('J’accepte ce BAT', () => _decider(true)),
                            if (!refus) espace(10),
                            BoutonContour(refus ? 'Envoyer mes corrections' : 'Je demande des corrections', () => _decider(false), noir: true),
                          ]),
                  ],
                ]),
              ),
          ]),
        ),
      ]),
    );
  }
}

// ---------------------------------------------------------------- Mes informations

class InfosEcran extends StatefulWidget {
  const InfosEcran({super.key});
  @override
  State<InfosEcran> createState() => _InfosEcranState();
}

class _InfosEcranState extends State<InfosEcran> {
  final prenom = TextEditingController(), nomF = TextEditingController(), nom = TextEditingController(), tel = TextEditingController();
  final adr = TextEditingController(), siret = TextEditingController();
  bool occupe = false, fait = false;
  String? erreur;
  Map<String, dynamic> get p => etat.profil ?? {};
  bool get particulier => (p['type'] ?? 'particulier') == 'particulier';

  @override
  void initState() {
    super.initState();
    prenom.text = '${p['prenom'] ?? ''}';
    nomF.text = '${p['nomFamille'] ?? ''}';
    nom.text = '${p['nom'] ?? ''}';
    tel.text = '${p['telephone'] ?? ''}';
    adr.text = '${p['adresse'] ?? ''}';
    siret.text = '${p['siret'] ?? ''}';
  }

  Future<void> _enregistrer() async {
    setState(() {
      occupe = true;
      erreur = null;
      fait = false;
    });
    final corps = <String, dynamic>{
      'prenom': prenom.text.trim(),
      'nomFamille': nomF.text.trim(),
      'nom': particulier ? '${prenom.text.trim()} ${nomF.text.trim()}'.trim() : nom.text.trim(),
      'telephone': tel.text.trim(),
      'adresse': adr.text.trim(),
      'livraisonIdentique': (p['adresseLivraison'] ?? '').toString().isEmpty,
      if ((p['adresseLivraison'] ?? '').toString().isNotEmpty) 'adresseLivraison': p['adresseLivraison'],
      if (!particulier) 'siret': siret.text.trim(),
    };
    final r = await Api.post('/api/compte/moi', corps);
    if (!mounted) return;
    setState(() => occupe = false);
    if (!r.ok) {
      setState(() => erreur = r.erreur);
      return;
    }
    etat.profil = Map<String, dynamic>.from(r.m);
    etat.maj();
    setState(() => fait = true);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: kFondM,
        // Maquette 2.2-M : en-tête des parcours, coordonnées dans une carte blanche
        body: Column(children: [
          const EnteteM('Mes informations', 'coordonnées', ligne: true),
          Expanded(
            child: ListView(padding: const EdgeInsets.fromLTRB(14, 12, 14, 20), children: [
              CarteM(
                t: 'Mes coordonnées',
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('E-mail', style: texte(13, c: kG, w: FontWeight.w700)),
                  espace(4),
                  Text('${p['email'] ?? ''}', style: texte(15.5, w: FontWeight.w700)),
                  Text('Pour changer d’adresse e-mail, écrivez-nous dans le chat.', style: texte(12.5, c: kG)),
                  espace(16),
                  if (particulier) ...[Champ('Prénom', prenom), espace(12), Champ('Nom', nomF)] else ...[Champ('Nom de la structure', nom), espace(12), Champ('SIRET (14 chiffres)', siret, type: TextInputType.number)],
                  espace(12),
                  Champ('Téléphone', tel, type: TextInputType.phone),
                  espace(12),
                  AdresseTrois(adr, cpSecours: '${p['codePostal'] ?? ''}', villeSecours: '${p['ville'] ?? ''}'),
                ]),
              ),
              if (p['majEnAttente'] == true) ...[Note(const Text('Vos dernières modifications sont en cours de vérification par l’atelier.')), espace(12)],
              if (!particulier) ...[Note(const Text('Les changements de nom, d’adresse ou de SIRET d’une structure sont vérifiés par l’atelier.')), espace(12)],
              if (erreur != null) Text(erreur!, style: texte(13, c: const Color(0xFFB3261E), w: FontWeight.w700)),
              if (fait) Text('Vos informations sont enregistrées.', style: texte(14, c: const Color(0xFF2F7A06), w: FontWeight.w700)),
            ]),
          ),
        ]),
        bottomNavigationBar: BarreBouton(occupe ? const SizedBox(height: 54, child: Center(child: CircularProgressIndicator(color: kN))) : BoutonVert('Enregistrer', _enregistrer)),
      );
}

// ---------------------------------------------------------------- Noter une commande terminée

class AvisCommandeEcran extends StatefulWidget {
  final String cle;
  const AvisCommandeEcran(this.cle, {super.key});
  @override
  State<AvisCommandeEcran> createState() => _AvisCommandeEcranState();
}

class _AvisCommandeEcranState extends State<AvisCommandeEcran> {
  final texteAvis = TextEditingController();
  int note = 0;
  bool occupe = false, fait = false;
  String? erreur;

  Future<void> _envoyer() async {
    if (note < 1) {
      setState(() => erreur = 'Choisissez une note de 1 à 5 étoiles.');
      return;
    }
    if (texteAvis.text.trim().length < 5) {
      setState(() => erreur = 'Le commentaire est obligatoire : dites-nous en quelques mots ce que vous avez pensé de votre commande.');
      return;
    }
    setState(() {
      occupe = true;
      erreur = null;
    });
    // Nouvel avis : note + commentaire obligatoire ; il n'apparaît sur le site qu'avec le feu vert de l'atelier
    final r = await Api.post('/api/avis-clients', {'note': note, 'commentaire': texteAvis.text.trim(), 'commande': widget.cle});
    final dejaDonne = r.statut == 409;
    // Referme l'étape « Noter ma commande » du suivi (ancienne route, sans autorisation d'affichage)
    if (r.ok || dejaDonne) await Api.post('/api/compte/avis', {'cle': widget.cle, 'note': note, 'texte': texteAvis.text.trim(), 'autorise': false});
    if (!mounted) return;
    setState(() {
      occupe = false;
      fait = r.ok || dejaDonne;
      erreur = (r.ok || dejaDonne) ? null : r.erreur;
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const Haut(titreTxt: 'Noter ma commande', retour: true, panier: false),
        body: fait
            ? Padding(
                padding: const EdgeInsets.all(28),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Container(width: 76, height: 76, decoration: const BoxDecoration(color: kN, shape: BoxShape.circle), child: const Icon(Icons.check, color: kV, size: 40)),
                  espace(14),
                  Text('Merci !', style: titre(24)),
                  espace(8),
                  Text('Votre avis a bien été enregistré. Il sera visible sur notre site après validation par l’atelier.', textAlign: TextAlign.center, style: texte(14.5, c: kG)),
                ]),
              )
            : ListView(padding: const EdgeInsets.all(16), children: [
                Text('Votre commande est terminée', style: titre(21)),
                espace(6),
                Text('Votre note et votre commentaire nous aident à nous améliorer. Ils ne s’affichent sur notre site qu’après validation par l’atelier.', style: texte(14, c: kG)),
                espace(18),
                Text('VOTRE NOTE', style: texte(13, c: kG, w: FontWeight.w700)),
                espace(8),
                Row(children: [
                  for (var i = 1; i <= 5; i++)
                    GestureDetector(
                      onTap: () => setState(() => note = i),
                      child: Padding(padding: const EdgeInsets.only(right: 6), child: Icon(i <= note ? Icons.star : Icons.star_border, size: 40, color: i <= note ? kN : kG)),
                    ),
                ]),
                espace(16),
                Champ('Votre commentaire (obligatoire)', texteAvis),
                if (erreur != null) ...[espace(8), Text(erreur!, style: texte(13, c: const Color(0xFFB3261E), w: FontWeight.w700))],
              ]),
        bottomNavigationBar: fait
            ? BarreBouton(BoutonVert('Retour', () => Navigator.of(context).pop()))
            : BarreBouton(occupe ? const SizedBox(height: 54, child: Center(child: CircularProgressIndicator(color: kN))) : BoutonVert('Envoyer mon avis', _envoyer)),
      );
}


/// Commande passée avec le compte test de l'atelier : rien n'est envoyé ni facturé
class BadgeTest extends StatelessWidget {
  const BadgeTest({super.key});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(6),
          gradient: const LinearGradient(begin: Alignment(-1, -1), end: Alignment(-0.82, -0.6), colors: [kN, kN, Color(0xFF2A2F2A), Color(0xFF2A2F2A)], stops: [0, .5, .5, 1], tileMode: TileMode.repeated),
        ),
        child: Text('TEST', style: titre(11, c: kV).copyWith(letterSpacing: .8)),
      );
}

/// Commande annulée par l'atelier (le client a été prévenu avec le motif)
class PastilleAnnulee extends StatelessWidget {
  final bool grand;
  const PastilleAnnulee({super.key, this.grand = false});
  @override
  Widget build(BuildContext context) => Container(
        padding: EdgeInsets.symmetric(horizontal: grand ? 12 : 9, vertical: grand ? 4 : 2),
        decoration: BoxDecoration(color: const Color(0xFFFDECEA), border: Border.all(color: const Color(0xFFB3261E), width: 1.5), borderRadius: BorderRadius.circular(99)),
        child: Text('Annulée', style: texte(grand ? 15 : 12.5, c: const Color(0xFFB3261E), w: FontWeight.w800)),
      );
}
