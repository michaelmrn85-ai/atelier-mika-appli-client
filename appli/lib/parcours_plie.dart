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

/// Livrets et catalogues, dépliants : nouveau parcours (maquette AL, validée le 22/12/2026), le même que sur le site (livrets.html, depliants.html).
/// Livrets : format (A5 ou A4, reconnu) · pages (par 4 ; s'il en manque, des pages blanches à la fin) · couleur de l'intérieur · papier de couverture · quantité · aperçu feuilleté.
/// Dépliants : format plié (A5 ou A4 fermé, reconnu) · impression · papier · quantité · aperçu des 2 faces avec la ligne de pli.
/// Les prix viennent du serveur (tarifs de la Gestion) ; il les confirme à la validation.

const _rouge = Color(0xFFE5322D);
const _vertF = Color(0xFF2E6B00);
const _bord = Color(0xFFDFE4DB);
const _fp = 3.0, _secu = 5.0;
String _eur(num v) => '${((v * 100).round() / 100).toStringAsFixed(2).replaceAll('.', ',')} €';
String _eur0(num v) => _eur(v).replaceAll(',00 €', ' €');

// Maquette AM : nom et couleur des papiers, tels que la Gestion les donne
final _pNom = <String, String>{};
final _pCoul = <String, Color>{};
Color _hex(String h) => RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(h) ? Color(int.parse('FF${h.substring(1)}', radix: 16)) : Colors.white;
String _papNom(String c) => _pNom[c] ?? '$c g';
Color _papCoul(String c) => _pCoul[c] ?? Colors.white;
int _gPap(String c) => int.tryParse(RegExp(r'\d+').firstMatch(_papNom(c))?.group(0) ?? '') ?? 0;

class _Grp {
  final String type, nom, sous;
  final String? format;
  final (double, double) mm, ouvert;
  final List<String> papiers;
  final int pagesMin, pagesMax, delai;
  _Grp(this.type, this.format, this.nom, this.sous, this.mm, this.ouvert, this.papiers, this.pagesMin, this.pagesMax, this.delai);
}

class _Bord {
  final int page;
  final List<String> cotes;
  final bool pli;
  _Bord(this.page, this.cotes, this.pli);
}

class _Fic {
  final String chemin, nom;
  int total = 0;
  final tailles = <(double, double)>[];
  final vign = <ui.Image>[];
  final couleurs = <bool>[];
  bool pret = false, fp = false, doubles = false;
  String? erreur;
  int? detecte;
  String etat = 'att';
  int etape = 1, max = 1, g = 0, qte = 10, pages = 0, vu = 0;
  String couleur = 'couleur', papier = '';
  bool? blanches;
  Map<String, dynamic>? srv;
  List<_Bord>? bords;
  bool decale = false;
  _Fic(this.chemin, this.nom);
}

class ParcoursPlie extends StatefulWidget {
  final String type; // livret | depliant
  const ParcoursPlie({super.key, required this.type});
  @override
  State<ParcoursPlie> createState() => _ParcoursPlieState();
}

class _ParcoursPlieState extends State<ParcoursPlie> {
  String? _modif; // maquette AR : ligne du panier en cours de modification
  List<_Grp>? G;
  final F = <_Fic>[];
  int cur = -1;
  bool envoi = false;
  String? err;
  final _pages = <String, Future<ui.Image?>>{};
  final _px = <String, int?>{};
  final _defil = ScrollController();

