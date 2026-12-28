import 'tutoriel.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'api.dart';
import 'theme.dart';
import 'etat.dart';
import 'commun.dart';
import 'documents.dart';
import 'compte_ecrans.dart';
import 'connexion.dart';
import 'differe.dart';
import 'ce_que_je_dois.dart';

class Compte extends StatefulWidget {
  const Compte({super.key});
  @override
  State<Compte> createState() => _CompteState();
}

class _CompteState extends State<Compte> {
  Map? differe;   // place de la personne dans un compte différé (charte 2027), sinon null

  @override
  void initState() {
    super.initState();
    etat.charger();
    Compteurs.i.charger();
    _differe();
  }

  Future<void> _differe() async {
    final x = await lireDiffere();
    if (mounted) setState(() => differe = x);
  }

  // Maquette 2.2-M : rangée de la liste (dans une carte blanche)
  Widget _rangee(String t, VoidCallback onTap, {bool bas = false, Color c = kN}) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(4, 15, 0, 15),
          decoration: BoxDecoration(border: bas ? const Border(bottom: BorderSide(color: Color(0xFFEEF1EB), width: 1.5)) : null),
          child: Row(children: [Expanded(child: Text(t, style: texte(15, c: c, w: FontWeight.w700))), const Icon(Icons.chevron_right, color: Color(0xFF9AA394))]),
        ),
      );

  // Maquette 2.2-M : tuile blanche, icône sur pastille vert pâle
  Widget _doc(IconData i, String t, String s, int n, VoidCallback onTap) => GestureDetector(
        onTap: onTap,
        child: Stack(clipBehavior: Clip.none, children: [
          Container(
            height: 112,
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(12, 12, 8, 12),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: kBordM, width: 1.5)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(width: 34, height: 34, decoration: BoxDecoration(color: const Color(0xFFF1FFE5), borderRadius: BorderRadius.circular(10)), child: Icon(i, size: 20, color: kN)),
              const Spacer(),
              Text(t, style: titre(15)),
              Text(s, style: texte(12, c: kG), maxLines: 1, overflow: TextOverflow.ellipsis),
            ]),
          ),
          if (n > 0)
            Positioned(
              right: -6,
              top: -8,
              child: Container(
                width: 24,
                height: 24,
                alignment: Alignment.center,
                decoration: const BoxDecoration(color: kV, shape: BoxShape.circle),
                child: Text('$n', style: titre(13)),
              ),
            ),
        ]),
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
              ]),
            ));
          }
          final cli = p['numero'] is num ? 'CLI-${(p['numero'] as num).toInt().toString().padLeft(4, '0')}' : '';
          final achats = etat.achats;
          final prenom = '${p['prenom'] ?? ''}'.trim().isNotEmpty ? '${p['prenom']}'.trim() : '${p['nom'] ?? ''}'.trim().split(' ').first;
          const paliers = [(50.0, 2), (100.0, 5), (200.0, 10)];
          final prochain = paliers.where((x) => achats < x.$1).firstOrNull;
          final nom = '${p['prenom'] ?? ''} ${p['nomFamille'] ?? ''}'.trim().isNotEmpty ? '${p['prenom'] ?? ''} ${p['nomFamille'] ?? ''}'.trim() : '${p['nom'] ?? ''}'.trim();
          final initiale = (prenom.isNotEmpty ? prenom : nom).isNotEmpty ? (prenom.isNotEmpty ? prenom : nom).substring(0, 1).toUpperCase() : '?';
          // Maquette 2.2-M (24/12/2026) : en-tête des parcours, fond gris clair, cartes blanches
          return ColoredBox(
            color: kFondM,
            child: Column(children: [
              EnteteM('Mon compte', nom, retour: false, ligne: true),
              Expanded(
                child: ListenableBuilder(
                  listenable: Compteurs.i,
                  builder: (_, __) => ListView(padding: const EdgeInsets.fromLTRB(14, 12, 14, 100), children: [
                    CarteM(
                      child: Row(children: [
                        Container(width: 44, height: 44, alignment: Alignment.center, decoration: const BoxDecoration(color: kV, shape: BoxShape.circle), child: Text(initiale, style: titre(18))),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(prenom.isEmpty ? 'Bonjour' : 'Bonjour $prenom', style: titre(17)),
                            Text([if (cli.isNotEmpty) cli, (p['type'] ?? 'particulier') == 'particulier' ? 'client particulier' : 'client professionnel'].join(' · '), style: texte(12.5, c: kG)),
                          ]),
                        ),
                      ]),
                    ),
                    Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                      decoration: BoxDecoration(color: const Color(0xFFF1FFE5), borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFBDF59A), width: 1.5)),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('MA CAGNOTTE D’IMPRESSION', style: texte(11, c: const Color(0xFF3E9A0B), w: FontWeight.w800).copyWith(letterSpacing: 1)),
                        Text(euros(etat.credit), style: titre(26)),
                        Text('à utiliser sur votre prochaine commande', style: texte(12.5, c: const Color(0xFF3E5A2B))),
                      ]),
                    ),
                    // Remise 2027 des comptes pros, associations et administrations (comme sur le site) : à la place de la carte de fidélité
                    if ((p['type'] ?? 'particulier') != 'particulier')
                      CarteM(
                        t: p['type'] == 'association' ? 'Carte Association' : p['type'] == 'administration' ? 'Carte Administration' : 'Carte Pro',
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text.rich(TextSpan(children: [
                            TextSpan(text: p['type'] == 'association' ? '−15 %' : '−10 %', style: titre(26)),
                            TextSpan(text: '  de remise ${p['type'] == 'association' ? 'association' : p['type'] == 'administration' ? 'administration' : 'professionnelle'} en 2027', style: texte(13, c: kG)),
                          ])),
                          const SizedBox(height: 6),
                          Text('${p['enCompte'] == true ? 'Compte différé : la remise est calculée sur la facture du mois, le 1er.' : 'Remise sur toutes vos commandes (non cumulable avec une autre offre).'}\nLivraison Mondial Relay offerte dès 10 € d’achat.', style: texte(12.5, c: kG)),
                        ]),
                      ),
                    if ((p['type'] ?? 'particulier') == 'particulier')
                    CarteM(
                      t: 'Carte de fidélité',
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text.rich(TextSpan(children: [
                          TextSpan(text: euros((achats * 100).round()), style: titre(22)),
                          TextSpan(text: '  d’achats sur 200 €', style: texte(13, c: kG)),
                        ])),
                        const SizedBox(height: 10),
                        Row(children: [
                          for (final (k, x) in paliers.indexed) ...[
                            if (k > 0) const SizedBox(width: 6),
                            Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(99),
                                  child: LinearProgressIndicator(
                                      value: ((achats - (k == 0 ? 0 : paliers[k - 1].$1)) / (x.$1 - (k == 0 ? 0 : paliers[k - 1].$1))).clamp(0.0, 1.0).toDouble(),
                                      minHeight: 6,
                                      backgroundColor: const Color(0xFFEEF1EA),
                                      valueColor: const AlwaysStoppedAnimation(kV)),
                                ),
                                const SizedBox(height: 6),
                                Text('${x.$1.toInt()} € → ${x.$2} €', style: texte(12, c: achats >= x.$1 || prochain == x ? kN : const Color(0xFF9AA394), w: FontWeight.w700)),
                              ]),
                            ),
                          ],
                        ]),
                        if (prochain != null) ...[
                          const SizedBox(height: 10),
                          Text.rich(TextSpan(style: texte(13.5), children: [
                            const TextSpan(text: 'Plus que '),
                            TextSpan(text: euros(((prochain.$1 - achats) * 100).round()), style: texte(13.5, w: FontWeight.w800)),
                            TextSpan(text: ' pour gagner ${prochain.$2} €'),
                          ])),
                        ],
                      ]),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(2, 4, 0, 10),
                      child: Row(children: [
                        Transform(transform: Matrix4.skewX(-0.24), child: Container(width: 5, height: 18, decoration: BoxDecoration(color: kV, borderRadius: BorderRadius.circular(2)))),
                        const SizedBox(width: 9),
                        Text('Mes documents', style: titre(17)),
                      ]),
                    ),
                    Row(children: [
                      Expanded(child: _doc(Icons.description_outlined, 'Devis', Compteurs.i.devis > 0 ? '${Compteurs.i.devis} à valider' : 'à valider · historique', Compteurs.i.devis, () => ouvrirMesDevis(context))),
                      const SizedBox(width: 10),
                      Expanded(child: _doc(Icons.receipt_long_outlined, 'Factures', 'à télécharger', 0, () => ouvrirMesFactures(context))),
                    ]),
                    const SizedBox(height: 10),
                    Row(children: [
                      Expanded(child: _doc(Icons.task_alt_rounded, 'Mes BAT', Compteurs.i.bats > 0 ? '${Compteurs.i.bats} à valider' : 'historique', Compteurs.i.bats, () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const MesBat())).then((_) => Compteurs.i.charger()))),
                      const SizedBox(width: 10),
                      Expanded(child: _doc(Icons.euro_rounded, 'À payer', 'acompte et reste', 0, () => ouvrirCeQueJeDois(context))),
                    ]),
                    const SizedBox(height: 12),
                    CarteM(
                      padding: const EdgeInsets.fromLTRB(12, 2, 10, 2),
                      child: Column(children: [
                        if (differe != null) _rangee('${(differe!['charte'] as Map?)?['etat'] == 'validee' ? 'Mon compte différé' : 'Charte 2027 · compte différé'}', () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => CharteEcran(donnees: differe))).then((_) => _differe()), bas: true),
                        _rangee('Mes commandes', () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const CommandesEcran())), bas: true),
                        _rangee('Mes informations', () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const InfosEcran())).then((_) => setState(() {})), bas: true),
                        _rangee('Revoir le tutoriel', () => Navigator.of(context).push(MaterialPageRoute(fullscreenDialog: true, builder: (_) => const TutorielCommande())), bas: true),
                        _rangee('Me déconnecter', _deconnexion, c: const Color(0xFFC43A3A)),
                      ]),
                    ),
                    espace(10),
                    Center(child: GestureDetector(onTap: _supprimerCompte, child: Text('Supprimer mon compte', style: texte(13.5, c: const Color(0xFFC62828), w: FontWeight.w600)))),
                  ]),
                ),
              ),
            ]),
          );
        },
      );
}
