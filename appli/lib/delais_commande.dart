import 'api.dart';
import 'etat.dart';

/// Demande au serveur les délais de la commande complète.
Future<Map<String, dynamic>> chargerDelaisCommande(List<Ligne> lignes) async {
  if (lignes.isEmpty) return {};
  var fabrication = 0;
  var fabricationMinutes = 0;
  for (final ligne in lignes) {
    final texte = ligne.delaiProduction;
    if (texte == 'sous 1 h à l’atelier') {
      if (fabricationMinutes < 60) fabricationMinutes = 60;
      continue;
    }
    final minutes = RegExp(r'^sous (\d+) min à l’atelier$').firstMatch(texte);
    if (minutes != null) {
      final duree = int.parse(minutes.group(1)!);
      if (duree > fabricationMinutes) fabricationMinutes = duree;
      continue;
    }
    final match =
        RegExp(r'^(\d+) jours? ouvrés?$').firstMatch(ligne.delaiProduction);
    if (match == null) return {};
    final jours = int.parse(match.group(1)!);
    if (jours > fabrication) fabrication = jours;
  }
  final r = await Api.get(
      '/api/appli/delais-livraison?fabrication=$fabrication&fabricationMinutes=$fabricationMinutes');
  return r.ok ? Map<String, dynamic>.from(r.m) : {};
}

String? texteEstimation(Map<String, dynamic> delais, String mode) {
  final valeur = delais[mode];
  final texte = valeur is Map ? valeur['texte'] : null;
  return texte is String && texte.trim().isNotEmpty ? texte : null;
}
