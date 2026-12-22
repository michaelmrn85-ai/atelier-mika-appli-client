import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'theme.dart';

/// Tutoriel de la première commande (maquette AN, 22/12/2026) : 5 étapes en « vous », en-tête noir charte 2027.
/// Affiché une seule fois, à l'ouverture du premier parcours de commande (documents, flyers, livrets, plans, photos, bâches) ;
/// on peut le passer et le rouvrir depuis Compte › Revoir le tutoriel.
class Tutoriel {
  static const _cle = 'tuto_commande_vu';

  static Future<bool> dejaVu() async {
    try {
      return (await SharedPreferences.getInstance()).getBool(_cle) ?? false;
    } catch (_) {
      return true; // en cas de doute on ne dérange pas le client
    }
  }

  static Future<void> marquer() async {
    try {
      await (await SharedPreferences.getInstance()).setBool(_cle, true);
    } catch (_) {}
  }

  /// À appeler à l'ouverture du parcours de commande : ne s'affiche que la toute première fois
  static Future<void> premiereFois(BuildContext context) async {
    if (await Tutoriel.dejaVu()) return;
    if (!context.mounted) return;
    await Tutoriel.marquer();
    if (!context.mounted) return;
    await Navigator.of(context).push(MaterialPageRoute(fullscreenDialog: true, builder: (_) => const TutorielCommande()));
  }
}

class TutorielCommande extends StatefulWidget {
  const TutorielCommande({super.key});
  @override
  State<TutorielCommande> createState() => _TutorielCommandeState();
}

class _TutorielCommandeState extends State<TutorielCommande> {
  final _ctrl = PageController();
  int _i = 0;
  static const _bord = Color(0xFFE1E7DC);
  static const _orange = Color(0xFFF59E0B);

  // Titre, puis texte : morceaux [normal, gras, normal, gras…]
  static const _etapes = [
    ('Choisissez votre produit', ['Documents, flyers, livrets, photos… Vous répondez à ', 'quelques questions simples', ', une par une. Rien à calculer.']),
    ('Envoyez votre fichier', ['PDF, JPG ou PNG, depuis votre téléphone. Le fichier passe ', 'avant les réglages', ' : on vérifie tout de suite qu’il est bon à imprimer.']),
    ('Vérifiez l’aperçu', ['Vous voyez votre impression ', 'telle qu’elle sortira', '. Un souci ? Corrigez votre fichier, ou touchez ', '« On le décale pour moi »', ' : l’atelier s’en occupe.']),
    ('Le prix au récap', ['Le ', 'prix exact', ' s’affiche au récap, avant l’ajout au panier. Choisissez le ', 'retrait à l’atelier', ', la ', 'livraison', ' ou un ', 'point relais', '.']),
    ('Validez le BAT, suivez la commande', ['Avant l’impression, vous validez le BAT. Ensuite, vous suivez votre commande ', 'en direct', ' et vous êtes prévenu quand elle est prête.']),
  ];

