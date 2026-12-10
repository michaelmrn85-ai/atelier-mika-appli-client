import 'package:image/image.dart' as img;
import 'package:pdfx/pdfx.dart' as pdfx;
import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'theme.dart';
import 'etat.dart';
import 'api.dart';
import 'commun.dart';
import 'ajuster.dart';
import 'apercu_fichier.dart';
import 'panier.dart';

/// Écran « Mes fichiers » commun à tous les produits (maquettes I2 à I5) :
/// le client dépose un ou plusieurs fichiers, puis ouvre leurs options et leur aperçu,
/// que le client valide un par un. Quand tout est validé, chaque fichier devient une ligne du panier.
class Fic {
  String chemin, nom;
  final String origine, nomOrigine;
  final int pages;
  final Map<String, dynamic> c;
  bool ok = false, ouvert = false, ajuste = false;
  String? erreur;
  int? prixAttenduCentimes;
  bool analyseCouleurEnCours = false;
  Fic(this.chemin, this.nom, this.pages, this.c) : origine = chemin, nomOrigine = nom;
}

abstract class Prod {
  String get libelle; // barre du haut quand il n'y a pas de fichier
  String? get intro => null; // texte sous le titre (livret, brochure, dépliant)
  String get image;
  String get delai => 'à confirmer';
  List<String> get ext;
  bool get pdfSeul => false;
  Map<String, dynamic> defaut(int pages);
  List<Widget> options(BuildContext ctx, Map<String, dynamic> c, int pages, VoidCallback maj);
  int qte(Map<String, dynamic> c);
  String resume(Map<String, dynamic> c, int pages);
  (String, String)? note(Map<String, dynamic> c) => null;
  /// Notes affichées sous la carte d'options (bord blanc, jeu recto-verso…) : la maquette les met hors de la carte
  List<(String, String)> notes(Map<String, dynamic> c) => [if (note(c) != null) note(c)!];
  Map<String, dynamic> corpsEstimation(Map<String, dynamic> c, int pages);
  /// Taille et fond perdu du produit pour l'éditeur « Ajuster mon fichier » (null : pas d'éditeur)
  Zone? zone(Map<String, dynamic> c) => null;
  Future<Rep> envoyer(Fic f);
  Ligne ligne(Fic f, int net, String id, {String? delaiServeur});
}

// ---------------------------------------------------------------- éléments communs

class SegC extends StatelessWidget {
  final String label;
  final List<String> choix;
  final int sel;
  final ValueChanged<int> onChange;
  final int flex;
  const SegC(this.label, this.choix, this.sel, this.onChange, {super.key, this.flex = 1});
  @override
  Widget build(BuildContext context) => Expanded(
        flex: flex,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label.toUpperCase(), style: texte(11.5, c: kG, w: FontWeight.w700)),
          const SizedBox(height: 6),
          Row(children: [
            for (var i = 0; i < choix.length; i++) ...[
              if (i > 0) const SizedBox(width: 6),
              Expanded(
                child: Semantics(
                  selected: i == sel,
                  child: OutlinedButton(
                    onPressed: () {
                      if (i != sel) onChange(i);
                    },
                    style: OutlinedButton.styleFrom(
                      backgroundColor: i == sel ? kN : Colors.white,
                      foregroundColor: i == sel ? kV : kN,
                      side: BorderSide(color: i == sel ? kN : kT, width: 1.5),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
                      minimumSize: const Size(0, 48),
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        if (i == sel) ...[
                          const Icon(Icons.check, size: 15),
                          const SizedBox(width: 4),
                        ],
                        Text(choix[i], style: texte(13, c: i == sel ? kV : kN, w: FontWeight.w700)),
                      ]),
                    ),
                  ),
                ),
              ),
            ]
          ]),
        ]),
      );
}

/// Menu déroulant compact (un choix parmi quelques-uns) : ne déborde jamais, deux par ligne
class MenuC extends StatelessWidget {
  final String label;
  final List<String> choix;
  final int sel;
  final ValueChanged<int> onChange;
  const MenuC(this.label, this.choix, this.sel, this.onChange, {super.key});
  @override
  Widget build(BuildContext context) => Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: texte(12.5, c: kG, w: FontWeight.w600)),
          const SizedBox(height: 4),
          Container(
            height: 44,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(color: Colors.white, border: Border.all(color: const Color(0xFFCFD6C8), width: 1.5), borderRadius: BorderRadius.circular(12)),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<int>(
                value: sel.clamp(0, choix.length - 1),
                isExpanded: true,
                icon: const Icon(Icons.expand_more, size: 20),
                style: texte(14, w: FontWeight.w600),
                items: [for (var i = 0; i < choix.length; i++) DropdownMenuItem(value: i, child: Text(choix[i], maxLines: 1, overflow: TextOverflow.ellipsis))],
                onChanged: (v) {
                  if (v != null) onChange(v);
                },
              ),
            ),
          ),
        ]),
      );
}

/// Deux menus côte à côte
Widget deuxMenus(Widget a, Widget b) => Padding(padding: const EdgeInsets.only(bottom: 11), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [a, const SizedBox(width: 10), b]));

/// Une rangée par choix (pleine largeur) : les boutons ne sont plus serrés côte à côte
Widget ligneSeg(List<Widget> segs) => Column(children: [
      for (var i = 0; i < segs.length; i++) ...[if (i > 0) const SizedBox(height: 14), Row(children: [segs[i]])]
    ]);

/// Choix du nombre de pages (de 8 à 60, par 4) : puces défilantes
class QteC extends StatelessWidget {
  final int n, max;
  final String label;
  final ValueChanged<int> onChange;
  const QteC(this.n, this.onChange, {super.key, this.max = 100000, this.label = 'Quantité'});

  Future<void> _saisir(BuildContext context) async {
    final t = TextEditingController(text: '$n');
    final v = await showDialog<int>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(label, style: titre(18)),
        content: TextField(controller: t, autofocus: true, keyboardType: TextInputType.number, style: texte(18)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: Text('Annuler', style: texte(14, c: kG, w: FontWeight.w700))),
          TextButton(onPressed: () => Navigator.pop(c, int.tryParse(t.text.trim())), child: Text('OK', style: texte(14, w: FontWeight.w700))),
        ],
      ),
    );
    if (v != null && v > 0) onChange(v > max ? max : v);
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label.toUpperCase(), style: texte(11.5, c: kG, w: FontWeight.w700)),
        const SizedBox(height: 6),
        Row(children: [
          GestureDetector(
            onTap: () => onChange(n > 1 ? n - 1 : 1),
            child: Container(width: 40, height: 40, alignment: Alignment.center, decoration: BoxDecoration(border: Border.all(color: kT, width: 1.5), borderRadius: BorderRadius.circular(12)), child: Text('−', style: titre(20))),
          ),
          GestureDetector(onTap: () => _saisir(context), child: SizedBox(width: 64, child: Center(child: Text('$n', style: titre(20).copyWith(decoration: TextDecoration.underline, decorationColor: kT))))),
          GestureDetector(
            onTap: () => onChange(n < max ? n + 1 : max),
            child: Container(width: 40, height: 40, alignment: Alignment.center, decoration: BoxDecoration(color: kN, borderRadius: BorderRadius.circular(12)), child: Text('+', style: titre(20, c: kV))),
          ),
        ]),
      ]);
}

