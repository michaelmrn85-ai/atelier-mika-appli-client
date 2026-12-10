import 'dart:io';
import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'api.dart';
import 'theme.dart';
import 'etat.dart';
import 'commun.dart';

String _dateFr(dynamic v) {
  final d = DateTime.tryParse('${v ?? ''}');
  if (d == null) return '';
  final l = d.toLocal();
  return '${l.day.toString().padLeft(2, '0')}/${l.month.toString().padLeft(2, '0')}/${l.year}';
}

// ---------------------------------------------------------------- Mes commandes : suivi

class CommandesEcran extends StatefulWidget {
  final bool batSeulement;
  const CommandesEcran({super.key, this.batSeulement = false});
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
        appBar: Haut(titreTxt: widget.batSeulement ? 'Mes BAT' : 'Suivi de commande', retour: true, panier: false),
        body: ListenableBuilder(
          listenable: etat,
          builder: (c, _) {
            final l = widget.batSeulement
                ? etat.commandesWeb.where((o) => o['bat'] is Map && (o['bat'] as Map)['statut'] == 'attente')
                : etat.commandesWeb;
            if (!etat.charge) return const Center(child: CircularProgressIndicator(color: kN));
            if (l.isEmpty) {
              return Center(child: Padding(padding: const EdgeInsets.all(32), child: Text(widget.batSeulement ? 'Aucun BAT à valider.' : 'Aucune commande pour le moment.', textAlign: TextAlign.center, style: texte(14.5, c: kG))));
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
                            Text('Commande du ${_dateFr(o['date'])}', style: titre(15.5)),
                            const SizedBox(height: 3),
                            Text('${o['statut'] ?? 'En cours'}', style: texte(13.5, w: FontWeight.w700)),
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
  Map get o => widget.o;
  Map? batV2;
  String get _idCmd => '${o['cle'] ?? ''}'.replaceFirst(RegExp(r'^\w+:'), '');
  Map? get bat => batV2;

  @override
  void initState() {
    super.initState();
    _chargerBat();
  }

  // Circuit BAT neuf : /api/bat-v2 (le BAT de cette commande, s'il y en a un)
  Future<void> _chargerBat() async {
    final r = await Api.get('/api/bat-v2/mes');
    if (!mounted || !r.ok || r.json is! Map) return;
    final l = (r.json['bats'] is List) ? r.json['bats'] as List : const [];
    for (final x in l) {
      if (x is Map && '${x['id']}' == _idCmd && x['bat'] is Map) {
        setState(() => batV2 = x['bat'] as Map);
        return;
      }
    }
  }

  Future<void> _voirBat() async {
    final r = await Api.get('/api/bat-v2/${Uri.encodeComponent(_idCmd)}/fichier');
    if (!mounted) return;
    if (!r.ok) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Le BAT n’est pas disponible pour le moment.')));
      return;
    }
    final nom = (bat?['nomFichier'] ?? 'bat.pdf').toString();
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

  @override
  Widget build(BuildContext context) {
    final etapes = [for (final e in ((o['suivi'] is Map ? (o['suivi'] as Map)['etapes'] : null) as List? ?? [])) e as Map];
    final attente = bat != null && bat!['statut'] == 'attente';
    return Scaffold(
      appBar: Haut(titreTxt: 'Commande du ${_dateFr(o['date'])}', retour: true, panier: false),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text('${o['statut'] ?? 'En cours'}', style: titre(20)),
        if ((o['code'] ?? '').toString().isNotEmpty) ...[
          espace(4),
          Text('Code de retrait : ${o['code']}', style: texte(14, c: kG, w: FontWeight.w700)),
          espace(8),
          Center(child: Container(padding: const EdgeInsets.all(8), decoration: BoxDecoration(color: Colors.white, border: Border.all(color: kT, width: 1.5), borderRadius: BorderRadius.circular(12)), child: QrImageView(data: '${o['code']}', size: 150, padding: EdgeInsets.zero))),
          espace(4),
          Center(child: Text('À présenter à l’atelier au retrait', style: texte(12, c: kG))),
        ],
        if ((o['retrait'] ?? '').toString().isNotEmpty) ...[espace(2), Text(jolieDate('${o['retrait']}'), style: texte(13.5, c: kG))],
        espace(18),
        const Titre('Suivi'),
        espace(12),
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
        if (bat != null) ...[
          espace(18),
          const Titre('Bon à tirer (BAT)'),
          espace(10),
          Text(attente ? 'Vérifiez le texte, les couleurs et le format avant l’impression.' : (bat!['statut'] == 'accepte' ? 'Vous avez accepté ce BAT.' : bat!['statut'] == 'refuse' ? 'Vous avez demandé des corrections.' : 'BAT envoyé.'), style: texte(14, c: kG)),
          if ((bat!['commentaire'] ?? '').toString().isNotEmpty) ...[espace(6), Text('Message de l’atelier : ${bat!['commentaire']}', style: texte(13.5))],
          if (bat!['fichier'] == true) ...[espace(10), BoutonContour('Voir le BAT', _voirBat, noir: true)],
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
  final adr = TextEditingController(), cp = TextEditingController(), ville = TextEditingController(), siret = TextEditingController();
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
    cp.text = '${p['codePostal'] ?? ''}';
    ville.text = '${p['ville'] ?? ''}';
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
      'codePostal': cp.text.trim(),
      'ville': ville.text.trim(),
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
          Text('E-mail', style: texte(13, c: kG, w: FontWeight.w700)),
          espace(4),
          Text('${p['email'] ?? ''}', style: texte(15.5, w: FontWeight.w700)),
          Text('Pour changer d’adresse e-mail, écrivez-nous dans le chat.', style: texte(12.5, c: kG)),
          espace(16),
          if (particulier) ...[Champ('Prénom', prenom), espace(12), Champ('Nom', nomF)] else ...[Champ('Nom de la structure', nom), espace(12), Champ('SIRET (14 chiffres)', siret, type: TextInputType.number)],
          espace(12),
          Champ('Téléphone', tel, type: TextInputType.phone),
          espace(12),
          Champ('Adresse', adr),
          espace(12),
          Row(children: [
            SizedBox(width: 120, child: Champ('Code postal', cp, type: TextInputType.number)),
            const SizedBox(width: 12),
            Expanded(child: Champ('Ville', ville)),
          ]),
          if (p['majEnAttente'] == true) ...[espace(12), Note(const Text('Vos dernières modifications sont en cours de vérification par l’atelier.'))],
          if (!particulier) ...[espace(12), Note(const Text('Les changements de nom, d’adresse ou de SIRET d’une structure sont vérifiés par l’atelier.'))],
          if (erreur != null) ...[espace(12), Text(erreur!, style: texte(13, c: const Color(0xFFB3261E), w: FontWeight.w700))],
          if (fait) ...[espace(12), Text('Vos informations sont enregistrées.', style: texte(14, c: const Color(0xFF2F7A06), w: FontWeight.w700))],
        ]),
        bottomNavigationBar: BarreBouton(occupe ? const SizedBox(height: 54, child: Center(child: CircularProgressIndicator(color: kN))) : BoutonVert('Enregistrer', _enregistrer)),
      );
}

// ---------------------------------------------------------------- Enquête de satisfaction (testeurs, jusqu'à la publication du 1er janvier 2027)

bool enqueteOuverte() => DateTime.now().isBefore(DateTime(2027, 1, 1));

class EnqueteEcran extends StatefulWidget {
  const EnqueteEcran({super.key});
  @override
  State<EnqueteEcran> createState() => _EnqueteEcranState();
}

class _EnqueteEcranState extends State<EnqueteEcran> {
  final DateTime _ouvertLe = DateTime.now(); // envoi moins de 3 s après l'ouverture = robot de test, ignoré
  int note = 0, facile = -1;
  final aimeTxt = TextEditingController(), ameliorerTxt = TextEditingController();
  bool occupe = false, fait = false;
  String? erreur;

  Future<void> _envoyer() async {
    if (DateTime.now().difference(_ouvertLe) < const Duration(seconds: 3)) return;
    if (note == 0) return setState(() => erreur = 'Choisissez une note de 1 à 5 étoiles.');
    if (ameliorerTxt.text.trim().isEmpty && aimeTxt.text.trim().isEmpty) return setState(() => erreur = 'Écrivez au moins un mot sur ce qui peut être amélioré.');
    setState(() {
      occupe = true;
      erreur = null;
    });
    final pr = etat.profil;
    final p = await SharedPreferences.getInstance();
    final nom = pr != null ? '${pr['prenom'] ?? pr['nom'] ?? ''}'.trim() : (p.getString('visiteur_nom') ?? '');
    final contact = pr != null ? '${etat.emailCommande} ${etat.telCommande}'.trim() : '${p.getString('visiteur_email') ?? ''} ${p.getString('visiteur_tel') ?? ''}'.trim();
    final msg = [
      'ENQUÊTE DE SATISFACTION (testeur de l’appli Android)',
      'Note : $note / 5',
      if (facile >= 0) 'Appli facile à utiliser : ${['oui', 'moyennement', 'non'][facile]}',
      if (aimeTxt.text.trim().isNotEmpty) 'Ce qui a plu : ${aimeTxt.text.trim()}',
      if (ameliorerTxt.text.trim().isNotEmpty) 'À améliorer : ${ameliorerTxt.text.trim()}',
    ].join('\n');
    final r = await Api.post('/api/chat', {'nom': nom.isEmpty ? 'Testeur de l’appli' : nom, 'contact': contact, 'message': msg, 'motif': 'enquete', 'page': 'Appli Android'});
    if (!mounted) return;
    setState(() {
      occupe = false;
      fait = r.ok;
      erreur = r.ok ? null : r.erreur;
    });
  }

  Widget _choix(String t, List<String> o, int sel, ValueChanged<int> f) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(t.toUpperCase(), style: texte(13, c: kG, w: FontWeight.w700)),
        espace(8),
        Row(children: [
          for (var i = 0; i < o.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(
              child: GestureDetector(
                onTap: () => f(i),
                child: Container(
                    height: 44,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: i == sel ? kN : null, border: i == sel ? null : Border.all(color: kT, width: 1.5), borderRadius: BorderRadius.circular(12)),
                    child: Text(o[i], style: texte(14, c: i == sel ? kV : kN, w: FontWeight.w700))),
              ),
            ),
          ]
        ]),
      ]);

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const Haut(titreTxt: 'Votre avis', retour: true, panier: false),
        body: fait
            ? Padding(
                padding: const EdgeInsets.all(28),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Container(width: 76, height: 76, decoration: const BoxDecoration(color: kN, shape: BoxShape.circle), child: const Icon(Icons.check, color: kV, size: 40)),
                  espace(14),
                  Text('Merci !', style: titre(24)),
                  espace(8),
                  Text('Votre retour nous aide à améliorer l’appli. Vous pouvez en envoyer un autre à tout moment.', textAlign: TextAlign.center, style: texte(14.5, c: kG)),
                ]),
              )
            : ListView(padding: const EdgeInsets.all(16), children: [
                Text('Aidez-nous à améliorer l’appli', style: titre(21)),
                espace(6),
                Text('Vous testez la nouvelle appli d’Atelier Mika. Dites-nous ce qui va, et surtout ce qui peut être amélioré. Toutes vos remarques sont lues par l’atelier.', style: texte(14, c: kG)),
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
                _choix('L’appli est facile à utiliser', const ['Oui', 'Moyen', 'Non'], facile, (i) => setState(() => facile = i)),
                espace(16),
                Champ('Ce qui vous a plu', aimeTxt),
                espace(12),
                Champ('Ce qui peut être amélioré (écran, bouton, texte, prix…)', ameliorerTxt),
                if (erreur != null) ...[espace(12), Text(erreur!, style: texte(13, c: const Color(0xFFB3261E), w: FontWeight.w700))],
              ]),
        bottomNavigationBar: fait
            ? BarreBouton(BoutonVert('Retour', () => Navigator.of(context).pop()))
            : BarreBouton(occupe ? const SizedBox(height: 54, child: Center(child: CircularProgressIndicator(color: kN))) : BoutonVert('Envoyer mon avis', _envoyer)),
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
