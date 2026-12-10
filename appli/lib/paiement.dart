import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'theme.dart';
import 'etat.dart';
import 'commun.dart';
import 'confirmation.dart';

/// Étape 2 : avant le paiement. La commande est créée sur le serveur (elle arrive dans la Gestion) puis le paiement en ligne sécurisé du site s'ouvre.
class Paiement extends StatefulWidget {
  final String libelle;
  final String? estimation;
  const Paiement({super.key, required this.libelle, this.estimation});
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
    if (!_moyens.any((m) => m.$1 == etat.moyen)) etat.moyen = 'en_ligne';
    etat.estimerAcompte();
    SharedPreferences.getInstance().then((p) => setState(() {
          final pr = etat.profil;
          email.text = pr != null ? etat.emailCommande : (p.getString('visiteur_email') ?? '');
          tel.text = etat.mobile.isNotEmpty ? etat.mobile : (pr != null ? etat.telCommande : (p.getString('visiteur_tel') ?? ''));
          nom.text = pr != null ? (pr['nom'] ?? '').toString() : (p.getString('visiteur_nom') ?? '');
        }));
  }

  String get _type => (etat.profil?['type'] ?? 'particulier').toString();
  /// Moyens proposés selon le type de client (mêmes règles que le site) : particulier = carte ou espèces à l'atelier ;
  /// pro, association, administration = carte, virement ou chèque à l'atelier ; compte différé = sur facture.
  List<(String, String, String)> get _moyens {
    final atelier = etat.mode == 'atelier';
    final r = <(String, String, String)>[('en_ligne', 'Payer en ligne par carte', 'Paiement sécurisé')];
    if (_type == 'particulier') {
      if (atelier) r.add(('especes', 'Espèces à l’atelier', 'Au retrait de votre commande'));
    } else {
      if (etat.mode != 'mondial') r.add(('virement', 'Virement', 'Les coordonnées bancaires figurent sur la facture'));
      if (atelier) r.add(('cheque', 'Chèque à l’atelier', 'Au retrait de votre commande'));
      if (etat.profil?['enCompte'] == true) r.add(('compte', 'Sur facture, en compte', 'Réglé selon vos conditions de paiement'));
    }
    return r;
  }

  Widget _lig(String a, String b, {bool gras = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Flexible(child: Text(a, style: texte(14, c: kN, w: gras ? FontWeight.w700 : FontWeight.w400))),
          Text(b, style: texte(14, c: kN, w: gras ? FontWeight.w700 : FontWeight.w400)),
        ]),
      );

  Future<void> _commander() async {
    if (occupe) return;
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

  Widget _boutonCommande() {
    final carte = etat.moyen == 'en_ligne' && etat.total > 0;
    final acompte = carte && !etat.paiementTotal ? etat.acompteEst?.acompte : null;
    final libelle = switch ((occupe, carte, acompte)) {
      (true, _, _) => 'Validation de la commande…',
      (false, true, final montant?) => 'Payer l’acompte de ${euros(montant)}',
      (false, true, null) => 'Payer ${euros(etat.total)} par carte',
      _ => 'Confirmer ma commande',
    };
    return Column(mainAxisSize: MainAxisSize.min, children: [
      SizedBox(
        width: double.infinity,
        child: FilledButton.icon(
          onPressed: occupe ? null : _commander,
          style: FilledButton.styleFrom(
            backgroundColor: kV,
            foregroundColor: kN,
            minimumSize: const Size(0, 52),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
          icon: occupe
              ? const SizedBox(
                  width: 18, height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2, color: kG),
                )
              : Icon(carte ? Icons.lock_outline : Icons.check),
          label: Text(libelle, textAlign: TextAlign.center, style: titre(15, c: occupe ? kG : kN)),
        ),
      ),
      if (carte && !occupe) ...[
        const SizedBox(height: 4),
        Text('Paiement sécurisé par Monetico', style: texte(11.5, c: kG)),
      ],
    ]);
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
                          if (l.references.isNotEmpty) Text('Réf. ${l.references.join(' · ')}', style: texte(12.5, c: kG)),
                          Text(l.detail, style: texte(12.5, c: kG)),
                          Text('Quantité ${l.qte} · ${euros((l.prix / l.qte).round())} TTC l’unité', style: texte(12.5, c: kG)),
                        ])),
                        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                          Text('${euros(l.prix)} TTC', style: texte(14, w: FontWeight.w700)),
                          Text('${euros(htDe(l.prix))} HT', style: texte(12, c: kG)),
                        ]),
                      ]),
                    ),
                ]),
                modifier: () => etat.aller(2)),
            espace(10),
            Bloc(etat.mode == 'atelier' ? 'Retrait à l’atelier' : etat.mode == 'livraison' ? 'Livraison par l’atelier' : 'Mondial Relay',
                Text(etat.mode == 'atelier' ? '${widget.libelle}\n3 rue de la Fragonnette, Chauché' : widget.libelle),
                modifier: () => Navigator.of(context).pop()),
            if (widget.estimation case final estimation?) ...[
              espace(10),
              Note(Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Icon(Icons.local_shipping_outlined, size: 20),
                const SizedBox(width: 10),
                Expanded(child: Text(estimation, style: texte(13.5))),
              ])),
            ],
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
            Bloc('Moyen de paiement', Column(children: [
              for (final (k, t, s) in _moyens)
                GestureDetector(
                  onTap: () => setState(() => etat.moyen = k),
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.fromLTRB(14, 11, 14, 11),
                    decoration: BoxDecoration(color: etat.moyen == k ? kD : null, border: Border.all(color: etat.moyen == k ? kN : kT, width: etat.moyen == k ? 2 : 1.5), borderRadius: BorderRadius.circular(16)),
                    child: Row(children: [
                      Pastille(etat.moyen == k),
                      const SizedBox(width: 12),
                      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(t, style: titre(15)), if (s.isNotEmpty) Text(s, style: texte(12.5, c: kG))])),
                    ]),
                  ),
                ),
            ])),
            if (etat.moyen == 'en_ligne' && etat.acompteEst != null) ...[
              espace(10),
              Bloc('Acompte ou totalité', Column(children: [
                for (final (tot, t, s) in [
                  (false, 'Payer l’acompte · ${euros(etat.acompteEst!.acompte)}', 'Le reste, ${euros(etat.acompteEst!.reste)}, se règle à l’atelier au retrait'),
                  (true, 'Payer la totalité · ${euros(etat.total)}', 'Tout est réglé en ligne, rien à payer au retrait'),
                ])
                  GestureDetector(
                    onTap: () => setState(() => etat.paiementTotal = tot),
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.fromLTRB(14, 11, 14, 11),
                      decoration: BoxDecoration(color: etat.paiementTotal == tot ? kD : null, border: Border.all(color: etat.paiementTotal == tot ? kN : kT, width: etat.paiementTotal == tot ? 2 : 1.5), borderRadius: BorderRadius.circular(16)),
                      child: Row(children: [
                        Pastille(etat.paiementTotal == tot),
                        const SizedBox(width: 12),
                        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(t, style: titre(15)), Text(s, style: texte(12.5, c: kG))])),
                      ]),
                    ),
                  ),
              ])),
            ],
            if (erreur != null) ...[espace(12), Text(erreur!, style: texte(13.5, c: const Color(0xFFB3261E), w: FontWeight.w700))],
          ]),
          bottomNavigationBar: BarreBouton(_boutonCommande()),
        ),
      );
}
