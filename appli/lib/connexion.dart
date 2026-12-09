import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'theme.dart';
import 'shell.dart';
import 'api.dart';
import 'session.dart';
import 'inscription.dart';
import 'commun.dart';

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
    setState(() => occupe = true);
    final r = await Api.post('/api/compte/connexion', {'email': email.text.trim().toLowerCase(), 'mdp': mdp.text});
    if (!mounted) return;
    setState(() => occupe = false);
    if (!r.ok) return _msg(r.erreur);
    await finConnexion(context, r);
  }

  /// Identifiant « Application Web » du projet Google Cloud : le serveur vérifie le jeton avec lui
  static const _idGoogle = '86939360083-i6194d6hv9r1c8ijhjv37stnjo77ge4b.apps.googleusercontent.com';

  Future<void> _google() async {
    if (occupe) return;
    setState(() => occupe = true);
    var etape = 'initialisation';
    try {
      final g = GoogleSignIn(scopes: const ['email'], serverClientId: _idGoogle);
      etape = 'déconnexion Google';
      await g.signOut();
      etape = 'sélection du compte';
      final u = await g.signIn();
      if (u == null) {
        if (mounted) setState(() => occupe = false);
        return;
      }
      etape = 'récupération du jeton';
      final jeton = (await u.authentication).idToken;
      if (jeton == null || jeton.isEmpty) {
        if (mounted) {
          setState(() => occupe = false);
          _msg('Google : jeton absent (G02). Utilisez votre e-mail.');
        }
        return;
      }
      etape = 'validation serveur';
      final r = await Api.post('/api/compte/google', {'credential': jeton});
      if (!mounted) return;
      setState(() => occupe = false);
      if (!r.ok) return _msg('Google (${r.statut}) : ${r.erreur}');
      etape = 'ouverture de session';
      if (r.m['etape'] == 'inscription') {
        Navigator.of(context).push(MaterialPageRoute(
            builder: (_) => Profil(email: '${r.m['email']}', preuve: '${r.m['preuve']}', google: true, nomInitial: '${r.m['nom'] ?? ''}')));
        return;
      }
      await finConnexion(context, r);
    } catch (e) {
      if (mounted) {
        setState(() => occupe = false);
        final code = e is PlatformException ? e.code : e.runtimeType.toString();
        final detail = e is PlatformException ? (e.message ?? '') : '';
        final statut = RegExp(r'ApiException:\s*(\d+)').firstMatch(detail)?.group(1);
        _msg('Google : $etape ($code${statut == null ? '' : ' / $statut'}). Utilisez votre e-mail.');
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
            SizedBox(
              width: double.infinity,
              height: 54,
              child: OutlinedButton(
                onPressed: occupe ? null : _google,
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFF1F1F1F),
                  backgroundColor: Colors.white,
                  side: const BorderSide(color: Color(0xFF747775)),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  SvgPicture.string(
                    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48"><path fill="#4285F4" d="M43.61 24.46c0-1.36-.12-2.66-.35-3.92H24v7.42h11a9.4 9.4 0 0 1-4.08 6.17v5.13h6.6c3.86-3.56 6.09-8.8 6.09-14.8z"/><path fill="#34A853" d="M24 44c5.51 0 10.13-1.83 13.52-4.74l-6.6-5.13c-1.83 1.23-4.17 1.96-6.92 1.96-5.33 0-9.85-3.6-11.47-8.44H5.72v5.29A20 20 0 0 0 24 44z"/><path fill="#FBBC05" d="M12.53 27.65a12.02 12.02 0 0 1 0-7.3v-5.29H5.72a20 20 0 0 0 0 17.88z"/><path fill="#EA4335" d="M24 11.91c3 0 5.69 1.03 7.81 3.06l5.86-5.86A19.63 19.63 0 0 0 24 4 20 20 0 0 0 5.72 15.06l6.81 5.29C14.15 15.51 18.67 11.91 24 11.91z"/></svg>',
                    width: 22, height: 22,
                  ),
                  const SizedBox(width: 12),
                  Text('Continuer avec Google', style: texte(15, w: FontWeight.w700)),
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
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const DemandeCode())),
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
    // L'e-mail est vérifié par un code à usage unique avant l'accès (les robots de test n'en reçoivent pas)
    setState(() {
      occupe = true;
      erreur = null;
    });
    final r = await Api.post('/api/compte/code', {'email': email.text.trim().toLowerCase()});
    if (!mounted) return;
    setState(() => occupe = false);
    if (!r.ok) {
      setState(() => erreur = r.erreur);
      return;
    }
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => CodeVisiteur(nom: nom.text.trim(), email: email.text.trim(), tel: tel.text.trim())));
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
                Text('Pour commander sans compte, indiquez vos coordonnées une seule fois. Nous envoyons un code à votre e-mail pour le vérifier.', style: texte(14, c: kG)),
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
              child: occupe ? const SizedBox(height: 54, child: Center(child: CircularProgressIndicator(color: kN))) : BoutonVert('Recevoir mon code', _acces),
            ),
          ]),
        ),
      );
}


/// Visiteur : code à 6 chiffres reçu par e-mail, puis accès à l'appli
class CodeVisiteur extends StatefulWidget {
  final String nom, email, tel;
  const CodeVisiteur({super.key, required this.nom, required this.email, required this.tel});
  @override
  State<CodeVisiteur> createState() => _CodeVisiteurState();
}

class _CodeVisiteurState extends State<CodeVisiteur> {
  final c = TextEditingController();
  bool occupe = false;

  void _msg(String t) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

  Future<void> _valider() async {
    final code = c.text.replaceAll(RegExp(r'\D'), '');
    if (code.length != 6) return _msg('Saisissez les 6 chiffres du code.');
    setState(() => occupe = true);
    final r = await Api.post('/api/compte/code/verifier', {'email': widget.email.toLowerCase(), 'code': code});
    if (!mounted) return;
    setState(() => occupe = false);
    if (!r.ok) return _msg(r.erreur);
    final p = await SharedPreferences.getInstance();
    await p.setBool('acces', true);
    await p.setString('visiteur_nom', widget.nom);
    await p.setString('visiteur_email', widget.email);
    await p.setString('visiteur_tel', widget.tel);
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const Coquille()), (_) => false);
  }

  Future<void> _renvoyer() async {
    final r = await Api.post('/api/compte/code', {'email': widget.email.toLowerCase()});
    if (mounted) _msg(r.ok ? 'Un nouveau code vous a été envoyé.' : r.erreur);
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
        bottomNavigationBar: Container(
          padding: EdgeInsets.fromLTRB(16, 12, 16, 16 + MediaQuery.of(context).padding.bottom),
          decoration: const BoxDecoration(color: Colors.white, border: Border(top: BorderSide(color: kT))),
          child: occupe ? const SizedBox(height: 54, child: Center(child: CircularProgressIndicator(color: kN))) : BoutonVert('Valider et accéder à l’appli', _valider),
        ),
      );
}
