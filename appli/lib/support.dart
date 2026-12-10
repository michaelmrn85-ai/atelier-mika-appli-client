import 'package:flutter/material.dart';
import 'catalogue.dart';
import 'theme.dart';

/// Accès direct aux variantes actives des flyers ou cartes de visite.
class Support extends StatelessWidget {
  final String type; // flyers | cartes
  const Support({super.key, required this.type});
  @override
  Widget build(BuildContext context) => Scaffold(appBar: Haut(titreTxt: type == 'flyers' ? 'Flyers' : 'Cartes de visite', retour: true), body: Catalogue(filtreInitial: type == 'flyers' ? 'Flyers' : 'Cartes'));
}
