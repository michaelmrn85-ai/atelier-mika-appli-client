import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:printing/printing.dart';
import 'tutoriel.dart';
import 'theme.dart';
import 'reprise.dart';
import 'etat.dart';
import 'api.dart';
import 'commun.dart';
import 'visuels.dart';
import 'deposer.dart';
import 'fichiers.dart';

const _orange = Color(0xFFFF8A00), _orangeF = Color(0xFFD96F00);

/// Plans et affiches : nouveau parcours (maquette AH, validée le 21/12/2026), le même que sur le site (grand-format.html).
/// Les fichiers restent en miniatures en haut (gris au dépôt, contour noir = en cours, vert = validé, rouge = reste à régler).
/// Une question par écran : taille · pages à imprimer (PDF de plusieurs pages) · bord (A2 et A1 ; l'A3 est toujours sans bord) ·
/// orientation et mise à l'échelle · exemplaires · aperçu avec la vérification du fichier.
/// Le tarif vient du traceur de la Gestion (prix TTC par page) ; le serveur confirme le prix à la validation de chaque fichier.

const _ap = 6; // code de la dernière étape : l'aperçu
const _rouge = Color(0xFFE5322D);
const _vertF = Color(0xFF2E6B00);
const _bord = Color(0xFFDFE4DB);
const _mm = <String, (double, double)>{'a3': (297, 420), 'a2': (420, 594), 'a1': (594, 841)};
const _noms = [('a3', 'A3', '29,7 × 42 cm'), ('a2', 'A2', '42 × 59,4 cm'), ('a1', 'A1', '59,4 × 84,1 cm')];
double _r2(double v) => (v * 100).round() / 100;
String _eur(double v) => '${_r2(v).toStringAsFixed(2).replaceAll('.', ',')} €';

class _Fic {
  final String chemin, nom, type; // pdf | img
  int total = 0;
  final vides = <int>{};
  final tailles = <(double, double)>[];
  final vign = <ui.Image>[];
  ui.Image? image;
  int pxW = 0, pxH = 0;
  bool pret = false;
  String? erreur, detecte;
  String etat = 'att'; // att | cur | ok | ko
  int etape = 1, max = 1, vu = 0;
  Map<String, dynamic>? srv; // {id, total, detail}
  Map<String, dynamic> c;
  _Fic(this.chemin, this.nom, this.type, this.c);
  Set<int> get ret => c['ret'] as Set<int>;
  List<int> get choisies => type != 'pdf' ? [1] : [for (var i = 1; i <= total; i++) if (!ret.contains(i)) i];
}

class ParcoursGrand extends StatefulWidget {
  final String type; // plan | affiche
  const ParcoursGrand({super.key, required this.type});
  @override
  State<ParcoursGrand> createState() => _ParcoursGrandState();
}

class _ParcoursGrandState extends State<ParcoursGrand> {
  String? _modif; // maquette AR : ligne du panier en cours de modification
  Map<String, double>? TG; // a3 / a2 / a1 → prix TTC par page (promo comprise)
  final F = <_Fic>[];
  int cur = -1;
  bool envoi = false;
  String? err;
  final _apercus = <String, Future<ui.Image?>>{};
  final _defil = ScrollController();

  bool get _aff => widget.type == 'affiche';
  String get _sous => _aff ? 'mes affiches' : 'mes plans';
  String get _nomLigne => _aff ? 'Impression d’affiches' : 'Impression de plans';
  List<(String, String, String)> get _formats => [for (final x in _noms) if (TG!.containsKey(x.$1)) x];

  /// Maquette AR : « Modifier » depuis le panier, les fichiers et les choix du client sont repris
  Future<void> _reprendre() async {
    final r = Reprise.prendre();
    if (r == null) return;
    _modif = r.id;
    await Reprise.attendre(() => !mounted || TG != null);
    if (!mounted) return;
    final x = r.spec;
    final an = <Future<void>>[];
    for (final (ch, nom) in r.fichiers) {
      final y = _Fic(ch, nom, nom.toLowerCase().endsWith('.pdf') ? 'pdf' : 'img', _defaut());
      F.add(y);
      an.add(_analyser(y));
    }
    setState(() => cur = F.isEmpty ? -1 : 0);
    await Future.wait(an);
    if (!mounted) return;
    for (final f in F) {
      if (f.erreur != null) continue;
      final c = f.c;
      for (final k in ['format', 'orient', 'echelle', 'bord']) {
        if (x[k] != null && '${x[k]}'.isNotEmpty) c[k] = '${x[k]}';
      }
      c['w'] = ((x['w'] as num?)?.toInt() ?? 0);
      c['h'] = ((x['h'] as num?)?.toInt() ?? 0);
      c['qte'] = math.max(1, ((x['qte'] as num?)?.toInt() ?? 1));
      final garde = <int>{};
      for (final p in '${x['plage'] ?? ''}'.split(',')) {
        final m = RegExp(r'^(\d+)(?:-(\d+))?$').firstMatch(p.trim());
        if (m != null) for (var k = int.parse(m[1]!); k <= int.parse(m[2] ?? m[1]!); k++) garde.add(k);
      }
      final ret = <int>{};
      if (garde.isNotEmpty) for (var k = 1; k <= f.total; k++) if (!garde.contains(k)) ret.add(k);
      c['ret'] = ret;
      f.etape = _ap;
      f.max = _seq(f).length;
    }
    setState(() {});
  }

