import 'dart:async';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'theme.dart';
import 'etat.dart';
import 'commun.dart';

/// Paiement de la commande : tant qu'il n'est pas arrivé, la commande n'est PAS prise en compte par l'atelier
class PaiementEnAttente extends StatefulWidget {
  const PaiementEnAttente({super.key});
  @override
  State<PaiementEnAttente> createState() => _PaiementState();
}

class _PaiementState extends State<PaiementEnAttente> {
  Timer? t;
  bool occupe = false;

  @override
  void initState() {
    super.initState();
    etat.verifierPaiement();
    t = Timer.periodic(const Duration(seconds: 4), (_) => etat.verifierPaiement());
  }

  @override
  void dispose() {
    t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: etat,
        builder: (_, __) {
          if (!etat.attentePaiement) return const SizedBox.shrink();
          if (etat.paye) {
            return Container(
              margin: const EdgeInsets.only(top: 14),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: kD, borderRadius: BorderRadius.circular(16)),
              child: Row(children: [const Icon(Icons.check_circle, color: const Color(0xFF2F9E0A)), const SizedBox(width: 10), Expanded(child: Text('Paiement reçu : votre commande est prise en compte.', style: texte(14, w: FontWeight.w700)))]),
            );
          }
          return Container(
            margin: const EdgeInsets.only(top: 14),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: const Color(0xFFFEF3C7), borderRadius: BorderRadius.circular(16)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Paiement en attente', style: texte(15, c: const Color(0xFF92400E), w: FontWeight.w800)),
              const SizedBox(height: 4),
              Text('Votre commande n’est prise en compte par l’atelier qu’une fois payée.', style: texte(13.5, c: const Color(0xFF92400E))),
              const SizedBox(height: 10),
              occupe
                  ? const Center(child: CircularProgressIndicator(color: kN))
                  : BoutonVert('Payer ma commande en ligne', () async {
                      setState(() => occupe = true);
                      final e = await etat.relancerPaiement();
                      if (!mounted) return;
                      setState(() => occupe = false);
                      if (e != null) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e), behavior: SnackBarBehavior.floating));
                    }),
            ]),
          );
        },
      );
}

/// Page affichée tant que la commande n'est pas payée : aucun « Merci » ni « Commande confirmée » avant le paiement
class PagePaiement extends StatefulWidget {
  const PagePaiement({super.key});
  @override
  State<PagePaiement> createState() => _PagePaiementState();
}

class _PagePaiementState extends State<PagePaiement> with WidgetsBindingObserver {
  bool refuse = false, verif = false, occupe = false, redir = false;

  /// Paiement refusé : message, barre de chargement, puis retour automatique au panier (rien n'est perdu)
  /// Quitter cette page sans payer : la commande revient au panier, le client ne perd rien
  Future<void> _quitter() async {
    if (!etat.paye && etat.idCommande != null) {
      setState(() => occupe = true);
      await etat.reprendrePanier();
      if (!mounted) return;
    }
    etat.removeListener(_ecoute);
    etat.aller(etat.paye ? 0 : 2);
    Navigator.of(context).popUntil((r) => r.isFirst);
    WidgetsBinding.instance.addPostFrameCallback((_) => etat.oublierCommande());
  }

  Future<void> _redirection() async {
    if (redir) return;
    setState(() => redir = true);
    await Future.delayed(const Duration(milliseconds: 3500));
    if (!mounted) return;
    final ok = await etat.reprendrePanier();
    if (!mounted) return;
    if (!ok) return setState(() => redir = false);
    etat.removeListener(_ecoute);
    etat.aller(2);
    Navigator.of(context).popUntil((r) => r.isFirst);
    WidgetsBinding.instance.addPostFrameCallback((_) => etat.oublierCommande());
  }

  @override
  void initState() {
    super.initState();
    etat.echecPaiement = false;
    etat.addListener(_ecoute);
    WidgetsBinding.instance.addObserver(this);
  }

