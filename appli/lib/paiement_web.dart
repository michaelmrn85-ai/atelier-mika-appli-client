import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
  bool charge = true, ferme = false, traitement = false;
  Timer? _attente;

  // Ajustement visuel de la page hébergée, y compris après un changement de taille.
  static const _js = r"""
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

      if (location.origin !== 'https://p.monetico-services.com' ||
          window.__atelierTraitement || !window.AtelierPaiement) return;
      window.__atelierTraitement = true;
      const signaler = () => {
        document.activeElement?.blur();
        window.AtelierPaiement.postMessage('validation');
      };
      document.addEventListener('submit', signaler, true);
      // Certains boutons Monetico lancent une requête sans soumettre le formulaire.
      document.addEventListener('click', (event) => {
        const bouton = event.target.closest?.('button, input[type="submit"], [role="button"]');
        if (!bouton || bouton.disabled) return;
        const libelle = (bouton.getAttribute('aria-label') ||
          bouton.value || bouton.textContent || '').trim().toLowerCase();
        if (!/^(payer(?:\s|$)|valider le paiement$|confirmer le paiement$)/.test(libelle)) return;
        if (bouton.form && !bouton.form.checkValidity()) return;
        signaler();
      }, true);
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
    await c.addJavaScriptChannel('AtelierPaiement',
        onMessageReceived: (m) async {
      if (m.message != 'validation' || !mounted || ferme || traitement) return;
      final url = Uri.tryParse(await c.currentUrl() ?? '');
      if (url?.scheme == 'https' && url?.host == 'p.monetico-services.com')
        _signalerTraitement();
    });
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
      onWebResourceError: (erreur) {
        if (erreur.isForMainFrame != true || !mounted || ferme) return;
        _attente?.cancel();
        setState(() {
          charge = false;
          traitement = false;
        });
      },
      onPageStarted: (_) {
        if (mounted && !ferme) setState(() => charge = true);
      },
      onPageFinished: (_) async {
        await _ajuster();
        Future.delayed(const Duration(milliseconds: 600), _ajuster);
        if (mounted && !ferme) {
          _attente?.cancel();
          setState(() {
            charge = false;
            traitement = false;
          });
        }
      },
    ));
    if (mounted) await c.loadRequest(Uri.parse(widget.url));
  }

  void _signalerTraitement() {
    if (!mounted || ferme || traitement) return;
    FocusManager.instance.primaryFocus?.unfocus();
    unawaited(SystemChannels.textInput.invokeMethod<void>('TextInput.hide'));
    setState(() => traitement = true);
    _attente?.cancel();
    _attente = Timer(const Duration(seconds: 12), () {
      if (mounted && !ferme) setState(() => traitement = false);
    });
  }

  @override
  void dispose() {
    _attente?.cancel();
    super.dispose();
  }

  void _fermer() {
    if (ferme || !mounted) return;
    ferme = true;
    _attente?.cancel();
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const Haut(
            titreTxt: 'Paiement sécurisé', retour: true, panier: false),
        body: Stack(children: [
          WebViewWidget(controller: c),
          if (charge && !traitement)
            const Center(child: CircularProgressIndicator(color: kN)),
          if (traitement)
            const Positioned.fill(
              child: ModalBarrier(
                color: Color(0x660D0F0D),
                dismissible: false,
              ),
            ),
          if (traitement)
            Center(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Semantics(
                  liveRegion: true,
                  child: Material(
                    elevation: 8,
                    borderRadius: BorderRadius.circular(18),
                    color: Colors.white,
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        const SizedBox(
                          width: 23,
                          height: 23,
                          child: CircularProgressIndicator(
                              strokeWidth: 3, color: kV),
                        ),
                        const SizedBox(width: 14),
                        Flexible(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text('Paiement en cours…', style: titre(16)),
                              Text('La banque traite votre demande.',
                                  style: texte(13, c: kG)),
                            ],
                          ),
                        ),
                      ]),
                    ),
                  ),
                ),
              ),
            ),
        ]),
      );
}