Widget noteBord(String t, String b) => Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(color: const Color(0xFFEEF7E9), border: Border.all(color: const Color(0xFF3A9A00), width: 2), borderRadius: BorderRadius.circular(12)),
      child: Text.rich(TextSpan(children: [TextSpan(text: '$t ', style: texte(13, c: const Color(0xFF2F4A28), w: FontWeight.w700)), TextSpan(text: b, style: texte(13, c: const Color(0xFF2F4A28)))]), style: const TextStyle(height: 1.45)),
    );

Future<int> compterPages(String ch) async {
  if (!ch.toLowerCase().endsWith('.pdf')) return 1;
  final doc = await pdfx.PdfDocument.openFile(ch);
  try {
    if (doc.pagesCount < 1) throw StateError('PDF vide');
    return doc.pagesCount;
  } finally {
    await doc.close();
  }
}

// Analyse visuelle indicative : les pages sont rendues une à une, sans conserver les images.
Future<List<int>> analyserCouleursPdf(String chemin) async {
  final doc = await pdfx.PdfDocument.openFile(chemin);
  final couleurs = <int>[];
  try {
    for (var i = 1; i <= doc.pagesCount; i++) {
      final page = await doc.getPage(i);
      try {
        final facteur = 1200.0 / (page.width > page.height ? page.width : page.height);
        final rendu = await page.render(width: page.width * facteur, height: page.height * facteur, format: pdfx.PdfPageImageFormat.png, backgroundColor: '#FFFFFF');
        if (rendu == null) throw StateError('Rendu PDF impossible');
        final im = img.decodePng(rendu.bytes);
        if (im == null) throw StateError('Image PDF illisible');
        var couleur = false;
        for (final pixel in im) {
          final r = pixel.r.toDouble(), g = pixel.g.toDouble(), b = pixel.b.toDouble();
          if ((r-g).abs() > 12 || (r-b).abs() > 12 || (g-b).abs() > 12) {
            couleur = true;
            break;
          }
        }
        if (couleur) couleurs.add(i);
      } finally {
        await page.close();
      }
    }
    return couleurs;
  } finally {
    await doc.close();
  }
}

String pl(int n, String mot) => '$n $mot${n > 1 ? 's' : ''}';

// ---------------------------------------------------------------- impression, plans, affiches

class ProdImpression extends Prod {
  final String type; // documents | plans | affiches
  ProdImpression(this.type);
  @override
  Zone? zone(Map<String, dynamic> c) {
    if (!grand) return null;
    const t = [(297.0, 420.0), (420.0, 594.0), (594.0, 841.0)];
    final i = (c['format'] as int).clamp(0, 2);
    return Zone(t[i].$1, t[i].$2, 2, false, '${type == 'plans' ? 'Plan' : 'Affiche'} ${formats[i]}');
  }
  bool get grand => type != 'documents';
  List<String> get formats => grand ? const ['A3', 'A2', 'A1'] : const ['A5', 'A4', 'A3'];
  @override
  String get libelle => type == 'plans' ? 'Mon plan' : type == 'affiches' ? 'Mon affiche' : 'Déposer mon fichier';
  @override
  String get image => 'assets/img/accueil-$type.jpg';
  @override
  List<String> get ext => ['pdf', 'jpg', 'jpeg', 'png', 'tif', 'tiff', 'doc', 'docx', 'odt', 'ppt', 'pptx'];
  static const _pap = ['80g', '90g', '100g', '120g', '160g', '200g', '250g', '300g', 'gloss_135g'];
  static String _papLib(String g) => g == 'gloss_135g' ? '135 g gloss' : g.replaceAll('g', ' g');
  @override
  Map<String, dynamic> defaut(int pages) => {'format': grand ? 0 : 1, 'couleur': 0, 'impression': 1, 'qte': 1, 'papier': 0, 'finition': 0, 'reliureType': 0};
  String _fin(Map<String, dynamic> c) => c['finition'] == 1 ? 'plastifié' : c['finition'] == 2 ? (c['reliureType'] == 1 ? 'relié (2 transparentes)' : 'relié') : '';
  @override
  int qte(Map<String, dynamic> c) => c['qte'] as int;
  @override
  String resume(Map<String, dynamic> c, int pages) => grand
      ? '${pl(pages, 'page')} · ${formats[c['format']]} · ${type == 'affiches' ? '180 g' : '90 g'} · × ${c['qte']}'
      : '${pl(pages, 'page')} · ${formats[c['format']]} · ${c['couleur'] == 0 ? 'couleur' : c['couleur'] == 2 ? 'mixte' : 'N&B'} · ${c['impression'] == 0 ? 'recto' : 'recto-verso'}${(c['papier'] ?? 0) == 0 ? '' : ' · ${_papLib(_pap[c['papier']])}'}${_fin(c).isEmpty ? '' : ' · ${_fin(c)}'} · × ${c['qte']}';
  @override
  (String, String)? note(Map<String, dynamic> c) => grand
      ? ('Aucun bord blanc.', 'Prolongez votre image de 3 à 5 mm au-delà du bord et gardez textes et logos à l’intérieur.')
      : ('Bord blanc', 'Votre impression comportera un bord blanc d’environ 3 mm à gauche et 8 mm à droite, en haut et en bas.');
  @override
  List<(String, String)> notes(Map<String, dynamic> c) {
    final r = <(String, String)>[if (note(c) != null) note(c)!];
    if (!grand && c['impression'] == 1) {
      final g = _pap[c['papier'] ?? 0];
      if (const ['90g', '100g', '120g', '160g', '200g', 'gloss_135g'].contains(g)) r.add(('Recto-verso de 90 à 200 g', 'Pour les jeux de cartes à imprimer, il y a un jeu de 1 mm entre le recto et le verso : en haut sur le recto et en bas sur le verso.'));
      if (const ['250g', '300g'].contains(g)) r.add(('Recto-verso au-dessus de 200 g', 'Pour les jeux de cartes à imprimer, le jeu est plus important : de 2 à 3 mm, sur le côté droit sur le recto et sur le côté gauche sur le verso.'));
    }
    return r;
  }
  @override
  List<Widget> options(BuildContext ctx, Map<String, dynamic> c, int pages, VoidCallback maj) => [
        if (grand) Row(children: [SegC('Format', formats, c['format'], (i) { c['format'] = i; maj(); })]),
        if (!grand) ...[
          deuxMenus(
            MenuC('Format', formats, c['format'], (i) {
              c['format'] = i;
              if (i == 2 && c['finition'] == 2) c['finition'] = 0; // pas de reliure en A3
              maj();
            }),
            MenuC('Papier', [for (final g in _pap) _papLib(g)], c['papier'] ?? 0, (i) { c['papier'] = i; maj(); }),
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 11),
            child: ligneSeg([
              SegC('Impression', const ['Recto', 'Recto-verso'], c['impression'], (i) {
                c['impression'] = i;
                maj();
              }),
              SegC('Couleur', ['Couleur', 'N&B', if (c['couleursDetectees'] is List) 'Mixte'], c['couleur'], (i) {
                c['couleur'] = i;
                maj();
              }),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 11),
            child: Row(children: [
              MenuC('Finition', ['Aucune', 'Plastifier', if (c['format'] != 2) 'Relier (spirale)'], c['finition'] ?? 0, (i) { c['finition'] = i; maj(); }),
            ]),
          ),
          if (c['finition'] == 2)
            Padding(
              padding: const EdgeInsets.only(bottom: 11),
              child: Row(children: [
                MenuC('Reliure', const ['Transparente + dos rigide', '2 couvertures transparentes'], c['reliureType'] ?? 0, (i) { c['reliureType'] = i; maj(); }),
              ]),
            ),
        ],
        QteC(c['qte'], (n) { c['qte'] = n; maj(); }),
      ];
  Map<String, dynamic> _spec(Map<String, dynamic> c, int pages) => {
    'nature': grand ? 'grand' : 'doc',
    'format': formats[c['format']].toLowerCase(),
    'pages': pages, 'qte': c['qte'],
    if (grand) ...{
      'type': type == 'affiches' ? 'affiche' : 'plan',
      'bord': 'sans_bord', 'orient': 'auto', 'echelle': 'adaptee',
    } else ...{
      'papier': _pap[c['papier'] ?? 0],
      'mode': c['couleur'] == 0 ? 'couleur' : c['couleur'] == 2 ? 'mixte' : 'nb',
      'pagesCouleur': c['couleur'] == 2 ? c['couleursDetectees'] : [],
      'recto': c['impression'] == 1 ? 'recto_verso' : 'recto',
      'plastif': c['finition'] == 1, 'reliure': c['finition'] == 2,
      'rtype': c['reliureType'] == 1 ? 'transparentes' : 'classique',
    },
  };
  @override
  Map<String, dynamic> corpsEstimation(Map<String, dynamic> c, int pages) => {'lignes': [_spec(c, pages)]};
  @override
  Future<Rep> envoyer(Fic f) async => Api.envoyer('/api/commande-v2/creer', {
    'lignes': jsonEncode([_spec(f.c, f.pages)]),
    'panierId': await Api.panierId(), 'canal': 'appli',
    if (f.prixAttenduCentimes != null) 'prixAttenduCentimes': f.prixAttenduCentimes.toString(),
  }, f.chemin, f.nom);
  @override
  Ligne ligne(Fic f, int net, String id, {String? delaiServeur}) => Ligne(grand ? (type == 'affiches' ? 'Affiches' : 'Plans') : 'Impression de documents', '${f.nom} · ${resume(f.c, f.pages)}', image, net, id: id, qte: f.c['qte'], delaiProduction: delaiServeur ?? delai);
}