  void _ecoute() {
    if (!mounted) return;
    if (etat.paye) {
      etat.removeListener(_ecoute);
      Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const Confirmation()));
    } else if (etat.echecPaiement && !refuse) {
      setState(() { refuse = true; verif = false; });
      _redirection();
    }
  }

  /// Retour dans l'appli après la fenêtre de la banque : payé → confirmation, sinon → croix rouge
  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    // la fenêtre de paiement de l'appli vérifie elle-même à sa fermeture
  }

  Future<void> _apresFenetre() async {
    if (verif || etat.paye || refuse) return;
    setState(() => verif = true);
    for (var i = 0; i < 4 && mounted && !etat.paye && !etat.echecPaiement; i++) {
      await etat.verifierPaiement();
      if (etat.paye || etat.echecPaiement) break;
      await Future.delayed(const Duration(seconds: 2));
    }
    if (!mounted) return;
    setState(() { verif = false; if (!etat.paye) refuse = true; });
    if (refuse) _redirection();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    etat.removeListener(_ecoute);
    super.dispose();
  }

  Widget _refus() => Container(
        margin: const EdgeInsets.only(top: 14),
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(color: const Color(0xFFFEE2E2), borderRadius: BorderRadius.circular(20)),
        child: Column(children: [
          Container(width: 64, height: 64, decoration: const BoxDecoration(color: Color(0xFFDC2626), shape: BoxShape.circle), child: const Icon(Icons.close, color: Colors.white, size: 38)),
          const SizedBox(height: 12),
          Text('Paiement refusé', style: titre(22, c: const Color(0xFF991B1B))),
          const SizedBox(height: 6),
          Text('Le paiement n’a pas abouti : rien n’a été prélevé et votre commande n’est pas lancée.', textAlign: TextAlign.center, style: texte(14, c: const Color(0xFF991B1B))),
          const SizedBox(height: 14),
          if (redir) ...[
            Text('Vous allez être redirigé vers votre panier : vos produits y sont conservés.', textAlign: TextAlign.center, style: texte(14, c: const Color(0xFF991B1B), w: FontWeight.w700)),
            const SizedBox(height: 14),
            ClipRRect(borderRadius: BorderRadius.circular(6), child: const LinearProgressIndicator(minHeight: 8, color: kN, backgroundColor: Colors.white)),
          ] else
          occupe
              ? const CircularProgressIndicator(color: kN)
              : BoutonVert('Réessayer le paiement', () async {
                  setState(() => occupe = true);
                  final e = await etat.relancerPaiement();
                  if (!mounted) return;
                  setState(() { occupe = false; if (e == null) { refuse = false; etat.echecPaiement = false; } });
                  if (e != null) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e), behavior: SnackBarBehavior.floating));
                }),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (ok, _) {
        if (!ok) _quitter();
      },
      child: Scaffold(
      appBar: const Haut(titreTxt: 'Paiement', panier: false),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: refuse
              ? _refus()
              : Column(mainAxisSize: MainAxisSize.min, children: [
                  const CircularProgressIndicator(color: kN),
                  const SizedBox(height: 12),
                  Text(verif || etat.verifPaiement ? 'Vérification du paiement…' : 'Ouverture du paiement sécurisé…', style: texte(14, c: kG)),
                ]),
        ),
      ),
    ));
  }
}

class Confirmation extends StatelessWidget {
  const Confirmation({super.key});

