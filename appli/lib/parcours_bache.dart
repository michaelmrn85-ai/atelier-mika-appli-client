import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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

/// Bâches : nouveau parcours (maquette AL, validée le 22/12/2026), le même que sur le site (bache.html).
/// Taille en cm (proposée d'après le fichier, prix au m² de la Gestion en direct) · finition (dessin des œillets et de l'ourlet) · quantité · aperçu à l'échelle.
/// Un texte qui passe sous l'ourlet ou les œillets est signalé : l'atelier peut le remonter, gratuitement.

const _rouge = Color(0xFFE5322D);
const _vertF = Color(0xFF2E6B00);
const _bord = Color(0xFFDFE4DB);
const _ourlet = 2.5; // cm
const _etapes = ['Taille', 'Finition', 'Quantité', 'Aperçu'];
String _nf(num v) => (((v * 100).round()) / 100).toString().replaceAll(RegExp(r'\.0$'), '').replaceAll('.', ',');

class _Fin {
  final String id, nom, groupe;
  final bool defaut;
  _Fin(this.id, this.nom, this.groupe, this.defaut);
  String get _n => nom.toLowerCase();
  bool get ourlet => _n.contains('ourlet');
  int get pas => int.tryParse(RegExp(r'tous les (\d+) ?cm').firstMatch(_n)?[1] ?? '') ?? 0;
  bool get coins => _n.contains('coin') || _n.contains('stormfix');
  bool get stormfix => _n.contains('stormfix');
}

class _Fic {
  final String chemin, nom, type;
  ui.Image? image;
  double ratio = 2;
  (double, double)? mm;
  int pxW = 0, pxH = 0, pages = 1;
  bool pret = false, reelle = false;
  String? erreur;
  String etat = 'att';
  int etape = 1, max = 1, l = 200, h = 100, qte = 1;
  String fin = '';
  Map<String, dynamic>? srv;
  List<String> bords = const [];
  bool decale = false;
  _Fic(this.chemin, this.nom, this.type);
}

class ParcoursBache extends StatefulWidget {
  const ParcoursBache({super.key});
  @override
  State<ParcoursBache> createState() => _ParcoursBacheState();
}

class _ParcoursBacheState extends State<ParcoursBache> {
  String? _modif; // maquette AR : ligne du panier en cours de modification
  bool charge = false, dispo = false, plus = false, envoi = false;
  double pm2 = 0;
  int lmax = 490, delai = 0;
  String matiere = 'Bâche PVC';
  final fins = <_Fin>[];
  final F = <_Fic>[];
  int cur = -1;
  String? err;
  final _px = <String, Map<String, dynamic>?>{};
  final _defil = ScrollController();
  final _cL = TextEditingController(), _cH = TextEditingController();
  bool _saisie = false;

