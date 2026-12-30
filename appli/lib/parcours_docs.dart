import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:printing/printing.dart';
import 'tutoriel.dart';
import 'hivernage.dart';
import 'theme.dart';
import 'reprise.dart';
import 'etat.dart';
import 'api.dart';
import 'commun.dart';
import 'visuels.dart';
import 'fichiers.dart';

const _orange = Color(0xFFFF8A00), _orangeF = Color(0xFFD96F00);

/// Impression de documents : nouveau parcours (maquettes AA et AB, validées le 21/12/2026), le même que sur le site.
/// Les fichiers restent en miniatures en haut (gris au dépôt, contour noir = en cours, vert = validé,
/// rouge = reste à régler dès qu'un fichier est validé). Une question par écran :
/// couleur · pages à imprimer (PDF de plusieurs pages seulement, maquette AC) · taille · papier · recto / verso ·
/// orientation et mise en page · exemplaires · finitions · aperçu avec les marges et la vérification du fichier.
/// f.etape garde le code de la question (1 couleur, 2 taille, 3 papier, 4 recto / verso, 5 mise en page, 6 exemplaires,
/// 7 pages, 8 finitions, 9 aperçu) ; l'ordre affiché vient de _seq.
/// « Valider ce fichier » crée le dossier sur le serveur (prix exact de la Gestion) ; quand tous les fichiers sont verts,
/// ils partent ensemble au panier. Les prix affichés viennent des mêmes produits de la Gestion que le site (/api/produits-v2).

const _ap = 9; // code de la dernière étape : l'aperçu
const _nomEtape = {1: 'Couleur', 7: 'Pages', 2: 'Taille', 3: 'Papier', 4: 'Recto verso', 5: 'Mise en page', 6: 'Quantité', 8: 'Finitions', 9: 'Aperçu'};
List<int> _seq(_Fic f) => [1, if (f.type == 'pdf' && f.total > 1) 7, 2, 3, 4, 5, 6, 8, _ap];
int _pos(_Fic f, [int? code]) => _seq(f).indexOf(code ?? f.etape) + 1;
const _rouge = Color(0xFFE5322D);
const _vertF = Color(0xFF2E6B00);
const _bord = Color(0xFFDFE4DB);
const _papN = <String, List<String>>{
  '80g': ['80 g', 'courant'], '80g_recycle': ['80 g recyclé', 'courant'], '90g': ['90 g', 'plus blanc'], '100g': ['100 g', 'un peu plus épais'], '120g': ['120 g', 'épais'],
  'gloss_135g': ['Gloss 135 g', 'brillant'], '160g': ['160 g', 'très épais'], '200g': ['200 g', 'cartonné léger'], '250g': ['250 g', 'cartonné'], '300g': ['300 g', 'cartonné fort'],
};
/// Maquette AM : papiers ajoutés dans la Gestion (nom affiché, ex. « 120 g ivoire »)
final _papGestion = <String, String>{};
String _papNom(String k) {
  final n = _papGestion[k];
  if (n != null && (_papN[k] == null || !n.endsWith(' blanc'))) return n;
  return (_papN[k] ?? [k.replaceAll(RegExp(r'g$'), ' g')])[0];
}
const _formats = [('a5', 'A5', '14,8 × 21', 148.0, 210.0), ('a4', 'A4', '21 × 29,7', 210.0, 297.0), ('a3', 'A3', '29,7 × 42', 297.0, 420.0)];
// Finitions : mêmes tarifs que le serveur (assets/tarifs.js : PLASTIF, RELIURE, couverture rigide)
const _plastif = {'a5': 0.90, 'a4': 0.90, 'a3': 1.80};
const _reliure = [(50, 1.70), (100, 2.40), (200, 3.80), (1 << 30, 4.20)];
const _couv = 0.35;
double _r2(double v) => (v * 100).round() / 100;
String _eur(double v) => '${_r2(v).toStringAsFixed(2).replaceAll('.', ',')} €';

/// Tarifs « impression » et « grammage » de la Gestion (mêmes règles que gestion-impression.js du site)
class _Tables {
  final Map<String, List<(int, double, String)>> tab = {}; // 'NB|A4A5' → [(palier mini, prix TTC, réf)]
  final Map<String, Map<String, (double, String)>> gram = {'A4A5': {}, 'A3': {}};
  List<String> pap5 = [], pap3 = [];
  bool dispo = false, f3 = false;
  static _Tables? _lu;
  static Future<_Tables> charger() async {
    if (_lu != null) return _lu!;
    final t = _Tables();
    final r = await Api.get('/api/produits-v2');
    final P = r.ok && r.m['produits'] is List ? r.m['produits'] as List : const [];
    const cle = {'80': '80g', '80R': '80g_recycle', 'G135': 'gloss_135g'};
    double prixDe(Map p) {
      final pr = p['promo'];
      final ttc = (p['ttc'] as num).toDouble();
      return pr is Map && pr['ttc'] is num && (pr['ttc'] as num) < ttc ? (pr['ttc'] as num).toDouble() : ttc;
    }
    for (final p in P) {
      if (p is! Map || p['actif'] == false || p['actifAppli'] == false || p['ttc'] is! num) continue;
      if (p['famille'] == 'impression' && p['palier'] is Map && (p['ttc'] as num) > 0) {
        final mini = (((p['palier'] as Map)['min'] as num?) ?? 1).toInt();
        (t.tab['${p['couleur']}|${p['format']}'] ??= []).add((mini, prixDe(p), '${p['ref'] ?? ''}'));
      }
      if (p['famille'] == 'grammage' && p['grammage'] != null && (p['format'] == 'A4A5' || p['format'] == 'A3') && (p['pour'] is! List || (p['pour'] as List).contains('documents'))) {
        final k = cle['${p['grammage']}'] ?? '${p['grammage']}g';
        t.gram[p['format']]![k] = (prixDe(p), '${p['ref'] ?? ''}');
        if (p['nomPapier'] is String) _papGestion[k] = p['nomPapier'] as String;
      }
    }
    for (final l in t.tab.values) {
      l.sort((a, b) => a.$1.compareTo(b.$1));
    }
    List<String> ordre(String f) => t.gram[f]!.keys.toList()..sort((a, b) => t.gram[f]![a]!.$1.compareTo(t.gram[f]![b]!.$1) != 0 ? t.gram[f]![a]!.$1.compareTo(t.gram[f]![b]!.$1) : a.compareTo(b));
    t.pap5 = ordre('A4A5');
    t.pap3 = ordre('A3');
    t.dispo = t.tab['NB|A4A5'] != null && t.tab['CO|A4A5'] != null && t.pap5.isNotEmpty;
    t.f3 = t.tab['NB|A3'] != null && t.tab['CO|A3'] != null && t.pap3.isNotEmpty;
    if (r.ok) _lu = t;
    return t;
  }

  double palier(String k, int n) {
    final l = tab[k] ?? const [];
    var p = l.isEmpty ? 0.0 : l.first.$2;
    for (final x in l) {
      if (n >= x.$1) p = x.$2;
    }
    return p;
  }

  List<String> papiers(String format) => format == 'a3' ? pap3 : pap5;
}

