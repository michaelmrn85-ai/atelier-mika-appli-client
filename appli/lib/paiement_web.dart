import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'theme.dart';
import 'commun.dart';

/// Paiement sécurisé de la banque affiché dans l'appli : le client reste dans l'appli du début à la fin.
/// Le retour de la banque (page « paiement-retour » du site) est intercepté : on ferme cet écran, l'appli affiche sa propre confirmation.
class PaiementWeb extends StatefulWidget {
  final String url;
  const PaiementWeb(this.url, {super.key});
  @override
  State<PaiementWeb> createState() => _PaiementWebState();
}

class _PaiementWebState extends State<PaiementWeb> {
  late final WebViewController c;
  bool charge = true, ferme = false;

  // La page de la banque dépasse parfois la largeur du téléphone : on repart d'une largeur d'écran normale, puis, si le contenu est plus large, on le réduit pour qu'il tienne (sans pincer).
  static const _js = "(function(){var m=document.querySelector('meta[name=viewport]');if(!m){m=document.createElement('meta');m.name='viewport';document.head.appendChild(m);}m.content='width=device-width, initial-scale=1, user-scalable=yes';var de=document.documentElement,b=document.body;de.style.zoom='';var vw=de.clientWidth||window.innerWidth,w=Math.max(de.scrollWidth,b?b.scrollWidth:0);if(w>vw+2){de.style.zoom=String(vw/w);}})();";

  void _ajuster() {
    if (mounted && !ferme) c.runJavaScript(_js);
  }

  @override
  void initState() {
    super.initState();
    c = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(NavigationDelegate(
        onNavigationRequest: (r) {
          if (r.url.contains('paiement-retour')) {
            _fermer();
            return NavigationDecision.prevent;
          }
          return NavigationDecision.navigate;
        },
        onPageFinished: (_) {
          // La page de la banque est plus large que le téléphone : on mesure sa vraie largeur puis on ajuste l'écran
          _ajuster();
          Future.delayed(const Duration(milliseconds: 700), _ajuster);
          if (mounted) setState(() => charge = false);
        },
      ))
      ..loadRequest(Uri.parse(widget.url));
  }

  void _fermer() {
    if (ferme || !mounted) return;
    ferme = true;
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const Haut(titreTxt: 'Paiement sécurisé', retour: true, panier: false),
        body: Stack(children: [
          WebViewWidget(controller: c),
          if (charge) const Center(child: CircularProgressIndicator(color: kN)),
        ]),
      );
}
