import 'package:flutter/material.dart';
import 'theme.dart';
import 'etat.dart';
import 'commun.dart';
import 'livraison.dart';
import 'api.dart';
import 'reprise.dart';
import 'familles.dart';
import 'parcours_docs.dart';
import 'cartouches.dart' show Macaron;

class PanierEcran extends StatelessWidget {
  const PanierEcran({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: etat,
        builder: (_, __) {
          if (etat.lignes.isEmpty) {
            return Center(
                child: Padding(
              padding: const EdgeInsets.all(32),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.shopping_cart_outlined, size: 48, color: kG),
                espace(12),
                Text('Votre panier est vide', style: titre(18)),
                espace(16),
                SizedBox(width: 240, child: BoutonVert('Voir le catalogue', () => etat.aller(1))),
              ]),
            ));
          }
          return Column(children: [
            Expanded(
              child: ListView(padding: const EdgeInsets.all(16), children: [
                for (var i = 0; i < etat.lignes.length; i++) CarteLignePanier(i, key: ValueKey('lp-${etat.lignes[i].id}-$i')),
                if (etat.lignes.any((l) => l.rachat > 0)) const EncadreVides(),
                espace(14),
                GestureDetector(
                    onTap: () => etat.aller(1), child: Text('← Ajouter un autre produit', style: texte(14.5, w: FontWeight.w700))),
                espace(14),
                Note(const Text('Les travaux d’impression faits à partir de vos fichiers ne sont pas repris ni remboursés (article L.221-28 du Code de la consommation).')),
              ]),
            ),
            BarreTotal([('Total HT', euros(htDe(etat.sousTotal))), ('TVA 20 %', euros(tvaDe(etat.sousTotal)))], euros(etat.sousTotal),
                compact: true,
                SizedBox(
                    height: 40,
                    child: ElevatedButton(
                        style: ElevatedButton.styleFrom(backgroundColor: kV, foregroundColor: kN, elevation: 0, padding: const EdgeInsets.symmetric(horizontal: 22), shape: const StadiumBorder(), textStyle: titre(15)),
                        onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const Livraison())),
                        child: const Text('Commander')))),
          ]);
        },
      );
}

/// Maquette AR (22/12/2026) : chaque ligne du panier change de quantité (− / +, ou quantités à paliers dans une fenêtre).
/// Le prix est recalculé par le serveur (/api/commande-v2/requantifier), jamais dans l'appli.
class CarteLignePanier extends StatefulWidget {
  final int i;
  const CarteLignePanier(this.i, {super.key});
  @override
  State<CarteLignePanier> createState() => _CarteLignePanierState();
}

class _CarteLignePanierState extends State<CarteLignePanier> {
  Map? ch;
  bool occupe = false;
  String? err;
  static final _cache = <String, Map>{};

  Ligne get l => etat.lignes[widget.i];

  @override
  void initState() {
    super.initState();
    _charger();
  }

  Future<void> _charger() async {
    if (l.id.isEmpty) return;
    final c = _cache[l.id];
    if (c != null) {
      setState(() => ch = c);
      return;
    }
    final r = await Api.get('/api/commande-v2/quantites?id=${Uri.encodeComponent(l.id)}&panierId=${Uri.encodeComponent(await Api.panierId())}', silencieux: true);
    if (!mounted || !r.ok) return;
    _cache[l.id] = Map.from(r.m);
    setState(() => ch = _cache[l.id]);
  }

  String _lib(Map c) {
    if (c['mode'] == 'paliers') {
      final o = (c['options'] as List).cast<Map>().where((x) => x['ref'] == c['actuel']);
      return o.isEmpty ? '' : '${o.first['libelle']}';
    }
    return '${c['qte']}${'${c['unite'] ?? ''}'.isEmpty ? '' : ' ${c['unite']}'}';
  }

  String _detail(String d, int n) {
    final re = RegExp(r'(\d[\d\s]*)\s*(exemplaires?|ex\.|pièce\(s\))');
    if (!re.hasMatch(d)) return d;
    return d.replaceFirstMapped(re, (m) => '$n ${m[2] == 'ex.' ? 'ex.' : m[2] == 'pièce(s)' ? 'pièce(s)' : 'exemplaire${n > 1 ? 's' : ''}'}');
  }

  Future<void> _envoyer(Map<String, dynamic> corps) async {
    final ligne = l, i = widget.i;
    setState(() {
      occupe = true;
      err = null;
    });
    final r = await Api.post('/api/commande-v2/requantifier', {...corps, 'id': ligne.id, 'panierId': await Api.panierId()});
    if (!mounted) return;
    if (!r.ok) {
      setState(() {
        occupe = false;
        err = r.erreur;
      });
      return;
    }
    final c = Map.from(r.m['choix'] as Map);
    _cache[ligne.id] = c;
    final n = int.tryParse(_lib(c).split(' ').first) ?? 0;
    etat.remplacer(i, Ligne(ligne.titre, n > 0 ? _detail(ligne.detail, n) : ligne.detail, ligne.image, centimes(r.m['total']), id: ligne.id, qte: ligne.qte, rachat: ligne.rachat, vides: ligne.vides));
    setState(() {
      occupe = false;
      ch = c;
    });
  }

