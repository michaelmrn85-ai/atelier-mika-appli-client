import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'api.dart';
import 'theme.dart';
import 'documents.dart';

/// Compte différé 2027 : la charte se lit et se signe dans l'appli (maquettes validées le 15/12/2026).
/// 1 · Lire (barre de lecture, 9 articles, le rôle de chacun) et signer · 2 · Signée, en attente de l'atelier · 3 · Accès ouvert.
/// Le texte de la charte vient du serveur (le même que le PDF et la Gestion) : rien n'est recopié dans l'appli.

const _kJaune = Color(0xFFFFF6DC), _kJauneBord = Color(0xFFE0B54A), _kGrisTxt = Color(0xFF4A4F4A), _kEncre = Color(0xFF26315E);

/// Ce que le serveur dit de la personne connectée (null : pas dans un compte différé)
Future<Map?> lireDiffere() async {
  final r = await Api.get('/api/compte/differe', silencieux: true);
  return r.ok && r.m['actif'] == true ? r.m : null;
}

String _dateHeure(dynamic iso) {
  final d = DateTime.tryParse('${iso ?? ''}')?.toLocal();
  if (d == null) return '';
  String n(int x) => x.toString().padLeft(2, '0');
  return '${n(d.day)}/${n(d.month)}/${d.year} à ${n(d.hour)}:${n(d.minute)}';
}

class CharteEcran extends StatefulWidget {
  final Map? donnees;
  const CharteEcran({super.key, this.donnees});
  @override
  State<CharteEcran> createState() => _CharteEcranState();
}

class _CharteEcranState extends State<CharteEcran> {
  Map? d;
  bool charge = false, coche = false, envoi = false, pdf = false;
  String erreur = '';
  double lu = 0;
  final defile = ScrollController();
  final nom = TextEditingController();

  @override
  void initState() {
    super.initState();
    d = widget.donnees;
    charge = d != null;
    if (d == null) _charger();
    defile.addListener(() {
      if (!defile.hasClients || defile.position.maxScrollExtent <= 0) return;
      final v = (defile.offset / defile.position.maxScrollExtent).clamp(0.0, 1.0);
      if ((v - lu).abs() > 0.01) setState(() => lu = v);
    });
  }

  @override
  void dispose() {
    defile.dispose();
    nom.dispose();
    super.dispose();
  }

  Future<void> _charger() async {
    final x = await lireDiffere();
    if (!mounted) return;
    setState(() {
      d = x;
      charge = true;
    });
  }

  Future<void> _signer() async {
    if (!coche) return setState(() => erreur = 'Cochez « J’ai lu la charte et je comprends mon rôle ».');
    if (nom.text.trim().isEmpty) return setState(() => erreur = 'Tapez votre nom pour signer.');
    setState(() {
      envoi = true;
      erreur = '';
    });
    final r = await Api.post('/api/compte/differe/charte', {'accepte': true, 'nom': nom.text.trim(), 'via': 'appli'});
    if (!mounted) return;
    setState(() {
      envoi = false;
      if (r.ok && r.m['actif'] == true) {
        d = r.m;
      } else {
        erreur = r.statut == 0 ? r.erreur : '${r.m['erreur'] ?? 'La signature n’a pas été enregistrée. Réessayez.'}';
      }
    });
  }

  String get _etat => '${(d?['charte'] as Map?)?['etat'] ?? 'non'}';

