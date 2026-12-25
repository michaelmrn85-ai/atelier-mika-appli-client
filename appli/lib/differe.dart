import 'package:qr_flutter/qr_flutter.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:url_launcher/url_launcher.dart';
import 'api.dart';
import 'etat.dart';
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
    void voir() {
      if (role == 'tresorier' || role == 'comptable') Navigator.of(context).push(MaterialPageRoute(builder: (_) => const TresorierEcran()));
      if (role == 'gestionnaire') Navigator.of(context).push(MaterialPageRoute(builder: (_) => const GestionnaireEcran()));
      if (role == 'collaborateur') Navigator.of(context).push(MaterialPageRoute(builder: (_) => const CollaborateurEcran()));
    }
    final lignes = <Widget>[
      _ligne('Votre rôle', '${moi['roleLib'] ?? ''}', droite: 'Actif'),
      if (role == 'gestionnaire') ...[
        GestureDetector(behavior: HitTestBehavior.opaque, onTap: voir, child: _ligne('Liste des personnes', 'Demandes validées par l’atelier', fleche: true)),
        GestureDetector(behavior: HitTestBehavior.opaque, onTap: voir, child: _ligne('Commandes à valider', 'Celles de vos collaborateurs', fleche: true, bas: false)),
      ] else if (role == 'tresorier') ...[
        GestureDetector(behavior: HitTestBehavior.opaque, onTap: voir, child: _ligne('Factures différées', 'La facture du mois, à payer jusqu’au 3 inclus', fleche: true)),
        GestureDetector(behavior: HitTestBehavior.opaque, onTap: voir, child: _ligne('Justificatifs de commande', 'Le détail de chaque commande', fleche: true, bas: false)),
      ] else
        GestureDetector(behavior: HitTestBehavior.opaque, onTap: voir, child: _ligne('Mes commandes', 'Validées par votre gestionnaire', fleche: true, bas: false)),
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
      GestureDetector(
        onTap: voir,
        child: Container(
          height: 42,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: kV, borderRadius: BorderRadius.circular(12), border: Border.all(color: kN, width: 1.5)),
          child: Text('Voir mon compte différé', style: titre(14)),
        ),
      ),
    ]);
  }
}


// ================================================================ Trésorier (maquette validée le 15/12/2026)
// La facture du mois passé à payer jusqu'au 3 inclus, puis le mois en cours : total des commandes, plafond de 1 000 € TTC et qui a commandé.

String _eur(dynamic v) => eurosDe(v);
String _jourHeure(dynamic iso) {
  final d = DateTime.tryParse('${iso ?? ''}')?.toLocal();
  if (d == null) return '';
  String n(int x) => x.toString().padLeft(2, '0');
  return '${n(d.day)}/${n(d.month)} · ${n(d.hour)}:${n(d.minute)}';
}

const _moisLib = ['janvier', 'février', 'mars', 'avril', 'mai', 'juin', 'juillet', 'août', 'septembre', 'octobre', 'novembre', 'décembre'];
String _limite(dynamic echeance) {
  final d = DateTime.tryParse('${echeance ?? ''}');
  return d == null ? 'au 3 inclus' : '${d.day} ${_moisLib[d.month - 1]} inclus';
}

String _maj(String t) => t.isEmpty ? t : t[0].toUpperCase() + t.substring(1);

class TresorierEcran extends StatefulWidget {
  const TresorierEcran({super.key});
  @override
  State<TresorierEcran> createState() => _TresorierEcranState();
}

class _TresorierEcranState extends State<TresorierEcran> {
  Map? d;
  String erreur = '';
  bool charge = false;

  @override
  void initState() {
    super.initState();
    _charger();
  }

  Future<void> _charger() async {
    final r = await Api.get('/api/compte/differe/tresorier');
    if (!mounted) return;
    setState(() {
      charge = true;
      d = r.ok ? r.m : null;
      erreur = r.ok ? '' : (r.statut == 0 ? r.erreur : '${r.m['erreur'] ?? 'Indisponible pour le moment.'}');
    });
  }

  Widget _titre(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(children: [
          Transform(transform: Matrix4.skewX(-0.25), alignment: Alignment.center, child: Container(width: 5, height: 18, decoration: BoxDecoration(color: kV, borderRadius: BorderRadius.circular(2)))),
          const SizedBox(width: 9),
          Expanded(child: Text(t, style: titre(17))),
        ]),
      );

