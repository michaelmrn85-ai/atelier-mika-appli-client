import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;
import 'api.dart';

/// Visites de l'appli, envoyées anonymement à la Gestion (module « Trafic WEB », canal « appli »).
/// Aucun nom, e-mail, téléphone ni identifiant de l'appareil : un numéro tiré au hasard à chaque ouverture de l'appli.
class Mesure with WidgetsBindingObserver {
  static final Mesure _m = Mesure._();
  Mesure._();

  static const _noms = ['accueil', 'imprimer', 'panier', 'chat', 'compte'];
  late final String _sid = _tirer();
  String _dernier = '';
  Timer? _battement;
  bool _lancee = false;

  static String _tirer() {
    final r = Random.secure();
    const c = 'abcdefghijklmnopqrstuvwxyz0123456789';
    return List.generate(12, (_) => c[r.nextInt(c.length)]).join();
  }

  /// À appeler une fois au démarrage : compte la visite, puis un signal de présence toutes les 25 s tant que l'appli est ouverte.
  static void demarrer() {
    if (_m._lancee) return;
    _m._lancee = true;
    WidgetsBinding.instance.addObserver(_m);
    _m._envoyer('vue', '/appli');
    _m._battement = Timer.periodic(const Duration(seconds: 25), (_) => _m._envoyer('ping', '/appli'));
  }

  /// Écran regardé (onglet du bas) : comptage anonyme de l'écran où le client s'arrête.
  static void ecran(int onglet) {
    if (!_m._lancee) return;
    final id = onglet >= 0 && onglet < _noms.length ? _noms[onglet] : 'accueil';
    if (id == _m._dernier) return;
    _m._dernier = id;
    _m._envoyer('ecran', id);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) {
      _envoyer('ping', '/appli');
      _battement ??= Timer.periodic(const Duration(seconds: 25), (_) => _envoyer('ping', '/appli'));
    } else {
      _battement?.cancel();
      _battement = null;
    }
  }

  void _envoyer(String evt, String page) {
    final corps = jsonEncode({'sid': _sid, 'evt': evt, 'page': page, 'canal': 'appli', if (evt == 'vue') 'ref': 'appli', if (evt == 'ping') 'ecran': _dernier});
    http
        .post(Uri.parse('${Api.base}/api/stats'), headers: {'Content-Type': 'application/json', 'X-Atelier-Appli': 'android'}, body: corps)
        .timeout(const Duration(seconds: 10))
        .catchError((_) => http.Response('', 0));
  }
}
