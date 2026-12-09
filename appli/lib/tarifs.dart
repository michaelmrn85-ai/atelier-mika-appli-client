import 'api.dart';

class Tarifs {
  static List<Map> supportsGestion = [];
  static List<Map> produitsGestion = [];
  static bool catalogueCharge = false;

  static String categorieSupport(Map groupe) {
    final nom = (groupe['produit'] ?? '').toString().toLowerCase();
    if (nom.startsWith('flyer')) return 'Flyers';
    if (nom.startsWith('carte de visite') || nom.startsWith('cartes de visite')) return 'Cartes';
    return '';
  }
  static Future<void> chargerBache() async {

    final r = await Api.get('/api/produits-v2?canal=appli');
    if (r.ok && r.m['produits'] is List) {
      catalogueCharge = true;
      produitsGestion = [for (final p in r.m['produits'] as List) if (p is Map && p['actifAppli'] != false) p];
      supportsGestion = [];
      if (r.m['supports'] is List) {
        supportsGestion = [for (final s in r.m['supports'] as List) if (s is Map) Map<String, dynamic>.from(s)];
      }
    }
  }

}