  Widget _bouton(String t, VoidCallback? onTap, {bool vert = true}) => GestureDetector(
        onTap: onTap,
        child: Container(
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: vert ? kV : Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: kN, width: 1.5)),
          child: Text(t, style: titre(14)),
        ),
      );

  // En retard (maquette K validée le 15/12/2026) : bord et pastille rouges
  Widget _facture(Map f) {
    final r = f['retard'] == true, j = (f['jours'] is num) ? (f['jours'] as num).round() : 1;
    final pn = f['penalites'] is Map ? f['penalites'] as Map : null;   // facture de pénalités de retard (maquette L validée le 15/12/2026)
    return Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
        decoration: BoxDecoration(color: r ? Colors.white : kD, borderRadius: BorderRadius.circular(16), border: Border.all(color: r ? kRougeRetard : kV, width: 2)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Wrap(spacing: 6, runSpacing: 6, children: [
            Container(padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4), decoration: BoxDecoration(color: r ? kRougeRetard : kN, borderRadius: BorderRadius.circular(8)), child: Text(r ? 'EN RETARD' : 'À PAYER', style: texte(11.5, c: r ? Colors.white : kV, w: FontWeight.w800).copyWith(letterSpacing: 0.6))),
            if (pn != null) Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8), border: Border.all(color: kN, width: 1.5)), child: Text('PÉNALITÉS DE RETARD', style: texte(11.5, w: FontWeight.w800).copyWith(letterSpacing: 0.6))),
          ]),
          const SizedBox(height: 8),
          Text(pn != null ? '${f['ref'] ?? ''} · retard de la facture ${pn['facture'] ?? ''}' : '${f['ref'] ?? ''} · ${f['moisLib'] ?? ''}', style: texte(12.5, c: kG)),
          const SizedBox(height: 2),
          Text(_eur(f['reste']), style: titre(30).copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 2),
          Text.rich(TextSpan(style: texte(12.5), children: r
              ? [const TextSpan(text: 'À payer depuis le '), TextSpan(text: _limite(f['echeance']).replaceAll(' inclus', ''), style: texte(12.5, w: FontWeight.w700)), TextSpan(text: ' · $j jour${j > 1 ? 's' : ''} de retard')]
              : [const TextSpan(text: 'À payer jusqu’au '), TextSpan(text: _limite(f['echeance']), style: texte(12.5, w: FontWeight.w700))])),
          if (pn != null) Padding(padding: const EdgeInsets.only(top: 3), child: Text('Pénalités ${_eur(pn['penalites']).replaceAll(' ', '\u00a0')} + indemnité de recouvrement ${_eur(pn['indemnite']).replaceAll(' ', '\u00a0')} · sans TVA', style: texte(12, c: kG))),
          const SizedBox(height: 14),
          _bouton('Payer ${_eur(f['reste'])}', () => _payer(f)),
          const SizedBox(height: 10),
          pn != null
              ? _bouton('Voir la facture (PDF)', () => ouvrirPdf(context, '/api/compte/differe/tresorier/${Uri.encodeComponent('${f['id']}')}/pdf', '${f['ref'] ?? 'facture'}.pdf'), vert: false)
              : _bouton('Justificatif de commande', () => ouvrirPdf(context, '/api/compte/differe/tresorier/${Uri.encodeComponent('${f['id']}')}/justificatif', 'justificatif-${f['ref'] ?? ''}.pdf'), vert: false),
        ]),
      );
  }

  Future<void> _carte(Map f) async {
    final r = await Api.post('/api/compte/differe/tresorier/${f['id']}/payer-cb', {});
    if (!mounted) return;
    final url = '${r.m['url'] ?? ''}';
    if (!r.ok || url.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(r.statut == 0 ? r.erreur : '${r.m['erreur'] ?? 'Paiement en ligne indisponible pour le moment.'}')));
      return;
    }
    await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  }

  Future<void> _payer(Map f) async {
    final r = await Api.get('/api/compte/rib');
    if (!mounted) return;
    final rib = r.ok ? r.m : const {};
    Widget ligne(String a, String b) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(a, style: texte(11.5, c: kG)), Text(b, style: texte(14, w: FontWeight.w700))])),
            GestureDetector(
              onTap: () {
                Clipboard.setData(ClipboardData(text: b));
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$a copié')));
              },
              child: Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6), decoration: BoxDecoration(borderRadius: BorderRadius.circular(8), border: Border.all(color: kN, width: 1.2)), child: Text('Copier', style: texte(12, w: FontWeight.w700))),
            ),
          ]),
        );
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            _titre('Payer ${_eur(f['reste'])}'),
            Text('À régler au plus tard le ${_limite(f['echeance'])}, par carte en ligne ou par virement.', style: texte(13, c: kG).copyWith(height: 1.45)),
            const SizedBox(height: 14),
            _bouton('Payer par carte en ligne ↗', () {
              Navigator.pop(context);
              _carte(f);
            }),
            const SizedBox(height: 6),
            Text('La facture est marquée payée dès que votre carte est acceptée.', style: texte(11.5, c: kG)),
            const SizedBox(height: 16),
            Text('OU PAR VIREMENT', style: texte(11.5, c: kG, w: FontWeight.w800).copyWith(letterSpacing: 1.3)),
            const SizedBox(height: 4),
            if ('${rib['iban'] ?? ''}'.isEmpty)
              Text('Les coordonnées bancaires figurent sur la facture.', style: texte(13.5))
            else ...[
              ligne('Titulaire', '${rib['titulaire'] ?? ''}'),
              ligne('IBAN', '${rib['iban']}'),
              if ('${rib['bic'] ?? ''}'.isNotEmpty) ligne('BIC', '${rib['bic']}'),
            ],
            ligne('Référence à indiquer', '${f['ref'] ?? ''}'),
            ligne('Montant', _eur(f['reste'])),
          ]),
        ),
      ),
    );
  }

  Widget _enCours(Map m) {
    final cmds = (m['commandes'] as List? ?? const []).whereType<Map>().toList();
    final total = (m['total'] is num) ? (m['total'] as num).toDouble() : 0.0, plafond = (m['plafond'] is num) ? (m['plafond'] as num).toDouble() : 1000.0;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: kT, width: 1.5)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(_eur(total), style: titre(22).copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 10),
        ClipRRect(borderRadius: BorderRadius.circular(99), child: LinearProgressIndicator(value: (total / plafond).clamp(0.0, 1.0), minHeight: 12, backgroundColor: const Color(0xFFEEF1EB), valueColor: const AlwaysStoppedAnimation(kV))),
        const SizedBox(height: 6),
        Text('sur ${plafond.round().toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ' ')} € TTC de plafond', style: texte(11.5, c: kG)),
        const SizedBox(height: 4),
        if (cmds.isEmpty) Padding(padding: const EdgeInsets.symmetric(vertical: 12), child: Text('Aucune commande ce mois-ci pour le moment.', style: texte(13, c: kG))),
        for (final c in cmds)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: const BoxDecoration(border: Border(top: BorderSide(color: kT, width: 1))),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${c['qui'] ?? ''}', style: texte(13.5, w: FontWeight.w700)),
                  Text('${c['ref'] ?? ''} · ${_jourHeure(c['le'])}', style: texte(11.5, c: kG)),
                ]),
              ),
              Text(_eur(c['montant']), style: texte(13.5, w: FontWeight.w700)),
            ]),
          ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final aPayer = (d?['aPayer'] as List? ?? const []).whereType<Map>().toList();
    final enCours = d?['enCours'] as Map?;
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: const Haut(retour: true, panier: false),
      body: Column(children: [
        Container(height: 1.5, color: kV),
        Expanded(
          child: !charge
              ? const Center(child: CircularProgressIndicator(color: kN))
              : d == null
                  ? Padding(padding: const EdgeInsets.all(24), child: Center(child: Text(erreur, style: texte(14.5, c: kG), textAlign: TextAlign.center)))
                  : RefreshIndicator(
                      onRefresh: _charger,
                      child: ListView(padding: const EdgeInsets.fromLTRB(18, 16, 18, 40), children: [
                        if (d!['suspendu'] is Map) BandeauSuspendu('La facture de ${'${(d!['suspendu'] as Map)['moisLib'] ?? ''}'.split(' ').first} n’est pas payée. En attendant, les commandes se paient à la commande. Le différé revient dès le paiement.'),
                        _titre('Factures différées'),
                        if (aPayer.isEmpty) Padding(padding: const EdgeInsets.only(bottom: 12), child: Text('Aucune facture à payer pour le moment.', style: texte(13.5, c: kG))) else for (final f in aPayer) _facture(f),
                        const SizedBox(height: 8),
                        if (enCours != null) ...[_titre('${_maj('${enCours['moisLib'] ?? ''}')} · en cours'), _enCours(enCours)],
                      ]),
                    ),
        ),
      ]),
    );
  }
}


