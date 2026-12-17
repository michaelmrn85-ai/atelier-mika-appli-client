import 'dart:io';
import 'package:flutter/material.dart';
import 'package:printing/printing.dart';
import 'theme.dart';
import 'commun.dart';

/// Rendu montré au client après la configuration de son fichier (maquette validée le 17/12/2026).
/// mode : 'marges' (documents), 'pli' (livret, dépliant), 'perdu' (supports de com'), '' (aucun aperçu)
class ApercuRendu extends StatefulWidget {
  final String chemin, mode;
  final int pages;
  const ApercuRendu(this.chemin, this.mode, this.pages, {super.key});
  @override
  State<ApercuRendu> createState() => _ApercuRenduState();
}

class _Page {
  final ImageProvider image;
  final double largeurMm, ratio;
  _Page(this.image, this.largeurMm, this.ratio);
}

class _ApercuRenduState extends State<ApercuRendu> {
  late Future<List<_Page>> _pages = _lire();

  @override
  void didUpdateWidget(ApercuRendu avant) {
    super.didUpdateWidget(avant);
    if (avant.chemin != widget.chemin || avant.mode != widget.mode) _pages = _lire();
  }

  Future<List<_Page>> _lire() async {
    final octets = await File(widget.chemin).readAsBytes();
    if (!widget.chemin.toLowerCase().endsWith('.pdf')) {
      final i = await decodeImageFromList(octets);
      return [_Page(MemoryImage(octets), 210, i.width / i.height)];
    }
    // livret : pages 2 et 3 (double page intérieure) ; sinon la première page
    final voulues = widget.mode != 'pli' ? [0] : (widget.pages >= 3 ? [1, 2] : [for (var i = 0; i < widget.pages; i++) i]);
    const dpi = 60.0;
    return [
      await for (final r in Printing.raster(octets, pages: voulues, dpi: dpi))
        _Page(MemoryImage(await r.toPng()), r.width / dpi * 25.4, r.width / r.height)
    ];
  }

  // Marges en millimètres : gauche, haut, droite, bas
  Widget _marges(_Page p, double l, double g, double h, double d, double b) {
    final k = l / p.largeurMm;
    return Container(
      width: l,
      height: l / p.ratio,
      padding: EdgeInsets.fromLTRB(g * k, h * k, d * k, b * k),
      decoration: BoxDecoration(color: Colors.white, border: Border.all(color: kN)),
      child: Image(image: p.image, fit: BoxFit.contain),
    );
  }

  Widget _rendu(List<_Page> p) {
    if (widget.mode == 'marges') return _marges(p.first, 200, 3, 8, 8, 8);
    if (widget.mode == 'pli') {
      // aucune marge côté pli
      return Row(mainAxisSize: MainAxisSize.min, children: [
        if (p.length > 1) _marges(p[0], 145, 8, 8, 0, 8),
        _marges(p.last, 145, 0, 8, 8, 8),
      ]);
    }
    final page = p.first;
    const l = 200.0;
    return SizedBox(
      width: l,
      height: l / page.ratio,
      child: Stack(fit: StackFit.expand, children: [
        Image(image: page.image, fit: BoxFit.cover),
        CustomPaint(painter: _Coupe(3 * l / page.largeurMm)),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.mode.isEmpty) return const SizedBox.shrink();
    final note = switch (widget.mode) {
      'marges' => 'Marges blanches : environ 3 mm à gauche, 8 mm à droite, en haut et en bas.',
      'pli' => 'Marges en haut, en bas et sur le bord extérieur. Aucune côté pli.',
      _ => 'Fond perdu de 3 mm autour. Les pointillés montrent la coupe.',
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 11),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Titre('Aperçu'),
        const SizedBox(height: 10),
        Center(
          child: FutureBuilder<List<_Page>>(
            future: _pages,
            builder: (_, s) {
              if (s.hasError || (s.hasData && s.data!.isEmpty)) return Text('Aperçu indisponible pour ce fichier.', style: texte(13, c: kG));
              if (!s.hasData) return const CircularProgressIndicator(color: kN);
              return FittedBox(fit: BoxFit.scaleDown, child: _rendu(s.data!));
            },
          ),
        ),
        const SizedBox(height: 8),
        Text(note, style: texte(12.5, c: kG)),
      ]),
    );
  }
}

class _Coupe extends CustomPainter {
  final double r;
  _Coupe(this.r);
  @override
  void paint(Canvas canvas, Size s) {
    final trait = Paint()
      ..color = kN
      ..strokeWidth = 1.5;
    for (var x = r; x < s.width - r; x += 9) {
      final f = (x + 5).clamp(r, s.width - r).toDouble();
      canvas.drawLine(Offset(x, r), Offset(f, r), trait);
      canvas.drawLine(Offset(x, s.height - r), Offset(f, s.height - r), trait);
    }
    for (var y = r; y < s.height - r; y += 9) {
      final f = (y + 5).clamp(r, s.height - r).toDouble();
      canvas.drawLine(Offset(r, y), Offset(r, f), trait);
      canvas.drawLine(Offset(s.width - r, y), Offset(s.width - r, f), trait);
    }
  }

  @override
  bool shouldRepaint(_Coupe o) => o.r != r;
}
