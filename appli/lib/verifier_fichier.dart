import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:printing/printing.dart';
import 'theme.dart';

/// Vérification du fichier avant la configuration (maquette validée le 17/12/2026) :
/// le client regarde chaque page et peut en retirer de l'impression. Renvoie la liste des pages retirées (0, 1, 2…).
class VerifierFichier extends StatefulWidget {
  final String chemin, nom;
  final int pages;
  const VerifierFichier({super.key, required this.chemin, required this.nom, required this.pages});

  /// Texte de pages à imprimer pour le serveur, par exemple « 1-3, 5 » ('' = tout le fichier)
  static String plage(int total, Set<int> retirees) {
    if (retirees.isEmpty) return '';
    final garde = [for (var i = 0; i < total; i++) if (!retirees.contains(i)) i + 1];
    final r = <String>[];
    int? a, b;
    for (final x in garde) {
      if (a == null) {
        a = b = x;
      } else if (x == b! + 1) {
        b = x;
      } else {
        r.add(a == b ? '$a' : '$a-$b');
        a = b = x;
      }
    }
    if (a != null) r.add(a == b ? '$a' : '$a-$b');
    return r.join(', ');
  }

  @override
  State<VerifierFichier> createState() => _VerifierFichierState();
}

class _VerifierFichierState extends State<VerifierFichier> {
  int _p = 0;
  final _retirees = <int>{};
  final _cache = <int, Uint8List>{};
  final _enCours = <int>{};
  late final Future<Uint8List> _octets = File(widget.chemin).readAsBytes();

  @override
  void initState() {
    super.initState();
    _charger(0);
  }

  Future<void> _charger(int i) async {
    if (i < 0 || i >= widget.pages || _cache.containsKey(i) || !_enCours.add(i)) return;
    try {
      final octets = await _octets;
      await for (final r in Printing.raster(octets, pages: [i], dpi: 90)) {
        final png = await r.toPng();
        if (mounted) setState(() => _cache[i] = png);
      }
    } catch (_) {
      // la page reste sur son indicateur de chargement
    } finally {
      _enCours.remove(i);
    }
  }

  void _aller(int i) {
    if (i < 0 || i >= widget.pages) return;
    setState(() => _p = i);
    _charger(i);
    _charger(i + 1);
  }