// ================================================================ Gestionnaire (maquette validée le 15/12/2026)
// Les commandes des collaborateurs à valider ou refuser (avant la Production), puis l'équipe du compte.

class GestionnaireEcran extends StatefulWidget {
  const GestionnaireEcran({super.key});
  @override
  State<GestionnaireEcran> createState() => _GestionnaireEcranState();
}

class _GestionnaireEcranState extends State<GestionnaireEcran> {
  Map? d;
  String erreur = '';
  bool charge = false;
  final Set<String> enCours = {};

  @override
  void initState() {
    super.initState();
    _charger();
  }

  Future<void> _charger({bool silencieux = false}) async {
    final r = await Api.get('/api/compte/differe/gestionnaire', silencieux: silencieux);
    if (!mounted) return;
    setState(() {
      charge = true;
      d = r.ok ? r.m : null;
      erreur = r.ok ? '' : (r.statut == 0 ? r.erreur : '${r.m['erreur'] ?? 'Indisponible pour le moment.'}');
    });
  }

  Future<void> _decider(Map c, bool valider) async {
    final id = '${c['id']}';
    if (!valider) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (x) => AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          title: Text('Refuser la commande ${c['ref'] ?? ''} ?', style: titre(17)),
          content: Text('Un message prévient ${c['qui'] ?? 'la personne'}. La commande ne sera pas réalisée.', style: texte(13.5, c: kG).copyWith(height: 1.45)),
          actions: [
            TextButton(onPressed: () => Navigator.pop(x, false), child: Text('Annuler', style: texte(14, w: FontWeight.w700))),
            TextButton(onPressed: () => Navigator.pop(x, true), child: Text('Refuser', style: texte(14, c: kRougeTxt, w: FontWeight.w700))),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }
    setState(() => enCours.add(id));
    final r = await Api.post('/api/compte/differe/commandes/${Uri.encodeComponent(id)}/decision', {'decision': valider ? 'valider' : 'refuser'});
    if (!mounted) return;
    setState(() => enCours.remove(id));
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(r.ok ? '${c['ref'] ?? 'Commande'} ${valider ? 'validée : l’atelier la prépare' : 'refusée'}' : (r.statut == 0 ? r.erreur : '${r.m['erreur'] ?? 'Un problème est survenu. Réessayez.'}'))));
    await _charger(silencieux: true);
  }

  Widget _titre(String t, [int? n]) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(children: [
          Transform(transform: Matrix4.skewX(-0.25), alignment: Alignment.center, child: Container(width: 5, height: 18, decoration: BoxDecoration(color: kV, borderRadius: BorderRadius.circular(2)))),
          const SizedBox(width: 9),
          Text(t, style: titre(17)),
          if (n != null) ...[
            const SizedBox(width: 10),
            Container(
              constraints: const BoxConstraints(minWidth: 26),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              alignment: Alignment.center,
              decoration: BoxDecoration(color: kV, borderRadius: BorderRadius.circular(99)),
              child: Text('$n', style: titre(13)),
            ),
          ],
        ]),
      );

  Widget _bouton(String t, VoidCallback? onTap, {bool vert = true}) => GestureDetector(
        onTap: onTap,
        child: Container(
          height: 42,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: vert ? kV : Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: kN, width: 1.5)),
          child: Text(t, style: titre(14)),
        ),
      );

  Widget _commande(Map c) {
    final occupe = enCours.contains('${c['id']}');
    final libelle = '${c['libelle'] ?? ''}'.trim();
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: kN, width: 2)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: Text('${c['qui'] ?? ''}', style: texte(14.5, w: FontWeight.w700))),
          Text(_eur(c['montant']), style: texte(14.5, w: FontWeight.w800)),
        ]),
        const SizedBox(height: 2),
        Text('${c['ref'] ?? ''} · ${_jourHeure(c['le'])}', style: texte(12, c: kG)),
        if (libelle.isNotEmpty) Text(libelle, style: texte(12, c: kG), maxLines: 2, overflow: TextOverflow.ellipsis),
        const SizedBox(height: 12),
        Opacity(
          opacity: occupe ? 0.5 : 1,
          child: Row(children: [
            Expanded(child: _bouton('Valider', occupe ? null : () => _decider(c, true))),
            const SizedBox(width: 12),
            Expanded(child: _bouton('Refuser', occupe ? null : () => _decider(c, false), vert: false)),
          ]),
        ),
      ]),
    );
  }

  Widget _pastille(bool autorise, bool fem) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: autorise ? kV : const Color(0xFFFFF8E8),
          borderRadius: BorderRadius.circular(99),
          border: autorise ? null : Border.all(color: const Color(0xFFD9B25A), width: 1.2),
        ),
        child: Text(autorise ? (fem ? 'Autorisée' : 'Autorisé') : 'En attente', style: texte(12, c: autorise ? kN : const Color(0xFF7A5A12), w: FontWeight.w700)),
      );

  Widget _equipe(List<Map> eq) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: kT, width: 1.5)),
        child: Column(children: [
          if (eq.isEmpty) Padding(padding: const EdgeInsets.symmetric(vertical: 14), child: Text('Personne d’autre sur le compte pour le moment.', style: texte(13, c: kG))),
          for (var i = 0; i < eq.length; i++)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 11),
              decoration: BoxDecoration(border: i == 0 ? null : const Border(top: BorderSide(color: kT, width: 1))),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${eq[i]['nom'] ?? ''}', style: texte(14, w: FontWeight.w700)),
                    Text('${eq[i]['roleLib'] ?? ''}', style: texte(12, c: kG)),
                  ]),
                ),
                _pastille(eq[i]['etat'] == 'autorise', eq[i]['fem'] == true),
              ]),
            ),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final aValider = (d?['aValider'] as List? ?? const []).whereType<Map>().toList();
    final eq = (d?['equipe'] as List? ?? const []).whereType<Map>().toList();
    final plafond = (d?['plafond'] is num) ? (d!['plafond'] as num).round() : 1000;
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: const Haut(retour: true, panier: false),
      body: Column(children: [
        Container(height: 1.5, color: kV),
        Expanded(
          child: !charge
              ? const Center(child: CircularProgressIndicator(color: kN))
              : d == null
                  ? Padding(padding: const EdgeInsets.all(24), child: Center(child: Text(erreur, style: texte(14.5, c: kG), textAlign: TextAlign.center)))
                  : RefreshIndicator(
                      onRefresh: () => _charger(silencieux: true),
                      child: ListView(padding: const EdgeInsets.fromLTRB(18, 16, 18, 40), children: [
                        _titre('À valider', aValider.length),
                        if (aValider.isEmpty) Padding(padding: const EdgeInsets.only(bottom: 10), child: Text('Aucune commande à valider pour le moment.', style: texte(13.5, c: kG))) else for (final c in aValider) _commande(c),
                        Text('Au-delà de ${plafond.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ' ')} € TTC, l’atelier valide aussi la commande.', style: texte(12, c: kG).copyWith(height: 1.4)),
                        const SizedBox(height: 22),
                        _titre('Mon équipe'),
                        _equipe(eq),
                      ]),
                    ),
        ),
      ]),
    );
  }
}


