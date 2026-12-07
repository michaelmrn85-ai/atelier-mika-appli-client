import 'package:flutter/material.dart';
import 'fichiers.dart';

/// Flyers et cartes de visite : écran « Mes fichiers » (plusieurs fichiers, validés un par un)
class Support extends StatelessWidget {
  final String type; // flyers | cartes
  const Support({super.key, required this.type});
  @override
  Widget build(BuildContext context) => MesFichiers(ProdSupport(type));
}
