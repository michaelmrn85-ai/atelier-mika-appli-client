import 'package:flutter/material.dart';
import 'theme.dart';
import 'etat.dart';
import 'commun.dart';
import 'livraison.dart';

class PanierEcran extends StatelessWidget {
  final bool apercu;
  const PanierEcran({super.key, this.apercu = false});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: etat,
        builder: (_, __) {
          void reprendre() {
            if (apercu) {
              Navigator.of(context).pop();
            } else {
              etat.aller(1);
            }
          }
          if (etat.lignes.isEmpty) {
            return Center(
                child: Padding(
              padding: const EdgeInsets.all(32),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.shopping_cart_outlined, size: 48, color: kG),
                espace(12),
                Text('Votre panier est vide', style: titre(18)),
                espace(16),
                SizedBox(width: 240, child: BoutonVert(apercu ? 'Reprendre la configuration' : 'Voir le catalogue', reprendre)),
              ]),
            ));
          }
          return Column(children: [
            Expanded(
              child: ListView(padding: const EdgeInsets.all(16), children: [
                for (var i = 0; i < etat.lignes.length; i++)
                  Container(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: kT))),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.asset(etat.lignes[i].image, width: 64, height: 64, fit: BoxFit.cover)),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(etat.lignes[i].titre, style: titre(15)),
                          const SizedBox(height: 2),
                          Text(etat.lignes[i].detail, style: texte(13, c: kG)),
                          const SizedBox(height: 6),
                          GestureDetector(
                              onTap: () => etat.supprimer(i),
                              child: Text('Supprimer', style: texte(13, w: FontWeight.w700).copyWith(decoration: TextDecoration.underline))),
                        ]),
                      ),
                      Text(euros(etat.lignes[i].prix), style: titre(16)),
                    ]),
                  ),
                espace(14),
                if (!apercu)
                  GestureDetector(
                    onTap: reprendre, child: Text('← Ajouter un autre produit', style: texte(14.5, w: FontWeight.w700))),
                espace(14),
                Note(const Text('Les travaux d’impression faits à partir de vos fichiers ne sont pas repris ni remboursés (article L.221-28 du Code de la consommation).')),
              ]),
            ),
            BarreTotal([('Total HT', euros(htDe(etat.sousTotal))), ('TVA 20 %', euros(tvaDe(etat.sousTotal)))], euros(etat.sousTotal),
                apercu
                  ? BoutonVert('Reprendre la configuration', reprendre)
                  : BoutonVert('Passer commande', () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const Livraison())))),
          ]);
        },
      );
}