class _Fic {
  final String chemin, nom, type; // pdf | img | word
  int total = 0;
  final coul = <bool>[], vides = <int>{};
  final tailles = <(double, double)>[];
  final vign = <ui.Image>[];
  ui.Image? image; // image entière (fichier image)
  int pxW = 0, pxH = 0;
  bool pret = false;
  String? erreur, detecte;
  String etat = 'att'; // att | cur | ok | ko
  int etape = 1, max = 1, vu = 0;
  Map<String, dynamic>? srv; // {id, total, detail}
  Map<String, dynamic> c;
  _Fic(this.chemin, this.nom, this.type, this.c);
  Set<int> get ret => c['ret'] as Set<int>;
  List<int> get choisies => [for (var i = 1; i <= total; i++) if (!ret.contains(i)) i];
}

class ParcoursDocs extends StatefulWidget {
  const ParcoursDocs({super.key});
  @override
  State<ParcoursDocs> createState() => _ParcoursDocsState();
}

class _ParcoursDocsState extends State<ParcoursDocs> {
  String? _modif; // maquette AR : ligne du panier en cours de modification
  _Tables? T;
  final F = <_Fic>[];
  int cur = -1;
  bool envoi = false;
  String? err;
  final _apercus = <String, Future<ui.Image?>>{};

