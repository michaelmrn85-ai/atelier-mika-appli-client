import 'package:flutter/material.dart';
import 'theme.dart';
import 'accueil.dart';
import 'familles.dart';
import 'infos.dart';
import 'documents.dart';
import 'panier.dart';
import 'chat.dart';
import 'compte.dart';
import 'etat.dart';
import 'commun.dart';
import 'avent.dart';
import 'evenement.dart';
import 'devis_valider.dart';

/// Version 3 : barre du bas Accueil, Imprimer, Compte, Menu ☰ (icônes au-dessus du nom) ; bouton rond de chat ; le panier s'ouvre par l'icône du haut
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
      () async {
        if (!mounted) return;
        await montrerEvenement(context);
        if (!mounted) return;
        await montrerAvent(context);
        if (mounted) await montrerDevisAValider(context);
        Compteurs.i.charger();
      }();
    });
  }

  Widget _page(int i) {
    switch (i) {
      case 0:
        return const Accueil();
      case 1:
        return const Imprimer();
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
        listenable: Listenable.merge([etat, ChatFenetre.i]),
        builder: (_, __) {
          // l'ancien onglet « Chat » ouvre maintenant la fenêtre du chat (bouton rond)
          if (etat.onglet == 3) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              etat.onglet = 0;
              if (!ChatFenetre.i.ouvert) ChatFenetre.i.basculer();
              etat.maj();
            });
          }
          final i = etat.onglet == 3 ? 0 : etat.onglet;
          final chat = ChatFenetre.i;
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
          final appBar = (i == 3 || (i == 4 && etat.profil != null) || (i == 1 && etat.famille != null))
              ? null
              : i == 0
                  ? const Haut()
                  : Haut(titreTxt: i == 2 ? 'Mon panier' : i == 4 ? 'Mon compte' : 'Imprimer', panier: i != 2);
          return Scaffold(
            appBar: appBar,
            // Chat en fenêtre (maquette validée le 11/12/2026) : voile sur l'écran, fenêtre au-dessus du bouton rond
            body: Stack(children: [
              Positioned.fill(child: _page(i)),
              if (chat.ouvert) ...[
                Positioned.fill(child: GestureDetector(onTap: chat.fermer, child: const ColoredBox(color: Color(0x590D0F0D)))),
                const Positioned(left: 12, right: 12, top: 12, bottom: 84, child: Chat()),
              ],
            ]),
            floatingActionButton: (i != 2 || chat.ouvert)
                ? Stack(clipBehavior: Clip.none, children: [
                    FloatingActionButton(
                      onPressed: chat.basculer,
                      backgroundColor: kN,
                      foregroundColor: kV,
                      elevation: 6,
                      shape: const CircleBorder(),
                      tooltip: chat.ouvert ? 'Fermer le chat' : 'Chat avec l’atelier',
                      child: Icon(chat.ouvert ? Icons.close_rounded : Icons.chat_bubble_outline_rounded, size: chat.ouvert ? 26 : 25),
                    ),
                    if (!chat.ouvert && chat.nonLus > 0)
                      Positioned(
                        top: -3,
                        right: -3,
                        child: Container(
                          width: 22,
                          height: 22,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(color: kV, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2)),
                          child: Text('${chat.nonLus > 9 ? '9+' : chat.nonLus}', style: titre(10.5)),
                        ),
                      ),
                  ])
                : null,
            bottomNavigationBar: Column(mainAxisSize: MainAxisSize.min, children: [
              if (barre != null && (i == 0 || i == 1 || i == 4)) barre,
              Container(
                decoration: const BoxDecoration(color: Colors.white, border: Border(top: BorderSide(color: kT, width: 1.5))),
                child: Row(children: [
                  // maquette validée le 10/12/2026 : icône au-dessus du nom ; « Menu » ouvre l'atelier et les pages légales
                  for (final t in const [(Icons.home_outlined, 'Accueil', 0), (Icons.grid_view_outlined, 'Imprimer', 1), (Icons.person_outline, 'Compte', 4), (Icons.menu, 'Menu', -1)])
                    Expanded(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          if (t.$3 < 0) {
                            ouvrirMenu(context);
                            return;
                          }
                          if (t.$3 == 1) etat.famille = null;
                          etat.aller(t.$3);
                        },
                        child: Container(
                          alignment: Alignment.center,
                          padding: EdgeInsets.fromLTRB(0, 8, 0, 10 + MediaQuery.of(context).padding.bottom),
                          decoration: BoxDecoration(border: Border(top: BorderSide(color: t.$3 == i ? kV : Colors.transparent, width: 3))),
                          child: Column(mainAxisSize: MainAxisSize.min, children: [
                            Icon(t.$1, size: 24, color: t.$3 == i ? kN : kG),
                            const SizedBox(height: 2),
                            Text(t.$2, style: texte(12, c: t.$3 == i ? kN : kG, w: t.$3 == i ? FontWeight.w800 : FontWeight.w500)),
                          ]),
                        ),
                      ),
                    ),
                ]),
              ),
            ]),
          );
        },
      );
}
