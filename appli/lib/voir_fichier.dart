import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';
import 'package:printing/printing.dart';
import 'theme.dart';
import 'commun.dart';
import 'ajuster.dart';

/// « Voir mon fichier » (maquette validée le 14/12/2026) : les PDF et les images s'affichent dans l'appli,
/// les autres documents (Word…) s'ouvrent avec l'application du téléphone.
Future<void> voirFichier(BuildContext context, String chemin, String nom, int pages) async {
  if (chemin.toLowerCase().endsWith('.pdf') || estImageFichier(chemin)) {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => VoirFichier(chemin: chemin, nom: nom, pages: pages)));
    return;
  }
  final r = await OpenFilex.open(chemin);
  if (r.type != ResultType.done && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Aucune application de ce téléphone ne peut ouvrir ce fichier.')));
  }
}

class VoirFichier extends StatefulWidget {
  final String chemin, nom;
  final int pages;
  const VoirFichier({super.key, required this.chemin, required this.nom, required this.pages});
  @override
  State<VoirFichier> createState() => _VoirFichierState();
}

class _VoirFichierState extends State<VoirFichier> {
  final List<Uint8List> _images = [];
  StreamSubscription<Uint8List>? _lecture;
  bool _fini = false, _erreur = false;

  bool get _pdf => widget.chemin.toLowerCase().endsWith('.pdf');

  @override
  void initState() {
    super.initState();
    if (_pdf) _lire();
  }

  Future<void> _lire() async {
    void rate() {
      if (mounted) setState(() => _erreur = true);
    }

    try {
      final octets = await File(widget.chemin).readAsBytes();
      if (!mounted) return;
      _lecture = Printing.raster(octets, dpi: 110).asyncMap((p) => p.toPng()).listen(
            (png) {
              if (mounted) setState(() => _images.add(png));
            },
            onError: (_) => rate(),
            onDone: () {
              if (mounted) setState(() => _fini = true);
            },
          );
    } catch (_) {
      rate();
    }
  }

  @override
  void dispose() {
    _lecture?.cancel();
    super.dispose();
  }

  Widget _feuille(Widget image) => Container(
        width: 300,
        decoration: const BoxDecoration(color: Colors.white, boxShadow: [BoxShadow(color: Color(0x24000000), blurRadius: 18, offset: Offset(0, 4))]),
        child: image,
      );

  Widget _contenu() {
    if (_erreur) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text('Ce fichier ne peut pas s’afficher ici. Vérifiez qu’il n’est pas protégé par un mot de passe.', textAlign: TextAlign.center, style: texte(14, c: kG)),
        ),
      );
    }
    if (!_pdf) {
      return ListView(padding: const EdgeInsets.all(16), children: [
        Center(child: _feuille(Image.file(File(widget.chemin), errorBuilder: (_, __, ___) => const SizedBox(height: 200)))),
      ]);
    }
    if (_images.isEmpty) return const Center(child: CircularProgressIndicator(color: kN));
    final n = _fini ? _images.length : (widget.pages > _images.length ? widget.pages : _images.length);
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _images.length,
      itemBuilder: (_, i) => Column(children: [
        _feuille(Image.memory(_images[i])),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Text('Page ${i + 1} sur $n${i == 0 && n > 1 ? ' · faites défiler' : ''}', style: texte(12.5, c: kG, w: FontWeight.w700)),
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: const Color(0xFFF4F6F2),
        body: Column(children: [
          EnteteM('Mon fichier', widget.nom),
          Expanded(child: _contenu()),
          SafeArea(
            top: false,
            child: Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 16), child: BoutonVert('Fermer', () => Navigator.pop(context))),
          ),
        ]),
      );
}
