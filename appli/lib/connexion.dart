import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'theme.dart';
import 'shell.dart';
import 'api.dart';
import 'session.dart';
import 'inscription.dart';
import 'commun.dart';
import 'turnstile.dart';

class Connexion extends StatefulWidget {
  const Connexion({super.key});
  @override
  State<Connexion> createState() => _ConnexionState();
}

class _ConnexionState extends State<Connexion> {
  final email = TextEditingController(), mdp = TextEditingController();
  bool voir = false;

  bool occupe = false;

  void _msg(String t) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

  Future<void> _connecter() async {
    if (!email.text.contains('@') || mdp.text.isEmpty) return _msg('Indiquez votre adresse e-mail et votre mot de passe.');
    final jeton = await verifierRobot(context);
    if (jeton == null) return _msg('Vérification de sécurité non validée. Réessayez.');
    setState(() => occupe = true);
    final r = await Api.post('/api/compte/connexion', {'email': email.text.trim().toLowerCase(), 'mdp': mdp.text, 'turnstile': jeton});
    if (!mounted) return;
    setState(() => occupe = false);
    if (!r.ok) return _msg(r.erreur);
    await finConnexion(context, r);
  }

  /// Identifiant « Application Web » du projet Google Cloud : le serveur vérifie le jeton avec lui
  static const _idGoogle = '86939360083-i6194d6hv9r1c8ijhjv37stnjo77ge4b.apps.googleusercontent.com';

  Future<void> _google() async {
    setState(() => occupe = true);
    try {
      final g = GoogleSignIn(scopes: const ['email'], serverClientId: _idGoogle);
      await g.signOut();
      final u = await g.signIn();
      if (u == null) {
        if (mounted) setState(() => occupe = false);
        return;
      }
      final jeton = (await u.authentication).idToken;
      if (jeton == null) throw 'pas de jeton';
      if (!mounted) return;
      final robot = await verifierRobot(context);
      if (robot == null) {
        setState(() => occupe = false);
        return _msg('Vérification de sécurité non validée. Réessayez.');
      }
      final r = await Api.post('/api/compte/google', {'credential': jeton, 'turnstile': robot});
      if (!mounted) return;
      setState(() => occupe = false);
      if (!r.ok) return _msg(r.erreur);
      if (r.m['etape'] == 'inscription') {
        Navigator.of(context).push(MaterialPageRoute(
            builder: (_) => Profil(email: '${r.m['email']}', preuve: '${r.m['preuve']}', google: true, nomInitial: '${r.m['nom'] ?? ''}')));
        return;
      }
      await finConnexion(context, r);
    } catch (e) {
      if (mounted) {
        setState(() => occupe = false);
        _msg('La connexion Google n’a pas abouti. Utilisez votre e-mail.');
      }
    }
  }

