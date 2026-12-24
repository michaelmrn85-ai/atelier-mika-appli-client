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
import 'devis.dart';
import 'fichiers.dart';

const _orange = Color(0xFFFF8A00), _orangeF = Color(0xFFD96F00);

/// Flyers et cartes de visite : nouveau parcours (maquette AI, validée le 22/12/2026), le même que sur le site (flyers.html, cartes-de-visite.html).
/// Fichiers en miniatures en haut, une question par écran : format (ou forme) · impression · papier · quantité · aperçu avec vérification.
/// Formats, papiers, lots et prix viennent de la Gestion (Supports com') ; le serveur confirme le prix à la validation.
/// Le format est reconnu tout seul (avec ou sans 3 mm de fond perdu) ; un PDF de 2 pages = recto verso.
/// L'aperçu montre la coupe et la zone de sécurité, et signale un élément trop près du bord (l'atelier peut le décaler, gratuitement).

const _ap = 5;
const _rouge = Color(0xFFE5322D);
const _vertF = Color(0xFF2E6B00);
const _bord = Color(0xFFDFE4DB);
const _fp = 3.0; // fond perdu, en mm
const _std = <String, (double, double)>{'a7': (74, 105), 'a6': (105, 148), 'a5': (148, 210), 'a4': (210, 297), 'a3': (297, 420), 'dl': (99, 210)};
const _ordre = ['a6', 'a5', 'dl', 'a4', 'a3'];
String _eur(num v) => '${((v * 100).round() / 100).toStringAsFixed(2).replaceAll('.', ',')} €';
String _eur0(num v) => _eur(v).replaceAll(',00 €', ' €');
String _eurU(num v) => v < 0.1 ? '${((v * 1000).round() / 1000).toStringAsFixed(3).replaceAll('.', ',')} €' : _eur(v);
String _mil(int n) => n.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ' ');
String _sans(String t) {
  const a = 'àâäéèêëîïôöùûüç', b = 'aaaeeeeiioouuuc';
  var s = t.toLowerCase();
  for (var i = 0; i < a.length; i++) {
    s = s.replaceAll(a[i], b[i]);
  }
  return s;
}

class _Var {
  final String ref, imp, pap;
  final int qte, delai;
  final double ttc, prix; // prix = promo comprise
  _Var(this.ref, this.imp, this.pap, this.qte, this.delai, this.ttc, this.prix);
}

class _Grp {
  final String produit, format, nom, sous;
  final (double, double) mm;
  final bool arrondi;
  final List<_Var> vs;
  _Grp(this.produit, this.format, this.nom, this.sous, this.mm, this.arrondi, this.vs);
  double get des => vs.map((v) => v.prix).reduce(math.min);
}

class _Bord {
  final int face;
  final List<String> cotes;
  _Bord(this.face, this.cotes);
}

class _Fic {
  final String chemin, nom, type; // pdf | img
  int total = 0;
  final tailles = <(double, double)>[];
  final vign = <ui.Image>[];
  ui.Image? image;
  int pxW = 0, pxH = 0;
  bool pret = false, fp = false;
  String? erreur;
  int? detecte;
  String etat = 'att';
  int etape = 1, max = 1;
  Map<String, dynamic>? srv;
  int g = 0, qte = 100;
  String imp = 'R', pap = '';
  List<_Bord>? bords; // null = vérification en cours
  bool decale = false;
  _Fic(this.chemin, this.nom, this.type);
}

class ParcoursSupports extends StatefulWidget {
  final String type; // flyer | cv
  const ParcoursSupports({super.key, required this.type});
  @override
  State<ParcoursSupports> createState() => _ParcoursSupportsState();
}

class _ParcoursSupportsState extends State<ParcoursSupports> {
  String? _modif; // maquette AR : ligne du panier en cours de modification
  List<_Grp>? G;
  final F = <_Fic>[];
  int cur = -1;
  bool envoi = false;
  String? err;
  final _pages = <String, Future<ui.Image?>>{};
  final _defil = ScrollController();

  bool get cv => widget.type == 'cv';
  // Maquette AP : sets de table, menus et cartes de fidélité suivent le parcours des flyers (produits de Gestion › Supports com')
  static const _mots = {
    'cv': ('Cartes de visite', 'carte', 'une carte', 'mes cartes', 'une autre carte', 'chaque carte', r'carte.*visite'),
    'flyer': ('Flyers', 'flyer', 'un flyer', 'mon flyer', 'un autre flyer', 'chaque flyer', r'flyer'),
    'set': ('Sets de table', 'set', 'un set de table', 'mon set de table', 'un autre set', 'chaque set', r'set.*table'),
    'menu': ('Menus', 'menu', 'un menu', 'mon menu', 'un autre menu', 'chaque menu', r'menu'),
    'fid': ('Cartes de fidélité', 'carte', 'une carte', 'mes cartes', 'une autre carte', 'chaque carte', r'carte.*fidelite'),
  };
  (String, String, String, String, String, String, String) get _m => _mots[widget.type] ?? _mots['flyer']!;
  String get _nom => _m.$1;
  String get _un => _m.$2;
  double get _secu => cv ? 3 : 5;

