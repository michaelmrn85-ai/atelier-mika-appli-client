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

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const Haut(titreTxt: 'Mes commandes', retour: true, panier: false),
        body: ListenableBuilder(
          listenable: etat,
          builder: (c, _) {
            final l = etat.commandesWeb;
            if (!etat.charge) return const Center(child: CircularProgressIndicator(color: kN));
            if (l.isEmpty) {
              return Center(child: Padding(padding: const EdgeInsets.all(32), child: Text('Aucune commande pour le moment.', textAlign: TextAlign.center, style: texte(14.5, c: kG))));
            }
            return RefreshIndicator(
              onRefresh: etat.charger,
              child: ListView(padding: const EdgeInsets.all(16), children: [
                for (final o in l)
                  GestureDetector(
                    onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => CommandeDetail(o))),
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
                      decoration: BoxDecoration(border: Border.all(color: kT, width: 1.5), borderRadius: BorderRadius.circular(18)),
                      child: Row(children: [
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Row(children: [Flexible(child: Text('Commande du ${_dateFr(o['date'])}', style: titre(15.5))), if (o['test'] == true) ...[const SizedBox(width: 8), const BadgeTest()]]),
                            const SizedBox(height: 3),
                            o['annulee'] is Map ? const PastilleAnnulee() : Text('${o['statut'] ?? 'En cours'}', style: texte(13.5, w: FontWeight.w700)),
                            if (o['annulee'] is Map) Padding(padding: const EdgeInsets.only(top: 4), child: Text('Motif : ${(o['annulee'] as Map)['motif'] ?? ''}', style: texte(12.5, c: kG))),
                            if ((o['retrait'] ?? '').toString().isNotEmpty) Text(jolieDate('${o['retrait']}'), style: texte(12.5, c: kG)),
                            if (o['bat'] is Map && (o['bat'] as Map)['statut'] == 'attente')
                              Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                                    decoration: BoxDecoration(color: const Color(0xFFFEF3C7), borderRadius: BorderRadius.circular(10)),
                                    child: Text('BAT à valider', style: texte(12, c: const Color(0xFF92400E), w: FontWeight.w700))),
                              ),
                          ]),
                        ),
                        const Icon(Icons.chevron_right, color: kG, size: 20),
                      ]),
                    ),
                  ),
              ]),
            );
          },
        ),
      );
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

  Widget _colis(Map c) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: kD, border: Border.all(color: kV, width: 2), borderRadius: BorderRadius.circular(16)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [const Icon(Icons.local_shipping_outlined, size: 20), const SizedBox(width: 8), Expanded(child: Text('${c['transporteur'] ?? 'Colis'}${'${c['numero'] ?? ''}'.isNotEmpty ? ' · n° ${c['numero']}' : ''}', style: titre(15)))]),
          if ('${c['statut'] ?? ''}'.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text('${c['statut']}', style: texte(13.5, c: kG))),
          if ('${c['url'] ?? ''}'.startsWith('https://')) ...[espace(10), BoutonVert('Suivre mon colis', () => launchUrl(Uri.parse('${c['url']}'), mode: LaunchMode.externalApplication))],
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final etapes = [for (final e in ((o['suivi'] is Map ? (o['suivi'] as Map)['etapes'] : null) as List? ?? [])) e as Map];
    final attente = bat != null && bat!['statut'] == 'attente';
    return Scaffold(
      appBar: Haut(titreTxt: 'Commande du ${_dateFr(o['date'])}', retour: true, panier: false),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        if (o['test'] == true) ...[const Align(alignment: Alignment.centerLeft, child: BadgeTest()), espace(8)],
        if (o['annulee'] is Map) ...[
          const Align(alignment: Alignment.centerLeft, child: PastilleAnnulee(grand: true)),
          espace(8),
          Text('Motif : ${(o['annulee'] as Map)['motif'] ?? ''}', style: texte(14.5, w: FontWeight.w600)),
          if (_dateFr((o['annulee'] as Map)['le']).isNotEmpty) Text('le ${_dateFr((o['annulee'] as Map)['le'])}', style: texte(13, c: kG)),
          espace(6),
          Text('Une question ? Écrivez-nous dans le chat Atelier live.', style: texte(13.5, c: kG)),
        ] else
        Text('${o['statut'] ?? 'En cours'}', style: titre(20)),
        if (o['annulee'] is! Map && (o['code'] ?? '').toString().isNotEmpty) ...[
          espace(4),
          Text('Code de retrait : ${o['code']}', style: texte(14, c: kG, w: FontWeight.w700)),
          espace(8),
          Center(child: Container(padding: const EdgeInsets.all(8), decoration: BoxDecoration(color: Colors.white, border: Border.all(color: kT, width: 1.5), borderRadius: BorderRadius.circular(12)), child: QrImageView(data: '${o['code']}', size: 150, padding: EdgeInsets.zero))),
          espace(4),
          Center(child: Text('À présenter à l’atelier au retrait', style: texte(12, c: kG))),
        ],
        if ((o['retrait'] ?? '').toString().isNotEmpty) ...[espace(2), Text(jolieDate('${o['retrait']}'), style: texte(13.5, c: kG))],
        if (o['suivi'] is Map && (o['suivi'] as Map)['colis'] is Map && o['annulee'] is! Map) ...[espace(14), _colis((o['suivi'] as Map)['colis'] as Map)],
        if (o['annulee'] is! Map) ...[
        espace(18),
        const Titre('Suivi'),
        espace(12),
        ],
        for (final (i, e) in (o['annulee'] is Map ? <Map>[] : etapes).indexed)
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: e['noter'] == true
                ? () async {
                    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => AvisCommandeEcran('${o['cle']}')));
                    await etat.charger();
                    if (mounted) Navigator.of(context).pop();
                  }
                : null,
            child: Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Column(children: [
                Container(
                    width: 26,
                    height: 26,
                    decoration: BoxDecoration(color: e['fait'] == true ? kV : null, shape: BoxShape.circle, border: Border.all(color: e['fait'] == true ? kN : (e['actif'] == true ? kN : kT), width: 2)),
                    child: e['fait'] == true ? const Icon(Icons.check, size: 16) : null),
                if (i < etapes.length - 1) Container(width: 2, height: 22, color: kT),
              ]),
              const SizedBox(width: 12),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${e['nom']}', style: texte(14.5, c: e['fait'] == true || e['actif'] == true ? kN : kG, w: e['actif'] == true ? FontWeight.w800 : FontWeight.w600)),
                    if (_dateFr(e['date']).isNotEmpty) Text(_dateFr(e['date']), style: texte(12.5, c: kG)),
                    if (e['noter'] == true && e['fait'] != true) Padding(padding: const EdgeInsets.only(top: 4), child: Text('Appuyez pour noter votre commande', style: texte(12.5, c: kN, w: FontWeight.w700))),
                  ]),
                ),
              ),
            ]),
          )),
        if (bat != null && o['annulee'] is! Map) ...[
          espace(18),
          const Titre('Bon à tirer (BAT)'),
          espace(10),
          Text(attente ? 'Vérifiez le texte, les couleurs et le format avant l’impression.' : (bat!['statut'] == 'accepte' ? 'Vous avez accepté ce BAT.' : bat!['statut'] == 'refuse' ? 'Vous avez demandé des corrections.' : 'BAT envoyé.'), style: texte(14, c: kG)),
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
          if (bat!['fichier'] == true || bat!['signe'] == true) ...[BoutonContour(bat!['signe'] == true && bat!['statut'] == 'accepte' ? 'Voir mon BAT signé' : 'Voir le BAT', _voirBat, noir: true)],
          if (attente) ...[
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
        ],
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
        appBar: const Haut(titreTxt: 'Mes informations', retour: true, panier: false),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          Row(children: [
            Transform(transform: Matrix4.skewX(-0.32), child: Container(width: 5, height: 20, color: kV)),
            const SizedBox(width: 10),
            Text('Mes coordonnées', style: texte(20, w: FontWeight.w800)),
          ]),
          espace(16),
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
          if (p['majEnAttente'] == true) ...[espace(12), Note(const Text('Vos dernières modifications sont en cours de vérification par l’atelier.'))],
          if (!particulier) ...[espace(12), Note(const Text('Les changements de nom, d’adresse ou de SIRET d’une structure sont vérifiés par l’atelier.'))],
          if (erreur != null) ...[espace(12), Text(erreur!, style: texte(13, c: const Color(0xFFB3261E), w: FontWeight.w700))],
          if (fait) ...[espace(12), Text('Vos informations sont enregistrées.', style: texte(14, c: const Color(0xFF2F7A06), w: FontWeight.w700))],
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
