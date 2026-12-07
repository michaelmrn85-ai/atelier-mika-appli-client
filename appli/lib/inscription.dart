import 'package:flutter/material.dart';
import 'api.dart';
import 'theme.dart';
import 'commun.dart';
import 'session.dart';

Widget _pied(String t, VoidCallback? onTap, {bool occupe = false}) => Builder(
      builder: (context) => Container(
        padding: EdgeInsets.fromLTRB(16, 12, 16, 16 + MediaQuery.of(context).padding.bottom),
        decoration: const BoxDecoration(color: Colors.white, border: Border(top: BorderSide(color: kT))),
        child: occupe ? const SizedBox(height: 54, child: Center(child: CircularProgressIndicator(color: kN))) : BoutonVert(t, onTap ?? () {}),
      ),
    );

void _msg(BuildContext c, String t) => ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(t)));

/// 1/3 (création) ou début du « mot de passe oublié » : l'e-mail, puis un code à 6 chiffres
class DemandeCode extends StatefulWidget {
  final bool oubli;
  const DemandeCode({super.key, this.oubli = false});
  @override
  State<DemandeCode> createState() => _DemandeCodeState();
}

class _DemandeCodeState extends State<DemandeCode> {
  final email = TextEditingController();
  bool occupe = false;

  Future<void> _envoyer() async {
    final e = email.text.trim().toLowerCase();
    if (!e.contains('@') || !e.contains('.')) return _msg(context, 'Adresse e-mail invalide.');
    setState(() => occupe = true);
    final r = await Api.post('/api/compte/code', {'email': e});
    if (!mounted) return;
    setState(() => occupe = false);
    if (!r.ok) return _msg(context, r.erreur);
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => SaisieCode(email: e, oubli: widget.oubli)));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: Haut(titreTxt: widget.oubli ? 'Mot de passe oublié' : 'Créer mon compte', retour: true, panier: false),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          Text(widget.oubli ? 'Mot de passe oublié ?' : 'Créer mon compte', style: titre(22)),
          espace(8),
          Text(widget.oubli ? 'Indiquez votre e-mail : nous vous envoyons un code pour choisir un nouveau mot de passe.' : 'Indiquez votre e-mail : nous vous envoyons un code pour le vérifier.', style: texte(14, c: kG)),
          espace(16),
          Champ('E-mail', email, requis: true, type: TextInputType.emailAddress),
        ]),
        bottomNavigationBar: _pied('Recevoir mon code', _envoyer, occupe: occupe),
      );
}

/// 2/3 : code reçu par e-mail
class SaisieCode extends StatefulWidget {
  final String email;
  final bool oubli;
  const SaisieCode({super.key, required this.email, required this.oubli});
  @override
  State<SaisieCode> createState() => _SaisieCodeState();
}

class _SaisieCodeState extends State<SaisieCode> {
  final c = TextEditingController();
  bool occupe = false;

  Future<void> _valider() async {
    final code = c.text.replaceAll(RegExp(r'\D'), '');
    if (code.length != 6) return _msg(context, 'Saisissez les 6 chiffres du code.');
    setState(() => occupe = true);
    final r = await Api.post('/api/compte/code/verifier', {'email': widget.email, 'code': code});
    if (!mounted) return;
    setState(() => occupe = false);
    if (!r.ok) return _msg(context, r.erreur);
    final etape = r.m['etape'];
    if (etape == 'inscription') {
      if (widget.oubli) return _msg(context, 'Aucun compte n’existe avec cette adresse. Créez votre compte.');
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => Profil(email: widget.email, preuve: '${r.m['preuve']}')));
      return;
    }
    if (widget.oubli && etape == 'connecte') {
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => const NouveauMdp()));
      return;
    }
    await finConnexion(context, r);
  }

  Future<void> _renvoyer() async {
    final r = await Api.post('/api/compte/code', {'email': widget.email});
    if (mounted) _msg(context, r.ok ? 'Un nouveau code vous a été envoyé.' : r.erreur);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const Haut(titreTxt: 'Vérifier mon e-mail', retour: true, panier: false),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          Text('Code reçu par e-mail', style: titre(22)),
          espace(8),
          Text('Saisissez le code à 6 chiffres envoyé à ${widget.email}.', style: texte(14, c: kG)),
          espace(16),
          TextField(
            controller: c,
            keyboardType: TextInputType.number,
            maxLength: 6,
            textAlign: TextAlign.center,
            style: titre(28),
            decoration: InputDecoration(
              counterText: '',
              hintText: '······',
              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: kT, width: 1.5)),
              focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: kN, width: 1.5)),
            ),
          ),
          espace(14),
          Center(child: GestureDetector(onTap: _renvoyer, child: Text('Renvoyer le code', style: texte(13.5, w: FontWeight.w700).copyWith(decoration: TextDecoration.underline)))),
          espace(8),
          Text('Le code est valable 10 minutes. Pensez à regarder vos courriers indésirables.', textAlign: TextAlign.center, style: texte(12.5, c: kG)),
        ]),
        bottomNavigationBar: _pied('Valider', _valider, occupe: occupe),
      );
}

/// 3/3 : profil, mot de passe, conditions
class Profil extends StatefulWidget {
  final String email, preuve, nomInitial;
  final bool google;
  const Profil({super.key, required this.email, required this.preuve, this.google = false, this.nomInitial = ''});
  @override
  State<Profil> createState() => _ProfilState();
}

