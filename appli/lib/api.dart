import 'dart:async';
import 'package:flutter/foundation.dart';
import 'dart:convert';
import 'package:http/http.dart' show MultipartRequest, MultipartFile, Response;
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// Réponse du serveur d'Atelier Mika (le même que celui du site et de la Gestion)
class Rep {
  final int statut;
  final dynamic json;
  final List<int> octets;
  Rep(this.statut, this.json, this.octets);
  bool get ok => statut >= 200 && statut < 300;
  Map get m => json is Map ? json as Map : {};
  String get erreur => (json is Map && (json as Map)['erreur'] != null) ? (json as Map)['erreur'].toString() : 'Un problème est survenu. Réessayez.';
}

/// Accès au serveur : mêmes routes et mêmes comptes que le site (session par cookie « am_compte »).
class Api {
  static const base = 'https://atelier-mika.fr';
  /// Jeton de version des photos : le même pendant 30 min (les photos restent en mémoire et s'affichent tout de suite),
  /// puis renouvelé : une photo changée dans la Gestion s'affiche sans relancer l'appli
  static int _vPhoto = DateTime.now().millisecondsSinceEpoch ~/ 1800000;
  static String get vPhoto {
    final n = DateTime.now().millisecondsSinceEpoch ~/ 1800000;
    if (n != _vPhoto) _vPhoto = n;
    return '$_vPhoto';
  }
  static String _cookie = '';

  static Future<void> init() async {
    final p = await SharedPreferences.getInstance();
    _cookie = p.getString('cookie') ?? '';
  }

  static const _cleAppli = 'mika-appli-2026-7f3a9c1e5b2d4a68';
  static bool get connecte => _cookie.isNotEmpty;

  /// En-têtes d'identification du client connecté (pour les envois binaires faits hors Api)
  static Map<String, String> get enteteCompte => {'X-Atelier-Appli': 'android', 'X-Mika-Appli': _cleAppli, if (_cookie.isNotEmpty) 'Cookie': 'am_compte=$_cookie'};

  static Map<String, String> get _h => {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
        'X-Atelier-Appli': 'android',
        'X-Mika-Appli': _cleAppli,
        if (_cookie.isNotEmpty) 'Cookie': 'am_compte=$_cookie',
      };

  static Future<Rep> _fin(http.Response r) async {
    final sc = r.headers['set-cookie'];
    if (sc != null) {
      final m = RegExp(r'am_compte=([^;]*)').firstMatch(sc);
      if (m != null) {
        _cookie = m.group(1) ?? '';
        final p = await SharedPreferences.getInstance();
        await p.setString('cookie', _cookie);
      }
    }
    dynamic j;
    try {
      j = jsonDecode(utf8.decode(r.bodyBytes));
    } catch (_) {}
    return Rep(r.statusCode, j, r.bodyBytes);
  }

  static Rep get _hors => Rep(0, {'erreur': 'Pas de connexion à internet. Réessayez.'}, const []);

  /// Coordonnées de test (robots de test de Google Play, comptes d'essai) : le message n'est pas envoyé à l'atelier
  static bool _essai(String chemin, Map<String, dynamic> corps) {
    if (!(chemin.startsWith('/api/chat') || chemin.contains('avis') || chemin.contains('contact'))) return false;
    final t = jsonEncode(corps).toLowerCase();
    if (t.contains('@example.com') || t.contains('0601020304') || t.contains('0612345678') || t.contains('@test.com')) return true;
    return '${corps['nom'] ?? ''}'.trim().toLowerCase() == 'test';
  }

  static Future<Rep> post(String chemin, Map<String, dynamic> corps, {Map<String, String>? entetes}) async {
    if (_essai(chemin, corps)) return Rep(200, {'ok': true}, const []);
    try {
      return await _fin(await http.post(Uri.parse('$base$chemin'), headers: {..._h, ...?entetes}, body: jsonEncode(corps)).timeout(const Duration(seconds: 20)));
    } catch (_) {
      return _hors;
    }
  }

  /// Lecture sur le serveur. Tant qu'elle dure, l'écran « M » de chargement recouvre l'appli (maquette validée le 12/12/2026) ;
  /// `silencieux: true` pour les rafraîchissements d'arrière-plan (chat, notifications, compteurs) qui ne doivent pas masquer l'écran.
  static Future<Rep> get(String chemin, {Map<String, String>? entetes, bool silencieux = false}) async {
    if (!silencieux) Charge.i.debut();
    try {
      return await _fin(await http.get(Uri.parse('$base$chemin'), headers: {..._h, ...?entetes}).timeout(const Duration(seconds: 30)));
    } catch (_) {
      return _hors;
    } finally {
      if (!silencieux) Charge.i.fin();
    }
  }