  /// Maquette AR : « Modifier » depuis le panier, les fichiers et les choix du client sont repris
  Future<void> _reprendre() async {
    final r = Reprise.prendre();
    if (r == null) return;
    _modif = r.id;
    await Reprise.attendre(() => !mounted || charge);
    if (!mounted) return;
    final x = r.spec;
    final an = <Future<void>>[];
    for (final (ch, nom) in r.fichiers) {
      final y = (_Fic(ch, nom, nom.toLowerCase().endsWith('.pdf') ? 'pdf' : 'img')..fin = _defaut?.id ?? '');
      F.add(y);
      an.add(_analyser(y));
    }
    setState(() => cur = F.isEmpty ? -1 : 0);
    await Future.wait(an);
    if (!mounted) return;
    for (final f in F) {
      if (f.erreur != null) continue;
      f.l = ((x['largeur'] as num?)?.toInt() ?? f.l);
      f.h = ((x['hauteur'] as num?)?.toInt() ?? f.h);
      if (x['finition'] != null && '${x['finition']}'.isNotEmpty) f.fin = '${x['finition']}';
      f.qte = math.max(1, ((x['qte'] as num?)?.toInt() ?? 1));
      f.etape = 4;
      f.max = 4;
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
    final b = P.whereType<Map>().where((p) => p['famille'] == 'bache' && p['actifAppli'] != false && p['actif'] != false).firstOrNull;
    if (b != null) {
      dispo = true;
      pm2 = (b['ttc'] as num?)?.toDouble() ?? 0;
      delai = (b['delai'] as num?)?.toInt() ?? 0;
      final bc = b['bache'] is Map ? b['bache'] as Map : const {};
      lmax = (bc['largeurMax'] as num?)?.toInt() ?? 490;
      final ty = bc['types'] is List && (bc['types'] as List).isNotEmpty ? (bc['types'] as List).first : null;
      matiere = 'Bâche PVC ${ty is Map && ty['grammage'] != null ? '${ty['grammage']} g' : '510 g'}, ${'${b['impressionBache'] ?? '4/0 quadri recto'}'.replaceFirst('4/0 ', '')}';
      for (final x in (bc['finitions'] is List ? bc['finitions'] as List : const [])) {
        if (x is Map) fins.add(_Fin('${x['id']}', '${x['nom']}', '${x['groupe'] ?? ''}', x['defaut'] == true));
      }
    }
    if (!mounted) return;
    setState(() => charge = true);
  }

  _Fin? get _defaut => fins.where((f) => f.defaut).firstOrNull ?? fins.firstOrNull;
  _Fin? _finDe(String id) => fins.where((f) => f.id == id).firstOrNull ?? _defaut;
  List<_Fin> get _principales {
    final pris = <_Fin>[];
    void cherche(bool Function(_Fin) t) {
      final f = fins.where((x) => !pris.contains(x) && t(x)).firstOrNull;
      if (f != null) pris.add(f);
    }

    if (_defaut != null) pris.add(_defaut!);
    cherche((o) => o.coins && !o.ourlet && !o.stormfix);
    cherche((o) => o.pas == 50 && !o.ourlet);
    cherche((o) => !o.ourlet && o.pas == 0 && !o.coins);
    for (final f in fins) {
      if (pris.length < 4 && !pris.contains(f)) pris.add(f);
    }
    return pris;
  }

  // ---------------------------------------------------------------- prix (serveur)
  Map<String, dynamic>? _prix(_Fic f) {
    final ligne = {'nature': 'bache', 'largeur': f.l, 'hauteur': f.h, 'finition': f.fin, 'qte': f.qte};
    final k = jsonEncode(ligne);
    if (_px.containsKey(k)) return _px[k];
    _px[k] = null;
    Api.post('/api/commande-v2/estimer-appli', {'lignes': [ligne]}).then((r) {
      _px[k] = r.ok && r.m['net'] != null ? {'net': centimes(r.m['net'])} : {'erreur': r.erreur};
      if (mounted) setState(() {});
    });
    return null;
  }

  String _detail(_Fic f) => 'Bâche ${f.l} × ${f.h} cm · ${_finDe(f.fin)?.nom ?? ''} · ${pl(f.qte, 'exemplaire')}';
  String _prop(double r) {
    const a = [(1, 1), (2, 1), (3, 1), (4, 1), (3, 2), (4, 3), (5, 1), (1, 2), (1, 3), (2, 3), (3, 4)];
    for (final x in a) {
      if (((x.$1 / x.$2) - r).abs() / r < 0.02) return '${x.$1} : ${x.$2}';
    }
    return r >= 1 ? '${_nf(r)} : 1' : '1 : ${_nf(1 / r)}';
  }

  double _ecart(_Fic f) => ((f.l / f.h) - f.ratio).abs() / f.ratio;

  // ---------------------------------------------------------------- fichiers
  Future<void> _choisir({_Fic? remplace}) async {
    final r = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: const ['pdf', 'jpg', 'jpeg', 'png'], allowMultiple: remplace == null);
    if (r == null || !mounted) return;
    final n = F.length;
    for (final p in r.files) {
      if (p.path == null) continue;
      final x = _Fic(p.path!, p.name, p.name.toLowerCase().endsWith('.pdf') ? 'pdf' : 'img')..fin = _defaut?.id ?? '';
      if (remplace != null) {
        x
          ..fin = remplace.fin
          ..qte = remplace.qte;
        F[F.indexOf(remplace)] = x;
        _analyser(x);
        break;
      }
      F.add(x);
      _analyser(x);
    }
    setState(() {
      if (remplace == null && F.length > n && (cur < 0 || F[cur].etat == 'ok')) cur = n;
    });
  }

  Future<void> _analyser(_Fic f) async {
    try {
      if (await File(f.chemin).length() > 300 * 1024 * 1024) throw Exception('« ${f.nom} » dépasse 300 Mo : envoyez-nous un fichier plus léger.');
      final o = await File(f.chemin).readAsBytes();
      if (f.type == 'pdf') {
        final p0 = await Printing.raster(o, pages: [0], dpi: 4).first;
        final dpi = (900 / (math.max(p0.width, p0.height) / 4)).floor().clamp(1, 150).toDouble();
        final pg = await Printing.raster(o, pages: [0], dpi: dpi).first;
        // au millimètre près (le rendu arrondit au pixel)
        f.mm = ((pg.width * 25.4 / dpi / 5).round() * 5.0, (pg.height * 25.4 / dpi / 5).round() * 5.0);
        f.image = await pg.toImage();
        f.ratio = f.mm!.$1 / f.mm!.$2;
      } else {
        final d = await ui.ImageDescriptor.encoded(await ui.ImmutableBuffer.fromUint8List(o));
        f.pxW = d.width;
        f.pxH = d.height;
        f.image = (await (await ui.instantiateImageCodec(o, targetWidth: math.min(900, d.width))).getNextFrame()).image;
        f.ratio = f.pxW / f.pxH;
      }
      if (f.mm != null && math.max(f.mm!.$1, f.mm!.$2) >= 300) {
        f.l = (f.mm!.$1 / 10).round();
        f.h = (f.mm!.$2 / 10).round();
        f.reelle = true;
      } else {
        f.l = f.ratio >= 1 ? 200 : (100 * f.ratio).round();
        f.h = f.ratio >= 1 ? (200 / f.ratio).round() : 100;
      }
      await _controler(f);
    } catch (e) {
      f.erreur = e is Exception ? e.toString().replaceFirst('Exception: ', '') : 'Impossible de lire « ${f.nom} ». Vérifiez le fichier.';
    }
    f.pret = true;
    if (mounted) setState(() {});
  }

