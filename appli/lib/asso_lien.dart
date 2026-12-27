import 'dart:async';
import 'package:app_links/app_links.dart';
import 'package:flutter/material.dart';
import 'package:play_install_referrer/play_install_referrer.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'api.dart';
import 'inscription.dart';

/// Mailing « Associations 2027 » (maquette 2.2-Z3, 27/12/2026) : le bouton de l'e-mail ouvre l'appli
/// (lien ateliermika://asso/<id>) ou Google Play avec le repère « asso=<id> » : au premier lancement après
/// l'installation, l'appli le retrouve et ouvre la création de compte avec les coordonnées de l'association.
class AssoLien {
  static StreamSubscription<Uri>? _abo;
  static bool _ouvert = false;

  static String? _idDe(String t) => RegExp(r'(as[0-9a-f]{10})').firstMatch(t)?.group(1);

  static Future<void> demarrer(BuildContext context) async {
    final links = AppLinks();
    try {
      final u = await links.getInitialLink();
      if (u != null && u.scheme == 'ateliermika' && context.mounted) return await _ouvrir(context, _idDe(u.toString()));
    } catch (_) {}
    _abo ??= links.uriLinkStream.listen((u) {
      if (u.scheme == 'ateliermika' && context.mounted) _ouvrir(context, _idDe(u.toString()));
    });
    // Après une installation depuis le lien de l'e-mail : lu une seule fois
    final p = await SharedPreferences.getInstance();
    if (p.getBool('assoRefLu') == true) return;
    await p.setBool('assoRefLu', true);
    try {
      final r = await PlayInstallReferrer.installReferrer;
      final id = _idDe(r.installReferrer ?? '');
      if (id != null && context.mounted) await _ouvrir(context, id);
    } catch (_) {}
  }

  static Future<void> _ouvrir(BuildContext context, String? id) async {
    if (id == null || _ouvert || Api.connecte) return;
    final r = await Api.get('/api/asso/$id');
    if (!r.ok || !context.mounted) return;
    _ouvert = true;
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => Profil(asso: Map<String, dynamic>.from(r.m))));
    _ouvert = false;
  }
}
