import 'package:flutter/foundation.dart';
import 'api.dart';

/// Une carte de l'accueil, réglée dans la Gestion (menu Vitrine → Réglages de l'appli).
class CarteVitrine {
  final String nom, sous, img, photo;
  const CarteVitrine(this.nom, this.sous, this.img, this.photo);
}

/// Accueil de l'appli : titre de la section et cartes « Les plus demandés », lus sur le serveur (version PUBLIÉE de la Vitrine).
/// Tant que rien n'est publié (ou si le serveur ne répond pas), ce sont les quatre cartes d'origine qui s'affichent.
/// Un visuel de la bannière (Vitrine) : image seule, texte facultatif sur un cadre plein, lien facultatif vers un produit
class VisuelBan {
  final String cle, titre, sous, bouton, pos, coul, ref;
  final bool dediee; // image fabriquée pour l'appli (même format que le cadre) : remplit le cadre
  const VisuelBan(this.cle, this.titre, this.sous, this.bouton, this.pos, this.coul, this.ref, {this.dediee = false});
}

class Vitrine extends ChangeNotifier {
  static final Vitrine i = Vitrine._();
  Vitrine._();

  String titre = 'Les plus demandés', sousTitre = '';
  List<CarteVitrine>? cartes;   // null = cartes d'origine
  List<VisuelBan> visuels = [];
  int delai = 6;

  /// Bannières de l'accueil : la liste réglée dans la Gestion (Paramétrage › Site), la même que sur le site ; vide = pas de bannière
  bool bansLues = false;
  String vBan = ''; // même adresse d'image entre le préchargement et l'affichage
  Future<void>? _bansEnCours;
  /// Demande les bannières ; un seul appel à la fois, et on recommencera tant qu'elles n'ont pas été lues
  Future<void> bannieres() => _bansEnCours ??= _bannieres().whenComplete(() => _bansEnCours = null);

  Future<void> _bannieres() async {
    final r = await Api.get('/api/site/bannieres', silencieux: true);
    if (!r.ok || r.m['bannieres'] is! List) return;
    bansLues = true;
    vBan = Api.vPhoto;
    visuels = [
      for (final x in r.m['bannieres'] as List)
        if (x is Map && '${x['cle'] ?? ''}'.trim().isNotEmpty) VisuelBan('${x['cleApp'] ?? ''}'.trim().isNotEmpty ? '${x['cleApp']}'.trim() : '${x['cle']}'.trim(), '', '', '', '', '', '', dediee: '${x['cleApp'] ?? ''}'.trim().isNotEmpty)
    ];
    delai = 6;
    notifyListeners();
  }

  Future<void> charger() async {
    final bans = bannieres(); // en même temps que la vitrine : les offres n'attendent plus
    final r = await Api.get('/api/vitrine', silencieux: true);
    await bans;
    if (!r.ok) return;
    final a = r.m['appli'];
    if (a is! Map) return;
    final b = a['banniere'];
    if (false && b is Map && b['images'] is List) {
      final n = DateTime.now();
      final auj = '${n.year}-${n.month.toString().padLeft(2, '0')}-${n.day.toString().padLeft(2, '0')}';
      String t(Map m, String k) => '${m[k] ?? ''}'.trim();
      visuels = [
        for (final im in b['images'] as List)
          if (im is Map && t(im, 'cle').isNotEmpty && (t(im, 'du').isEmpty || t(im, 'du').compareTo(auj) <= 0) && (t(im, 'au').isEmpty || t(im, 'au').compareTo(auj) >= 0))
            VisuelBan(t(im, 'cle'), t(im, 'texte'), t(im, 'sous'), t(im, 'bouton'), t(im, 'pos'), t(im, 'coul'), im['lien'] is Map && (im['lien'] as Map)['type'] == 'produit' ? '${(im['lien'] as Map)['ref'] ?? ''}' : '')
      ];
      delai = b['delai'] is num ? (b['delai'] as num).toInt() : 6;
      notifyListeners();
    }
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