  /// Maquette AR : « Modifier » depuis le panier, les fichiers et les choix du client sont repris
  Future<void> _reprendre() async {
    final r = Reprise.prendre();
    if (r == null) return;
    _modif = r.id;
    await Reprise.attendre(() => !mounted || T != null);
    if (!mounted) return;
    final x = r.spec;
    final an = <Future<void>>[];
    for (final (ch, nom) in r.fichiers) {
      final y = _Fic(ch, nom, nom.toLowerCase().endsWith('.pdf') ? 'pdf' : RegExp(r'\.(docx?|odt)$').hasMatch(nom.toLowerCase()) ? 'word' : 'img', _defaut());
      F.add(y);
      an.add(_analyser(y));
    }
    setState(() => cur = F.isEmpty ? -1 : 0);
    await Future.wait(an);
    if (!mounted) return;
    for (final f in F) {
      if (f.erreur != null) continue;
      final c = f.c;
      for (final k in ['format', 'papier', 'orient', 'echelle', 'rtype']) {
        if (x[k] != null && '${x[k]}'.isNotEmpty) c[k] = '${x[k]}';
      }
      c['couleur'] = x['mode'] == 'mixte' ? 'tel' : x['mode'] == 'couleur' ? 'couleur' : 'nb';
      c['recto'] = x['recto'] == 'recto_verso' ? 'recto_verso' : 'recto';
      c['qte'] = math.max(1, ((x['qte'] as num?)?.toInt() ?? 1));
      c['parFeuille'] = ((x['parFeuille'] as num?)?.toInt() ?? 1);
      c['plastif'] = x['plastif'] == true;
      c['reliure'] = x['reliure'] == true;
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
    _Tables.charger().then((t) {
      if (!mounted) return;
      if (!t.dispo) {
        // Tarifs de la Gestion indisponibles : on garde l'ancien écran « Mes fichiers »
        Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => MesFichiers(ProdImpression('documents'))));
        return;
      }
      setState(() => T = t);
    });
  }

  // ---------------------------------------------------------------- fichiers et analyse
  Map<String, dynamic> _defaut() => {
        'couleur': 'tel', 'format': 'a4', 'papier': T!.pap5.contains('80g') ? '80g' : T!.pap5.first, 'recto': 'recto', 'orient': 'auto', 'parFeuille': 1, 'echelle': 'adaptee', 'qte': 1,
        'ret': <int>{}, 'plastif': false, 'reliure': false, 'rtype': 'classique',
      };

  Future<void> _choisir() async {
    final r = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: const ['pdf', 'jpg', 'jpeg', 'png', 'doc', 'docx', 'odt'], allowMultiple: true);
    if (r == null || !mounted) return;
    final n = F.length;
    for (final f in r.files) {
      if (f.path == null) continue;
      final low = f.name.toLowerCase();
      final t = low.endsWith('.pdf') ? 'pdf' : RegExp(r'\.(docx?|odt)$').hasMatch(low) ? 'word' : 'img';
      final x = _Fic(f.path!, f.name, t, _defaut());
      F.add(x);
      _analyser(x);
    }
    if (F.length == n) return;
    setState(() {
      if (cur < 0 || F[cur].etat == 'ok') cur = n;
    });
  }

  /// Une page est « couleur » dès qu'elle contient de la couleur ; « presque vide » si presque rien n'y est imprimé
  (bool, bool) _mesurer(Uint8List px) {
    var n = 0, enc = 0;
    final tot = px.length ~/ 4;
    for (var i = 0; i + 3 < px.length; i += 4) {
      final a = px[i + 3] / 255.0;
      final r = 255 - (255 - px[i]) * a, g = 255 - (255 - px[i + 1]) * a, b = 255 - (255 - px[i + 2]) * a;
      final mx = math.max(r, math.max(g, b)), mn = math.min(r, math.min(g, b));
      if (mx - mn > 40) n++;
      if (mn < 235) enc++;
    }
    return (n / tot > 0.002, enc / tot < 0.003);
  }

  Future<void> _analyser(_Fic f) async {
    try {
      final o = await File(f.chemin).length();
      if (o > 100 * 1024 * 1024) throw Exception('« ${f.nom} » dépasse 100 Mo : envoyez-nous un fichier plus léger.');
      if (f.type == 'pdf') {
        final octets = await File(f.chemin).readAsBytes();
        const dpi = 20.0;
        await for (final pg in Printing.raster(octets, dpi: dpi)) {
          final m = _mesurer(pg.pixels);
          f.coul.add(m.$1);
          f.total++;
          if (m.$2) f.vides.add(f.total);
          f.tailles.add((pg.width * 25.4 / dpi, pg.height * 25.4 / dpi));
          f.vign.add(await pg.toImage());
          if (f.total == 1 || f.total % 6 == 0) _maj();
        }
        if (f.total == 0) throw Exception('Impossible de lire « ${f.nom} ». Vérifiez le fichier.');
        if (f.total == 1) f.vides.clear();
      } else if (f.type == 'img') {
        final octets = await File(f.chemin).readAsBytes();
        final d = await ui.ImageDescriptor.encoded(await ui.ImmutableBuffer.fromUint8List(octets));
        f.pxW = d.width;
        f.pxH = d.height;
        final petit = (await (await ui.instantiateImageCodec(octets, targetWidth: 110)).getNextFrame()).image;
        final bd = await petit.toByteData(format: ui.ImageByteFormat.rawRgba);
        final m = _mesurer(bd!.buffer.asUint8List());
        f.coul.add(m.$1);
        f.vign.add(petit);
        f.image = (await (await ui.instantiateImageCodec(octets, targetWidth: math.min(1000, d.width))).getNextFrame()).image;
        f.tailles.add((f.pxW * 25.4 / 150, f.pxH * 25.4 / 150));
        f.total = 1;
        f.c['couleur'] = m.$1 ? 'couleur' : 'nb';
      } else {
        f.c['couleur'] = 'nb';
      }
      // Taille détectée (première page) : A5, A4 ou A3, dans un sens ou dans l'autre, à 6 mm près
      if (f.type == 'pdf' && f.tailles.isNotEmpty) {
        final t0 = f.tailles.first;
        for (final x in _formats) {
          if (x.$1 == 'a3' && !T!.f3) continue;
          if (((t0.$1 - x.$4).abs() < 6 && (t0.$2 - x.$5).abs() < 6) || ((t0.$1 - x.$5).abs() < 6 && (t0.$2 - x.$4).abs() < 6)) f.detecte = x.$1;
        }
        if (f.detecte != null) {
          f.c['format'] = f.detecte == 'a3' && Hivernage.i.actif ? 'a4' : f.detecte; // maquette AP : pas d'A3 pendant l'hivernage
          final ps = T!.papiers(f.detecte!);
          if (!ps.contains(f.c['papier'])) f.c['papier'] = ps.contains('80g') ? '80g' : ps.first;
        }
      }
      if (f.vides.length < f.total) f.ret.addAll(f.vides); // pages presque vides : décochées d'office (le client peut les remettre)
    } catch (e) {
      f.erreur = e is Exception ? e.toString().replaceFirst('Exception: ', '') : 'Impossible de lire « ${f.nom} ». Vérifiez le fichier.';
    }
    f.pret = true;
    _maj();
  }

  void _maj() {
    if (mounted) setState(() {});
  }

  // ---------------------------------------------------------------- prix (mêmes calculs que le serveur)
  String _mode(_Fic f, [String? couleur]) {
    couleur ??= f.c['couleur'] as String;
    if (couleur != 'tel') return couleur;
    final n = f.coul.where((x) => x).length;
    return n == 0 ? 'nb' : n == f.coul.length ? 'couleur' : 'mixte';
  }

  List<List<int>> _faces(_Fic f, [int? k]) {
    k ??= f.c['parFeuille'] as int;
    final idx = f.type == 'pdf' ? f.choisies : [1];
    return [for (var i = 0; i < idx.length; i += k) idx.sublist(i, math.min(i + k, idx.length))];
  }

  ({double tot, int feuilles, int nb, int co, double plast, double puPl, double rel, double puRel, bool okRel, double couv}) _prix(_Fic f, [Map<String, dynamic>? x]) {
    final c = {...f.c, ...?x};
    final mode = _mode(f, c['couleur'] as String);
    final fs = _faces(f, c['parFeuille'] as int);
    final co = fs.where((g) => g.any((n) => mode == 'couleur' || (mode == 'mixte' && n - 1 < f.coul.length && f.coul[n - 1]))).length, nb = fs.length - co;
    final a3 = c['format'] == 'a3', q = c['qte'] as int, fmt = a3 ? 'A3' : 'A4A5';
    final feu = q * (c['recto'] == 'recto_verso' ? (fs.length / 2).ceil() : fs.length);
    var tot = 0.0;
    if (nb > 0) tot += _r2(nb * q * T!.palier('NB|$fmt', nb * q));
    if (co > 0) tot += _r2(co * q * T!.palier('CO|$fmt', co * q));
    final sp = T!.gram[fmt]![c['papier']]?.$1 ?? 0;
    if (sp > 0) tot += _r2(feu * sp);
    final pages = f.type == 'pdf' ? f.choisies.length : 1;
    final puPl = _plastif[c['format']] ?? 0;
    final okRel = !a3 && pages <= _reliure.last.$1;
    final puRel = _reliure.firstWhere((r) => pages <= r.$1).$2;
    final plast = c['plastif'] == true ? _r2(feu * puPl) : 0.0;
    final rel = c['reliure'] == true && okRel ? _r2(q * puRel) : 0.0;
    final couv = c['reliure'] == true && okRel && c['rtype'] == 'classique' ? _r2(q * _couv) : 0.0;
    tot += plast + rel + couv;
    return (tot: _r2(tot), feuilles: feu, nb: nb, co: co, plast: plast, puPl: puPl, rel: rel, puRel: puRel, okRel: okRel, couv: couv);
  }

  String _nomFin(Map<String, dynamic> c) {
    final a = [if (c['plastif'] == true) 'plastification', if (c['reliure'] == true && c['format'] != 'a3') 'spirale ${c['rtype'] == 'classique' ? 'classique' : 'transparente'}'];
    return a.isEmpty ? 'aucune' : a.join(' + ');
  }

  String _plage(_Fic f) {
    final a = f.choisies, r = <String>[];
    int? d, p;
    for (final x in a) {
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
    final ret = vers.ret;
    vers.c = {...de.c, 'ret': ret};
    final ps = T!.papiers(vers.c['format']);
    if (!ps.contains(vers.c['papier'])) vers.c['papier'] = ps.first;
    if (vers.type == 'img' && vers.c['couleur'] == 'tel') vers.c['couleur'] = vers.coul.isNotEmpty && vers.coul.first ? 'couleur' : 'nb';
    vers.etape = _pos(vers, 7) > 0 ? 7 : _ap;
    vers.max = _seq(vers).length;
  }

  void _haut() => _defil.hasClients ? _defil.animateTo(0, duration: const Duration(milliseconds: 250), curve: Curves.easeOut) : null;
  final _defil = ScrollController();

  // ---------------------------------------------------------------- envoi
  Future<void> _valider(_Fic f) async {
    final c = f.c, mode = _mode(f);
    final pc = [for (var i = 0; i < f.coul.length; i++) if (f.coul[i]) i + 1];
    final ligne = {
      'nature': 'doc', 'format': c['format'], 'papier': c['papier'], 'mode': mode, 'pagesCouleur': pc, 'plage': f.ret.isNotEmpty ? _plage(f) : '', 'recto': c['recto'], 'qte': c['qte'],
      'orient': c['orient'], 'echelle': c['echelle'], 'parFeuille': c['parFeuille'], 'plastif': c['plastif'] == true, 'reliure': c['reliure'] == true && c['format'] != 'a3', 'rtype': c['rtype'],
    };
    final r = await Api.envoyer('/api/commande-v2/creer', {'lignes': jsonEncode([ligne]), 'panierId': await Api.panierId(), 'canal': 'appli'}, f.chemin, f.nom);
    if (!r.ok || r.m['id'] == null) throw Exception(r.erreur);
    final P = _prix(f);
    final fin = _nomFin(c);
    final d = '${(c['format'] as String).toUpperCase()} · ${_papNom(c['papier'])} · ${c['recto'] == 'recto' ? 'recto' : 'recto verso'}${(c['parFeuille'] as int) > 1 ? ' · ${c['parFeuille']} pages par feuille' : ''} · ${mode == 'nb' ? 'noir et blanc' : mode == 'couleur' ? 'couleur' : 'noir et blanc et couleur'}${fin != 'aucune' ? ' · $fin' : ''} · ${pl(c['qte'] as int, 'exemplaire')}';
    f.srv = {'id': r.m['id'].toString(), 'total': r.m['total'] != null ? centimes(r.m['total']) : (P.tot * 100).round(), 'detail': d};
    f.etat = 'ok';
  }

  Future<void> _suivant(_Fic f) async {
    if (f.etape != _ap) {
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
      etat.ajouter(Ligne('Impression de documents', '${f.nom} · ${f.srv!['detail']}', 'assets/img/documents.jpg', f.srv!['total'] as int, id: f.srv!['id'] as String, qte: 1));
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

  // ---------------------------------------------------------------- éléments d'affichage
  Widget _mini(_Fic f, int i) {
    final (lab, coul) = switch (f.etat) {
      'ok' => ('validé', _vertF),
      'ko' => ('à faire', kG),
      'cur' => ('en cours', _orangeF),
      _ => (f.erreur != null ? 'illisible' : f.type == 'word' || f.total > 0 ? 'à faire' : 'lecture…', kG),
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
              child: f.vign.isNotEmpty ? RawImage(image: f.vign.first, fit: BoxFit.contain) : Text(f.type == 'word' ? 'W' : '…', style: titre(20, c: const Color(0xFF2B5797))),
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
          if (F.length > 1 && cur >= 0 && F[cur].etat != 'ok' && F[cur].pret && F[cur].erreur == null)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 6, 4, 2),
              child: GestureDetector(
                onTap: () => setState(() {
                  for (final x in F) {
                    if (x != F[cur] && x.etat != 'ok' && x.pret && x.erreur == null) _copier(F[cur], x);
                  }
                }),
                child: Text('Mêmes réglages pour tous', style: texte(12.5, w: FontWeight.w700).copyWith(decoration: TextDecoration.underline, decorationColor: kV, decorationThickness: 3)),
              ),
            ),
        ]),
      );

  Widget _opt(bool on, String t, String? s, String? px, VoidCallback onTap, {bool carre = false, bool off = false}) => GestureDetector(
        onTap: off ? null : onTap,
        child: Opacity(
          opacity: off ? 0.5 : 1,
          child: Container(
            margin: const EdgeInsets.only(top: 9),
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: on ? kN : _bord, width: on ? 2 : 1.5), boxShadow: on ? const [BoxShadow(color: kV, spreadRadius: 3)] : null),
            child: Row(children: [
              Container(
                width: 20, height: 20,
                alignment: Alignment.center,
                decoration: carre
                    ? BoxDecoration(color: on ? kN : Colors.white, borderRadius: BorderRadius.circular(5), border: on ? null : Border.all(color: const Color(0xFF9AA394), width: 2))
                    : BoxDecoration(shape: BoxShape.circle, border: Border.all(color: on ? kN : const Color(0xFF9AA394), width: on ? 6 : 2)),
                child: carre && on ? const Icon(Icons.check, size: 15, color: kV) : null,
              ),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(t, style: titre(14.5)), if (s != null) Text(s, style: texte(12.5, c: kG))])),
              if (px != null) ...[const SizedBox(width: 8), Text(px, style: titre(14.5))],
            ]),
          ),
        ),
      );

  Widget _puces(List<(String, String, String?)> l, String v, ValueChanged<String> onTap, {Set<String> off = const {}}) => Wrap(spacing: 8, runSpacing: 8, children: [
        for (final x in l)
          GestureDetector(
            onTap: off.contains(x.$1) ? null : () => onTap(x.$1),
            child: Opacity(opacity: off.contains(x.$1) ? .45 : 1, child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: x.$1 == v ? kN : const Color(0xFFCFD6CA), width: x.$1 == v ? 2 : 1.5), boxShadow: x.$1 == v ? const [BoxShadow(color: kV, spreadRadius: 3)] : null),
              child: Column(mainAxisSize: MainAxisSize.min, children: [Text(x.$2, style: texte(14, w: FontWeight.w700)), if (x.$3 != null) Text(x.$3!, style: texte(11, c: kG))]),
            )),
          ),
      ]);

  // Maquette 2.2-C : pastilles « X pages au total · X en couleur (p. …) · X en noir et blanc » (une pastille à 0 ne s'affiche pas)
  Widget _pastilles(_Fic f) {
    final pc = [for (var i = 0; i < f.coul.length; i++) if (f.coul[i]) i + 1];
    final nC = pc.length, nN = f.total - nC;
    Widget p(Widget? pt, String t, [String s = '']) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(99), border: Border.all(color: _bord, width: 1.5)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (pt != null) ...[pt, const SizedBox(width: 6)],
            Text(t, style: texte(12.5, w: FontWeight.w700)),
            if (s.isNotEmpty) Text('  $s', style: texte(11.5, c: kG)),
          ]),
        );
    const arc = DecoratedBox(decoration: BoxDecoration(shape: BoxShape.circle, gradient: SweepGradient(colors: [Color(0xFFE53935), Color(0xFFFDD835), Color(0xFF43A047), Color(0xFF1E88E5), Color(0xFFE53935)])), child: SizedBox(width: 10, height: 10));
    const noir = DecoratedBox(decoration: BoxDecoration(shape: BoxShape.circle, color: kN), child: SizedBox(width: 10, height: 10));
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Wrap(spacing: 6, runSpacing: 6, children: [
        p(null, '${pl(f.total, 'page')} au total'),
        if (nC > 0) p(arc, '$nC en couleur', f.total > 1 && nN > 0 ? '(p. ${_liste(pc)})' : ''),
        if (nN > 0) p(noir, '$nN en noir et blanc'),
      ]),
    );
  }

  Widget _lb(String t) => Padding(padding: const EdgeInsets.only(top: 14, bottom: 8), child: Text(t, style: texte(13, w: FontWeight.w700)));
  Widget _s(String t) => Text(t, style: texte(13.5, c: kG));
  Widget _note(String t) => Container(width: double.infinity, margin: const EdgeInsets.only(top: 12), padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: const Color(0xFFF4F5F2), borderRadius: BorderRadius.circular(12)), child: Text(t, style: texte(13, c: kG)));

  void _c(_Fic f, String k, dynamic v) => setState(() {
        f.c[k] = v;
        if (k == 'format') {
          final ps = T!.papiers(v);
          if (!ps.contains(f.c['papier'])) f.c['papier'] = ps.contains('80g') ? '80g' : ps.first;
        }
      });

  // ---------------------------------------------------------------- questions
  (String, List<Widget>) _question(_Fic f) {
    final c = f.c;
    if (!f.pret) return ('Lecture de votre fichier…', [_s('On compte les pages et on repère le noir et blanc et la couleur.'), const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator(color: kN)))]);
    if (f.erreur != null) return ('Ce fichier ne peut pas être lu', [Text(f.erreur!, style: texte(14, c: const Color(0xFFB3261E), w: FontWeight.w700))]);
    switch (f.etape) {
      case 1:
        String px(String v) => '${_eur(_prix(f, {'couleur': v}).tot)}';
        final im = f.vign.isNotEmpty ? f.vign.first : f.image;
        if (f.type == 'word') {
          return ('Votre document Word : noir et blanc ou couleur ?', [
            _note('L’atelier convertit votre document et compte ses pages ; le prix exact s’affiche à la validation du fichier.'),
            _opt(c['couleur'] == 'nb', 'Noir et blanc', null, null, () => _c(f, 'couleur', 'nb')),
            _opt(c['couleur'] == 'couleur', 'Couleur', null, null, () => _c(f, 'couleur', 'couleur')),
          ]);
        }
        final nC = f.coul.where((x) => x).length, nN = f.total - nC;
        if (f.type == 'img') {
          return ('Votre image est ${nC > 0 ? 'en couleur' : 'en noir et blanc'}. Que voulez-vous faire ?', [
            GrilleV([
              if (nC > 0) CarteV(c['couleur'] != 'nb', vCouleur(im, false, on: c['couleur'] != 'nb'), 'Garder en couleur', px: px('couleur'), onTap: () => _c(f, 'couleur', 'couleur')),
              CarteV(nC == 0 || c['couleur'] == 'nb', vCouleur(im, true, on: nC == 0 || c['couleur'] == 'nb'), nC > 0 ? 'En noir et blanc' : 'Noir et blanc', px: px('nb'), onTap: () => _c(f, 'couleur', 'nb')),
            ]),
          ]);
        }
        // Maquette 2.2-C : les chiffres sont dans les pastilles ; « Mixte » ou « Tout en noir et blanc » (plus de « Tout en couleur »)
        if (nC == 0) return ('Toutes les pages sont en noir et blanc.', [GrilleV([CarteV(true, vCouleur(im, true, on: true), 'Noir et blanc', px: px('tel'), onTap: () => _c(f, 'couleur', 'tel'))])]);
        if (c['couleur'] == 'couleur') c['couleur'] = 'tel';
        if (nN == 0) {
          return ('Toutes les pages sont en couleur. Que voulez-vous faire ?', [
            GrilleV([
              CarteV(c['couleur'] != 'nb', vCouleur(im, false, on: c['couleur'] != 'nb'), 'Garder en couleur', sous: 'toutes les pages', px: px('tel'), onTap: () => _c(f, 'couleur', 'tel')),
              CarteV(c['couleur'] == 'nb', vCouleur(im, true, on: c['couleur'] == 'nb'), 'Tout en noir et blanc', sous: 'le moins cher', px: px('nb'), onTap: () => _c(f, 'couleur', 'nb')),
            ]),
          ]);
        }
        return ('Mixte ou tout en noir et blanc ?', [
          GrilleV([
            CarteV(c['couleur'] != 'nb', vCouleur(im, false, on: c['couleur'] != 'nb', mixte: true), 'Mixte', sous: 'couleur sur ${nC > 1 ? 'les $nC pages' : 'la page'} en couleur, le reste en noir et blanc', px: px('tel'), onTap: () => _c(f, 'couleur', 'tel')),
            CarteV(c['couleur'] == 'nb', vCouleur(im, true, on: c['couleur'] == 'nb'), 'Tout en noir et blanc', sous: 'le moins cher', px: px('nb'), onTap: () => _c(f, 'couleur', 'nb')),
          ]),
        ]);
      case 2:
        final det = f.detecte == null ? null : _formats.firstWhere((x) => x.$1 == f.detecte);
        return ('Taille de votre document ?', [
          if (det != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(children: [
                _s('Votre fichier est en ${det.$2} '),
                Container(padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2), decoration: BoxDecoration(color: kD, borderRadius: BorderRadius.circular(99), border: Border.all(color: const Color(0xFFBFE9A0))), child: Text('détecté', style: texte(11.5, c: _vertF, w: FontWeight.w700))),
              ]),
            ),
          GrilleV([
            for (final x in _formats)
              if (x.$1 != 'a3' || T!.f3)
                CarteV(c['format'] == x.$1, VFormat(x.$4, x.$5, 420, img: f.vign.isNotEmpty ? f.vign.first : f.image, on: c['format'] == x.$1, boite: 100), x.$2,
                    sous: '${x.$3} cm${x.$1 == 'a4' ? ' · feuille classique' : x.$1 == 'a5' ? ' · moitié d’un A4' : ''}', puce: x.$1 == 'a3' && Hivernage.i.actif ? '❄ De retour le 4 janvier' : null, off: x.$1 == 'a3' && Hivernage.i.actif, onTap: () => _c(f, 'format', x.$1)),
          ], col: 3),
          if (Hivernage.i.actif && f.detecte == 'a3') Padding(padding: const EdgeInsets.only(top: 10), child: _s('Mode hivernage : votre fichier A3 sera imprimé en A4 (réduit). Vous préférez l’A3 ? Il revient le lundi 4 janvier.')),
          const SizedBox(height: 12),
          _s('Si vous changez de taille, le contenu est agrandi ou réduit pour remplir la feuille.'),
        ]);
      case 3:
        return ('Grammage du papier ?', [
          _s('Plus le chiffre est grand, plus le papier est épais.'),
          const SizedBox(height: 10),
          GrilleV([
            for (final k in T!.papiers(c['format']))
              CarteV(c['papier'] == k, k.contains('gloss') ? VPapier('brillant', img: f.vign.isNotEmpty ? f.vign.first : f.image, on: c['papier'] == k) : vEpaisseur(grammageDe(_papNom(k)) > 0 ? grammageDe(_papNom(k)) : grammageDe(k), on: c['papier'] == k), _papNom(k),
                  sous: (_papN[k] ?? const ['', ''])[1], haut: k.contains('gloss') ? 96 : 54, onTap: () => _c(f, 'papier', k)),
          ], col: 3),
        ]);
      case 4:
        final p1 = _prix(f, {'recto': 'recto'}), p2 = _prix(f, {'recto': 'recto_verso'});
        return ('Recto seul ou recto verso ?', [
          GrilleV([
            CarteV(c['recto'] == 'recto', vRecto(f.vign.isNotEmpty ? f.vign.first : f.image, false, on: c['recto'] == 'recto'), 'Recto seul', sous: pl(p1.feuilles, 'feuille'), px: _eur(p1.tot), onTap: () => _c(f, 'recto', 'recto')),
            CarteV(c['recto'] == 'recto_verso', vRecto(f.vign.isNotEmpty ? f.vign.first : f.image, true, on: c['recto'] == 'recto_verso'), 'Recto verso', sous: pl(p2.feuilles, 'feuille'), px: _eur(p2.tot), onTap: () => _c(f, 'recto', 'recto_verso')),
          ]),
          if (c['recto'] == 'recto_verso') _note('Recto verso : un léger décalage de 1 mm entre les faces est possible (2 à 3 mm au-dessus de 200 g).'),
        ]);
      case 5:
        return ('Orientation et mise en page ?', [
          _lb('Orientation'),
          _puces(const [('auto', 'Auto', null), ('portrait', 'Portrait', null), ('paysage', 'Paysage', null)], c['orient'], (v) => _c(f, 'orient', v)),
          _lb('Pages par feuille'),
          _puces(const [('1', '1', null), ('2', '2', null), ('4', '4', null)], '${c['parFeuille']}', (v) => _c(f, 'parFeuille', int.parse(v))),
          _lb('Échelle'),
          _puces(const [('adaptee', 'Ajuster', null), ('reelle', 'Taille réelle', null)], c['echelle'], (v) => _c(f, 'echelle', v)),
        ]);
      case 6:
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
                final t = TextEditingController(text: '${c['qte']}');
                final v = await showDialog<int>(
                  context: context,
                  builder: (d) => AlertDialog(
                    title: Text('Exemplaires', style: titre(18)),
                    content: TextField(controller: t, autofocus: true, keyboardType: TextInputType.number, style: texte(18)),
                    actions: [TextButton(onPressed: () => Navigator.pop(d), child: Text('Annuler', style: texte(14, c: kG, w: FontWeight.w700))), TextButton(onPressed: () => Navigator.pop(d, int.tryParse(t.text.trim())), child: Text('OK', style: texte(14, w: FontWeight.w700)))],
                  ),
                );
                if (v != null && v > 0) _c(f, 'qte', v.clamp(1, 10000));
              },
              child: Container(width: 86, height: 44, alignment: Alignment.center, decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: kN, width: 2), boxShadow: const [BoxShadow(color: kV, spreadRadius: 3)]), child: Text('${c['qte']}', style: texte(16, w: FontWeight.w700))),
            ),
            const SizedBox(width: 8),
            b('+', 1),
          ]),
          const SizedBox(height: 12),
          _s('Le prix par page baisse avec la quantité.'),
        ]);
      case 7:
        final n = f.choisies.length;
        return ('Quelles pages imprimer ?', [
          _puces(const [('tout', 'Toutes les pages', null), ('choix', 'Je choisis', null)], f.ret.isEmpty ? 'choix_' : 'choix', (v) {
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
                        Text('${i + 1}', style: texte(12, w: FontWeight.w700)),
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
      case 8:
        final P = _prix(f), aucune = c['plastif'] != true && c['reliure'] != true;
        return ('Des finitions ?', [
          _s('Facultatif : vous pouvez en choisir une, les deux, ou aucune.'),
          GrilleV([
            CarteV(aucune, VFinition('aucune', on: aucune), 'Aucune', sous: 'feuilles rendues à plat', px: 'inclus', onTap: () => setState(() => c..['plastif'] = false..['reliure'] = false)),
            CarteV(c['plastif'] == true, VFinition('plastif', img: f.vign.isNotEmpty ? f.vign.first : f.image, on: c['plastif'] == true), 'Plastifié', sous: 'résiste à l’eau · ${_eur(P.puPl)} la feuille', px: '+ ${_eur(P.feuilles * P.puPl)}', onTap: () => _c(f, 'plastif', c['plastif'] != true)),
            CarteV(c['reliure'] == true && P.okRel, VFinition('spirale', img: f.vign.isNotEmpty ? f.vign.first : f.image, on: c['reliure'] == true && P.okRel), 'Reliure spirale', sous: P.okRel ? 's’ouvre à plat · ${_eur(P.puRel)} l’exemplaire' : 'en A5 et A4 seulement', px: P.okRel ? '+ ${_eur((c['qte'] as int) * P.puRel)}' : null, off: !P.okRel, onTap: () => _c(f, 'reliure', c['reliure'] != true)),
          ]),
          if (c['reliure'] == true && P.okRel) ...[
            _lb('Couvertures de la reliure'),
            _puces([('classique', 'Classique', 'transparente devant, rigide couleur derrière · + ${_eur(_couv)}'), ('transparentes', 'Deux transparentes', 'devant et derrière · inclus')], c['rtype'], (v) => _c(f, 'rtype', v)),
            _note('Les trous de la spirale passent le long du bord gauche : regardez l’aperçu à l’étape suivante pour vérifier que rien d’important n’y est placé.'),
          ],
          if (c['plastif'] == true && c['recto'] == 'recto_verso') _note('Plastification recto verso : le film couvre les deux faces de chaque feuille.'),
        ]);
      default:
        return ('Voici ce qui sera imprimé', [..._apercu(f), const SizedBox(height: 16), Text('Vérification du fichier', style: titre(16)), ..._verifs(f)]);
    }
  }

  List<Widget> _verifs(_Fic f) {
    final L = <(String, String)>[], c = f.c, fm = _formats.firstWhere((x) => x.$1 == c['format']);
    if (f.type == 'pdf') {
      L.add(('v', 'PDF lisible, ${pl(f.total, 'page')}'));
      final autres = <int>[], pays = <int>[];
      for (var i = 0; i < f.tailles.length; i++) {
        final t = f.tailles[i];
        String? std;
        for (final x in _formats) {
          if (((t.$1 - x.$4).abs() < 6 && (t.$2 - x.$5).abs() < 6) || ((t.$1 - x.$5).abs() < 6 && (t.$2 - x.$4).abs() < 6)) std = x.$1;
        }
        if (std != (f.detecte ?? std)) autres.add(i + 1);
        if (t.$1 > t.$2 * 1.05) pays.add(i + 1);
      }
      if (f.detecte != null && autres.isEmpty) L.add(('v', 'Format ${f.detecte!.toUpperCase()} sur toutes les pages'));
      if (autres.isNotEmpty) L.add(('o', '${autres.length > 1 ? 'Pages' : 'Page'} ${_liste(autres)} d’une autre taille : ${c['echelle'] == 'reelle' ? 'imprimées à leur taille réelle.' : 'ajustées à la feuille.'}'));
      if (f.detecte != null && f.detecte != c['format']) L.add(('o', 'Votre fichier est en ${f.detecte!.toUpperCase()} : il sera ${_formats.firstWhere((x) => x.$1 == f.detecte).$4 > fm.$4 ? 'réduit' : 'agrandi'} en ${fm.$2}.'));
      if (pays.isNotEmpty && c['orient'] != 'paysage' && c['parFeuille'] == 1) L.add(('o', '${pays.length > 1 ? 'Pages' : 'Page'} ${_liste(pays)} en paysage : ${c['orient'] == 'auto' ? (pays.length > 1 ? 'elles seront tournées' : 'elle sera tournée') + ' pour tenir sur la feuille.' : 'imprimée en portrait, donc réduite.'}'));
      final vd = f.vides.toList()..sort();
      if (vd.isNotEmpty) L.add(('o', '${vd.length > 1 ? 'Pages' : 'Page'} ${_liste(vd)} presque vide${vd.length > 1 ? 's' : ''} : vous pouvez ${vd.length > 1 ? 'les' : 'la'} retirer${vd.every(f.ret.contains) ? ' (déjà décochée${vd.length > 1 ? 's' : ''}).' : '.'}'));
    } else if (f.type == 'img') {
      final ppp = (math.min(f.pxW, f.pxH) / (math.min(fm.$4, fm.$5) / 25.4)).round();
      L.add(('v', 'Image lisible, ${f.pxW} × ${f.pxH} pixels'));
      L.add(ppp < 150 ? ('o', 'Qualité faible pour un ${fm.$2} ($ppp ppp) : l’image peut paraître floue.') : ('v', 'Qualité suffisante pour un ${fm.$2} ($ppp ppp)'));
    } else {
      L.add(('v', 'Document Word reçu : l’atelier le convertit et vérifie chaque page avant l’impression.'));
    }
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

  // ---------------------------------------------------------------- aperçu (marges 3 mm à gauche, 8 mm en haut, à droite et en bas)
  Future<ui.Image?> _imagePage(_Fic f, int n) => _apercus.putIfAbsent('${f.chemin}:$n', () async {
        if (f.type == 'img') return f.image;
        try {
          final pg = await Printing.raster(await File(f.chemin).readAsBytes(), pages: [n - 1], dpi: 72).first;
          return await pg.toImage();
        } catch (_) {
          return n - 1 < f.vign.length ? f.vign[n - 1] : null;
        }
      });

  List<Widget> _apercu(_Fic f) {
    if (f.type == 'word') return [_note('Aperçu indisponible pour un document Word : l’atelier le convertit, vérifie chaque page et vous prévient en cas de souci.')];
    final fs = _faces(f), i = f.vu.clamp(0, fs.length - 1), g = fs[i], c = f.c, k = c['parFeuille'] as int;
    final fm = _formats.firstWhere((x) => x.$1 == c['format']);
    final t0 = g.first - 1 < f.tailles.length ? f.tailles[g.first - 1] : (210.0, 297.0);
    final paysage = k == 2 ? true : k == 4 ? false : c['orient'] == 'paysage' ? true : c['orient'] == 'portrait' ? false : t0.$1 > t0.$2 * 1.05;
    final rel = c['reliure'] == true && c['format'] != 'a3';
    final rv = c['recto'] == 'recto_verso';
    void aller(int d) => setState(() => f.vu = (i + d).clamp(0, fs.length - 1));
    return [
      FutureBuilder<List<ui.Image?>>(
        future: Future.wait([for (final n in g) _imagePage(f, n)]),
        builder: (_, s) => GestureDetector(
          onHorizontalDragEnd: (d) => aller((d.primaryVelocity ?? 0) < 0 ? 1 : -1),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: const Color(0xFFF4F5F2), borderRadius: BorderRadius.circular(12)),
            child: Center(
              child: AspectRatio(
                aspectRatio: paysage ? fm.$5 / fm.$4 : fm.$4 / fm.$5,
                child: Container(
                  decoration: const BoxDecoration(boxShadow: [BoxShadow(color: Color(0x33000000), blurRadius: 18, offset: Offset(0, 6))]),
                  child: CustomPaint(painter: _Feuille(s.data ?? const [], [for (final n in g) n - 1 < f.tailles.length ? f.tailles[n - 1] : t0], paysage ? fm.$5 : fm.$4, k, c['echelle'] == 'reelle', rel, c['plastif'] == true)),
                ),
              ),
            ),
          ),
        ),
      ),
      const SizedBox(height: 8),
      Center(child: Text('${rv ? (i.isEven ? 'Recto' : 'Verso') + ' · ' : ''}${k > 1 ? 'Face ${i + 1} sur ${fs.length}' : 'Page ${g.first} · ${i + 1} sur ${fs.length}'} · glissez · pointillés : zone imprimée', textAlign: TextAlign.center, style: texte(12.5, c: kG))),
      const SizedBox(height: 10),
      Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
        Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4), decoration: BoxDecoration(color: const Color(0xFFFFF2D6), borderRadius: BorderRadius.circular(99)), child: Text('Marges : 3 mm à gauche · 8 mm en haut, à droite et en bas', style: texte(12, c: const Color(0xFF8A5A00), w: FontWeight.w700))),
        if (rel) Text('●●● Reliure spirale ${c['rtype'] == 'classique' ? 'classique' : '2 couvertures transparentes'}', style: texte(12.5, w: FontWeight.w700)),
        if (c['plastif'] == true) Text('▭ Plastifié, film brillant', style: texte(12.5, c: const Color(0xFF3D7FAF), w: FontWeight.w700)),
      ]),
      const SizedBox(height: 8),
      _s('Le blanc autour est la marge de l’imprimante : ce qui est dans cette marge ne sera pas imprimé. ${c['echelle'] == 'reelle' ? 'Votre page est imprimée à sa taille réelle.' : 'Votre page est légèrement réduite pour que rien ne soit coupé.'}'),
      if (fs.length > 1) ...[
        const SizedBox(height: 10),
        SizedBox(
          height: 66,
          child: ListView(scrollDirection: Axis.horizontal, children: [
            for (var j = 0; j < fs.length && j < 60; j++)
              GestureDetector(
                onTap: () => setState(() => f.vu = j),
                child: Container(
                  width: 40, margin: const EdgeInsets.only(right: 7),
                  child: Column(children: [
                    Container(height: 46, decoration: BoxDecoration(color: Colors.white, border: Border.all(color: j == i ? kN : const Color(0xFFCFD6CA), width: j == i ? 2 : 1)), child: fs[j].first - 1 < f.vign.length ? RawImage(image: f.vign[fs[j].first - 1], fit: BoxFit.contain) : null),
                    Text(k > 1 ? 'F${j + 1}' : '${fs[j].first}', style: texte(10.5, w: FontWeight.w700)),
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
    if (T == null) return Scaffold(backgroundColor: const Color(0xFFF4F6F2), body: Column(children: const [EnteteM('Impression de documents', 'mes documents', ligne: true), Expanded(child: Center(child: CircularProgressIndicator(color: kN)))]));
    _etats();
    final f = cur >= 0 && cur < F.length ? F[cur] : null;
    final nOk = F.where((x) => x.etat == 'ok').length, tous = F.isNotEmpty && nOk == F.length;
    final ref = F.lastWhere((x) => x.etat == 'ok', orElse: () => _Fic('', '', '', {}));
    final totalOk = F.fold<int>(0, (a, x) => a + (x.etat == 'ok' ? x.srv!['total'] as int : 0));
    final enCours = f != null && f.etat != 'ok' && f.pret && f.erreur == null && f.type != 'word' ? (_prix(f).tot * 100).round() : 0;
    final corps = <Widget>[];
    if (_modif != null) corps.add(const BandeauModif());
    if (F.isEmpty) {
      corps.addAll([
        Row(children: [
          Transform(transform: Matrix4.skewX(-0.3), child: Container(width: 6, height: 24, color: kV)),
          const SizedBox(width: 10),
          Flexible(child: Text('Imprimer mes documents', style: titre(22))),
        ]),
        const SizedBox(height: 6),
        _s('Déposez un ou plusieurs fichiers (PDF, Word, images). Chaque fichier a ses propres réglages.'),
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
              Text('PDF, Word, JPEG ou PNG · 100 Mo maximum par fichier · plusieurs fichiers possibles', textAlign: TextAlign.center, style: texte(13, c: kG)),
            ]),
          ),
        ),
      ]);
    } else {
      corps.add(_bande());
      corps.add(const SizedBox(height: 12));
      if (tous) {
        corps.add(_bandeau(true, F.length > 1 ? 'Tous les fichiers sont validés.' : 'Votre fichier est validé.'));
      } else if (nOk > 0 && f != null && f.etat != 'ok') {
        // 23/12 : plus d'erreur rouge après un fichier validé ; on indique le fichier à régler maintenant
        final reste = F.where((x) => x.etat != 'ok' && !identical(x, f)).length;
        corps.add(_suite('${ref.nom} validé ✓', 'Fichier ${F.indexOf(f) + 1} sur ${F.length} : ${f.nom}', reste == 0 ? 'C’est le dernier, ensuite le panier.' : 'Encore ${pl(reste, 'fichier')} ensuite.'));
      }
      if (f != null && f.etat == 'ok') {
        corps.addAll([
          Text(f.nom, style: texte(12.5, c: kG, w: FontWeight.w700)),
          const SizedBox(height: 4),
          Text('Fichier validé ✓', style: titre(19)),
          const SizedBox(height: 6),
          _s('${f.srv!['detail']} · ${euros(f.srv!['total'] as int)} TTC'),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(child: _bouton('Modifier les réglages', false, () => setState(() {
                  f.etat = 'cur';
                  f.srv = null;
                  f.etape = 1;
                }))),
            const SizedBox(width: 10),
            Expanded(child: _bouton('Retirer ce fichier', false, _retirer)),
          ]),
        ]);
      } else if (f != null) {
        final q = _question(f);
        if (ref.nom.isNotEmpty && f.etape <= 6 && f.pret && f.erreur == null) {
          corps.add(GestureDetector(
            onTap: () => setState(() => _copier(ref, f)),
            child: Container(
              width: double.infinity, margin: const EdgeInsets.only(bottom: 12), padding: const EdgeInsets.fromLTRB(13, 9, 13, 9),
              decoration: BoxDecoration(color: const Color(0xFFF6FFF0), borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFF79C043), width: 1.5)),
              child: Text.rich(TextSpan(children: [TextSpan(text: '⇄ Mêmes réglages que ${ref.nom} ', style: texte(13.5, w: FontWeight.w700)), TextSpan(text: 'puis seulement ${_pos(f, 7) > 0 ? 'le choix des pages et ' : ''}l’aperçu', style: texte(12, c: kG))])),
            ),
          ));
        }
        corps.addAll([
          if (f.pret && f.erreur == null) barreEtapes(_pos(f), _seq(f).length, _nomEtape[f.etape] ?? f.nom),
          if (f.pret && f.erreur == null && f.etape == 1 && f.type != 'word') _pastilles(f),
          const SizedBox(height: 4),
          Text(q.$1, style: titre(19)),
          const SizedBox(height: 10),
          ...q.$2,
        ]);
      }
      if (err != null) corps.add(Padding(padding: const EdgeInsets.only(top: 10), child: Text(err!, style: texte(13.5, c: const Color(0xFFB3261E), w: FontWeight.w700))));
    }

    // Barre du bas : « Suivant » (une question par écran), « Valider ce fichier », puis « Ajouter au panier »
    Widget? bas;
    if (F.isEmpty) {
      bas = null;
    } else if (tous) {
      bas = _bas(null, '${F.length > 1 ? 'Ajouter les ${F.length} fichiers au panier' : (_modif != null ? 'Enregistrer dans le panier' : 'Ajouter au panier')} · ${euros(totalOk)}', _auPanier, null);
    } else if (f != null && f.etat == 'ok') {
      final j = F.indexWhere((x) => x.etat != 'ok');
      bas = _bas(null, 'Régler ${F[j].nom}', () => setState(() => cur = j), null);
    } else if (f != null) {
      final ok = f.pret && f.erreur == null;
      final p = _pos(f), lab = envoi ? 'Envoi du fichier…' : f.etape == _ap ? 'Valider ce fichier' : p < _seq(f).length && _seq(f)[p] == _ap ? 'Voir l’aperçu' : 'Suivant';
      final tot = totalOk + enCours;
      bas = _bas(
        !ok || p <= 1 ? Icons.delete_outline : Icons.arrow_back,
        lab,
        ok && !envoi ? () => _suivant(f) : null,
        envoi ? null : (!ok || p <= 1 ? _retirer : () => setState(() {
              f.etape = _seq(f)[p - 2];
              err = null;
            })),
        info: f.type == 'word' ? 'Prix confirmé à la validation du fichier' : 'Total ${euros(tot)} TTC${nOk < F.length ? ' · confirmé à la validation de chaque fichier' : ''}',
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
          const EnteteM('Impression de documents', 'mes documents', ligne: true),
          Expanded(child: ListView(controller: _defil, padding: const EdgeInsets.fromLTRB(16, 12, 16, 20), children: corps)),
        ]),
        bottomNavigationBar: bas,
      ),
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

  Widget _bandeau(bool vert, String t) => Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        decoration: BoxDecoration(color: vert ? const Color(0xFFE4F7D0) : const Color(0xFFFFE3E0), borderRadius: BorderRadius.circular(12)),
        child: Row(children: [
          Container(width: 20, height: 20, alignment: Alignment.center, decoration: BoxDecoration(shape: BoxShape.circle, color: vert ? kV : _rouge), child: Text(vert ? '✓' : '!', style: titre(11, c: vert ? kN : Colors.white))),
          const SizedBox(width: 10),
          Expanded(child: Text(t, style: texte(13.5, c: vert ? const Color(0xFF1D5A00) : const Color(0xFFA01010), w: FontWeight.w600))),
        ]),
      );

  Widget _bouton(String t, bool vert, VoidCallback? onTap) => GestureDetector(
        onTap: onTap,
        child: Container(height: 46, alignment: Alignment.center, decoration: BoxDecoration(color: vert ? kV : Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: vert ? kV : kN, width: 1.5)), child: Text(t, style: titre(14.5))),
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
                child: Container(height: 54, alignment: Alignment.center, decoration: BoxDecoration(color: onTap == null ? const Color(0xFFC9F3A6) : kV, borderRadius: BorderRadius.circular(14)), child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: titre(16, c: onTap == null ? const Color(0xFF6E8A5A) : kN))),
              ),
            ),
          ]),
        ]),
      );
}

