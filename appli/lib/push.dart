import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'api.dart';

/// Notifications instantanées (Firebase) : le serveur envoie directement, même appli fermée.
/// Sans Firebase (fichier absent), l'appli continue avec la vérification toutes les 15 minutes.
class Push {
  static bool _pret = false;

  static Future<void> demarrer() async {
    try {
      await Firebase.initializeApp();
      _pret = true;
      // canal « atelier » (importance haute) : celui que le serveur indique dans chaque notification
      final p = FlutterLocalNotificationsPlugin();
      await p.initialize(const InitializationSettings(android: AndroidInitializationSettings('@drawable/ic_stat_m')));
      await p.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()?.createNotificationChannel(const AndroidNotificationChannel('atelier', 'Atelier Mika', importance: Importance.high));
      // Toucher d'une notification dont le lien est la fiche Google Play : on l'ouvre (appli ouverte, en arrière-plan ou fermée)
      FirebaseMessaging.onMessageOpenedApp.listen(_ouvrir);
      final premier = await FirebaseMessaging.instance.getInitialMessage();
      if (premier != null) _ouvrir(premier);
      await FirebaseMessaging.instance.requestPermission();
      FirebaseMessaging.instance.onTokenRefresh.listen((_) => enregistrer());
      await enregistrer();
    } catch (_) {}
  }

  static void _ouvrir(RemoteMessage m) {
    final u = '${m.data['url'] ?? ''}';
    if (u.startsWith('https://play.google.com/store/apps/details?id=fr.ateliermika.app')) {
      launchUrl(Uri.parse(u), mode: LaunchMode.externalApplication);
    }
  }

  /// À appeler dès que le client est connecté (et au démarrage)
  static Future<void> enregistrer() async {
    if (!_pret || !Api.connecte) return;
    try {
      final t = await FirebaseMessaging.instance.getToken();
      if (t == null) return;
      final prefs = await SharedPreferences.getInstance();
      final chat = <String, dynamic>{};
      final id = prefs.getString('chat_id') ?? '', jeton = prefs.getString('chat_jeton') ?? '';
      if (id.isNotEmpty) chat['chat'] = {'id': id, 'jeton': jeton};
      final r = await Api.post('/api/push/fcm', {'token': t, ...chat});
      await prefs.setBool('fcm_ok', r.ok);
    } catch (_) {}
  }
}