  /// Maquette AR : « Modifier » depuis le panier, les fichiers et les choix du client sont repris
  Future<void> _reprendre() async {
    final r = Reprise.prendre();
    if (r == null) return;
    _modif = r.id;
    await Reprise.attendre(() => !mounted || G != null);
    if (!mounted) return;
    final x = r.spec;
    final an = <Future<void>>[];
    for (final (ch, nom) in r.fichiers) {
      final y = _Fic(ch, nom, nom.toLowerCase().endsWith('.pdf') ? 'pdf' : 'img');
      F.add(y);
      an.add(_analyser(y));
    }
    setState(() => cur = F.isEmpty ? -1 : 0);
    await Future.wait(an);
    if (!mounted) return;
    for (final f in F) {
      if (f.erreur != null) continue;
      for (var k = 0; k < G!.length; k++) {
        for (final v in G![k].vs) {
          if (v.ref == '${x['ref']}') {
            f.g = k;
            f.imp = v.imp;
            f.pap = v.pap;
            f.qte = v.qte;
          }
        }
      }
      f.etape = _ap;
      f.max = _ap;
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

  (double, double)? _mmDe(String f) {
    final k = _sans(f).replaceAll(RegExp(r'[^a-z0-9]'), '');
    if (_std.containsKey(k)) return _std[k];
    final m = RegExp(r'(\d+(?:[.,]\d+)?)\s*[×x]\s*(\d+(?:[.,]\d+)?)').firstMatch(f);
    if (m == null) return null;
    final a = double.parse(m[1]!.replaceAll(',', '.')), b = double.parse(m[2]!.replaceAll(',', '.'));
    return f.contains('cm') || (a < 30 && b < 30) ? (a * 10, b * 10) : (a, b);
  }

  Future<void> _charger() async {
    final r = await Api.get('/api/produits-v2');
    final S = r.ok && r.m['supports'] is List ? r.m['supports'] as List : const [];
    final l = <_Grp>[];
    for (final s in S) {
      if (s is! Map) continue;
      final p = _sans('${s['produit'] ?? ''}');
      if (!RegExp(_m.$7).hasMatch(p)) continue;
      final vs = <_Var>[];
      for (final v in (s['variantes'] is List ? s['variantes'] as List : const [])) {
        if (v is! Map || v['actifAppli'] == false || v['ttc'] is! num || (v['ttc'] as num) <= 0 || v['qte'] is! num || (v['qte'] as num) <= 0) continue;
        final ttc = (v['ttc'] as num).toDouble(), pr = v['promo'];
        final prix = pr is Map && pr['ttc'] is num && (pr['ttc'] as num) < ttc ? (pr['ttc'] as num).toDouble() : ttc;
        vs.add(_Var('${v['ref']}', '${v['impression']}' == 'RV' ? 'RV' : 'R', '${v['support'] ?? ''}', (v['qte'] as num).toInt(), (v['delai'] as num?)?.toInt() ?? 0, ttc, prix));
      }
      if (vs.isEmpty) continue;
      final format = '${s['format'] ?? ''}', mm = _mmDe(format) ?? (85.0, 55.0), arrondi = p.contains('arrondi');
      final nom = !cv
          ? format
          : arrondi
              ? 'Coins arrondis'
              : p.contains('carre')
                  ? 'Carrées'
                  : 'Coins droits';
      final sous = cv ? '${mm.$1.round()} × ${mm.$2.round()}' : '${_cm(mm.$1)} × ${_cm(mm.$2)} cm';
      l.add(_Grp('${s['produit']}', format, nom, sous, mm, arrondi, vs));
    }
    int o(_Grp g) => cv ? (g.arrondi ? 1 : g.nom == 'Carrées' ? 2 : 0) : (_ordre.indexOf(_sans(g.format)) < 0 ? 9 : _ordre.indexOf(_sans(g.format)));
    l.sort((a, b) => o(a) - o(b));
    if (!mounted) return;
    setState(() => G = l);
  }

  String _cm(double mm) => (mm / 10).toStringAsFixed(mm % 10 == 0 ? 0 : 1).replaceAll('.', ',');

  // ---------------------------------------------------------------- choix et prix
  List<String> _imps(_Fic f) => ['R', 'RV'].where((k) => G![f.g].vs.any((v) => v.imp == k)).toList();
  List<String> _paps(_Fic f, [String? imp]) {
    final n = <String, int>{};
    for (final v in G![f.g].vs) {
      if (v.imp == (imp ?? f.imp)) n[v.pap] = (n[v.pap] ?? 0) + 1;
    }
    return n.keys.toList()..sort((a, b) => n[b]! - n[a]! != 0 ? n[b]! - n[a]! : a.compareTo(b));
  }

  List<_Var> _lots(_Fic f, {String? imp, String? pap}) => G![f.g].vs.where((v) => v.imp == (imp ?? f.imp) && v.pap == (pap ?? f.pap)).toList()..sort((a, b) => a.qte - b.qte);

  void _resoudre(_Fic f) {
    final I = _imps(f);
    if (!I.contains(f.imp)) f.imp = I.isNotEmpty ? I.last : 'R';
    final P = _paps(f);
    if (!P.contains(f.pap)) f.pap = P.isNotEmpty ? P.first : '';
    final L = _lots(f);
    if (!L.any((v) => v.qte == f.qte) && L.isNotEmpty) f.qte = (L.where((v) => v.qte >= f.qte).firstOrNull ?? L.last).qte;
  }

  _Var? _var(_Fic f, {String? imp, String? pap}) {
    final L = _lots(f, imp: imp, pap: pap);
    if (L.isEmpty) return null;
    return L.where((v) => v.qte == f.qte).firstOrNull ?? L.where((v) => v.qte >= f.qte).firstOrNull ?? L.last;
  }

  String _papNom(String s) {
    final g = RegExp(r'(\d+)\s*g', caseSensitive: false).firstMatch(s)?[1];
    var t = s.replaceAll(RegExp(r'\s*\d+\s*g(?:/m²|\b)\s*', caseSensitive: false), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
    if (t.isNotEmpty) t = t[0].toUpperCase() + t.substring(1);
    return g != null ? '$t $g g' : t;
  }

  String _format(_Fic f) => cv ? '${G![f.g].nom.toLowerCase()} ${G![f.g].sous}' : G![f.g].format;
  String _detail(_Fic f) => '$_nom ${_format(f)} · ${f.imp == 'RV' ? 'recto verso' : 'recto'} · ${_papNom(f.pap)} · ${_mil(f.qte)} ex.';

  // ---------------------------------------------------------------- fichiers et analyse
  Future<void> _choisir({_Fic? remplace}) async {
    final r = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: const ['pdf', 'jpg', 'jpeg', 'png'], allowMultiple: remplace == null);
    if (r == null || !mounted) return;
    final n = F.length;
    for (final p in r.files) {
      if (p.path == null) continue;
      final x = _Fic(p.path!, p.name, p.name.toLowerCase().endsWith('.pdf') ? 'pdf' : 'img');
      _resoudre(x);
      if (remplace != null) {
        x
          ..g = remplace.g
          ..imp = remplace.imp
          ..pap = remplace.pap
          ..qte = remplace.qte
          ..etape = _ap
          ..max = _ap;
        F[F.indexOf(remplace)] = x;
        _analyser(x, garder: true);
        break;
      }
      F.add(x);
      _analyser(x);
    }
    setState(() {
      if (remplace == null && F.length > n && (cur < 0 || F[cur].etat == 'ok')) cur = n;
    });
  }

  /// Le format du fichier, à 2 mm près, avec ou sans fond perdu, dans un sens ou dans l'autre
  void _reconnaitre(_Fic f, double w, double h, {bool proportions = false}) {
    for (var i = 0; i < G!.length && f.detecte == null; i++) {
      for (final b in [0.0, _fp]) {
        final gw = G![i].mm.$1 + 2 * b, gh = G![i].mm.$2 + 2 * b;
        final ok = proportions ? ((w / h) - (gw / gh)).abs() < 0.012 || ((w / h) - (gh / gw)).abs() < 0.012 : ((w - gw).abs() < 2.2 && (h - gh).abs() < 2.2) || ((w - gh).abs() < 2.2 && (h - gw).abs() < 2.2);
        if (ok && f.detecte == null) {
          f.detecte = i;
          f.fp = b > 0;
        }
      }
    }
  }

  Future<void> _analyser(_Fic f, {bool garder = false}) async {
    try {
      if (await File(f.chemin).length() > 200 * 1024 * 1024) throw Exception('« ${f.nom} » dépasse 200 Mo : envoyez-nous un fichier plus léger.');
      final octets = await File(f.chemin).readAsBytes();
      if (f.type == 'pdf') {
        const dpi = 30.0;
        await for (final pg in Printing.raster(octets, dpi: dpi)) {
          f.total++;
          if (f.total > 2) throw Exception('Votre fichier contient plus de 2 pages. ${_m.$3[0].toUpperCase()}${_m.$3.substring(1)} fait 1 page (recto) ou 2 pages (recto verso) : déposez un PDF d’une ou deux pages.');
          f.tailles.add((pg.width * 25.4 / dpi, pg.height * 25.4 / dpi));
          f.vign.add(await pg.toImage());
        }
        if (f.total == 0) throw Exception('Impossible de lire « ${f.nom} ». Vérifiez le fichier.');
        _reconnaitre(f, f.tailles.first.$1, f.tailles.first.$2);
      } else {
        final d = await ui.ImageDescriptor.encoded(await ui.ImmutableBuffer.fromUint8List(octets));
        f.pxW = d.width;
        f.pxH = d.height;
        f.vign.add((await (await ui.instantiateImageCodec(octets, targetWidth: 110)).getNextFrame()).image);
        f.image = (await (await ui.instantiateImageCodec(octets, targetWidth: math.min(1000, d.width))).getNextFrame()).image;
        f.total = 1;
        _reconnaitre(f, f.pxW.toDouble(), f.pxH.toDouble(), proportions: true);
      }
      if (f.detecte != null && !garder) {
        f.g = f.detecte!;
        f.pap = '';
      }
      if (!garder || f.total == 2) f.imp = f.total == 2 ? 'RV' : 'R';
      if (garder && f.total < 2 && f.imp == 'RV') f.imp = 'R';
      _resoudre(f);
    } catch (e) {
      f.erreur = e is Exception ? e.toString().replaceFirst('Exception: ', '') : 'Impossible de lire « ${f.nom} ». Vérifiez le fichier.';
    }
    f.pret = true;
    _maj();
    if (f.erreur == null) _controlerBords(f);
  }

  void _maj() {
    if (mounted) setState(() {});
  }

  Future<ui.Image?> _imagePage(_Fic f, int n) => _pages.putIfAbsent('${f.chemin}:$n', () async {
        if (f.type == 'img') return f.image;
        try {
          final t = f.tailles[n - 1], dpi = (700 / (math.max(t.$1, t.$2) / 25.4)).clamp(20.0, 400.0);
          final pg = await Printing.raster(await File(f.chemin).readAsBytes(), pages: [n - 1], dpi: dpi).first;
          return await pg.toImage();
        } catch (_) {
          return n - 1 < f.vign.length ? f.vign[n - 1] : null;
        }
      });

  /// Éléments trop près du bord : sur chaque face, la bande entre la coupe et la zone de sécurité.
  /// Un bord d'une ou deux couleurs (fond, bande de couleur) ; une autre couleur dans la bande = texte ou logo qui risque d'être coupé.
  Future<void> _controlerBords(_Fic f) async {
    f.bords = null;
    final res = <_Bord>[];
    for (var n = 1; n <= (f.imp == 'RV' ? 2 : 1) && n <= f.total; n++) {
      final im = await _imagePage(f, n);
      if (im == null) continue;
      final bd = await im.toByteData(format: ui.ImageByteFormat.rawRgba);
      if (bd == null) continue;
      final D = bd.buffer.asUint8List(), W = im.width, H = im.height;
      final cotes = _cotes(D, W, H, G![f.g].mm, f.detecte == f.g && f.fp);
      if (cotes.isNotEmpty) res.add(_Bord(n, cotes));
    }
    f.bords = res;
    if (res.isEmpty) f.decale = false;
    _maj();
  }

  List<String> _cotes(Uint8List D, int W, int H, (double, double) gm, bool fp) {
    List<int> pix(int x, int y) {
      final i = (y.clamp(0, H - 1) * W + x.clamp(0, W - 1)) * 4;
      return [D[i], D[i + 1], D[i + 2]];
    }

    int dif(List<int> a, List<int> b) => (a[0] - b[0]).abs() + (a[1] - b[1]).abs() + (a[2] - b[2]).abs();
    final mmW = W > H ? math.max(gm.$1, gm.$2) : math.min(gm.$1, gm.$2), b = fp ? _fp : 0.0, ppm = W / (mmW + 2 * b);
    final coupe = (b * ppm).round(), bande = math.max(2, (_secu * ppm).round()), out = <String>[];
    for (final s in const [('en haut', 0), ('en bas', 1), ('à gauche', 2), ('à droite', 3)]) {
      final horiz = s.$2 < 2, L = horiz ? W : H;
      List<int> at(int p, int d) => horiz ? pix(p, s.$2 == 0 ? coupe + d : H - 1 - coupe - d) : pix(s.$2 == 2 ? coupe + d : W - 1 - coupe - d, p);
      final h = <String, int>{};
      var nb = 0;
      for (var i = coupe + 2; i < L - coupe - 2; i += 2) {
        final p = at(i, 1), k = '${p[0] >> 5},${p[1] >> 5},${p[2] >> 5}';
        h[k] = (h[k] ?? 0) + 1;
        nb++;
      }
      if (nb == 0) continue;
      final top = h.values.toList()..sort((a, z) => z - a);
      if ((top[0] + (top.length > 1 ? top[1] : 0)) / nb < 0.85) continue; // le visuel va jusqu'au bord : c'est voulu
      final fonds = [for (final e in h.entries) if (e.value / nb > 0.03) e.key.split(',').map((x) => int.parse(x) * 32 + 16).toList()];
      var marque = 0, tot = 0;
      for (var i = coupe + bande; i < L - coupe - bande; i += 2) {
        final ref = at(i, 1);
        if (dif(ref, at(i, 2)) > 40) continue;
        for (var j = 3; j < bande; j += 2) {
          tot++;
          final q = at(i, j);
          if (dif(q, ref) > 110 && fonds.every((c) => dif(q, c) > 120)) marque++;
        }
      }
      if (marque > 12 && tot > 0 && marque / tot > 0.004) out.add(s.$1);
    }
    return out;
  }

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

  void _haut() => _defil.hasClients ? _defil.animateTo(0, duration: const Duration(milliseconds: 250), curve: Curves.easeOut) : null;

  // ---------------------------------------------------------------- envoi
  Future<void> _valider(_Fic f) async {
    final v = _var(f)!;
    final champs = {
      'lignes': jsonEncode([
        {'ref': v.ref, 'qte': 1}
      ]),
      'prixAttenduCentimes': '${(v.prix * 100).round()}',
      'panierId': await Api.panierId(),
      'canal': 'appli',
      if (f.decale && (f.bords ?? []).isNotEmpty) 'consigne': 'Texte trop près du bord (${f.bords!.map((b) => '${f.imp == 'RV' ? (b.face == 1 ? 'recto ' : 'verso ') : ''}${b.cotes.join(' et ')}').join(' ; ')}) : l’atelier le décale vers l’intérieur',
    };
    final r = await Api.envoyer('/api/commande-v2/creer', champs, f.chemin, f.nom);
    if (!r.ok || r.m['id'] == null) throw Exception(r.erreur);
    f.srv = {
      'id': r.m['id'].toString(),
      'total': r.m['total'] != null ? centimes(r.m['total']) : (v.prix * 100).round(),
      'detail': _detail(f),
      'delai': r.m['delaiFabrication'] ?? v.delai,
      'titre': cv ? 'Cartes de visite ${G![f.g].nom.toLowerCase()}' : '$_nom ${G![f.g].format}',
    };
    f.etat = 'ok';
  }

  Future<void> _suivant(_Fic f) async {
    if (f.etape != _ap) {
      setState(() {
        f.etape++;
        f.max = math.max(f.max, f.etape);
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
      final d = (f.srv!['detail'] as String).replaceFirst(RegExp(r'^[^·]*· '), '');
      etat.ajouter(Ligne(f.srv!['titre'] as String, '${f.nom} · $d${f.decale ? ' · texte décalé par l’atelier' : ''}', 'assets/img/${cv ? 'cartes' : 'flyers'}.jpg', f.srv!['total'] as int, id: f.srv!['id'] as String, qte: 1));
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

  void _sansFichier() => Navigator.of(context).push(MaterialPageRoute(builder: (_) => Devis(produit: 'Création de ${_nom.toLowerCase()}')));

  // ---------------------------------------------------------------- éléments d'affichage
  Widget _pastille(String t) => Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1), decoration: BoxDecoration(color: kD, borderRadius: BorderRadius.circular(99), border: Border.all(color: const Color(0xFFBFE9A0))), child: Text(t, style: texte(11, c: _vertF, w: FontWeight.w700)));

  Widget _mini(_Fic f, int i) {
    final (lab, coul) = switch (f.etat) {
      'ok' => ('✓ prêt', _vertF),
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
        width: 70,
        child: Column(children: [
          Stack(clipBehavior: Clip.none, children: [
            Container(
              width: 50, height: 58, margin: const EdgeInsets.all(4),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(4), border: Border.all(color: const Color(0xFFCFD6CA))),
              foregroundDecoration: BoxDecoration(borderRadius: BorderRadius.circular(6), border: Border.all(color: contour, width: f.etat == 'ok' || f.etat == 'cur' ? 3 : 2, strokeAlign: BorderSide.strokeAlignOutside)),
              clipBehavior: Clip.antiAlias,
              alignment: Alignment.center,
              child: f.vign.isNotEmpty ? RawImage(image: f.vign.first, fit: BoxFit.contain) : Text('…', style: titre(20, c: kG)),
            ),
            if (f.etat == 'ok')
              Positioned(right: 0, top: 0, child: Container(width: 20, height: 20, alignment: Alignment.center, decoration: BoxDecoration(color: f.etat == 'ok' ? kV : _rouge, shape: BoxShape.circle), child: Text(f.etat == 'ok' ? '✓' : '!', style: titre(11, c: f.etat == 'ok' ? kN : Colors.white)))),
          ]),
          const SizedBox(height: 3),
          Text(f.nom, maxLines: 1, overflow: TextOverflow.ellipsis, style: texte(11, w: FontWeight.w700)),
          Text(lab, maxLines: 1, style: texte(10.5, c: coul, w: f.etat == 'att' ? FontWeight.w500 : FontWeight.w700)),
        ]),
      ),
    );
  }

  Widget _bande(_Fic? f) {
    final info = f != null && f.pret && f.erreur == null;
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 10, 10, 8),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: _bord, width: 1.5)),
      child: Row(children: [
        Flexible(
          child: SizedBox(
            height: 102,
            child: ListView(scrollDirection: Axis.horizontal, shrinkWrap: true, children: [
              for (var i = 0; i < F.length; i++) _mini(F[i], i),
              GestureDetector(
                onTap: envoi ? null : _choisir,
                child: SizedBox(
                  width: 64,
                  child: Column(children: [
                    Container(width: 50, height: 58, margin: const EdgeInsets.all(4), alignment: Alignment.center, decoration: BoxDecoration(borderRadius: BorderRadius.circular(4), border: Border.all(color: const Color(0xFFB9C2B3), width: 2)), child: Text('+', style: titre(24, c: kG))),
                    const SizedBox(height: 3),
                    Text('Ajouter', style: texte(11, w: FontWeight.w700)),
                  ]),
                ),
              ),
            ]),
          ),
        ),
        if (info) ...[
          const SizedBox(width: 6),
          Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text.rich(TextSpan(children: [TextSpan(text: '${pl(f.total, 'page')}${f.total == 2 ? ' : ' : ''}', style: texte(11.5, c: kG)), if (f.total == 2) TextSpan(text: 'recto et verso', style: texte(11.5, w: FontWeight.w700))])),
            if (f.detecte != null) Padding(padding: const EdgeInsets.only(top: 3), child: _pastille('${cv ? G![f.detecte!].sous : G![f.detecte!].format} détecté')),
          ]),
        ],
      ]),
    );
  }

  /// 2.2-E : finition lue dans le nom du papier (pour le dessin)
  String _finDe(String p) {
    final n = p.toLowerCase();
    return n.contains('demi') ? 'demi' : n.contains('satin') ? 'satine' : RegExp(r'brillant|gloss').hasMatch(n) ? 'brillant' : n.contains('mat') ? 'mat' : 'mat';
  }

  Widget _opt(bool on, String t, String? s, String? px, VoidCallback onTap, {String? puce}) => GestureDetector(
        onTap: onTap,
        child: Container(
          margin: const EdgeInsets.only(top: 9),
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: on ? kN : _bord, width: on ? 2 : 1.5), boxShadow: on ? const [BoxShadow(color: kV, spreadRadius: 3)] : null),
          child: Row(children: [
            Container(width: 20, height: 20, decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: on ? kN : const Color(0xFF9AA394), width: on ? 6 : 2))),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(t, style: titre(14.5)),
                if (s != null || puce != null)
                  Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 6, runSpacing: 3, children: [if (s != null) Text(s, style: texte(12.5, c: kG)), if (puce != null) _pastille(puce)]),
              ]),
            ),
            if (px != null) ...[const SizedBox(width: 8), Text(px, style: titre(14.5))],
          ]),
        ),
      );

  Widget _carte(bool on, Widget visuel, String t, String s, VoidCallback onTap, {String? puce}) => GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(8, 10, 8, 10),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: on ? kN : _bord, width: on ? 2 : 1.5), boxShadow: on ? const [BoxShadow(color: kV, spreadRadius: 3)] : null),
          child: Column(children: [
            SizedBox(height: 84, child: Center(child: FittedBox(fit: BoxFit.scaleDown, child: visuel))),
            const SizedBox(height: 8),
            Text(t, style: titre(14)),
            Wrap(alignment: WrapAlignment.center, crossAxisAlignment: WrapCrossAlignment.center, spacing: 5, children: [Text(s, textAlign: TextAlign.center, style: texte(11.5, c: kG)), if (puce != null) _pastille(puce)]),
          ]),
        ),
      );

  Widget _face(_Fic f, int n, double h) => n <= f.vign.length
      ? Container(height: h, decoration: BoxDecoration(border: Border.all(color: const Color(0xFFCFD6CA)), boxShadow: const [BoxShadow(color: Color(0x22000000), blurRadius: 3, offset: Offset(0, 1))]), child: RawImage(image: f.vign[n - 1], fit: BoxFit.contain))
      : Container(height: h, width: h * 0.7, alignment: Alignment.center, decoration: BoxDecoration(border: Border.all(color: const Color(0xFFB9C2B3)), borderRadius: BorderRadius.circular(3)), child: Text('verso\nblanc', textAlign: TextAlign.center, style: texte(10, c: const Color(0xFF9AA394))));

  Widget _s(String t) => Text(t, style: texte(13.5, c: kG));
  Widget _note(String t) => Container(width: double.infinity, margin: const EdgeInsets.only(top: 12), padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: const Color(0xFFF4F5F2), borderRadius: BorderRadius.circular(12)), child: Text(t, style: texte(13, c: kG)));

  // ---------------------------------------------------------------- questions
  (String, List<Widget>) _question(_Fic f) {
    if (!f.pret) return ('Lecture de votre fichier…', [_s('On compte les pages et on mesure votre fichier.'), const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator(color: kN)))]);
    if (f.erreur != null) return ('Ce fichier ne peut pas être lu', [Text(f.erreur!, style: texte(14, c: const Color(0xFFB3261E), w: FontWeight.w700))]);
    final t0 = f.type == 'pdf' ? f.tailles.first : null, mmT = t0 != null ? '${t0.$1.round()} × ${t0.$2.round()} mm' : null;
    switch (f.etape) {
      case 1:
        final intro = f.detecte != null
            ? 'Votre fichier fait ${mmT ?? 'les bonnes proportions'} : c’est ${cv ? 'une carte ${G![f.detecte!].sous}' : 'un ${G![f.detecte!].format}'}${f.fp ? ' avec 3 mm de fond perdu' : ' sans fond perdu'}.'
            : mmT != null
                ? 'Votre fichier fait $mmT : il sera ajusté au format choisi, sans être déformé.'
                : 'Choisissez le format : votre image y sera ajustée, sans être déformée.';
        void choisir(int i) => setState(() {
              if (f.g != i) {
                f.g = i;
                f.pap = '';
                _resoudre(f);
                _controlerBords(f);
              }
            });
        if (cv) {
          return ('Quelle forme ?', [
            _s(intro),
            const SizedBox(height: 12),
            LayoutBuilder(builder: (_, bc) {
              final w = (bc.maxWidth - 10) / 2;
              return Wrap(spacing: 10, runSpacing: 10, children: [
                for (var i = 0; i < G!.length; i++)
                  SizedBox(
                    width: w,
                    child: _carte(f.g == i, _CarteDessin(f.vign.isNotEmpty ? f.vign.first : null, G![i].mm, G![i].arrondi), G![i].nom, '${G![i].sous} · dès ${_eur0(G![i].des)}', () => choisir(i)),
                  ),
              ]);
            }),
          ]);
        }
        return ('Quel format ?', [
          _s(intro),
          if (RegExp('table', caseSensitive: false).hasMatch(G!.first.produit)) Padding(padding: const EdgeInsets.only(top: 8), child: Text('À côté d’une assiette', style: texte(13, w: FontWeight.w700))),
          GrilleV([
            for (var i = 0; i < G!.length; i++)
              CarteV(f.g == i, VFormat(G![i].mm.$1, G![i].mm.$2, G!.fold(0.0, (m, g) => math.max(m, math.max(g.mm.$1, g.mm.$2))), img: f.vign.isNotEmpty ? f.vign.first : null, on: f.g == i, repere: RegExp('table', caseSensitive: false).hasMatch(G![i].produit) ? 'assiette' : null, boite: 100), G![i].format,
                  sous: '${G![i].sous}${G![i].format.toLowerCase() == 'a6' ? ' · carte postale' : G![i].format.toLowerCase() == 'dl' ? ' · format enveloppe' : G![i].format.toLowerCase() == 'a5' ? ' · moitié d’un A4' : G![i].format.toLowerCase() == 'a4' ? ' · feuille classique' : ''}', px: 'dès ${_eur0(G![i].des)}', puce: f.detecte == i ? 'détecté' : null, onTap: () => choisir(i)),
          ]),
        ]);
      case 2:
        final I = _imps(f);
        return ('Recto seul ou recto verso ?', [
          if (f.total == 2) _s('Votre PDF a 2 pages : on imprime la 1ʳᵉ devant, la 2ᵉ derrière.') else _s('Votre fichier a une page.'),
          const SizedBox(height: 12),
          Row(children: [
            for (final k in I) ...[
              if (k != I.first) const SizedBox(width: 10),
              Expanded(
                child: _carte(
                  f.imp == k,
                  Row(mainAxisSize: MainAxisSize.min, children: [_face(f, 1, 70), if (k == 'RV') ...[const SizedBox(width: 5), _face(f, 2, 70)]]),
                  k == 'RV' ? 'Recto verso' : 'Recto seul',
                  'dès ${_eur0(_lots(f, imp: k, pap: _paps(f, k).firstOrNull).firstOrNull?.prix ?? 0)}${k == 'RV' && f.total == 2 ? ' ·' : ''}',
                  () => setState(() {
                    f.imp = k;
                    _resoudre(f);
                    _controlerBords(f);
                  }),
                  puce: k == 'RV' && f.total == 2 ? '2 pages' : null,
                ),
              ),
            ],
          ]),
          if (f.imp == 'RV' && f.total < 2)
            _note('Votre fichier n’a qu’une page : pour un recto verso, déposez un PDF de 2 pages (le recto puis le verso), ou choisissez « Recto seul ».')
          else if (f.imp == 'R' && f.total == 2)
            _note('En recto seul, seule la page 1 est imprimée.')
          else if (I.length < 2)
            _note('Seule possibilité pour ce format.')
          else
            _note('Un seul fichier d’une page et vous voulez un verso ? Déposez un PDF de 2 pages : le recto puis le verso.'),
        ]);
      case 3:
        final P = _paps(f);
        return ('Quel papier ?', [
          _s('Les papiers proposés par l’atelier pour ce format.'),
          GrilleV([
            for (var i = 0; i < P.length; i++)
              CarteV(f.pap == P[i], Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
                VPapier(_finDe(P[i]), img: f.vign.isNotEmpty ? f.vign.first : null, on: f.pap == P[i]),
                if (grammageDe(P[i]) > 0) ...[const SizedBox(width: 8), Padding(padding: const EdgeInsets.only(bottom: 4), child: SizedBox(width: 34, child: FittedBox(child: vEpaisseur(grammageDe(P[i]), on: f.pap == P[i]))))],
              ]), _papNom(P[i]),
                  sous: switch (_finDe(P[i])) { 'mat' => 'sans reflet', 'demi' => 'léger reflet', 'brillant' => 'couleurs éclatantes', 'satine' => 'toucher doux', _ => i == 0 ? 'le plus courant' : '' },
                  px: _var(f, pap: P[i]) != null ? _eur(_var(f, pap: P[i])!.prix) : null,
                  onTap: () => setState(() {
                        f.pap = P[i];
                        _resoudre(f);
                      })),
          ]),
          _note('Prix pour ${_mil(f.qte)} ${_un}s. Le prix change avec la quantité à la question suivante.'),
        ]);
      case 4:
        final L = _lots(f);
        _Var? best;
        for (final v in L) {
          if (best == null || v.prix / v.qte < best.prix / best.qte) best = v;
        }
        return ('Combien de ${_un}s ?', [
          _s('Plus vous en prenez, moins ${_m.$6} coûte.'),
          for (final v in L)
            _opt(f.qte == v.qte, '${_mil(v.qte)} ${_un}s', 'soit ${_eurU(v.prix / v.qte)} ${cv ? 'la' : 'le'} $_un', _eur(v.prix), () => setState(() => f.qte = v.qte), puce: v == best && L.length > 2 ? 'meilleur prix' : null),
          if (_var(f) != null && _var(f)!.delai > 0) _note('Prêts en ${_var(f)!.delai} jours ouvrés · retrait à l’atelier de Chauché, livraison ou point relais.'),
        ]);
      default:
        return ('', [..._apercu(f), const SizedBox(height: 14), Text('Vérification', style: titre(16)), ..._verifs(f)]);
    }
  }

  List<Widget> _apercu(_Fic f) {
    final faces = f.imp == 'RV' ? [1, 2] : [1], g = G![f.g];
    final t0 = f.type == 'pdf' ? f.tailles.first : (f.pxW.toDouble(), f.pxH.toDouble());
    final paysage = t0.$1 > t0.$2 * 1.02;
    final mm = paysage ? (math.max(g.mm.$1, g.mm.$2), math.min(g.mm.$1, g.mm.$2)) : (math.min(g.mm.$1, g.mm.$2), math.max(g.mm.$1, g.mm.$2));
    final b = f.detecte == f.g && f.fp ? _fp : 0.0;
    return [
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: const Color(0xFFF0F2EE), borderRadius: BorderRadius.circular(12)),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (final n in faces) ...[
            if (n == 2) const SizedBox(width: 12),
            Flexible(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxHeight: paysage ? 150 : 200),
                child: AspectRatio(
                  aspectRatio: (mm.$1 + 2 * b) / (mm.$2 + 2 * b),
                  child: FutureBuilder<ui.Image?>(
                    future: n <= f.total ? _imagePage(f, n) : Future.value(null),
                    builder: (_, s) => Container(
                      decoration: const BoxDecoration(boxShadow: [BoxShadow(color: Color(0x33000000), blurRadius: 14, offset: Offset(0, 5))]),
                      child: CustomPaint(painter: _Coupe(s.data, mm.$1 + 2 * b, b, _secu, g.arrondi, (f.bords ?? []).where((x) => x.face == n).expand((x) => x.cotes).toList(), n > f.total)),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ]),
      ),
      const SizedBox(height: 8),
      Wrap(alignment: WrapAlignment.center, spacing: 14, children: [
        Text.rich(TextSpan(children: [TextSpan(text: '- - - ', style: texte(12, c: _rouge, w: FontWeight.w800)), TextSpan(text: 'coupe', style: texte(12, c: kG))])),
        Text.rich(TextSpan(children: [TextSpan(text: '····· ', style: texte(12, c: const Color(0xFF8A5A00), w: FontWeight.w800)), TextSpan(text: 'zone de sécurité · ${_secu.round()} mm du bord', style: texte(12, c: kG))])),
      ]),
    ];
  }

  List<Widget> _verifs(_Fic f) {
    final L = <(String, String)>[], g = G![f.g];
    if (f.detecte == f.g) {
      L.add(('v', '${cv ? g.sous : '${g.format} (${g.mm.$1.round()} × ${g.mm.$2.round()})'}${f.fp ? ' avec fond perdu de 3 mm : parfait' : ' sans fond perdu'}'));
      if (!f.fp) L.add(('o', 'Sans fond perdu, un fin liseré blanc peut apparaître à la coupe si votre visuel va jusqu’au bord.'));
    } else if (f.type == 'pdf') {
      L.add(('o', 'Votre fichier fait ${f.tailles.first.$1.round()} × ${f.tailles.first.$2.round()} mm : il sera ajusté en ${cv ? g.sous : g.format}, sans être déformé.'));
    }
    if (f.type == 'img') {
      final ppp = (math.min(f.pxW, f.pxH) / (math.min(g.mm.$1, g.mm.$2) / 25.4)).round();
      L.add(ppp < 200 ? ('o', 'Image un peu légère ($ppp ppp) : elle peut paraître floue. Il faut idéalement 300 ppp.') : ('v', 'Image nette : ${math.min(ppp, 300)} ppp'));
    }
    L.add(('v', f.imp == 'RV' ? (f.total == 2 ? '2 pages : recto et verso' : '1 page : le verso reste blanc') : 'Recto seul'));
    if (f.bords == null) {
      L.add(('o', 'On vérifie les bords…'));
    } else {
      for (final b in f.bords!) {
        L.add(('o', '${f.imp == 'RV' ? (b.face == 1 ? 'Recto : u' : 'Verso : u') : 'U'}n texte ou un élément est collé au bord ${b.cotes.join(' et ')}, il risque d’être coupé.'));
      }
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
      if ((f.bords ?? []).isNotEmpty) ...[
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: _choix(f.decale, 'On le décale pour moi', 'gratuit, sans retard', () => setState(() => f.decale = true))),
          const SizedBox(width: 8),
          Expanded(child: _choix(false, 'Je change le fichier', 'nouvelle version', () => _choisir(remplace: f))),
        ]),
      ],
    ];
  }

  Widget _choix(bool on, String t, String s, VoidCallback onTap) => GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: on ? kN : _bord, width: on ? 2 : 1.5), boxShadow: on ? const [BoxShadow(color: kV, spreadRadius: 3)] : null),
          child: Column(children: [Text(t, textAlign: TextAlign.center, style: titre(13)), Text(s, textAlign: TextAlign.center, style: texte(11.5, c: kG))]),
        ),
      );

  // ---------------------------------------------------------------- écran
  @override
  Widget build(BuildContext context) {
    const sous = 'mes fichiers';
    if (G == null) return Scaffold(backgroundColor: const Color(0xFFF4F6F2), body: Column(children: [EnteteM(_nom, sous, ligne: true), const Expanded(child: Center(child: CircularProgressIndicator(color: kN)))]));
    if (G!.isEmpty) return Scaffold(backgroundColor: const Color(0xFFF4F6F2), body: Column(children: [EnteteM(_nom, sous, ligne: true), Expanded(child: Center(child: Padding(padding: const EdgeInsets.all(24), child: Text('Ce service sera bientôt disponible.', style: texte(15, c: kG)))))]));
    _etats();
    final f = cur >= 0 && cur < F.length ? F[cur] : null;
    final nOk = F.where((x) => x.etat == 'ok').length, tous = F.isNotEmpty && nOk == F.length;
    final totalOk = F.fold<int>(0, (a, x) => a + (x.etat == 'ok' ? x.srv!['total'] as int : 0));
    final corps = <Widget>[];
    if (_modif != null) corps.add(const BandeauModif());
    final lien = GestureDetector(
      onTap: _sansFichier,
      child: Padding(
        padding: const EdgeInsets.only(top: 16),
        child: Text('Je n’ai pas de fichier : l’atelier crée ${_m.$4} (devis gratuit)', style: texte(13, w: FontWeight.w700).copyWith(decoration: TextDecoration.underline, decorationColor: kV, decorationThickness: 3)),
      ),
    );
    if (F.isEmpty) {
      corps.addAll([
        Row(children: [
          Transform(transform: Matrix4.skewX(-0.3), child: Container(width: 6, height: 24, color: kV)),
          const SizedBox(width: 10),
          Flexible(child: Text('Imprimer mes ${_nom.toLowerCase()}', style: titre(22))),
        ]),
        const SizedBox(height: 6),
        _s('${cv ? 'Cartes ${G!.map((g) => g.nom.toLowerCase()).join(' ou ')}' : '$_nom ${G!.map((g) => g.format).join(', ')}'}, recto ou recto verso. Déposez un ou plusieurs fichiers : on reconnaît le format tout seul.'),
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
              Text('PDF d’une page (recto) ou de deux pages (recto verso), JPEG ou PNG', textAlign: TextAlign.center, style: texte(13, c: kG)),
            ]),
          ),
        ),
        lien,
      ]);
    } else {
      corps.add(_bande(f));
      corps.add(const SizedBox(height: 12));
      if (f != null && f.etat != 'ok' && f.pret && f.erreur == null) corps.addAll([_etapes(f), const SizedBox(height: 12)]);
      if (tous || (f != null && f.etat == 'ok')) {
        final liste = tous ? F : [f!];
        corps.add(Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
          decoration: BoxDecoration(color: kD, borderRadius: BorderRadius.circular(14)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('✓ ${liste.length > 1 ? 'Fichiers validés' : 'Fichier validé'}', style: texte(14.5, c: _vertF, w: FontWeight.w700)),
            for (final x in liste)
              Container(
                padding: const EdgeInsets.symmetric(vertical: 9),
                decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Color(0xFFDCEBCF)))),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [Expanded(child: Text(x.nom, style: texte(13.5, w: FontWeight.w600))), Text(euros(x.srv!['total'] as int), style: titre(14.5))]),
                  const SizedBox(height: 4),
                  Text('${x.srv!['detail']}${x.decale ? ' · l’atelier décale le texte du bord' : ''}', style: texte(12.5, c: kG)),
                ]),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(children: [Expanded(child: Text('Prêts en ${liste.map((x) => x.srv!['delai'] as int? ?? 0).reduce(math.max)} jours ouvrés', style: texte(12.5, c: kG))), Text('TTC', style: texte(12.5, c: kG))]),
            ),
          ]),
        ));
        corps.add(_note('Vous pouvez ajouter ${_m.$5} avec le + : chacun a ses propres réglages.'));
        if (!tous) {
          corps.add(const SizedBox(height: 12));
          corps.add(Row(children: [
            Expanded(child: _bouton('Modifier les réglages', () => setState(() {
                  f!.etat = 'cur';
                  f.srv = null;
                  f.etape = 1;
                }))),
            const SizedBox(width: 10),
            Expanded(child: _bouton('Retirer ce fichier', _retirer)),
          ]));
        }
      } else if (f != null) {
        final q = _question(f);
        corps.addAll([
          if (f.pret && f.erreur == null && f.etape != _ap) barreEtapes(f.etape, 5, f.nom),
          if (q.$1.isNotEmpty) ...[const SizedBox(height: 4), Text(q.$1, style: titre(19)), const SizedBox(height: 8)],
          ...q.$2,
        ]);
        if (f.etape == 1 || !f.pret || f.erreur != null) corps.add(lien);
      }
      if (err != null) corps.add(Padding(padding: const EdgeInsets.only(top: 10), child: Text(err!, style: texte(13.5, c: const Color(0xFFB3261E), w: FontWeight.w700))));
    }

    Widget? bas;
    if (F.isEmpty) {
      bas = null;
    } else if (tous) {
      bas = _bas(Icons.add, '${_modif != null ? 'Enregistrer dans le panier' : (_modif != null ? 'Enregistrer dans le panier' : 'Ajouter au panier')} · ${euros(totalOk)}', _auPanier, envoi ? null : _choisir, info: 'Total ${euros(totalOk)} TTC');
    } else if (f != null && f.etat == 'ok') {
      final j = F.indexWhere((x) => x.etat != 'ok');
      bas = _bas(null, 'Régler ${F[j].nom}', () => setState(() => cur = j), null);
    } else if (f != null) {
      final ok = f.pret && f.erreur == null, v = ok ? _var(f) : null;
      const nomsQ = {2: 'impression', 3: 'papier', 4: 'quantité', 5: 'aperçu'};
      final bloque = !ok || v == null || (f.etape == 2 && f.imp == 'RV' && f.total < 2) || (f.etape == _ap && (f.bords == null || (f.bords!.isNotEmpty && !f.decale)));
      final lab = envoi ? 'Envoi du fichier…' : f.etape == _ap ? 'Valider ce fichier ✓' : 'Question suivante : ${nomsQ[f.etape + 1]}';
      final info = !ok
          ? null
          : switch (f.etape) {
              1 => cv ? 'Prix TTC · prêtes en ${v?.delai ?? 3} jours ouvrés' : 'Prix TTC, livraison ou retrait à Chauché',
              2 => '${cv ? G![f.g].sous : G![f.g].format} · ${f.imp == 'RV' ? 'recto verso' : 'recto'}',
              3 => '${cv ? G![f.g].sous : G![f.g].format} · ${f.imp == 'RV' ? 'recto verso' : 'recto'} · ${_papNom(f.pap).toLowerCase()}',
              4 => '${_mil(f.qte)} ${_un}s · ${_eur(v?.prix ?? 0)} TTC',
              _ => cv ? '${_mil(f.qte)} cartes · ${_papNom(f.pap).toLowerCase()} · ${_eur(v?.prix ?? 0)} TTC' : '${f.imp == 'RV' ? 'Recto et verso tels qu’ils seront coupés' : widget.type == 'flyer' ? 'Votre flyer tel qu’il sera coupé' : 'Votre impression telle qu’elle sera coupée'} · ${_eur(v?.prix ?? 0)}',
            };
      bas = _bas(f.etape <= 1 || !ok ? Icons.delete_outline : Icons.arrow_back, lab, !bloque && !envoi ? () => _suivant(f) : null, envoi ? null : (f.etape <= 1 || !ok ? _retirer : () => setState(() {
            f.etape--;
            err = null;
          })), info: info);
    }
    return PopScope(
      canPop: f == null || f.etat == 'ok' || f.etape <= 1 || !f.pret || f.erreur != null,
      onPopInvokedWithResult: (pop, _) {
        if (!pop && f != null && f.etape > 1) setState(() => f.etape--);
      },
      child: Scaffold(
        backgroundColor: const Color(0xFFF4F6F2),
        body: Column(children: [
          EnteteM(_nom, sous, ligne: true),
          Expanded(child: ListView(controller: _defil, padding: const EdgeInsets.fromLTRB(16, 12, 16, 20), children: corps)),
        ]),
        bottomNavigationBar: bas,
      ),
    );
  }

  Widget _etapes(_Fic f) {
    final noms = [cv ? 'Forme' : 'Format', 'Impression', 'Papier', 'Quantité', 'Aperçu'];
    return SizedBox(
      height: 30,
      child: ListView(scrollDirection: Axis.horizontal, children: [
        for (var j = 1; j <= 5; j++)
          GestureDetector(
            onTap: j <= f.max ? () => setState(() {
                  f.etape = j;
                  err = null;
                }) : null,
            child: Container(
              margin: const EdgeInsets.only(right: 6),
              padding: const EdgeInsets.symmetric(horizontal: 11),
              alignment: Alignment.center,
              decoration: BoxDecoration(color: j == f.etape ? kN : j <= f.max ? kD : const Color(0xFFE6EAE1), borderRadius: BorderRadius.circular(99)),
              child: Text('${j < f.etape ? '✓ ' : ''}${noms[j - 1]}', style: texte(12, c: j == f.etape ? kV : j <= f.max ? _vertF : kG, w: FontWeight.w700)),
            ),
          ),
      ]),
    );
  }

  Widget _bouton(String t, VoidCallback? onTap) => GestureDetector(
        onTap: onTap,
        child: Container(height: 46, alignment: Alignment.center, decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: kN, width: 1.5)), child: Text(t, style: titre(14.5))),
      );

  Widget _bas(IconData? icone, String label, VoidCallback? onTap, VoidCallback? retour, {String? info}) => Container(
        color: Colors.white,
        padding: EdgeInsets.fromLTRB(16, 10, 16, 12 + MediaQuery.of(context).padding.bottom),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (info != null) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(info, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis, style: texte(12.5, c: kG, w: FontWeight.w600))),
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