  @override
  void initState() {
    super.initState();
    _reprendre();
    WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) Tutoriel.premiereFois(context); }); // tuto de la toute première commande (maquette AN)
    _charger();
  }

  Future<void> _charger() async {
    final r = await Api.get('/api/produits-v2');
    final P = r.ok && r.m['produits'] is List ? r.m['produits'] as List : const [];
    final t = <String, double>{};
    for (final p in P) {
      if (p is! Map || p['famille'] != 'traceur' || (p['papier'] ?? p['papierType']) != widget.type || p['actif'] == false || p['actifAppli'] == false || p['ttc'] is! num || (p['ttc'] as num) <= 0) continue;
      final k = '${p['format'] ?? ''}'.toLowerCase();
      if (!_mm.containsKey(k) || t.containsKey(k)) continue;
      final ttc = (p['ttc'] as num).toDouble(), pr = p['promo'];
      t[k] = pr is Map && pr['ttc'] is num && (pr['ttc'] as num) < ttc ? (pr['ttc'] as num).toDouble() : ttc;
    }
    if (!mounted) return;
    if (t.isEmpty) {
      // Tarif du traceur indisponible : on garde l'ancien écran
      Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => Deposer(type: _aff ? 'affiches' : 'plans')));
      return;
    }
    setState(() => TG = t);
  }

  // ---------------------------------------------------------------- tailles et prix (mêmes règles que le serveur)
  /// Taille personnalisée : facturée au tarif de la plus petite taille dans laquelle elle tient
  String? _tarifDe(Map<String, dynamic> c) {
    if (c['format'] != 'perso') return c['format'] as String;
    final w = (c['w'] as num?)?.toDouble() ?? 0, h = (c['h'] as num?)?.toDouble() ?? 0;
    if (w <= 0 || h <= 0) return null;
    for (final x in _formats) {
      final s = _mm[x.$1]!;
      if ((w <= s.$1 && h <= s.$2) || (h <= s.$1 && w <= s.$2)) return x.$1;
    }
    return 'hors';
  }

  (double, double)? _dims(Map<String, dynamic> c) {
    if (c['format'] != 'perso') return _mm[c['format']];
    final w = (c['w'] as num?)?.toDouble() ?? 0, h = (c['h'] as num?)?.toDouble() ?? 0;
    return w > 0 && h > 0 ? (w, h) : null;
  }

  String _nomTaille(Map<String, dynamic> c) => c['format'] == 'perso' ? (_dims(c) != null ? '${c['w']} × ${c['h']} mm' : 'personnalisée') : (c['format'] as String).toUpperCase();
  bool _sansBordSeul(Map<String, dynamic> c) => _tarifDe(c) == 'a3'; // l'A3 est toujours imprimé sans bord
  bool _sb(Map<String, dynamic> c) => c['bord'] == 'sans_bord' || _sansBordSeul(c);

  double _prix(_Fic f, [Map<String, dynamic>? x]) {
    final c = {...f.c, ...?x}, k = _tarifDe(c);
    if (k == null || k == 'hors') return 0;
    return _r2(f.choisies.length * (c['qte'] as int) * TG![k]!);
  }

  List<int> _seq(_Fic f) => [1, if (f.type == 'pdf' && f.total > 1) 2, if (!_sansBordSeul(f.c)) 3, 4, 5, _ap];
  int _pos(_Fic f, [int? code]) => _seq(f).indexOf(code ?? f.etape) + 1;

  // ---------------------------------------------------------------- fichiers et analyse
  Map<String, dynamic> _defaut() => {'format': _formats.first.$1, 'w': 0, 'h': 0, 'bord': 'sans_bord', 'orient': 'auto', 'echelle': 'adaptee', 'qte': 1, 'ret': <int>{}};

  Future<void> _choisir() async {
    final r = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: const ['pdf', 'jpg', 'jpeg', 'png'], allowMultiple: true);
    if (r == null || !mounted) return;
    final n = F.length;
    for (final f in r.files) {
      if (f.path == null) continue;
      final x = _Fic(f.path!, f.name, f.name.toLowerCase().endsWith('.pdf') ? 'pdf' : 'img', _defaut());
      F.add(x);
      _analyser(x);
    }
    if (F.length == n) return;
    setState(() {
      if (cur < 0 || F[cur].etat == 'ok') cur = n;
    });
  }

  bool _vide(Uint8List px) {
    var enc = 0;
    final tot = px.length ~/ 4;
    for (var i = 0; i + 3 < px.length; i += 4) {
      final a = px[i + 3] / 255.0;
      final mn = math.min(255 - (255 - px[i]) * a, math.min(255 - (255 - px[i + 1]) * a, 255 - (255 - px[i + 2]) * a));
      if (mn < 235) enc++;
    }
    return enc / tot < 0.003;
  }

  Future<void> _analyser(_Fic f) async {
    try {
      if (await File(f.chemin).length() > 200 * 1024 * 1024) throw Exception('« ${f.nom} » dépasse 200 Mo : envoyez-nous un fichier plus léger.');
      final octets = await File(f.chemin).readAsBytes();
      if (f.type == 'pdf') {
        const dpi = 8.0; // un A1 fait environ 190 × 265 pixels : assez pour les miniatures
        await for (final pg in Printing.raster(octets, dpi: dpi)) {
          f.total++;
          if (_vide(pg.pixels)) f.vides.add(f.total);
          f.tailles.add((pg.width * 25.4 / dpi, pg.height * 25.4 / dpi));
          f.vign.add(await pg.toImage());
          if (f.total == 1 || f.total % 6 == 0) _maj();
        }
        if (f.total == 0) throw Exception('Impossible de lire « ${f.nom} ». Vérifiez le fichier.');
        if (f.total == 1) f.vides.clear();
        // Taille détectée (première page) : A3, A2 ou A1 dans un sens ou dans l'autre, à 8 mm près
        final t0 = f.tailles.first;
        for (final x in _formats) {
          final m = _mm[x.$1]!;
          if (((t0.$1 - m.$1).abs() < 8 && (t0.$2 - m.$2).abs() < 8) || ((t0.$1 - m.$2).abs() < 8 && (t0.$2 - m.$1).abs() < 8)) f.detecte = x.$1;
        }
        if (f.detecte != null) f.c['format'] = f.detecte;
        if (f.vides.length < f.total) f.ret.addAll(f.vides); // pages presque vides : décochées d'office
      } else {
        final d = await ui.ImageDescriptor.encoded(await ui.ImmutableBuffer.fromUint8List(octets));
        f.pxW = d.width;
        f.pxH = d.height;
        f.vign.add((await (await ui.instantiateImageCodec(octets, targetWidth: 110)).getNextFrame()).image);
        f.image = (await (await ui.instantiateImageCodec(octets, targetWidth: math.min(1000, d.width))).getNextFrame()).image;
        f.total = 1;
      }
    } catch (e) {
      f.erreur = e is Exception ? e.toString().replaceFirst('Exception: ', '') : 'Impossible de lire « ${f.nom} ». Vérifiez le fichier.';
    }
    f.pret = true;
    _maj();
  }

  void _maj() {
    if (mounted) setState(() {});
  }

  String _plage(_Fic f) {
    final r = <String>[];
    int? d, p;
    for (final x in f.choisies) {
      if (d == null) {
        d = p = x;
      } else if (x == p! + 1) {
        p = x;
      } else {
        r.add(d == p ? '$d' : '$d-$p');
        d = p = x;
      }
    }
    if (d != null) r.add(d == p ? '$d' : '$d-$p');
    return r.join(', ');
  }

  String _liste(List<int> a) => a.length > 5 ? '${a.take(5).join(', ')}…' : a.length == 1 ? '${a.first}' : '${a.sublist(0, a.length - 1).join(', ')} et ${a.last}';

  // ---------------------------------------------------------------- états
  void _etats() {
    final unOk = F.any((f) => f.etat == 'ok');
    for (var i = 0; i < F.length; i++) {
      if (F[i].etat == 'ok') continue;
      F[i].etat = i == cur ? 'cur' : unOk ? 'ko' : 'att';
    }
  }

  int _suivantARegler() {
    for (var k = 1; k <= F.length; k++) {
      final j = (cur + k) % F.length;
      if (F[j].etat != 'ok') return j;
    }
    return cur;
  }

  void _copier(_Fic de, _Fic vers) {
    vers.c = {...de.c, 'ret': vers.ret};
    vers.etape = _pos(vers, 2) > 0 ? 2 : _ap;
    vers.max = _seq(vers).length;
    vers.vu = 0;
  }

  void _haut() => _defil.hasClients ? _defil.animateTo(0, duration: const Duration(milliseconds: 250), curve: Curves.easeOut) : null;

  // ---------------------------------------------------------------- envoi
  Future<void> _valider(_Fic f) async {
    final c = f.c;
    final ligne = {
      'nature': 'grand', 'type': widget.type, 'format': c['format'], 'w': c['w'], 'h': c['h'], 'orient': c['orient'], 'echelle': c['echelle'],
      'bord': _sansBordSeul(c) ? 'sans_bord' : c['bord'], 'plage': f.ret.isNotEmpty ? _plage(f) : '', 'qte': c['qte'],
    };
    final r = await Api.envoyer('/api/commande-v2/creer', {'lignes': jsonEncode([ligne]), 'panierId': await Api.panierId(), 'canal': 'appli'}, f.chemin, f.nom);
    if (!r.ok || r.m['id'] == null) throw Exception(r.erreur);
    final d = '${_nomTaille(c)} · ${_sb(c) ? 'sans bord' : 'bord blanc'} · ${pl(f.choisies.length, 'page')} · ${pl(c['qte'] as int, 'exemplaire')}';
    f.srv = {'id': r.m['id'].toString(), 'total': r.m['total'] != null ? centimes(r.m['total']) : (_prix(f) * 100).round(), 'detail': d};
    f.etat = 'ok';
  }

  Future<void> _suivant(_Fic f) async {
    if (f.etape != _ap) {
      if (f.etape == 1) {
        final k = _tarifDe(f.c);
        if (k == null || k == 'hors') {
          setState(() => err = k == null ? 'Indiquez la largeur et la hauteur.' : 'Cette taille dépasse nos formats : demandez un devis.');
          return;
        }
      }
      setState(() {
        final p = _pos(f);
        f.etape = _seq(f)[p];
        f.max = math.max(f.max, p + 1);
        if (f.etape == _ap) f.vu = 0;
        err = null;
      });
      _haut();
      return;
    }
    setState(() {
      envoi = true;
      err = null;
    });
    try {
      await _valider(f);
      if (!mounted) return;
      setState(() {
        envoi = false;
        cur = _suivantARegler();
      });
      _haut();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        envoi = false;
        final t = e.toString();
        err = t.startsWith('Exception: ') && t.length > 11 ? t.substring(11) : 'L’envoi du fichier n’a pas abouti. Vérifiez votre connexion et réessayez.';
      });
    }
  }

  void _auPanier() {
    etat.remplace = _modif; // maquette AR : la nouvelle ligne prend la place de l'ancienne
    for (final f in F) {
      etat.ajouter(Ligne(_nomLigne, '${f.nom} · ${f.srv!['detail']}', 'assets/img/${_aff ? 'affiches' : 'plans'}.jpg', f.srv!['total'] as int, id: f.srv!['id'] as String, qte: 1));
    }
    etat.aller(2);
    Navigator.of(context).popUntil((r) => r.isFirst);
  }

  void _retirer() => setState(() {
        F.removeAt(cur);
        cur = F.isEmpty ? -1 : math.min(cur, F.length - 1);
        if (cur >= 0 && F[cur].etat == 'ok' && F.any((x) => x.etat != 'ok')) cur = F.indexWhere((x) => x.etat != 'ok');
        err = null;
      });

  void _c(_Fic f, String k, dynamic v) => setState(() {
        f.c[k] = v;
        err = null;
      });

  // ---------------------------------------------------------------- éléments d'affichage
  Widget _mini(_Fic f, int i) {
    final (lab, coul) = switch (f.etat) {
      'ok' => ('validé', _vertF),
      'ko' => ('à faire', kG),
      'cur' => ('en cours', _orangeF),
      _ => (f.erreur != null ? 'illisible' : f.total > 0 ? 'à faire' : 'lecture…', kG),
    };
    final contour = switch (f.etat) { 'ok' => kV, 'cur' => _orange, _ => const Color(0xFFC3CABD) };   // 24/12 : en cours orange, les autres gris dès le départ
    return GestureDetector(
      onTap: () => setState(() {
        cur = i;
        err = null;
      }),
      child: SizedBox(
        width: 76,
        child: Column(children: [
          Stack(clipBehavior: Clip.none, children: [
            Container(
              width: 50, height: 68, margin: const EdgeInsets.all(4),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(4), border: Border.all(color: const Color(0xFFCFD6CA)), boxShadow: const [BoxShadow(color: Color(0x22000000), blurRadius: 3, offset: Offset(0, 1))]),
              foregroundDecoration: BoxDecoration(borderRadius: BorderRadius.circular(6), border: Border.all(color: contour, width: f.etat == 'ok' || f.etat == 'cur' ? 3 : 2, strokeAlign: BorderSide.strokeAlignOutside)),
              clipBehavior: Clip.antiAlias,
              alignment: Alignment.center,
              child: f.vign.isNotEmpty ? RawImage(image: f.vign.first, fit: BoxFit.contain) : Text('…', style: titre(20, c: kG)),
            ),
            if (f.total > 1) Positioned(right: 7, bottom: 6, child: Container(color: const Color(0xCCFFFFFF), padding: const EdgeInsets.symmetric(horizontal: 2), child: Text('${f.total} p', style: titre(8.5, c: kG)))),
            if (f.etat == 'ok')
              Positioned(right: 0, top: 0, child: Container(width: 20, height: 20, alignment: Alignment.center, decoration: BoxDecoration(color: f.etat == 'ok' ? kV : _rouge, shape: BoxShape.circle), child: Text(f.etat == 'ok' ? '✓' : '!', style: titre(11, c: f.etat == 'ok' ? kN : Colors.white)))),
          ]),
          const SizedBox(height: 4),
          Text(f.nom, maxLines: 1, overflow: TextOverflow.ellipsis, style: texte(11.5, w: FontWeight.w700)),
          Text(lab, maxLines: 1, style: texte(10.5, c: coul, w: f.etat == 'att' ? FontWeight.w500 : FontWeight.w700)),
        ]),
      ),
    );
  }

  Widget _bande() => Container(
        padding: const EdgeInsets.fromLTRB(8, 10, 8, 8),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: _bord, width: 1.5)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(
            height: 126,
            child: ListView(scrollDirection: Axis.horizontal, children: [
              for (var i = 0; i < F.length; i++) _mini(F[i], i),
              GestureDetector(
                onTap: envoi ? null : _choisir,
                child: SizedBox(
                  width: 70,
                  child: Column(children: [
                    Container(width: 50, height: 68, margin: const EdgeInsets.all(4), alignment: Alignment.center, decoration: BoxDecoration(borderRadius: BorderRadius.circular(4), border: Border.all(color: const Color(0xFFB9C2B3), width: 2)), child: Text('+', style: titre(24, c: kG))),
                    const SizedBox(height: 4),
                    Text('Ajouter', style: texte(11.5, w: FontWeight.w700)),
                    Text('un fichier', style: texte(10.5, c: kG)),
                  ]),
                ),
              ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 6, 4, 2),
            child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
              Text('Touchez un fichier pour le régler', style: texte(12, c: kG)),
              if (F.length > 1 && cur >= 0 && F[cur].etat != 'ok' && F[cur].pret && F[cur].erreur == null) ...[
                Text(' · ', style: texte(12, c: kG)),
                GestureDetector(
                  onTap: () => setState(() {
                    for (final x in F) {
                      if (x != F[cur] && x.etat != 'ok' && x.pret && x.erreur == null) _copier(F[cur], x);
                    }
                  }),
                  child: Text('Mêmes réglages pour tous', style: texte(12.5, w: FontWeight.w700).copyWith(decoration: TextDecoration.underline, decorationColor: kV, decorationThickness: 3)),
                ),
              ],
            ]),
          ),
        ]),
      );

  Widget _bordV(_Fic f, bool bord, bool on) {
    final im = f.vign.isNotEmpty ? f.vign.first : f.image;
    return Container(
      width: 66, height: 92, padding: EdgeInsets.all(bord ? 6 : 0),
      decoration: BoxDecoration(color: Colors.white, border: Border.all(color: on ? kN : const Color(0xFFB7BFB2), width: on ? 1.6 : 1.2), boxShadow: const [BoxShadow(color: Color(0x22000000), blurRadius: 3, offset: Offset(0, 1))]),
      child: im == null ? null : RawImage(image: im, fit: BoxFit.cover),
    );
  }

  Widget _opt(bool on, String t, String? s, String? px, VoidCallback onTap) => GestureDetector(
        onTap: onTap,
        child: Container(
          margin: const EdgeInsets.only(top: 9),
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: on ? kN : _bord, width: on ? 2 : 1.5), boxShadow: on ? const [BoxShadow(color: kV, spreadRadius: 3)] : null),
          child: Row(children: [
            Container(width: 20, height: 20, decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: on ? kN : const Color(0xFF9AA394), width: on ? 6 : 2))),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(t, style: titre(14.5)), if (s != null) Text(s, style: texte(12.5, c: kG))])),
            if (px != null) ...[const SizedBox(width: 8), Text(px, style: titre(14.5))],
          ]),
        ),
      );

  Widget _puces(List<(String, String, String?)> l, String v, ValueChanged<String> onTap) => Wrap(spacing: 8, runSpacing: 8, children: [
        for (final x in l)
          GestureDetector(
            onTap: () => onTap(x.$1),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: x.$1 == v ? kN : const Color(0xFFCFD6CA), width: x.$1 == v ? 2 : 1.5), boxShadow: x.$1 == v ? const [BoxShadow(color: kV, spreadRadius: 3)] : null),
              child: Column(mainAxisSize: MainAxisSize.min, children: [Text(x.$2, style: texte(14, w: FontWeight.w700)), if (x.$3 != null) Text(x.$3!, style: texte(11, c: kG))]),
            ),
          ),
      ]);

  Widget _lb(String t) => Padding(padding: const EdgeInsets.only(top: 14, bottom: 8), child: Text(t, style: texte(13, w: FontWeight.w700)));
  Widget _s(String t) => Text(t, style: texte(13.5, c: kG));
  Widget _note(String t) => Container(width: double.infinity, margin: const EdgeInsets.only(top: 12), padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: const Color(0xFFF4F5F2), borderRadius: BorderRadius.circular(12)), child: Text(t, style: texte(13, c: kG)));

  Future<int?> _nombre(String titreD, int v, int max) async {
    final t = TextEditingController(text: v > 0 ? '$v' : '');
    final r = await showDialog<int>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(titreD, style: titre(18)),
        content: TextField(controller: t, autofocus: true, keyboardType: TextInputType.number, style: texte(18)),
        actions: [TextButton(onPressed: () => Navigator.pop(d), child: Text('Annuler', style: texte(14, c: kG, w: FontWeight.w700))), TextButton(onPressed: () => Navigator.pop(d, int.tryParse(t.text.trim())), child: Text('OK', style: texte(14, w: FontWeight.w700)))],
      ),
    );
    return r != null && r > 0 ? r.clamp(1, max) : null;
  }

  Widget _champ(String lab, int v, VoidCallback onTap) => GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFCFD6CA), width: 1.5)),
          child: Text('$lab : ${v > 0 ? '$v mm' : '—'}', style: texte(14, w: FontWeight.w700)),
        ),
      );

  // ---------------------------------------------------------------- questions
  (String, List<Widget>) _question(_Fic f) {
    final c = f.c;
    if (!f.pret) return ('Lecture de votre fichier…', [_s('On compte les pages et on mesure votre fichier.'), const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator(color: kN)))]);
    if (f.erreur != null) return ('Ce fichier ne peut pas être lu', [Text(f.erreur!, style: texte(14, c: const Color(0xFFB3261E), w: FontWeight.w700))]);
    switch (f.etape) {
      case 1:
        final n = f.choisies.length, k = _tarifDe(c);
        return ('Quelle taille ?', [
          Wrap(crossAxisAlignment: WrapCrossAlignment.center, runSpacing: 4, children: [
            _s('${_aff ? 'Affiche' : 'Plan'} en couleur sur papier ${_aff ? '180' : '90'} g.${f.detecte != null ? ' Votre fichier est en ${f.detecte!.toUpperCase()} ' : ''}'),
            if (f.detecte != null) Container(padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2), decoration: BoxDecoration(color: kD, borderRadius: BorderRadius.circular(99), border: Border.all(color: const Color(0xFFBFE9A0))), child: Text('détecté', style: texte(11.5, c: _vertF, w: FontWeight.w700))),
          ]),
          Padding(padding: const EdgeInsets.only(top: 8), child: Text('À côté d’une personne de 1,70 m', style: texte(13, w: FontWeight.w700))),
          GrilleV([
            for (final x in _formats)
              CarteV(c['format'] == x.$1, VFormat(_mm[x.$1]!.$1, _mm[x.$1]!.$2, 841, img: f.vign.isNotEmpty ? f.vign.first : f.image, on: c['format'] == x.$1, repere: 'personne', boite: 100), x.$2, sous: x.$3, px: _eur(_prix(f, {'format': x.$1})), onTap: () => _c(f, 'format', x.$1)),
          ]),
          _opt(c['format'] == 'perso', 'Taille personnalisée', 'Jusqu’à 59,4 × 84,1 cm · au tarif de la taille juste au-dessus', c['format'] == 'perso' && _prix(f) > 0 ? _eur(_prix(f)) : null, () => _c(f, 'format', 'perso')),
          if (c['format'] == 'perso') ...[
            const SizedBox(height: 10),
            Wrap(spacing: 8, runSpacing: 8, children: [
              _champ('Largeur', c['w'] as int, () async {
                final v = await _nombre('Largeur en mm', c['w'] as int, 841);
                if (v != null) _c(f, 'w', v);
              }),
              _champ('Hauteur', c['h'] as int, () async {
                final v = await _nombre('Hauteur en mm', c['h'] as int, 841);
                if (v != null) _c(f, 'h', v);
              }),
            ]),
            if (k == 'hors') Padding(padding: const EdgeInsets.only(top: 8), child: Text('Cette taille dépasse nos formats : demandez un devis.', style: texte(13.5, c: const Color(0xFFB3261E), w: FontWeight.w700))),
            if (k != null && k != 'hors') Padding(padding: const EdgeInsets.only(top: 8), child: _s('Tarif ${k.toUpperCase()} · ${_eur(TG![k]!)} la page')),
          ],
          if (n > 1) Padding(padding: const EdgeInsets.only(top: 12), child: _s('Prix pour ${pl(n, 'page')} × ${pl(c['qte'] as int, 'exemplaire')}.')),
        ]);
      case 2:
        final n = f.choisies.length;
        return ('Quelles pages imprimer ?', [
          _puces(const [('tout', 'Toutes les pages', null), ('choix', 'Je choisis', null)], f.ret.isEmpty ? 'tout' : 'choix', (v) {
            if (v == 'tout') setState(() => f.ret.clear());
          }),
          const SizedBox(height: 12),
          LayoutBuilder(builder: (_, bc) {
            final col = math.max(3, (bc.maxWidth / 80).floor());
            return Wrap(spacing: 8, runSpacing: 10, children: [
              for (var i = 0; i < f.vign.length; i++)
                GestureDetector(
                  onTap: () => setState(() {
                    final p = i + 1;
                    if (f.ret.contains(p)) {
                      f.ret.remove(p);
                    } else if (f.choisies.length > 1) {
                      f.ret.add(p);
                    } else {
                      err = 'Gardez au moins une page à imprimer.';
                    }
                    f.vu = 0;
                  }),
                  child: SizedBox(
                    width: (bc.maxWidth - 8 * (col - 1)) / col,
                    child: Column(children: [
                      Opacity(opacity: f.ret.contains(i + 1) ? 0.35 : 1, child: Container(height: 70, decoration: BoxDecoration(border: Border.all(color: const Color(0xFFCFD6CA)), color: Colors.white), child: RawImage(image: f.vign[i], fit: BoxFit.contain))),
                      const SizedBox(height: 4),
                      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Container(width: 16, height: 16, alignment: Alignment.center, decoration: BoxDecoration(color: f.ret.contains(i + 1) ? Colors.white : kN, borderRadius: BorderRadius.circular(4), border: f.ret.contains(i + 1) ? Border.all(color: const Color(0xFF9AA394), width: 1.5) : null), child: f.ret.contains(i + 1) ? null : const Icon(Icons.check, size: 12, color: kV)),
                        const SizedBox(width: 4),
                        Text('Page ${i + 1}', style: texte(12, w: FontWeight.w700)),
                      ]),
                    ]),
                  ),
                ),
            ]);
          }),
          const SizedBox(height: 12),
          Text.rich(TextSpan(children: [TextSpan(text: '$n page${n > 1 ? 's' : ''} sur ${f.total} ', style: texte(13.5, w: FontWeight.w700)), TextSpan(text: '${n > 1 ? 'seront imprimées' : 'sera imprimée'} · touchez une page pour la retirer ou la remettre.', style: texte(13.5, c: kG))])),
          if (f.vides.isNotEmpty) _note('${f.vides.length > 1 ? 'Pages' : 'Page'} ${_liste(f.vides.toList()..sort())} presque vide${f.vides.length > 1 ? 's' : ''} : ${f.vides.every(f.ret.contains) ? 'déjà décochée${f.vides.length > 1 ? 's' : ''}, touchez-${f.vides.length > 1 ? 'les' : 'la'} pour ${f.vides.length > 1 ? 'les' : 'la'} remettre.' : 'vous pouvez ${f.vides.length > 1 ? 'les' : 'la'} retirer.'}'),
        ]);
      case 3:
        return ('Avec ou sans bord blanc ?', [
          _s('Même prix dans les deux cas.'),
          GrilleV([
            CarteV(c['bord'] == 'sans_bord', _bordV(f, false, c['bord'] == 'sans_bord'), 'Sans bord', sous: 'le visuel va jusqu’au bord', onTap: () => _c(f, 'bord', 'sans_bord')),
            CarteV(c['bord'] == 'standard', _bordV(f, true, c['bord'] == 'standard'), 'Avec un bord blanc', sous: 'un fin cadre blanc tout autour', onTap: () => _c(f, 'bord', 'standard')),
          ]),
        ]);
      case 4:
        return ('Orientation et mise à l’échelle ?', [
          _lb('Orientation'),
          _puces(const [('auto', 'Automatique', 'selon votre fichier'), ('portrait', 'Portrait', null), ('paysage', 'Paysage', null)], c['orient'], (v) => _c(f, 'orient', v)),
          _lb('Mise à l’échelle'),
          _puces(const [('adaptee', 'Ajuster à la taille choisie', null), ('reelle', 'Taille réelle', 'à l’échelle de votre fichier')], c['echelle'], (v) => _c(f, 'echelle', v)),
          if (!_aff) _note('Pour un plan coté, choisissez « Taille réelle » : l’échelle de votre fichier est respectée.'),
        ]);
      case 5:
        Widget b(String t, int d) => GestureDetector(
              onTap: () => _c(f, 'qte', ((c['qte'] as int) + d).clamp(1, 10000)),
              child: Container(width: 44, height: 44, alignment: Alignment.center, decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFCFD6CA), width: 1.5)), child: Text(t, style: titre(18))),
            );
        return ('Combien d’exemplaires ?', [
          Row(children: [
            b('−', -1),
            const SizedBox(width: 8),
            GestureDetector(
              onTap: () async {
                final v = await _nombre('Exemplaires', c['qte'] as int, 10000);
                if (v != null) _c(f, 'qte', v);
              },
              child: Container(width: 86, height: 44, alignment: Alignment.center, decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: kN, width: 2), boxShadow: const [BoxShadow(color: kV, spreadRadius: 3)]), child: Text('${c['qte']}', style: texte(16, w: FontWeight.w700))),
            ),
            const SizedBox(width: 8),
            b('+', 1),
          ]),
          const SizedBox(height: 12),
          _s('${pl(f.choisies.length * (c['qte'] as int), 'page')} à imprimer · ${_eur(_prix(f))} TTC'),
        ]);
      default:
        return ('Voici ce qui sera imprimé', [..._apercu(f), const SizedBox(height: 16), Text('Vérification du fichier', style: titre(16)), ..._verifs(f)]);
    }
  }

  List<Widget> _verifs(_Fic f) {
    final L = <(String, String)>[], c = f.c, d = _dims(c), nt = _nomTaille(c);
    if (f.type == 'pdf') {
      L.add(('v', 'PDF lisible, ${pl(f.total, 'page')}'));
      final t0 = f.tailles.first;
      if (f.detecte != null && f.detecte == _tarifDe(c) && c['format'] != 'perso') {
        L.add(('v', 'Format ${f.detecte!.toUpperCase()}, comme la taille choisie'));
      } else if (d != null) {
        final gr = math.max(t0.$1, t0.$2) < math.max(d.$1, d.$2) - 8;
        L.add(('o', 'Votre fichier mesure ${(t0.$1 / 10).round()} × ${(t0.$2 / 10).round()} cm : il sera ${gr ? 'agrandi' : 'réduit'} en $nt${c['echelle'] == 'reelle' ? ' (sauf en taille réelle : il garde sa taille${gr ? ', avec du blanc autour' : ', le surplus est coupé'})' : ''}.'));
      }
      final vd = f.vides.toList()..sort();
      if (vd.isNotEmpty) L.add(('o', '${vd.length > 1 ? 'Pages' : 'Page'} ${_liste(vd)} presque vide${vd.length > 1 ? 's' : ''}${vd.every(f.ret.contains) ? ' : déjà retirée${vd.length > 1 ? 's' : ''}.' : ' : vous pouvez ${vd.length > 1 ? 'les' : 'la'} retirer.'}'));
    } else {
      L.add(('v', 'Image lisible, ${f.pxW} × ${f.pxH} pixels'));
      if (d != null) {
        final ppp = (math.min(f.pxW, f.pxH) / (math.min(d.$1, d.$2) / 25.4)).round();
        L.add(ppp < 100 ? ('o', 'Qualité faible pour du $nt ($ppp ppp) : l’image peut paraître floue de près. Il faut au moins 100 ppp.') : ('v', 'Qualité suffisante pour du $nt ($ppp ppp)'));
      }
    }
    if (_sb(c)) L.add(('o', 'Sans bord : gardez textes et logos à au moins 5 mm du bord, la coupe peut varier d’1 à 2 mm.'));
    return [
      for (final x in L)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(width: 20, height: 20, alignment: Alignment.center, decoration: BoxDecoration(shape: BoxShape.circle, color: x.$1 == 'v' ? const Color(0xFFE4F7D0) : const Color(0xFFFFF2D6)), child: Text(x.$1 == 'v' ? '✓' : '!', style: titre(11, c: x.$1 == 'v' ? _vertF : const Color(0xFF8A5A00)))),
            const SizedBox(width: 9),
            Expanded(child: Text(x.$2, style: texte(13.5))),
          ]),
        ),
    ];
  }

  // ---------------------------------------------------------------- aperçu
  Future<ui.Image?> _imagePage(_Fic f, int n) => _apercus.putIfAbsent('${f.chemin}:$n', () async {
        if (f.type == 'img') return f.image;
        try {
          final t = f.tailles[n - 1], dpi = (700 / (math.max(t.$1, t.$2) / 25.4)).clamp(10.0, 72.0);
          final pg = await Printing.raster(await File(f.chemin).readAsBytes(), pages: [n - 1], dpi: dpi).first;
          return await pg.toImage();
        } catch (_) {
          return n - 1 < f.vign.length ? f.vign[n - 1] : null;
        }
      });

  List<Widget> _apercu(_Fic f) {
    final c = f.c, d = _dims(c);
    if (d == null) return [_note('Indiquez la taille à la question 1 pour voir l’aperçu.')];
    final idx = f.choisies, i = f.vu.clamp(0, idx.length - 1), n = idx[i];
    final t0 = f.type == 'pdf' ? f.tailles[n - 1] : (f.pxW.toDouble(), f.pxH.toDouble());
    final paysage = c['orient'] == 'paysage' ? true : c['orient'] == 'portrait' ? false : t0.$1 > t0.$2 * 1.05;
    final lo = math.min(d.$1, d.$2), hi = math.max(d.$1, d.$2), sb = _sb(c);
    final W = paysage ? hi : lo, H = paysage ? lo : hi;
    void aller(int k) => setState(() => f.vu = (i + k).clamp(0, idx.length - 1));
    return [
      FutureBuilder<ui.Image?>(
        future: _imagePage(f, n),
        builder: (_, s) => GestureDetector(
          onHorizontalDragEnd: (e) => aller((e.primaryVelocity ?? 0) < 0 ? 1 : -1),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: const Color(0xFFF4F5F2), borderRadius: BorderRadius.circular(12)),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 230),
                child: AspectRatio(
                  aspectRatio: W / H,
                  child: Container(
                    decoration: const BoxDecoration(boxShadow: [BoxShadow(color: Color(0x33000000), blurRadius: 18, offset: Offset(0, 6))]),
                    child: CustomPaint(painter: _Feuille(s.data, f.type == 'pdf' ? t0 : null, W, sb, c['echelle'] == 'reelle')),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
      const SizedBox(height: 10),
      Wrap(spacing: 10, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
        Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4), decoration: BoxDecoration(color: const Color(0xFFFFF2D6), borderRadius: BorderRadius.circular(99)), child: Text('${_nomTaille(c)} · ${sb ? 'sans bord' : 'avec bord blanc'}', style: texte(12, c: const Color(0xFF8A5A00), w: FontWeight.w700))),
        Text.rich(TextSpan(children: [TextSpan(text: '- - - ', style: texte(12.5, c: sb ? _rouge : const Color(0xFF9AA394), w: FontWeight.w800)), TextSpan(text: sb ? 'Zone de sécurité · 5 mm du bord' : 'Zone imprimée', style: texte(12.5, w: FontWeight.w700))])),
      ]),
      const SizedBox(height: 8),
      _s('${sb ? 'Votre visuel va jusqu’au bord. Gardez ce qui est important à l’intérieur des pointillés.' : 'Le blanc autour est le bord de la feuille : ce qui y est placé n’est pas imprimé.'} ${c['echelle'] == 'reelle' ? 'Votre fichier est imprimé à sa taille réelle.' : 'Votre fichier est ajusté à la taille choisie, sans être déformé.'}'),
      if (idx.length > 1) ...[
        const SizedBox(height: 10),
        SizedBox(
          height: 66,
          child: ListView(scrollDirection: Axis.horizontal, children: [
            for (var j = 0; j < idx.length && j < 60; j++)
              GestureDetector(
                onTap: () => setState(() => f.vu = j),
                child: Container(
                  width: 40, margin: const EdgeInsets.only(right: 7),
                  child: Column(children: [
                    Container(height: 46, decoration: BoxDecoration(color: Colors.white, border: Border.all(color: j == i ? kN : const Color(0xFFCFD6CA), width: j == i ? 2 : 1)), child: idx[j] - 1 < f.vign.length ? RawImage(image: f.vign[idx[j] - 1], fit: BoxFit.contain) : null),
                    Text('${idx[j]}', style: texte(10.5, w: FontWeight.w700)),
                  ]),
                ),
              ),
          ]),
        ),
      ],
    ];
  }

  // ---------------------------------------------------------------- écran
  @override
  Widget build(BuildContext context) {
    if (TG == null) return Scaffold(backgroundColor: const Color(0xFFF4F6F2), body: Column(children: [EnteteM(_aff ? 'Affiches' : 'Plans', _sous, ligne: true), const Expanded(child: Center(child: CircularProgressIndicator(color: kN)))]));
    _etats();
    final f = cur >= 0 && cur < F.length ? F[cur] : null;
    final nOk = F.where((x) => x.etat == 'ok').length, tous = F.isNotEmpty && nOk == F.length;
    final ref = F.lastWhere((x) => x.etat == 'ok', orElse: () => _Fic('', '', '', {}));
    final totalOk = F.fold<int>(0, (a, x) => a + (x.etat == 'ok' ? x.srv!['total'] as int : 0));
    final enCours = f != null && f.etat != 'ok' && f.pret && f.erreur == null ? (_prix(f) * 100).round() : 0;
    final corps = <Widget>[];
    if (_modif != null) corps.add(const BandeauModif());
    if (F.isEmpty) {
      corps.addAll([
        Row(children: [
          Transform(transform: Matrix4.skewX(-0.3), child: Container(width: 6, height: 24, color: kV)),
          const SizedBox(width: 10),
          Flexible(child: Text(_aff ? 'Imprimer mes affiches' : 'Imprimer mes plans', style: titre(22))),
        ]),
        const SizedBox(height: 6),
        _s('Déposez un ou plusieurs fichiers (PDF ou images). Chaque fichier a ses propres réglages.'),
        const SizedBox(height: 14),
        GestureDetector(
          onTap: _choisir,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 16),
            decoration: BoxDecoration(color: const Color(0xFFFAFDF7), borderRadius: BorderRadius.circular(18), border: Border.all(color: const Color(0xFFB9C4B4), width: 2.5)),
            child: Column(children: [
              const Icon(Icons.upload_file_outlined, size: 34),
              const SizedBox(height: 8),
              Text('Choisir mes fichiers', style: titre(19)),
              const SizedBox(height: 4),
              Text('PDF, JPEG ou PNG · 200 Mo maximum par fichier · plusieurs fichiers possibles', textAlign: TextAlign.center, style: texte(13, c: kG)),
            ]),
          ),
        ),
      ]);
    } else {
      corps.add(_bande());
      corps.add(const SizedBox(height: 12));
      if (f != null && f.etat != 'ok' && f.pret && f.erreur == null && !tous) corps.addAll([_etapes(f), const SizedBox(height: 12)]);
      if (tous) {
        corps.add(Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
          decoration: BoxDecoration(color: kD, borderRadius: BorderRadius.circular(14)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('✓ ${F.length > 1 ? 'Tous les fichiers sont validés.' : 'Votre fichier est validé.'}', style: texte(14, c: _vertF, w: FontWeight.w700)),
            const SizedBox(height: 6),
            for (final x in F)
              Container(
                padding: const EdgeInsets.symmetric(vertical: 9),
                decoration: const BoxDecoration(border: Border(top: BorderSide(color: Color(0xFFDCEBCF)))),
                child: Row(children: [Expanded(child: Text('${x.nom} · ${x.srv!['detail']}', style: texte(13.5))), const SizedBox(width: 8), Text(euros(x.srv!['total'] as int), style: titre(14.5))]),
              ),
          ]),
        ));
        corps.add(Padding(padding: const EdgeInsets.only(top: 12), child: _s('Touchez un fichier en haut pour modifier ses réglages.')));
      } else if (nOk > 0 && f != null && f.etat != 'ok') {
        // 23/12 : plus d'erreur rouge après un fichier validé ; on indique le fichier à régler maintenant
        final reste = F.where((x) => x.etat != 'ok' && !identical(x, f)).length;
        corps.add(_suite('${ref.nom} validé ✓', 'Fichier ${F.indexOf(f) + 1} sur ${F.length} : ${f.nom}', reste == 0 ? 'C’est le dernier, ensuite le panier.' : 'Encore ${pl(reste, 'fichier')} ensuite.'));
      }
      if (f != null && f.etat == 'ok' && !tous) {
        corps.addAll([
          Text(f.nom, style: texte(12.5, c: kG, w: FontWeight.w700)),
          const SizedBox(height: 4),
          Text('Fichier validé ✓', style: titre(19)),
          const SizedBox(height: 6),
          _s('${f.srv!['detail']} · ${euros(f.srv!['total'] as int)} TTC'),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(child: _bouton('Modifier les réglages', () => setState(() {
                  f.etat = 'cur';
                  f.srv = null;
                  f.etape = 1;
                }))),
            const SizedBox(width: 10),
            Expanded(child: _bouton('Retirer ce fichier', _retirer)),
          ]),
        ]);
      } else if (f != null && f.etat != 'ok') {
        final q = _question(f);
        if (ref.nom.isNotEmpty && f.etape < _ap && f.pret && f.erreur == null) {
          corps.add(GestureDetector(
            onTap: () => setState(() => _copier(ref, f)),
            child: Container(
              width: double.infinity, margin: const EdgeInsets.only(bottom: 12), padding: const EdgeInsets.fromLTRB(13, 9, 13, 9),
              decoration: BoxDecoration(color: const Color(0xFFF6FFF0), borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFF79C043), width: 1.5)),
              child: Text.rich(TextSpan(children: [TextSpan(text: '⇄ Mêmes réglages que ${ref.nom} ', style: texte(13.5, w: FontWeight.w700)), TextSpan(text: 'puis seulement ${_pos(f, 2) > 0 ? 'le choix des pages et ' : ''}l’aperçu', style: texte(12, c: kG))])),
            ),
          ));
        }
        corps.addAll([
          if (f.pret && f.erreur == null) barreEtapes(_pos(f), _seq(f).length, f.nom),
          const SizedBox(height: 4),
          Text(q.$1, style: titre(19)),
          const SizedBox(height: 10),
          ...q.$2,
        ]);
      }
      if (err != null) corps.add(Padding(padding: const EdgeInsets.only(top: 10), child: Text(err!, style: texte(13.5, c: const Color(0xFFB3261E), w: FontWeight.w700))));
    }

    // Barre du bas : « Question suivante », « Valider ce fichier », puis « Ajouter au panier »
    Widget? bas;
    if (F.isEmpty) {
      bas = null;
    } else if (tous) {
      bas = _bas(null, '${_modif != null ? 'Enregistrer dans le panier' : (_modif != null ? 'Enregistrer dans le panier' : 'Ajouter au panier')} · ${euros(totalOk)}', _auPanier, null, info: 'Total ${euros(totalOk)} TTC');
    } else if (f != null && f.etat == 'ok') {
      final j = F.indexWhere((x) => x.etat != 'ok');
      bas = _bas(null, 'Régler ${F[j].nom}', () => setState(() => cur = j), null);
    } else if (f != null) {
      final ok = f.pret && f.erreur == null, p = _pos(f), sq = _seq(f);
      const nomsQ = {2: 'pages', 3: 'bord', 4: 'orientation', 5: 'exemplaires', _ap: 'aperçu'};
      final lab = envoi ? 'Envoi du fichier…' : f.etape == _ap ? 'Valider ce fichier' : p < sq.length ? 'Question suivante : ${nomsQ[sq[p]]}' : 'Suivant';
      final tot = totalOk + enCours, n = f.choisies.length;
      bas = _bas(
        !ok || p <= 1 ? Icons.delete_outline : Icons.arrow_back,
        lab,
        ok && !envoi ? () => _suivant(f) : null,
        envoi ? null : (!ok || p <= 1 ? _retirer : () => setState(() {
              f.etape = sq[p - 2];
              err = null;
            })),
        info: f.etape == _ap
            ? '${pl(n * (f.c['qte'] as int), _aff ? 'affiche' : 'page')} ${_nomTaille(f.c)} · ${_eur(_prix(f))} TTC'
            : 'Total ${euros(tot)} TTC${f.etape == 1 && n > 1 ? ' · prix pour ${pl(n, 'page')} × ${pl(f.c['qte'] as int, 'exemplaire')}' : ''}',
      );
    }
    return PopScope(
      canPop: f == null || f.etat == 'ok' || _pos(f) <= 1 || !f.pret || f.erreur != null,
      onPopInvokedWithResult: (pop, _) {
        if (!pop && f != null && _pos(f) > 1) setState(() => f.etape = _seq(f)[_pos(f) - 2]);
      },
      child: Scaffold(
        backgroundColor: const Color(0xFFF4F6F2),
        body: Column(children: [
          EnteteM(_aff ? 'Affiches' : 'Plans', _sous, ligne: true),
          Expanded(child: ListView(controller: _defil, padding: const EdgeInsets.fromLTRB(16, 12, 16, 20), children: corps)),
        ]),
        bottomNavigationBar: bas,
      ),
    );
  }

  /// Puces des étapes (contour noir = en cours, vert = déjà répondue) ; on touche une étape déjà vue pour y revenir
  Widget _etapes(_Fic f) {
    const noms = {1: 'Taille', 2: 'Pages', 3: 'Bord', 4: 'Orientation', 5: 'Exemplaires', _ap: 'Aperçu'};
    final sq = _seq(f), p = _pos(f);
    return SizedBox(
      height: 32,
      child: ListView(scrollDirection: Axis.horizontal, children: [
        for (var j = 0; j < sq.length; j++)
          GestureDetector(
            onTap: j + 1 <= f.max ? () => setState(() {
                  f.etape = sq[j];
                  err = null;
                }) : null,
            child: Container(
              margin: const EdgeInsets.only(right: 6),
              padding: const EdgeInsets.symmetric(horizontal: 11),
              alignment: Alignment.center,
              decoration: BoxDecoration(color: j + 1 == p ? kN : j + 1 <= f.max ? kD : const Color(0xFFE6EAE1), borderRadius: BorderRadius.circular(99)),
              child: Text(j + 1 < p && p - j > 2 ? '${j + 1} ✓' : '${j + 1} · ${noms[sq[j]]}${j + 1 < p ? ' ✓' : ''}', style: texte(12, c: j + 1 == p ? kV : j + 1 <= f.max ? _vertF : kG, w: FontWeight.w700)),
            ),
          ),
      ]),
    );
  }

  Widget _suite(String fait, String maintenant, String apres) => Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: kV, width: 2)),
        child: Row(children: [
          Container(width: 28, height: 28, alignment: Alignment.center, decoration: const BoxDecoration(shape: BoxShape.circle, color: kN), child: const Icon(Icons.arrow_forward_rounded, size: 16, color: kV)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(fait, style: texte(12, c: kG, w: FontWeight.w600), maxLines: 1, overflow: TextOverflow.ellipsis),
              Text(maintenant, style: titre(14.5), maxLines: 2, overflow: TextOverflow.ellipsis),
              Text(apres, style: texte(12, c: kG)),
            ]),
          ),
        ]),
      );

  Widget _bouton(String t, VoidCallback? onTap) => GestureDetector(
        onTap: onTap,
        child: Container(height: 46, alignment: Alignment.center, decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: kN, width: 1.5)), child: Text(t, style: titre(14.5))),
      );

  Widget _bas(IconData? icone, String label, VoidCallback? onTap, VoidCallback? retour, {String? info}) => Container(
        color: Colors.white,
        padding: EdgeInsets.fromLTRB(16, 10, 16, 12 + MediaQuery.of(context).padding.bottom),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (info != null) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(info, textAlign: TextAlign.center, style: texte(12.5, c: kG, w: FontWeight.w600))),
          Row(children: [
            if (icone != null) ...[
              GestureDetector(onTap: retour, child: Container(width: 54, height: 54, decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: kN, width: 1.5)), child: Icon(icone, color: kN))),
              const SizedBox(width: 10),
            ],
            Expanded(
              child: GestureDetector(
                onTap: onTap,
                child: Container(height: 54, alignment: Alignment.center, padding: const EdgeInsets.symmetric(horizontal: 8), decoration: BoxDecoration(color: onTap == null ? const Color(0xFFC9F3A6) : kV, borderRadius: BorderRadius.circular(14)), child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: titre(16, c: onTap == null ? const Color(0xFF6E8A5A) : kN))),
              ),
            ),
          ]),
        ]),
      );
}

