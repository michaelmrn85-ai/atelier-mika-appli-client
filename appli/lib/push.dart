import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'api.dart';
import 'etat.dart';

/// Notifications instantanées (Firebase) : le serveur envoie directement, même appli fermée.
/// Sans Firebase (fichier absent), l'appli continue avec la vérification toutes les 15 minutes.
class Push {
  static bool _pret = false;
  static void ouvrir(String? url) {
    final chemin = Uri.tryParse(url ?? '')?.path;
    if (chemin == null || chemin.isEmpty) return;
    if (chemin == '/contact.html') {
      etat.aller(3);
    } else if (chemin == '/mon-compte.html' || chemin == '/compte.html' || chemin.startsWith('/api/compte/')) {
      if (Api.connecte) etat.aller(4);
    } else {
      etat.aller(0);
    }
  }

  static Future<void> demarrer() async {
    try {
      await Firebase.initializeApp();
      _pret = true;
      // canal « atelier » (importance haute) : celui que le serveur indique dans chaque notification
      final p = FlutterLocalNotificationsPlugin();
      await p.initialize(const InitializationSettings(android: AndroidInitializationSettings('@mipmap/ic_launcher')), onDidReceiveNotificationResponse: (r) => ouvrir(r.payload));
      FirebaseMessaging.onMessageOpenedApp.listen((m) => ouvrir(m.data['url']?.toString()));
      final initial = await FirebaseMessaging.instance.getInitialMessage();
      final local = await p.getNotificationAppLaunchDetails();
      if (initial != null) {
        ouvrir(initial.data['url']?.toString());
      } else if (local?.didNotificationLaunchApp == true) {
        ouvrir(local?.notificationResponse?.payload);
      }
      await p.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()?.createNotificationChannel(const AndroidNotificationChannel('atelier', 'Atelier Mika', importance: Importance.high));
      // Android ne présente pas automatiquement les notifications FCM au premier plan.
      FirebaseMessaging.onMessage.listen((message) async {
        final n = message.notification;
        if (n == null) return;
        await p.show(
          (message.messageId ?? DateTime.now().toIso8601String()).hashCode & 0x7fffffff,
          n.title, n.body,
          const NotificationDetails(android: AndroidNotificationDetails('atelier', 'Atelier Mika', importance: Importance.high, priority: Priority.high)),
          payload: message.data['url']?.toString(),
        );
      });
      FirebaseMessaging.instance.onTokenRefresh.listen((_) => enregistrer());
      await FirebaseMessaging.instance.requestPermission();
      await enregistrer();
    } catch (_) {}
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
      if (r.ok) await prefs.setString('fcm_token', t);
      await prefs.setBool('fcm_ok', r.ok);
    } catch (_) {}
  }
}
