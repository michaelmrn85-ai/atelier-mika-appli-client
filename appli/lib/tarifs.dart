import 'api.dart';
import 'supports_data.dart';

/// Tarifs d'impression de documents : lus en direct sur le serveur (/api/tarifs, les mêmes que la Gestion et le site).
/// Prix TTC au centime ; le prix définitif est recalculé par le serveur avec le vrai nombre de pages du fichier.
class Tarifs {
  static Map<String, dynamic> _prix = {};
  static bool lu = false;

  static const _noms = ['1 à 9 ex.', '10 à 99 ex.', '100 à 499 ex.', '500 à 999 ex.', '1000 ex. et +'];
  static const _seuils = [1, 10, 100, 500, 1000];
  // Valeurs de secours (celles du site) si le serveur ne répond pas
  static const _defaut = {
    'Impression N&B A4/A5': [0.08, 0.07, 0.06, 0.05, 0.04],
    'Impression Couleur A4/A5': [0.26, 0.23, 0.19, 0.15, 0.12],
    'Impression N&B A3': [0.16, 0.14, 0.12, 0.10, 0.08],
    'Impression Couleur A3': [0.52, 0.46, 0.38, 0.30, 0.24],
  };

  /// Produits de la Gestion : prix de la bâche au m² (TTC) et produits « Support com' » créés dans la Gestion ; rien n'est écrit dans l'appli
  static double bacheM2 = 0;
  static List<Map> supportsGestion = [];
  static bool _produitsLus = false;
  static Future<void> chargerBache() async {
    if (_produitsLus) return;
    final r = await Api.get('/api/produits-v2');
    if (r.ok && r.m['produits'] is List) {
      for (final p in r.m['produits'] as List) {
        if (p is Map && p['famille'] == 'bache' && p['actifAppli'] != false && p['ttc'] is num) bacheM2 = (p['ttc'] as num).toDouble();
      }
      if (r.m['supports'] is List) {
        supportsGestion = [for (final s in r.m['supports'] as List) if (s is Map) Map<String, dynamic>.from(s)];
      }
      _produitsLus = true;
    }
  }

  static Future<void> charger() async {
    if (lu) return;
    final r = await Api.get('/api/tarifs');
    if (r.ok && r.m['prix'] is Map) {
      _prix = Map<String, dynamic>.from(r.m['prix'] as Map);
      lu = true;
    }
  }

  /// Prix unitaire d'une page (en euros) pour ce palier
  static double _pu(String base, int faces) {
    var k = 0;
    for (var i = 0; i < _seuils.length; i++) {
      if (faces >= _seuils[i]) k = i;
    }
    final v = _prix['$base — ${_noms[k]}'];
    return v is num ? v.toDouble() : _defaut[base]![k];
  }

  /// Total indicatif en centimes : format a5 | a4 | a3, couleur ou noir et blanc
  static int impression({required String format, required bool couleur, required int pages, required int qte}) {
    final a3 = format == 'a3';
    final base = 'Impression ${couleur ? 'Couleur' : 'N&B'} ${a3 ? 'A3' : 'A4/A5'}';
    final faces = pages * qte;
    return (faces * _pu(base, faces) * 100).round();
  }

  // ---------- impression de documents : papier, plastification, reliure spirale (mêmes règles que le site) ----------
  static double _plast(bool a3) {
    final v = _prix[a3 ? 'Plastification A3' : 'Plastification A5/A4'];
    return v is num ? v.toDouble() : (a3 ? 1.80 : 0.90);
  }

  static const _reliure = [(50, 1.70), (100, 2.40), (200, 3.80), (1000000, 4.20)];
  static double _tarifReliure(int pages) => _reliure.firstWhere((x) => pages <= x.$1).$2;

  /// Total indicatif en centimes : impression + supplément papier par feuille + plastification par feuille + reliure par exemplaire (pas de reliure en A3)
  static int document({required String format, required bool couleur, required int pages, required int qte, required bool rv, required String papier, required bool plast, required bool relie, required bool couverture, int? pagesCouleur}) {
    final a3 = format == 'a3';
    final feuilles = qte * (rv ? (pages / 2).ceil() : pages);
    var t = pagesCouleur == null ? impression(format: format, couleur: couleur, pages: pages, qte: qte) : (pagesCouleur > 0 ? impression(format: format, couleur: true, pages: pagesCouleur, qte: qte) : 0) + (pages > pagesCouleur ? impression(format: format, couleur: false, pages: pages - pagesCouleur, qte: qte) : 0);
    t += _c(_sp(papier, a3) * feuilles);
    if (plast) t += _c(_plast(a3) * feuilles);
    if (relie && !a3) {
      t += _c(_tarifReliure(pages) * qte);
      if (couverture) t += _c(0.35 * qte);
    }
    return t;
  }

