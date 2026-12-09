import 'dart:io';
import 'package:image/image.dart' as img;
import 'package:pdfx/pdfx.dart' as pdfx;
import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'theme.dart';
import 'etat.dart';
import 'api.dart';
import 'tarifs.dart';
import 'commun.dart';
import 'ajuster.dart';
import 'supports_data.dart';

/// Écran « Mes fichiers » commun à tous les produits (maquettes I2 à I5) :
/// le client dépose un ou plusieurs fichiers ; chaque fichier est une carte en menu déroulant avec ses options,
/// que le client valide un par un. Quand tout est validé, chaque fichier devient une ligne du panier.
class Fic {
  String chemin, nom;
  final String origine, nomOrigine;
  final int pages;
  final Map<String, dynamic> c;
  bool ok = false, ouvert = false, ajuste = false;
  String? erreur;
  Fic(this.chemin, this.nom, this.pages, this.c) : origine = chemin, nomOrigine = nom;
}

abstract class Prod {
  String get libelle; // barre du haut quand il n'y a pas de fichier
  String? get intro => null; // texte sous le titre (livret, brochure, dépliant)
  String get image;
  String get delai => 'sous 24 h';
  List<String> get ext;
  bool get pdfSeul => false;
  Map<String, dynamic> defaut(int pages);
  List<Widget> options(BuildContext ctx, Map<String, dynamic> c, int pages, VoidCallback maj);
  int prix(Map<String, dynamic> c, int pages);
  int qte(Map<String, dynamic> c);
  String resume(Map<String, dynamic> c, int pages);
  (String, String)? note(Map<String, dynamic> c) => null;
  /// Notes affichées sous la carte d'options (bord blanc, jeu recto-verso…) : la maquette les met hors de la carte
  List<(String, String)> notes(Map<String, dynamic> c) => [if (note(c) != null) note(c)!];
  /// Corps de la demande de prix « avec les offres du moment » au serveur (null : on garde le prix indicatif de l'appli)
  Map<String, dynamic>? corpsEstimation(Map<String, dynamic> c, int pages) => null;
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
                child: GestureDetector(
                  onTap: () => onChange(i),
                  child: Container(
                    height: 38,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: i == sel ? kN : null, border: i == sel ? null : Border.all(color: kT, width: 1.5), borderRadius: BorderRadius.circular(11)),
                    child: FittedBox(fit: BoxFit.scaleDown, child: Text(choix[i], style: texte(13, c: i == sel ? kV : kN, w: FontWeight.w700))),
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
class PagesChoix extends StatelessWidget {
  final int v;
  final ValueChanged<int> onChange;
  const PagesChoix(this.v, this.onChange, {super.key});
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('PAGES (COUVERTURE COMPRISE)', style: texte(11.5, c: kG, w: FontWeight.w700)),
        const SizedBox(height: 6),
        SizedBox(
          height: 38,
          child: ListView(scrollDirection: Axis.horizontal, children: [
            for (var p = 8; p <= 60; p += 4)
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: GestureDetector(
                  onTap: () => onChange(p),
                  child: Container(
                    width: 52,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: p == v ? kN : null, border: p == v ? null : Border.all(color: kT, width: 1.5), borderRadius: BorderRadius.circular(11)),
                    child: Text('$p', style: texte(13, c: p == v ? kV : kN, w: FontWeight.w700)),
                  ),
                ),
              ),
          ]),
        ),
      ]);
}