  Widget _ou() => Row(children: [
        const Expanded(child: Divider(color: kT, thickness: 1)),
        Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: Text('ou', style: texte(13, c: kG))),
        const Expanded(child: Divider(color: kT, thickness: 1)),
      ]);

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const Haut(titreTxt: 'Connexion', panier: false),
        body: SafeArea(
          child: ListView(padding: const EdgeInsets.fromLTRB(20, 18, 20, 12), children: [
            Center(child: SvgPicture.asset('assets/logo/logo-complet-noir-vert.svg', height: 44)),
            const SizedBox(height: 12),
            Center(child: Text('Bon retour !', style: titre(22))),
            const SizedBox(height: 16),
            Champ('E-mail', email, requis: true, type: TextInputType.emailAddress),
            const SizedBox(height: 14),
            Stack(alignment: Alignment.bottomRight, children: [
              Champ('Mot de passe', mdp, secret: !voir),
              Padding(
                padding: const EdgeInsets.only(right: 14, bottom: 15),
                child: GestureDetector(
                    onTap: () => setState(() => voir = !voir),
                    child: Text(voir ? 'Masquer' : 'Afficher', style: texte(12.5, c: kG, w: FontWeight.w700))),
              ),
            ]),
            const SizedBox(height: 10),
            Align(
                alignment: Alignment.centerRight,
                child: GestureDetector(
                    onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const DemandeCode(oubli: true))),
                    child: Text('Mot de passe oublié ?', style: texte(13, c: kG, w: FontWeight.w700)))),
            const SizedBox(height: 14),
            occupe ? const SizedBox(height: 54, child: Center(child: CircularProgressIndicator(color: kN))) : BoutonVert('Me connecter', _connecter),
            const SizedBox(height: 14),
            _ou(),
            const SizedBox(height: 14),
            // 2.2-Z : le « G » de Google à gauche, bord noir et ombre verte (maquette validée le 26/12/2026)
            GestureDetector(
              onTap: _google,
              child: Container(
                height: 52,
                margin: const EdgeInsets.only(right: 4, bottom: 4),
                decoration: BoxDecoration(color: Colors.white, border: Border.all(color: kN, width: 2), borderRadius: BorderRadius.circular(99), boxShadow: const [BoxShadow(color: kV, offset: Offset(4, 4))]),
                child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  SvgPicture.asset('assets/logo/google-g.svg', width: 22, height: 22),
                  const SizedBox(width: 12),
                  Text('Continuer avec Google', style: titre(15.5)),
                ]),
              ),
            ),
            const SizedBox(height: 14),
            _ou(),
            const SizedBox(height: 14),
            BoutonContour('Commander sans compte (invité)',
                () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const Visiteur()))),
            const SizedBox(height: 8),
            Text('Vous gardez le suivi de votre commande par e-mail.', textAlign: TextAlign.center, style: texte(12.5, c: kG)),
            const SizedBox(height: 18),
            GestureDetector(
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const Profil())),
              child: Text.rich(
                  TextSpan(children: [
                    TextSpan(text: 'Pas encore de compte ? ', style: texte(14)),
                    TextSpan(text: 'Créer mon compte', style: texte(14, w: FontWeight.w800)),
                  ]),
                  textAlign: TextAlign.center),
            ),
          ]),
        ),
      );
}

/// Visiteur : coordonnées saisies une seule fois, puis accès à l'appli (plus d'étape « coordonnées » à la commande)
class Visiteur extends StatefulWidget {
  const Visiteur({super.key});
  @override
  State<Visiteur> createState() => _VisiteurState();
}

class _VisiteurState extends State<Visiteur> {
  final nom = TextEditingController(), email = TextEditingController(), tel = TextEditingController();
  String? erreur;
  bool occupe = false;

  Future<void> _acces() async {
    if (!email.text.contains('@') || !email.text.contains('.')) {
      setState(() => erreur = 'Votre e-mail est obligatoire pour recevoir la confirmation.');
      return;
    }
    if (tel.text.replaceAll(RegExp(r'\D'), '').length < 9) {
      setState(() => erreur = 'Votre numéro de téléphone est obligatoire pour retirer ou recevoir votre commande.');
      return;
    }
    if (['0612345678', '0601020304', '0600000000', '0123456789'].contains(tel.text.replaceAll(RegExp(r'\D'), ''))) {
      setState(() => erreur = 'Numéro de téléphone invalide.');
      return;
    }
    final p = await SharedPreferences.getInstance();
    await p.setBool('acces', true);
    await p.setString('visiteur_nom', nom.text.trim());
    await p.setString('visiteur_email', email.text.trim());
    await p.setString('visiteur_tel', tel.text.trim());
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const Coquille()), (_) => false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const Haut(titreTxt: 'Visiteur', retour: true, panier: false),
        body: SafeArea(
          child: Column(children: [
            Expanded(
              child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 8), children: [
                Text('Bienvenue !', style: titre(22)),
                const SizedBox(height: 8),
                Text('Pour commander sans compte, indiquez vos coordonnées une seule fois. ', style: texte(14, c: kG)),
                const SizedBox(height: 16),
                Champ('Nom', nom),
                const SizedBox(height: 14),
                Champ('E-mail', email, requis: true, type: TextInputType.emailAddress),
                const SizedBox(height: 14),
                Champ('Téléphone', tel, requis: true, type: TextInputType.phone),
                const SizedBox(height: 14),
                Text(erreur ?? 'Votre e-mail et votre téléphone sont obligatoires : vous recevez la confirmation et les étapes de votre commande, et l’atelier peut vous joindre.',
                    style: texte(12.5, c: erreur == null ? kG : const Color(0xFFB3261E))),
              ]),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              decoration: const BoxDecoration(border: Border(top: BorderSide(color: kT))),
              child: occupe ? const SizedBox(height: 54, child: Center(child: CircularProgressIndicator(color: kN))) : BoutonVert('Accéder à l’appli', _acces),
            ),
          ]),
        ),
      );
}
