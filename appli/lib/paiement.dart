import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'theme.dart';
import 'etat.dart';
import 'commun.dart';
import 'confirmation.dart';

/// Étape 2 : avant le paiement. La commande est créée sur le serveur (elle arrive dans la Gestion) puis le paiement en ligne sécurisé du site s'ouvre.
class Paiement extends StatefulWidget {
  final String libelle;
  const Paiement({super.key, required this.libelle});
  @override
  State<Paiement> createState() => _PaiementState();
}

class _PaiementState extends State<Paiement> {
  final email = TextEditingController(), tel = TextEditingController(), nom = TextEditingController();
  bool occupe = false;
  String? erreur;
  bool get _coordonneesDuCompte => etat.profil != null && RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$').hasMatch(email.text.trim()) && tel.text.replaceAll(RegExp(r'\D'), '').length >= 9;
  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) => setState(() {
          final pr = etat.profil;
          email.text = pr != null ? etat.emailCommande : (p.getString('visiteur_email') ?? '');
          tel.text = etat.mobile.isNotEmpty ? etat.mobile : (pr != null ? etat.telCommande : (p.getString('visiteur_tel') ?? ''));
          nom.text = pr != null ? (pr['nom'] ?? '').toString() : (p.getString('visiteur_nom') ?? '');
        }));
  }

  Widget _lig(String a, String b, {bool gras = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Flexible(child: Text(a, style: texte(14, c: kN, w: gras ? FontWeight.w700 : FontWeight.w400))),
          Text(b, style: texte(14, c: kN, w: gras ? FontWeight.w700 : FontWeight.w400)),
        ]),
      );

  Future<void> _commander() async {
    final mail = email.text.trim();
    if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$').hasMatch(mail)) return setState(() => erreur = 'Votre e-mail est obligatoire : vous y recevez la confirmation et le BAT.');
    if (tel.text.replaceAll(RegExp(r'\D'), '').length < 9) return setState(() => erreur = 'Votre numéro de téléphone est obligatoire.');
    setState(() {
      occupe = true;
      erreur = null;
    });
    final e = await etat.valider(widget.libelle, nom: nom.text.trim(), email: mail, tel: tel.text.trim());
    if (!mounted) return;
    if (e != null) {
      setState(() {
        occupe = false;
        erreur = e;
      });
      return;
    }
    if (etat.attentePaiement && !etat.paye) {
      // commande à payer en ligne : pas de « Merci » avant le paiement
      Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const PagePaiement()));
      if (etat.urlPaiement != null) WidgetsBinding.instance.addPostFrameCallback((_) => Etat.ouvrirPaiement(etat.urlPaiement!));
      return;
    }
    Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const Confirmation()));
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: etat,
        builder: (_, __) => Scaffold(
          appBar: const Haut(titreTxt: 'Paiement', retour: true, panier: false),
          body: ListView(padding: const EdgeInsets.all(16), children: [
            const Etape(2, 'Paiement'),
            espace(14),
            Bloc(
                'Ma commande',
                Column(children: [
                  for (final l in etat.lignes)
                    Container(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: kT))),
                      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(l.titre, style: titre(14.5, c: kN)),
                          Text(l.detail, style: texte(12.5, c: kG)),
                          Text('Quantité ${l.qte} · ${euros((l.prix / l.qte).round())} TTC l’unité', style: texte(12.5, c: kG)),
                        ])),
                        Text(euros(l.prix), style: texte(14.5, c: kN, w: FontWeight.w700)),
                      ]),
                    ),
                ]),
                modifier: () => etat.aller(2)),
            espace(10),
            Bloc(etat.mode == 'atelier' ? 'Retrait à l’atelier' : etat.mode == 'livraison' ? 'Livraison par l’atelier' : 'Mondial Relay',
                Text(etat.mode == 'atelier' ? '${widget.libelle}\n3 rue de la Fragonnette, Chauché' : widget.libelle),
                modifier: () => Navigator.of(context).pop()),
            espace(10),
            // Client connecté : ses coordonnées viennent de son compte (il les change dans « Mon compte »), on ne les redemande pas
            if (!_coordonneesDuCompte) ...[
              Bloc(
                  'Mes coordonnées',
                  Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Champ('Nom', nom),
                    espace(10),
                    Champ('E-mail', email, requis: true, type: TextInputType.emailAddress),
                    espace(10),
                    Champ('Téléphone', tel, requis: true, type: TextInputType.phone),
                  ])),
            ],
            if (etat.bonEnLigne > 0) ...[
              espace(10),
              Container(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                decoration: BoxDecoration(border: Border.all(color: kT, width: 1.5), borderRadius: BorderRadius.circular(16)),
                child: Row(children: [
                  Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Utiliser ma cagnotte', style: titre(15)),
                    Text('${euros(etat.bonEnLigne)} disponibles · une seule réduction par commande', style: texte(12.5, c: kG)),
                  ])),
                  Switch(value: etat.cagnotte, activeThumbColor: kN, activeTrackColor: kV, onChanged: (v) {
                    etat.cagnotte = v;
                    etat.maj();
                  }),
                ]),
              ),
            ],
            espace(10),
            Bloc(
                'Récapitulatif',
                Column(children: [
                  _lig('Total HT', euros(htDe(etat.sousTotal + etat.livraison))),
                  _lig('TVA 20 %', euros(tvaDe(etat.sousTotal + etat.livraison))),
                  _lig('Total TTC', euros(etat.sousTotal + etat.livraison), gras: true),
                  if (etat.livraison > 0) _lig('Livraison (incluse)', euros(etat.livraison)) else _lig(etat.mode == 'atelier' ? 'Retrait à l’atelier' : 'Livraison', 'Gratuit'),
                  if (etat.reduction > 0) _lig('Ma cagnotte', euros(-etat.reduction)),
                  const Divider(color: kN, height: 14),
                  Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                    Text('À payer', style: titre(16, c: kN)),
                    Text(euros(etat.total), style: titre(26, c: kN)),
                  ]),
                ])),
            espace(10),
            Container(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              decoration: BoxDecoration(color: kD, border: Border.all(color: kN, width: 2), borderRadius: BorderRadius.circular(16)),
              child: Row(children: [const Pastille(true), const SizedBox(width: 12), Text('Payer en ligne par carte', style: titre(15))]),
            ),
            if (erreur != null) ...[espace(12), Text(erreur!, style: texte(13.5, c: const Color(0xFFB3261E), w: FontWeight.w700))],
          ]),
          bottomNavigationBar: BarreBouton(occupe ? const SizedBox(height: 54, child: Center(child: CircularProgressIndicator(color: kN))) : BoutonVert('Commander et payer · ${euros(etat.total)}', _commander)),
        ),
      );
}