  // ---------- supports de communication (flyers, cartes de visite) ----------
  static const qtesSupport = [50, 100, 250, 500, 1000];
  // Noms des prix dans la Gestion : [recto, recto-verso]
  static const nomsSupport = {
    'flyer_a6': ['Flyer A6 Recto', 'Flyer A6 Recto/Verso'],
    'flyer_a5': ['Flyer A5 Recto', 'Flyer A5 Recto/Verso'],
    'carte_droit': ['Carte de visite Recto', 'Carte de visite Recto/Verso'],
    'carte_arrondi': ['Carte de visite Recto coins arrondis', 'Carte de visite Recto/Verso coins arrondis'],
  };
  /// Prix TTC (centimes) d'un support pour une quantité de la grille : tarif en direct de la Gestion s'il existe, sinon celui du site
  static int support(String cle, bool rectoVerso, int qte) {
    final sp = supports.firstWhere((x) => x.cle == cle);
    final i = qtesSupport.indexOf(qte) < 0 ? 0 : qtesSupport.indexOf(qte);
    final tab = rectoVerso && sp.rv.isNotEmpty ? sp.rv : sp.recto;
    final noms = nomsSupport[cle];
    final v = noms == null ? null : _prix['${noms[rectoVerso && sp.rv.isNotEmpty ? 1 : 0]} — $qte ex.'];
    return (((v is num ? v.toDouble() : tab[i])) * 100).round();
  }

  // ---------- plans (90 g) et affiches (180 g) au traceur ----------
  static const _traceur = {
    'a3': [2.00, 4.00],
    'a2': [4.00, 6.00],
    'a1': [6.50, 10.00],
  };
  static const _nomsTraceur = {
    'a3': ['Plan A3 (90g)', 'Affiche A3 (180g)'],
    'a2': ['Plan A2 (90g)', 'Affiche A2 (180g)'],
    'a1': ['Plan A1 (90g)', 'Affiche A1 (180g)'],
  };

  /// Prix TTC (centimes) : prix unitaire du format × pages × exemplaires
  static int traceur({required String format, required bool affiche, required int pages, required int qte}) {
    final j = affiche ? 1 : 0;
    final v = _prix[_nomsTraceur[format]![j]];
    final pu = v is num ? v.toDouble() : _traceur[format]![j];
    return (pages * qte * pu * 100).round();
  }

  // ---------- livrets, brochures et dépliants faits à l'atelier (feuilles pliées en deux) ----------
  // format 'a5' (livret) = feuilles A4 pliées ; 'a4' (brochure) = feuilles A3 pliées. Même calcul que le site :
  // impression + supplément papier PAR FEUILLE + agrafage par exemplaire. Le serveur recalcule le prix définitif.
  static const _supp = {'80g': 0.0, '90g': 0.03, '100g': 0.03, '120g': 0.05, '160g': 0.07, '200g': 0.09, '250g': 0.13, '300g': 0.15, 'gloss_135g': 0.11};
  static const _suppA3 = {'80g': 0.0, '90g': 0.06, '100g': 0.06, '120g': 0.10, '160g': 0.14, '200g': 0.18, '250g': 0.26, '300g': 0.30, 'gloss_135g': 0.22};
  static double _sp(String g, bool a3) {
    if (g == '80g') return 0;
    final nom = g == 'gloss_135g' ? 'Gloss 125g' : g;
    final v = _prix[a3 ? 'Supp. papier A3 $nom' : 'Supp. papier $nom'];
    return v is num ? v.toDouble() : (a3 ? _suppA3 : _supp)[g] ?? 0;
  }

  static int _c(double x) => (x * 100).round();

  static int brochure({required bool a3, required int pages, required int qte, required String couv, required String inter, required bool couvNb, required bool intNb}) {
    final p = ((pages / 4).round() * 4).clamp(8, 60);
    final inte = p ~/ 4 - 1;
    String base(bool nb) => 'Impression ${nb ? 'N&B' : 'Couleur'} ${a3 ? 'A3' : 'A4/A5'}';
    final fc = 2 * qte;
    var t = _c(_pu(base(couvNb), fc) * fc) + _c(_sp(couv, a3) * qte);
    if (inte > 0) {
      final fi = inte * 2 * qte;
      t += _c(_pu(base(intNb), fi) * fi) + _c(_sp(inter, a3) * inte * qte);
      final ag = _prix['Agrafage'];
      t += _c((ag is num ? ag.toDouble() : 0.02) * qte);
    }
    return t;
  }

  static int depliant({required bool a3, required int qte, required String papier, required bool nb}) {
    final base = 'Impression ${nb ? 'N&B' : 'Couleur'} ${a3 ? 'A3' : 'A4/A5'}';
    final f = 2 * qte;
    return _c(_pu(base, f) * f) + _c(_sp(papier, a3) * qte);
  }

  // ---------- photos (papier brillant) : prix unitaire × quantité ----------
  static const _nomsPhoto = ['Photo Brillant 10x15', 'Photo Brillant 13x18', 'Photo Brillant A4'];
  static const _photoDefaut = [0.47, 0.73, 1.94];
  static int photo(int taille, int qte) {
    final v = _prix[_nomsPhoto[taille]];
    return (((v is num ? v.toDouble() : _photoDefaut[taille])) * 100).round() * qte;
  }
}
