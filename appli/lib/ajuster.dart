import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'theme.dart';
import 'commun.dart';

/// Taille finie d'un produit (en mm), fond perdu, et type de fichier rendu :
/// photo → PNG, tout le reste → PDF
class Zone {
  final double w, h, fond;
  final bool photo;
  final String titre;
  const Zone(this.w, this.h, this.fond, this.photo, this.titre);
}

class Ajuste {
  final String chemin, nom;
  const Ajuste(this.chemin, this.nom);
}

bool estImageFichier(String ch) {
  final c = ch.toLowerCase();
  return c.endsWith('.jpg') || c.endsWith('.jpeg') || c.endsWith('.png');
}

/// Écran « Ajuster mon fichier » : recadrer, pivoter, zoomer ; le cadre montre le fond perdu (rouge) et la découpe (blanc)
class AjusterFichier extends StatefulWidget {
  final String chemin, nom;
  final Zone zone;
  const AjusterFichier({super.key, required this.chemin, required this.nom, required this.zone});
  @override
  State<AjusterFichier> createState() => _AjusterState();
}

class _AjusterState extends State<AjusterFichier> {
  ui.Image? img;
  int quarts = 0;
  double zoom = 1;
  Offset dec = Offset.zero;
  double _zoomDebut = 1;
  Offset _decDebut = Offset.zero, _focalDebut = Offset.zero;
  bool occupe = false;
  String? erreur;
  Size? _cadre;
  double _zoomPoignee = 1;
  Offset _cumPoignee = Offset.zero;

  Zone get z => widget.zone;
  double get largeurMm => z.w + 2 * z.fond;
  double get hauteurMm => z.h + 2 * z.fond;

  @override
  void initState() {
    super.initState();
    File(widget.chemin).readAsBytes().then((b) async {
      final c = await ui.instantiateImageCodec(b);
      final f = await c.getNextFrame();
      if (mounted) setState(() => img = f.image);
    }).catchError((_) {
      if (mounted) setState(() => erreur = 'Impossible de lire cette image.');
    });
  }

  double get _rw => (quarts.isOdd ? img!.height : img!.width).toDouble();
  double get _rh => (quarts.isOdd ? img!.width : img!.height).toDouble();

  double _base(Size cadre) => math.max(cadre.width / _rw, cadre.height / _rh);

  Offset _borne(Offset o, Size cadre) {
    final dw = _rw * _base(cadre) * zoom, dh = _rh * _base(cadre) * zoom;
    final mx = math.max(0.0, (dw - cadre.width) / 2), my = math.max(0.0, (dh - cadre.height) / 2);
    return Offset(o.dx.clamp(-mx, mx), o.dy.clamp(-my, my));
  }

  /// Même dessin pour l'aperçu et pour le fichier final
  void _dessiner(Canvas c, Size cadre) {
    final s = _base(cadre) * zoom;
    c.save();
    c.clipRect(Offset.zero & cadre);
    c.translate(cadre.width / 2 + dec.dx, cadre.height / 2 + dec.dy);
    c.rotate(quarts * math.pi / 2);
    c.scale(s);
    c.drawImage(img!, Offset(-img!.width / 2, -img!.height / 2), Paint()..filterQuality = FilterQuality.high);
    c.restore();
  }

  /// Points par pouce réellement obtenus sur le papier
  double _dpi(Size cadre) {
    final pixelsUtilises = _rw * cadre.width / (_rw * _base(cadre) * zoom);
    return pixelsUtilises / (largeurMm / 25.4);
  }

