import 'cartouches.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'photo_disque.dart';
import 'api.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'theme.dart';
import 'accueil.dart';
import 'familles.dart';
import 'vitrine.dart';
import 'infos.dart';
import 'documents.dart';
import 'panier.dart';
import 'chat.dart';
import 'compte.dart';
import 'etat.dart';
import 'commun.dart';
import 'avent.dart';
import 'differe.dart';
import 'evenement.dart';
import 'miseajour.dart';
import 'devis_valider.dart';
import 'scan.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Version 3 : barre du bas Accueil, Imprimer, Compte, Menu ☰ (icônes au-dessus du nom) ; bouton rond de chat ; le panier s'ouvre par l'icône du haut
class Coquille extends StatefulWidget {
  const Coquille({super.key});
  @override
  State<Coquille> createState() => _CoquilleState();
}

class _CoquilleState extends State<Coquille> {
  // Bulle du chat déplaçable (maquette validée le 11/12/2026) : la place choisie est retenue
  double? bx, by;
  Future<void> _lirePlace() async {
    final p = await SharedPreferences.getInstance();
    final x = p.getDouble('chat_x'), y = p.getDouble('chat_y');
    if (x != null && y != null && mounted) setState(() {
      bx = x;
      by = y;
    });
  }

  Future<void> _retenirPlace() async {
    final p = await SharedPreferences.getInstance();
    if (bx != null && by != null) {
      await p.setDouble('chat_x', bx!);
      await p.setDouble('chat_y', by!);
    }
  }

  // Suivi de commande : relu au retour dans l'appli, puis toutes les 30 s tant qu'une commande est en cours
  Timer? _minuteurSuivi;
  late final AppLifecycleListener _cycle;

  @override
  void initState() {
    super.initState();
    _lirePlace();
    _demarrer();
    _cycle = AppLifecycleListener(onResume: etat.actualiserSuivi);
    _minuteurSuivi = Timer.periodic(const Duration(seconds: 30), (_) {
      final visible = WidgetsBinding.instance.lifecycleState != AppLifecycleState.paused;
      final enCours = etat.commande != null || etat.commandesWeb.any((w) => w['termine'] != true);
      if (visible && enCours) etat.actualiserSuivi();
    });
  }

  @override
  void dispose() {
    _minuteurSuivi?.cancel();
    _cycle.dispose();
    super.dispose();
  }

