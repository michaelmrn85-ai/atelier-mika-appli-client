import 'package:flutter/material.dart';
import 'fichiers.dart';

/// Impression de documents, plans et affiches : écran « Mes fichiers » (plusieurs fichiers, validés un par un)
class Deposer extends StatelessWidget {
  final String type; // documents | plans | affiches
  const Deposer({super.key, this.type = 'documents'});
  @override
  Widget build(BuildContext context) => MesFichiers(ProdImpression(type));
}