  Future<void> _valider(Size cadre) async {
    setState(() {
      occupe = true;
      erreur = null;
    });
    try {
      final dpi = largeurMm > 400 ? 150.0 : 300.0;
      var pw_ = largeurMm / 25.4 * dpi, ph_ = hauteurMm / 25.4 * dpi;
      final cote = math.max(pw_, ph_);
      if (cote > 6000) {
        pw_ = pw_ * 6000 / cote;
        ph_ = ph_ * 6000 / cote;
      }
      final sortie = Size(pw_.roundToDouble(), ph_.roundToDouble());
      final rec = ui.PictureRecorder();
      final c = Canvas(rec);
      final k = sortie.width / cadre.width;
      c.scale(k);
      _dessiner(c, cadre);
      final image = await rec.endRecording().toImage(sortie.width.toInt(), sortie.height.toInt());
      final png = (await image.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
      final dossier = await getTemporaryDirectory();
      final base = widget.nom.replaceAll(RegExp(r'\.[A-Za-z0-9]+$'), '');
      final horodatage = DateTime.now().millisecondsSinceEpoch;
      if (z.photo) {
        final nom = '$base-ajuste.png';
        final f = File('${dossier.path}/$horodatage-$nom');
        await f.writeAsBytes(png);
        if (mounted) Navigator.of(context).pop(Ajuste(f.path, nom));
      } else {
        final doc = pw.Document();
        final fmt = PdfPageFormat(largeurMm * PdfPageFormat.mm, hauteurMm * PdfPageFormat.mm);
        doc.addPage(pw.Page(pageFormat: fmt, margin: pw.EdgeInsets.zero, build: (_) => pw.Image(pw.MemoryImage(png), fit: pw.BoxFit.fill)));
        final nom = '$base-ajuste.pdf';
        final f = File('${dossier.path}/$horodatage-$nom');
        await f.writeAsBytes(await doc.save());
        if (mounted) Navigator.of(context).pop(Ajuste(f.path, nom));
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          occupe = false;
          erreur = 'Le fichier n’a pas pu être préparé. Essayez avec une image plus légère.';
        });
      }
    }
  }

  /// Point de recadrage sur un coin ou le milieu d'un côté : le tirer vers l'intérieur zoome, vers l'extérieur dézoome (le format du produit reste le même)
  Widget _poignee(double cx, double cy, int sx, int sy, Size cadre) => Positioned(
        left: cx - 18,
        top: cy - 18,
        width: 36,
        height: 36,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onPanStart: (_) {
            _zoomPoignee = zoom;
            _cumPoignee = Offset.zero;
          },
          onPanUpdate: (d) {
            _cumPoignee += d.delta;
            final ox = sx * _cumPoignee.dx / cadre.width, oy = sy * _cumPoignee.dy / cadre.height;
            final o = sx != 0 && sy != 0 ? (ox + oy) / 2 : (sx != 0 ? ox : oy);
            setState(() {
              zoom = (_zoomPoignee * (1 - o)).clamp(1.0, 8.0);
              dec = _borne(dec, cadre);
            });
          },
          child: Center(child: Container(width: 14, height: 14, decoration: BoxDecoration(shape: BoxShape.circle, color: sx != 0 && sy != 0 ? Colors.white : kV, border: Border.all(color: kN, width: 2)))),
        ),
      );

  Widget _outil(IconData i, String t, VoidCallback f) => GestureDetector(
        onTap: f,
        behavior: HitTestBehavior.opaque,
        child: SizedBox(width: 76, child: Column(mainAxisSize: MainAxisSize.min, children: [Icon(i, size: 24, color: kN), const SizedBox(height: 2), Text(t, style: texte(11.5, c: kG))])),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: kN,
        foregroundColor: Colors.white,
        title: Text('Ajuster · ${z.titre}', style: titre(16, c: Colors.white)),
      ),
      body: img == null
          ? Center(child: erreur != null ? Padding(padding: const EdgeInsets.all(24), child: Text(erreur!, style: texte(14, c: kG))) : const CircularProgressIndicator(color: kN))
          : SafeArea(
              child: Column(children: [
                Expanded(
                  child: LayoutBuilder(builder: (ctx, cs) {
                    final ratio = largeurMm / hauteurMm;
                    var w = cs.maxWidth - 48, h = w / ratio;
                    if (h > cs.maxHeight - 40) {
                      h = cs.maxHeight - 40;
                      w = h * ratio;
                    }
                    final cadre = Size(w, h);
                    _cadre = cadre;
                    final dpi = _dpi(cadre);
                    final (txt, coul, fond) = dpi >= 200 ? ('Résolution ${dpi.round()} dpi : parfait', const Color(0xFF2D5A0C), const Color(0xFFE6F7D9)) : dpi >= 100 ? ('Résolution ${dpi.round()} dpi : correct', const Color(0xFF92400E), const Color(0xFFFEF3C7)) : ('Résolution ${dpi.round()} dpi : image trop petite pour ce format', const Color(0xFFB91C1C), const Color(0xFFFEE2E2));
                    final fm = z.fond / largeurMm * w, fh = z.fond / hauteurMm * h;
                    return Container(
                      color: const Color(0xFFEEF1EA),
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        GestureDetector(
                          onScaleStart: (d) {
                            _zoomDebut = zoom;
                            _decDebut = dec;
                            _focalDebut = d.focalPoint;
                          },
                          onScaleUpdate: (d) => setState(() {
                            zoom = (_zoomDebut * d.scale).clamp(1.0, 8.0);
                            dec = _borne(_decDebut + (d.focalPoint - _focalDebut), cadre);
                          }),
                          child: SizedBox(
                            width: w,
                            height: h,
                            child: Stack(children: [
                              Positioned.fill(child: CustomPaint(painter: _Peintre((c, s) => _dessiner(c, s), '$quarts-$zoom-${dec.dx}-${dec.dy}'))),
                              if (z.fond > 0) Positioned.fill(child: IgnorePointer(child: Container(decoration: BoxDecoration(border: Border.all(color: const Color(0xFFE24B4A), width: 2))))),
                              Positioned(left: fm, top: fh, right: fm, bottom: fh, child: IgnorePointer(child: Container(decoration: BoxDecoration(border: Border.all(color: Colors.white, width: 2))))),
                              for (final p in [(-1, -1), (0, -1), (1, -1), (-1, 0), (1, 0), (-1, 1), (0, 1), (1, 1)])
                                _poignee(p.$1 < 0 ? 10 : (p.$1 > 0 ? w - 10 : w / 2), p.$2 < 0 ? 10 : (p.$2 > 0 ? h - 10 : h / 2), p.$1, p.$2, cadre),
                            ]),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6), decoration: BoxDecoration(color: fond, borderRadius: BorderRadius.circular(12)), child: Text(txt, style: texte(12.5, c: coul, w: FontWeight.w700))),
                        const SizedBox(height: 6),
                        Text(z.fond > 0 ? 'Rouge : fond perdu ${z.fond.toStringAsFixed(0)} mm (sera coupé) · Blanc : bord du produit' : 'Blanc : bord du produit', style: texte(11.5, c: kG)),
                      ]),
                    );
                  }),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                  child: Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
                    _outil(Icons.rotate_90_degrees_cw_outlined, 'Pivoter', () => setState(() {
                          quarts = (quarts + 1) % 4;
                          zoom = 1;
                          dec = Offset.zero;
                        })),
                    _outil(Icons.zoom_out_map, 'Remplir', () => setState(() {
                          zoom = 1;
                          dec = Offset.zero;
                        })),
                    _outil(Icons.zoom_in, 'Zoom +', () => setState(() => zoom = (zoom * 1.25).clamp(1.0, 8.0))),
                  ]),
                ),
                if (erreur != null) Padding(padding: const EdgeInsets.fromLTRB(16, 6, 16, 0), child: Text(erreur!, style: texte(13, c: const Color(0xFFB91C1C)))),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                  child: occupe
                      ? const Center(child: CircularProgressIndicator(color: kN))
                      : SizedBox(width: double.infinity, child: BoutonVert('Valider mon fichier', () { if (_cadre != null) _valider(_cadre!); })),
                ),
              ]),
            ),
    );
  }
}

class _Peintre extends CustomPainter {
  final void Function(Canvas, Size) f;
  final String cle;
  _Peintre(this.f, this.cle);
  @override
  void paint(Canvas canvas, Size size) => f(canvas, size);
  @override
  bool shouldRepaint(covariant _Peintre o) => o.cle != cle;
}