/// Quantité : − / nombre (touchez pour saisir) / +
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
  String get image => grand ? 'assets/img/$type.jpg' : 'assets/img/documents.jpg';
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
  int prix(Map<String, dynamic> c, int pages) => grand
      ? Tarifs.traceur(format: formats[c['format']].toLowerCase(), affiche: type == 'affiches', pages: pages, qte: c['qte'])
      : Tarifs.document(
          format: formats[c['format']].toLowerCase(), couleur: c['couleur'] == 0, pages: pages, qte: c['qte'], rv: c['impression'] == 1, papier: _pap[c['papier'] ?? 0],
          plast: c['finition'] == 1, relie: c['finition'] == 2, couverture: c['reliureType'] != 1, pagesCouleur: c['couleur'] == 2 ? (c['couleursDetectees'] as List).length : null);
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
          deuxMenus(
            MenuC('Impression', const ['Recto', 'Recto-verso'], c['impression'], (i) { c['impression'] = i; maj(); }),
            MenuC('Couleur', ['Couleur', 'N&B', if (c['couleursDetectees'] is List) 'Mixte'], c['couleur'], (i) { c['couleur'] = i; maj(); }),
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
  @override
  Map<String, dynamic>? corpsEstimation(Map<String, dynamic> c, int pages) => {
        'parcours': 'impression',
        'meta': [
          {
            'format': formats[c['format']].toLowerCase(), 'papier': grand ? (type == 'affiches' ? '180g' : '90g') : _pap[c['papier'] ?? 0], 'bord': grand ? 'sans_bord' : 'avec_bord', 'quantite': c['qte'],
            'plastification': !grand && c['finition'] == 1, 'reliure': !grand && c['finition'] == 2, 'reliureType': c['reliureType'] == 1 ? 'transparentes' : 'classique', 'finitions': !grand && c['finition'] == 2 && c['reliureType'] != 1 ? ['couverture'] : [],
            'recto': !grand && c['impression'] == 1 ? 'recto_verso' : 'recto', 'couleur': grand || c['couleur'] == 0 ? 'couleur' : c['couleur'] == 2 ? 'mixte' : 'nb', 'pages': pages, 'pagesCouleur': !grand && c['couleur'] == 2 ? c['couleursDetectees'] : [],
          }
        ],
      };
  @override
  Future<Rep> envoyer(Fic f) async {
    final c = f.c;
    final fmt = formats[c['format']].toLowerCase();
    final meta = [
      {
        'format': fmt, 'papier': grand ? (type == 'affiches' ? '180g' : '90g') : _pap[c['papier'] ?? 0], 'bord': grand ? 'sans_bord' : 'avec_bord', 'categorie': fmt, 'quantite': c['qte'],
        'recto': !grand && c['impression'] == 1 ? 'recto_verso' : 'recto', 'couleur': grand || c['couleur'] == 0 ? 'couleur' : c['couleur'] == 2 ? 'mixte' : 'nb', 'pagesCouleur': !grand && c['couleur'] == 2 ? c['couleursDetectees'] : [],
        'orientation': 'auto', 'taille': 'adaptee', 'pages': f.pages, 'plage': '', 'plastification': !grand && c['finition'] == 1,
        'reliure': !grand && c['finition'] == 2, 'reliureType': c['reliureType'] == 1 ? 'transparentes' : 'classique', 'finitions': !grand && c['finition'] == 2 && c['reliureType'] != 1 ? ['couverture'] : [],
      }
    ];
    return Api.envoyer('/api/upload', {'meta': jsonEncode(meta), 'panierId': await Api.panierId(), 'parcours': 'impression', 'intention': 'precommande'}, f.chemin, f.nom);
  }
  @override
  Ligne ligne(Fic f, int net, String id, {String? delaiServeur}) => Ligne(grand ? (type == 'affiches' ? 'Affiches' : 'Plans') : 'Impression de documents', '${f.nom} · ${resume(f.c, f.pages)}', image, net, id: id, qte: f.c['qte'], delaiProduction: delaiServeur ?? delai);
}

// ---------------------------------------------------------------- flyers et cartes de visite

class ProdSupport extends Prod {
  final String type; // flyers | cartes
  ProdSupport(this.type);
  @override
  Zone? zone(Map<String, dynamic> c) {
    final x = sup(c);
    if (flyers) {
      final k = x.cle;
      final d = k.contains('_a6') ? (105.0, 148.0) : k.contains('_dl') ? (99.0, 210.0) : k.contains('_a4') ? (210.0, 297.0) : (148.0, 210.0);
      return Zone(d.$1, d.$2, 2, false, x.label);
    }
    final rond = x.cle.contains('carre') || x.cle.endsWith('_rond');
    return Zone(rond ? 55.0 : 85.0, 55.0, 2, false, 'Carte de visite');
  }
  bool get flyers => type == 'flyers';
  @override
  String get delai => flyers ? '5 jours' : '3 jours';
  List<(String, bool Function(Sup))> get formes => flyers
      ? [
          ('A6', (x) => x.cle.contains('_a6')),
          ('A5', (x) => x.cle.contains('_a5')),
          ('DL', (x) => x.cle.contains('_dl')),
          ('A4', (x) => x.cle.contains('_a4')),
        ]
      : [
          ('Coins droits', (x) => x.cle.startsWith('carte_') && !x.cle.contains('arrondi') && !x.cle.contains('carre') && !x.cle.contains('rond')),
          ('Coins arrondis', (x) => x.cle.contains('arrondi')),
          ('Carrées', (x) => x.cle.contains('carre')),
          ('Rondes', (x) => x.cle.endsWith('_rond')),
        ];
  List<Sup> opts(Map<String, dynamic> c) => supports.where((x) => (flyers ? x.cle.startsWith('flx_') : x.cle.startsWith('carte_')) && formes[c['forme']].$2(x)).toList();
  Sup sup(Map<String, dynamic> c) {
    final o = opts(c);
    return o[(c['option'] as int).clamp(0, o.length - 1)];
  }

  @override
  String get libelle => flyers ? 'Mes flyers' : 'Mes cartes de visite';
  @override
  String get image => 'assets/img/${flyers ? 'flyers' : 'cartes'}.jpg';
  @override
  List<String> get ext => ['pdf', 'jpg', 'jpeg', 'png', 'tif', 'tiff'];
  @override
  Map<String, dynamic> defaut(int pages) => {'forme': 0, 'option': 0, 'face': 1, 'qi': 1};
  @override
  int qte(Map<String, dynamic> c) => Tarifs.qtesSupport[c['qi']];
  bool rv(Map<String, dynamic> c) => c['face'] == 1 && sup(c).rv.isNotEmpty;
  @override
  int prix(Map<String, dynamic> c, int pages) => Tarifs.support(sup(c).cle, rv(c), qte(c));
  @override
  String resume(Map<String, dynamic> c, int pages) => '${sup(c).label} · ${rv(c) ? 'recto-verso' : 'recto'} · × ${qte(c)}';

