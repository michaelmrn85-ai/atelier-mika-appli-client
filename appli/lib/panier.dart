import 'package:flutter/material.dart';
import 'theme.dart';
import 'etat.dart';
import 'commun.dart';
import 'livraison.dart';
import 'delais_commande.dart';

class PanierEcran extends StatefulWidget {
  final bool apercu;
  const PanierEcran({super.key, this.apercu = false});
  @override
  State<PanierEcran> createState() => _PanierEcranState();
}

class _PanierEcranState extends State<PanierEcran> {
  late Future<Map<String, dynamic>> _delais;
  List<Ligne> _lignes = const [];
  bool get apercu => widget.apercu;

  @override
  void initState() {
    super.initState();
    _actualiser();
    etat.addListener(_surPanier);
  }

  void _actualiser() {
    _lignes = List.of(etat.lignes);
    _delais = chargerDelaisCommande(_lignes);
  }

  void _surPanier() {
    if (_lignes.length != etat.lignes.length ||
        _lignes.asMap().entries.any((e) => e.value != etat.lignes[e.key])) {
      setState(_actualiser);
    }
  }

  @override
  void dispose() {
    etat.removeListener(_surPanier);
    super.dispose();
  }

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
                SizedBox(
                    width: 240,
                    child: BoutonVert(
                        apercu
                            ? 'Reprendre la configuration'
                            : 'Voir le catalogue',
                        reprendre)),
              ]),
            ));
          }
          return Column(children: [
            Expanded(
              child: ListView(padding: const EdgeInsets.all(16), children: [
                for (var i = 0; i < etat.lignes.length; i++)
                  Container(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    decoration: const BoxDecoration(
                        border: Border(bottom: BorderSide(color: kT))),
                    child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: Image.asset(etat.lignes[i].image,
                                  width: 64, height: 64, fit: BoxFit.cover)),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(etat.lignes[i].titre, style: titre(15)),
                                  const SizedBox(height: 2),
                                  Text(etat.lignes[i].detail,
                                      style: texte(13, c: kG)),
                                  const SizedBox(height: 6),
                                  GestureDetector(
                                      onTap: () => etat.supprimer(i),
                                      child: Text('Supprimer',
                                          style: texte(13, w: FontWeight.w700)
                                              .copyWith(
                                                  decoration: TextDecoration
                                                      .underline))),
                                ]),
                          ),
                          Text(euros(etat.lignes[i].prix), style: titre(16)),
                        ]),
                  ),
                espace(14),
                if (!apercu)
                  GestureDetector(
                      onTap: reprendre,
                      child: Text('← Ajouter un autre produit',
                          style: texte(14.5, w: FontWeight.w700))),
                espace(14),
                FutureBuilder<Map<String, dynamic>>(
                  future: _delais,
                  builder: (context, estimation) {
                    final delais = estimation.data ?? {};
                    final attente =
                        estimation.connectionState != ConnectionState.done;
                    return Note(Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(children: [
                            const Icon(Icons.calendar_today_outlined, size: 18),
                            const SizedBox(width: 8),
                            Expanded(
                                child:
                                    Text('Dates estimées', style: titre(14))),
                          ]),
                          espace(8),
                          if (attente)
                            Text('Calcul des dates…', style: texte(13))
                          else ...[
                            Text(
                                texteEstimation(delais, 'retrait') ??
                                    'Date de retrait à confirmer.',
                                style: texte(13)),
                            espace(6),
                            Text(
                                'Mondial Relay · ${texteEstimation(delais, 'relais') ?? 'Date de livraison à confirmer.'}',
                                style: texte(13)),
                            espace(6),
                            Text(
                                'Livraison locale · ${texteEstimation(delais, 'atelier') ?? 'Date de livraison à confirmer.'}',
                                style: texte(13)),
                            espace(6),
                            Text('Modes disponibles selon l’adresse',
                                style: texte(12, c: kG)),
                          ],
                        ]));
                  },
                ),
                espace(14),
                Note(const Text(
                    'Les travaux d’impression faits à partir de vos fichiers ne sont pas repris ni remboursés (article L.221-28 du Code de la consommation).')),
              ]),
            ),
            BarreTotal(
                [
                  ('Total HT', euros(htDe(etat.sousTotal))),
                  ('TVA 20 %', euros(tvaDe(etat.sousTotal)))
                ],
                euros(etat.sousTotal),
                apercu
                    ? BoutonVert('Reprendre la configuration', reprendre)
                    : BoutonVert(
                        'Passer commande',
                        () => Navigator.of(context).push(MaterialPageRoute(
                            builder: (_) => const Livraison())))),
          ]);
        },
      );
}