// ================================================================ Collaborateur (maquette validée le 15/12/2026)
// La commande prête avec son QR code (obligatoire au retrait : il signe la remise au nom du collaborateur), puis mes commandes.

class CollaborateurEcran extends StatefulWidget {
  const CollaborateurEcran({super.key});
  @override
  State<CollaborateurEcran> createState() => _CollaborateurEcranState();
}

class _CollaborateurEcranState extends State<CollaborateurEcran> {
  Map? d;
  String erreur = '';
  bool charge = false;

  @override
  void initState() {
    super.initState();
    _charger();
  }

  Future<void> _charger({bool silencieux = false}) async {
    final r = await Api.get('/api/compte/differe/mes-commandes', silencieux: silencieux);
    if (!mounted) return;
    setState(() {
      charge = true;
      d = r.ok ? r.m : null;
      erreur = r.ok ? '' : (r.statut == 0 ? r.erreur : '${r.m['erreur'] ?? 'Indisponible pour le moment.'}');
    });
  }

  Widget _titre(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(children: [
          Transform(transform: Matrix4.skewX(-0.25), alignment: Alignment.center, child: Container(width: 5, height: 18, decoration: BoxDecoration(color: kV, borderRadius: BorderRadius.circular(2)))),
          const SizedBox(width: 9),
          Expanded(child: Text(t, style: titre(17))),
        ]),
      );

