import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'api.dart';
import 'etat.dart';
import 'familles.dart';
import 'shell.dart';

/// Visites de l'appli, envoyées anonymement à la Gestion (module « Trafic WEB », canal « appli »).
/// Aucun identifiant de l'appareil : un numéro tiré au hasard à chaque ouverture de l'appli. Jamais rattaché au compte du client
/// (décision de Michaël, 02/01/2027) : la session n'est pas envoyée avec les statistiques.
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

  /// Suit les pages ouvertes par-dessus les onglets (fiche produit, livraison, paiement…).
  static final NavigatorObserver observateur = _Suivi();

  /// Écran regardé (onglet du bas) : comptage anonyme de l'écran où le client s'arrête.
  static void ecran(int onglet) => _voir(onglet >= 0 && onglet < _noms.length ? _noms[onglet] : 'accueil');

  static void _voir(String id) {
    if (!_m._lancee) return;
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
        .post(Uri.parse('${Api.base}/api/stats'), headers: {'Content-Type': 'application/json'}, body: corps)
        .timeout(const Duration(seconds: 10))
        .catchError((_) => http.Response('', 0));
  }
}

class _Suivi extends NavigatorObserver {
  void _lire(Route<dynamic>? route) {
    // Les volets et boîtes de dialogue ne sont pas des écrans.
    if (route is! MaterialPageRoute) return;
    final contexte = navigator?.context;
    if (contexte == null) return;
    final page = route.builder(contexte);
    if (page is Coquille) return Mesure.ecran(etat.onglet);
    if (page is FicheProduit) return Mesure._voir('ficheproduit-${_court('${page.p['nom'] ?? ''}')}');
    final nom = page.runtimeType.toString().toLowerCase();
    if (nom != 'demarrage') Mesure._voir(nom);
  }

  // Le serveur ne garde que les lettres sans accent, les chiffres et les tirets.
  static String _court(String t) {
    var s = t.toLowerCase();
    const avec = 'àâäéèêëîïôöùûüç', sans = 'aaaeeeeiioouuuc';
    for (var i = 0; i < avec.length; i++) {
      s = s.replaceAll(avec[i], sans[i]);
    }
    s = s.replaceAll(RegExp('[^a-z0-9]+'), '-').replaceAll(RegExp(r'^-+|-+$'), '');
    return s.length > 16 ? s.substring(0, 16) : s;
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) => _lire(route);

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) => _lire(newRoute);

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is MaterialPageRoute) _lire(previousRoute);
  }
}