/// La feuille telle qu'elle sera imprimée : marges de l'imprimante, 1, 2 ou 4 pages par feuille, spirale et film
class _Feuille extends CustomPainter {
  final List<ui.Image?> imgs;
  final List<(double, double)> tailles;
  final double largeurMm;
  final int k;
  final bool reelle, reliure, plastif;
  _Feuille(this.imgs, this.tailles, this.largeurMm, this.k, this.reelle, this.reliure, this.plastif);
  @override
  void paint(Canvas cv, Size s) {
    final px = s.width / largeurMm;
    cv.drawRect(Offset.zero & s, Paint()..color = Colors.white);
    final z = Rect.fromLTWH(3 * px, 8 * px, s.width - 11 * px, s.height - 16 * px);
    final cols = k == 1 ? 1 : 2, rows = k == 4 ? 2 : 1, cw = z.width / cols, ch = z.height / rows;
    cv.save();
    cv.clipRect(z);
    for (var j = 0; j < imgs.length; j++) {
      final im = imgs[j];
      if (im == null) continue;
      final iw = im.width.toDouble(), ih = im.height.toDouble(), t = j < tailles.length ? tailles[j] : (iw, ih);
      final sc = reelle && k == 1 ? math.min(px * t.$1 / iw, px * t.$2 / ih) : math.min(cw / iw, ch / ih);
      final cx = z.left + (j % cols) * cw, cy = z.top + (j ~/ cols) * ch, dw = iw * sc, dh = ih * sc;
      cv.drawImageRect(im, Rect.fromLTWH(0, 0, iw, ih), Rect.fromLTWH(cx + (cw - dw) / 2, cy + (ch - dh) / 2, dw, dh), Paint()..filterQuality = FilterQuality.medium);
    }
    cv.restore();
    // pointillés de la zone imprimée
    final p = Paint()
      ..color = const Color(0xFF9AA394)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    void tiret(Offset a, Offset b) {
      final d = (b - a).distance, u = (b - a) / d;
      for (var x = 0.0; x < d; x += 9) {
        cv.drawLine(a + u * x, a + u * math.min(x + 5, d), p);
      }
    }
    tiret(z.topLeft, z.topRight);
    tiret(z.topRight, z.bottomRight);
    tiret(z.bottomRight, z.bottomLeft);
    tiret(z.bottomLeft, z.topLeft);
    if (plastif) {
      cv.drawRect(Offset.zero & s, Paint()..shader = const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0x00FFFFFF), Color(0x00FFFFFF), Color(0x59D2EBFF), Color(0x00FFFFFF)], stops: [0, 0.42, 0.5, 0.58]).createShader(Offset.zero & s));
      cv.drawRect((Offset.zero & s).deflate(1), Paint()
        ..color = const Color(0xFF7FB3D9)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2);
    }
    if (reliure) {
      final long = s.height >= s.width, L = long ? s.height : s.width, n = math.max(8, (L / 14).round()), pas = L / n, r = math.max(2.2, 3.5 * px);
      for (var i = 0; i < n; i++) {
        final q = pas * (i + 0.5), c = long ? Offset(6 * px, q) : Offset(q, 6 * px);
        cv.drawCircle(c, r * 0.55, Paint()..color = const Color(0xFFD9DDD5));
        cv.drawOval(long ? Rect.fromCenter(center: c - Offset(r * 0.9, 0), width: r * 2.8, height: r * 1.8) : Rect.fromCenter(center: c - Offset(0, r * 0.9), width: r * 1.8, height: r * 2.8), Paint()
          ..color = kN
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(1.6, px * 1.4));
      }
    }
  }

  @override
  bool shouldRepaint(covariant _Feuille o) => true;
}