  BoxDecoration _cadre({bool on = false, Color fond = Colors.white, Color? bord}) => BoxDecoration(
        color: fond,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: bord ?? (on ? kN : _bord), width: on ? 2 : 1.5),
        boxShadow: on ? const [BoxShadow(color: Color(0x7379FF22), spreadRadius: 3)] : null,
      );
  Widget _puce(String t, {bool on = false}) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
        decoration: BoxDecoration(color: on ? kN : Colors.white, borderRadius: BorderRadius.circular(99), border: Border.all(color: on ? kN : _bord, width: 1.5)),
        child: Text(t, style: texte(11.5, c: on ? kV : kN, w: FontWeight.w700)),
      );
  Widget _q(String t) => Padding(padding: const EdgeInsets.only(top: 12, bottom: 7), child: Text(t, style: titre(14)));
  Widget _ligne(String g, String d) => Container(
        padding: const EdgeInsets.symmetric(vertical: 5),
        decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: _bord))),
        child: Row(children: [Expanded(child: Text(g, style: texte(12))), Text(d, style: texte(12, w: FontWeight.w700))]),
      );
  Widget _fic(String type, String nom, String sous, bool ok) => Container(
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: _cadre(),
        child: Row(children: [
          Container(width: 26, height: 32, alignment: Alignment.center, decoration: BoxDecoration(color: const Color(0xFFFFE3E3), borderRadius: BorderRadius.circular(4)), child: Text(type, style: texte(8, c: const Color(0xFFB3261E), w: FontWeight.w800))),
          const SizedBox(width: 9),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(nom, style: texte(12, w: FontWeight.w700)), Text(sous, style: texte(11, c: kG))])),
          Container(width: 20, height: 20, alignment: Alignment.center, decoration: BoxDecoration(shape: BoxShape.circle, color: ok ? kV : _orange), child: Text(ok ? '✓' : '!', style: texte(11, c: ok ? kN : Colors.white, w: FontWeight.w900))),
        ]),
      );
  Widget _page(bool gauche) => Container(
        width: 100, height: 140,
        decoration: BoxDecoration(color: Colors.white, border: gauche ? null : const Border(left: BorderSide(color: Color(0xFFDDDDDD))), boxShadow: const [BoxShadow(color: Color(0x2E000000), blurRadius: 14, offset: Offset(0, 5))]),
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (final (l, h, c) in gauche
              ? const [(0.7, 10.0, kN), (1.0, 7.0, Color(0xFFD7DDD2)), (1.0, 7.0, Color(0xFFD7DDD2)), (0.55, 7.0, kV), (1.0, 7.0, Color(0xFFD7DDD2)), (0.6, 7.0, Color(0xFFD7DDD2))]
              : const [(1.0, 7.0, Color(0xFFD7DDD2)), (1.0, 7.0, Color(0xFFD7DDD2)), (0.8, 7.0, Color(0xFFD7DDD2)), (0.55, 7.0, kV), (1.0, 7.0, Color(0xFFD7DDD2))])
            Padding(padding: const EdgeInsets.only(bottom: 6), child: FractionallySizedBox(widthFactor: l, child: Container(height: h, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(3))))),
        ]),
      );

  Widget _illustration(int i) {
    Widget tuile(String ico, String t, {bool on = false}) => Container(
          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
          decoration: _cadre(on: on),
          child: Column(mainAxisSize: MainAxisSize.min, children: [Text(ico, style: const TextStyle(fontSize: 20)), const SizedBox(height: 3), Text(t, textAlign: TextAlign.center, style: texte(11, w: FontWeight.w700))]),
        );
    switch (i) {
      case 0:
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          GridView.count(crossAxisCount: 3, shrinkWrap: true, mainAxisSpacing: 7, crossAxisSpacing: 7, childAspectRatio: 1.05, physics: const NeverScrollableScrollPhysics(), children: [
            tuile('📄', 'Documents', on: true), tuile('🪪', 'Flyers et cartes'), tuile('📖', 'Livrets'), tuile('🗺️', 'Plans, affiches'), tuile('🖼️', 'Photos'), tuile('🏳️', 'Bâches'),
          ]),
          _q('Recto ou recto verso ?'),
          Wrap(spacing: 6, children: [_puce('Recto'), _puce('Recto verso', on: true)]),
        ]);
      case 1:
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            height: 92, width: double.infinity, alignment: Alignment.center,
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xFFB9C2B2), width: 2)),
            child: Column(mainAxisSize: MainAxisSize.min, children: [const Icon(Icons.upload, size: 24, color: kN), Text('Choisir mon fichier', style: texte(12.5, c: kG, w: FontWeight.w700)), Text('PDF, JPG ou PNG', style: texte(11, c: kG))]),
          ),
          _fic('PDF', 'programme-kermesse.pdf', '8 pages · A4', true),
          _fic('JPG', 'affiche.jpg', 'texte trop près du bord', false),
          const SizedBox(height: 9),
          Text.rich(TextSpan(children: [TextSpan(text: 'Vérifié tout de suite : ', style: texte(11.5, w: FontWeight.w700)), TextSpan(text: 'format, nombre de pages, couleur, bords, qualité des images.', style: texte(11.5, c: kG))])),
        ]);
      case 2:
        return Column(children: [
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [_page(true), _page(false)]),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: _cadre(fond: const Color(0xFFFFFBEB), bord: _orange).copyWith(border: Border.all(color: _orange, width: 2)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text.rich(TextSpan(children: [TextSpan(text: 'Texte trop près du bord, page 3. ', style: texte(11.5, c: const Color(0xFF92400E), w: FontWeight.w700)), TextSpan(text: 'Vous pouvez corriger votre fichier, ou laisser l’atelier s’en charger.', style: texte(11.5))])),
              const SizedBox(height: 6),
              Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5), decoration: BoxDecoration(color: kN, borderRadius: BorderRadius.circular(9)), child: Text('On le décale pour moi', style: titre(11.5, c: kV))),
            ]),
          ),
        ]);
      case 3:
        Widget liv(String ico, String t, {bool on = false}) => Expanded(child: Container(margin: const EdgeInsets.symmetric(horizontal: 3), padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 4), decoration: _cadre(on: on), child: Column(children: [Text(ico, style: const TextStyle(fontSize: 17)), Text(t, textAlign: TextAlign.center, style: texte(10.5, w: FontWeight.w700))])));
        return Column(children: [
          _ligne('Documents A4 · recto verso · couleur', '8 p.'),
          _ligne('Papier 120 g blanc', '× 10'),
          _ligne('Agrafage en coin', 'inclus'),
          const SizedBox(height: 8),
          Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [Text('Total TTC', style: texte(11, c: kG)), const Spacer(), Text('14,60 €', style: titre(20))]),
          const SizedBox(height: 10),
          Row(children: [liv('🏠', 'Retrait à l’atelier', on: true), liv('🚚', 'Livraison'), liv('📦', 'Point relais')]),
          const SizedBox(height: 10),
          Container(width: double.infinity, padding: const EdgeInsets.all(9), alignment: Alignment.center, decoration: BoxDecoration(color: kV, borderRadius: BorderRadius.circular(11)), child: Text('Ajouter au panier', style: titre(13))),
        ]);
      default:
        Widget etape(String t, bool on) => Expanded(child: Column(children: [Container(width: 18, height: 18, decoration: BoxDecoration(shape: BoxShape.circle, color: on ? kV : Colors.white, border: Border.all(color: on ? kN : _bord, width: 2.5))), const SizedBox(height: 4), Text(t, textAlign: TextAlign.center, style: texte(10, w: FontWeight.w700))]));
        return Column(children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: _cadre(),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [Text('BAT n° 12', style: titre(14)), const Spacer(), Container(padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2), decoration: BoxDecoration(color: kV, borderRadius: BorderRadius.circular(99)), child: Text('À valider', style: titre(11)))]),
              const SizedBox(height: 4),
              Text('Ce que vous allez recevoir, exactement comme il sera imprimé.', style: texte(12, c: kG)),
              const SizedBox(height: 8),
              Container(width: double.infinity, padding: const EdgeInsets.all(8), alignment: Alignment.center, decoration: BoxDecoration(color: kN, borderRadius: BorderRadius.circular(10)), child: Text('Valider le BAT', style: titre(12.5, c: Colors.white))),
            ]),
          ),
          const SizedBox(height: 14),
          Row(children: [etape('Reçue', true), etape('En production', true), etape('Prête', false), etape('Remise', false)]),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
            decoration: BoxDecoration(color: kN, borderRadius: BorderRadius.circular(12)),
            child: Row(children: [
              Container(width: 24, height: 24, alignment: Alignment.center, decoration: BoxDecoration(color: kV, borderRadius: BorderRadius.circular(7)), child: Text('M', style: titre(11))),
              const SizedBox(width: 9),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('Votre commande est prête', style: texte(11.5, c: Colors.white, w: FontWeight.w700)), Text('Retrait à l’atelier de Chauché', style: texte(11.5, c: const Color(0xFFC8CFC5)))])),
            ]),
          ),
        ]);
    }
  }

  void _suite() {
    if (_i < _etapes.length - 1) {
      _ctrl.nextPage(duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
    } else {
      Navigator.of(context).pop();
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fin = _i == _etapes.length - 1;
    return Scaffold(
      backgroundColor: kN,
      body: SafeArea(
        bottom: false,
        child: Column(children: [
          // En-tête noir charte 2027 : étape, « Passer », barre de progression verte
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 8, 14),
            child: Column(children: [
              Row(children: [
                Text('Étape ${_i + 1} sur ${_etapes.length}', style: texte(12, c: const Color(0xFFC8CFC5), w: FontWeight.w600)),
                const Spacer(),
                fin ? const SizedBox(height: 44) : TextButton(onPressed: () => Navigator.of(context).pop(), style: TextButton.styleFrom(minimumSize: const Size(44, 44)), child: Text('Passer', style: texte(13, c: Colors.white, w: FontWeight.w700))),
              ]),
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Row(children: [
                  for (var k = 0; k < _etapes.length; k++) Expanded(child: AnimatedContainer(duration: const Duration(milliseconds: 200), margin: const EdgeInsets.symmetric(horizontal: 2.5), height: 5, decoration: BoxDecoration(color: k <= _i ? kV : const Color(0xFF3A3F39), borderRadius: BorderRadius.circular(99)))),
                ]),
              ),
            ]),
          ),
          Expanded(
            child: Container(
              color: Colors.white,
              child: SafeArea(
                top: false,
                child: Column(children: [
                  Expanded(
                    child: PageView.builder(
                      controller: _ctrl,
                      itemCount: _etapes.length,
                      onPageChanged: (v) => setState(() => _i = v),
                      itemBuilder: (_, i) => SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Container(width: double.infinity, padding: const EdgeInsets.all(13), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: _bord, width: 1.5)), child: _illustration(i)),
                          const SizedBox(height: 16),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 2),
                            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Padding(padding: const EdgeInsets.only(top: 3, right: 10), child: Transform(transform: Matrix4.skewX(-0.32), child: Container(width: 6, height: 22, color: kV))),
                              Expanded(child: Text(_etapes[i].$1, style: titre(23))),
                            ]),
                          ),
                          const SizedBox(height: 6),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 2),
                            child: Text.rich(TextSpan(children: [
                              for (var k = 0; k < _etapes[i].$2.length; k++) TextSpan(text: _etapes[i].$2[k], style: texte(14, c: const Color(0xFF333333), w: k.isOdd ? FontWeight.w700 : FontWeight.w400)),
                            ])),
                          ),
                        ]),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 6, 14, 14),
                    child: SizedBox(
                      width: double.infinity,
                      height: 54,
                      child: ElevatedButton(
                        onPressed: _suite,
                        style: ElevatedButton.styleFrom(elevation: 0, backgroundColor: fin ? kV : kN, foregroundColor: fin ? kN : Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                        child: Text(fin ? 'C’est parti' : 'Suivant', style: titre(15, c: fin ? kN : Colors.white)),
                      ),
                    ),
                  ),
                ]),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}