  /// Écran « M » tant que la Gestion n'a pas répondu et que toutes les images de l'accueil (et du pop-up) ne sont pas chargées
  bool _pret = false;
  Future<void> _demarrer() async {
    final evts = await Preparation.lancer();
    if (!mounted) return;
    if (Familles.i.hs) {
      // « Service indisponible » avec Réessayer : on reprend ici dès que la Gestion répond
      void reprise() {
        if (Familles.i.hs) return;
        Familles.i.removeListener(reprise);
        if (mounted) _demarrer();
      }
      Familles.i.addListener(reprise);
      Charge.i.bloque = false;
      Charge.i.imagesDuLancement = false;
      return;
    }
    // les photos de l'accueil (déjà en train d'arriver sous l'écran « M ») finissent de se charger avant qu'on découvre l'accueil
    for (var k = 0; k < 20 && Charge.i.occupe && mounted; k++) {
      await Future.delayed(const Duration(milliseconds: 100));
    }
    if (!mounted) return;
    Charge.i.bloque = false;
    Charge.i.imagesDuLancement = false;
    setState(() => _pret = true);
    await Future.delayed(const Duration(milliseconds: 500));
    if (!mounted) return;
    await montrerEvenements(context, evts);
    if (!mounted) return;
    await montrerAvent(context);
    if (mounted) await montrerDevisAValider(context);
    if (mounted) await proposerDiffere(context);
    // en dernier : après l'écran de chargement, le pop-up d'événement, l'avent et le devis à valider
    if (mounted) MiseAJour.verifier(() => navCle.currentContext, 'd’Atelier Mika');
    Compteurs.i.charger();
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
        listenable: Listenable.merge([etat, ChatFenetre.i, Familles.i]),
        builder: (_, __) {
          if (Familles.i.hs) {
            _pret = false;
            return const ServiceIndisponible();
          }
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
                  : Haut(titreTxt: i == 2 ? 'Mon panier' : i == 4 ? 'Mon compte' : 'Imprimer', panier: true);
          final coque = Scaffold(
            appBar: appBar,
            // Chat en fenêtre (maquette validée le 11/12/2026) : voile sur l'écran, fenêtre au-dessus du bouton rond
            body: Stack(children: [
              Positioned.fill(child: _page(i)),
              if (chat.ouvert) ...[
                Positioned.fill(child: GestureDetector(onTap: chat.fermer, child: const ColoredBox(color: Color(0x590D0F0D)))),
                Positioned(left: 12, right: 12, top: (appBar == null ? MediaQuery.of(context).padding.top : 0) + 12, bottom: 84, child: const Chat()),
              ],
              if (i != 2 || chat.ouvert)
                Positioned.fill(child: LayoutBuilder(builder: (ctx, box) {
                  final w = box.maxWidth, h = box.maxHeight;
                  final double x = (bx ?? w - 72).clamp(4.0, w - 60).toDouble(), y = (by ?? h - 72).clamp(4.0, h - 60).toDouble();
                  return Stack(children: [
                    Positioned(
                    left: x,
                    top: y,
                    child: GestureDetector(
                      onPanUpdate: (d) => setState(() {
                        bx = (x + d.delta.dx).clamp(4.0, w - 60).toDouble();
                        by = (y + d.delta.dy).clamp(4.0, h - 60).toDouble();
                      }),
                      onPanEnd: (_) => _retenirPlace(),
                      child: Stack(clipBehavior: Clip.none, children: [
                        Container(
                          width: 56,
                          height: 56,
                          decoration: BoxDecoration(color: kN, shape: BoxShape.circle, boxShadow: const [BoxShadow(color: Color(0x44000000), blurRadius: 8, offset: Offset(0, 3))]),
                          child: IconButton(
                            onPressed: chat.basculer,
                            tooltip: chat.ouvert ? 'Fermer le chat' : 'Chat avec l’atelier (glissez pour déplacer)',
                            icon: Icon(chat.ouvert ? Icons.close_rounded : Icons.chat_bubble_outline_rounded, size: chat.ouvert ? 26 : 25, color: kV),
                          ),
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
                      ]),
                    ),
                  ),
                  ]);
                })),
            ]),
            bottomNavigationBar: Column(mainAxisSize: MainAxisSize.min, children: [
              if (barre != null && (i == 0 || i == 1 || i == 4)) barre,
              barreOnglets(context, i),
            ]),
          );
          return Stack(children: [Positioned.fill(child: coque), if (!_pret) const Positioned.fill(child: EcranChargement())]);
        },
      );
}


/// Pas de serveur, pas de fonctionnement : l'appli n'affiche aucune donnée copiée tant que la Gestion ne répond pas
class ServiceIndisponible extends StatefulWidget {
  const ServiceIndisponible({super.key});
  @override
  State<ServiceIndisponible> createState() => _ServiceIndisponibleState();
}

class _ServiceIndisponibleState extends State<ServiceIndisponible> {
  bool essai = false;

  Future<void> _reessayer() async {
    setState(() => essai = true);
    await Familles.i.charger(force: true);
    if (mounted) setState(() => essai = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.white,
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Container(width: 72, height: 72, decoration: const BoxDecoration(color: kD, shape: BoxShape.circle), child: const Icon(Icons.cloud_off_outlined, size: 34, color: kN)),
                const SizedBox(height: 18),
                Text('Service momentanément indisponible', textAlign: TextAlign.center, style: titre(21)),
                const SizedBox(height: 8),
                Text('L’atelier ne répond pas pour le moment. Vérifiez votre connexion puis réessayez.', textAlign: TextAlign.center, style: texte(15, c: kG)),
                const SizedBox(height: 22),
                SizedBox(width: 240, child: BoutonVert(essai ? 'Connexion…' : 'Réessayer', essai ? () {} : _reessayer)),
              ]),
            ),
          ),
        ),
      );
}


