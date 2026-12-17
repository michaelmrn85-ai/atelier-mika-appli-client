import 'package:flutter/material.dart';
import 'familles.dart';

/// Ancien écran flyers / cartes : ils s'ouvrent maintenant depuis la famille « Supports com' » (catalogue de la Gestion).
/// Fichier conservé uniquement pour ne rien casser ; peut être supprimé.
class Support extends StatelessWidget {
  final String type;
  const Support({super.key, required this.type});
  @override
  Widget build(BuildContext context) => const PageFamille('supports');
}