// ---------------------------------------------------------------- livret (A5), brochure ou catalogue (A4)

class ProdLivret extends Prod {
  final bool brochure; // false = livret A5 ; true = brochure ou catalogue A4
  ProdLivret(this.brochure);
  String get fmt => brochure ? 'A4' : 'A5';
  @override
  String get libelle => brochure ? 'Brochure' : 'Livret';
  @override
  String? get intro => brochure
      ? 'Brochure A4 (feuilles A3 pliées) pour vos catalogues, programmes… Un seul PDF, couverture en première page.'
      : 'Livret A5 (feuilles A4 pliées) pour vos occasions : messe, baptême… Un seul PDF, couverture en première page.';
  @override
  String get image => brochure ? 'assets/img/accueil-catalogue.jpg' : 'assets/img/accueil-livret.jpg';
  @override
  List<String> get ext => ['pdf'];
  @override
  bool get pdfSeul => true;
  @override
  Map<String, dynamic> defaut(int pages) => {'pages': pages, 'couv': '200g', 'couvNb': false, 'inter': brochure ? '100g' : '80g', 'intNb': false, 'qte': brochure ? 10 : 25};
  @override
  int qte(Map<String, dynamic> c) => c['qte'];
  @override
  String resume(Map<String, dynamic> c, int pages) => '${c['pages']} pages · $fmt · × ${c['qte']}';
  @override
  (String, String)? note(Map<String, dynamic> c) => ('Bords blancs de 2 à 3 mm.', 'Imprimé à l’atelier, votre fichier ne va pas jusqu’au bord de la feuille.');

  static const _couv = ['160g', '200g'];
  List<String> get _inter => [brochure ? '100g' : '80g', if (!brochure) '90g', '120g', '160g'];
  String _g(String g) => g.replaceAll('g', ' g');

  @override
  List<Widget> options(BuildContext ctx, Map<String, dynamic> c, int pages, VoidCallback maj) => [
        Text('$pages pages dans le PDF', style: texte(14)),
        ligneSeg([
          SegC('Couverture', [for (final g in _couv) _g(g)], _couv.indexOf(c['couv']).clamp(0, 1), (i) { c['couv'] = _couv[i]; maj(); }),
          SegC('Impression', const ['Couleur', 'N&B'], c['couvNb'] ? 1 : 0, (i) { c['couvNb'] = i == 1; maj(); }),
        ]),
        ligneSeg([
          SegC('Intérieur', [for (final g in _inter) _g(g)], _inter.indexOf(c['inter']).clamp(0, _inter.length - 1), (i) { c['inter'] = _inter[i]; maj(); }, flex: 2),
          SegC('Impression', const ['Couleur', 'N&B'], c['intNb'] ? 1 : 0, (i) { c['intNb'] = i == 1; maj(); }),
        ]),
        QteC(c['qte'], (n) { c['qte'] = n; maj(); }, max: 2000),
      ];

  Map<String, dynamic> _spec(Map<String, dynamic> c, int pages) => {
    'nature': 'replie', 'type': brochure ? 'catalogue' : 'livret', 'pages': pages, 'qte': c['qte'],
    'papier': (c['couv'] as String).replaceAll('g', ''),
    'papierInterieur': (c['inter'] as String).replaceAll('g', ''),
    'couleur': c['intNb'] ? 'nb' : 'couleur', 'couvertureCouleur': !c['couvNb'],
  };

  @override
  Map<String, dynamic> corpsEstimation(Map<String, dynamic> c, int pages) => {'lignes': [_spec(c, pages)]};

  @override
  Future<Rep> envoyer(Fic f) async => Api.envoyer('/api/commande-v2/creer', {
    'lignes': jsonEncode([_spec(f.c, f.pages)]),
    'panierId': await Api.panierId(), 'canal': 'appli',
    if (f.prixAttenduCentimes != null) 'prixAttenduCentimes': f.prixAttenduCentimes.toString(),
  }, f.chemin, f.nom);

  @override
  Ligne ligne(Fic f, int net, String id, {String? delaiServeur}) => Ligne(brochure ? 'Brochure' : 'Livret', '${f.nom} · ${resume(f.c, f.pages)} · bords blancs 2–3 mm', image, net, id: id, qte: f.c['qte'], delaiProduction: delaiServeur ?? delai);
}

// ---------------------------------------------------------------- dépliant (feuille pliée en deux)