/// Préparation de l'accueil (Gestion, offres, événements et leurs photos), lancée dès l'animation de démarrage :
/// quand l'animation se termine, l'accueil est déjà prêt (avant, tout se chargeait après l'animation).
class Preparation {
  static Future<List<Evenement>>? _f;
  static Future<List<Evenement>> lancer() => _f ??= _faire().then((e) {
        if (Familles.i.hs) _f = null; // Gestion injoignable : on recommencera
        return e;
      });

  static Future<List<Evenement>> _faire() async {
    final lus = await Future.wait<Object?>([
      Familles.i.charger(silencieux: true),
      Evenement.lireTous(),
      chargerAvent().timeout(const Duration(seconds: 8), onTimeout: () {}), // offres du calendrier de l'avent : visibles dès le premier affichage de l'accueil
      if (!Vitrine.i.bansLues) Vitrine.i.bannieres().timeout(const Duration(seconds: 10), onTimeout: () {}),
    ]);
    final evts = lus[1] as List<Evenement>;
    if (Familles.i.hs) return evts;
    final urls = <String>{
      for (final b in Vitrine.i.visuels) '${Api.base}/accueil-photo/${b.cle}?v=${Vitrine.i.vBan}',
      for (final k in const ['impression', 'supports', 'creation', 'saison'])
        if (Familles.i.photoFamille(k).isNotEmpty) '${Api.base}/accueil-photo/${Familles.i.photoFamille(k)}?v=${Api.vPhoto}',
      for (final x in evts) x.photo,
    };
    await Future.wait([for (final u in urls) _photo(u)]).timeout(const Duration(seconds: 8), onTimeout: () => []);
    _photosFamilles(); // ensuite, sans attendre : les photos des familles, pour qu'elles s'affichent d'un coup à l'ouverture d'une famille
    return evts;
  }

  /// Photos de toutes les familles, 3 à la fois, en arrière-plan (elles restent ensuite sur le téléphone)
  static Future<void> _photosFamilles() async {
    final urls = <String>[
      for (final k in const ['impression', 'supports', 'creation', 'saison'])
        for (final t in Familles.i.tuiles(k)) urlTuile(t),
    ].where((u) => u.isNotEmpty).toSet().toList();
    var i = 0;
    Future<void> suite() async {
      while (i < urls.length) {
        await _photo(urls[i++]).timeout(const Duration(seconds: 30), onTimeout: () {});
      }
    }

    await Future.wait([suite(), suite(), suite()]);
  }

  /// Télécharge une photo et la garde en mémoire (même rôle que precacheImage, sans dépendre d'un écran)
  static Future<void> _photo(String u) {
    final c = Completer<void>();
    final flux = PhotoDisque(u).resolve(ImageConfiguration.empty);
    late final ImageStreamListener l;
    void fin() {
      if (!c.isCompleted) c.complete();
      flux.removeListener(l);
    }
    l = ImageStreamListener((_, __) => fin(), onError: (_, __) => fin());
    flux.addListener(l);
    return c.future;
  }
}

