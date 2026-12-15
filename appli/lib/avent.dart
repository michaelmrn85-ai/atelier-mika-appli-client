import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'theme.dart';
import 'api.dart';

/// Calendrier de l'avent : du 1er au 23 décembre 2026, une carte à gratter par jour (une fois par jour).
/// Les offres sont celles du site (tarifs.js) ; la remise est appliquée par le serveur au récapitulatif.
const _offresOrigine = {
  1: 'Tirages photo 10×15', 2: 'Impression de documents', 3: 'Plastification', 4: 'Reliure', 5: 'Tirages photo 13×18',
  6: 'Toute la boutique (Saint-Nicolas)', 7: 'Affiches et plans jusqu’au A1', 8: 'Tirages photo A4', 9: 'Idées cadeaux',
  10: 'Menus de fêtes', 11: 'Impression de documents', 12: 'Tous les tirages photo', 13: 'Reliure', 14: 'Plastification',
  15: 'Tirages photo 10×15', 16: 'Flyers pour vos événements', 17: 'Affiches et plans jusqu’au A1', 18: 'Tirages photo 13×18',
  19: 'Sets de table', 20: 'Toute la boutique', 21: 'Tirages photo A4', 22: 'Toute la boutique (dernier jour avant la fermeture)', 23: 'Tous les tirages photo',
};

const _fond = Color(0xFF8F1A24), _carte = Color(0xFFA31F2A), _or = Color(0xFFF2C94C), _orClair = Color(0xFFFFE08A), _vert = Color(0xFF1F6B2E);

/// Offres réglées dans la Gestion (Promos > Calendrier de l'avent) : texte et remise de chaque jour, lus sur le serveur
Map<int, String> _offres = Map.of(_offresOrigine);
Map<int, String> _pcts = {};
Map<int, String> _fams = {};
bool _actif = true, _chargeFait = false;
/// Prévient l'accueil quand les offres du jour sont lues (badges « Calendrier de l'avent » sur les familles dès le premier affichage)
final aventLu = ValueNotifier<int>(0);
Future<void> chargerAvent() async {
  final r = await Api.get('/api/avent', silencieux: true);
  if (!r.ok) return;
  _actif = r.m['actif'] != false;
  final j = r.m['jours'];
  if (j is Map) {
    final o = <int, String>{}, p = <int, String>{}, fm = <int, String>{};
    j.forEach((k, v) {
      final n = int.tryParse('$k');
      if (n != null && v is Map) {
        o[n] = '${v['txt'] ?? ''}';
        fm[n] = '${v['f'] ?? ''}';
        final pc = v['pct'];
        p[n] = pc is num ? (pc == pc.roundToDouble() ? '${pc.toInt()}' : '$pc'.replaceAll('.', ',')) : '20';
      }
    });
    _offres = o;
    _pcts = p;
    _fams = fm;
  }
  _chargeFait = true;
  aventLu.value++;
}

DateTime _paris() => DateTime.now().toUtc().add(const Duration(hours: 1));

/// À appeler à l'ouverture de l'appli : montre la carte du jour si elle n'a pas encore été vue aujourd'hui.
Future<void> montrerAvent(BuildContext context) async {
  final d = _paris();
  if (d.year != 2026 || d.month != 12 || d.day < 1 || d.day > 23) return;
  await chargerAvent();
  if (!_actif || !_offres.containsKey(d.day)) return;
  final cle = '2026-12-${d.day.toString().padLeft(2, '0')}';
  try {
    final p = await SharedPreferences.getInstance();
    if (p.getString('mkAvent') == cle) return;
    await p.setString('mkAvent', cle);
  } catch (_) {}
  if (!context.mounted) return;
  await showDialog(context: context, barrierDismissible: false, barrierColor: Colors.black87, builder: (_) => GratterAvent(jour: d.day));
}

/// L'offre du jour concerne-t-elle une de ces familles (photo_10x15, photo_13x18, photo_a4, doc, plastif, reliure, affiche, menu, flyer, set…) ?
bool aventVaut(List<String> cats) {
  if (!aventOuvert()) return false;
  final f = _fams[_paris().day];
  if (f == null || f.isEmpty) return false;
  return cats.any((c) => f == 'tout' || f == c || (f == 'photo_tous' && c.startsWith('photo_')));
}