  /// Un élément d'une autre couleur que le fond dans les 4 cm du bord : il passe sous l'ourlet et les œillets
  Future<void> _controler(_Fic f) async {
    final im = f.image;
    if (im == null) return;
    final bd = await im.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (bd == null) return;
    final D = bd.buffer.asUint8List(), W = im.width, H = im.height, out = <String>[];
    List<int> pix(int x, int y) {
      final i = (y.clamp(0, H - 1) * W + x.clamp(0, W - 1)) * 4;
      return [D[i], D[i + 1], D[i + 2]];
    }

    int dif(List<int> a, List<int> b) => (a[0] - b[0]).abs() + (a[1] - b[1]).abs() + (a[2] - b[2]).abs();
    final bande = math.max(3, ((_ourlet + 1.5) / f.l * W).round());
    for (final s in const [('en haut', 0), ('en bas', 1), ('à gauche', 2), ('à droite', 3)]) {
      final hz = s.$2 < 2, L = hz ? W : H;
      List<int> at(int p, int d) => hz ? pix(p, s.$2 == 0 ? d : H - 1 - d) : pix(s.$2 == 2 ? d : W - 1 - d, p);
      final hh = <String, int>{};
      var nb = 0;
      for (var i = 0; i < L; i += 2) {
        final p = at(i, 0), k = '${p[0] >> 5},${p[1] >> 5},${p[2] >> 5}';
        hh[k] = (hh[k] ?? 0) + 1;
        nb++;
      }
      final fonds = [for (final e in hh.entries) if (e.value / nb > 0.03) e.key.split(',').map((x) => int.parse(x) * 32 + 16).toList()];
      var m = 0, t = 0;
      for (var i = bande; i < L - bande; i++) {
        for (var j = 1; j < bande; j++) {
          t++;
          final q = at(i, j);
          if (fonds.every((c) => dif(q, c) > 120)) m++;
        }
      }
      if (m > 10 && t > 0 && m / t > 0.004) out.add(s.$1);
    }
    f.bords = out;
    if (out.isEmpty) f.decale = false;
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

  Future<void> _valider(_Fic f) async {
    final cs = [
      if (f.decale && f.bords.isNotEmpty) 'Texte sous l’ourlet ou trop près du bord (${f.bords.join(', ')}) : l’atelier le ${f.bords.contains('en bas') ? 'remonte' : 'décale vers l’intérieur'}',
      if (_ecart(f) > 0.02) 'Proportions du fichier différentes de la taille choisie : agrandir sans déformer',
    ];
    final champs = {
      'lignes': jsonEncode([
        {'nature': 'bache', 'largeur': f.l, 'hauteur': f.h, 'finition': f.fin, 'qte': f.qte}
      ]),
      'panierId': await Api.panierId(),
      'canal': 'appli',
      if (cs.isNotEmpty) 'consigne': cs.join(' · '),
    };
    final r = await Api.envoyer('/api/commande-v2/creer', champs, f.chemin, f.nom);
    if (!r.ok || r.m['id'] == null) throw Exception(r.erreur);
    f.srv = {'id': r.m['id'].toString(), 'total': r.m['total'] != null ? centimes(r.m['total']) : (_prix(f)?['net'] ?? 0), 'detail': _detail(f), 'delai': r.m['delaiFabrication'] ?? delai};
    f.etat = 'ok';
  }

  Future<void> _suivant(_Fic f) async {
    if (f.etape != 4) {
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
      etat.ajouter(Ligne('Bâche ${f.l} × ${f.h} cm', '${f.nom} · ${_finDe(f.fin)?.nom ?? ''} · ${f.qte} ex.${f.decale ? ' · texte décalé par l’atelier' : ''}', 'assets/img/baches.jpg', f.srv!['total'] as int, id: f.srv!['id'] as String, qte: 1));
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

  // ---------------------------------------------------------------- affichage
  Widget _pastille(String t) => Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1), decoration: BoxDecoration(color: kD, borderRadius: BorderRadius.circular(99), border: Border.all(color: const Color(0xFFBFE9A0))), child: Text(t, style: texte(11, c: _vertF, w: FontWeight.w700)));
  Widget _s(String t) => Text(t, style: texte(13.5, c: kG));
  Widget _note(String t) => Container(width: double.infinity, margin: const EdgeInsets.only(top: 12), padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: const Color(0xFFF4F5F2), borderRadius: BorderRadius.circular(12)), child: Text(t, style: texte(13, c: kG)));