  /// Envoi d'un fichier (multipart), comme le site : champs texte + un fichier « fichiers »
  static Future<Rep> envoyer(String chemin, Map<String, String> champs, String? chemFichier, String? nom, {String champ = 'fichiers', Map<String, String>? entetes}) async {
    try {
      final rq = MultipartRequest('POST', Uri.parse('$base$chemin'));
      rq.headers.addAll({'Accept': 'application/json', 'X-Atelier-Appli': 'android', 'X-Mika-Appli': _cleAppli, if (_cookie.isNotEmpty) 'Cookie': 'am_compte=$_cookie', ...?entetes});
      rq.fields.addAll(champs);
      if (chemFichier != null) rq.files.add(await MultipartFile.fromPath(champ, chemFichier, filename: nom));
      final r = await Response.fromStream(await rq.send().timeout(const Duration(minutes: 5)));
      return await _fin(r);
    } catch (_) {
      return _hors;
    }
  }

  /// Envoi de plusieurs fichiers dans une seule commande (tirages photo réglés pareil)
  static Future<Rep> envoyerPlusieurs(String chemin, Map<String, String> champs, List<(String, String)> fichiers) async {
    try {
      final rq = MultipartRequest('POST', Uri.parse('$base$chemin'));
      rq.headers.addAll({'Accept': 'application/json', 'X-Atelier-Appli': 'android', 'X-Mika-Appli': _cleAppli, if (_cookie.isNotEmpty) 'Cookie': 'am_compte=$_cookie'});
      rq.fields.addAll(champs);
      for (final f in fichiers) {
        rq.files.add(await MultipartFile.fromPath('fichiers', f.$1, filename: f.$2));
      }
      final r = await Response.fromStream(await rq.send().timeout(const Duration(minutes: 8)));
      return await _fin(r);
    } catch (_) {
      return _hors;
    }
  }

  /// Identifiant de panier du visiteur (le site en garde un aussi)
  static Future<String> panierId() async {
    final p = await SharedPreferences.getInstance();
    var id = p.getString('panier_id');
    if (id == null || id.isEmpty) {
      final t = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
      id = 'app$t${(DateTime.now().millisecond * 7919).toRadixString(36)}';
      await p.setString('panier_id', id);
    }
    return id;
  }

  static Future<void> oublier() async {
    _cookie = '';
    final p = await SharedPreferences.getInstance();
    await p.remove('cookie');
  }
}

/// Montant du serveur (en euros, arrondi au centime) → centimes
int centimes(dynamic v) => ((v is num ? v.toDouble() : double.tryParse('$v') ?? 0) * 100).round();


/// Chargement en cours : compte les lectures du serveur et les photos en train d'arriver.
/// L'écran « M » apparaît si ça dure plus de 0,04 s (la page ne se découvre jamais sans ses photos) et reste au moins 0,4 s (pas de clignotement).
class Charge extends ChangeNotifier {
  static final Charge i = Charge._();
  Charge._();
  int _n = 0;
  bool visible = false;
  /// Tant que le lancement n'est pas terminé (animation, puis écran « M » de l'accueil), l'écran « M » général ne se montre pas : un seul écran de chargement à la fois
  bool bloque = false;
  /// Les photos comptent pour l'écran « M » seulement au lancement (tout est chargé une fois au début) ; ensuite, une photo qui arrive en défilant ne recouvre plus l'appli
  bool imagesDuLancement = true;
  bool get occupe => _n > 0;
  Timer? _t, _garde;
  DateTime? _depuis;

  void debut() {
    _n++;
    if (_n == 1 && !visible) {
      _t?.cancel();
      _t = Timer(const Duration(milliseconds: 40), () {
        if (_n > 0 && !visible && !bloque) {
          visible = true;
          _depuis = DateTime.now();
          notifyListeners();
          // garde-fou : jamais plus de 40 s
          _garde?.cancel();
          _garde = Timer(const Duration(seconds: 40), () {
            _n = 0;
            if (visible) {
              visible = false;
              notifyListeners();
            }
          });
        }
      });
    }
  }

  void fin() {
    if (_n > 0) _n--;
    if (_n == 0) {
      _t?.cancel();
      if (visible) {
        final reste = const Duration(milliseconds: 400) - DateTime.now().difference(_depuis ?? DateTime.now());
        _t = Timer(reste.isNegative ? Duration.zero : reste, () {
          if (_n == 0 && visible) {
            visible = false;
            _garde?.cancel();
            notifyListeners();
          }
        });
      }
    }
  }
}
