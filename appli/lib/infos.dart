import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import 'theme.dart';
import 'commun.dart';
import 'pages_appli.dart';

const _site = 'https://atelier-mika.fr';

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
          Center(
              child: Container(
                  width: 64,
                  height: 64,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: kN, borderRadius: BorderRadius.circular(18)),
                  child: Text('M', style: titre(30, c: kV)))),
          const SizedBox(height: 10),
          Center(child: Text('Atelier Mika', style: titre(19))),
          Center(child: Text('Version 2.0.0', style: texte(13, c: kG))),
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
        _l(context, Icons.shield_outlined, 'Confidentialité et données', () => const LegalEcran('confidentialite', 'Confidentialité et données')),
        _l(context, Icons.cookie_outlined, 'Cookies', () => const LegalEcran('cookies', 'Cookies et stockage')),
        _titre('L’appli'),
        _l(context, Icons.info_outline, 'À propos de l’appli', () => const AProposEcran()),
      ]);
}
