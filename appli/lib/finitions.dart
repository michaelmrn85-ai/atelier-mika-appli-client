import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:printing/printing.dart';
import 'theme.dart';
import 'etat.dart';
import 'ajuster.dart';
import 'fichiers.dart';
import 'parcours_docs.dart';
import 'familles.dart';

/// Fenêtre « Choisissez la finition » (maquette Z, écran 4, validée le 21/12/2026), même fenêtre que sur le site :
/// au clic sur « Ajouter au panier », la première page du fichier est montrée telle qu'elle sera imprimée
/// pour chaque finition (avec bord blanc, sans bord, flyer, livret). La finition du produit en cours est choisie d'office ;
/// une autre finition mène au bon produit (le fichier y est à redéposer).
/// Rend true si le client confirme l'ajout au panier.
class _Fin {
  final String titre, court, note, produit, mode;
  const _Fin(this.titre, this.court, this.note, this.produit, this.mode);
}

const _fins = <String, _Fin>{
  'bord': _Fin('Avec bord blanc', 'Avec bord', 'Imprimé à l’atelier : un bord blanc d’environ 3 mm à gauche et 8 mm en haut, à droite et en bas.', 'Impression de documents', 'marges'),
  'sansbord': _Fin('Sans bord (fond perdu)', 'Sans bord', 'L’image va jusqu’au bord : 3 mm de fond perdu, les pointillés montrent la coupe. Gardez textes et logos à l’intérieur.', 'Flyers', 'perdu'),
  'flyer': _Fin('Flyer', 'Flyer', 'Imprimé sans bord puis coupé au format : ce qui dépasse des pointillés est rogné.', 'Flyers', 'perdu'),
  'livret': _Fin('Livret (pliage)', 'Livret', 'Plié au centre : bords blancs de 2 à 3 mm en haut, à droite et en bas, pas côté pli.', 'Livrets', 'livret'),
};
const _mm = <String, List<double>>{'marges': [3, 8, 8, 8], 'livret': [0, 3, 3, 3], 'perdu': [3, 3, 3, 3]}; // gauche, haut, droite, bas

/// Finition du produit en cours (null : pas de fenêtre pour ce produit : photos, bâches, produits de la Gestion)
String? finitionDe(Prod p) {
  if (p is ProdImpression) return p.grand ? 'sansbord' : 'bord';
  if (p is ProdGestion) return '${p.g['produit'] ?? ''}'.toLowerCase().contains('flyer') ? 'flyer' : null;
  if (p is ProdLivret) return 'livret';
  if (p is ProdDepliant) return 'sansbord';
  return null;
}

// Les flyers viennent des produits de la Gestion (famille Supports com’) : le choix « Flyer » ouvre cette famille
Widget _ecranDe(String k) => k == 'bord' ? const ParcoursDocs() : k == 'flyer' ? const PageFamille('supports') : MesFichiers(k == 'livret' ? ProdLivret(false) : ProdImpression('affiches'));

Future<bool> choisirFinition(BuildContext context, {required Prod p, required Fic f, required int total}) async {
  final actuelle = finitionDe(p);
  if (actuelle == null) return true;
  final r = await showModalBottomSheet<Object>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
    builder: (_) => _Fenetre(actuelle: actuelle, f: f, resume: p.resume(f.c, f.pages), total: total),
  );
  if (r is String && context.mounted) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => _ecranDe(r as String)));
    return false;
  }
  return r == true;
}

class _Page {
  final ui.Image image;
  final double wMm, hMm;
  _Page(this.image, this.wMm, this.hMm);
}

Future<_Page?> _premierePage(String chemin) async {
  try {
    Uint8List png;
    double dpi;
    if (chemin.toLowerCase().endsWith('.pdf')) {
      final pg = await Printing.raster(await File(chemin).readAsBytes(), pages: const [0], dpi: 60).first;
      png = await pg.toPng();
      dpi = 60;
    } else if (estImageFichier(chemin)) {
      png = await File(chemin).readAsBytes();
      dpi = 150;
    } else {
      return null;
    }
    final codec = await ui.instantiateImageCodec(png, targetWidth: 360);
    final fr = await codec.getNextFrame();
    final d = await ui.ImageDescriptor.encoded(await ui.ImmutableBuffer.fromUint8List(png));
    return _Page(fr.image, d.width * 25.4 / dpi, d.height * 25.4 / dpi);
  } catch (_) {
    return null;
  }
}

class _Fenetre extends StatefulWidget {
  final String actuelle, resume;
  final Fic f;
  final int total;
  const _Fenetre({required this.actuelle, required this.f, required this.resume, required this.total});
  @override
  State<_Fenetre> createState() => _FenetreState();
}

class _FenetreState extends State<_Fenetre> {
  late String choix = widget.actuelle;
  _Page? page;
  bool lu = false;