  bool ouvre = false;
  /// Maquette AR : rouvre le parcours du produit avec les fichiers et les choix du client
  Future<void> _modifier() async {
    if (ouvre) return;
    setState(() {
      ouvre = true;
      err = null;
    });
    try {
      final page = await Reprise.preparer(l.id);
      if (!mounted) return;
      final w = page.startsWith('documents.html') ? const ParcoursDocs() : ecranDe(Tuile('', '', page));
      if (w == null) throw Exception('Ce produit ne se modifie pas : retirez-le et ajoutez-le de nouveau.');
      setState(() => ouvre = false);
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => w));
    } catch (e) {
      if (!mounted) return;
      final t = e.toString();
      setState(() {
        ouvre = false;
        err = t.startsWith('Exception: ') ? t.substring(11) : 'Ouverture impossible, réessayez.';
      });
    }
  }

  void _fenetre(Map c, String pre) {
    var choisi = pre;
    final opts = (c['options'] as List).cast<Map>();
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) {
          final o = opts.firstWhere((x) => x['ref'] == choisi);
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 18),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: const Color(0xFFCFD6C8), borderRadius: BorderRadius.circular(9)))),
                const SizedBox(height: 12),
                Row(children: [
                  Transform(transform: Matrix4.skewX(-0.35), child: Container(width: 16, height: 5, decoration: BoxDecoration(color: kV, borderRadius: BorderRadius.circular(3)))),
                  const SizedBox(width: 8),
                  Expanded(child: Text('Quantité · ${l.titre}', style: titre(17))),
                ]),
                const SizedBox(height: 12),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final x in opts)
                    GestureDetector(
                      onTap: () => set(() => choisi = '${x['ref']}'),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                        decoration: BoxDecoration(color: x['ref'] == choisi ? kN : Colors.white, border: Border.all(color: x['ref'] == choisi ? kN : kT, width: 1.5), borderRadius: BorderRadius.circular(99)),
                        child: Text('${x['libelle']}', style: titre(13.5, c: x['ref'] == choisi ? kV : kN)),
                      ),
                    ),
                ]),
                const SizedBox(height: 12),
                Text(
                    choisi == c['actuel']
                        ? 'Choisissez une autre quantité.'
                        : 'Nouveau prix : ${euros(centimes(o['prix']))} (au lieu de ${euros(l.prix)}). Le prix exact est recalculé en mettant à jour.',
                    style: texte(13.5, c: kG)),
                const SizedBox(height: 14),
                Opacity(
                  opacity: choisi == c['actuel'] ? .4 : 1,
                  child: BoutonVert('Mettre à jour le panier', () {
                    if (choisi == c['actuel']) return;
                    Navigator.of(ctx).pop();
                    _envoyer({'ref': choisi});
                  }),
                ),
              ]),
            ),
          );
        },
      ),
    );
  }

  // 30/12/2026 : à la charte (bord noir 2 px, ombre noire, coins 13), comme sur le site
  Widget _bouton(String t, bool plein, VoidCallback? f) => GestureDetector(
        onTap: f,
        child: Container(
          width: 38, height: 36, alignment: Alignment.center,
          decoration: BoxDecoration(
            color: f == null ? const Color(0xFFF4F6F2) : plein ? kV : Colors.white,
            border: Border(left: plein ? const BorderSide(color: kN, width: 2) : BorderSide.none, right: plein ? BorderSide.none : const BorderSide(color: kN, width: 2)),
          ),
          child: Text(t, style: titre(18, c: f == null ? const Color(0xFFB8BFB4) : kN)),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final c = ch;
    Widget? stepper;
    if (c != null && c['mode'] != 'aucun') {
      final pal = c['mode'] == 'paliers';
      final opts = pal ? (c['options'] as List).cast<Map>() : <Map>[];
      final k = pal ? opts.indexWhere((x) => x['ref'] == c['actuel']) : -1;
      final q = pal ? 0 : (c['qte'] as num).toInt();
      final moins = occupe ? null : pal ? (k > 0 ? () => _fenetre(c, '${opts[k - 1]['ref']}') : null) : (q > (c['min'] as num) ? () => _envoyer({'qte': q - 1}) : null);
      final plus = occupe ? null : pal ? (k >= 0 && k < opts.length - 1 ? () => _fenetre(c, '${opts[k + 1]['ref']}') : null) : (q < (c['max'] as num) ? () => _envoyer({'qte': q + 1}) : null);
      stepper = Container(
        decoration: BoxDecoration(color: Colors.white, border: Border.all(color: kN, width: 2), borderRadius: BorderRadius.circular(13), boxShadow: const [BoxShadow(color: kN, offset: Offset(3, 3))]),
        clipBehavior: Clip.antiAlias,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          _bouton('−', false, moins),
          Padding(padding: const EdgeInsets.symmetric(horizontal: 10), child: ConstrainedBox(constraints: const BoxConstraints(minWidth: 62), child: Text(_lib(c), textAlign: TextAlign.center, style: texte(13, w: FontWeight.w700)))),
          _bouton('+', true, plus),
        ]),
      );
    }
    return Container(
      margin: const EdgeInsets.only(bottom: 9),
      padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
      decoration: BoxDecoration(color: Colors.white, border: Border.all(color: kT, width: 1.5), borderRadius: BorderRadius.circular(14)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(width: 46, height: 46, decoration: BoxDecoration(color: kD, borderRadius: BorderRadius.circular(10)), child: const Icon(Icons.inventory_2_outlined, color: kN, size: 22)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(l.titre, style: titre(14)),
              const SizedBox(height: 2),
              Text(l.detail, style: texte(12, c: kG)),
            ]),
          ),
        ]),
        const SizedBox(height: 9),
        Row(children: [
          if (stepper != null) stepper,
          if (occupe) Padding(padding: const EdgeInsets.only(left: 8), child: Text('Calcul…', style: texte(12, c: kG))),
          const Spacer(),
          Text(euros(l.prix), style: titre(15)),
        ]),
        if (err != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(err!, style: texte(12.5, c: const Color(0xFFB3261E)))),
        const SizedBox(height: 10),
        Row(children: [
          if (c != null && c['modifiable'] == true) ...[
            GestureDetector(
              onTap: occupe ? null : _modifier,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
                decoration: BoxDecoration(color: Colors.white, border: Border.all(color: kN, width: 2), borderRadius: BorderRadius.circular(13), boxShadow: const [BoxShadow(color: kN, offset: Offset(3, 3))]),
                child: Row(mainAxisSize: MainAxisSize.min, children: [if (!ouvre) const Padding(padding: EdgeInsets.only(right: 4), child: Icon(Icons.edit_outlined, size: 14, color: kN)), Text(ouvre ? 'Ouverture…' : 'Modifier', style: texte(12, w: FontWeight.w700))]),
              ),
            ),
            const SizedBox(width: 10),
          ],
          GestureDetector(
            onTap: occupe ? null : () => etat.supprimer(widget.i),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
              decoration: BoxDecoration(border: Border.all(color: kT, width: 1.5), borderRadius: BorderRadius.circular(99)),
              child: Text('Retirer', style: texte(12, w: FontWeight.w700)),
            ),
          ),
        ]),
      ]),
    );
  }
}