(Color, Color) _couleursJour(int j) {
  const t = <int, (int, int)>{
    1: (0xFF8F1226, 0xFFF2C94C), 2: (0xFF0F5A3A, 0xFFE0A100), 3: (0xFF1B2A55, 0xFFC9A227), 4: (0xFFA3122A, 0xFFF2C94C), 5: (0xFF14532D, 0xFFF2C94C), 6: (0xFFC0392B, 0xFFF2C94C), 7: (0xFF264A8F, 0xFFF2C94C),
    8: (0xFF8F1226, 0xFFF2C94C), 9: (0xFF0F5A3A, 0xFFD4A017), 10: (0xFF1B2A55, 0xFFC9A227), 11: (0xFFC0392B, 0xFFF2C94C), 12: (0xFF5B2A86, 0xFFE0A100), 13: (0xFF14532D, 0xFFF2C94C), 14: (0xFF1D6F8F, 0xFFFFD24D),
    15: (0xFFA3122A, 0xFFE0A100), 16: (0xFFC8651A, 0xFFFFE08A), 17: (0xFF0E3B43, 0xFFC9A227), 18: (0xFF7A1220, 0xFF2E9B5F), 19: (0xFF0F5A3A, 0xFFE0A100), 20: (0xFFB3122A, 0xFFE0A100), 21: (0xFF264A8F, 0xFFF2C94C),
    22: (0xFF3A1A5A, 0xFFE0A100), 23: (0xFF0B3B2E, 0xFFD4A017),
  };
  final x = t[j] ?? t[8]!;
  return (Color(x.$1), Color(x.$2));
}

/// Bandeau de l'offre du jour en haut d'une fiche produit, aux couleurs du jour (rien si l'offre ne concerne pas le produit)
class BandeauAvent extends StatefulWidget {
  final List<String> cats;
  const BandeauAvent(this.cats, {super.key});
  @override
  State<BandeauAvent> createState() => _BandeauAventState();
}

class _BandeauAventState extends State<BandeauAvent> {
  @override
  void initState() {
    super.initState();
    if (!_chargeFait) {
      chargerAvent().then((_) {
        if (mounted) setState(() {});
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!aventVaut(widget.cats)) return const SizedBox.shrink();
    final j = _paris().day;
    final (fond, accent) = _couleursJour(j);
    final txt = (_offres[j] ?? '').replaceAll(RegExp(r' \(.*\)$'), '');
    final pct = _pcts[j] ?? '20';
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(color: fond, borderRadius: BorderRadius.circular(18), border: Border.all(color: accent, width: 2)),
      child: Row(children: [
        Text('−$pct %', style: titre(32, c: accent)),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              decoration: BoxDecoration(color: accent, borderRadius: BorderRadius.circular(99)),
              child: Text('AVENT · JOUR $j', style: texte(10.5, c: const Color(0xFF1A1020), w: FontWeight.w800)),
            ),
            const SizedBox(height: 6),
            Text(txt, style: titre(15.5, c: Colors.white)),
            const SizedBox(height: 2),
            Text('Aujourd’hui seulement · déduit dans votre total', style: texte(12, c: Colors.white70, w: FontWeight.w600)),
          ]),
        ),
      ]),
    );
  }
}

/// Rouvre la carte du jour depuis l'accueil (du 1er au 23 décembre)
bool aventOuvert() {
  final d = _paris();
  return _actif && d.year == 2026 && d.month == 12 && d.day >= 1 && d.day <= 23;
}

Future<void> rouvrirAvent(BuildContext context) async {
  await chargerAvent();
  if (!aventOuvert() || !_offres.containsKey(_paris().day)) return;
  await showDialog(context: context, barrierDismissible: false, barrierColor: Colors.black87, builder: (_) => GratterAvent(jour: _paris().day));
}

class GratterAvent extends StatefulWidget {
  final int jour;
  const GratterAvent({super.key, required this.jour});
  @override
  State<GratterAvent> createState() => _GratterAventState();
}

