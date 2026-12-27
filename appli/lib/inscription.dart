import 'package:flutter/material.dart';
import 'api.dart';
import 'theme.dart';
import 'commun.dart';
import 'session.dart';
import 'turnstile.dart';

Widget _pied(String t, VoidCallback? onTap, {bool occupe = false}) => Builder(
      builder: (context) => Container(
        padding: EdgeInsets.fromLTRB(16, 12, 16, 16 + MediaQuery.of(context).padding.bottom),
        decoration: const BoxDecoration(color: Colors.white, border: Border(top: BorderSide(color: kT))),
        child: occupe ? const SizedBox(height: 54, child: Center(child: CircularProgressIndicator(color: kN))) : BoutonVert(t, onTap ?? () {}),
      ),
    );

void _msg(BuildContext c, String t) => ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(t)));

/// « Mot de passe oublié » : l'e-mail, puis un lien reçu par e-mail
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
    final jeton = await verifierRobot(context);
    if (jeton == null) return _msg(context, 'Vérification de sécurité non validée. Réessayez.');
    if (!mounted) return;
    final r = await Api.post('/api/compte/mdp-oublie', {'email': e, 'turnstile': jeton});
    if (!mounted) return;
    setState(() => occupe = false);
    if (!r.ok) return _msg(context, r.erreur);
    Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => MailEnvoye(titreTxt: 'Vérifiez votre boîte mail', texteTxt: 'Si un compte existe avec $e, un lien pour choisir un nouveau mot de passe vient d’être envoyé. Il est valable 30 minutes.')));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: Haut(titreTxt: widget.oubli ? 'Mot de passe oublié' : 'Créer mon compte', retour: true, panier: false),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          Text(widget.oubli ? 'Mot de passe oublié ?' : 'Créer mon compte', style: titre(22)),
          espace(8),
          Text(widget.oubli ? 'Indiquez votre e-mail : nous vous envoyons un lien pour choisir un nouveau mot de passe.' : 'Indiquez votre e-mail.', style: texte(14, c: kG)),
          espace(16),
          Champ('E-mail', email, requis: true, type: TextInputType.emailAddress),
        ]),
        bottomNavigationBar: _pied('Recevoir le lien', _envoyer, occupe: occupe),
      );
}

/// Message « e-mail envoyé » (confirmation de création ou lien de mot de passe)
class MailEnvoye extends StatelessWidget {
  final String titreTxt, texteTxt;
  const MailEnvoye({super.key, required this.titreTxt, required this.texteTxt});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const Haut(titreTxt: 'E-mail envoyé', retour: true, panier: false),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          espace(20),
          const Center(child: Icon(Icons.mark_email_read_outlined, size: 56, color: kN)),
          espace(14),
          Text(titreTxt, textAlign: TextAlign.center, style: titre(22)),
          espace(10),
          Text(texteTxt, textAlign: TextAlign.center, style: texte(14, c: kG)),
          espace(10),
          Text('Pensez à regarder vos courriers indésirables.', textAlign: TextAlign.center, style: texte(12.5, c: kG)),
        ]),
        bottomNavigationBar: _pied('Retour à la connexion', () => Navigator.of(context).popUntil((r) => r.isFirst)),
      );
}

/// 3/3 : profil, mot de passe, conditions
class Profil extends StatefulWidget {
  final String email, preuve, nomInitial;
  final bool google;
  final Map<String, dynamic>? asso; // mailing « Associations 2027 » : coordonnées déjà connues de l'association
  const Profil({super.key, this.email = '', this.preuve = '', this.google = false, this.nomInitial = '', this.asso});
  @override
  State<Profil> createState() => _ProfilState();
}

class _ProfilState extends State<Profil> {
  static const types = ['particulier', 'professionnel', 'association', 'administration'];
  int type = 0;
  final mail = TextEditingController(), nom = TextEditingController(), tel = TextEditingController(), mdp = TextEditingController(), structure = TextEditingController(), siret = TextEditingController();
  bool offres = false, cgv = false, occupe = false, voir = false;

  @override
  void initState() {
    super.initState();
    nom.text = widget.nomInitial;
    mail.text = widget.email;
    final a = widget.asso;
    if (a != null) {
      type = 2;
      structure.text = '${a['nom'] ?? ''}';
      if (mail.text.isEmpty) mail.text = '${a['email'] ?? ''}';
      tel.text = '${a['tel'] ?? ''}';
    }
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
    if (tel.text.replaceAll(RegExp(r'\D'), '').length < 9) return _msg(context, 'Indiquez un numéro de téléphone valide.');
    if (!cgv) return _msg(context, 'Cochez la case d’acceptation des conditions.');
    final em = mail.text.trim().toLowerCase();
    if (!widget.google && (!em.contains('@') || !em.contains('.'))) return _msg(context, 'Adresse e-mail invalide.');
    String jeton = '';
    if (!widget.google) {
      final j = await verifierRobot(context);
      if (j == null) return _msg(context, 'Vérification de sécurité non validée. Réessayez.');
      jeton = j;
    }
    if (!mounted) return;
    setState(() => occupe = true);
    final r = await Api.post(widget.google ? '/api/compte/inscription' : '/api/compte/inscrire', {
      if (!widget.google) 'turnstile': jeton,
      if (widget.google) 'preuve': widget.preuve else 'email': em,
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
    if (!widget.google) {
      Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => MailEnvoye(titreTxt: 'Confirmez votre e-mail', texteTxt: 'Nous venons d’envoyer un lien à $em. Cliquez dessus pour activer votre compte : il est valable 48 heures.')));
      return;
    }
    await finConnexion(context, r);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const Haut(titreTxt: 'Créer mon compte', retour: true, panier: false),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          Text(widget.asso != null ? 'Bienvenue !' : 'Mon profil', style: titre(22)),
          espace(14),
          if (widget.asso != null) ...[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: const Color(0xFFF1FFE5), borderRadius: BorderRadius.circular(12), border: Border.all(color: kN, width: 1.5)),
              child: Text('${widget.asso!['nom']} : vos coordonnées vous attendaient. Remise de 15 % sur toutes vos commandes en 2027.', style: texte(13.5, w: FontWeight.w600)),
            ),
            espace(14),
          ],
          Seg('Vous êtes', const ['Particulier', 'Pro', 'Asso', 'Admin.'], type, (i) => setState(() => type = i)),
          espace(14),
          Champ('Prénom et nom', nom),
          espace(14),
          if (!widget.google) ...[
            Champ('E-mail', mail, requis: true, type: TextInputType.emailAddress),
            espace(14),
          ],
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