  Widget _prete(Map c) {
    final lib = '${c['libelle'] ?? ''}'.trim();
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: kN, width: 2)),
      child: Column(children: [
        Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4), decoration: BoxDecoration(color: kN, borderRadius: BorderRadius.circular(8)), child: Text('QR CODE OBLIGATOIRE', style: texte(11.5, c: kV, w: FontWeight.w800).copyWith(letterSpacing: 0.4))),
        const SizedBox(height: 8),
        Text('${c['ref'] ?? ''}${lib.isEmpty ? '' : ' · $lib'}', style: titre(15.5), textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis),
        const SizedBox(height: 2),
        Text('À présenter au retrait ou à la livraison', style: texte(12.5, c: kG), textAlign: TextAlign.center),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: kN, width: 1.5)),
          child: QrImageView(data: '${c['qr'] ?? ''}', size: 172, padding: EdgeInsets.zero, eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.square, color: kN), dataModuleStyle: const QrDataModuleStyle(dataModuleShape: QrDataModuleShape.square, color: kN)),
        ),
        const SizedBox(height: 12),
        Text.rich(
          TextSpan(style: texte(12.5).copyWith(height: 1.5), children: [
            const TextSpan(text: 'Il signe la commande au nom de '),
            TextSpan(text: '${d?['moi'] ?? ''}', style: texte(12.5, w: FontWeight.w700)),
            const TextSpan(text: '.\nSans lui, elle ne peut pas être remise.'),
          ]),
          textAlign: TextAlign.center,
        ),
      ]),
    );
  }

  Widget _pastille(Map c) {
    final e = '${c['etat'] ?? ''}';
    String t;
    Color fond = Colors.white, bord = kT, ecrit = kG;
    switch (e) {
      case 'a_valider':
        t = 'À valider';
        fond = const Color(0xFFFFF8E8);
        bord = const Color(0xFFD9B25A);
        ecrit = const Color(0xFF7A5A12);
        break;
      case 'atelier':   // plafond du mois dépassé : l'atelier valide (maquette F du 15/12/2026)
        t = 'Validation atelier';
        fond = const Color(0xFFFFF8E8);
        bord = const Color(0xFFD9B25A);
        ecrit = const Color(0xFF7A5A12);
        break;
      case 'refusee':
        t = 'Refusée';
        fond = const Color(0xFFFDECEC);
        bord = kRougeTxt;
        ecrit = kRougeTxt;
        break;
      case 'prete':
        t = 'Prête';
        fond = kN;
        bord = kN;
        ecrit = kV;
        break;
      case 'retiree':
        final j = DateTime.tryParse('${c['retireLe'] ?? ''}')?.toLocal();
        t = j == null ? 'Retirée' : 'Retirée ${j.day.toString().padLeft(2, '0')}/${j.month.toString().padLeft(2, '0')}';
        fond = kV;
        bord = kV;
        ecrit = kN;
        break;
      default:
        t = 'En préparation';
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
      decoration: BoxDecoration(color: fond, borderRadius: BorderRadius.circular(99), border: Border.all(color: bord, width: 1.2)),
      child: Text(t, style: texte(12, c: ecrit, w: FontWeight.w700)),
    );
  }

  Widget _liste(List<Map> cs) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: kT, width: 1.5)),
        child: Column(children: [
          if (cs.isEmpty) Padding(padding: const EdgeInsets.symmetric(vertical: 14), child: Text('Aucune commande sur le compte différé pour le moment.', style: texte(13, c: kG))),
          for (var i = 0; i < cs.length; i++)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 11),
              decoration: BoxDecoration(border: i == 0 ? null : const Border(top: BorderSide(color: kT, width: 1))),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${cs[i]['ref'] ?? ''}', style: texte(14, w: FontWeight.w700)),
                    Text([_jourHeure(cs[i]['le']).split(' · ').first, '${cs[i]['libelle'] ?? ''}'.trim()].where((x) => x.isNotEmpty).join(' · '), style: texte(12, c: kG), maxLines: 1, overflow: TextOverflow.ellipsis),
                  ]),
                ),
                const SizedBox(width: 8),
                _pastille(cs[i]),
              ]),
            ),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final pretes = (d?['pretes'] as List? ?? const []).whereType<Map>().toList();
    final cs = (d?['commandes'] as List? ?? const []).whereType<Map>().where((c) => c['etat'] != 'prete').toList();
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: const Haut(retour: true, panier: false),
      body: Column(children: [
        Container(height: 1.5, color: kV),
        Expanded(
          child: !charge
              ? const Center(child: CircularProgressIndicator(color: kN))
              : d == null
                  ? Padding(padding: const EdgeInsets.all(24), child: Center(child: Text(erreur, style: texte(14.5, c: kG), textAlign: TextAlign.center)))
                  : RefreshIndicator(
                      onRefresh: () => _charger(silencieux: true),
                      child: ListView(padding: const EdgeInsets.fromLTRB(18, 16, 18, 40), children: [
                        if (pretes.isNotEmpty) ...[_titre(pretes.length > 1 ? 'Mes commandes sont prêtes' : 'Ma commande est prête'), for (final c in pretes) _prete(c), const SizedBox(height: 8)],
                        _titre('Mes commandes'),
                        _liste(cs),
                      ]),
                    ),
        ),
      ]),
    );
  }
}