class _GratterAventState extends State<GratterAvent> {
  final List<List<Offset>> traits = [];
  final Set<int> cases = {};
  bool revele = false;
  static const _cols = 12, _lignes = 8;

  void _toucher(Offset p, Size s) {
    final cx = (p.dx / s.width * _cols).floor().clamp(0, _cols - 1), cy = (p.dy / s.height * _lignes).floor().clamp(0, _lignes - 1);
    cases.add(cy * _cols + cx);
    if (!revele && cases.length >= (_cols * _lignes * 0.4)) revele = true;
  }

  @override
  Widget build(BuildContext context) {
    final txt = _offres[widget.jour] ?? '';
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(16),
      child: Container(
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 16),
        decoration: BoxDecoration(color: _fond, borderRadius: BorderRadius.circular(24), border: Border.all(color: _or, width: 2)),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Align(alignment: Alignment.centerRight, child: GestureDetector(onTap: () => Navigator.pop(context), child: const Icon(Icons.close, color: Color(0xFFFFD9D9)))),
          Text('Calendrier de l’avent · jour ${widget.jour}', textAlign: TextAlign.center, style: titre(21, c: _orClair)),
          const SizedBox(height: 4),
          Text('Une offre chaque jour jusqu’au 23 décembre', textAlign: TextAlign.center, style: texte(13.5, c: const Color(0xFFFFD9D9), w: FontWeight.w600)),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: Container(
              height: 200,
              decoration: BoxDecoration(color: _carte, border: Border.all(color: _vert, width: 2), borderRadius: BorderRadius.circular(18)),
              child: LayoutBuilder(builder: (ctx, cs) {
                final s = Size(cs.maxWidth, 200);
                return Stack(children: [
                  Positioned.fill(
                    child: Padding(
                      padding: const EdgeInsets.all(10),
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Text('−${_pcts[widget.jour] ?? '20'} %', style: titre(54, c: const Color(0xFFFFF3C4))),
                        Text(txt, textAlign: TextAlign.center, style: titre(17, c: const Color(0xFFFFF8E6))),
                        const SizedBox(height: 4),
                        Text('Aujourd’hui seulement, déduit au récapitulatif', textAlign: TextAlign.center, style: texte(12, c: const Color(0xFFFFD9D9), w: FontWeight.w600)),
                      ]),
                    ),
                  ),
                  Positioned.fill(
                    child: IgnorePointer(
                      ignoring: revele,
                      child: AnimatedOpacity(
                        duration: const Duration(milliseconds: 450),
                        opacity: revele ? 0 : 1,
                        child: GestureDetector(
                          onPanStart: (d) => setState(() {
                            traits.add([d.localPosition]);
                            _toucher(d.localPosition, s);
                          }),
                          onPanUpdate: (d) => setState(() {
                            traits.last.add(d.localPosition);
                            _toucher(d.localPosition, s);
                          }),
                          child: CustomPaint(size: s, painter: _Gratte(traits)),
                        ),
                      ),
                    ),
                  ),
                ]);
              }),
            ),
          ),
          const SizedBox(height: 12),
          if (revele)
            GestureDetector(
              onTap: () => Navigator.pop(context),
              child: Container(width: double.infinity, height: 50, alignment: Alignment.center, decoration: BoxDecoration(borderRadius: BorderRadius.circular(25), gradient: const LinearGradient(colors: [_or, _orClair])), child: Text('J’en profite', style: titre(17, c: const Color(0xFF5A0F16)))),
            )
          else
            GestureDetector(onTap: () => setState(() => revele = true), child: Padding(padding: const EdgeInsets.all(8), child: Text('Révéler sans gratter', style: texte(13, c: const Color(0xFFFFD9D9), w: FontWeight.w700)))),
        ]),
      ),
    );
  }
}

class _Gratte extends CustomPainter {
  final List<List<Offset>> traits;
  _Gratte(this.traits);

