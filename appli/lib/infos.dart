import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import 'horaires.dart';
import 'theme.dart';
import 'pages_appli.dart';

/// Page du site Atelier Mika affichée dans l'appli (tarifs, mentions légales, CGV, confidentialité, cookies).
/// Le texte vient du site : il reste toujours identique à celui du site.
class PageWeb extends StatefulWidget {
  final String titreTxt, url;
  const PageWeb(this.titreTxt, this.url, {super.key});
  @override
  State<PageWeb> createState() => _PageWebState();
}

class _PageWebState extends State<PageWeb> {
  late final WebViewController c;
  bool charge = true;

  @override
  void initState() {
    super.initState();
    c = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(NavigationDelegate(
        onNavigationRequest: (r) {
          if (r.url.startsWith('mailto:') || r.url.startsWith('tel:')) {
            launchUrl(Uri.parse(r.url));
            return NavigationDecision.prevent;
          }
          return NavigationDecision.navigate;
        },
        onPageFinished: (_) {
          if (mounted) setState(() => charge = false);
        },
      ))
      ..loadRequest(Uri.parse(widget.url));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: Haut(titreTxt: widget.titreTxt, retour: true, panier: false),
        body: Stack(children: [
          WebViewWidget(controller: c),
          if (charge) const Center(child: CircularProgressIndicator(color: kN)),
        ]),
      );
}

/// Écran « À propos de l'appli »
class AProposEcran extends StatelessWidget {
  const AProposEcran({super.key});

  Widget _l(String a, String b) => Container(
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.fromLTRB(16, 13, 16, 13),
        decoration: BoxDecoration(border: Border.all(color: kT, width: 1.5), borderRadius: BorderRadius.circular(14)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(a, style: texte(13.5, c: kG)),
          const SizedBox(width: 12),
          Expanded(child: Text(b, textAlign: TextAlign.right, style: texte(14, w: FontWeight.w600))),
        ]),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const Haut(titreTxt: 'À propos de l’appli', retour: true, panier: false),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          const SizedBox(height: 12),
          Center(child: Container(padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16), decoration: BoxDecoration(color: kN, borderRadius: BorderRadius.circular(18)), child: const LogoBlanc(h: 30))),
          const SizedBox(height: 10),
          Center(child: Text('Atelier Mika', style: titre(19))),
          Center(child: Text('Version 3.0.1', style: texte(13, c: kG))),
          const SizedBox(height: 12),
          _l('Éditeur', 'EI Michaël Moreno'),
          _l('Atelier', '3 rue de la Fragonnette, 85140 Chauché'),
          _l('Développement', 'Atelier Mika'),
          _l('Contact', '02 59 15 42 75'),
          _l('Site', 'atelier-mika.fr'),
        ]),
      );
}

/// Blocs « Tarifs », « Informations légales » et « L'appli » du menu Compte
class BlocInfos extends StatelessWidget {
  const BlocInfos({super.key});

  Widget _titre(String t) => Padding(
      padding: const EdgeInsets.fromLTRB(4, 20, 4, 0),
      child: Text(t.toUpperCase(), style: texte(11.5, c: kG, w: FontWeight.w700)));

  Widget _l(BuildContext c, IconData i, String t, Widget Function() ecran) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: GestureDetector(
          onTap: () => Navigator.of(c).push(MaterialPageRoute(builder: (_) => ecran())),
          child: Container(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            decoration: BoxDecoration(border: Border.all(color: kT, width: 1.5), borderRadius: BorderRadius.circular(16)),
            child: Row(children: [
              Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(color: kD, borderRadius: BorderRadius.circular(10)),
                  child: Icon(i, size: 19, color: kN)),
              const SizedBox(width: 12),
              Expanded(child: Text(t, style: texte(14.5, w: FontWeight.w500))),
              const Icon(Icons.chevron_right, color: kG),
            ]),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _titre('Tarifs'),
        _l(context, Icons.receipt_long_outlined, 'Tarifs d’impression', () => const TarifsEcran()),
        _titre('Informations légales'),
        _l(context, Icons.balance_outlined, 'Mentions légales', () => const LegalEcran('mentions-legales', 'Mentions légales')),
        _l(context, Icons.description_outlined, 'Conditions générales de vente', () => const LegalEcran('cgv', 'Conditions générales de vente')),
        _l(context, Icons.undo_rounded, 'Rétractation et garanties', () => const LegalEcran('retractation', 'Rétractation et garanties')),
        _l(context, Icons.local_shipping_outlined, 'Retrait et livraison', () => const LegalEcran('livraison-legal', 'Retrait et livraison')),
        _l(context, Icons.shield_outlined, 'Confidentialité et données', () => const LegalEcran('confidentialite', 'Confidentialité et données')),
        _l(context, Icons.cookie_outlined, 'Cookies', () => const LegalEcran('cookies', 'Cookies et stockage')),
        _titre('L’appli'),
        _l(context, Icons.info_outline, 'À propos de l’appli', () => const AProposEcran()),
      ]);
}

