import 'dart:convert';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:http/http.dart' show MultipartRequest, MultipartFile, Response;
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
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
  static String _cookie = '';

  static Future<void> init() async {
    final p = await SharedPreferences.getInstance();
    _cookie = p.getString('cookie') ?? '';
  }

  static bool get connecte => _cookie.isNotEmpty;

  static Map<String, String> get _h => {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
        'X-Atelier-Appli': 'android',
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

  static Future<Rep> get(String chemin, {Map<String, String>? entetes}) async {
    try {
      return await _fin(await http.get(Uri.parse('$base$chemin'), headers: {..._h, ...?entetes}).timeout(const Duration(seconds: 30)));
    } catch (_) {
      return _hors;
    }
  }

  /// Envoi d'un fichier (multipart), comme le site : champs texte + un fichier « fichiers »
  static Future<Rep> envoyer(String chemin, Map<String, String> champs, String? chemFichier, String? nom, {String champ = 'fichiers', Map<String, String>? entetes, String? verso, String? nomVerso}) async {
    try {
      final rq = MultipartRequest('POST', Uri.parse('$base$chemin'));
      rq.headers.addAll({'Accept': 'application/json', 'X-Atelier-Appli': 'android', if (_cookie.isNotEmpty) 'Cookie': 'am_compte=$_cookie', ...?entetes});
      rq.fields.addAll(champs);
      Future<MultipartFile> fichier(String chemin, String? nom) {
        final extension = (nom ?? chemin).split('.').last.toLowerCase();
        final type = switch (extension) {
          'pdf' => 'application/pdf',
          'jpg' || 'jpeg' => 'image/jpeg',
          'png' => 'image/png',
          'tif' || 'tiff' => 'image/tiff',
          'webp' => 'image/webp',
          'doc' => 'application/msword',
          'docx' => 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
          _ => 'application/octet-stream',
        };
        return MultipartFile.fromPath(champ, chemin, filename: nom, contentType: MediaType.parse(type));
      }
      if (chemFichier != null) rq.files.add(await fichier(chemFichier, nom));
      if (verso != null) rq.files.add(await fichier(verso, nomVerso));
      final r = await Response.fromStream(await rq.send().timeout(const Duration(minutes: 5)));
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
    final p = await SharedPreferences.getInstance();
    final token = p.getString('fcm_token');
    if (token != null) {
      try {
        await post('/api/push/fcm/desabonnement', {'token': token});
      } catch (_) {}
    }
    try {
      await FirebaseMessaging.instance.deleteToken();
    } catch (_) {}
    _cookie = '';
    await p.remove('cookie');
    await p.remove('fcm_ok');
    await p.remove('fcm_token');
    await p.remove('notif_etat');
    await p.remove('notif_chat_n');
    await p.remove('chat_id');
    await p.remove('chat_jeton');
  }
}

/// Montant du serveur (en euros, arrondi au centime) → centimes
int centimes(dynamic v) => ((v is num ? v.toDouble() : double.tryParse('$v') ?? 0) * 100).round();