/// Barre d'onglets du bas (maquette validée le 10/12/2026), aussi affichée sur l'écran Scan doc pour garder le menu
Widget barreOnglets(BuildContext context, int actif) {
  // 2.2-U4 : Accueil, Scan doc, [Cartouches au centre : carré vert surélevé], Compte, Menu (actif -4 = Cartouches)
  final bas = MediaQuery.of(context).padding.bottom;
  void aller(int k) {
    final dessus = Navigator.of(context).canPop();
    if (k == -2) {
      if (actif == -2) return;
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ScanDoc()));
      return;
    }
    if (k == -4) {
      if (actif == -4) {
        Navigator.of(context).popUntil((r) => r.settings.name == 'cartouches' || r.isFirst);
        return;
      }
      if (dessus) Navigator.of(context).popUntil((r) => r.isFirst);
      Navigator.of(context).push(MaterialPageRoute(settings: const RouteSettings(name: 'cartouches'), builder: (_) => const PageCartouches()));
      return;
    }
    if (k == -3) {
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => const LettrePereNoel()));
      return;
    }
    if (k < 0) {
      ouvrirMenu(context);
      return;
    }
    if (k == 1) etat.famille = null;
    if (dessus) Navigator.of(context).popUntil((r) => r.isFirst);
    etat.aller(k);
  }

  Widget onglet((IconData, String, int) t) => Expanded(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => aller(t.$3),
          child: Container(
            alignment: Alignment.center,
            padding: EdgeInsets.fromLTRB(0, 8, 0, 10 + bas),
            decoration: BoxDecoration(border: Border(top: BorderSide(color: t.$3 == actif ? kV : Colors.transparent, width: 3))),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              t.$3 == -3 ? SvgPicture.asset('assets/logo/chalet-noel.svg', width: 30, height: 30) : Icon(t.$1, size: 24, color: t.$3 == actif ? kN : kG),
              const SizedBox(height: 2),
              Text(t.$2, style: texte(12, c: t.$3 == actif ? kN : kG, w: t.$3 == actif ? FontWeight.w800 : FontWeight.w500), maxLines: 1),
            ]),
          ),
        ),
      );

  final on = actif == -4;
  final centre = Expanded(
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => aller(-4),
      child: Container(
        alignment: Alignment.bottomCenter,
        padding: EdgeInsets.fromLTRB(0, 0, 0, 10 + bas),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Transform.translate(
            offset: const Offset(0, -16),
            child: Container(
              width: 54,
              height: 54,
              margin: const EdgeInsets.only(bottom: 0),
              decoration: BoxDecoration(
                color: kV,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: kN, width: 2.5),
                boxShadow: [const BoxShadow(color: kN, offset: Offset(3, 3)), if (on) const BoxShadow(color: Color(0xFFCFF5B4), spreadRadius: 5)],
              ),
              child: CustomPaint(painter: _CartoucheIc()),
            ),
          ),
          Transform.translate(offset: const Offset(0, -10), child: Text('Cartouches', style: texte(12, c: kN, w: FontWeight.w800), maxLines: 1)),
        ]),
      ),
    ),
  );

  return Container(
    decoration: const BoxDecoration(color: Colors.white, border: Border(top: BorderSide(color: kT, width: 1.5))),
    child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
      onglet((Icons.home_outlined, 'Accueil', 0)),
      onglet((Icons.document_scanner_outlined, 'Scan doc', -2)),
      centre,
      if (boiteOuverte()) onglet((Icons.mail_outline, 'Père Noël', -3)),
      onglet((Icons.person_outline, 'Compte', 4)),
      onglet((Icons.menu, 'Menu', -1)),
    ]),
  );
}

/// Icône cartouche (corps arrondi + fenêtre d'encre pleine), comme la maquette 2.2-U4
class _CartoucheIc extends CustomPainter {
  @override
  void paint(Canvas c, Size s) {
    final p = Paint()
      ..color = kN
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4;
    final w = s.width * .3, h = s.height * .5, x = (s.width - w) / 2, y = (s.height - h) / 2;
    c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), const Radius.circular(4)), p);
    c.drawRect(Rect.fromLTWH(x + w * .22, y + h * .55, w * .56, h * .3), Paint()..color = kN);
  }

  @override
  bool shouldRepaint(_) => false;
}
