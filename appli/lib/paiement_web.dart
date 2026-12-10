import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import 'theme.dart';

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

  // Ajustement visuel de la page hébergée, y compris après un changement de taille.
  static const _js = """
    (() => {
      const root = document.documentElement;
      const body = document.body;
      if (!body) return;
      let viewport = document.querySelector('meta[name="viewport"]');
      if (!viewport) {
        viewport = document.createElement('meta');
        viewport.name = 'viewport';
        document.head.appendChild(viewport);
      }
      viewport.content = 'width=device-width, initial-scale=1, user-scalable=yes';
      const ajuster = () => {
        body.style.zoom = '';
        const visible = root.clientWidth;
        const contenu = Math.max(root.scrollWidth, body.scrollWidth);
        if (visible > 0 && contenu > visible + 2) body.style.zoom = String(visible / contenu);
      };
      if (!window.__atelierViewport) {
        window.__atelierViewport = true;
        window.addEventListener('resize', ajuster);
        document.fonts?.ready.then(ajuster);
      }
      requestAnimationFrame(ajuster);
    })();
  """;

  Future<void> _ajuster() async {
    if (!mounted || ferme) return;
    try {
      await c.runJavaScript(_js);
    } catch (_) {
      // La navigation bancaire peut remplacer la page pendant le redimensionnement.
    }
  }

  @override
  void initState() {
    super.initState();
    c = WebViewController();
    _charger();
  }

  Future<void> _charger() async {
    await c.setJavaScriptMode(JavaScriptMode.unrestricted);
    final plateforme = c.platform;
    if (plateforme is AndroidWebViewController) {
      await plateforme.setUseWideViewPort(true);
    }
    await c.setNavigationDelegate(NavigationDelegate(
      onNavigationRequest: (r) {
        final uri = Uri.tryParse(r.url);
        if (r.isMainFrame &&
            uri != null &&
            (uri.host == 'atelier-mika.fr' ||
                uri.host == 'www.atelier-mika.fr') &&
            uri.path.contains('paiement-retour')) {
          _fermer();
          return NavigationDecision.prevent;
        }
        return NavigationDecision.navigate;
      },
      onPageStarted: (_) {
        if (mounted && !ferme) setState(() => charge = true);
      },
      onPageFinished: (_) async {
        await _ajuster();
        Future.delayed(const Duration(milliseconds: 600), _ajuster);
        if (mounted && !ferme) setState(() => charge = false);
      },
    ));
    if (mounted) await c.loadRequest(Uri.parse(widget.url));
  }

  void _fermer() {
    if (ferme || !mounted) return;
    ferme = true;
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const Haut(
            titreTxt: 'Paiement sécurisé', retour: true, panier: false),
        body: Stack(children: [
          WebViewWidget(controller: c),
          if (charge) const Center(child: CircularProgressIndicator(color: kN)),
        ]),
      );
}