  String _papier(Sup s) => s.papier.isNotEmpty ? s.papier : (s.cle.contains('350') ? '350 g mat' : 'Papier standard de l’atelier');

  void _choisirPapier(BuildContext ctx, Map<String, dynamic> c, VoidCallback maj) {
    showModalBottomSheet(
      context: ctx,
      backgroundColor: Colors.white,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (b) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.8),
          child: ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(16, 16, 16, 12), children: [
            Text('Papier et finition', style: titre(17)),
            const SizedBox(height: 10),
            for (final (i, o) in opts(c).indexed)
              GestureDetector(
                onTap: () {
                  c['option'] = i;
                  maj();
                  Navigator.pop(b);
                },
                child: Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.fromLTRB(14, 11, 14, 11),
                  decoration: BoxDecoration(color: c['option'] == i ? kD : null, border: Border.all(color: c['option'] == i ? kN : kT, width: c['option'] == i ? 2 : 1.5), borderRadius: BorderRadius.circular(16)),
                  child: Row(children: [
                    Pastille(c['option'] == i),
                    const SizedBox(width: 12),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(_papier(o), style: titre(14.5)),
                      Text('Délai ${o.delai}${o.rv.isEmpty ? ' · recto seul' : ''}', style: texte(12.5, c: kG)),
                    ])),
                    Text('dès ${euros((o.recto.first * 100).round())}', style: texte(12.5, w: FontWeight.w700)),
                  ]),
                ),
              ),
          ]),
        ),
      ),
    );
  }

  @override
  List<Widget> options(BuildContext ctx, Map<String, dynamic> c, int pages, VoidCallback maj) {
    final s = sup(c);
    return [
      Row(children: [
        SegC(flyers ? 'Format' : 'Forme', [for (final f in formes) f.$1], c['forme'], (i) {
          c['forme'] = i;
          c['option'] = 0;
          maj();
        })
      ]),
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('PAPIER ET FINITION', style: texte(11.5, c: kG, w: FontWeight.w700)),
        const SizedBox(height: 6),
        GestureDetector(
          onTap: () => _choisirPapier(ctx, c, maj),
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 9, 10, 9),
            decoration: BoxDecoration(color: kD, border: Border.all(color: kN, width: 2), borderRadius: BorderRadius.circular(14)),
            child: Row(children: [
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(_papier(s), style: titre(13.5)),
                Text('Délai ${s.delai}${s.rv.isEmpty ? ' · recto seul' : ''}', style: texte(12, c: kG)),
              ])),
              const Icon(Icons.expand_more, size: 22),
            ]),
          ),
        ),
      ]),
      if (s.rv.isNotEmpty) Row(children: [SegC('Impression', const ['Recto', 'Recto-verso'], c['face'], (i) { c['face'] = i; maj(); })]),
      Row(children: [SegC('Quantité', [for (final q in Tarifs.qtesSupport) '$q'], c['qi'], (i) { c['qi'] = i; maj(); })]),
    ];
  }

  @override
  Map<String, dynamic>? corpsEstimation(Map<String, dynamic> c, int pages) => {
    'parcours': 'support',
    'support': {'support': sup(c).cle, 'type': sup(c).label, 'recto': rv(c) ? 'recto_verso' : 'recto', 'quantite': qte(c)},
  };
  @override
  Future<Rep> envoyer(Fic f) async {
    final c = f.c;
    final s = sup(c);
    return Api.envoyer('/api/upload', {
      'meta': jsonEncode([{'format': s.cle, 'categorie': s.cle, 'quantite': qte(c), 'papier': '80g', if (c['verso'] != null) 'face': 'recto'}, if (c['verso'] != null && rv(c)) {'format': s.cle, 'categorie': s.cle, 'quantite': qte(c), 'papier': '80g', 'face': 'verso'}]),
      'support': jsonEncode({'support': s.cle, 'type': s.label, 'recto': rv(c) ? 'recto_verso' : 'recto', 'quantite': qte(c)}),
      'panierId': await Api.panierId(),
      'parcours': 'support',
      'intention': 'precommande',
    }, f.chemin, f.nom, verso: rv(c) ? c['verso'] as String? : null, nomVerso: c['nomVerso'] as String?);
  }

  @override
  Ligne ligne(Fic f, int net, String id, {String? delaiServeur}) => Ligne(flyers ? 'Flyers' : 'Cartes de visite', '${resume(f.c, f.pages)} · ${f.nom}', image, net, id: id, qte: qte(f.c), delaiProduction: delaiServeur ?? sup(f.c).delai);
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
  String get image => 'assets/img/brochures.jpg';
  @override
  List<String> get ext => ['pdf'];
  @override
  bool get pdfSeul => true;
  @override
  Map<String, dynamic> defaut(int pages) => {'pages': ((pages / 4).ceil() * 4).clamp(8, 60), 'couv': '200g', 'couvNb': false, 'inter': '80g', 'intNb': false, 'qte': brochure ? 10 : 25};
  @override
  int qte(Map<String, dynamic> c) => c['qte'];
  @override
  int prix(Map<String, dynamic> c, int pages) => Tarifs.brochure(a3: brochure, pages: c['pages'], qte: c['qte'], couv: c['couv'], inter: c['inter'], couvNb: c['couvNb'], intNb: c['intNb']);
  @override
  String resume(Map<String, dynamic> c, int pages) => '${c['pages']} pages · $fmt · × ${c['qte']}';
  @override
  (String, String)? note(Map<String, dynamic> c) => ('Bords blancs de 2 à 3 mm.', 'Imprimé à l’atelier, votre fichier ne va pas jusqu’au bord de la feuille.');

  static const _couv = ['160g', '200g'];
  static const _inter = ['80g', '90g', '120g', '160g'];
  String _g(String g) => g.replaceAll('g', ' g');

  @override
  List<Widget> options(BuildContext ctx, Map<String, dynamic> c, int pages, VoidCallback maj) => [
        PagesChoix(c['pages'], (p) { c['pages'] = p; maj(); }),
        ligneSeg([
          SegC('Couverture', [for (final g in _couv) _g(g)], _couv.indexOf(c['couv']).clamp(0, 1), (i) { c['couv'] = _couv[i]; maj(); }),
          SegC('Impression', const ['Couleur', 'N&B'], c['couvNb'] ? 1 : 0, (i) { c['couvNb'] = i == 1; maj(); }),
        ]),
        ligneSeg([
          SegC('Intérieur', [for (final g in _inter) _g(g)], _inter.indexOf(c['inter']).clamp(0, 3), (i) { c['inter'] = _inter[i]; maj(); }, flex: 2),
          SegC('Impression', const ['Couleur', 'N&B'], c['intNb'] ? 1 : 0, (i) { c['intNb'] = i == 1; maj(); }),
        ]),
        QteC(c['qte'], (n) { c['qte'] = n; maj(); }, max: 2000),
      ];

  @override
  Map<String, dynamic> _support(Map<String, dynamic> c) {
    final nm = (bool nb) => nb ? 'N&B' : 'couleur';
    final sp = {
      'support': 'brochure_atelier', 'type': 'Brochure à l’atelier', if (!brochure) 'livret': 'Livret', 'formatAtelier': brochure ? 'a4' : 'a5',
      'format': brochure ? 'A4 (feuille A3 pliée)' : 'A5 (feuille A4 pliée)', 'pages': c['pages'], 'couverture': c['couv'], 'interieur': c['inter'],
      'couleurCouverture': c['couvNb'] ? 'nb' : 'couleur', 'couleurInterieur': c['intNb'] ? 'nb' : 'couleur', 'quantite': c['qte'], 'recto': 'recto_verso',
      'papier': 'Couverture ${_g(c['couv'])} ${nm(c['couvNb'])}', 'grammage': 'Intérieur ${_g(c['inter'])} ${nm(c['intNb'])}',
      'detail': '${c['pages']} pages · agrafée · bords blancs 2–3 mm acceptés',
    };
    return sp;
  }

  @override
  Map<String, dynamic>? corpsEstimation(Map<String, dynamic> c, int pages) => {'parcours': 'support', 'support': _support(c)};

  @override
  Future<Rep> envoyer(Fic f) async {
    final c = f.c;
    final sp = _support(c);
    return Api.envoyer('/api/upload', {
      'meta': jsonEncode([{'quantite': c['qte'], 'recto': 'recto_verso', 'face': 'recto_verso', 'fichiers': 'un'}]),
      'support': jsonEncode(sp),
      'panierId': await Api.panierId(),
      'parcours': 'support',
      'intention': 'precommande',
    }, f.chemin, f.nom);
  }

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
  String get image => 'assets/img/brochures.jpg';
  @override
  List<String> get ext => ['pdf'];
  @override
  bool get pdfSeul => true;
  @override
  Map<String, dynamic> defaut(int pages) => {'a3': false, 'papier': '120g', 'nb': false, 'qte': 100};
  @override
  int qte(Map<String, dynamic> c) => c['qte'];
  @override
  int prix(Map<String, dynamic> c, int pages) => Tarifs.depliant(a3: c['a3'], qte: c['qte'], papier: c['papier'], nb: c['nb']);
  String _f(Map<String, dynamic> c) => c['a3'] ? 'A4' : 'A5';
  @override
  String resume(Map<String, dynamic> c, int pages) => 'Dépliant ${_f(c)} · ${(c['papier'] as String).replaceAll('g', ' g')} · × ${c['qte']}';
  @override
  (String, String)? note(Map<String, dynamic> c) => ('Fichier à plat ${c['a3'] ? 'A3' : 'A4'}, plié en deux.', 'Marge de 2 mm mini tout autour ; au pli, pas de marge.');

  static const _pap = ['90g', '120g', '160g', '200g'];

  @override
  List<Widget> options(BuildContext ctx, Map<String, dynamic> c, int pages, VoidCallback maj) => [
        Row(children: [SegC('Format', const ['A5 (A4 plié)', 'A4 (A3 plié)'], c['a3'] ? 1 : 0, (i) { c['a3'] = i == 1; maj(); })]),
        Row(children: [SegC('Papier', [for (final g in _pap) g.replaceAll('g', ' g')], _pap.indexOf(c['papier']).clamp(0, 3), (i) { c['papier'] = _pap[i]; maj(); })]),
        Row(children: [SegC('Impression', const ['Couleur', 'N&B'], c['nb'] ? 1 : 0, (i) { c['nb'] = i == 1; maj(); })]),
        QteC(c['qte'], (n) { c['qte'] = n; maj(); }, max: 5000),
      ];

  @override
  Map<String, dynamic> _support(Map<String, dynamic> c) {
    final sp = {
      'support': 'depliant_atelier', 'type': 'Dépliant à l’atelier', 'formatAtelier': c['a3'] ? 'a4' : 'a5',
      'format': c['a3'] ? 'A4 (feuille A3 pliée)' : 'A5 (feuille A4 pliée)', 'papier': (c['papier'] as String).replaceAll('g', ' g'), 'couleur': c['nb'] ? 'nb' : 'couleur',
      'quantite': c['qte'], 'recto': 'recto_verso', 'grammage': '', 'detail': 'Plié en deux · ${c['nb'] ? 'noir et blanc' : 'couleur'} · bords blancs 2–3 mm acceptés',
    };
    return sp;
  }

  @override
  Map<String, dynamic>? corpsEstimation(Map<String, dynamic> c, int pages) => {'parcours': 'support', 'support': _support(c)};

  @override
  Future<Rep> envoyer(Fic f) async {
    final c = f.c;
    final sp = _support(c);
    return Api.envoyer('/api/upload', {
      'meta': jsonEncode([{'quantite': c['qte'], 'recto': 'recto_verso', 'face': 'recto_verso', 'fichiers': 'un'}]),
      'support': jsonEncode(sp),
      'panierId': await Api.panierId(),
      'parcours': 'support',
      'intention': 'precommande',
    }, f.chemin, f.nom);
  }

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
  String get image => 'assets/img/photos.jpg';
  @override
  List<String> get ext => ['jpg', 'jpeg', 'png', 'tif', 'tiff'];
  @override
  Map<String, dynamic> defaut(int pages) => {'taille': 0, 'marge': 0, 'qte': 1};
  @override
  int qte(Map<String, dynamic> c) => c['qte'];
  @override
  int prix(Map<String, dynamic> c, int pages) => Tarifs.photo(c['taille'], c['qte']);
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
  @override
  Map<String, dynamic>? corpsEstimation(Map<String, dynamic> c, int pages) => {
        'parcours': 'support',
        'support': {'support': cles[c['taille']], 'type': 'Photo ${tailles[c['taille']]} brillant', 'quantite': c['qte'], 'recto': 'recto'},
      };
  @override
  Future<Rep> envoyer(Fic f) async {
    final c = f.c;
    final k = cles[c['taille']];
    return Api.envoyer('/api/upload', {
      'meta': jsonEncode([{'quantite': c['qte'], 'format': k, 'bord': c['marge'] == 0 ? 'avec_bord' : 'sans_bord'}]),
      'support': jsonEncode({'support': k, 'type': 'Photo ${tailles[c['taille']]} brillant', 'quantite': c['qte'], 'recto': 'recto'}),
      'panierId': await Api.panierId(),
      'parcours': 'support',
      'intention': 'precommande',
    }, f.chemin, f.nom);
  }
  @override
  Ligne ligne(Fic f, int net, String id, {String? delaiServeur}) => Ligne('Impression photos', '${f.nom} · ${resume(f.c, f.pages)}', image, net, id: id, qte: f.c['qte'], delaiProduction: delaiServeur ?? delai);
}