  Widget _mini(_Fic f, int i) {
    final (lab, coul) = switch (f.etat) { 'ok' => ('✓ prêt', _vertF), 'ko' => ('à faire', kG), 'cur' => ('en cours', _orangeF), _ => (f.erreur != null ? 'illisible' : f.pret ? 'à faire' : 'lecture…', kG) };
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
              child: f.image != null ? RawImage(image: f.image, fit: BoxFit.contain) : Text('…', style: titre(20, c: kG)),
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
    String mil(double v) => v.round().toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ' ');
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
                child: SizedBox(width: 64, child: Column(children: [Container(width: 50, height: 58, margin: const EdgeInsets.all(4), alignment: Alignment.center, decoration: BoxDecoration(borderRadius: BorderRadius.circular(4), border: Border.all(color: const Color(0xFFB9C2B3), width: 2)), child: Text('+', style: titre(24, c: kG))), const SizedBox(height: 3), Text('Ajouter', style: texte(11, w: FontWeight.w700))])),
              ),
            ]),
          ),
        ),
        if (info) ...[
          const SizedBox(width: 6),
          Flexible(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text(f.mm != null ? '1 page · ${mil(f.mm!.$1)} × ${mil(f.mm!.$2)} mm' : '${f.pxW} × ${f.pxH} px', style: texte(11.5, c: kG)),
              Padding(padding: const EdgeInsets.only(top: 3), child: _pastille('proportions ${_prop(f.ratio)}')),
            ]),
          ),
        ],
      ]),
    );
  }

  Widget _champ(String lab, TextEditingController c, void Function(int) ok) => Expanded(
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: kN, width: 2)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(lab, style: texte(11.5, c: kG, w: FontWeight.w600)),
            Row(children: [
              Expanded(
                child: TextField(
                  controller: c,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(4)],
                  style: titre(22),
                  decoration: const InputDecoration(isDense: true, border: InputBorder.none, contentPadding: EdgeInsets.zero),
                  onTap: () => _saisie = true,
                  onSubmitted: (v) => ok(int.tryParse(v) ?? 0),
                  onTapOutside: (_) {
                    if (_saisie) ok(int.tryParse(c.text) ?? 0);
                    FocusManager.instance.primaryFocus?.unfocus();
                  },
                ),
              ),
              Text('cm', style: titre(20)),
            ]),
          ]),
        ),
      );

  Widget _dessin(_Fin fin) {
    final pts = <(double, double)>[];
    if (fin.pas > 0) {
      final n = fin.pas <= 30 ? 6 : fin.pas <= 50 ? 4 : 3;
      for (var i = 0; i < n; i++) {
        pts.addAll([(i / (n - 1), 0), (i / (n - 1), 1)]);
      }
      pts.addAll([(0, .5), (1, .5)]);
    } else if (fin.coins) {
      pts.addAll([(0, 0), (1, 0), (0, 1), (1, 1)]);
    }
    return Container(
      height: 52,
      decoration: BoxDecoration(color: const Color(0xFFEEF0EC), borderRadius: BorderRadius.circular(8)),
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      child: LayoutBuilder(builder: (_, bc) {
        return Stack(clipBehavior: Clip.none, children: [
          Positioned.fill(child: Container(decoration: BoxDecoration(color: const Color(0xFF173B2A), borderRadius: BorderRadius.circular(2), border: fin.ourlet ? Border.all(color: const Color(0x47FFFFFF), width: 3.5) : null))),
          for (final p in pts)
            Positioned(
              left: p.$1 * bc.maxWidth - (fin.stormfix ? 5 : 4),
              top: p.$2 * bc.maxHeight - (fin.stormfix ? 5 : 4),
              child: Container(width: fin.stormfix ? 10 : 8, height: fin.stormfix ? 10 : 8, decoration: BoxDecoration(shape: BoxShape.circle, color: fin.stormfix ? kV : const Color(0xFFE9ECE6), border: Border.all(color: const Color(0xFF6D7568)))),
            ),
        ]);
      }),
    );
  }

  String _sousFin(_Fin x) => x.defaut ? 'le plus solide' : x.coins && !x.ourlet ? 'pose rapide' : !x.ourlet && x.pas == 0 && !x.coins ? 'sans œillet' : x.ourlet && x.pas == 0 ? 'bords renforcés' : x.ourlet ? 'avec ourlet' : 'sans ourlet';

  (String, List<Widget>) _question(_Fic f) {
    if (!f.pret) return ('Lecture de votre fichier…', [_s('On mesure votre fichier.'), const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator(color: kN)))]);
    if (f.erreur != null) return ('Ce fichier ne peut pas être lu', [Text(f.erreur!, style: texte(14, c: const Color(0xFFB3261E), w: FontWeight.w700))]);
    final p = _prix(f);
    switch (f.etape) {
      case 1:
        String mil(double v) => v.round().toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ' ');
        if (!_saisie) {
          _cL.text = '${f.l}';
          _cH.text = '${f.h}';
        }
        void taille(bool larg, int v) {
          _saisie = false;
          if (v <= 0) return setState(() {});
          setState(() {
            v = math.min(5000, v);
            if (larg) {
              f.l = v;
              f.h = math.max(1, (v / f.ratio).round());
            } else {
              f.h = v;
              f.l = math.max(1, (v * f.ratio).round());
            }
            _cL.text = '${f.l}';
            _cH.text = '${f.h}';
            _controler(f).then((_) => mounted ? setState(() {}) : null);
          });
        }

        final pre = [for (final w in [100, 150, 200, 300]) f.ratio >= 1 ? (w, (w / f.ratio).round()) : ((w * f.ratio).round(), w)].where((x) => math.min(x.$1, x.$2) <= lmax && math.min(x.$1, x.$2) >= 20).toList();
        return ('Quelle taille ?', [
          _s(f.reelle ? 'Votre fichier fait ${mil(f.mm!.$1)} × ${mil(f.mm!.$2)} mm : on vous propose la même taille.' : 'Votre fichier est aux proportions ${_prop(f.ratio)} : choisissez la taille, on garde les proportions.'),
          const SizedBox(height: 12),
          Row(children: [_champ('Largeur', _cL, (v) => taille(true, v)), const SizedBox(width: 10), _champ('Hauteur', _cH, (v) => taille(false, v))]),
          // 2.2-E : la bâche dessinée aux mesures tapées, à côté d'une personne de 1,70 m
          Container(
            margin: const EdgeInsets.only(top: 10),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xFFDFE4DB), width: 1.5)),
            child: Column(children: [
              SizedBox(height: 130, child: Center(child: FittedBox(child: VFormat(f.l * 10.0, f.h * 10.0, math.max(f.l, f.h) * 10.0, img: f.image, on: true, repere: 'personne', boite: 130)))),
              const SizedBox(height: 6),
              Text('${f.l} × ${f.h} cm, à côté d’une personne de 1,70 m', style: texte(12.5, c: kG)),
            ]),
          ),
          const SizedBox(height: 10),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final x in pre)
              GestureDetector(
                onTap: () => taille(true, x.$1),
                child: Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(99), border: Border.all(color: f.l == x.$1 && f.h == x.$2 ? kN : _bord, width: f.l == x.$1 && f.h == x.$2 ? 2 : 1.5), boxShadow: f.l == x.$1 && f.h == x.$2 ? const [BoxShadow(color: kV, spreadRadius: 2)] : null), child: Text('${x.$1} × ${x.$2}', style: texte(13, w: FontWeight.w700))),
              ),
          ]),
          const SizedBox(height: 10),
          for (final l in [('Surface', '${_nf(f.l * f.h / 10000)} m²'), ('Prix au m²', euros((pm2 * 100).round())), (matiere, p == null ? '…' : p['net'] != null ? euros(((p['net'] as int) / f.qte).round()) : '—')])
            Container(padding: const EdgeInsets.symmetric(vertical: 7), decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Color(0xFFE6E9E3)))), child: Row(children: [Expanded(child: Text(l.$1, style: texte(13.5))), Text(l.$2, style: titre(14))])),
          if (p != null && p['erreur'] != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text('${p['erreur']}', style: texte(13, c: const Color(0xFFB3261E), w: FontWeight.w700))),
          if (_ecart(f) > 0.02) _note('Attention : ${f.l} × ${f.h} cm n’a pas les proportions de votre fichier (${_prop(f.ratio)}). Il sera agrandi sans être déformé.'),
          _note('Jusqu’à ${_nf(lmax / 100)} m de haut, longueur libre. Les proportions de votre fichier sont gardées.'),
        ]);
      case 2:
        final P = _principales, liste = plus ? fins : [...P, if (!P.contains(_finDe(f.fin)) && _finDe(f.fin) != null) _finDe(f.fin)!];
        return ('Quelle finition ?', [
          _s('Même prix pour toutes les finitions.'),
          const SizedBox(height: 12),
          LayoutBuilder(builder: (_, bc) {
            final w = (bc.maxWidth - 10) / 2;
            return Wrap(spacing: 10, runSpacing: 10, children: [
              for (final x in liste)
                GestureDetector(
                  onTap: () => setState(() => f.fin = x.id),
                  child: Container(
                    width: w,
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: x.id == f.fin ? kN : _bord, width: x.id == f.fin ? 2 : 1.5), boxShadow: x.id == f.fin ? const [BoxShadow(color: kV, spreadRadius: 3)] : null),
                    child: Column(children: [
                      _dessin(x),
                      const SizedBox(height: 7),
                      Text(x.nom.replaceAll('tous les ', ''), textAlign: TextAlign.center, maxLines: 2, style: titre(13)),
                      Text(_sousFin(x), style: texte(11.5, c: kG)),
                    ]),
                  ),
                ),
            ]);
          }),
          if (fins.length > P.length)
            GestureDetector(
              onTap: () => setState(() => plus = !plus),
              child: _note(plus ? 'Moins de choix' : 'Plus de choix : ${fins.where((x) => !P.contains(x)).map((x) => x.nom.toLowerCase()).take(3).join(', ')}… (${fins.length - P.length} autres finitions) ›'),
            ),
        ]);
      case 3:
        return ('Combien d’exemplaires ?', [
          _s('${_detail(f).replaceAll(RegExp(r' · \d+ exemplaires?$'), '')}.'),
          const SizedBox(height: 12),
          Row(children: [
            _rond('−', () => setState(() => f.qte = math.max(1, f.qte - 1))),
            Container(width: 84, height: 46, margin: const EdgeInsets.symmetric(horizontal: 8), alignment: Alignment.center, decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: kN, width: 1.5)), child: Text('${f.qte}', style: titre(19))),
            _rond('+', () => setState(() => f.qte = math.min(100, f.qte + 1))),
            const SizedBox(width: 10),
            Expanded(child: Text(p == null ? '…' : p['net'] != null ? '${euros(p['net'] as int)} TTC' : '', style: texte(14, w: FontWeight.w700))),
          ]),
          if (delai > 0) _note('Prête en ${pl(delai, 'jour')} ouvré${delai > 1 ? 's' : ''} · retrait à l’atelier de Chauché ou livraison.'),
        ]);
      default:
        return ('', [..._apercu(f), const SizedBox(height: 14), Text('Vérification', style: titre(16)), ..._verifs(f)]);
    }
  }

  Widget _rond(String t, VoidCallback onTap) => GestureDetector(onTap: onTap, child: Container(width: 46, height: 46, alignment: Alignment.center, decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFCFD6CA), width: 1.5)), child: Text(t, style: titre(20))));

  List<(double, double)> _oeillets(_Fic f) {
    final o = _finDe(f.fin), P = <(double, double)>[];
    if (o == null) return P;
    if (o.pas > 0) {
      final nx = math.max(1, (f.l / o.pas).round()), ny = math.max(1, (f.h / o.pas).round());
      for (var i = 0; i <= nx; i++) {
        P.addAll([(i / nx, 0), (i / nx, 1)]);
      }
      for (var i = 1; i < ny; i++) {
        P.addAll([(0, i / ny), (1, i / ny)]);
      }
    } else if (o.coins) {
      P.addAll([(0, 0), (1, 0), (0, 1), (1, 1)]);
    }
    return P;
  }

  List<Widget> _apercu(_Fic f) {
    final oe = _oeillets(f), fin = _finDe(f.fin);
    return [
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: const Color(0xFFF0F2EE), borderRadius: BorderRadius.circular(12)),
        child: Column(children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 220),
            child: AspectRatio(
              aspectRatio: f.l / f.h,
              child: Container(
                decoration: const BoxDecoration(boxShadow: [BoxShadow(color: Color(0x33000000), blurRadius: 14, offset: Offset(0, 5))]),
                child: CustomPaint(painter: _Bache(f.image, f.l.toDouble(), fin?.ourlet ?? false, oe, f.bords)),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text('${f.l} cm × ${f.h} cm${oe.isNotEmpty ? ' · ${pl(oe.length, 'œillet')}' : ''}', style: texte(12, c: kG, w: FontWeight.w600)),
          if (fin != null && (fin.ourlet || oe.isNotEmpty)) Text('${oe.isNotEmpty ? '○ œillets   ' : ''}${fin.ourlet ? '▭ ourlet de ${_nf(_ourlet)} cm' : ''}', style: texte(12, c: kG)),
        ]),
      ),
    ];
  }

  List<Widget> _verifs(_Fic f) {
    final L = <(String, String)>[];
    L.add(_ecart(f) <= 0.02 ? ('v', 'Proportions ${_prop(f.ratio)}, comme la taille choisie') : ('o', 'Proportions différentes de la taille choisie : le visuel est agrandi sans être déformé'));
    if (f.type == 'img') {
      final ppp = (f.pxW / (f.l / 2.54)).round();
      L.add(ppp >= 40 ? ('v', 'Qualité suffisante pour une bâche vue de loin : $ppp ppp') : ('o', 'Image un peu faible pour cette taille ($ppp ppp) : elle sera floue de près'));
    } else {
      L.add(('v', 'Fichier PDF : textes et formes restent nets à toutes les tailles'));
    }
    L.add(('v', 'Couleurs converties pour la bâche (sans changement visible)'));
    final ourlet = _finDe(f.fin)?.ourlet ?? false;
    for (final s in f.bords) {
      L.add(('o', 'Un texte ou un élément $s passe ${ourlet ? 'sous l’ourlet et les œillets.' : 'trop près du bord et des œillets.'}'));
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
      if (f.bords.isNotEmpty) ...[
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: _choix(f.decale, 'On le ${f.bords.contains('en bas') ? 'remonte' : 'décale'} pour moi', 'gratuit, sans retard', () => setState(() => f.decale = true))),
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

  @override
  Widget build(BuildContext context) {
    const sous = 'mes fichiers';
    if (!charge) return Scaffold(backgroundColor: const Color(0xFFF4F6F2), body: Column(children: [EnteteM('Bâches', sous, ligne: true), const Expanded(child: Center(child: CircularProgressIndicator(color: kN)))]));
    if (!dispo) return Scaffold(backgroundColor: const Color(0xFFF4F6F2), body: Column(children: [EnteteM('Bâches', sous, ligne: true), Expanded(child: Center(child: Padding(padding: const EdgeInsets.all(24), child: Text('Ce service sera bientôt disponible.', style: texte(15, c: kG)))))]));
    _etats();
    final f = cur >= 0 && cur < F.length ? F[cur] : null;
    final tous = F.isNotEmpty && F.every((x) => x.etat == 'ok');
    final totalOk = F.fold<int>(0, (a, x) => a + (x.etat == 'ok' ? x.srv!['total'] as int : 0));
    final corps = <Widget>[];
    if (_modif != null) corps.add(const BandeauModif());
    final lien = GestureDetector(
      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const Devis(produit: 'Création de bâche'))),
      child: Padding(padding: const EdgeInsets.only(top: 16), child: Text('Je n’ai pas de fichier : l’atelier crée ma bâche (devis gratuit)', style: texte(13, w: FontWeight.w700).copyWith(decoration: TextDecoration.underline, decorationColor: kV, decorationThickness: 3))),
    );
    if (F.isEmpty) {
      corps.addAll([
        Row(children: [Transform(transform: Matrix4.skewX(-0.3), child: Container(width: 6, height: 24, color: kV)), const SizedBox(width: 10), Flexible(child: Text('Imprimer ma bâche', style: titre(22)))]),
        const SizedBox(height: 6),
        _s('$matiere, au m² (${euros((pm2 * 100).round())} TTC le m²). Déposez votre visuel : on vous propose la taille et on vérifie l’ourlet et les œillets.'),
        const SizedBox(height: 14),
        GestureDetector(
          onTap: _choisir,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 16),
            decoration: BoxDecoration(color: const Color(0xFFFAFDF7), borderRadius: BorderRadius.circular(18), border: Border.all(color: const Color(0xFFB9C4B4), width: 2.5)),
            child: Column(children: [const Icon(Icons.upload_file_outlined, size: 34), const SizedBox(height: 8), Text('Choisir mes fichiers', style: titre(19)), const SizedBox(height: 4), Text('PDF, JPEG ou PNG', textAlign: TextAlign.center, style: texte(13, c: kG))]),
          ),
        ),
        lien,
      ]);
    } else {
      corps.add(_bande(f));
      corps.add(const SizedBox(height: 12));
      if (f != null && f.etat != 'ok' && f.pret && f.erreur == null) {
        corps.addAll([
          SizedBox(
            height: 30,
            child: ListView(scrollDirection: Axis.horizontal, children: [
              for (var j = 1; j <= 4; j++)
                GestureDetector(
                  onTap: j <= f.max ? () => setState(() => f.etape = j) : null,
                  child: Container(
                    margin: const EdgeInsets.only(right: 6),
                    padding: const EdgeInsets.symmetric(horizontal: 11),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: j == f.etape ? kN : j <= f.max ? kD : const Color(0xFFE6EAE1), borderRadius: BorderRadius.circular(99)),
                    child: Text('${j < f.etape ? '✓ ' : ''}${_etapes[j - 1]}', style: texte(12, c: j == f.etape ? kV : j <= f.max ? _vertF : kG, w: FontWeight.w700)),
                  ),
                ),
            ]),
          ),
          const SizedBox(height: 12),
        ]);
      }
      if (tous || (f != null && f.etat == 'ok')) {
        final liste = tous ? F : [f!];
        corps.add(Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
          decoration: BoxDecoration(color: kD, borderRadius: BorderRadius.circular(14)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('✓ ${liste.length > 1 ? 'Fichiers validés' : 'Fichier validé'}', style: texte(14.5, c: _vertF, w: FontWeight.w700)),
            for (final x in liste)
              Padding(
                padding: const EdgeInsets.only(top: 9),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [Expanded(child: Text(x.nom, style: texte(13.5, w: FontWeight.w600))), Text(euros(x.srv!['total'] as int), style: titre(14.5))]),
                  Text('${x.srv!['detail']}${x.decale ? ' · l’atelier décale le texte' : ''}', style: texte(12.5, c: kG)),
                ]),
              ),
          ]),
        ));
        corps.add(_note('Vous pouvez ajouter une autre bâche avec le + : chacune a ses propres réglages.'));
      } else if (f != null) {
        final q = _question(f);
        corps.addAll([
          if (f.pret && f.erreur == null && f.etape != 4) barreEtapes(f.etape, 4, f.nom),
          if (q.$1.isNotEmpty) ...[const SizedBox(height: 4), Text(q.$1, style: titre(19)), const SizedBox(height: 8)],
          ...q.$2,
        ]);
        if (f.etape == 1 || !f.pret || f.erreur != null) corps.add(lien);
      }
      if (err != null) corps.add(Padding(padding: const EdgeInsets.only(top: 10), child: Text(err!, style: texte(13.5, c: const Color(0xFFB3261E), w: FontWeight.w700))));
    }
    Widget? bas;
    if (tous) {
      bas = _bas(Icons.add, '${_modif != null ? 'Enregistrer dans le panier' : (_modif != null ? 'Enregistrer dans le panier' : 'Ajouter au panier')} · ${euros(totalOk)}', _auPanier, envoi ? null : _choisir, info: 'Total ${euros(totalOk)} TTC');
    } else if (f != null && f.etat == 'ok') {
      final j = F.indexWhere((x) => x.etat != 'ok');
      bas = _bas(null, 'Régler ${F[j].nom}', () => setState(() => cur = j), null);
    } else if (f != null) {
      final ok = f.pret && f.erreur == null, p = ok ? _prix(f) : null, net = p?['net'] as int?;
      final bloque = !ok || net == null || (f.etape == 4 && f.bords.isNotEmpty && !f.decale);
      final lab = envoi ? 'Envoi du fichier…' : f.etape == 4 ? 'Valider ce fichier ✓' : 'Question suivante : ${_etapes[f.etape].toLowerCase()}';
      final info = !ok ? null : '${f.l} × ${f.h} cm · ${f.etape == 2 ? (_finDe(f.fin)?.nom ?? '').replaceAll('tous les ', '') : net != null ? '${euros(net)} TTC' : '…'}';
      bas = _bas(f.etape <= 1 || !ok ? Icons.delete_outline : Icons.arrow_back, lab, !bloque && !envoi ? () => _suivant(f) : null, envoi ? null : (f.etape <= 1 || !ok ? _retirer : () => setState(() => f.etape--)), info: info);
    }
    return PopScope(
      canPop: f == null || f.etat == 'ok' || f.etape <= 1 || !f.pret || f.erreur != null,
      onPopInvokedWithResult: (pop, _) {
        if (!pop && f != null && f.etape > 1) setState(() => f.etape--);
      },
      child: Scaffold(
        backgroundColor: const Color(0xFFF4F6F2),
        body: Column(children: [EnteteM('Bâches', sous, ligne: true), Expanded(child: ListView(controller: _defil, padding: const EdgeInsets.fromLTRB(16, 12, 16, 20), children: corps))]),
        bottomNavigationBar: bas,
      ),
    );
  }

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

