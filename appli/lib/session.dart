import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'api.dart';
import 'etat.dart';
import 'theme.dart';
import 'shell.dart';

/// Suite d'une connexion réussie ou à compléter (double authentification) : ouvre l'appli.
Future<void> finConnexion(BuildContext context, Rep r) async {
  var rep = r;
  while (rep.ok && rep.m['etape'] == 'mfa') {
    final code = await _demanderCode(context);
    if (code == null) return;
    rep = await Api.post('/api/compte/mfa/verifier', {'jeton': rep.m['jeton'], 'code': code});
    if (!rep.ok) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(rep.erreur)));
      if (rep.m['recommencer'] == true) return;
      rep = Rep(200, {'etape': 'mfa', 'jeton': r.m['jeton']}, const []);
    }
  }
  if (!rep.ok || rep.m['etape'] != 'connecte') return;
  final p = await SharedPreferences.getInstance();
  await p.setBool('acces', true);
  await etat.charger();
  if (!context.mounted) return;
  etat.onglet = 0;
  Navigator.of(context).pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const Coquille()), (_) => false);
}

Future<String?> _demanderCode(BuildContext context) {
  final c = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (_) => AlertDialog(
      title: Text('Double authentification', style: titre(17)),
      content: TextField(controller: c, keyboardType: TextInputType.number, decoration: const InputDecoration(hintText: 'Code à 6 chiffres de votre application')),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Annuler')),
        TextButton(onPressed: () => Navigator.pop(context, c.text), child: const Text('Valider')),
      ],
    ),
  );
}
