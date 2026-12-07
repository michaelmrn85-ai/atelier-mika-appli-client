import 'package:flutter/material.dart';
import 'theme.dart';
import 'accueil.dart';
import 'catalogue.dart';
import 'panier.dart';
import 'chat.dart';
import 'compte.dart';
import 'etat.dart';
import 'commun.dart';
import 'avent.dart';

/// Barre du bas : Accueil, Catalogue, Panier, Chat, Compte
class Coquille extends StatefulWidget {
  const Coquille({super.key});
  @override
  State<Coquille> createState() => _CoquilleState();
}

class _CoquilleState extends State<Coquille> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) montrerAvent(context);
    });
  }

  static const items = [
    (Icons.home_outlined, 'Accueil'),
    (Icons.grid_view_outlined, 'Catalogue'),
    (Icons.shopping_cart_outlined, 'Panier'),
    (Icons.chat_bubble_outline, 'Chat'),
    (Icons.person_outline, 'Compte'),
  ];

  Widget _page(int i) {
    switch (i) {
      case 0:
        return const Accueil();
      case 1:
        return const Catalogue();
      case 2:
        return const PanierEcran();
      case 3:
        return const Chat();
      default:
        return const Compte();
    }
  }

  Widget _suivi(String numero, String statut, String detail, int fait, int total, {VoidCallback? onTap}) => GestureDetector(
        onTap: onTap ?? () => etat.aller(4),
        child: Container(
          margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
          padding: const EdgeInsets.fromLTRB(14, 10, 12, 11),
          decoration: BoxDecoration(color: kN, borderRadius: BorderRadius.circular(16)),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                  Text(numero, style: texte(13.5, c: Colors.white, w: FontWeight.w700)),
                  Text(statut, style: texte(12.5, c: kV, w: FontWeight.w700)),
                ]),
                const SizedBox(height: 2),
                Text(detail, style: texte(12, c: const Color(0xFFAAB3A6))),
                const SizedBox(height: 8),
                Row(children: [
                  for (var k = 0; k < total; k++)
                    Expanded(
                        child: Container(
                            height: 5,
                            margin: EdgeInsets.only(left: k == 0 ? 0 : 4),
                            decoration: BoxDecoration(color: k < fait ? kV : const Color(0xFF2F342F), borderRadius: BorderRadius.circular(3)))),
                ]),
              ]),
            ),
            const Icon(Icons.chevron_right, color: Colors.white, size: 20),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: etat,
        builder: (_, __) {
          final i = etat.onglet;
          final c = etat.commande;
          // commande en cours : celle du serveur (compte connecté), sinon celle qui vient d'être passée
          Map<String, dynamic>? web;
          for (final w in etat.commandesWeb) {
            if (w['termine'] != true && !'${w['retrait'] ?? ''}'.startsWith('Paiement en ligne en attente')) {
              web = w;
              break;
            }
          }
          Widget? barre;
          if (web != null) {
            final sv = (web['suivi'] is Map) ? web['suivi'] as Map : {};
            final et = (sv['etapes'] is List) ? sv['etapes'] as List : [];
            final fait = et.where((e) => e is Map && e['fait'] == true).length;
            barre = _suivi('Ma commande', '${web['statut'] ?? 'En cours'}',
                '${web['retrait'] ?? ''}'.trim().isEmpty ? 'Étape $fait sur ${et.length}' : jolieDate('${web['retrait']}'), fait, et.isEmpty ? 5 : et.length);
          } else if (c != null && etat.attentePaiement && !etat.paye) {
            // pas de suivi tant que la commande n'est pas payée
            barre = null;
          } else if (c != null) {
            barre = _suivi('Commande ${c.numero}', 'Commande reçue', '${euros(c.total)} · étape 1 sur 5', 1, 5);
          }
          return Scaffold(
            appBar: (i == 3 || (i == 4 && etat.profil != null)) ? null : i == 0 ? const Haut() : Haut(titreTxt: i == 2 ? 'Mon panier' : i == 3 ? 'Chat avec l’atelier' : i == 4 ? 'Mon compte' : 'Catalogue', panier: i != 2),
            body: _page(i),
            bottomNavigationBar: Column(mainAxisSize: MainAxisSize.min, children: [
              if (barre != null && (i == 0 || i == 1 || i == 4)) barre,
              Container(
                height: 68 + MediaQuery.of(context).padding.bottom,
                padding: EdgeInsets.fromLTRB(8, 0, 8, MediaQuery.of(context).padding.bottom),
                decoration: const BoxDecoration(color: Colors.white, border: Border(top: BorderSide(color: kT))),
                child: Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
                  for (var k = 0; k < items.length; k++)
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => etat.aller(k),
                      child: SizedBox(
                        width: 62,
                        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                          Container(
                            width: 52,
                            height: 30,
                            decoration: BoxDecoration(color: k == i ? kV : Colors.transparent, borderRadius: BorderRadius.circular(15)),
                            child: Icon(items[k].$1, size: 22, color: k == i ? kN : kG),
                          ),
                          const SizedBox(height: 3),
                          Text(items[k].$2, style: texte(11.5, c: k == i ? kN : kG, w: k == i ? FontWeight.w700 : FontWeight.w500)),
                        ]),
                      ),
                    ),
                ]),
              ),
            ]),
          );
        },
      );
}
