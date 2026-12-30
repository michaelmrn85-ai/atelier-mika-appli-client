import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'hivernage.dart';
import 'theme.dart';
import 'etat.dart';
import 'commun.dart';
import 'confirmation.dart';
import 'differe.dart' show BandeauSuspendu;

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
  /// pro, association, administration = carte en ligne ou à l'atelier, virement, chèque (Chorus Pro en plus pour les administrations) ; compte différé = sur facture.
  List<(String, String, String)> get _moyens {
    // Maquette AP : pendant l'hivernage, plus de paiement à l'atelier (ni carte, ni espèces, ni chèque)
    final atelier = etat.mode == 'atelier' && !Hivernage.i.actif;
    final r = <(String, String, String)>[('en_ligne', 'Payer en ligne par carte', 'Crédit Mutuel · paiement sécurisé · dès 0,01 €')];
    if (_type == 'particulier') {
      if (atelier) {
        r.add(('cb', 'Carte bancaire à l’atelier', 'Au retrait de votre commande'));
        r.add(('especes', 'Espèces à l’atelier', 'Au retrait de votre commande'));
      }
    } else {
      if (atelier) r.add(('cb', 'Carte bancaire à l’atelier', 'Au retrait de votre commande'));
      r.add(('virement', 'Virement', 'Les coordonnées bancaires figurent sur la facture'));
      if (atelier) r.add(('cheque', 'Chèque à l’atelier', 'Au retrait de votre commande'));
      if (_type == 'administration') r.add(('chorus', 'Chorus Pro', 'Facture déposée sur Chorus Pro'));
      if (etat.profil?['enCompte'] == true) r.add(('compte', 'Sur facture, en compte', 'Réglé selon vos conditions de paiement'));
    }
    return r;
  }

  // 30/12/2026 : carte (en ligne ou à l'atelier) dès 0,01 € (Crédit Mutuel) ; le minimum de 1 € de SumUp (2.2-J) est levé
  bool get _sousMin => etat.total > 0 && etat.total < 1;
  bool _bloque(String k) => _sousMin && (k == 'en_ligne' || k == 'cb');
  bool get _toutBloque => _moyens.every((m) => _bloque(m.$1));
  String get _manque => euros(100 - etat.total);
  static const _icones = {'en_ligne': '💳', 'cb': '💳', 'especes': '💶', 'virement': '🏦', 'cheque': '🧾', 'chorus': '🏛️', 'compte': '📄'};
  void _corrigerMoyen() {
    if (!_bloque(etat.moyen)) return;
    for (final m in _moyens) {
      if (!_bloque(m.$1)) {
        etat.moyen = m.$1;
        return;
      }
    }
  }

  Widget _carteMoyen(String k, String t, String s) {
    final off = _bloque(k), on = !off && etat.moyen == k;
    return GestureDetector(
      onTap: off ? null : () { setState(() => etat.moyen = k); etat.estimerAcompte(); },
      child: Opacity(
        opacity: off ? .5 : 1,
        child: Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
          decoration: BoxDecoration(
            color: off ? const Color(0xFFEEF1EB) : Colors.white,
            border: Border.all(color: on ? kN : kT, width: on ? 3 : 1.5),
            borderRadius: BorderRadius.circular(16),
            boxShadow: on ? const [BoxShadow(color: kV, spreadRadius: 3)] : null,
          ),
          child: Row(children: [
            Container(width: 34, height: 34, alignment: Alignment.center, decoration: BoxDecoration(color: const Color(0xFFF4F6F2), borderRadius: BorderRadius.circular(10)), child: Text(_icones[k] ?? '💳', style: const TextStyle(fontSize: 17))),
            const SizedBox(width: 10),
            Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(t, style: texte(14, c: kN, w: FontWeight.w700)),
              if (s.isNotEmpty) Text(off ? s.replaceAll(' · 1 € minimum', '') : s, style: texte(12, c: kG)),
              if (off)
                Container(
                  margin: const EdgeInsets.only(top: 4),
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                  decoration: BoxDecoration(color: const Color(0xFFFFF1D6), border: Border.all(color: const Color(0xFFE8A33A), width: 1.5), borderRadius: BorderRadius.circular(7)),
                  child: Text(k == 'en_ligne' ? '1 € minimum · il manque $_manque' : '1 € minimum', style: texte(11.5, c: const Color(0xFF7A4B00), w: FontWeight.w700)),
                ),
            ])),
          ]),
        ),
      ),
    );
  }

  Widget _alerteMin() => Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        decoration: BoxDecoration(color: const Color(0xFFFFFBEB), border: Border.all(color: const Color(0xFFE8A33A), width: 2), borderRadius: BorderRadius.circular(14)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(_toutBloque ? 'Il manque $_manque pour payer par carte' : 'Moins de 1 € : pas de carte', style: titre(14, c: kN)),
          const SizedBox(height: 2),
          Text(
              _toutBloque
                  ? 'Pendant l’hivernage (ou en livraison), le paiement se fait uniquement par carte en ligne. Ajoutez un article pour atteindre 1 €.'
                  : 'La carte demande 1 € minimum. Réglez en espèces au retrait, ou ajoutez un article.',
              style: texte(13, c: const Color(0xFF5A3A00)).copyWith(height: 1.45)),
        ]),
      );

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
        builder: (_, __) {
          _corrigerMoyen();
          return Scaffold(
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
                Text(etat.mode == 'atelier' ? '${widget.libelle}\n${Hivernage.i.actif ? Hivernage.i.adresse : etat.retraitMontreverd ? '2 rue des Sabotiers, Montréverd' : '3 rue de la Fragonnette, Chauché'}' : widget.libelle),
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
            // Compte différé suspendu (facture en retard, maquette K) : la commande se paie maintenant
            if (etat.profil?['differeSuspendu'] is Map)
              BandeauSuspendu('Cette commande se paie maintenant. Le compte différé revient dès que la facture de ${'${(etat.profil!['differeSuspendu'] as Map)['moisLib'] ?? ''}'.split(' ').first} est payée par le trésorier.'),
            Bloc('Moyen de paiement', Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (final (k, t, s) in _moyens) _carteMoyen(k, t, s),
              if (_sousMin) _alerteMin(),
            ])),
            // Acompte 2027 (maquette 3.3) : prix d'achat HT des supports et cartouches ; carte pour tous, virement instantané en plus pour les pros
            if (etat.acompteEst != null) ...[
              espace(10),
              Bloc('Acompte à régler maintenant · ${euros(etat.acompteEst!.acompte)}', Column(children: [
                for (final (k, t, s) in [
                  ('cb', '💳 Carte bancaire · ${euros(etat.acompteEst!.acompte)}', etat.moyen == 'compte' ? 'Le reste, ${euros(etat.acompteEst!.reste)}, va sur la facture du mois' : etat.mode == 'atelier' && (etat.moyen == 'en_ligne' || etat.moyen == 'especes' || etat.moyen == 'cb') ? 'Le reste, ${euros(etat.acompteEst!.reste)}, se règle à l’atelier au retrait' : 'Le reste, ${euros(etat.acompteEst!.reste)}, se règle ensuite'),
                  if ((etat.profil?['type'] ?? 'particulier') != 'particulier') ('vi', '⚡ Virement instantané · ${euros(etat.acompteEst!.acompte)}', 'Reçu en quelques secondes ; la fabrication démarre à réception'),
                  if (etat.moyen == 'en_ligne') ('tot', 'Payer la totalité · ${euros(etat.total)}', 'Tout est réglé en ligne, rien à payer ensuite'),
                ])
                  Builder(builder: (_) {
                    final on = k == 'tot' ? etat.paiementTotal : !etat.paiementTotal && (k == 'vi') == etat.acompteVirement;
                    return GestureDetector(
                      onTap: () => setState(() { etat.paiementTotal = k == 'tot'; etat.acompteVirement = k == 'vi'; }),
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.fromLTRB(14, 11, 14, 11),
                        decoration: BoxDecoration(color: on ? kD : null, border: Border.all(color: on ? kN : kT, width: on ? 2 : 1.5), borderRadius: BorderRadius.circular(16)),
                        child: Row(children: [
                          Pastille(on),
                          const SizedBox(width: 12),
                          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(t, style: titre(15)), Text(s, style: texte(12.5, c: kG))])),
                        ]),
                      ),
                    );
                  }),
              ])),
            ],
            if (erreur != null) ...[espace(12), Text(erreur!, style: texte(13.5, c: const Color(0xFFB3261E), w: FontWeight.w700))],
          ]),
          bottomNavigationBar: BarreBouton(occupe
              ? const SizedBox(height: 54, child: Center(child: CircularProgressIndicator(color: kN)))
              : _sousMin && _toutBloque
                  ? Container(height: 54, alignment: Alignment.center, decoration: BoxDecoration(color: const Color(0xFFDFE4DB), border: Border.all(color: const Color(0xFFB9C2B3), width: 2), borderRadius: BorderRadius.circular(99)), child: Text('Minimum 1 € pour payer par carte', style: titre(15, c: const Color(0xFF6F776B))))
                  : BoutonVert(etat.acompteEst != null && !etat.paiementTotal ? (etat.acompteVirement ? 'Commander, j’envoie le virement · ${euros(etat.acompteEst!.acompte)}' : 'Commander et payer l’acompte · ${euros(etat.acompteEst!.acompte)}') : etat.moyen == 'en_ligne' ? 'Commander et payer · ${euros(etat.total)}' : 'Valider ma commande · ${euros(etat.total)}', _commander)),
          );
        },
      );
}