  @override
  void initState() {
    super.initState();
    _premierePage(widget.f.chemin).then((x) {
      if (mounted) setState(() {
        page = x;
        lu = true;
      });
    });
  }

  Widget _carte(String k) {
    final on = k == choix, F = _fins[k]!;
    return GestureDetector(
      onTap: () => setState(() => choix = k),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: on ? kN : kT, width: on ? 2.5 : 1.5),
          boxShadow: on ? const [BoxShadow(color: kV, spreadRadius: 3)] : null,
        ),
        padding: const EdgeInsets.all(10),
        child: Column(children: [
          Container(
            height: 110,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: const Color(0xFFF1F3EE), borderRadius: BorderRadius.circular(10)),
            child: page == null
                ? (lu ? Icon(Icons.description_outlined, color: kG.withValues(alpha: .6)) : const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: kN)))
                : SizedBox(height: 96, child: AspectRatio(aspectRatio: page!.wMm / page!.hMm, child: CustomPaint(painter: _Rendu(page!, F.mode)))),
          ),
          const SizedBox(height: 8),
          Text(F.court, style: texte(14, w: FontWeight.w700), textAlign: TextAlign.center),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final F = _fins[choix]!, autre = choix != widget.actuelle;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
        child: SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Row(children: [
              Transform(transform: Matrix4.skewX(-.3), child: Container(width: 5, height: 20, color: kV)),
              const SizedBox(width: 10),
              Expanded(child: Text('Choisissez la finition', style: titre(20))),
            ]),
            const SizedBox(height: 4),
            Text('Votre fichier : ${widget.f.nom}. L’aperçu montre le résultat réel.', style: texte(12.5, c: kG)),
            const SizedBox(height: 14),
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 1.05,
              children: [for (final k in _fins.keys) _carte(k)],
            ),
            const SizedBox(height: 12),
            Text.rich(TextSpan(children: [TextSpan(text: '${F.titre} : ', style: texte(12.5, w: FontWeight.w700)), TextSpan(text: F.note, style: texte(12.5, c: kG))])),
            const SizedBox(height: 6),
            Text(widget.resume, style: texte(12.5, c: kG)),
            if (autre) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(color: const Color(0xFFFFE94A), borderRadius: BorderRadius.circular(12)),
                child: Text('Cette finition se commande dans « ${F.produit} » : votre fichier sera à redéposer.', style: texte(12.5, w: FontWeight.w600)),
              ),
            ],
            const SizedBox(height: 14),
            GestureDetector(
              onTap: () => Navigator.pop(context, autre ? choix : true),
              child: Container(
                height: 52,
                width: double.infinity,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: kV, borderRadius: BorderRadius.circular(14)),
                child: Text(autre ? 'Aller à « ${F.produit} » →' : 'Ajouter au panier · ${euros(widget.total)} TTC', style: titre(16)),
              ),
            ),
            const SizedBox(height: 8),
            Center(
              child: TextButton(onPressed: () => Navigator.pop(context, false), child: Text('← Modifier le fichier', style: texte(14, w: FontWeight.w700))),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Dessin de la page selon la finition : bords blancs (marges, livret) ou image à fond perdu avec la ligne de coupe en pointillés
class _Rendu extends CustomPainter {
  final _Page p;
  final String mode;
  _Rendu(this.p, this.mode);
  @override
  void paint(Canvas c, Size s) {
    final px = s.width / p.wMm, m = _mm[mode]!;
    final src = Rect.fromLTWH(0, 0, p.image.width.toDouble(), p.image.height.toDouble());
    c.drawRect(Offset.zero & s, Paint()..color = Colors.white);
    c.drawRect(Offset.zero & s, Paint()..color = const Color(0x2E000000)..style = PaintingStyle.stroke);
    final zone = Rect.fromLTRB(m[0] * px, m[1] * px, s.width - m[2] * px, s.height - m[3] * px);
    if (mode == 'perdu') {
      c.drawImageRect(p.image, src, Offset.zero & s, Paint()..filterQuality = FilterQuality.medium);
      _pointilles(c, zone, kN);
    } else {
      c.drawImageRect(p.image, src, zone, Paint()..filterQuality = FilterQuality.medium);
      _pointilles(c, zone, const Color(0xFFC9CFC5));
    }
  }

  void _pointilles(Canvas c, Rect r, Color coul) {
    final pt = Paint()
      ..color = coul
      ..strokeWidth = 1;
    void ligne(Offset a, Offset b) {
      final l = (b - a).distance, d = (b - a) / l;
      for (double x = 0; x < l; x += 6) {
        c.drawLine(a + d * x, a + d * (x + 3 > l ? l : x + 3), pt);
      }
    }

    ligne(r.topLeft, r.topRight);
    ligne(r.topRight, r.bottomRight);
    ligne(r.bottomRight, r.bottomLeft);
    ligne(r.bottomLeft, r.topLeft);
  }

  @override
  bool shouldRepaint(_Rendu o) => o.p != p || o.mode != mode;
}
