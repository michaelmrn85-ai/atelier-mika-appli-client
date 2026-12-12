import 'package:flutter/foundation.dart';
import 'api.dart';

/// Horaires de l'atelier et du chat : réglés dans la Gestion (Paramètres → Horaires du site), lus sur le serveur.
/// Valeurs de secours si le serveur ne répond pas.
class Horaires extends ChangeNotifier {
  static final Horaires i = Horaires._();
  Horaires._();

  // 0 = dimanche … 6 = samedi ; plages en minutes depuis minuit
  Map<int, List<List<int>>> semaine = {
    0: [],
    1: [[540, 1080]],
    2: [[540, 1080]],
    3: [[540, 1080]],
    4: [[540, 1080]],
    5: [[540, 1080]],
    6: [],
  };
  int chatDebut = 420, chatFin = 1380;
  // Message d'accueil réglé dans la Gestion : rien ne s'affiche tant qu'il est vide ou décoché
  bool infoActive = false;
  String infoTitre = '', infoTexte = '';

  Future<void> charger() async {
    final r = await Api.get('/api/horaires', silencieux: true);
    if (!r.ok) return;
    final s = r.m['semaine'];
    if (s is Map) {
      final n = <int, List<List<int>>>{};
      for (var d = 0; d < 7; d++) {
        final l = s['$d'];
        n[d] = [
          if (l is List)
            for (final p in l)
              if (p is List && p.length >= 2) [(p[0] as num).round(), (p[1] as num).round()],
        ];
      }
      semaine = n;
    }
    final c = r.m['chat'];
    if (c is Map && c['debut'] is num && c['fin'] is num) {
      chatDebut = (c['debut'] as num).round();
      chatFin = (c['fin'] as num).round();
    }
    final i = r.m['info'];
    if (i is Map) {
      infoTitre = '${i['titre'] ?? ''}'.trim();
      infoTexte = '${i['texte'] ?? ''}'.trim();
      infoActive = i['actif'] == true && (infoTitre.isNotEmpty || infoTexte.isNotEmpty);
    }
    notifyListeners();
  }

  static String _h(int m) => m % 60 == 0 ? '${m ~/ 60} h' : '${m ~/ 60} h ${(m % 60).toString().padLeft(2, '0')}';
  static String _plage(List<List<int>> p) => p.map((r) => '${_h(r[0])} – ${_h(r[1])}').join(' et ');

  /// « Lun, mer, jeu, ven 9 h – 18 h · Mar 9 h – 17 h » : jours regroupés selon leurs horaires
  String get texteAtelier {
    const noms = {1: 'Lun', 2: 'Mar', 3: 'Mer', 4: 'Jeu', 5: 'Ven', 6: 'Sam', 0: 'Dim'};
    final groupes = <String, List<String>>{};
    for (final d in [1, 2, 3, 4, 5, 6, 0]) {
      final p = semaine[d] ?? [];
      if (p.isEmpty) continue;
      groupes.putIfAbsent(_plage(p), () => []).add(noms[d]!);
    }
    if (groupes.isEmpty) return 'Horaires : nous contacter';
    return groupes.entries.map((e) {
      final j = e.value;
      final t = (j.length == 5 && j.first == 'Lun' && j.last == 'Ven')
          ? 'Lun – ven'
          : j.first + (j.length > 1 ? ', ${j.skip(1).map((x) => x.toLowerCase()).join(', ')}' : '');
      return '$t ${e.key}';
    }).join(' · ');
  }

  String get texteChat => 'de ${_h(chatDebut)} à ${_h(chatFin)}';

  /// Heure de Paris (UTC+1 l'hiver, UTC+2 du dernier dimanche de mars au dernier dimanche d'octobre)
  static int _dernierDimanche(int an, int mois) {
    final d = DateTime.utc(an, mois + 1, 0);
    return d.day - (d.weekday % 7);
  }

  bool get chatOuvert {
    final u = DateTime.now().toUtc();
    final debut = DateTime.utc(u.year, 3, _dernierDimanche(u.year, 3), 1);
    final fin = DateTime.utc(u.year, 10, _dernierDimanche(u.year, 10), 1);
    final p = u.add(Duration(hours: !u.isBefore(debut) && u.isBefore(fin) ? 2 : 1));
    final m = p.hour * 60 + p.minute;
    return m >= chatDebut && m < chatFin;
  }
}