  void _basculer() {
    setState(() {
      if (_retirees.contains(_p)) {
        _retirees.remove(_p);
      } else if (widget.pages - _retirees.length > 1) {
        _retirees.add(_p);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Gardez au moins une page à imprimer.')));
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.pages, imp = n - _retirees.length, ret = _retirees.contains(_p);
    final der = _retirees.isEmpty ? null : (_retirees.toList()..sort()).last;
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              IconButton(onPressed: () => Navigator.of(context).pop(), icon: const Icon(Icons.arrow_back), tooltip: 'Retour'),
              const Spacer(),
              Text('Nouvelle commande', style: texte(14, w: FontWeight.w600)),
              const Spacer(),
              const SizedBox(width: 48),
            ]),
            const SizedBox(height: 4),
            Row(children: [
              Transform(transform: Matrix4.skewX(-0.35), child: Container(width: 6, height: 24, color: kV)),
              const SizedBox(width: 10),
              Text('Vérifie ton fichier', style: texte(26, w: FontWeight.w700)),
            ]),
            Padding(padding: const EdgeInsets.only(left: 16, top: 2), child: Text('${widget.nom} · $n pages', style: texte(13, c: kG), maxLines: 1, overflow: TextOverflow.ellipsis)),
            const SizedBox(height: 12),
            Expanded(
              child: Container(
                decoration: BoxDecoration(color: const Color(0xFFF2F2F2), borderRadius: BorderRadius.circular(16)),
                child: Stack(alignment: Alignment.center, children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 52, vertical: 14),
                    child: _cache[_p] == null
                        ? const CircularProgressIndicator(color: kN, strokeWidth: 2)
                        : Stack(alignment: Alignment.center, children: [
                            Opacity(opacity: ret ? .3 : 1, child: DecoratedBox(decoration: const BoxDecoration(color: Colors.white, boxShadow: [BoxShadow(color: Color(0x2E000000), blurRadius: 14, offset: Offset(0, 4))]), child: Image.memory(_cache[_p]!, fit: BoxFit.contain))),
                            if (ret) Container(color: kN, padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 14), child: Text('Page retirée', style: texte(13, c: Colors.white, w: FontWeight.w700))),
                          ]),
                  ),
                  Positioned(top: 10, left: 10, child: Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4), decoration: BoxDecoration(color: kN, borderRadius: BorderRadius.circular(12)), child: Text('Page ${_p + 1} / $n', style: texte(12, c: Colors.white, w: FontWeight.w600)))),
                  Positioned(left: 4, child: IconButton(onPressed: _p > 0 ? () => _aller(_p - 1) : null, icon: const Icon(Icons.chevron_left), tooltip: 'Page précédente', style: IconButton.styleFrom(backgroundColor: Colors.white, minimumSize: const Size(44, 44)))),
                  Positioned(right: 4, child: IconButton(onPressed: _p < n - 1 ? () => _aller(_p + 1) : null, icon: const Icon(Icons.chevron_right), tooltip: 'Page suivante', style: IconButton.styleFrom(backgroundColor: Colors.white, minimumSize: const Size(44, 44)))),
                ]),
              ),
            ),
            const SizedBox(height: 10),
            Center(
              child: OutlinedButton.icon(
                onPressed: _basculer,
                icon: Icon(ret ? Icons.add_circle_outline : Icons.remove_circle_outline, size: 18, color: kN),
                label: Text(ret ? 'Remettre cette page' : 'Retirer cette page de l’impression', style: texte(13, w: FontWeight.w500)),
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44), side: const BorderSide(color: Color(0xFFD0D0D0)), shape: const StadiumBorder()),
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 86,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: n,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (_, i) {
                  final r = _retirees.contains(i), sel = i == _p;
                  return GestureDetector(
                    onTap: () => _aller(i),
                    child: Column(children: [
                      Container(
                        width: 48,
                        height: 66,
                        decoration: BoxDecoration(
                          color: r ? const Color(0xFFECECEC) : Colors.white,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: sel ? kN : const Color(0xFFD0D0D0), width: sel ? 2 : 1),
                          boxShadow: sel ? const [BoxShadow(color: kV, spreadRadius: 3)] : null,
                        ),
                        child: r ? const Icon(Icons.close, color: Color(0xFF9A9A9A)) : null,
                      ),
                      const SizedBox(height: 4),
                      Text('${i + 1}', style: texte(11, c: sel ? kN : kG, w: sel ? FontWeight.w700 : FontWeight.w400)),
                    ]),
                  );
                },
              ),
            ),
            Container(
              padding: const EdgeInsets.only(left: 14),
              decoration: BoxDecoration(color: const Color(0xFFF7F7F7), borderRadius: BorderRadius.circular(12)),
              child: Row(children: [
                Expanded(child: Text.rich(TextSpan(children: [TextSpan(text: '$imp page${imp > 1 ? 's' : ''} imprimée${imp > 1 ? 's' : ''}', style: texte(13, w: FontWeight.w700)), TextSpan(text: _retirees.isEmpty ? '' : ' · ${_retirees.length} retirée${_retirees.length > 1 ? 's' : ''}', style: texte(13))]))),
                if (der != null) TextButton(onPressed: () => setState(() { _retirees.remove(der); _aller(der); }), style: TextButton.styleFrom(minimumSize: const Size(0, 44)), child: Text('Remettre la page ${der + 1}', style: texte(13, w: FontWeight.w600))),
              ]),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              height: 56,
              child: ElevatedButton(
                onPressed: () => Navigator.of(context).pop<Set<int>>(Set<int>.of(_retirees)),
                style: ElevatedButton.styleFrom(backgroundColor: kN, foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [Text('Continuer vers les réglages', style: texte(16, c: Colors.white, w: FontWeight.w600)), const SizedBox(width: 10), const Icon(Icons.arrow_forward, color: kV, size: 20)]),
              ),
            ),
            const SizedBox(height: 6),
            Center(child: Text('Tu pourras encore modifier les pages avant le BAT.', style: texte(12, c: kG))),
          ]),
        ),
      ),
    );
  }
}
