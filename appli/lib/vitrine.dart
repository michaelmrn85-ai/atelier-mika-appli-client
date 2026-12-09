import 'package:flutter/foundation.dart';
import 'api.dart';

/// Une carte de l'accueil, réglée dans la Gestion (menu Vitrine → Réglages de l'appli).
class CarteVitrine {
  final String nom, sous, img, photo;
  const CarteVitrine(this.nom, this.sous, this.img, this.photo);
}

/// Accueil de l'appli : titre de la section et cartes « Les plus demandés », lus sur le serveur (version PUBLIÉE de la Vitrine).
/// Tant que rien n'est publié (ou si le serveur ne répond pas), ce sont les quatre cartes d'origine qui s'affichent.
class Vitrine extends ChangeNotifier {
  static final Vitrine i = Vitrine._();
  Vitrine._();

  String titre = 'Les plus demandés', sousTitre = '';
  List<CarteVitrine>? cartes;   // null = cartes d'origine

  Future<void> charger() async {
    final r = await Api.get('/api/vitrine');
    if (!r.ok) return;
    final a = r.m['appli'];
    if (a is! Map) return;
    final s = a['sections'];
    if (s is! List || s.isEmpty || s.first is! Map) return;
    final z = s.first as Map;
    final t = z['tuiles'];
    if (t is! List || t.isEmpty) return;
    final liste = <CarteVitrine>[];
    for (final c in t) {
      if (c is! Map) continue;
      final nom = '${c['nom'] ?? ''}'.trim();
      if (nom.isEmpty) continue;
      liste.add(CarteVitrine(nom, '${c['sub'] ?? ''}'.trim(), '${c['img'] ?? ''}'.trim(), '${c['photo'] ?? ''}'.trim()));
    }
    if (liste.isEmpty) return;
    final ti = '${z['titre'] ?? ''}'.trim();
    titre = ti.isEmpty ? 'Les plus demandés' : ti;
    sousTitre = '${z['sub'] ?? ''}'.trim();
    cartes = liste;
    notifyListeners();
  }
}