/// La feuille telle qu'elle sera imprimée : sans bord (pointillés rouges à 5 mm du bord) ou avec un bord blanc de 5 mm
class _Feuille extends CustomPainter {
  final ui.Image? im;
  final (double, double)? tailleMm; // taille réelle d'une page PDF
  final double largeurMm;
  final bool sb, reelle;
  _Feuille(this.im, this.tailleMm, this.largeurMm, this.sb, this.reelle);
  @override
  void paint(Canvas cv, Size s) {
    final px = s.width / largeurMm, m = sb ? 0.0 : 5 * px;
    cv.drawRect(Offset.zero & s, Paint()..color = Colors.white);
    final z = Rect.fromLTWH(m, m, s.width - 2 * m, s.height - 2 * m);
    if (im != null) {
      final iw = im!.width.toDouble(), ih = im!.height.toDouble();
      var sc = reelle && tailleMm != null ? math.min(px * tailleMm!.$1 / iw, px * tailleMm!.$2 / ih) : sb ? math.max(z.width / iw, z.height / ih) : math.min(z.width / iw, z.height / ih);
      if (sb && !reelle && ((iw / ih) - (z.width / z.height)).abs() > 0.08) sc = math.min(z.width / iw, z.height / ih); // proportions trop différentes : on ajuste sans couper
      final dw = iw * sc, dh = ih * sc;
      cv.save();
      cv.clipRect(z);
      cv.drawImageRect(im!, Rect.fromLTWH(0, 0, iw, ih), Rect.fromLTWH(z.left + (z.width - dw) / 2, z.top + (z.height - dh) / 2, dw, dh), Paint()..filterQuality = FilterQuality.medium);
      cv.restore();
    }
    final p = Paint()
      ..color = sb ? const Color(0xFFE5322D) : const Color(0xFF9AA394)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final r = sb ? Rect.fromLTWH(5 * px, 5 * px, s.width - 10 * px, s.height - 10 * px) : z;
    void tiret(Offset a, Offset b) {
      final d = (b - a).distance, u = (b - a) / d;
      for (var x = 0.0; x < d; x += 9) {
        cv.drawLine(a + u * x, a + u * math.min(x + 5, d), p);
      }
    }
    tiret(r.topLeft, r.topRight);
    tiret(r.topRight, r.bottomRight);
    tiret(r.bottomRight, r.bottomLeft);
    tiret(r.bottomLeft, r.topLeft);
    cv.drawRect((Offset.zero & s).deflate(0.5), Paint()
      ..color = const Color(0x1F000000)
      ..style = PaintingStyle.stroke);
  }

  @override
  bool shouldRepaint(covariant _Feuille o) => true;
}