  bool get dep => widget.type == 'depliant';
  String get _nom => dep ? 'Dépliants' : 'Livrets et catalogues';
  String get _un => dep ? 'dépliant' : 'livret';
  List<String> get _etapes => dep ? const ['Format', 'Impression', 'Papier', 'Quantité', 'Aperçu'] : const ['Format', 'Pages', 'Impression', 'Papier', 'Quantité', 'Aperçu'];
  int get _n => _etapes.length;
  String _e(_Fic f) => _etapes[f.etape - 1];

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
      final y = _Fic(ch, nom);
      F.add(y);
      an.add(_analyser(y));
    }
    setState(() => cur = F.isEmpty ? -1 : 0);
    await Future.wait(an);
    if (!mounted) return;
    for (final f in F) {
      if (f.erreur != null) continue;
      final g = G!.indexWhere((y) => y.type == '${x['type']}' && (y.format == null || x['format'] == null || y.format == '${x['format']}'));
      if (g >= 0) f.g = g;
      if (x['couleur'] != null) f.couleur = '${x['couleur']}';
      if (G![f.g].papiers.contains('${x['papier']}')) f.papier = '${x['papier']}';
      f.qte = math.max(1, ((x['qte'] as num?)?.toInt() ?? 1));
      if (x['pages'] is num) f.pages = (x['pages'] as num).toInt();
      if (x['blanches'] == true) f.blanches = true;
      f.etape = _n;
      f.max = _n;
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
    Map? fiche(String fam) => P.whereType<Map>().where((p) => p['famille'] == fam && p['actifAppli'] != false && p['actif'] != false).firstOrNull;
    int n(dynamic v, int d) => v is num ? v.toInt() : d;
    final l = <_Grp>[];
    // Maquette AM : papiers tenus par la Gestion (nom, couleur) ; repli sur les grammages d'avant si la fiche n'en dit rien
    List<String> papiers(dynamic liste, List<String> repli) {
      if (liste is List && liste.isNotEmpty) {
        final out = <String>[];
        for (final x in liste.whereType<Map>()) {
          final c = '${x['code']}';
          _pNom[c] = '${x['nom'] ?? '$c g'}';
          _pCoul[c] = _hex('${x['couleur'] ?? ''}');
          out.add(c);
        }
        return out;
      }
      return repli;
    }
    const pap = ['80', '90', '100', '120', '160', '200'];
    if (dep) {
      final d = fiche('depliant');
      if (d != null) {
        l.add(_Grp('depliant', 'a5', 'A5 fermé', 'A4 plié en 2', (148, 210), (297, 210), papiers(d['papiers'], pap), 0, 0, n(d['delai'], 1)));
        l.add(_Grp('depliant', 'a4', 'A4 fermé', 'A3 plié en 2', (210, 297), (420, 297), papiers(d['papiersA4'], const ['100', '120', '160', '200']), 0, 0, n(d['delai'], 1)));
      }
    } else {
      final a = fiche('livret'), c = fiche('catalogue');
      if (a != null) l.add(_Grp('livret', null, 'Livret A5', '14,8 × 21 cm fermé · agrafé', (148, 210), (297, 210), papiers(a['papiers'], pap), n(a['pagesMin'], 8), n(a['pagesMax'], 80), n(a['delai'], 1)));
      if (c != null) l.add(_Grp('catalogue', null, 'Catalogue A4', '21 × 29,7 cm fermé · agrafé', (210, 297), (420, 297), papiers(c['papiers'], const ['100', '120', '160', '200']), n(c['pagesMin'], 8), n(c['pagesMax'], 80), n(c['delai'], 1)));
    }
    if (!mounted) return;
    setState(() => G = l);
  }

  // ---------------------------------------------------------------- prix (serveur, tarifs de l'appli)
  int? _prix(_Fic f, {int? g, String? couleur, String? papier, int? qte, int? pages}) {
    final gr = G![g ?? f.g];
    final ligne = {
      'nature': 'replie', 'type': gr.type, if (gr.format != null) 'format': gr.format, 'pages': dep ? 2 : (pages ?? f.pages),
      'couleur': couleur ?? f.couleur, 'papier': papier ?? (gr.papiers.contains(f.papier) ? f.papier : gr.papiers.first), 'qte': qte ?? f.qte,
    };
    final k = jsonEncode(ligne);
    if (_px.containsKey(k)) return _px[k];
    _px[k] = null;
    Api.post('/api/commande-v2/estimer-appli', {'lignes': [ligne]}).then((r) {
      _px[k] = r.ok && r.m['net'] != null ? centimes(r.m['net']) : -1;
      _maj();
    });
    return null;
  }

  String _pxT(int? c) => c == null ? '…' : c < 0 ? '—' : euros(c);
  String _detail(_Fic f) {
    final g = G![f.g];
    return '${dep ? 'Dépliant ${g.nom}' : '${g.nom} · ${f.pages} pages'} · ${f.couleur == 'couleur' ? (dep ? 'couleur' : 'intérieur couleur') : 'noir et blanc'} · ${dep ? '' : 'couverture '}${_papNom(f.papier)} · ${f.qte} ex.';
  }

  // ---------------------------------------------------------------- fichiers et analyse
  Future<void> _choisir({_Fic? remplace}) async {
    final r = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: const ['pdf'], allowMultiple: remplace == null);
    if (r == null || !mounted) return;
    final n = F.length;
    for (final p in r.files) {
      if (p.path == null) continue;
      final x = _Fic(p.path!, p.name);
      if (remplace != null) {
        x
          ..g = remplace.g
          ..couleur = remplace.couleur
          ..papier = remplace.papier
          ..qte = remplace.qte
          ..etape = dep ? _n : 2
          ..max = _n;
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

  Future<bool> _enCouleur(ui.Image im) async {
    final bd = await im.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (bd == null) return false;
    final d = bd.buffer.asUint8List();
    var n = 0, t = 0;
    for (var i = 0; i < d.length; i += 16) {
      t++;
      final mx = math.max(d[i], math.max(d[i + 1], d[i + 2])), mn = math.min(d[i], math.min(d[i + 1], d[i + 2]));
      if (mx - mn > 40) n++;
    }
    return t > 0 && n / t > 0.004;
  }

  Future<void> _analyser(_Fic f, {bool garder = false}) async {
    try {
      if (await File(f.chemin).length() > 200 * 1024 * 1024) throw Exception('« ${f.nom} » dépasse 200 Mo : envoyez-nous un fichier plus léger.');
      final octets = await File(f.chemin).readAsBytes();
      const dpi = 18.0;
      await for (final pg in Printing.raster(octets, dpi: dpi)) {
        f.total++;
        if (dep && f.total > 2) throw Exception('Votre fichier contient plus de 2 pages. Un dépliant se dépose en 2 pages : l’extérieur (dos à gauche, couverture à droite) puis l’intérieur.');
        f.tailles.add((pg.width * 25.4 / dpi, pg.height * 25.4 / dpi));
        final im = await pg.toImage();
        f.vign.add(im);
        f.couleurs.add(await _enCouleur(im));
        if (f.total % 8 == 1) _maj();
      }
      if (f.total == 0) throw Exception('Impossible de lire « ${f.nom} ». Vérifiez le fichier.');
      if (dep && f.total != 2) throw Exception('Votre fichier a 1 page. Un dépliant se dépose en 2 pages : l’extérieur puis l’intérieur.');
      final t = f.tailles.first;
      for (var i = 0; i < G!.length && f.detecte == null; i++) {
        final m = dep ? G![i].ouvert : G![i].mm;
        for (final b in [0.0, _fp]) {
          final w = m.$1 + 2 * b, h = m.$2 + 2 * b;
          if (f.detecte == null && (((t.$1 - w).abs() < 3 && (t.$2 - h).abs() < 3) || ((t.$1 - h).abs() < 3 && (t.$2 - w).abs() < 3))) {
            f.detecte = i;
            f.fp = b > 0;
          }
        }
      }
      if (f.detecte == null && !dep && t.$1 > t.$2 * 1.2) f.doubles = true;
      if (!garder) {
        if (f.detecte != null) f.g = f.detecte!;
        f.papier = G![f.g].papiers.first;
        if (!dep) f.couleur = f.total <= 2 || f.couleurs.sublist(1, f.total - 1).any((x) => x) ? 'couleur' : 'nb';
      }
      if (!dep) f.pages = ((f.total + 3) ~/ 4) * 4;
      if (garder && !dep) f.blanches = f.total % 4 != 0 ? true : null;
    } catch (e) {
      f.erreur = e is Exception ? e.toString().replaceFirst('Exception: ', '') : 'Impossible de lire « ${f.nom} ». Vérifiez le fichier.';
    }
    f.pret = true;
    _maj();
    if (f.erreur == null) _controler(f);
  }

  void _maj() {
    if (mounted) setState(() {});
  }

  Future<ui.Image?> _imagePage(_Fic f, int n, [double cote = 700]) => _pages.putIfAbsent('${f.chemin}:$n:$cote', () async {
        try {
          final t = f.tailles[n - 1], dpi = (cote / (math.max(t.$1, t.$2) / 25.4)).clamp(15.0, 300.0);
          final pg = await Printing.raster(await File(f.chemin).readAsBytes(), pages: [n - 1], dpi: dpi).first;
          return await pg.toImage();
        } catch (_) {
          return n - 1 < f.vign.length ? f.vign[n - 1] : null;
        }
      });

  /// Un élément d'une autre couleur que le bord dans la bande de 5 mm : il risque d'être coupé, ou caché par les agrafes côté pli
  Future<void> _controler(_Fic f) async {
    f.bords = null;
    final res = <_Bord>[], g = G![f.g], b = f.detecte == f.g && f.fp ? _fp : 0.0;
    for (var n = 1; n <= f.total && n <= 40; n++) {
      final im = await _imagePage(f, n, 420);
      if (im == null) continue;
      final bd = await im.toByteData(format: ui.ImageByteFormat.rawRgba);
      if (bd == null) continue;
      final W = im.width, H = im.height, paysage = W > H;
      final m = dep ? g.ouvert : g.mm, mmL = paysage ? math.max(m.$1, m.$2) : math.min(m.$1, m.$2);
      final c = _cotes(bd.buffer.asUint8List(), W, H, mmL, b);
      if (c.isEmpty) continue;
      final pli = !dep && n > 1 && n < f.pages && c.contains(n.isOdd ? 'à gauche' : 'à droite');
      res.add(_Bord(n, c, pli));
    }
    f.bords = res;
    if (res.isEmpty) f.decale = false;
    _maj();
  }

  List<String> _cotes(Uint8List D, int W, int H, double mmL, double fp) {
    List<int> pix(int x, int y) {
      final i = (y.clamp(0, H - 1) * W + x.clamp(0, W - 1)) * 4;
      return [D[i], D[i + 1], D[i + 2]];
    }

    int dif(List<int> a, List<int> b) => (a[0] - b[0]).abs() + (a[1] - b[1]).abs() + (a[2] - b[2]).abs();
    final ppm = W / (mmL + 2 * fp), coupe = (fp * ppm).round(), bande = math.max(2, (_secu * ppm).round()), out = <String>[];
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
      if ((top[0] + (top.length > 1 ? top[1] : 0)) / nb < 0.85) continue;
      final fonds = [for (final e in h.entries) if (e.value / nb > 0.03) e.key.split(',').map((x) => int.parse(x) * 32 + 16).toList()];
      var marque = 0, tot = 0;
      for (var i = coupe + bande; i < L - coupe - bande; i++) {
        final ref = at(i, 1);
        if (dif(ref, at(i, 2)) > 40) continue;
        for (var j = 3; j < bande; j++) {
          tot++;
          final q = at(i, j);
          if (dif(q, ref) > 110 && fonds.every((c) => dif(q, c) > 120)) marque++;
        }
      }
      if (marque > 8 && tot > 0 && marque / tot > 0.004) out.add(s.$1);
    }
    return out;
  }

  // ---------------------------------------------------------------- états et envoi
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

  int _manque(_Fic f) {
    final g = G![f.g];
    final m = f.total % 4 == 0 ? 0 : 4 - f.total % 4;
    return m + math.max(0, g.pagesMin - f.total - m);
  }

  bool _bloque(_Fic f) {
    final g = G![f.g];
    if (!dep && _e(f) == 'Pages' && (f.total > g.pagesMax || (_manque(f) > 0 && f.blanches != true))) return true;
    if (!dep && f.pages > g.pagesMax) return true;
    if (_e(f) == 'Aperçu' && (f.bords == null || (f.bords!.isNotEmpty && !f.decale))) return true;
    final p = _prix(f);
    return p == null || p < 0;
  }

  Future<void> _valider(_Fic f) async {
    final g = G![f.g];
    final ligne = {
      'nature': 'replie', 'type': g.type, if (g.format != null) 'format': g.format, 'pages': dep ? 2 : f.pages, 'couleur': f.couleur, 'papier': f.papier, 'qte': f.qte,
      if (!dep && f.pages > f.total) 'blanches': true,
    };
    final champs = {
      'lignes': jsonEncode([ligne]),
      'panierId': await Api.panierId(),
      'canal': 'appli',
      if (f.decale && (f.bords ?? []).isNotEmpty) 'consigne': 'Texte trop près du bord ou du pli (${f.bords!.map((b) => '${dep ? (b.page == 1 ? 'extérieur ' : 'intérieur ') : 'page ${b.page} '}${b.pli ? 'au pli' : b.cotes.join(' et ')}').join(' ; ')}) : l’atelier le décale vers l’intérieur',
    };
    final r = await Api.envoyer('/api/commande-v2/creer', champs, f.chemin, f.nom);
    if (!r.ok || r.m['id'] == null) throw Exception(r.erreur);
    f.srv = {
      'id': r.m['id'].toString(),
      'total': r.m['total'] != null ? centimes(r.m['total']) : (_prix(f) ?? 0),
      'detail': _detail(f),
      'delai': r.m['delaiFabrication'] ?? g.delai,
      'titre': dep ? 'Dépliant ${g.nom}' : g.nom,
    };
    f.etat = 'ok';
  }

  Future<void> _suivant(_Fic f) async {
    if (f.etape != _n) {
      setState(() {
        if (!dep && _e(f) == 'Pages') f.pages = f.total + (f.blanches == true ? _manque(f) : 0);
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
      final d = (f.srv!['detail'] as String).replaceFirst(RegExp(r'^(Dépliant [^·]*|Livret A5|Catalogue A4) · '), '');
      etat.ajouter(Ligne(f.srv!['titre'] as String, '${f.nom} · $d${f.decale ? ' · texte décalé par l’atelier' : ''}', 'assets/img/${dep ? 'depliants' : 'brochures'}.jpg', f.srv!['total'] as int, id: f.srv!['id'] as String, qte: 1));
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
          Flexible(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text.rich(TextSpan(children: [
                TextSpan(text: dep ? '2 pages ${f.detecte != null ? (G![f.detecte!].format == 'a4' ? 'A3' : 'A4') : ''} : ' : '${f.total} pages · ', style: texte(11.5, c: kG)),
                TextSpan(text: dep ? 'extérieur, intérieur' : (f.doubles ? 'doubles pages' : 'pages simples'), style: texte(11.5, w: FontWeight.w700)),
              ])),
              if (f.detecte != null) Padding(padding: const EdgeInsets.only(top: 3), child: _pastille(dep ? 'dépliant ${G![f.detecte!].nom.replaceAll(' fermé', '')} détecté' : '${G![f.detecte!].nom.split(' ').last} détecté')),
            ]),
          ),
        ],
      ]),
    );
  }

  Widget _opt(bool on, String t, String? s, String? px, VoidCallback onTap, {String? puce, Color? pastille}) => GestureDetector(
        onTap: onTap,
        child: Container(
          margin: const EdgeInsets.only(top: 9),
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: on ? kN : _bord, width: on ? 2 : 1.5), boxShadow: on ? const [BoxShadow(color: kV, spreadRadius: 3)] : null),
          child: Row(children: [
            Container(width: 20, height: 20, decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: on ? kN : const Color(0xFF9AA394), width: on ? 6 : 2))),
            const SizedBox(width: 12),
            if (pastille != null) Container(width: 16, height: 16, margin: const EdgeInsets.only(right: 9), decoration: BoxDecoration(color: pastille, shape: BoxShape.circle, border: Border.all(color: const Color(0xFFC9CFC4), width: 1.5))),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(t, style: titre(14.5)),
                if (s != null || puce != null) Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 6, runSpacing: 3, children: [if (s != null) Text(s, style: texte(12.5, c: kG)), if (puce != null) _pastille(puce)]),
              ]),
            ),
            if (px != null) ...[const SizedBox(width: 8), Text(px, style: titre(14.5))],
          ]),
        ),
      );

  Widget _s(String t) => Text(t, style: texte(13.5, c: kG));
  Widget _note(String t) => Container(width: double.infinity, margin: const EdgeInsets.only(top: 12), padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: const Color(0xFFF4F5F2), borderRadius: BorderRadius.circular(12)), child: Text(t, style: texte(13, c: kG)));

  /// Miniatures des pages (et des pages blanches ajoutées, hachurées)
  Widget _vignettes(_Fic f, int n, {int? surligne1, int? surligne2, void Function(int)? toucher}) => LayoutBuilder(builder: (_, bc) {
        const col = 12, gap = 3.0;
        final w = (bc.maxWidth - gap * (col - 1)) / col, h = w * 1.41;
        return Wrap(spacing: gap, runSpacing: gap, children: [
          for (var p = 1; p <= n; p++)
            GestureDetector(
              onTap: toucher == null ? null : () => toucher(p),
              child: Container(
                width: w, height: h,
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(2),
                  border: Border.all(color: (f.bords ?? []).any((b) => b.page == p) ? const Color(0xFFE8A400) : const Color(0xFFDFE4DB), width: (f.bords ?? []).any((b) => b.page == p) ? 1.5 : 1),
                  boxShadow: p == surligne1 || p == surligne2 ? const [BoxShadow(color: kV, spreadRadius: 2)] : null,
                ),
                child: Stack(fit: StackFit.expand, children: [
                  if (p <= f.total && p - 1 < f.vign.length) RawImage(image: f.vign[p - 1], fit: BoxFit.cover) else CustomPaint(painter: _Hachures()),
                  Positioned(right: 1, bottom: 0, child: Text('$p', style: texte(7.5, c: kG, w: FontWeight.w700))),
                ]),
              ),
            ),
        ]);
      });

  // ---------------------------------------------------------------- questions
  (String, List<Widget>) _question(_Fic f) {
    if (!f.pret) return ('Lecture de votre fichier…', [_s('On compte les pages et on mesure votre fichier.'), const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator(color: kN)))]);
    if (f.erreur != null) return ('Ce fichier ne peut pas être lu', [Text(f.erreur!, style: texte(14, c: const Color(0xFFB3261E), w: FontWeight.w700))]);
    final g = G![f.g], t0 = f.tailles.first, mmT = '${t0.$1.round()} × ${t0.$2.round()} mm';
    switch (_e(f)) {
      case 'Format':
        final intro = dep
            ? (f.detecte != null ? 'Votre PDF a 2 pages ${G![f.detecte!].format == 'a4' ? 'A3' : 'A4'} : l’extérieur et l’intérieur d’un dépliant ${G![f.detecte!].nom}, plié en deux.' : 'Vos pages font $mmT : elles seront ajustées au format choisi, sans être déformées.')
            : f.detecte != null
                ? 'Votre fichier est en ${G![f.detecte!].type == 'livret' ? 'A5' : 'A4'}${f.fp ? ' avec fond perdu' : ''} : c’est un ${G![f.detecte!].type == 'livret' ? 'livret A5, imprimé sur des feuilles A4' : 'catalogue A4, imprimé sur des feuilles A3'} pliées et agrafées.'
                : f.doubles
                    ? 'Votre fichier contient des doubles pages ($mmT). Envoyez de préférence les pages une par une, dans l’ordre de lecture : l’atelier s’occupe du montage.'
                    : 'Vos pages font $mmT : elles seront ajustées au format choisi.';
        return ('Quel format ?', [
          _s(intro),
          if (dep)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Row(children: [
                for (var i = 0; i < G!.length; i++) ...[
                  if (i > 0) const SizedBox(width: 10),
                  Expanded(child: _carteDep(f, i)),
                ],
              ]),
            )
          else
            GrilleV([
              for (var i = 0; i < G!.length; i++)
                CarteV(f.g == i, VFormat(G![i].mm.$1.toDouble(), G![i].mm.$2.toDouble(), G!.fold(0.0, (m, g) => math.max(m, math.max(g.mm.$1, g.mm.$2).toDouble())), img: f.vign.isNotEmpty ? f.vign.first : null, on: f.g == i, boite: 100), G![i].nom, sous: G![i].sous, px: () {
                  final p = _prix(f, g: i, qte: 1, couleur: 'nb', papier: G![i].papiers.first, pages: G![i].pagesMin);
                  return p == null ? '…' : p < 0 ? null : 'dès ${_eur0(p / 100)}';
                }(), puce: f.detecte == i ? 'détecté' : null, onTap: () => setState(() {
                      if (f.g != i) {
                        f.g = i;
                        if (!G![i].papiers.contains(f.papier)) f.papier = G![i].papiers.first;
                        _controler(f);
                      }
                    })),
            ]),
          _note(dep ? 'Page 1 = l’extérieur (dos à gauche, couverture à droite), page 2 = l’intérieur.' : 'De ${g.pagesMin} à ${g.pagesMax} pages, couverture comprise. Prix pour 1 exemplaire de ${g.pagesMin} pages.'),
        ]);
      case 'Pages':
        final m = _manque(f);
        return ('Combien de pages ?', [
          _s('Un livret se plie par 4 pages. ${f.total > g.pagesMax ? 'Votre PDF a ${f.total} pages : c’est plus que les ${g.pagesMax} pages possibles. Demandez-nous un devis.' : m > 0 ? 'Votre PDF en a ${f.total} : il en manque $m.' : 'Votre PDF a ${f.total} pages : parfait.'}'),
          const SizedBox(height: 12),
          _vignettes(f, f.total + (f.total <= g.pagesMax ? m : 0)),
          if (m > 0 && f.total <= g.pagesMax) ...[
            _opt(f.blanches == true, 'On ajoute ${pl(m, 'page')} blanche${m > 1 ? 's' : ''}', 'à la fin, avant la 4ᵉ de couverture · ${f.total + m} pages', null, () => setState(() => f.blanches = true)),
            _opt(false, 'Je change le fichier', 'je déposerai un PDF de ${f.total + m} pages', null, () => _choisir(remplace: f)),
          ],
        ]);
      case 'Impression':
        final coul = [for (var i = 1; i < f.total - 1; i++) if (f.couleurs[i]) i + 1];
        return ('En couleur ou en noir et blanc ?', [
          _s(dep ? 'Les deux faces sont imprimées pareil.' : 'La couverture est toujours en couleur. Ce choix vaut pour les pages intérieures.'),
          GrilleV([
            for (final o in [('couleur', dep ? 'En couleur' : 'Intérieur en couleur', 'photos, illustrations'), ('nb', dep ? 'En noir et blanc' : 'Intérieur en noir et blanc', 'textes, programmes')])
              CarteV(f.couleur == o.$1, vCouleur(f.vign.length > 1 && !dep ? f.vign[1] : (f.vign.isNotEmpty ? f.vign.first : null), o.$1 == 'nb', on: f.couleur == o.$1), o.$2, sous: o.$3, px: _pxT(_prix(f, couleur: o.$1)), onTap: () => setState(() => f.couleur = o.$1)),
          ]),
          if (!dep && coul.isNotEmpty) _note('Votre fichier a des photos en couleur (pages ${coul.length > 6 ? '${coul.take(6).join(', ')}…' : coul.join(', ')}) : on vous propose l’intérieur en couleur.') else if (!dep && f.total > 2) _note('Les pages intérieures de votre fichier sont en noir et blanc.'),
        ]);
      case 'Papier':
        return (dep ? 'Quel papier ?' : 'Quel papier pour la couverture ?', [
          _s(dep ? 'Plus le papier est épais, plus le dépliant est rigide.' : 'Les pages intérieures sont en ${g.type == 'catalogue' ? '100' : '80'} g. La couverture peut être plus épaisse.'),
          GrilleV([
            for (final p in g.papiers)
              CarteV(f.papier == p, Column(mainAxisSize: MainAxisSize.min, children: [vEpaisseur(_gPap(p), on: f.papier == p), Container(margin: const EdgeInsets.only(top: 6), width: 28, height: 10, decoration: BoxDecoration(color: _papCoul(p), borderRadius: BorderRadius.circular(3), border: Border.all(color: const Color(0xFFCFD6CA))))]), _papNom(p),
                  sous: _gPap(p) <= 90 ? 'fin, comme une feuille de bureau' : _gPap(p) <= 120 ? 'un peu plus épais' : _gPap(p) <= 160 ? 'épais, bonne tenue' : 'rigide, façon carton léger', px: _pxT(_prix(f, papier: p)), haut: 56, onTap: () => setState(() => f.papier = p)),
          ], col: 3),
        ]);
      case 'Quantité':
        final p = _prix(f);
        return ('Combien d’exemplaires ?', [
          _s('${_detail(f).replaceAll(RegExp(r' · \d+ ex\.$'), '')}.'),
          const SizedBox(height: 12),
          Row(children: [
            _rond('−', () => setState(() => f.qte = math.max(1, f.qte - 1))),
            Container(width: 84, height: 46, margin: const EdgeInsets.symmetric(horizontal: 8), alignment: Alignment.center, decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: kN, width: 1.5)), child: Text('${f.qte}', style: titre(19))),
            _rond('+', () => setState(() => f.qte = math.min(10000, f.qte + 1))),
            const SizedBox(width: 10),
            Expanded(child: Text(p == null ? '…' : p < 0 ? '' : '${euros(p)} TTC\n${euros((p / f.qte).round())} l’exemplaire', style: texte(13, w: FontWeight.w600))),
          ]),
          const SizedBox(height: 10),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final n in const [1, 5, 10, 25, 50, 100, 250])
              GestureDetector(
                onTap: () => setState(() => f.qte = n),
                child: Container(padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7), decoration: BoxDecoration(color: f.qte == n ? kN : Colors.white, borderRadius: BorderRadius.circular(99), border: Border.all(color: f.qte == n ? kN : _bord, width: 1.5)), child: Text('$n', style: texte(13, c: f.qte == n ? kV : kN, w: FontWeight.w700))),
              ),
          ]),
          _note('Prêts en ${pl(g.delai, 'jour')} ouvré${g.delai > 1 ? 's' : ''} · retrait à l’atelier de Chauché, livraison ou point relais.'),
        ]);
      default:
        return ('', [...(dep ? _apercuDep(f) : _apercuLivret(f)), const SizedBox(height: 14), Text('Vérification', style: titre(16)), ..._verifs(f)]);
    }
  }

  Widget _rond(String t, VoidCallback onTap) => GestureDetector(onTap: onTap, child: Container(width: 46, height: 46, alignment: Alignment.center, decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFCFD6CA), width: 1.5)), child: Text(t, style: titre(20))));

  Widget _carteDep(_Fic f, int i) {
    final on = f.g == i, gr = G![i], p = _prix(f, g: i, qte: 1, couleur: 'nb', papier: gr.papiers.first);
    final w = i == 0 ? 92.0 : 104.0;
    return GestureDetector(
      onTap: () => setState(() {
        if (f.g != i) {
          f.g = i;
          _controler(f);
        }
      }),
      child: Container(
        padding: const EdgeInsets.fromLTRB(8, 10, 8, 10),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: on ? kN : _bord, width: on ? 2 : 1.5), boxShadow: on ? const [BoxShadow(color: kV, spreadRadius: 3)] : null),
        child: Column(children: [
          SizedBox(
            height: 78,
            child: Center(
              child: Container(
                width: w, height: w * 210 / 297,
                decoration: const BoxDecoration(color: Colors.white, boxShadow: [BoxShadow(color: Color(0x33000000), blurRadius: 5, offset: Offset(0, 2))]),
                child: f.vign.isNotEmpty ? RawImage(image: f.vign.first, fit: BoxFit.fill) : null,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(gr.nom, style: titre(14)),
          Text(gr.sous, textAlign: TextAlign.center, style: texte(11.5, c: kG)),
          Text(p == null ? '…' : p < 0 ? '' : 'dès ${_eur0(p / 100)}', style: texte(11.5, c: kG)),
          if (f.detecte == i) Padding(padding: const EdgeInsets.only(top: 3), child: _pastille('détecté')),
        ]),
      ),
    );
  }

  List<List<int>> _doubles(_Fic f) {
    final n = f.pages > 0 ? f.pages : f.total, d = <List<int>>[
      [1]
    ];
    for (var i = 2; i < n; i += 2) {
      d.add([i, i + 1]);
    }
    if (n.isEven) d.add([n]);
    return d;
  }

  List<Widget> _apercuLivret(_Fic f) {
    final D = _doubles(f), i = f.vu.clamp(0, D.length - 1), d = D[i], g = G![f.g];
    final n = f.pages > 0 ? f.pages : f.total;
    Widget page(int? p, double w, double h, {bool gauche = false}) => Container(
          width: w, height: h,
          decoration: p == null ? null : const BoxDecoration(boxShadow: [BoxShadow(color: Color(0x33000000), blurRadius: 14, offset: Offset(0, 5))]),
          child: p == null
              ? null
              : FutureBuilder<ui.Image?>(
                  future: p <= f.total ? _imagePage(f, p) : Future.value(null),
                  builder: (_, s) => CustomPaint(painter: _Page(s.data, p > f.total, gauche, f.detecte == f.g && f.fp ? _fp : 0, g.mm.$1, p == 1 || p == n ? _papCoul(f.papier) : Colors.white)),
                ),
        );
    return [
      Container(
        padding: const EdgeInsets.fromLTRB(6, 14, 6, 10),
        decoration: BoxDecoration(color: const Color(0xFFF0F2EE), borderRadius: BorderRadius.circular(12)),
        child: Column(children: [
          LayoutBuilder(builder: (_, bc) {
            final pw = math.min(130.0, (bc.maxWidth - 70) / 2), ph = pw * g.mm.$2 / g.mm.$1;
            return Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              _fleche('‹', i > 0 ? () => setState(() => f.vu = i - 1) : null),
              SizedBox(
                child: Stack(children: [
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    if (d.length > 1) page(d[0], pw, ph, gauche: true) else if (d[0] == 1) SizedBox(width: pw, height: ph) else page(d[0], pw, ph, gauche: true),
                    if (d.length > 1) page(d[1], pw, ph) else if (d[0] == 1) page(1, pw, ph) else SizedBox(width: pw, height: ph),
                  ]),
                  if (d.length > 1)
                    for (final t in const [0.25, 0.66]) Positioned(left: pw - 1.5, top: ph * t, child: Container(width: 3, height: ph * 0.09, color: const Color(0xFF9AA394))),
                ]),
              ),
              _fleche('›', i < D.length - 1 ? () => setState(() => f.vu = i + 1) : null),
            ]);
          }),
          const SizedBox(height: 8),
          Text('${d.length > 1 ? 'Pages ${d[0]} et ${d[1]}' : d[0] == 1 ? 'Couverture' : 'Page ${d[0]} (4ᵉ de couverture)'} sur $n · glissez pour feuilleter', style: texte(12, c: kG, w: FontWeight.w600)),
          const SizedBox(height: 10),
          _vignettes(f, n, surligne1: d.first, surligne2: d.last, toucher: (p) => setState(() => f.vu = D.indexWhere((x) => x.contains(p)))),
        ]),
      ),
    ];
  }

  Widget _fleche(String t, VoidCallback? onTap) => GestureDetector(
        onTap: onTap,
        child: Container(width: 30, height: 30, margin: const EdgeInsets.symmetric(horizontal: 4), alignment: Alignment.center, decoration: BoxDecoration(color: Colors.white, shape: BoxShape.circle, border: Border.all(color: const Color(0xFFCFD6CA))), child: Text(t, style: titre(17, c: onTap == null ? const Color(0xFFC5CCC0) : kN))),
      );

  List<Widget> _apercuDep(_Fic f) {
    final g = G![f.g], b = f.detecte == f.g && f.fp ? _fp : 0.0;
    return [
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: const Color(0xFFF0F2EE), borderRadius: BorderRadius.circular(12)),
        child: Column(children: [
          for (final n in [1, 2]) ...[
            if (n == 2) const SizedBox(height: 12),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 230),
              child: AspectRatio(
                aspectRatio: (g.ouvert.$1 + 2 * b) / (g.ouvert.$2 + 2 * b),
                child: FutureBuilder<ui.Image?>(
                  future: _imagePage(f, n),
                  builder: (_, s) => Container(
                    decoration: const BoxDecoration(boxShadow: [BoxShadow(color: Color(0x33000000), blurRadius: 12, offset: Offset(0, 4))]),
                    child: CustomPaint(painter: _Depliant(s.data, _papCoul(f.papier), g.ouvert.$1 + 2 * b, b, (f.bords ?? []).where((x) => x.page == n).expand((x) => x.cotes).toList())),
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(height: 8),
          Wrap(alignment: WrapAlignment.center, spacing: 14, children: [
            Text.rich(TextSpan(children: [TextSpan(text: '- - - ', style: texte(12, c: const Color(0xFF2F7A0C), w: FontWeight.w800)), TextSpan(text: 'pli', style: texte(12, c: kG))])),
            Text('Extérieur en haut · intérieur en bas', style: texte(12, c: kG)),
          ]),
        ]),
      ),
    ];
  }

  List<Widget> _verifs(_Fic f) {
    final L = <(String, String)>[], g = G![f.g];
    if (f.detecte == f.g) {
      L.add(('v', dep ? '2 pages ${g.format == 'a4' ? 'A3' : 'A4'} : extérieur et intérieur' : '${g.type == 'livret' ? 'A5' : 'A4'}, ${f.total} pages simples dans l’ordre de lecture'));
    } else {
      L.add(('o', 'Vos pages font ${f.tailles.first.$1.round()} × ${f.tailles.first.$2.round()} mm : elles seront ajustées en ${g.nom}, sans être déformées.'));
    }
    if (dep) L.add(('v', 'Couverture à droite de l’extérieur : elle sera devant une fois plié'));
    if (!dep && f.pages > f.total) L.add(('v', '${pl(f.pages - f.total, 'page')} blanche${f.pages - f.total > 1 ? 's' : ''} ajoutée${f.pages - f.total > 1 ? 's' : ''} à la fin'));
    if (f.bords == null) {
      L.add(('o', dep ? 'On vérifie les bords…' : 'On vérifie les bords et le pli…'));
    } else {
      for (final b in f.bords!.take(4)) {
        L.add(('o', '${dep ? (b.page == 1 ? 'Extérieur' : 'Intérieur') : 'Page ${b.page}'} : ${b.pli ? 'un texte touche le pli, il sera un peu caché par les agrafes.' : 'un texte ou un élément est collé au bord ${b.cotes.join(' et ')}, il risque d’être coupé.'}'));
      }
      if (f.bords!.length > 4) L.add(('o', 'Et ${pl(f.bords!.length - 4, 'autre page')} dans le même cas.'));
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
      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => Devis(produit: dep ? 'Création de dépliants' : 'Création de livrets'))),
      child: Padding(padding: const EdgeInsets.only(top: 16), child: Text('Je n’ai pas de fichier : l’atelier crée mon $_un (devis gratuit)', style: texte(13, w: FontWeight.w700).copyWith(decoration: TextDecoration.underline, decorationColor: kV, decorationThickness: 3))),
    );
    if (F.isEmpty) {
      corps.addAll([
        Row(children: [
          Transform(transform: Matrix4.skewX(-0.3), child: Container(width: 6, height: 24, color: kV)),
          const SizedBox(width: 10),
          Flexible(child: Text(dep ? 'Imprimer mes dépliants' : 'Imprimer mes livrets', style: titre(22))),
        ]),
        const SizedBox(height: 6),
        _s(dep ? 'Dépliants A5 ou A4 fermés, pliés en deux. Déposez un PDF de 2 pages : l’extérieur puis l’intérieur.' : '${G!.map((g) => g.nom).join(' ou ')}, agrafés. Déposez un PDF avec vos pages dans l’ordre de lecture : on reconnaît le format et on compte les pages.'),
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
              Text(dep ? 'PDF de 2 pages : extérieur, intérieur' : 'PDF, une page par page du livret', textAlign: TextAlign.center, style: texte(13, c: kG)),
            ]),
          ),
        ),
        lien,
      ]);
    } else {
      corps.add(_bande(f));
      corps.add(const SizedBox(height: 12));
      if (f != null && f.etat != 'ok' && f.pret && f.erreur == null) corps.addAll([_etapesW(f), const SizedBox(height: 12)]);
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
                  Text('${x.srv!['detail']}${x.decale ? ' · l’atelier décale le texte' : ''}', style: texte(12.5, c: kG)),
                ]),
              ),
            Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Row(children: [Expanded(child: Text('Prêts en ${pl(liste.map((x) => x.srv!['delai'] as int? ?? 1).reduce(math.max), 'jour')} ouvrés', style: texte(12.5, c: kG))), Text('TTC', style: texte(12.5, c: kG))])),
          ]),
        ));
        corps.add(_note('Vous pouvez ajouter un autre $_un avec le + : chacun a ses propres réglages.'));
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
          if (f.pret && f.erreur == null && f.etape != _n) barreEtapes(f.etape, _n, f.nom),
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
      final ok = f.pret && f.erreur == null, p = ok ? _prix(f) : null, g = G![f.g];
      final bloque = !ok || _bloque(f);
      final lab = envoi ? 'Envoi du fichier…' : f.etape == _n ? 'Valider ce fichier ✓' : 'Question suivante : ${_etapes[f.etape].toLowerCase()}';
      final px = p == null || p < 0 ? '' : euros(p);
      final info = !ok
          ? null
          : switch (_e(f)) {
              'Format' => dep ? 'Prix TTC pour 1 dépliant' : 'Prix TTC, livraison ou retrait à Chauché',
              'Pages' => '${g.nom} · ${f.total + (f.blanches == true ? _manque(f) : 0)} pages',
              'Impression' => dep ? 'Dépliant ${g.nom} · $px' : '${g.nom} · ${f.pages} pages · intérieur ${f.couleur == 'couleur' ? 'couleur' : 'noir et blanc'}',
              'Papier' => '${dep ? 'Dépliant ${g.nom}' : g.nom} · ${_papNom(f.papier)} · $px',
              'Quantité' => '${f.qte} ${_un}s · $px TTC',
              _ => '${f.qte} ${_un}s · ${dep ? '' : '${f.pages} pages · '}$px TTC',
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

  Widget _etapesW(_Fic f) => SizedBox(
        height: 30,
        child: ListView(scrollDirection: Axis.horizontal, children: [
          for (var j = 1; j <= _n; j++)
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
                child: Text('${j < f.etape ? '✓ ' : ''}${_etapes[j - 1]}', style: texte(12, c: j == f.etape ? kV : j <= f.max ? _vertF : kG, w: FontWeight.w700)),
              ),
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

/// Page blanche ajoutée : hachures grises
class _Hachures extends CustomPainter {
  @override
  void paint(Canvas cv, Size s) {
    cv.drawRect(Offset.zero & s, Paint()..color = const Color(0xFFF4F5F2));
    final p = Paint()
      ..color = const Color(0xFFDDE1D8)
      ..strokeWidth = 1.5;
    for (var x = -s.height; x < s.width; x += 5) {
      cv.drawLine(Offset(x, s.height), Offset(x + s.height, 0), p);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter o) => false;
}

/// Une page du livret ouvert : l'image sans le fond perdu, l'ombre du pli côté reliure
class _Page extends CustomPainter {
  final ui.Image? im;
  final bool blanche, gauche;
  final double fp, largeurMm;
  final Color papier; // maquette AM : la couverture prend la couleur du papier choisi
  _Page(this.im, this.blanche, this.gauche, this.fp, this.largeurMm, this.papier);
  @override
  void paint(Canvas cv, Size s) {
    cv.drawRect(Offset.zero & s, Paint()..color = papier);
    if (im != null) {
      final iw = im!.width.toDouble(), ih = im!.height.toDouble(), b = fp * iw / (largeurMm + 2 * fp);
      cv.drawImageRect(im!, Rect.fromLTRB(b, b, iw - b, ih - b), Offset.zero & s, Paint()
        ..filterQuality = FilterQuality.medium
        ..blendMode = BlendMode.multiply);
    } else if (blanche) {
      final t = TextPainter(text: const TextSpan(text: 'page blanche', style: TextStyle(color: Color(0xFF9AA394), fontSize: 11, fontWeight: FontWeight.w600)), textDirection: TextDirection.ltr)..layout();
      t.paint(cv, Offset((s.width - t.width) / 2, (s.height - t.height) / 2));
    }
    final r = gauche ? Rect.fromLTWH(s.width - 12, 0, 12, s.height) : Rect.fromLTWH(0, 0, 12, s.height);
    cv.drawRect(r, Paint()..shader = ui.Gradient.linear(Offset(gauche ? s.width - 12 : 12, 0), Offset(gauche ? s.width : 0, 0), const [Color(0x00000000), Color(0x2A000000)]));
    cv.drawRect((Offset.zero & s).deflate(0.5), Paint()
      ..color = const Color(0x1F000000)
      ..style = PaintingStyle.stroke);
  }

  @override
  bool shouldRepaint(covariant _Page o) => o.im != im || o.papier != papier;
}

/// Une face du dépliant ouvert : zone de sécurité en pointillés, ligne de pli au milieu, bord trop près en orange
class _Depliant extends CustomPainter {
  final ui.Image? im;
  final Color papier; // maquette AM : l'aperçu prend la couleur du papier choisi
  final double largeurMm, fp;
  final List<String> cotes;
  _Depliant(this.im, this.papier, this.largeurMm, this.fp, this.cotes);
  @override
  void paint(Canvas cv, Size s) {
    final px = s.width / largeurMm, cp = fp * px;
    cv.drawRect(Offset.zero & s, Paint()..color = papier);
    if (im != null) {
      final iw = im!.width.toDouble(), ih = im!.height.toDouble(), sc = math.min(s.width / iw, s.height / ih);
      cv.drawImageRect(im!, Rect.fromLTWH(0, 0, iw, ih), Rect.fromLTWH((s.width - iw * sc) / 2, (s.height - ih * sc) / 2, iw * sc, ih * sc), Paint()
        ..filterQuality = FilterQuality.medium
        ..blendMode = BlendMode.multiply);
    }
    void tirets(Offset a, Offset b, Color c, double t, double vide, double ep) {
      final pt = Paint()
        ..color = c
        ..strokeWidth = ep;
      final L = (b - a).distance, u = (b - a) / L;
      for (var d = 0.0; d < L; d += t + vide) {
        cv.drawLine(a + u * d, a + u * math.min(d + t, L), pt);
      }
    }

    final z = cp + _secu * px, r = Rect.fromLTRB(z, z, s.width - z, s.height - z);
    for (final l in [(r.topLeft, r.topRight), (r.topRight, r.bottomRight), (r.bottomRight, r.bottomLeft), (r.bottomLeft, r.topLeft)]) {
      tirets(l.$1, l.$2, const Color(0xFF8A5A00), 2, 3, 1);
    }
    tirets(Offset(s.width / 2, 0), Offset(s.width / 2, s.height), const Color(0xFF79FF22), 5, 4, 1.6);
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
  bool shouldRepaint(covariant _Depliant o) => true;
}
