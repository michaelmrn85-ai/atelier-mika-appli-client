import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'api.dart';
import 'theme.dart';
import 'etat.dart';
import 'commun.dart';
import 'factures.dart';
import 'compte_ecrans.dart';
import 'connexion.dart';
import 'infos.dart';

class Compte extends StatefulWidget {
  const Compte({super.key});
  @override
  State<Compte> createState() => _CompteState();
}

class _CompteState extends State<Compte> {
  @override
  void initState() {
    super.initState();
    etat.charger();
  }

  Widget _rond(bool plein) => Container(
      width: 30,
      height: 30,
      decoration: BoxDecoration(color: plein ? kV : null, shape: BoxShape.circle, border: Border.all(color: plein ? kV : const Color(0xFF4A514A), width: 2)));

  Widget _ligne(String t, String s, VoidCallback? onTap) => Padding(
        padding: const EdgeInsets.only(top: 12),
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            decoration: BoxDecoration(border: Border.all(color: kT, width: 1.5), borderRadius: BorderRadius.circular(18)),
            child: Row(children: [
              Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(t, style: titre(16)),
                const SizedBox(height: 3),
                Text(s, style: texte(13, c: kG)),
              ])),
              if (onTap != null) const Icon(Icons.chevron_right, color: kG, size: 20),
            ]),
          ),
        ),
      );

  Widget _rangee(String t, VoidCallback onTap, {bool bas = false}) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(border: bas ? const Border(bottom: BorderSide(color: Color(0xFFDFE4DB))) : null),
          child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Text(t, style: texte(14, w: FontWeight.w600)), Text('›', style: texte(14, w: FontWeight.w600))]),
        ),
      );

  Future<void> _deconnexion() async {
    await Api.post('/api/compte/deconnexion', {});
    await Api.oublier();
    final p = await SharedPreferences.getInstance();
    await p.setBool('acces', false);
    etat.profil = null;
    etat.credit = 0;
    etat.points = 0;
    etat.achats = 0;
    etat.factures = [];
    etat.commandesWeb = [];
    etat.commande = null;
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const Connexion()), (_) => false);
  }

  /// Suppression du compte (exigée par Google Play) : confirmation, puis effacement côté serveur
  Future<void> _supprimerCompte() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Supprimer mon compte ?', style: titre(17)),
        content: const Text('Votre compte, votre carte de fidélité et votre cagnotte d’impression seront effacés. Les factures déjà émises sont conservées par l’atelier, comme la loi l’impose. Cette action est définitive.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Annuler')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Supprimer', style: TextStyle(color: Color(0xFFB91C1C)))),
        ],
      ),
    );
    if (ok != true) return;
    final r = await Api.post('/api/compte/supprimer', {});
    if (!mounted) return;
    if (!r.ok) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(r.erreur)));
      return;
    }
    await _deconnexion();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: etat,
        builder: (_, __) {
          final p = etat.profil;
          if (p == null) {
            return SingleChildScrollView(
                child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.center, children: [
                const SizedBox(height: 24),
                const Icon(Icons.person_outline, size: 48, color: kG),
                espace(12),
                Text('Connectez-vous pour retrouver votre cagnotte d’impression, votre carte de fidélité et vos factures.', textAlign: TextAlign.center, style: texte(14.5, c: kG)),
                espace(16),
                SizedBox(
                    width: 240,
                    child: BoutonVert('Me connecter', () => Navigator.of(context).pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const Connexion()), (_) => false))),
                if (enqueteOuverte()) ...[
                  espace(12),
                  SizedBox(width: 240, child: BoutonContour('Donner mon avis', () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const EnqueteEcran())), noir: true)),
                ],
                espace(12),
                const BlocInfos(),
              ]),
            ));
          }
          final cli = p['numero'] is num ? 'CLI-${(p['numero'] as num).toInt().toString().padLeft(4, '0')}' : '';
          final achats = etat.achats;
          final barre = (achats / 200).clamp(0.0, 1.0).toDouble();
          return Column(children: [
            Container(
              width: double.infinity,
              padding: EdgeInsets.fromLTRB(18, 16 + MediaQuery.of(context).padding.top, 18, 16),
              decoration: const BoxDecoration(color: kN, border: Border(bottom: BorderSide(color: kV, width: 5))),
              child: Row(children: [
                Container(
                  width: 34,
                  height: 34,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(9), border: Border.all(color: Colors.white, width: 2)),
                  child: Text.rich(TextSpan(children: [TextSpan(text: 'M', style: titre(20, c: Colors.white)), TextSpan(text: '.', style: titre(20, c: kV))])),
                ),
                const SizedBox(width: 12),
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Mon compte', style: titre(18, c: Colors.white)),
                  if (cli.isNotEmpty) Text('Numéro client $cli', style: texte(12, c: const Color(0xFFC9D2C4), w: FontWeight.w500)),
                ]),
              ]),
            ),
            Expanded(
              child: ListView(padding: const EdgeInsets.all(16), children: [
            Container(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
              decoration: BoxDecoration(color: kN, borderRadius: BorderRadius.circular(18)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                  Text('Carte de fidélité', style: titre(17, c: kV)),
                  Text(cli, style: texte(12, c: const Color(0xFFC9D2C4), w: FontWeight.w600)),
                ]),
                const SizedBox(height: 6),
                Text.rich(TextSpan(children: [
                  TextSpan(text: euros((achats * 100).round()), style: titre(26, c: Colors.white)),
                  TextSpan(text: ' d’achats', style: texte(13, c: const Color(0xFFC9D2C4), w: FontWeight.w600)),
                ])),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(99),
                  child: LinearProgressIndicator(value: barre, minHeight: 10, backgroundColor: const Color(0xFF2A3027), valueColor: const AlwaysStoppedAnimation(kV)),
                ),
                const SizedBox(height: 8),
                Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                  for (final t in const ['50 € → 2 €', '100 € → 5 €', '200 € → 10 €']) Text(t, style: texte(11.5, c: const Color(0xFFC9D2C4), w: FontWeight.w600)),
                ]),
              ]),
            ),
            espace(12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: kN, width: 2)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('MA CAGNOTTE D’IMPRESSION', style: texte(12, c: kG, w: FontWeight.w700).copyWith(letterSpacing: 1.2)),
                const SizedBox(height: 4),
                Text(euros(etat.credit), style: titre(26)),
                const SizedBox(height: 2),
                Text('Déduit automatiquement de votre prochaine commande.', style: texte(12.5, c: kG)),
              ]),
            ),
            espace(12),
            Container(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: kN, width: 2)),
              child: Column(children: [
                _rangee('Mes devis', () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const MesDocuments())), bas: true),
                _rangee('Mes factures', () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const MesDocuments())), bas: true),
                _rangee('Mes commandes', () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const CommandesEcran()))),
              ]),
            ),
            _ligne('Mes informations', '${p['email'] ?? ''} · modifier', () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const InfosEcran())).then((_) => setState(() {}))),
            if (enqueteOuverte()) _ligne('Donner mon avis', 'Enquête de satisfaction pour les testeurs', () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const EnqueteEcran()))),
            const BlocInfos(),
            espace(8),
            _ligne('Me déconnecter', 'Revenir à l’écran de connexion', _deconnexion),
            _ligne('Supprimer mon compte', 'Efface votre compte et vos données (définitif)', _supprimerCompte),
              ]),
            ),
          ]);
        },
      );
}
