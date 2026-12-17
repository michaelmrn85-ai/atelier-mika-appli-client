import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:printing/printing.dart';
import 'api.dart';
import 'theme.dart';
import 'commun.dart';

/// Aperçu réel d'un BAT (photo ou première page du PDF), le même fichier que dans la Gestion.
/// Les fichiers déjà lus sont gardés le temps de la session : la liste et le détail de commande ne les retéléchargent pas.
class ApercuBat extends StatefulWidget {
  final String idCommande, nomFichier;
  final bool signe; // BAT accepté : copie signée (PDF)
  final VoidCallback? onVoir;
  const ApercuBat({super.key, required this.idCommande, required this.nomFichier, this.signe = false, this.onVoir});
  @override
  State<ApercuBat> createState() => _ApercuBatState();
}

class _Lu {
  final Uint8List image;
  final String type;
  final int pages;
  _Lu(this.image, this.type, this.pages);
}

class _ApercuBatState extends State<ApercuBat> {
  static final _cache = <String, _Lu>{};
  _Lu? lu;
  bool echec = false;

  String get _cle => '${widget.idCommande}|${widget.signe}|${widget.nomFichier}';

  @override
  void initState() {
    super.initState();
    _charger();
  }

  Future<void> _charger() async {
    if (_cache[_cle] != null) {
      lu = _cache[_cle];
      return;
    }
    final r = await Api.get('/api/bat-v2/${Uri.encodeComponent(widget.idCommande)}/fichier${widget.signe ? '?signe=1' : ''}', silencieux: true);
    if (!r.ok) return _fin(null);
    final octets = Uint8List.fromList(r.octets);
    final pdf = widget.signe || widget.nomFichier.toLowerCase().endsWith('.pdf');
    try {
      if (!pdf) return _fin(_Lu(octets, widget.nomFichier.split('.').last.toUpperCase().replaceAll('JPEG', 'JPG'), 1));
      Uint8List? png;
      var n = 0;
      await for (final p in Printing.raster(octets, dpi: 80)) {
        n++;
        png ??= await p.toPng();
        if (n >= 1) break;
      }
      if (png == null) return _fin(null);
      _fin(_Lu(png, 'PDF', n));
    } catch (_) {
      _fin(null);
    }
  }

  void _fin(_Lu? x) {
    if (x != null) _cache[_cle] = x;
    if (!mounted) return;
    setState(() {
      lu = x;
      echec = x == null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final x = lu;
    return GestureDetector(
      onTap: widget.onVoir,
      child: Container(
        height: 190,
        color: const Color(0xFFF2F4F0),
        child: Stack(children: [
          Center(
            child: x != null
                ? Padding(padding: const EdgeInsets.all(12), child: Image.memory(x.image, fit: BoxFit.contain))
                : echec
                    ? Column(mainAxisSize: MainAxisSize.min, children: [const Icon(Icons.insert_drive_file_outlined, size: 34, color: kG), const SizedBox(height: 6), Text('Aperçu indisponible : touchez « Voir en grand »', style: texte(12.5, c: kG))])
                    : const CircularProgressIndicator(color: kN),
          ),
          if (x != null)
            Positioned(
              left: 10,
              top: 10,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(99), border: Border.all(color: kN, width: 1.5)),
                child: Text(widget.signe ? 'PDF signé' : x.type, style: texte(11.5, w: FontWeight.w700)),
              ),
            ),
          if (widget.onVoir != null)
            Positioned(
              right: 10,
              bottom: 10,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10), border: Border.all(color: kT)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [const Icon(Icons.open_in_full, size: 14), const SizedBox(width: 6), Text('Voir en grand', style: texte(12.5, w: FontWeight.w700))]),
              ),
            ),
        ]),
      ),
    );
  }
}

/// Bloc « Ce qui sera imprimé » : les mêmes détails que dans la Gestion
class DetailsBat extends StatelessWidget {
  final List details;
  const DetailsBat(this.details, {super.key});
  @override
  Widget build(BuildContext context) {
    final l = [for (final d in details) if (d is Map && '${d['valeur']}'.isNotEmpty) d];
    if (l.isEmpty) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: kT, width: 1.5)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(padding: const EdgeInsets.only(top: 8, bottom: 4), child: Text('Ce qui sera imprimé', style: titre(13.5))),
        for (final d in l)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 7),
            decoration: const BoxDecoration(border: Border(top: BorderSide(color: Color(0xFFEEF0EC)))),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${d['libelle']}', style: texte(13, c: kG)),
              const SizedBox(width: 12),
              Expanded(child: Text('${d['valeur']}', textAlign: TextAlign.right, style: texte(13, w: FontWeight.w600))),
            ]),
          ),
      ]),
    );
  }
}
