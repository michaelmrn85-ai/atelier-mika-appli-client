import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';
import 'api.dart';

final _plugin = FlutterLocalNotificationsPlugin();
const _tache = 'am-client-verif';

@pragma('vm:entry-point')
void notifDispatcher() {
  Workmanager().executeTask((task, input) async {
    try {
      await Notif.verifier();
    } catch (_) {}
    return true;
  });
}

/// Notifications sur le téléphone du client (même appli fermée, vérification toutes les 15 minutes) :
/// changement d'étape de sa commande et BAT à valider. Évite d'envoyer des e-mails.
class Notif {
  static Future<void> demarrer() async {
    try {
      await Workmanager().initialize(notifDispatcher);
      await Workmanager().registerPeriodicTask(_tache, _tache, frequency: const Duration(minutes: 15), constraints: Constraints(networkType: NetworkType.connected));
    } catch (_) {}
  }

  static Future<void> _init() => _plugin.initialize(const InitializationSettings(android: AndroidInitializationSettings('@drawable/ic_stat_m')));

  /// À appeler quand le client est connecté : demande l'autorisation d'afficher des notifications
  static Future<void> autoriser() async {
    try {
      await _init();
      await _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()?.requestNotificationsPermission();
    } catch (_) {}
  }

  static Future<void> _montrer(int id, String t, String c) async {
    await _init();
    await _plugin.show(id, t, c, const NotificationDetails(android: AndroidNotificationDetails('commande', 'Ma commande', importance: Importance.high, priority: Priority.high)));
  }

  static Future<void> verifier() async {
    await Api.init();
    if (!Api.connecte) return;
    final d = await Api.get('/api/compte/documents', silencieux: true);
    if (!d.ok || d.m['web'] is! List) return;
    final p = await SharedPreferences.getInstance();
    final avant = p.getStringList('notif_etat');
    final etat = <String>[];
    final changements = <String>[];
    var bat = false;
    for (final x in d.m['web'] as List) {
      if (x is! Map) continue;
      final cle = '${x['cle']}';
      final st = '${x['statut'] ?? ''}';
      final b = x['bat'] is Map && (x['bat'] as Map)['statut'] == 'attente';
      etat.add('$cle|$st|${b ? 'bat' : ''}');
      if (avant != null && !avant.contains('$cle|$st|${b ? 'bat' : ''}')) {
        if (b) {
          bat = true;
        } else {
          final num = '${x['code'] ?? ''}'.isEmpty ? '' : ' ${x['code']}';
          changements.add('Commande$num : $st');
        }
      }
    }
    await p.setStringList('notif_etat', etat);
    // Réponses de l'atelier dans le chat (la conversation est identifiée par son numéro et son jeton, gardés sur le téléphone)
    var reponse = false;
    final fcmOk = p.getBool('fcm_ok') ?? false;
    final cid = p.getString('chat_id') ?? '', cj = p.getString('chat_jeton') ?? '';
    if (cid.isNotEmpty && !fcmOk) {
      final c = await Api.get('/api/chat/$cid', entetes: {'x-chat-jeton': cj}, silencieux: true);
      if (c.ok && c.m['messages'] is List) {
        final n = (c.m['messages'] as List).where((m) => m is Map && m['de'] != 'client').length;
        final vu = p.getInt('notif_chat_n');
        await p.setInt('notif_chat_n', n);
        if (vu != null && n > vu) reponse = true;
      }
    }
    if (reponse) await _montrer(12, 'L’atelier vous a répondu', 'Ouvrez le chat pour lire le message.');
    if (bat) await _montrer(10, 'BAT à valider', 'Vérifiez le texte, les couleurs et le format avant l’impression.');
    if (changements.isNotEmpty) await _montrer(11, 'Votre commande avance', changements.first);
  }
}