// ---------------------------------------------------------------- produit créé dans la Gestion (Support com'), sans écran écrit dans l'appli

class ProdGestion extends Prod {
  final Map g; // {produit, format, variantes: [{ref, impressionLib, support, qte, ttc, promo, actifAppli}]}
  ProdGestion(this.g);
  List<Map> get vars => [for (final v in (g['variantes'] as List? ?? [])) if (v is Map && v['actifAppli'] != false && v['ttc'] is num) v];
  List<String> get imps => {for (final v in vars) (v['impressionLib'] ?? 'Recto').toString()}.toList();
  List<String> get sups => {for (final v in vars) (v['support'] ?? '').toString()}.toList();
  List<Map> lots(Map<String, dynamic> c) {
    final im = imps, su = sups;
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
  String get image => 'assets/img/documents.jpg';
  @override
  List<String> get ext => ['pdf', 'jpg', 'jpeg', 'png'];
  @override
  Map<String, dynamic> defaut(int pages) => {'imp': 0, 'sup': 0, 'lot': 0};
  @override
  int qte(Map<String, dynamic> c) => 1;
  @override
  int prix(Map<String, dynamic> c, int pages) {
    final v = choisi(c);
    if (v == null) return 0;
    final pr = v['promo'];
    final ttc = (pr is Map && pr['ttc'] is num && (pr['ttc'] as num) < (v['ttc'] as num)) ? pr['ttc'] as num : v['ttc'] as num;
    return (ttc * 100).round();
  }
  @override
  String resume(Map<String, dynamic> c, int pages) {
    final v = choisi(c);
    return v == null ? libelle : '$libelle · ${v['impressionLib'] ?? 'Recto'} · ${v['support'] ?? ''} · lot de ${v['qte']}';
  }
  @override
  List<Widget> options(BuildContext ctx, Map<String, dynamic> c, int pages, VoidCallback maj) {
    final im = imps, su = sups, L = lots(c);
    return [
      if (im.length > 1) Row(children: [SegC('Impression', im, (c['imp'] as int).clamp(0, im.length - 1), (i) { c['imp'] = i; c['lot'] = 0; maj(); })]),
      if (su.length > 1) Row(children: [MenuC('Papier', su, (c['sup'] as int).clamp(0, su.length - 1), (i) { c['sup'] = i; c['lot'] = 0; maj(); })]),
      Row(children: [MenuC('Quantité', [for (final v in L) 'Lot de ${v['qte']}'], L.isEmpty ? 0 : (c['lot'] as int).clamp(0, L.length - 1), (i) { c['lot'] = i; maj(); })]),
    ];
  }
  @override
  Map<String, dynamic>? corpsEstimation(Map<String, dynamic> c, int pages) => {'lignes': [{'ref': choisi(c)?['ref'], 'qte': 1}]};
  @override
  Future<Rep> envoyer(Fic f) async {
    final v = choisi(f.c);
    if (v == null) return Rep(400, {'erreur': 'Ce produit n’est plus disponible.'}, const []);
    return Api.envoyer('/api/commande-v2/creer', {
      'lignes': jsonEncode([{'ref': v['ref'], 'qte': 1}]),
      'panierId': await Api.panierId(), 'canal': 'appli',
    }, f.chemin, f.nom);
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
  String get image => 'assets/img/affiches.jpg';
  @override
  String get delai => 'selon la commande';
  @override
  List<String> get ext => ['pdf', 'jpg', 'jpeg', 'png'];
  @override
  Map<String, dynamic> defaut(int pages) => {'l': 100, 'h': 100, 'qte': 1};
  @override
  int qte(Map<String, dynamic> c) => c['qte'];
  @override
  int prix(Map<String, dynamic> c, int pages) => ((c['l'] * c['h'] / 10000.0 * Tarifs.bacheM2 * 100).round()) * (c['qte'] as int);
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
  Map<String, dynamic>? corpsEstimation(Map<String, dynamic> c, int pages) => {'lignes': [{'nature': 'bache', 'largeur': c['l'], 'hauteur': c['h'], 'qte': c['qte']}]};
  @override
  Future<Rep> envoyer(Fic f) async {
    final c = f.c;
    return Api.envoyer('/api/commande-v2/creer', {
      'lignes': jsonEncode([{'nature': 'bache', 'largeur': c['l'], 'hauteur': c['h'], 'qte': c['qte']}]),
      'panierId': await Api.panierId(), 'canal': 'appli',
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
  final _srv = <String, int>{}, _enCours = <String>{};
  bool _prixConfirme(Fic f) {
    final corps = p.corpsEstimation(f.c, f.pages);
    return corps != null && _srv.containsKey(jsonEncode(corps));
  }
  String _prixTexte(Fic f) => _prixConfirme(f) ? euros(_px(f)) : 'Tarif indicatif : ${euros(_px(f))}';

  /// Prix du fichier : celui du serveur (avec les offres du moment) dès qu'il est arrivé, sinon le prix indicatif de l'appli
  int _px(Fic f) {
    final corps = p.corpsEstimation(f.c, f.pages);
    if (corps == null) return p.prix(f.c, f.pages);
    final k = jsonEncode(corps);
    final v = _srv[k];
    if (v == null && _enCours.add(k)) {
      Api.post(corps.containsKey('lignes') ? '/api/commande-v2/estimer-appli' : '/api/tarifs/estimer', corps).then((r) {
        _enCours.remove(k);
        if (r.ok && r.m['net'] != null) {
          _srv[k] = centimes(r.m['net']);
          if (mounted) setState(() {});
        } else {
          // Pas de réponse : on réessaie un peu plus tard, le prix se met alors à jour tout seul
          Future.delayed(const Duration(seconds: 3), () {
            if (mounted) setState(() {});
          });
        }
      });
    }
    return v ?? p.prix(f.c, f.pages);
  }

  @override
  void initState() {
    super.initState();
    Tarifs.charger().then((_) => mounted ? setState(() {}) : null);
    Tarifs.chargerBache().then((_) => mounted ? setState(() {}) : null);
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
      final c = p.defaut(n);
      if (f.path!.toLowerCase().endsWith('.pdf') && p is ProdImpression) {
        try {
          c['couleursDetectees'] = await analyserCouleursPdf(f.path!);
        } catch (_) {
          c['couleursDetectees'] = null;
        }
      }
      final pr = p;
      if (pr is ProdSupport && pr.flyers) {
        // Flyers : 1 page = recto, 2 pages = recto verso ; confirmation, refus au-delà
        if (n > 2) {
          if (mounted) await _fenetreFlyer('Un flyer fait 1 ou 2 pages', 'Votre fichier « ${f.name} » contient $n pages. Envoyez un PDF d’une page (recto) ou de deux pages (recto verso).', null, 'Choisir un autre fichier');
          continue;
        }
        if (!mounted) return;
        var rv = n == 2;
        if (n == 1) {
          final ajouterVerso = await _fenetreFlyer('Choisir les faces', 'Ce fichier contient une page. Souhaitez-vous ajouter un fichier séparé pour le verso ?', 'Ajouter le verso', 'Recto seul');
          if (ajouterVerso) {
            final v = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: pr.ext);
            if (v == null || v.files.single.path == null) continue;
            final vf = v.files.single;
            try {
              if (await compterPages(vf.path!) != 1) throw StateError('Verso multipage');
            } catch (_) {
              if (mounted) await _fenetreFlyer('Verso invalide', 'Le verso doit être un fichier lisible d’une seule page.', null, 'Recommencer');
              continue;
            }
            c['verso'] = vf.path!;
            c['nomVerso'] = vf.name;
            rv = true;
          }
        }
        if (!mounted) return;
        final ok = await _fenetreFlyer(rv ? 'Flyer recto verso' : 'Flyer recto seul',
            rv ? (c['verso'] != null ? 'Recto : ${f.name} · Verso : ${c['nomVerso']}' : 'Votre fichier contient 2 pages : le flyer sera imprimé en recto verso, la page 1 au recto et la page 2 au verso.') : 'Votre fichier contient 1 page : le flyer sera imprimé en recto seul, le verso restera blanc.', 'Je confirme', 'Changer de fichier');
        if (!ok) continue;
        c['face'] = rv ? 1 : 0;
      }
      nouveaux.add(Fic(f.path!, f.name, c['verso'] != null ? 2 : n, c));
    }
    if (nouveaux.isEmpty || !mounted) return;
    setState(() {
      for (final x in fics) {
        x.ouvert = false;
      }
      fics.addAll(nouveaux);
      nouveaux.first.ouvert = true;
    });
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

  void _ouvrir(Fic f) => setState(() {
        final v = !f.ouvert;
        for (final x in fics) {
          x.ouvert = false;
        }
        f.ouvert = v;
      });

  void _valider(Fic f) {
    if (p.corpsEstimation(f.c, f.pages) != null && !_prixConfirme(f)) {
      setState(() => f.erreur = 'Tarif Gestion en attente. Réessayez dans quelques instants.');
      return;
    }
    final produit = p;
    if (produit is ProdSupport && produit.flyers && produit.rv(f.c) && f.pages != 2) {
      setState(() => f.erreur = 'Ajoutez un verso ou choisissez recto seul.');
      return;
    }
    if (_peutAjuster(f) && !f.ajuste) {
      setState(() => f.erreur = 'Ajustez votre fichier avant de le valider.');
      return;
    }
    _validerOk(f);
  }

  void _validerOk(Fic f) => setState(() {
        f.ok = true;
        f.ouvert = false;
        f.erreur = null;
        for (final x in fics) {
          if (!x.ok) {
            x.ouvert = true;
            break;
          }
        }
      });

  Future<void> _ajouter() async {
    if (fics.any((f) => p.corpsEstimation(f.c, f.pages) != null && !_prixConfirme(f))) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Tarif Gestion indisponible. Réessayez dans quelques instants.')));
      return;
    }
    setState(() => envoi = true);
    for (final f in List<Fic>.of(fics)) {
      final r = await p.envoyer(f);
      if (!mounted) return;
      if (!r.ok || r.m['id'] == null) {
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
      final net = montant != null ? centimes(montant) : p.prix(f.c, f.pages);
      if (montant == null || net != _px(f)) {
        if (!mounted) return;
        await showDialog<void>(context: context, builder: (ctx) => AlertDialog(
          title: const Text('Tarif après analyse'),
          content: Text(montant == null ? 'Le tarif définitif reste à confirmer par l’atelier. Vérifiez votre panier avant de poursuivre.' : 'Le montant recalculé est de ${euros(net)}. Vérifiez votre panier avant de poursuivre.'),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Compris'))],
        ));
        if (!mounted) return;
      }
      final d = r.m['delaiFabrication'];
      final delaiServeur = d is num && d >= 0 ? '${d.ceil()} jours ouvrés' : null;
      etat.ajouter(p.ligne(f, net, r.m['id'].toString(), delaiServeur: delaiServeur));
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

  Widget _carte(Fic f) {
    void maj() => setState(() {
          f.ok = false;
          f.erreur = null;
          if (f.ajuste) {
            f.ajuste = false;
            f.chemin = f.origine;
            f.nom = f.nomOrigine;
          }
        });
    final lesNotes = f.ouvert ? p.notes(f.c) : const <(String, String)>[];
    final carte = Container(
      margin: EdgeInsets.only(bottom: lesNotes.isEmpty ? 12 : 12),
      decoration: BoxDecoration(color: Colors.white, border: Border.all(color: f.ouvert ? kN : kT, width: f.ouvert ? 2 : 1.5), borderRadius: BorderRadius.circular(18)),
      child: Column(children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _ouvrir(f),
          child: Padding(
            padding: EdgeInsets.fromLTRB(14, f.ouvert ? 12 : 11, 14, f.ouvert ? 6 : 11),
            child: Row(children: [
              Container(width: 40, height: 40, decoration: BoxDecoration(color: kD, borderRadius: BorderRadius.circular(12)), child: Icon(f.ok ? Icons.check : Icons.description_outlined, size: 22)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  if (f.ouvert) Text('Options du fichier', style: titre(15)),
                  if (!f.ouvert) Text(f.nom, style: titre(14.5), maxLines: 1, overflow: TextOverflow.ellipsis),
                  if (f.ouvert) Text('${f.nom} · ${pl(f.pages, 'page')}', style: texte(12.5, c: kG), maxLines: 1, overflow: TextOverflow.ellipsis),
                  if (!f.ouvert) Text(f.ok ? '${p.resume(f.c, f.pages)} · ${_prixTexte(f)}' : '${pl(f.pages, 'page')} · à configurer', style: texte(12.5, c: kG), maxLines: 1, overflow: TextOverflow.ellipsis),
                ]),
              ),
              const SizedBox(width: 8),
              _pastille(f),
              Icon(f.ouvert ? Icons.expand_less : Icons.expand_more, size: 22),
            ]),
          ),
        ),
        if (f.ouvert)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (f.c['nomVerso'] != null) Text('Verso : ${f.c['nomVerso']}', style: texte(13, c: kG)),
              if (p is ProdImpression && f.origine.toLowerCase().endsWith('.pdf')) ...[
                Text(f.c['couleursDetectees'] is List
                    ? 'Analyse indicative : ${(f.c['couleursDetectees'] as List).length} page(s) couleur · ${f.pages - (f.c['couleursDetectees'] as List).length} page(s) N&B'
                    : 'Analyse couleur indisponible', style: texte(13, c: kG)),
                const SizedBox(height: 10),
              ],
              for (final w in p.options(context, f.c, f.pages, maj)) ...[w, const SizedBox(height: 11)],
              if (_peutAjuster(f)) ...[_boutonAjuster(f), const SizedBox(height: 11)],
              if (f.erreur != null) ...[Text(f.erreur!, style: texte(13, c: const Color(0xFFB3261E), w: FontWeight.w700)), const SizedBox(height: 11)],
              GestureDetector(
                onTap: () => _valider(f),
                child: Container(
                  height: 44,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: kV, borderRadius: BorderRadius.circular(12)),
                  child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [const Icon(Icons.check, size: 18), const SizedBox(width: 8), Text('Valider ce fichier', style: titre(14.5))]),
                ),
              ),
              const SizedBox(height: 10),
              Center(
                child: GestureDetector(
                  onTap: () => setState(() => fics.remove(f)),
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

  @override
  Widget build(BuildContext context) {
    final n = fics.length;
    final nOk = fics.where((f) => f.ok).length;
    final total = fics.fold<int>(0, (a, f) => a + _px(f));
    final prixConfirmes = fics.every(_prixConfirme);
    final premier = fics.where((x) => !x.ok).isEmpty ? null : fics.firstWhere((x) => !x.ok);
    final String labelBouton = envoi ? 'Envoi…' : n == 0 ? 'Choisir mes fichiers' : nOk == n ? 'Ajouter au panier' : 'Valider';
    final VoidCallback? actionBouton = envoi ? null : n == 0 ? _choisir : nOk == n ? _ajouter : (premier == null ? null : () => _valider(premier));
    return Scaffold(
      backgroundColor: const Color(0xFFF4F6F2),
      body: Column(children: [
        EnteteM(p is ProdImpression ? ((p as ProdImpression).type == 'plans' ? 'Impression de plans' : (p as ProdImpression).type == 'affiches' ? 'Impression d’affiches' : 'Impression de documents') : p.libelle, 'Imprimer'),
        Expanded(child: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 16), children: [
        if (p.intro != null) ...[
          Text(p.libelle, style: titre(22)),
          const SizedBox(height: 6),
          Text(p.intro!, style: texte(13.5, c: kG)),
          const SizedBox(height: 14),
        ],
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Row(children: [
            const Icon(Icons.schedule, size: 18),
            const SizedBox(width: 6),
            Text('Délai : ${p.delai}', style: texte(13.5, w: FontWeight.w700)),
          ]),
        ),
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
        for (final f in fics) _carte(f),
        if (n > 0)
          GestureDetector(
            onTap: envoi ? null : _choisir,
            child: Container(
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(border: Border.all(color: kN, width: 2), borderRadius: BorderRadius.circular(14)),
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [const Icon(Icons.upload_file_outlined, size: 18), const SizedBox(width: 8), Text('Ajouter un autre fichier', style: titre(14))]),
            ),
          ),
      ])),
      ]),
      bottomNavigationBar: CartePrix(n == 0 ? '—' : prixConfirmes ? euros(total) : 'Est. ${euros(total)}', labelBouton, actionBouton),
    );
  }
}