class ProdDepliant extends Prod {
  @override
  String get libelle => 'Dépliant';
  @override
  String? get intro => 'Une feuille pliée en deux, imprimée recto-verso à l’atelier. Un seul PDF de 2 pages : l’extérieur, puis l’intérieur.';
  @override
  String get image => 'assets/img/accueil-depliant.jpg';
  @override
  List<String> get ext => ['pdf'];
  @override
  bool get pdfSeul => true;
  @override
  Map<String, dynamic> defaut(int pages) => {'a3': false, 'papier': '120g', 'nb': false, 'qte': 100};
  @override
  int qte(Map<String, dynamic> c) => c['qte'];
  String _f(Map<String, dynamic> c) => c['a3'] ? 'A4' : 'A5';
  @override
  String resume(Map<String, dynamic> c, int pages) => 'Dépliant ${_f(c)} · ${(c['papier'] as String).replaceAll('g', ' g')} · × ${c['qte']}';
  @override
  (String, String)? note(Map<String, dynamic> c) => ('Fichier à plat ${c['a3'] ? 'A3' : 'A4'}, plié en deux.', 'Marge de 2 mm mini tout autour ; au pli, pas de marge.');

  List<String> _papiers(Map<String, dynamic> c) => [c['a3'] ? '100g' : '90g', '120g', '160g', '200g'];

  @override
  List<Widget> options(BuildContext ctx, Map<String, dynamic> c, int pages, VoidCallback maj) => [
        Row(children: [SegC('Format', const ['A5 (A4 plié)', 'A4 (A3 plié)'], c['a3'] ? 1 : 0, (i) { c['a3'] = i == 1; if (!_papiers(c).contains(c['papier'])) c['papier'] = _papiers(c).first; maj(); })]),
        Row(children: [SegC('Papier', [for (final g in _papiers(c)) g.replaceAll('g', ' g')], _papiers(c).indexOf(c['papier']).clamp(0, 3), (i) { c['papier'] = _papiers(c)[i]; maj(); })]),
        Row(children: [SegC('Impression', const ['Couleur', 'N&B'], c['nb'] ? 1 : 0, (i) { c['nb'] = i == 1; maj(); })]),
        QteC(c['qte'], (n) { c['qte'] = n; maj(); }, max: 5000),
      ];

  Map<String, dynamic> _spec(Map<String, dynamic> c, int pages) => {
    'nature': 'replie', 'type': 'depliant', 'pages': pages, 'qte': c['qte'],
    'papier': (c['papier'] as String).replaceAll('g', ''),
    'format': c['a3'] ? 'a4' : 'a5', 'couleur': c['nb'] ? 'nb' : 'couleur',
  };

  @override
  Map<String, dynamic> corpsEstimation(Map<String, dynamic> c, int pages) => {'lignes': [_spec(c, pages)]};

  @override
  Future<Rep> envoyer(Fic f) async => Api.envoyer('/api/commande-v2/creer', {
    'lignes': jsonEncode([_spec(f.c, f.pages)]),
    'panierId': await Api.panierId(), 'canal': 'appli',
    if (f.prixAttenduCentimes != null) 'prixAttenduCentimes': f.prixAttenduCentimes.toString(),
  }, f.chemin, f.nom);

  @override
  Ligne ligne(Fic f, int net, String id, {String? delaiServeur}) => Ligne('Dépliant', '${f.nom} · ${resume(f.c, f.pages)}', image, net, id: id, qte: f.c['qte'], delaiProduction: delaiServeur ?? delai);
}


// ---------------------------------------------------------------- impression photos

class ProdPhoto extends Prod {
  @override
  Zone? zone(Map<String, dynamic> c) {
    const t = [(100.0, 150.0), (130.0, 180.0), (210.0, 297.0)];
    final i = (c['taille'] as int).clamp(0, 2);
    return Zone(t[i].$1, t[i].$2, c['marge'] == 1 ? 2 : 0, true, 'Photo ${tailles[i]}');
  }
  static const tailles = ['10×15', '13×18', 'A4'];
  static const cles = ['photo_10x15_brillant', 'photo_13x18_brillant', 'photo_a4_brillant'];
  @override
  String get libelle => 'Impression photos';
  @override
  String get image => 'assets/img/accueil-photos.jpg';
  @override
  List<String> get ext => ['jpg', 'jpeg', 'png', 'tif', 'tiff'];
  @override
  Map<String, dynamic> defaut(int pages) => {'taille': 0, 'marge': 0, 'qte': 1};
  @override
  int qte(Map<String, dynamic> c) => c['qte'];
  @override
  String resume(Map<String, dynamic> c, int pages) => '${tailles[c['taille']]} brillant · ${c['marge'] == 0 ? 'avec marge' : 'sans marge'} · × ${c['qte']}';
  @override
  (String, String)? note(Map<String, dynamic> c) => c['marge'] == 0
      ? ('Avec marge.', 'Un liseré blanc entoure votre photo : elle est imprimée entière.')
      : ('Sans marge.', 'Votre photo va jusqu’au bord ; un léger rognage est possible, gardez les sujets importants à l’intérieur.');
  @override
  List<Widget> options(BuildContext ctx, Map<String, dynamic> c, int pages, VoidCallback maj) => [
        Row(children: [SegC('Format', tailles, c['taille'], (i) { c['taille'] = i; maj(); })]),
        Row(children: [SegC('Marge', const ['Avec marge', 'Sans marge'], c['marge'], (i) { c['marge'] = i; maj(); })]),
        QteC(c['qte'], (n) { c['qte'] = n; maj(); }, max: 500),
      ];
  Map<String, dynamic> _spec(Map<String, dynamic> c) => {
    'nature': 'photo', 'format': const ['10x15', '13x18', 'a4'][c['taille'] as int],
    'qte': c['qte'], 'bord': c['marge'] == 0 ? 'avec_bord' : 'sans_bord',
  };
  @override
  Map<String, dynamic> corpsEstimation(Map<String, dynamic> c, int pages) => {'lignes': [_spec(c)]};
  @override
  Future<Rep> envoyer(Fic f) async => Api.envoyer('/api/commande-v2/creer', {
    'lignes': jsonEncode([_spec(f.c)]),
    'panierId': await Api.panierId(), 'canal': 'appli',
    if (f.prixAttenduCentimes != null) 'prixAttenduCentimes': f.prixAttenduCentimes.toString(),
  }, f.chemin, f.nom);
  @override
  Ligne ligne(Fic f, int net, String id, {String? delaiServeur}) => Ligne('Impression photos', '${f.nom} · ${resume(f.c, f.pages)}', image, net, id: id, qte: f.c['qte'], delaiProduction: delaiServeur ?? delai);
}

// ---------------------------------------------------------------- produit créé dans la Gestion (Support com'), sans écran écrit dans l'appli