/// Rachat des vides (maquette A, 02/01/2027) : le client déclare les vides qu'il va rapporter ; rien n'est déduit aujourd'hui
class EncadreVides extends StatelessWidget {
  const EncadreVides({super.key});
  @override
  Widget build(BuildContext context) {
    final L = etat.lignes.where((l) => l.rachat > 0).toList();
    final tot = L.fold<double>(0, (a, l) => a + l.rachat), nb = L.fold<int>(0, (a, l) => a + (l.vides > 0 ? l.vides : l.qte));
    final les = nb > 1 ? 'les' : 'la';
    Widget choix(String v, String t) => InkWell(
          onTap: () => etat.choisirRachat(v),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Row(children: [
              Container(width: 16, height: 16, decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: etat.rachatVides == v ? kN : const Color(0xFF9AA197), width: etat.rachatVides == v ? 5 : 1.2))),
              const SizedBox(width: 10),
              Expanded(child: Text(t, style: texte(14))),
            ]),
          ),
        );
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: const Color(0xFFF8FDF3), borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xFFDDF3C9))),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Macaron(tot, 0, taille: 58),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('J’ai ${nb > 1 ? 'mes $nb cartouches vides' : 'ma cartouche vide'} à revendre', style: texte(14.5, w: FontWeight.w700)),
                const SizedBox(height: 2),
                Text('Bon d’achat de ${euros((tot * 100).round())} sur ta prochaine commande, une fois ${nb > 1 ? 'les vides reçues et vérifiées' : 'la vide reçue et vérifiée'} par l’atelier.', style: texte(12.5, c: kG)),
              ])),
            ]),
            const SizedBox(height: 10),
            choix('atelier', 'Je $les rapporte à l’atelier de Chauché'),
            choix('etiquette', 'J’habite loin : l’atelier m’envoie une étiquette pour $les renvoyer'),
            choix('non', 'Non merci'),
          ]),
        ),
        const SizedBox(height: 10),
        Note(Text('Rien n’est déduit aujourd’hui : le panier ne change pas. Le bon d’achat apparaît dans « Mon compte » quand l’atelier a validé ${nb > 1 ? 'les vides' : 'la vide'}.')),
      ]),
    );
  }
}