/// Petite carte de visite (forme) : la miniature du fichier, coins droits ou arrondis
class _CarteDessin extends StatelessWidget {
  final ui.Image? im;
  final (double, double) mm;
  final bool arrondi;
  const _CarteDessin(this.im, this.mm, this.arrondi);
  @override
  Widget build(BuildContext context) {
    final w = 104.0, h = w * math.min(mm.$1, mm.$2) / math.max(mm.$1, mm.$2);
    return Container(
      width: w, height: h,
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(arrondi ? 10 : 2), border: Border.all(color: const Color(0xFFCFD6CA)), boxShadow: const [BoxShadow(color: Color(0x22000000), blurRadius: 4, offset: Offset(0, 2))]),
      clipBehavior: Clip.antiAlias,
      child: im != null ? RawImage(image: im, fit: BoxFit.cover) : null,
    );
  }
}

/// Une face telle qu'elle sera coupée : fond perdu voilé, coupe en tirets rouges (arrondie pour les coins arrondis),
/// zone de sécurité en pointillés, et en orange le bord où un élément est trop près
class _Coupe extends CustomPainter {
  final ui.Image? im;
  final double largeurMm, fp, secu;
  final bool arrondi, blanc;
  final List<String> cotes;
  _Coupe(this.im, this.largeurMm, this.fp, this.secu, this.arrondi, this.cotes, this.blanc);
  @override
  void paint(Canvas cv, Size s) {
    final px = s.width / largeurMm, cp = fp * px;
    cv.drawRect(Offset.zero & s, Paint()..color = Colors.white);
    if (im != null) {
      final iw = im!.width.toDouble(), ih = im!.height.toDouble(), sc = math.max(s.width / iw, s.height / ih);
      cv.drawImageRect(im!, Rect.fromLTWH(0, 0, iw, ih), Rect.fromLTWH((s.width - iw * sc) / 2, (s.height - ih * sc) / 2, iw * sc, ih * sc), Paint()..filterQuality = FilterQuality.medium);
    } else if (blanc) {
      final t = TextPainter(text: const TextSpan(text: 'verso blanc', style: TextStyle(color: Color(0xFF9AA394), fontSize: 11, fontWeight: FontWeight.w600)), textDirection: TextDirection.ltr)..layout();
      t.paint(cv, Offset((s.width - t.width) / 2, (s.height - t.height) / 2));
    }
    if (cp > 0) {
      final voile = Paint()..color = const Color(0x8CFFFFFF);
      cv.drawRect(Rect.fromLTWH(0, 0, s.width, cp), voile);
      cv.drawRect(Rect.fromLTWH(0, s.height - cp, s.width, cp), voile);
      cv.drawRect(Rect.fromLTWH(0, cp, cp, s.height - 2 * cp), voile);
      cv.drawRect(Rect.fromLTWH(s.width - cp, cp, cp, s.height - 2 * cp), voile);
    }
    void tirets(Path p, Color c, double t, double vide) {
      final pt = Paint()
        ..color = c
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.3;
      for (final m in p.computeMetrics()) {
        for (var d = 0.0; d < m.length; d += t + vide) {
          cv.drawPath(m.extractPath(d, math.min(d + t, m.length)), pt);
        }
      }
    }

    final coupe = Rect.fromLTWH(cp, cp, s.width - 2 * cp, s.height - 2 * cp);
    tirets(Path()..addRRect(RRect.fromRectAndRadius(coupe, Radius.circular(arrondi ? 3.5 * px : 0))), const Color(0xFFE5322D), 5, 4);
    final z = secu * px;
    tirets(Path()..addRect(coupe.deflate(z)), const Color(0xFF8A5A00), 2, 3);
    final o = Paint()
      ..color = const Color(0xFFF07A1A)
      ..strokeWidth = 3;
    for (final c in cotes) {
      switch (c) {
        case 'en haut':
          cv.drawLine(Offset(cp, cp + 2), Offset(s.width - cp, cp + 2), o);
        case 'en bas':
          cv.drawLine(Offset(cp, s.height - cp - 2), Offset(s.width - cp, s.height - cp - 2), o);
        case 'à gauche':
          cv.drawLine(Offset(cp + 2, cp), Offset(cp + 2, s.height - cp), o);
        case 'à droite':
          cv.drawLine(Offset(s.width - cp - 2, cp), Offset(s.width - cp - 2, s.height - cp), o);
      }
    }
    cv.drawRect((Offset.zero & s).deflate(0.5), Paint()
      ..color = const Color(0x1F000000)
      ..style = PaintingStyle.stroke);
  }

  @override
  bool shouldRepaint(covariant _Coupe o) => true;
}