class ProdGestion extends Prod {
  final Map g; // {produit, format, variantes: [{ref, impressionLib, support, qte, ttc, promo, actifAppli}]}
  ProdGestion(this.g);
  bool get ephemere => g['ephemere'] == true;
  bool rectoVerso(Map<String, dynamic> c) => choisi(c)?['impression'] == 'RV';
  List<Map> get vars => [for (final v in (g['variantes'] as List? ?? [])) if (v is Map && v['actifAppli'] != false && v['ttc'] is num) v];
  List<String> get imps => {for (final v in vars) (v['impressionLib'] ?? 'Recto').toString()}.toList();
  List<String> supportsPour(Map<String, dynamic> c) {
    final impressions = imps;
    if (impressions.isEmpty) return [];
    final impression = impressions[(c['imp'] as int).clamp(0, impressions.length - 1)];
    return {for (final v in vars) if ((v['impressionLib'] ?? 'Recto') == impression) (v['support'] ?? '').toString()}.toList();
  }
  List<Map> lots(Map<String, dynamic> c) {
    final im = imps, su = supportsPour(c);
    final i = im.isEmpty ? '' : im[(c['imp'] as int).clamp(0, im.length - 1)], s = su.isEmpty ? '' : su[(c['sup'] as int).clamp(0, su.length - 1)];
    final L = [for (final v in vars) if ((v['impressionLib'] ?? 'Recto').toString() == i && (v['support'] ?? '').toString() == s) v];
    L.sort((a, b) => ((a['qte'] ?? 0) as num).compareTo((b['qte'] ?? 0) as num));
    return L;
  }
  Map? choisi(Map<String, dynamic> c) {
    final L = lots(c);
    return L.isEmpty ? null : L[(c['lot'] as int).clamp(0, L.length - 1)];
  }
  @override
  String get libelle => '${g['produit']}${(g['format'] ?? '').toString().isEmpty ? '' : ' ${g['format']}'}';
  @override
  String get image {
    if (ephemere) return 'assets/img/accueil-ephemere.jpg';
    final nom = (g['produit'] ?? '').toString().trim().toLowerCase();
    final visuel = switch (categorie) {
      'flyers' => 'flyers',
      'cartes' => 'cartes',
      _ => nom.startsWith('set de table') ? 'set-de-table' : 'support',
    };
    return 'assets/img/accueil-$visuel.jpg';
  }
  String get categorie {
    final nom = (g['produit'] ?? '').toString().toLowerCase();
    if (nom.startsWith('flyer')) return 'flyers';
    if (nom.startsWith('carte de visite') || nom.startsWith('cartes de visite')) return 'cartes';
    return '';
  }
  @override
  List<String> get ext => ['pdf', 'jpg', 'jpeg', 'png', if (categorie.isNotEmpty) ...['tif', 'tiff']];
  @override
  Zone? zone(Map<String, dynamic> c) {
    final format = (g['format'] ?? '').toString().trim().toUpperCase();
    final taille = switch (format) {
      'A6' => (105.0, 148.0),
      'A5' => (148.0, 210.0),
      'A4' => (210.0, 297.0),
      'DL' => (99.0, 210.0),
      _ => null,
    };
    if (categorie == 'flyers' && taille != null) return Zone(taille.$1, taille.$2, 2, false, libelle);
    if (categorie != 'cartes') return null;
    final dimensions = RegExp(r'^(\d+)\s*[X×]\s*(\d+)(?:\s*MM)?$').firstMatch(format);
    if (dimensions == null) return null;
    return Zone(double.parse(dimensions.group(1)!), double.parse(dimensions.group(2)!), 2, false, libelle);
  }
  @override
  Map<String, dynamic> defaut(int pages) => {'imp': 0, 'sup': 0, 'lot': 0};
  @override
  int qte(Map<String, dynamic> c) => 1;
  @override
  String resume(Map<String, dynamic> c, int pages) {
    final v = choisi(c);
    return v == null || ephemere ? libelle : '$libelle · ${v['impressionLib'] ?? 'Recto'} · ${v['support'] ?? ''} · lot de ${v['qte']}';
  }
  @override
  List<Widget> options(BuildContext ctx, Map<String, dynamic> c, int pages, VoidCallback maj) {
    final im = imps, su = supportsPour(c), L = lots(c);
    return [
      if (im.length > 1) Row(children: [SegC('Impression', im, (c['imp'] as int).clamp(0, im.length - 1), (i) { c['imp'] = i; c['sup'] = 0; c['lot'] = 0; maj(); })]),
      if (su.length > 1) Row(children: [MenuC('Papier', su, (c['sup'] as int).clamp(0, su.length - 1), (i) { c['sup'] = i; c['lot'] = 0; maj(); })]),
      if (!ephemere) Row(children: [MenuC('Quantité', [for (final v in L) 'Lot de ${v['qte']}'], L.isEmpty ? 0 : (c['lot'] as int).clamp(0, L.length - 1), (i) { c['lot'] = i; maj(); })]),
    ];
  }
  @override
  Map<String, dynamic> corpsEstimation(Map<String, dynamic> c, int pages) => {'lignes': [{'ref': choisi(c)?['ref'], 'qte': 1}]};
  @override
  Future<Rep> envoyer(Fic f) async {
    final v = choisi(f.c);
    if (v == null) return Rep(400, {'erreur': 'Ce produit n’est plus disponible.'}, const []);
    return Api.envoyer('/api/commande-v2/creer', {
      'lignes': jsonEncode([{'ref': v['ref'], 'qte': 1}]),
      'panierId': await Api.panierId(), 'canal': 'appli',
      if (f.prixAttenduCentimes != null) 'prixAttenduCentimes': f.prixAttenduCentimes.toString(),
    }, f.chemin, f.nom, verso: rectoVerso(f.c) ? f.c['verso'] as String? : null, nomVerso: f.c['nomVerso'] as String?);
  }
  @override
  Ligne ligne(Fic f, int net, String id, {String? delaiServeur}) => Ligne(libelle, '${f.nom} · ${resume(f.c, f.pages)}', image, net, id: id, qte: 1, delaiProduction: delaiServeur ?? delai);
}

// ---------------------------------------------------------------- bâche (vendue au m²)

class ProdBache extends Prod {
  @override
  Zone? zone(Map<String, dynamic> c) => null;
  @override
  String get libelle => 'Bâche';
  @override
  String? get intro => 'Bâche PVC 510 g, impression couleur recto, vendue au m². Un côté de 490 cm au maximum. Ourlet et œillets tous les 30 cm.';
  @override
  String get image => 'assets/img/accueil-baches.jpg';
  @override
  String get delai => 'selon la commande';
  @override
  List<String> get ext => ['pdf', 'jpg', 'jpeg', 'png'];
  @override
  Map<String, dynamic> defaut(int pages) => {'l': 100, 'h': 100, 'qte': 1};
  @override
  int qte(Map<String, dynamic> c) => c['qte'];
  @override
  String resume(Map<String, dynamic> c, int pages) => '${c['l']} × ${c['h']} cm · × ${c['qte']}';
  @override
  (String, String)? note(Map<String, dynamic> c) => ((c['l'] as int) > 490 && (c['h'] as int) > 490)
      ? ('Trop grande.', 'Un des deux côtés doit faire 490 cm ou moins.')
      : ('Prix au m².', 'Le prix exact est confirmé avant l’impression.');
  @override
  List<Widget> options(BuildContext ctx, Map<String, dynamic> c, int pages, VoidCallback maj) => [
        Row(children: [
          Expanded(child: QteC(c['l'], (n) { c['l'] = n; maj(); }, max: 5000, label: 'Largeur (cm)')),
          Expanded(child: QteC(c['h'], (n) { c['h'] = n; maj(); }, max: 5000, label: 'Hauteur (cm)')),
        ]),
        QteC(c['qte'], (n) { c['qte'] = n; maj(); }, max: 100),
      ];
  @override
  Map<String, dynamic> corpsEstimation(Map<String, dynamic> c, int pages) => {'lignes': [{'nature': 'bache', 'largeur': c['l'], 'hauteur': c['h'], 'qte': c['qte']}]};
  @override
  Future<Rep> envoyer(Fic f) async {
    final c = f.c;
    return Api.envoyer('/api/commande-v2/creer', {
      'lignes': jsonEncode([{'nature': 'bache', 'largeur': c['l'], 'hauteur': c['h'], 'qte': c['qte']}]),
      'panierId': await Api.panierId(), 'canal': 'appli',
    if (f.prixAttenduCentimes != null) 'prixAttenduCentimes': f.prixAttenduCentimes.toString(),
    }, f.chemin, f.nom);
  }
  @override
  Ligne ligne(Fic f, int net, String id, {String? delaiServeur}) => Ligne('Bâche', '${f.nom} · ${resume(f.c, f.pages)}', image, net, id: id, qte: 1, delaiProduction: delaiServeur ?? delai);
}

