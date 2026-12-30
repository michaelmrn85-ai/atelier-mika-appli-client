import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'api.dart';
import 'etat.dart';
import 'chat.dart';
import 'ma_reception.dart';
import 'compte_ecrans.dart';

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
      // 30/12/2026 : toucher la notification affichée appli ouverte mène aussi à la bonne page
      await p.initialize(const InitializationSettings(android: AndroidInitializationSettings('@drawable/ic_stat_m')), onDidReceiveNotificationResponse: (r) {
        final x = (r.payload ?? '').split('|');
        _aller(x.isNotEmpty ? x[0] : '', x.length > 1 ? x.sublist(1).join('|') : '');
      });
      await p.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()?.createNotificationChannel(const AndroidNotificationChannel('atelier', 'Atelier Mika', importance: Importance.high));
      // Toucher d'une notification dont le lien est la fiche Google Play : on l'ouvre (appli ouverte, en arrière-plan ou fermée)
      FirebaseMessaging.onMessageOpenedApp.listen(_ouvrir);
      // Appli ouverte (maquette Z, 21/12/2026) : la notification s'affiche quand même, et les commandes se rechargent tout de suite
      FirebaseMessaging.onMessage.listen((m) {
        etat.actualiserSuivi();
        final n = m.notification;
        if (n != null) {
          p.show(m.hashCode, n.title, n.body, const NotificationDetails(android: AndroidNotificationDetails('atelier', 'Atelier Mika', importance: Importance.high, priority: Priority.high, icon: '@drawable/ic_stat_m')), payload: '${m.data['tag'] ?? ''}|${m.data['url'] ?? ''}');
        }
      });
      final premier = await FirebaseMessaging.instance.getInitialMessage();
      if (premier != null) Future.delayed(const Duration(milliseconds: 1500), () => _ouvrir(premier));
      await FirebaseMessaging.instance.requestPermission();
      FirebaseMessaging.instance.onTokenRefresh.listen((_) => enregistrer());
      await enregistrer();
    } catch (_) {}
  }

  static void _ouvrir(RemoteMessage m) => _aller('${m.data['tag'] ?? ''}', '${m.data['url'] ?? ''}');

  /// Notification d'une commande (tag commande-<id>) : la commande s'ouvre directement avec ses étapes
  static Future<void> _commande(String id) async {
    final nav = navCle.currentState;
    if (nav == null) return;
    nav.popUntil((r) => r.isFirst);
    Map<String, dynamic>? trouver() => etat.commandesWeb.where((w) => w['cle'] == 'site:$id' || '${w['id'] ?? ''}' == id).firstOrNull;
    var o = trouver();
    if (o == null) {
      await etat.actualiserSuivi();
      if (etat.commandesWeb.isEmpty) await etat.charger();
      o = trouver();
    }
    final n = navCle.currentState;
    if (n == null) return;
    n.push(MaterialPageRoute(builder: (_) => o != null ? CommandeDetail(Map<String, dynamic>.from(o)) : const CommandesEcran()));
  }

  static void _aller(String tag, String u) {
    final cmd = RegExp(r'^commande-(.+)$').firstMatch(tag);
    if (cmd != null) {
      _commande(cmd.group(1)!);
      return;
    }
    if (u.startsWith('https://play.google.com/store/apps/details?id=fr.ateliermika.app')) {
      launchUrl(Uri.parse(u), mode: LaunchMode.externalApplication);
      return;
    }
    // Lien de paiement (maquette 3.4) : la page de paiement s'ouvre dans le navigateur (le client choisit acompte ou totalité)
    if (RegExp(r'^/payer/[A-Z0-9]{5}$').hasMatch(u)) {
      launchUrl(Uri.parse('https://atelier-mika.fr$u'), mode: LaunchMode.externalApplication);
      return;
    }
    // Toucher d'une notification : on ouvre directement la page concernée (compte, messagerie, accueil)
    etat.actualiserSuivi();
    final nav = navCle.currentState;
    if (nav == null) return;
    final rec = RegExp(r'^/ma-reception\.html\?t=([a-f0-9]{40})').firstMatch(u);
    if (rec != null) {
      // Demande « Comment recevoir votre commande ? » (AB2) : on ouvre directement l'écran du choix
      nav.popUntil((r) => r.isFirst);
      nav.push(MaterialPageRoute(builder: (_) => MaReception(rec.group(1)!)));
    } else if (u.startsWith('/mon-compte')) {
      nav.popUntil((r) => r.isFirst);
      etat.aller(4);
    } else if (u.startsWith('/contact')) {
      nav.popUntil((r) => r.isFirst);
      nav.push(MaterialPageRoute(builder: (_) => const Chat()));
    } else {
      nav.popUntil((r) => r.isFirst);
      etat.aller(0);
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