// ------------------------------------------------------------ Proposition à l'ouverture de l'appli (maquette H validée le 15/12/2026)

/// « Plus tard » : la fenêtre revient à la prochaine ouverture de l'appli (rien n'est gardé sur le téléphone)
bool _plusTard = false;

/// Pastille noire « PROS » au texte vert (en-tête et fenêtre)
class PastillePros extends StatelessWidget {
  final bool entoure;
  const PastillePros({super.key, this.entoure = false});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(color: kN, borderRadius: BorderRadius.circular(8), border: entoure ? Border.all(color: kV, width: 2) : null),
        child: Text('PROS', style: titre(12.5, c: kV).copyWith(fontWeight: FontWeight.w800, letterSpacing: 1.2)),
      );
}

/// Appui sur le badge PROS : Mon compte différé (ou la charte si elle n'est pas signée) ; sans compte différé, Mon compte
Future<void> ouvrirPros(BuildContext context) async {
  final x = await lireDiffere();
  if (!context.mounted) return;
  if (x != null) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => CharteEcran(donnees: x)));
  } else {
    etat.aller(4);
    Navigator.of(context).popUntil((r) => r.isFirst);
  }
}

/// Au lancement, pour le trésorier, le comptable ou le gestionnaire d'un compte à qui l'atelier propose le compte différé
Future<void> proposerDiffere(BuildContext context) async {
  if (_plusTard || !Api.connecte) return;
  final d = await lireDiffere();
  if (d == null || d['proposer'] != true || !context.mounted) return;
  final oui = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    barrierColor: const Color(0x8C0D0F0D),
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (_) => _Proposition(d),
  );
  if (oui == null) _plusTard = true;
  if (oui == true && context.mounted) {
    final d2 = await lireDiffere();
    if (context.mounted) Navigator.of(context).push(MaterialPageRoute(builder: (_) => CharteEcran(donnees: d2)));
  }
}