class _ProfilState extends State<Profil> {
  static const types = ['particulier', 'professionnel', 'association', 'administration'];
  int type = 0;
  final nom = TextEditingController(), tel = TextEditingController(), mdp = TextEditingController(), structure = TextEditingController(), siret = TextEditingController();
  bool offres = false, cgv = false, occupe = false, voir = false;

  @override
  void initState() {
    super.initState();
    nom.text = widget.nomInitial;
  }

  Widget _case(bool v, String t, ValueChanged<bool> f) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => setState(() => f(!v)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
              width: 22,
              height: 22,
              margin: const EdgeInsets.only(top: 1),
              decoration: BoxDecoration(color: v ? kV : null, border: Border.all(color: kN, width: 2), borderRadius: BorderRadius.circular(6)),
              child: v ? const Icon(Icons.check, size: 16) : null),
          const SizedBox(width: 10),
          Expanded(child: Text(t, style: texte(13, c: kG))),
        ]),
      );

  Future<void> _creer() async {
    final parts = nom.text.trim().split(RegExp(r'\s+'));
    if (parts.length < 2) return _msg(context, 'Indiquez votre prénom et votre nom.');
    if (!cgv) return _msg(context, 'Cochez la case d’acceptation des conditions.');
    setState(() => occupe = true);
    final r = await Api.post('/api/compte/inscription', {
      'preuve': widget.preuve,
      'type': types[type],
      'prenom': parts.first,
      'nomFamille': parts.sublist(1).join(' '),
      'telephone': tel.text.trim(),
      if (!widget.google) 'mdp': mdp.text,
      'accepte': true,
      'marketing': offres,
      if (type > 0) 'nom': structure.text.trim(),
      if (type > 0) 'siret': siret.text.trim(),
    });
    if (!mounted) return;
    setState(() => occupe = false);
    if (!r.ok) return _msg(context, r.erreur);
    await finConnexion(context, r);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const Haut(titreTxt: 'Créer mon compte', retour: true, panier: false),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          Text('Mon profil', style: titre(22)),
          espace(14),
          Seg('Vous êtes', const ['Particulier', 'Pro', 'Asso', 'Admin.'], type, (i) => setState(() => type = i)),
          espace(14),
          Champ('Prénom et nom', nom),
          espace(14),
          Champ('Téléphone', tel, requis: true, type: TextInputType.phone),
          if (type > 0) ...[
            espace(14),
            Champ('Nom de la structure', structure),
            espace(14),
            Champ(type == 2 ? 'SIRET (facultatif)' : 'SIRET', siret, requis: type != 2, type: TextInputType.number),
          ],
          if (!widget.google) ...[
            espace(14),
            Stack(alignment: Alignment.centerRight, children: [
              Champ('Mot de passe', mdp, requis: true, secret: !voir),
              Positioned(
                  right: 14,
                  bottom: 15,
                  child: GestureDetector(onTap: () => setState(() => voir = !voir), child: Text(voir ? 'Masquer' : 'Afficher', style: texte(12.5, c: kG, w: FontWeight.w700)))),
            ]),
          ],
          espace(6),
          Text('8 caractères minimum, avec au moins une lettre et un chiffre.', style: texte(12.5, c: kG)),
          espace(14),
          _case(offres, 'Je souhaite recevoir les offres de l’atelier (facultatif).', (v) => offres = v),
          espace(10),
          _case(cgv, 'J’accepte les conditions générales de vente et la politique de confidentialité.', (v) => cgv = v),
          if (type > 0) ...[
            espace(12),
            Text('Pour un professionnel, une association ou une administration, le numéro SIRET est demandé : l’atelier complète le nom et l’adresse.', style: texte(12.5, c: kG)),
          ],
        ]),
        bottomNavigationBar: _pied('Créer mon compte', _creer, occupe: occupe),
      );
}

/// Nouveau mot de passe (après vérification du code par e-mail)
class NouveauMdp extends StatefulWidget {
  const NouveauMdp({super.key});
  @override
  State<NouveauMdp> createState() => _NouveauMdpState();
}

class _NouveauMdpState extends State<NouveauMdp> {
  final mdp = TextEditingController();
  bool occupe = false, voir = false;

  Future<void> _enregistrer() async {
    setState(() => occupe = true);
    final r = await Api.post('/api/compte/mot-de-passe', {'mdp': mdp.text});
    if (!mounted) return;
    setState(() => occupe = false);
    if (!r.ok) return _msg(context, r.erreur);
    await finConnexion(context, Rep(200, {'etape': 'connecte'}, const []));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const Haut(titreTxt: 'Nouveau mot de passe', retour: true, panier: false),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          Text('Nouveau mot de passe', style: titre(22)),
          espace(8),
          Text('Votre e-mail est vérifié. Choisissez votre nouveau mot de passe.', style: texte(14, c: kG)),
          espace(16),
          Stack(alignment: Alignment.centerRight, children: [
            Champ('Nouveau mot de passe', mdp, requis: true, secret: !voir),
            Positioned(
                right: 14,
                bottom: 15,
                child: GestureDetector(onTap: () => setState(() => voir = !voir), child: Text(voir ? 'Masquer' : 'Afficher', style: texte(12.5, c: kG, w: FontWeight.w700)))),
          ]),
          espace(6),
          Text('8 caractères minimum, avec au moins une lettre et un chiffre.', style: texte(12.5, c: kG)),
        ]),
        bottomNavigationBar: _pied('Enregistrer et me connecter', _enregistrer, occupe: occupe),
      );
}