  @override
  void paint(Canvas canvas, Size size) {
    final r = Offset.zero & size;
    canvas.saveLayer(r, Paint());
    canvas.drawRect(r, Paint()..shader = const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [_or, _orClair, _or]).createShader(r));
    final t = TextPainter(text: TextSpan(text: 'GRATTE ICI', style: titre(24, c: const Color(0x995A0F16))), textDirection: TextDirection.ltr)..layout();
    t.paint(canvas, Offset((size.width - t.width) / 2, (size.height - t.height) / 2));
    final c = Paint()..blendMode = BlendMode.clear..style = PaintingStyle.stroke..strokeWidth = 40..strokeCap = StrokeCap.round..strokeJoin = StrokeJoin.round;
    for (final l in traits) {
      if (l.length == 1) {
        canvas.drawCircle(l.first, 20, Paint()..blendMode = BlendMode.clear);
      } else {
        final p = Path()..moveTo(l.first.dx, l.first.dy);
        for (final o in l.skip(1)) {
          p.lineTo(o.dx, o.dy);
        }
        canvas.drawPath(p, c);
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Gratte old) => true;
}

/// Familles de tarifs d'une ligne de la liste des produits (d'après son lien et son nom)
List<String> catsAventTuile(String lien, String nom) {
  final l = lien.toLowerCase(), n = nom.toLowerCase();
  final t = RegExp(r'[?&]t=([a-z]+)').firstMatch(l)?.group(1) ?? '';
  final p = RegExp(r'[?&]p=([a-z]+)').firstMatch(l)?.group(1) ?? '';
  if (l.startsWith('imprimer.html')) {
    if (t == 'photo') return ['photo_10x15', 'photo_13x18', 'photo_a4'];
    if (t == 'doc') return ['doc', 'plastif', 'reliure'];
    return ['affiche'];
  }
  if (p == 'menu' || n.contains('menu')) return ['menu'];
  if (p == 'flyer' || n.contains('flyer')) return ['flyer'];
  if (p == 'set' || n.contains('set de table') || n.contains('sets de table')) return ['set'];
  if (n.contains('cartouche')) return ['cartouche'];
  if (n.contains('cadeau')) return ['idee_cadeau'];
  return ['support'];
}

/// Le produit de cette ligne est-il concerné par l'offre du jour ?
bool aventVautTuile(String lien, String nom) => aventVaut(catsAventTuile(lien, nom));

/// Petit badge « Calendrier de l'avent −20 % » sous le nom d'un produit de la liste
class BadgeAvent extends StatelessWidget {
  const BadgeAvent({super.key});
  @override
  Widget build(BuildContext context) {
    final j = _paris().day;
    final (fond, accent) = _couleursJour(j);
    return Container(
      margin: const EdgeInsets.only(top: 5),
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(color: fond, borderRadius: BorderRadius.circular(99)),
      child: Text('Calendrier de l’avent −${_pcts[j] ?? '20'} %', style: texte(11.5, c: accent, w: FontWeight.w800)),
    );
  }
}

/// Carte « Calendrier de l'avent » en haut d'une liste de produits : l'offre du jour, et le nombre de produits concernés ; un appui filtre la liste
class CarteAventListe extends StatelessWidget {
  final int nb;
  final bool actif;
  final VoidCallback onTap;
  const CarteAventListe({super.key, required this.nb, required this.actif, required this.onTap});
  @override
  Widget build(BuildContext context) {
    final j = _paris().day;
    final (fond, accent) = _couleursJour(j);
    final txt = (_offres[j] ?? '').replaceAll(RegExp(r' \(.*\)$'), '');
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        decoration: BoxDecoration(color: fond, borderRadius: BorderRadius.circular(16), border: actif ? Border.all(color: accent, width: 2.5) : null),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Calendrier de l’avent', style: titre(16, c: Colors.white)),
              const SizedBox(height: 2),
              Text('Aujourd’hui : −${_pcts[j] ?? '20'} % · $txt', style: texte(13, c: Colors.white70, w: FontWeight.w600)),
            ]),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(color: accent, borderRadius: BorderRadius.circular(99)),
            child: Text(nb > 1 ? '$nb offres' : '1 offre', style: texte(12, c: const Color(0xFF1A1020), w: FontWeight.w800)),
          ),
        ]),
      ),
    );
  }
}