/// La bâche à l'échelle : le visuel, l'ourlet voilé, les œillets, et en orange le bord où un texte passe sous l'ourlet
class _Bache extends CustomPainter {
  final ui.Image? im;
  final double lcm;
  final bool ourlet;
  final List<(double, double)> oe;
  final List<String> bords;
  _Bache(this.im, this.lcm, this.ourlet, this.oe, this.bords);
  @override
  void paint(Canvas cv, Size s) {
    cv.drawRect(Offset.zero & s, Paint()..color = Colors.white);
    if (im != null) {
      final iw = im!.width.toDouble(), ih = im!.height.toDouble(), sc = math.min(s.width / iw, s.height / ih);
      cv.drawImageRect(im!, Rect.fromLTWH(0, 0, iw, ih), Rect.fromLTWH((s.width - iw * sc) / 2, (s.height - ih * sc) / 2, iw * sc, ih * sc), Paint()..filterQuality = FilterQuality.medium);
    }
    final px = s.width / lcm;
    if (ourlet) {
      final b = math.max(4.0, _ourlet * px), v = Paint()..color = const Color(0x38FFFFFF);
      cv.drawRect(Rect.fromLTWH(0, 0, s.width, b), v);
      cv.drawRect(Rect.fromLTWH(0, s.height - b, s.width, b), v);
      cv.drawRect(Rect.fromLTWH(0, b, b, s.height - 2 * b), v);
      cv.drawRect(Rect.fromLTWH(s.width - b, b, b, s.height - 2 * b), v);
    }
    final z = (_ourlet + 1.5) * px, o = Paint()
      ..color = const Color(0xFFE8A400)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    for (final c in bords) {
      switch (c) {
        case 'en bas':
          cv.drawRect(Rect.fromLTWH(z, s.height - z, s.width - 2 * z, z - 2), o);
        case 'en haut':
          cv.drawRect(Rect.fromLTWH(z, 2, s.width - 2 * z, z - 2), o);
        case 'à gauche':
          cv.drawRect(Rect.fromLTWH(2, z, z - 2, s.height - 2 * z), o);
        case 'à droite':
          cv.drawRect(Rect.fromLTWH(s.width - z, z, z - 2, s.height - 2 * z), o);
      }
    }
    final m = math.max(5.0, _ourlet / 2 * px + 2);
    for (final p in oe) {
      final c = Offset(m + p.$1 * (s.width - 2 * m), m + p.$2 * (s.height - 2 * m));
      cv.drawCircle(c, 3.4, Paint()..color = const Color(0xFFE9ECE6));
      cv.drawCircle(c, 3.4, Paint()
        ..color = const Color(0xFF6D7568)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.1);
    }
    cv.drawRect((Offset.zero & s).deflate(0.5), Paint()
      ..color = const Color(0x40000000)
      ..style = PaintingStyle.stroke);
  }

  @override
  bool shouldRepaint(covariant _Bache o) => true;
}