  Widget _etape(String t, String s, bool fait) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
              width: 26,
              height: 26,
              decoration: BoxDecoration(color: fait ? kV : null, shape: BoxShape.circle, border: fait ? null : Border.all(color: kT, width: 2)),
              child: fait ? const Icon(Icons.check, size: 16) : null),
          const SizedBox(width: 12),
          Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(t, style: texte(14.5, w: FontWeight.w700)),
            Text(s, style: texte(13, c: kG)),
          ])),
        ]),
      );

  Widget _montant(String label, int centimes, {bool principal = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(children: [
        Expanded(child: Text(label, style: texte(14, c: const Color(0xFFD8E1D2)))),
        Flexible(child: Text(euros(centimes), textAlign: TextAlign.right,
          style: titre(principal ? 25 : 16, c: principal ? kV : Colors.white))),
      ]),
    );
  }

  Widget _resume(Commande c) {
    final attente = etat.attentePaiement;
    final regle = attente && etat.paye ? c.payerEnLigne.clamp(0, c.total) : 0;
    final reste = c.total - regle;
    final (mode, icone) = switch (c.mode) {
      'atelier' => ('Retrait à l’atelier', Icons.storefront_outlined),
      'livraison' => ('Livraison locale', Icons.local_shipping_outlined),
      _ => ('Mondial Relay', Icons.inventory_2_outlined),
    };
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: kN, borderRadius: BorderRadius.circular(20)),
      child: Column(children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icone, color: kV, size: 23),
          const SizedBox(width: 10),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(mode, style: titre(15, c: Colors.white)),
            if (c.creneau.isNotEmpty) Text(c.creneau, style: texte(13, c: const Color(0xFFD8E1D2))),
          ])),
        ]),
        const Divider(color: Color(0xFF2A2F2A), height: 22),
        _montant('Total TTC', c.total, principal: true),
        if (regle > 0) _montant(reste == 0 ? 'Payé en ligne' : 'Acompte payé en ligne', regle),
        if (reste > 0 && (!attente || etat.paye)) _montant('Reste à régler', reste),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = etat.commande!;
    return Scaffold(
      appBar: const Haut(titreTxt: 'Commande confirmée', panier: false),
      body: FutureBuilder<SharedPreferences>(
        future: SharedPreferences.getInstance(),
        builder: (_, s) {
          final nom = (s.data?.getString('visiteur_nom') ?? '').split(' ').first;
          final mail = s.data?.getString('visiteur_email') ?? '';
          return ListView(padding: const EdgeInsets.all(16), children: [
            Column(children: [
              Container(width: 76, height: 76, decoration: const BoxDecoration(color: kN, shape: BoxShape.circle), child: const Icon(Icons.check, color: kV, size: 40)),
              espace(14),
              Text(nom.isEmpty ? 'Merci !' : 'Merci $nom !', style: titre(28)),
              espace(8),
              Text.rich(
                  TextSpan(children: [
                    TextSpan(text: 'Votre commande '),
                    TextSpan(text: c.numero, style: const TextStyle(fontWeight: FontWeight.w700, color: kN)),
                    TextSpan(text: etat.attentePaiement && !etat.paye ? ' est enregistrée : elle sera prise en compte dès le paiement.' : ' est bien reçue.${mail.isEmpty ? '' : ' Un e-mail de confirmation vous est envoyé à $mail.'}'),
                  ]),
                  textAlign: TextAlign.center,
                  style: texte(14.5, c: kG)),
            ]),
            espace(18),
            ListenableBuilder(
              listenable: etat,
              builder: (_, __) => _resume(c),
            ),
            if (etat.attentePaiement && !etat.paye) const PaiementEnAttente(),
            espace(18),
            const Titre('Et maintenant ?'),
            espace(14),
            _etape('Commande reçue', 'Nous avons bien reçu votre commande et votre fichier.', true),
            _etape('Fichier vérifié, puis BAT à valider', 'Vous vérifiez le texte, les couleurs et le format avant l’impression.', false),
            if (c.mode == 'atelier')
              _etape('Prête à retirer', 'Vous recevez un e-mail avec votre code de retrait.', false)
            else
              _etape('Livraison', 'Vous serez informé lorsque votre commande sera prête pour la livraison.', false),
          ]);
        },
      ),
      bottomNavigationBar: Container(
        padding: EdgeInsets.fromLTRB(16, 10, 16, 18 + MediaQuery.of(context).padding.bottom),
        decoration: const BoxDecoration(border: Border(top: BorderSide(color: kT))),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          BoutonVert('Suivre ma commande', () {
            etat.aller(4);
            Navigator.of(context).popUntil((r) => r.isFirst);
          }),
          espace(10),
          BoutonContour('Retour à l’accueil', () {
            etat.aller(0);
            Navigator.of(context).popUntil((r) => r.isFirst);
          }, noir: true),
        ]),
      ),
    );
  }
}