// ---------------------------------------------------------------- l'écran

class MesFichiers extends StatefulWidget {
  final Prod prod;
  const MesFichiers(this.prod, {super.key});
  @override
  State<MesFichiers> createState() => _MesFichiersState();
}

class _MesFichiersState extends State<MesFichiers> {
  final fics = <Fic>[];
  bool envoi = false;
  Prod get p => widget.prod;
  final _srv = <String, Rep>{}, _enCours = <String>{};

  String _cle(Fic f) => jsonEncode(p.corpsEstimation(f.c, f.pages));

  int? _prix(Fic f) {
    final reponse = _srv[_cle(f)];
    return reponse?.ok == true && reponse?.m['net'] is num ? centimes(reponse!.m['net']) : null;
  }

  String? _delaiMinutes(dynamic valeur) {
    if (valeur is! int || valeur <= 0) return null;
    return valeur == 60 ? 'sous 1 h à l’atelier' : 'sous $valeur min à l’atelier';
  }

  String _fabrication(Fic f) {
    final reponse = _srv[_cle(f)]?.m;
    final minutes = _delaiMinutes(reponse?['delaiFabricationMinutes']);
    if (minutes != null) return minutes;
    final lignes = reponse?['lignes'];
    if (lignes is List && lignes.isNotEmpty && lignes.first is Map) {
      final jours = (lignes.first as Map)['delai'];
      if (jours is num && jours >= 0) return '${jours.ceil()} jour(s) ouvré(s)';
    }
    return p.delai;
  }

  bool _prixConfirme(Fic f) => _prix(f) != null;

  String _prixTexte(Fic f) {
    final prix = _prix(f);
    return prix == null ? (_srv[_cle(f)]?.erreur ?? 'Calcul du tarif…') : euros(prix);
  }

  void _demanderPrix(Fic f, {bool actualiser = false}) {
    final corps = p.corpsEstimation(f.c, f.pages);
    final cle = jsonEncode(corps);
    if (actualiser) _srv.remove(cle);
    if (_srv.containsKey(cle) || !_enCours.add(cle)) return;
    Api.post('/api/commande-v2/estimer-appli', corps).then((reponse) {
      _enCours.remove(cle);
      if (mounted) setState(() => _srv[cle] = reponse);
    });
  }

