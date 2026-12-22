import 'dart:io';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'api.dart';
import 'theme.dart';

/// Maquette AR (22/12/2026) : « ✎ Modifier » dans le panier rouvre le parcours du produit avec les fichiers et les choix du client.
/// Le panier prépare la reprise (fichiers téléchargés depuis le serveur), le parcours la prend à son ouverture,
/// et la nouvelle ligne prend la place de l'ancienne (Etat.remplace).
class Reprise {
  final String id;
  final Map spec;
  final List<(String, String)> fichiers; // (chemin local, nom)
  Reprise(this.id, this.spec, this.fichiers);

  static Reprise? _r;
  static Reprise? prendre() {
    final r = _r;
    _r = null;
    return r;
  }

  /// Télécharge les fichiers de la ligne et renvoie la page du parcours (mêmes liens que le site)
  static Future<String> preparer(String id) async {
    final r = await Api.get('/api/commande-v2/reprise?id=${Uri.encodeComponent(id)}&panierId=${Uri.encodeComponent(await Api.panierId())}');
    if (!r.ok) throw Exception(r.erreur);
    final dir = await getTemporaryDirectory();
    final L = <(String, String)>[];
    for (final x in (r.m['fichiers'] as List? ?? const []).whereType<Map>()) {
      final g = await Api.get('${x['url']}');
      if (!g.ok || g.octets.isEmpty) throw Exception('Votre fichier n’est plus disponible : retirez ce produit et ajoutez-le de nouveau.');
      final nom = '${x['nom']}';
      final f = File('${dir.path}/modif_${DateTime.now().microsecondsSinceEpoch}_${nom.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_')}');
      await f.writeAsBytes(g.octets);
      L.add((f.path, nom));
    }
    if (L.isEmpty) throw Exception('Ce produit ne se modifie pas : retirez-le et ajoutez-le de nouveau.');
    _r = Reprise(id, Map.from(r.m['spec'] as Map), L);
    return '${r.m['page']}';
  }

  /// Attend que le parcours ait chargé ses tarifs
  static Future<void> attendre(bool Function() pret) async {
    for (var i = 0; i < 150 && !pret(); i++) {
      await Future.delayed(const Duration(milliseconds: 200));
    }
  }
}

/// Bandeau vert en haut du parcours : « Vous modifiez un produit du panier »
class BandeauModif extends StatelessWidget {
  const BandeauModif({super.key});
  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.fromLTRB(14, 11, 14, 11),
        decoration: BoxDecoration(color: kD, border: Border.all(color: const Color(0xFFBFE9A0), width: 1.5), borderRadius: BorderRadius.circular(14)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [const Icon(Icons.edit_outlined, size: 16, color: kN), const SizedBox(width: 6), Flexible(child: Text('Vous modifiez un produit du panier', style: titre(13.5)))]),
          const SizedBox(height: 2),
          Text('Vos fichiers et vos choix sont repris. Changez ce que vous voulez.', style: texte(12.5, c: kG)),
        ]),
      );
}
