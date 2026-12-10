import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:http/http.dart' as http;
import 'api.dart';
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
import 'evenement.dart';
import 'devis_valider.dart';

/// Barre du bas : Accueil, Catalogue, Panier, Chat, Compte
class Coquille extends StatefulWidget {
  const Coquille({super.key});
  @override
  State<Coquille> createState() => _CoquilleState();
}

class _CoquilleState extends State<Coquille> with WidgetsBindingObserver {
  final _visite = _identifiantVisite();
  Timer? _presence;
  bool _vueEnvoyee = false;

  static String _identifiantVisite() {
    final hasard = Random.secure();
    return List.generate(20, (_) => hasard.nextInt(16).toRadixString(16))
        .join();
  }

  Future<void> _signalerPresence() async {
    if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed)
      return;
    final evenement = _vueEnvoyee ? 'ping' : 'vue';
    try {
      final reponse = await http
          .post(
            Uri.parse('${Api.base}/api/stats'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode(
                {'sid': _visite, 'evt': evenement, 'canal': 'appli'}),
          )
          .timeout(const Duration(seconds: 5));
      if (reponse.statusCode == 204) _vueEnvoyee = true;
    } catch (_) {}
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _presence?.cancel();
    if (state == AppLifecycleState.resumed) {
      unawaited(_signalerPresence());
      _presence = Timer.periodic(
          const Duration(seconds: 25), (_) => _signalerPresence());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _presence?.cancel();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final cycle = WidgetsBinding.instance.lifecycleState;
    if (cycle != null) didChangeAppLifecycleState(cycle);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      () async {
        if (!mounted) return;
        await montrerEvenement(context);
        if (!mounted) return;
        await montrerAvent(context);
        if (mounted) montrerDevisAValider(context);
      }();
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
            appBar: Haut(
              titreTxt: switch (i) {
                0 => null,
                2 => 'Mon panier',
                3 => 'Messages',
                4 => 'Mon compte',
                _ => 'Imprimer',
              },
              panier: i != 2,
            ),
            body: _page(i),
            bottomNavigationBar: Column(mainAxisSize: MainAxisSize.min, children: [
              if (barre != null && (i == 0 || i == 1 || i == 4)) barre,
              Container(
                decoration: const BoxDecoration(color: Colors.white, border: Border(top: BorderSide(color: kT, width: 1.5))),
                child: Row(children: [
                  // maquette 2027 : quatre onglets en texte seul (le panier s'ouvre par l'icône en haut et après « Ajouter au panier »)
                  for (final t in const [('Accueil', 0), ('Imprimer', 1), ('Messages', 3), ('Compte', 4)])
                    Expanded(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => etat.aller(t.$2),
                        child: Container(
                          alignment: Alignment.center,
                          padding: EdgeInsets.fromLTRB(0, 10, 0, 14 + MediaQuery.of(context).padding.bottom),
                          decoration: BoxDecoration(border: Border(top: BorderSide(color: t.$2 == i ? kV : Colors.transparent, width: 3))),
                          child: Column(mainAxisSize: MainAxisSize.min, children: [Icon(t.$2 == 0 ? Icons.home_outlined : t.$2 == 1 ? Icons.print_outlined : t.$2 == 3 ? Icons.chat_bubble_outline : Icons.person_outline, color: t.$2 == i ? kN : kG, size: 23), const SizedBox(height: 4), Text(t.$1, style: texte(12, c: t.$2 == i ? kN : kG, w: t.$2 == i ? FontWeight.w800 : FontWeight.w500))]),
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