class _Proposition extends StatefulWidget {
  final Map d;
  const _Proposition(this.d);
  @override
  State<_Proposition> createState() => _PropositionState();
}

class _PropositionState extends State<_Proposition> {
  bool envoi = false, note = false;
  String erreur = '';

  Future<void> _repondre(String r) async {
    setState(() {
      envoi = true;
      erreur = '';
    });
    final x = await Api.post('/api/compte/differe/reponse', {'reponse': r});
    if (!mounted) return;
    if (!x.ok) {
      setState(() {
        envoi = false;
        erreur = '${x.m['erreur'] ?? 'Réponse non enregistrée, réessayez.'}';
      });
      return;
    }
    if (r == 'oui') {
      Navigator.pop(context, true);
    } else {
      setState(() => note = true);
    }
  }

  Widget _titre(String t) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
            padding: const EdgeInsets.only(top: 3),
            child: Transform(transform: Matrix4.skewX(-0.25), alignment: Alignment.center, child: Container(width: 6, height: 24, decoration: BoxDecoration(color: kV, borderRadius: BorderRadius.circular(2))))),
        const SizedBox(width: 12),
        Expanded(child: Text(t, style: titre(22).copyWith(fontWeight: FontWeight.w800))),
      ]);

  Widget _note(List<InlineSpan> s) => Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        decoration: BoxDecoration(color: kD, borderRadius: BorderRadius.circular(14), border: Border.all(color: kV, width: 1.5)),
        child: Text.rich(TextSpan(children: s), style: texte(13, c: _kGrisTxt).copyWith(height: 1.5)),
      );

  Widget _bouton(String t, VoidCallback? f, {bool vert = true}) => GestureDetector(
        onTap: envoi ? null : f,
        child: Container(
          height: 46,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: vert ? kV : Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: kN, width: 1.5)),
          child: Text(t, style: titre(15).copyWith(fontWeight: FontWeight.w800)),
        ),
      );

  Widget _point(List<InlineSpan> s) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(color: kV, shape: BoxShape.circle, border: Border.all(color: kN, width: 1.5)),
              child: const Icon(Icons.check, size: 14, color: kN)),
          const SizedBox(width: 12),
          Expanded(child: Text.rich(TextSpan(children: s), style: texte(14).copyWith(height: 1.45))),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    const b = TextStyle(fontWeight: FontWeight.w700);
    final nomCompte = '${(widget.d['compte'] as Map?)?['nom'] ?? ''}';
    final List<Widget> corps = note
        ? [
            _titre('C’est noté'),
            const SizedBox(height: 10),
            Text.rich(const TextSpan(children: [TextSpan(text: 'Vous continuez à '), TextSpan(text: 'payer à la commande', style: b), TextSpan(text: ', comme aujourd’hui.')]), style: texte(15).copyWith(height: 1.5)),
            const SizedBox(height: 16),
            _note(const [
              TextSpan(text: 'Vous changez d’avis ? Appelez l’atelier au '),
              TextSpan(text: '02 59 15 42 75', style: TextStyle(fontWeight: FontWeight.w700, color: kN)),
              TextSpan(text: ' : nous vous proposerons à nouveau le compte différé.'),
            ]),
            const SizedBox(height: 16),
            _bouton('J’ai compris', () => Navigator.pop(context, false)),
          ]
        : [
            _titre('Voulez-vous ouvrir un compte différé ?'),
            const SizedBox(height: 4),
            Text.rich(TextSpan(children: [const TextSpan(text: 'Pour '), TextSpan(text: nomCompte, style: const TextStyle(fontWeight: FontWeight.w700, color: kN)), const TextSpan(text: ' · à partir du 1er janvier 2027')]),
                style: texte(13.5, c: kG)),
            const SizedBox(height: 16),
            _point(const [TextSpan(text: 'Vous commandez maintenant, vous payez '), TextSpan(text: 'une fois par mois', style: b), TextSpan(text: ', à la facture.')]),
            _point(const [TextSpan(text: 'Remise différée', style: b), TextSpan(text: ' sur chaque facture du mois : 15 % pour les associations, 10 % pour les pros et administrations.')]),
            _point(const [TextSpan(text: 'Plafond de '), TextSpan(text: '1 000 € TTC', style: b), TextSpan(text: ' de commandes par mois.')]),
            _point(const [TextSpan(text: 'Facture le 1er du mois, à payer '), TextSpan(text: 'jusqu’au 3 inclus', style: b), TextSpan(text: ', par carte ou virement.')]),
            const SizedBox(height: 4),
            _note(const [
              TextSpan(text: 'Si vous dites oui, chaque personne du compte lit et signe la '),
              TextSpan(text: 'charte 2027', style: TextStyle(fontWeight: FontWeight.w700, color: kN)),
              TextSpan(text: '. L’accès s’ouvre quand l’atelier a validé.'),
            ]),
            const SizedBox(height: 14),
            _bouton('Oui, ouvrir mon compte différé', () => _repondre('oui')),
            const SizedBox(height: 8),
            _bouton('Non, je paie à la commande', () => _repondre('non'), vert: false),
            if (erreur.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(erreur, style: texte(12.5, c: kRouge))),
            const SizedBox(height: 4),
            Center(
              child: TextButton(
                onPressed: envoi ? null : () => Navigator.pop(context),
                child: Text('Plus tard', style: texte(14, c: kG, w: FontWeight.w600).copyWith(decoration: TextDecoration.underline, decorationColor: kG)),
              ),
            ),
          ];
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 20, 18, 12),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const PastillePros(),
          const SizedBox(height: 14),
          ...corps,
        ]),
      ),
    );
  }
}

// ------------------------------------------------------------ Compte suspendu (maquette K validée le 15/12/2026)
const kRougeRetard = Color(0xFFB3261E);

class BandeauSuspendu extends StatelessWidget {
  final String texteB;
  const BandeauSuspendu(this.texteB, {super.key});
  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        decoration: BoxDecoration(color: const Color(0xFFFFF1F0), borderRadius: BorderRadius.circular(14), border: Border.all(color: kRougeRetard, width: 1.5)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Compte différé suspendu', style: titre(15, c: kRougeRetard).copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 3),
          Text(texteB, style: texte(13, c: const Color(0xFF5C1410)).copyWith(height: 1.5)),
        ]),
      );
}