  @override
  Widget build(BuildContext context) {
    final lecture = charge && d != null && (_etat == 'non' || _etat == 'refusee');
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: const Haut(retour: true, panier: false),
      body: Column(children: [
        Container(height: 1.5, color: kV),
        if (lecture) Container(height: 6, color: const Color(0xFFEEF1EB), alignment: Alignment.centerLeft, child: FractionallySizedBox(widthFactor: lu.clamp(0.06, 1.0), child: Container(color: kV))),
        Expanded(
          child: !charge
              ? const Center(child: CircularProgressIndicator(color: kN))
              : d == null
                  ? Padding(padding: const EdgeInsets.all(24), child: Center(child: Text('Votre compte ne fait partie d’aucun compte différé.', style: texte(14.5, c: kG), textAlign: TextAlign.center)))
                  : lecture
                      ? _lecture()
                      : _etat == 'signee'
                          ? _enAttente()
                          : _ouvert(),
        ),
      ]),
    );
  }

  // ------------------------------------------------------------ 1 · Lire et signer

  Widget _titre(String t) => Row(children: [
        Transform(transform: Matrix4.skewX(-0.25), alignment: Alignment.center, child: Container(width: 5, height: 18, decoration: BoxDecoration(color: kV, borderRadius: BorderRadius.circular(2)))),
        const SizedBox(width: 9),
        Expanded(child: Text(t, style: titre(17))),
      ]);

  Widget _etiquette(String t) => Padding(padding: const EdgeInsets.only(top: 16, bottom: 8), child: Text(t, style: texte(11.5, c: kG, w: FontWeight.w800).copyWith(letterSpacing: 1.3)));

  Widget _cadre(Widget c, {Color fond = Colors.white, Color bord = kN}) => Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 13),
        decoration: BoxDecoration(color: fond, borderRadius: BorderRadius.circular(14), border: Border.all(color: bord, width: 2)),
        child: c,
      );

  Widget _article(int n, Map a) => _cadre(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(
            width: 22,
            child: Stack(children: [
              Text('$n', style: titre(17).copyWith(fontWeight: FontWeight.w800, foreground: Paint()..style = PaintingStyle.stroke..strokeWidth = 2.2..color = kN)),
              Text('$n', style: titre(17, c: kV).copyWith(fontWeight: FontWeight.w800)),
            ]),
          ),
          Expanded(child: Padding(padding: const EdgeInsets.only(top: 1), child: Text('${a['titre'] ?? ''}', style: titre(14.5)))),
        ]),
        const SizedBox(height: 7),
        Text('${a['texte'] ?? ''}', style: texte(13, c: _kGrisTxt).copyWith(height: 1.55)),
      ]));

  Widget _role(Map r, String moi) {
    final mien = r['role'] == moi;
    return _cadre(
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text('${r['lib'] ?? ''}', style: titre(14.5)),
          if (mien) ...[
            const SizedBox(width: 6),
            Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3), decoration: BoxDecoration(color: kN, borderRadius: BorderRadius.circular(99)), child: Text('VOTRE RÔLE', style: texte(10, c: kV, w: FontWeight.w800).copyWith(letterSpacing: 0.6))),
          ],
        ]),
        const SizedBox(height: 4),
        Text('${r['texte'] ?? ''}', style: texte(13, c: _kGrisTxt).copyWith(height: 1.5)),
      ]),
      fond: mien ? kD : Colors.white,
      bord: mien ? const Color(0xFFB9E89A) : kT,
    );
  }

  Widget _lecture() {
    final moi = d!['moi'] as Map? ?? const {}, compte = d!['compte'] as Map? ?? const {}, texteC = d!['texte'] as Map? ?? const {};
    final articles = (texteC['articles'] as List? ?? const []).whereType<Map>().toList(), roles = (texteC['roles'] as List? ?? const []).whereType<Map>().toList();
    final qui = '${moi['nom'] ?? ''}', role = '${moi['roleLib'] ?? ''}';
    return ListView(controller: defile, padding: const EdgeInsets.fromLTRB(18, 16, 18, 40), children: [
      _titre('Charte 2027'),
      const SizedBox(height: 6),
      Text('Comptes différés · à partir du 1er janvier 2027', style: texte(12.5, c: kG)),
      const SizedBox(height: 12),
      Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        decoration: BoxDecoration(color: kD, borderRadius: BorderRadius.circular(14), border: Border.all(color: kV, width: 2)),
        child: Text.rich(TextSpan(style: texte(13.5).copyWith(height: 1.45), children: [
          const TextSpan(text: 'Vous lisez en tant que '),
          TextSpan(text: '$qui, $role', style: texte(13.5, w: FontWeight.w700)),
          const TextSpan(text: '.'),
        ])),
      ),
      if (_etat == 'refusee') ...[
        const SizedBox(height: 10),
        Text('L’atelier n’a pas validé votre signature : relisez la charte et signez à nouveau.', style: texte(13, c: kRougeTxt, w: FontWeight.w600)),
      ],
      _etiquette('LES ${articles.length} ARTICLES'),
      for (final (i, a) in articles.indexed) _article(i + 1, a),
      _etiquette('LE RÔLE DE CHACUN'),
      for (final r in roles) _role(r, '${moi['role'] ?? ''}'),
      const SizedBox(height: 10),
      _titre('Signer la charte'),
      const SizedBox(height: 12),
      _cadre(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text.rich(TextSpan(style: texte(13).copyWith(height: 1.5), children: [
          const TextSpan(text: 'Je soussigné '),
          TextSpan(text: qui, style: texte(13, w: FontWeight.w700)),
          TextSpan(text: ', $role de '),
          TextSpan(text: '${compte['nom'] ?? ''}', style: texte(13, w: FontWeight.w700)),
          TextSpan(text: ', déclare avoir lu la charte et accepter les ${articles.length} articles ainsi que mon rôle.'),
        ])),
        const SizedBox(height: 10),
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => setState(() {
            coche = !coche;
            erreur = '';
          }),
          child: Row(children: [
            Container(
              width: 20,
              height: 20,
              decoration: BoxDecoration(color: coche ? kV : Colors.white, borderRadius: BorderRadius.circular(5), border: Border.all(color: kN, width: 1.8)),
              child: coche ? const Icon(Icons.check, size: 14, color: kN) : null,
            ),
            const SizedBox(width: 9),
            Expanded(child: Text('J’ai lu la charte et je comprends mon rôle.', style: texte(13))),
          ]),
        ),
        const SizedBox(height: 10),
        Container(
          height: 54,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          alignment: Alignment.centerLeft,
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: kN, width: 1.2)),
          child: TextField(
            controller: nom,
            textCapitalization: TextCapitalization.words,
            onChanged: (_) => setState(() => erreur = ''),
            style: GoogleFonts.lora(fontStyle: FontStyle.italic, fontSize: 24, color: _kEncre),
            decoration: InputDecoration(isCollapsed: true, border: InputBorder.none, hintText: qui, hintStyle: GoogleFonts.lora(fontStyle: FontStyle.italic, fontSize: 24, color: const Color(0xFFC9D0C4))),
          ),
        ),
        const SizedBox(height: 7),
        Text('Date et heure enregistrées.', style: texte(11.5, c: kG)),
        if (erreur.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(erreur, style: texte(12.5, c: kRougeTxt, w: FontWeight.w600))),
        const SizedBox(height: 12),
        GestureDetector(
          onTap: envoi ? null : _signer,
          child: Container(
            height: 44,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: kV, borderRadius: BorderRadius.circular(12), border: Border.all(color: kN, width: 1.5)),
            child: envoi ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: kN)) : Text('Signer la charte 2027', style: titre(14.5)),
          ),
        ),
      ])),
    ]);
  }

  // ------------------------------------------------------------ 2 · Signée, en attente de l'atelier

  Widget _rond(Widget c) => Container(width: 64, height: 64, alignment: Alignment.center, decoration: BoxDecoration(color: kV, shape: BoxShape.circle, border: Border.all(color: kN, width: 2)), child: c);

  Widget _boutonContour(String t, VoidCallback? onTap, {bool occupe = false}) => GestureDetector(
        onTap: onTap,
        child: Container(
          height: 42,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: kN, width: 1.5)),
          child: occupe ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: kN)) : Text(t, style: titre(14)),
        ),
      );

  Widget _enAttente() {
    final moi = d!['moi'] as Map? ?? const {}, ch = d!['charte'] as Map? ?? const {};
    return ListView(padding: const EdgeInsets.fromLTRB(18, 64, 18, 40), children: [
      Center(child: _rond(const Icon(Icons.check, size: 30, color: kN))),
      const SizedBox(height: 16),
      Text('Charte signée', style: titre(19), textAlign: TextAlign.center),
      const SizedBox(height: 6),
      Text('Signée le ${_dateHeure(ch['signeLe'])} par ${moi['nom'] ?? ''}, ${moi['roleLib'] ?? ''}.', style: texte(12.5, c: kG).copyWith(height: 1.45), textAlign: TextAlign.center),
      const SizedBox(height: 16),
      Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        decoration: BoxDecoration(color: _kJaune, borderRadius: BorderRadius.circular(14), border: Border.all(color: _kJauneBord, width: 2)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('En attente de la validation de l’atelier', style: texte(13, w: FontWeight.w800)),
          const SizedBox(height: 4),
          Text('Votre accès au compte différé s’ouvre dès que l’atelier a validé. Vous serez prévenu par mail et par notification.', style: texte(12.5, c: _kGrisTxt).copyWith(height: 1.45)),
        ]),
      ),
      const SizedBox(height: 14),
      _boutonContour('Télécharger ma charte signée (PDF)', pdf ? null : _pdf, occupe: pdf),
    ]);
  }

  Future<void> _pdf() async {
    setState(() => pdf = true);
    await ouvrirPdf(context, '/api/compte/differe/charte/pdf', 'charte-2027-signee');
    if (mounted) setState(() => pdf = false);
  }

  // ------------------------------------------------------------ 3 · Après la validation de l'atelier

  Widget _ligne(String t, String s, {String droite = '', bool fleche = false, bool bas = true}) => Container(
        padding: const EdgeInsets.symmetric(vertical: 11),
        decoration: BoxDecoration(border: bas ? const Border(bottom: BorderSide(color: kT, width: 1)) : null),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(t, style: texte(13.5, w: FontWeight.w600)),
              Text(s, style: texte(11.5, c: kG)),
            ]),
          ),
          if (droite.isNotEmpty) Text(droite, style: texte(13.5, w: FontWeight.w800)),
          if (fleche) Text('›', style: titre(17)),
        ]),
      );

  Widget _ouvert() {
    final moi = d!['moi'] as Map? ?? const {}, compte = d!['compte'] as Map? ?? const {};
    final role = '${moi['role'] ?? ''}';
    final lignes = <Widget>[
      _ligne('Votre rôle', '${moi['roleLib'] ?? ''}', droite: 'Actif'),
      if (role == 'gestionnaire') ...[
        _ligne('Liste des personnes', 'Demandes validées par l’atelier', fleche: true),
        _ligne('Commandes à valider', 'Celles de vos collaborateurs', fleche: true, bas: false),
      ] else if (role == 'tresorier') ...[
        _ligne('Factures différées', 'La facture du mois, à payer jusqu’au 3 inclus', fleche: true),
        _ligne('Justificatifs de commande', 'Le détail de chaque commande', fleche: true, bas: false),
      ] else
        _ligne('Mes commandes', 'Validées par votre gestionnaire', fleche: true, bas: false),
    ];
    return ListView(padding: const EdgeInsets.fromLTRB(18, 64, 18, 40), children: [
      Center(child: _rond(Text('M', style: titre(26).copyWith(fontWeight: FontWeight.w800)))),
      const SizedBox(height: 16),
      Text('Votre accès est ouvert', style: titre(19), textAlign: TextAlign.center),
      const SizedBox(height: 6),
      Text('L’atelier a validé votre charte. Vous avez accès au compte différé de ${compte['nom'] ?? ''}.', style: texte(12.5, c: kG).copyWith(height: 1.45), textAlign: TextAlign.center),
      const SizedBox(height: 16),
      Container(
        padding: const EdgeInsets.fromLTRB(14, 4, 14, 4),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: kN, width: 2)),
        child: Column(children: lignes),
      ),
      const SizedBox(height: 14),
      Container(
        height: 42,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: kV, borderRadius: BorderRadius.circular(12), border: Border.all(color: kN, width: 1.5)),
        child: Text('Voir mon compte différé', style: titre(14)),
      ),
    ]);
  }
}