  Future<void> _choisir() async {
    final r = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: p.ext, allowMultiple: true);
    if (r == null) return;
    final nouveaux = <Fic>[];
    for (final f in r.files) {
      if (f.path == null) continue;
      int n;
      try {
        n = await compterPages(f.path!);
      } catch (_) {
        if (!mounted) return;
        await _fenetreFlyer('PDF illisible', 'Impossible de déterminer le nombre de pages de « ${f.name} ». Veuillez envoyer un PDF lisible, non protégé.', null, 'Choisir un autre fichier');
        continue;
      }
      if (!mounted) return;
      final fic = Fic(f.path!, f.name, n, p.defaut(n));
      final produit = p;
      fic.analyseCouleurEnCours = fic.origine.toLowerCase().endsWith('.pdf') &&
          produit is ProdImpression && !produit.grand;
      nouveaux.add(fic);
      _demanderPrix(fic);
    }
    if (nouveaux.isEmpty || !mounted) return;
    setState(() {
      for (final x in fics) {
        x.ouvert = false;
      }
      fics.addAll(nouveaux);
      nouveaux.first.ouvert = true;
    });
    _revenirAuxOptions();
    for (final fic in nouveaux.where((f) => f.analyseCouleurEnCours)) {
      if (!mounted) return;
      if (!fics.contains(fic)) continue;
      List<int>? couleurs;
      try {
        couleurs = await analyserCouleursPdf(fic.origine);
      } catch (_) {
        couleurs = null;
      }
      if (!mounted) return;
      if (!fics.contains(fic)) continue;
      setState(() {
        fic.analyseCouleurEnCours = false;
        fic.c['couleursDetectees'] = couleurs;
      });
    }
  }

  Future<bool> _fenetreFlyer(String titreF, String corps, String? oui, String non) async {
    final r = await showDialog<bool>(
      context: context,
      builder: (b) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: Text(titreF, style: titre(19)),
        content: Text(corps, style: texte(14.5)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(b, false), child: Text(non, style: texte(14, c: kG, w: FontWeight.w700))),
          if (oui != null) TextButton(onPressed: () => Navigator.pop(b, true), child: Text(oui, style: texte(14, c: kN, w: FontWeight.w800))),
        ],
      ),
    );
    return r ?? false;
  }

  final _options = ScrollController();

  @override
  void dispose() {
    _options.dispose();
    super.dispose();
  }

  void _revenirAuxOptions() {
    if (_options.hasClients) _options.jumpTo(0);
  }

  void _ouvrir(Fic f) {
    setState(() {
      for (final x in fics) {
        x.ouvert = identical(x, f);
      }
    });
    _revenirAuxOptions();
  }

  void _retirer(Fic f) {
    setState(() => fics.remove(f));
    if (fics.isNotEmpty) _ouvrir(_fichierCourant!);
  }

  Fic? get _fichierCourant =>
      fics.where((f) => f.ouvert).firstOrNull ??
      fics.where((f) => !f.ok).firstOrNull ??
      fics.firstOrNull;

  Future<void> _choisirFichierActif() async {
    final choisi = await showModalBottomSheet<Fic>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => FractionallySizedBox(
        heightFactor: .65,
        child: Column(children: [
          Text('Fichiers à configurer', style: titre(17)),
          const SizedBox(height: 8),
          Expanded(
            child: ListView.builder(
              itemCount: fics.length,
              itemBuilder: (context, index) {
                final f = fics[index];
                return ListTile(
                  leading: Icon(f.ok ? Icons.check_circle_outline : Icons.description_outlined),
                  title: Text(f.nom, maxLines: 2, overflow: TextOverflow.ellipsis),
                  trailing: _pastille(f),
                  selected: identical(f, _fichierCourant),
                  onTap: () => Navigator.pop(context, f),
                );
              },
            ),
          ),
        ]),
      ),
    );
    if (mounted && choisi != null && fics.contains(choisi)) _ouvrir(choisi);
  }

  void _erreurValidation(Fic f, String message) {
    setState(() => f.erreur = message);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _valider(Fic f) async {
    if (!_prixConfirme(f)) {
      final erreur = _srv[_cle(f)]?.erreur;
      _demanderPrix(f, actualiser: true);
      _erreurValidation(f, erreur ?? 'Calcul du tarif en cours.');
      return;
    }
    final produit = p;
    if (produit is ProdGestion && !produit.ephemere) {
      final rv = produit.rectoVerso(f.c);
      if (rv && f.pages == 1 && f.c['verso'] == null) {
        final selection = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: produit.ext);
        if (!mounted || selection == null || selection.files.single.path == null) return;
        final verso = selection.files.single;
        try {
          if (await compterPages(verso.path!) != 1) throw StateError('Verso multipage');
        } catch (_) {
          if (mounted) _erreurValidation(f, 'Choisissez un verso lisible d’une seule page.');
          return;
        }
        if (!mounted) return;
        f.c['verso'] = verso.path;
        f.c['nomVerso'] = verso.name;
      } else if (f.pages > (rv ? 2 : 1)) {
        _erreurValidation(f, rv ? 'Choisissez un fichier d’une ou deux pages.' : 'Le recto doit contenir une seule page.');
        return;
      }
    }
    if (_peutAjuster(f) && !f.ajuste) {
      _erreurValidation(f, 'Ajustez votre fichier avant de le valider.');
      return;
    }
    _validerOk(f);
  }

  void _validerOk(Fic f) {
    setState(() {
      f.ok = true;
      f.erreur = null;
      final suivant = fics.where((x) => !x.ok).firstOrNull;
      for (final x in fics) {
        x.ouvert = identical(x, suivant ?? f);
      }
    });
    _revenirAuxOptions();
  }

  Future<void> _ajouter() async {
    if (fics.any((f) => !_prixConfirme(f))) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Tarif Gestion indisponible. Réessayez dans quelques instants.')));
      return;
    }
    setState(() => envoi = true);
    for (final f in List<Fic>.of(fics)) {
      f.prixAttenduCentimes = _prix(f);
      final r = await p.envoyer(f);
      if (!mounted) return;
      if (!r.ok || r.m['id'] == null) {
        _demanderPrix(f, actualiser: true);
        setState(() {
          envoi = false;
          f.erreur = r.erreur;
          f.ok = false;
          for (final x in fics) {
            x.ouvert = false;
          }
          f.ouvert = true;
        });
        return;
      }
      final est = (r.m['estimation'] is Map) ? r.m['estimation'] as Map : {};
      final montant = est['net'] ?? r.m['total'];
      final net = montant != null ? centimes(montant) : f.prixAttenduCentimes!;
      if (montant == null || net != f.prixAttenduCentimes) {
        if (!mounted) return;
        await showDialog<void>(context: context, builder: (ctx) => AlertDialog(
          title: const Text('Tarif après analyse'),
          content: Text(montant == null ? 'Le tarif définitif reste à confirmer par l’atelier. Vérifiez votre panier avant de poursuivre.' : 'Le montant recalculé est de ${euros(net)}. Vérifiez votre panier avant de poursuivre.'),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Compris'))],
        ));
        if (!mounted) return;
      }
      final d = r.m['delaiFabrication'];
      final delaiServeur = _delaiMinutes(r.m['delaiFabricationMinutes']) ??
          (d is num && d >= 0 ? '${d.ceil()} jours ouvrés' : 'à confirmer');
      final ligne = p.ligne(f, net, r.m['id'].toString(), delaiServeur: delaiServeur);
      final sources = r.m['lignes'] ?? est['lignes'] ?? _srv[_cle(f)]?.m['lignes'];
      final references = <String>{
        for (final source in (sources is List ? sources : const []))
          if (source is Map && source['ref'] is String)
            for (final ref in (source['ref'] as String).split(' + '))
              if (ref.trim().isNotEmpty) ref.trim(),
      };
      etat.ajouter(Ligne(ligne.titre, ligne.detail, ligne.image, ligne.prix,
        id: ligne.id, qte: ligne.qte, delaiProduction: ligne.delaiProduction,
        references: references.toList(),
      ));
      fics.remove(f); // déjà au panier : on ne le renvoie pas si un autre fichier échoue
    }
    if (!mounted) return;
    etat.aller(2);
    Navigator.of(context).popUntil((r) => r.isFirst);
  }

  Widget _pastille(Fic f) {
    final (t, bg, fg) = f.ok ? ('Validé', const Color(0xFFE6F7D9), const Color(0xFF2D5A0C)) : f.ouvert ? ('À valider', const Color(0xFFFEF3C7), const Color(0xFF92400E)) : ('À configurer', const Color(0xFFEEF0EC), kG);
    return Container(padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4), decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10)), child: Text(t, style: texte(11.5, c: fg, w: FontWeight.w700)));
  }

  bool _peutAjuster(Fic f) => p.zone(f.c) != null && estImageFichier(f.origine);

  Future<void> _ajuster(Fic f) async {
    final z = p.zone(f.c);
    if (z == null) return;
    final r = await Navigator.of(context).push<Ajuste>(MaterialPageRoute(builder: (_) => AjusterFichier(chemin: f.origine, nom: f.nomOrigine, zone: z)));
    if (r == null || !mounted) return;
    setState(() {
      f.chemin = r.chemin;
      f.nom = r.nom;
      f.ajuste = true;
      f.erreur = null;
    });
  }

  Widget _boutonAjuster(Fic f) => GestureDetector(
        onTap: () => _ajuster(f),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: f.ajuste ? const Color(0xFFE6F7D9) : Colors.white, border: Border.all(color: f.ajuste ? kV : kN, width: 1.5), borderRadius: BorderRadius.circular(12)),
          child: Row(children: [
            Icon(f.ajuste ? Icons.check_circle_outline : Icons.crop_outlined, color: kN),
            const SizedBox(width: 10),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(f.ajuste ? 'Fichier ajusté' : 'Ajuster mon fichier', style: titre(14.5)),
              Text(f.ajuste ? 'Touchez pour modifier le cadrage.' : 'Recadrer, pivoter et vérifier le fond perdu.', style: texte(12.5, c: kG)),
            ])),
            const Icon(Icons.chevron_right),
          ]),
        ),
      );

  Widget _boutonApercu(String chemin, String nom, String libelle) =>
      TextButton.icon(
        style: TextButton.styleFrom(foregroundColor: kN),
        onPressed: () => Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => ApercuFichier(chemin: chemin, nom: nom),
        )),
        icon: const Icon(Icons.visibility_outlined, size: 19),
        label: Text(libelle),
      );

  Widget _carte(Fic f) {
    void maj() {
      setState(() {
          f.ok = false;
          f.erreur = null;
          if (f.ajuste) {
            f.ajuste = false;
            f.chemin = f.origine;
            f.nom = f.nomOrigine;
          }
        });
      _demanderPrix(f);
    }
    final lesNotes = p.notes(f.c);
    final carte = Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(color: Colors.white, border: Border.all(color: kN, width: 2), borderRadius: BorderRadius.circular(18)),
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
          child: Row(children: [
            const Icon(Icons.description_outlined, size: 22),
            const SizedBox(width: 10),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Options du fichier', style: titre(15)),
              Text('${f.nom} · ${pl(f.pages, 'page')}', style: texte(12.5, c: kG), maxLines: 1, overflow: TextOverflow.ellipsis),
            ])),
            const SizedBox(width: 8),
            _pastille(f),
          ]),
        ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Wrap(spacing: 8, children: [
                _boutonApercu(f.chemin, f.nom, 'Aperçu'),
                if (f.c['verso'] case final String verso)
                  _boutonApercu(verso, f.c['nomVerso']?.toString() ?? 'Verso', 'Aperçu du verso'),
              ]),
              if (p is ProdImpression && !(p as ProdImpression).grand && f.origine.toLowerCase().endsWith('.pdf')) ...[
                Text(f.c['couleursDetectees'] is List
                    ? 'Analyse indicative : ${(f.c['couleursDetectees'] as List).length} page(s) couleur · ${f.pages - (f.c['couleursDetectees'] as List).length} page(s) N&B'
                    : f.analyseCouleurEnCours ? 'Analyse des couleurs en cours…' : 'Analyse couleur indisponible', style: texte(13, c: kG)),
                const SizedBox(height: 10),
              ],
              for (final w in p.options(context, f.c, f.pages, maj)) ...[w, const SizedBox(height: 11)],
              Text('Prix TTC : ${_prixTexte(f)}', style: titre(16)),
              Text('Fabrication : ${_fabrication(f)}', style: texte(13, c: kG)),
              const SizedBox(height: 11),
              if (_peutAjuster(f)) ...[_boutonAjuster(f), const SizedBox(height: 11)],
              if (f.erreur != null) ...[Text(f.erreur!, style: texte(13, c: const Color(0xFFB3261E), w: FontWeight.w700)), const SizedBox(height: 11)],
              Center(
                child: GestureDetector(
                  onTap: () => _retirer(f),
                  child: Text('Retirer ce fichier', style: texte(13, w: FontWeight.w700).copyWith(decoration: TextDecoration.underline)),
                ),
              ),
            ]),
          ),
      ]),
    );
    if (lesNotes.isEmpty) return carte;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [carte, for (final n in lesNotes) Padding(padding: const EdgeInsets.only(bottom: 12), child: noteBord(n.$1, n.$2))]);
  }

  bool _dialogueRetour = false;

  Future<void> _retour() async {
    if (envoi || _dialogueRetour) return;
    if (fics.isEmpty) {
      Navigator.of(context).maybePop();
      return;
    }
    _dialogueRetour = true;
    final quitter = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Quitter la configuration ?'),
        content: const Text('Les fichiers encore sur cet écran et leurs réglages seront perdus. Les articles déjà au panier y restent.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Continuer')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Quitter')),
        ],
      ),
    );
    _dialogueRetour = false;
    if (quitter == true && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final n = fics.length;
    final valides = fics.where((f) => f.ok);
    final nOk = valides.length;
    final prixConfirmes = valides.every(_prixConfirme);
    final total = valides.fold<int>(0, (a, f) => a + (_prix(f) ?? 0));
    final courant = _fichierCourant;
    final String labelBouton = envoi
        ? 'Envoi…'
        : courant == null
            ? 'Choisir mes fichiers'
            : nOk == n
                ? 'Ajouter au panier'
                : courant.ok ? 'Fichier suivant' : 'Valider ce fichier';
    final VoidCallback? actionBouton = envoi
        ? null
        : courant == null
            ? _choisir
            : nOk == n
                ? _ajouter
                : courant.ok
                    ? () => _ouvrir(fics.firstWhere((f) => !f.ok))
                    : () => _valider(courant);
    return PopScope(
      canPop: !envoi && fics.isEmpty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _retour();
      },
      child: Scaffold(
      backgroundColor: const Color(0xFFF4F6F2),
      appBar: Haut(
        titreTxt: p is ProdImpression
            ? switch ((p as ProdImpression).type) {
                'plans' => 'Impression de plans',
                'affiches' => 'Impression d’affiches',
                _ => 'Impression de documents',
              }
            : p.libelle,
        sousTitre: 'Imprimer',
        onRetour: _retour,
        panier: false,
      ),
      body: AbsorbPointer(
        absorbing: envoi,
        child: Column(children: [
          if (n > 1)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
              child: OutlinedButton.icon(
                onPressed: _choisirFichierActif,
                icon: const Icon(Icons.folder_open_outlined, size: 20),
                label: Text('$n fichiers · ${n - nOk} à configurer'),
              ),
            ),
          Expanded(child: ListView(controller: _options, padding: const EdgeInsets.fromLTRB(16, 10, 16, 16), children: [
        if (n > 0) ...[
          Wrap(spacing: 8, runSpacing: 4, children: [
            FilledButton.tonalIcon(
              onPressed: _choisir,
              style: FilledButton.styleFrom(backgroundColor: kD, foregroundColor: kN),
              icon: const Icon(Icons.upload_file_outlined, size: 18),
              label: const Text('Ajouter un fichier'),
            ),
            TextButton.icon(
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const Scaffold(
                appBar: Haut(titreTxt: 'Panier', retour: true, panier: false),
                body: PanierEcran(apercu: true),
              ))),
              style: TextButton.styleFrom(foregroundColor: kN),
              icon: const Icon(Icons.shopping_cart_outlined, size: 18),
              label: const Text('Voir le panier'),
            ),
          ]),
          const SizedBox(height: 6),
        ],
        if (p.intro != null) ...[
          Text(p.libelle, style: titre(22)),
          const SizedBox(height: 6),
          Text(p.intro!, style: texte(13.5, c: kG)),
          const SizedBox(height: 14),
        ],
        if (n == 0)
          GestureDetector(
            onTap: _choisir,
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(border: Border.all(color: kT, width: 1.5), borderRadius: BorderRadius.circular(18)),
              child: Row(children: [
                Container(width: 52, height: 52, decoration: BoxDecoration(color: kD, borderRadius: BorderRadius.circular(14)), child: const Icon(Icons.upload_file_outlined, size: 26)),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Choisir mes fichiers', style: titre(15.5)),
                    const SizedBox(height: 2),
                    Text(p.pdfSeul ? 'PDF · un ou plusieurs fichiers' : 'PDF, image ou document · un ou plusieurs fichiers', style: texte(13.5, c: kG)),
                  ]),
                ),
              ]),
            ),
          ),
        if (courant != null) _carte(courant),
      ])),
      ]),
      ),
      bottomNavigationBar: courant == null ? null : CartePrix(
        nOk > 0 && prixConfirmes ? euros(total) : null,
        labelBouton,
        actionBouton,
        statut: '$nOk/$n validés',
      ),
      ),
    );
  }
}
