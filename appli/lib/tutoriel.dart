import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'theme.dart';

/// Tutoriel de la première commande (maquette validée le 17/12/2026) : 4 étapes, affiché une seule fois,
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

  static const _etapes = [
    ('Choisis ton produit', 'Flyers, cartes, livrets, photos… Ouvre un produit : le prix s’affiche tout de suite et tu n’as rien à calculer.'),
    ('Envoie ton fichier', 'PDF, JPG ou PNG, depuis ton téléphone. L’envoi se fait avant les réglages : on vérifie d’abord que ton fichier est bon.'),
    ('Vérifie chaque page', 'Fais défiler tes pages. Une page en trop ? Touche « Retirer cette page de l’impression » : elle ne sera pas imprimée. Tu peux la remettre.'),
    ('Valide ton BAT, suis ta commande', 'Avant l’impression, tu valides le BAT. Ensuite tu suis ta commande en direct, jusqu’au retrait à l’atelier.'),
  ];

  Widget _tuile(String t, {bool sel = false}) => Container(
        alignment: Alignment.bottomLeft,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: sel ? Border.all(color: kN, width: 2) : null),
        child: Text(t, style: texte(14, w: FontWeight.w600)),
      );

  Widget _puce(String t, {Color fond = kN, Color texteC = Colors.white}) =>
      Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4), decoration: BoxDecoration(color: fond, borderRadius: BorderRadius.circular(10)), child: Text(t, style: texte(12, c: texteC, w: FontWeight.w600)));

  Widget _page(Widget illustration) => Container(
        height: 300,
        width: double.infinity,
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(color: const Color(0xFFF2F2F2), borderRadius: BorderRadius.circular(20)),
        child: illustration,
      );

  Widget _illustration(int i) {
    switch (i) {
      case 0:
        return _page(GridView.count(crossAxisCount: 2, mainAxisSpacing: 12, crossAxisSpacing: 12, physics: const NeverScrollableScrollPhysics(), children: [_tuile('Flyers', sel: true), _tuile('Cartes de visite'), _tuile('Livrets'), _tuile('Photos')]));
      case 1:
        return _page(Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Container(
            height: 140,
            width: double.infinity,
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: kN, width: 2)),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [const Icon(Icons.upload_outlined, size: 32), const SizedBox(height: 8), Text('Choisis ton fichier', style: texte(14, w: FontWeight.w600))]),
          ),
          const SizedBox(height: 14),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [_puce('PDF'), const SizedBox(width: 8), _puce('JPG'), const SizedBox(width: 8), _puce('PNG')]),
          const SizedBox(height: 10),
          Text('flyer-boulangerie.pdf · 6 pages · envoyé', style: texte(12, c: kG)),
        ]));
      case 2:
        return _page(Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Container(width: 110, height: 150, color: Colors.white, padding: const EdgeInsets.all(10), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Container(height: 10, width: 70, color: kN), const SizedBox(height: 6), Container(height: 46, color: kV), const SizedBox(height: 6), Container(height: 5, color: const Color(0xFFD6D6D6))])),
          const SizedBox(height: 12),
          Container(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: const Color(0xFFD0D0D0))), child: Row(mainAxisSize: MainAxisSize.min, children: [const Icon(Icons.remove_circle_outline, size: 14), const SizedBox(width: 6), Text('Retirer cette page de l’impression', style: texte(12, w: FontWeight.w500))])),
        ]));
      default:
        return _page(Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Text('BAT n° 12', style: texte(14, w: FontWeight.w700)), _puce('À valider', fond: kV, texteC: kN)]),
              const SizedBox(height: 6),
              Text('Ce que tu vas recevoir, exactement comme il sera imprimé.', style: texte(12, c: kG)),
              const SizedBox(height: 8),
              Container(height: 40, alignment: Alignment.center, decoration: BoxDecoration(color: kN, borderRadius: BorderRadius.circular(12)), child: Text('Valider le BAT', style: texte(13, c: Colors.white, w: FontWeight.w600))),
            ]),
          ),
          const SizedBox(height: 16),
          Row(children: [for (final t in const ['Reçue', 'Production', 'Prête', 'Remise']) Expanded(child: Column(children: [Container(width: 16, height: 16, decoration: BoxDecoration(shape: BoxShape.circle, color: t == 'Remise' ? const Color(0xFFE2E2E2) : t == 'Prête' ? Colors.white : kV, border: Border.all(color: kN, width: t == 'Remise' ? 0 : 1.5))), const SizedBox(height: 4), Text(t, style: texte(11))]))]),
        ]));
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
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              Text('Étape ${_i + 1} sur ${_etapes.length}', style: texte(12, c: kG)),
              fin ? const SizedBox(height: 44) : TextButton(onPressed: () => Navigator.of(context).pop(), style: TextButton.styleFrom(minimumSize: const Size(44, 44)), child: Text('Passer', style: texte(14, w: FontWeight.w600))),
            ]),
            Expanded(
              child: PageView.builder(
                controller: _ctrl,
                itemCount: _etapes.length,
                onPageChanged: (v) => setState(() => _i = v),
                itemBuilder: (_, i) => SingleChildScrollView(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    _illustration(i),
                    const SizedBox(height: 16),
                    Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Padding(padding: const EdgeInsets.only(top: 4, right: 10), child: Transform(transform: Matrix4.skewX(-0.35), child: Container(width: 6, height: 24, color: kV))),
                      Expanded(child: Text(_etapes[i].$1, style: texte(26, w: FontWeight.w700))),
                    ]),
                    const SizedBox(height: 12),
                    Text(_etapes[i].$2, style: texte(15, c: const Color(0xFF333333))),
                  ]),
                ),
              ),
            ),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              for (var k = 0; k < _etapes.length; k++) AnimatedContainer(duration: const Duration(milliseconds: 200), margin: const EdgeInsets.symmetric(horizontal: 4), width: k == _i ? 24 : 8, height: 8, decoration: BoxDecoration(color: k == _i ? kN : const Color(0xFFCFCFCF), borderRadius: BorderRadius.circular(4))),
            ]),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              height: 56,
              child: ElevatedButton(
                onPressed: _suite,
                style: ElevatedButton.styleFrom(backgroundColor: fin ? kV : kN, foregroundColor: fin ? kN : Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                child: Text(fin ? 'C’est parti' : 'Suivant', style: texte(16, c: fin ? kN : Colors.white, w: FontWeight.w700)),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}