/// Menu ☰ de la barre du bas (version 3) : l'atelier et les pages légales, sortis du Compte
Future<void> ouvrirMenu(BuildContext context) => showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => const MenuInfos(),
    );

class MenuInfos extends StatelessWidget {
  const MenuInfos({super.key});

  Widget _l(BuildContext c, IconData i, String t, Widget Function() ecran, {bool bas = true}) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          Navigator.pop(c);
          Navigator.of(c).push(MaterialPageRoute(builder: (_) => ecran()));
        },
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 15),
          decoration: BoxDecoration(border: bas ? const Border(bottom: BorderSide(color: kT)) : null),
          child: Row(children: [
            Icon(i, size: 20, color: kN),
            const SizedBox(width: 14),
            Expanded(child: Text(t, style: texte(15, w: FontWeight.w500))),
            const Icon(Icons.chevron_right, color: kG),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 10, 18, 12),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: kT, borderRadius: BorderRadius.circular(2)))),
            const SizedBox(height: 12),
            Row(children: [const Expanded(child: TitreSection('Infos & pages légales', s: 21)), IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close))]),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              decoration: BoxDecoration(color: kD, borderRadius: BorderRadius.circular(14)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Atelier Mika', style: titre(16)),
                const SizedBox(height: 4),
                Text('3 rue de la Fragonnette, 85140 Chauché', style: texte(13.5)),
                Text('Point relais UPS Access Point™ dès le 4 janvier 2027', style: texte(13.5, w: FontWeight.w600)),
                Wrap(children: [
                  GestureDetector(onTap: () => launchUrl(Uri.parse('tel:0259154275')), child: Text('02 59 15 42 75', style: texte(13.5))),
                  Text(' · ', style: texte(13.5)),
                  GestureDetector(onTap: () => launchUrl(Uri.parse('mailto:contact@atelier-mika.fr')), child: Text('contact@atelier-mika.fr', style: texte(13.5))),
                ]),
                const SizedBox(height: 8),
                Text('Horaires d’ouverture', style: titre(14)),
                const SizedBox(height: 2),
                ListenableBuilder(
                  listenable: Horaires.i,
                  builder: (_, __) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    for (final l in Horaires.i.texteAtelier.split(' · ')) Text(l, style: texte(13.5)),
                  ]),
                ),
              ]),
            ),
            const SizedBox(height: 6),
            _l(context, Icons.sell_outlined, 'Tarifs d’impression', () => const TarifsEcran()),
            _l(context, Icons.description_outlined, 'Mentions légales', () => const LegalEcran('mentions-legales', 'Mentions légales')),
            _l(context, Icons.description_outlined, 'CGV', () => const LegalEcran('cgv', 'Conditions générales de vente')),
            _l(context, Icons.undo_rounded, 'Rétractation et garanties', () => const LegalEcran('retractation', 'Rétractation et garanties')),
            _l(context, Icons.local_shipping_outlined, 'Retrait et livraison', () => const LegalEcran('livraison-legal', 'Retrait et livraison')),
            _l(context, Icons.shield_outlined, 'Confidentialité et données', () => const LegalEcran('confidentialite', 'Confidentialité et données')),
            _l(context, Icons.cookie_outlined, 'Cookies et stockage', () => const LegalEcran('cookies', 'Cookies et stockage')),
            _l(context, Icons.info_outline, 'À propos de l’appli', () => const AProposEcran(), bas: false),
          ]),
        ),
      );
}
