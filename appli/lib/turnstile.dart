import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'api.dart';
import 'theme.dart';

/// Vérification anti-robot Cloudflare Turnstile (la même que sur le site).
/// Renvoie le jeton à joindre à la demande, ou null si la vérification n'a pas abouti.
/// Si le serveur n'a pas de clé Turnstile, renvoie une chaîne vide (le serveur laisse alors passer).
Future<String?> verifierRobot(BuildContext context) async {
  final cfg = await Api.get('/api/compte/config', silencieux: true);
  final cle = cfg.ok ? '${cfg.m['turnstile'] ?? ''}' : '';
  if (cle.isEmpty) return '';
  if (!context.mounted) return null;
  return showModalBottomSheet<String>(
    context: context,
    isDismissible: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: (_) => _FeuilleRobot(cle),
  );
}

class _FeuilleRobot extends StatefulWidget {
  final String cle;
  const _FeuilleRobot(this.cle);
  @override
  State<_FeuilleRobot> createState() => _FeuilleRobotState();
}

class _FeuilleRobotState extends State<_FeuilleRobot> {
  late final WebViewController c;
  bool fini = false;

  @override
  void initState() {
    super.initState();
    final html = '<!doctype html><html><head><meta name="viewport" content="width=device-width,initial-scale=1">'
        '<script src="https://challenges.cloudflare.com/turnstile/v0/api.js?onload=ok&render=explicit" async defer></script>'
        '<style>html,body{margin:0;background:#fff;display:flex;justify-content:center;align-items:center;height:100%}</style></head>'
        '<body><div id="t"></div><script>'
        'function ok(){turnstile.render("#t",{sitekey:"${widget.cle}",callback:function(j){Robot.postMessage(j)},"error-callback":function(){Robot.postMessage("")}})}'
        '</script></body></html>';
    c = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.white)
      ..addJavaScriptChannel('Robot', onMessageReceived: (m) {
        if (fini || !mounted) return;
        fini = true;
        Navigator.of(context).pop(m.message.isEmpty ? null : m.message);
      })
      ..loadHtmlString(html, baseUrl: 'https://atelier-mika.fr/');
  }

  @override
  Widget build(BuildContext context) => SafeArea(
        child: SizedBox(
          height: 230,
          child: Column(children: [
            const SizedBox(height: 14),
            Text('Vérification de sécurité', style: titre(18)),
            const SizedBox(height: 4),
            Text('Un instant, nous vérifions que vous n’êtes pas un robot.', style: texte(13, c: kG)),
            Expanded(child: WebViewWidget(controller: c)),
          ]),
        ),
      );
}
