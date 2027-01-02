import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'api.dart';
import 'etat.dart';
import 'familles.dart';
import 'fichiers.dart' show pl;
import 'theme.dart';

/// Livre photo dans l'appli (maquette L validée le 02/01/2027) : 4 étapes, sans passer par le site.
/// 1 Photos (galerie, jusqu'à 60) · 2 Couverture (photo, titre, sous-titre, couleur de la bande) · 3 Pages (1, 2 ou 4 photos, légende)
/// · 4 Commande (pages, exemplaires). Comme sur le site : le téléphone fabrique un PDF (une image par page A5) et l'envoie
/// à /api/commande-v2/creer (nature « livre ») ; rien ne part avant « Ajouter au panier ».

const _bord = Color(0xFFE1E5DC), _trait = Color(0xFFEEF1EB), _gris = Color(0xFF8A9186), _pale = Color(0xFFF3F6F0), _sous = Color(0xFF5B6358);
const _bandes = [Color(0xFF0D0F0D), Color(0xFF79FF22), Color(0xFFFFFFFF), Color(0xFF219EBC), Color(0xFFE76F51)];
const _maxPhotos = 60, _larg = 1000, _haut = 1414;
String _eur(double v) => '${v.toStringAsFixed(2).replaceAll('.', ',')} €';

class _Photo {
  final String chemin, nom;
  ui.Image? vign;
  bool choisie = true;
  _Photo(this.chemin, this.nom);
}

class _Page {
  int dispo = 1;
  List<_Photo?> cases = [null];
  String texte = '';
  void changer(int n) {
    cases = [for (var i = 0; i < n; i++) i < cases.length ? cases[i] : null];
    dispo = n;
  }
}

class LivrePhoto extends StatefulWidget {
  const LivrePhoto({super.key});
  @override
  State<LivrePhoto> createState() => _LivrePhotoState();
}

class _LivrePhotoState extends State<LivrePhoto> {
  int etape = 1, cur = 1, nb = 20, qte = 1;
  final photos = <_Photo>[];
  final pages = List.generate(20, (_) => _Page()); // 0 = couverture, nb-1 = dos (les pages en trop sont gardées si le client revient à 20)
  _Photo? couv, sel;
  Color bande = _bandes[0];
  final titreC = TextEditingController(text: 'Mon livre photo'), sousC = TextEditingController(), legC = TextEditingController();
  String? msg;
  bool envoi = false, videsVues = false;
  double? prix;

  @override
  void initState() {
    super.initState();
    final p = Familles.i.produits.where((x) => x['ref'] == 'LIV-0001' || x['famille'] == 'livre').firstOrNull;
    if (p != null && p['ttc'] is num && (p['ttc'] as num) > 0 && p['actifAppli'] != false) {
      final t = (p['ttc'] as num).toDouble(), pr = p['promo'];
      prix = pr is Map && pr['ttc'] is num && (pr['ttc'] as num) < t ? (pr['ttc'] as num).toDouble() : t;
    }
  }

  @override
  void dispose() {
    titreC.dispose();
    sousC.dispose();
    legC.dispose();
    super.dispose();
  }

  List<_Photo> get _choisies => photos.where((p) => p.choisie).toList();
  List<_Page> get _livre => [...pages.take(nb - 1), pages[pages.length - 1]];
  int get _dos => nb - 1;
  _Page _pg(int i) => i == _dos ? pages.last : pages[i];

  // ---------------------------------------------------------------- photos
  Future<void> _galerie() async {
    final r = await FilePicker.platform.pickFiles(type: FileType.image, allowMultiple: true);
    if (r == null || !mounted) return;
    var trop = false;
    for (final f in r.files) {
      if (f.path == null) continue;
      if (photos.length >= _maxPhotos) {
        trop = true;
        break;
      }
      final p = _Photo(f.path!, f.name);
      photos.add(p);
      _vignette(p);
    }
    setState(() => msg = trop ? 'Maximum $_maxPhotos photos.' : null);
  }

  Future<void> _vignette(_Photo p) async {
    try {
      final o = await File(p.chemin).readAsBytes();
      final d = await ui.ImageDescriptor.encoded(await ui.ImmutableBuffer.fromUint8List(o));
      final pay = d.width >= d.height;
      p.vign = (await (await ui.instantiateImageCodec(o, targetWidth: pay ? null : 360, targetHeight: pay ? 360 : null)).getNextFrame()).image;
    } catch (_) {
      photos.remove(p);
      msg = 'Impossible de lire « ${p.nom} ». Choisissez une photo JPEG ou PNG.';
    }
    if (mounted) setState(() {});
  }

  void _aller(int n) {
    FocusScope.of(context).unfocus();
    if (n >= 2) {
      // les photos décochées sortent du livre
      for (final pg in pages) {
        pg.cases = [for (final c in pg.cases) c != null && c.choisie ? c : null];
      }
      if (couv != null && !couv!.choisie) couv = null;
      couv ??= _choisies.firstOrNull;
    }
    if (n == 3) legC.text = _pg(cur).texte;
    setState(() {
      etape = n;
      msg = null;
      sel = null;
    });
  }

  // ---------------------------------------------------------------- interface commune
  Widget _etapes() {
    const t = ['1 · Photos', '2 · Couverture', '3 · Pages', '4 · Commande'];
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 4),
      child: Row(children: [
        for (var n = 1; n <= 4; n++) ...[
          if (n > 1) const SizedBox(width: 6),
          Expanded(
            child: GestureDetector(
              onTap: etape > n ? () => _aller(n) : null,
              child: Container(
                padding: const EdgeInsets.only(top: 6),
                decoration: BoxDecoration(border: Border(top: BorderSide(color: etape == n ? kV : etape > n ? kN : const Color(0xFFE3E7DF), width: 3))),
                child: Text(t[n - 1], maxLines: 1, overflow: TextOverflow.ellipsis, style: texte(11.5, c: etape >= n ? kN : _gris, w: FontWeight.w600)),
              ),
            ),
          ),
        ],
      ]),
    );
  }

  Widget _h2(String t, {Widget? fin}) => Padding(
        padding: const EdgeInsets.only(top: 10, bottom: 4),
        child: Row(children: [
          Transform(transform: Matrix4.skewX(-0.25), alignment: Alignment.center, child: Container(width: 4, height: 17, decoration: BoxDecoration(color: kV, borderRadius: BorderRadius.circular(2)))),
          const SizedBox(width: 8),
          Expanded(child: Text(t, style: titre(19))),
          if (fin != null) fin,
        ]),
      );
  Widget _p(String t) => Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(t, style: texte(13, c: _sous)));
  Widget _mini(String t) => Padding(padding: const EdgeInsets.only(top: 14, bottom: 6), child: Text(t, style: texte(12, c: _sous, w: FontWeight.w600)));
  Widget _astuce(InlineSpan t) => Container(
        width: double.infinity,
        margin: const EdgeInsets.only(top: 12),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(color: const Color(0xFFF6FBF1), borderRadius: BorderRadius.circular(10)),
        child: Text.rich(t, style: texte(12.5, c: _sous).copyWith(height: 1.45)),
      );
  Widget _rad(bool on) => Container(
        width: 20,
        height: 20,
        decoration: BoxDecoration(shape: BoxShape.circle, color: on ? kV : Colors.white, border: Border.all(color: on ? kN : const Color(0xFFB8BEB3), width: on ? 6 : 1.5)),
      );
  Widget _img(_Photo? p, {BoxFit fit = BoxFit.cover}) =>
      p?.vign == null ? Container(color: _pale) : RawImage(image: p!.vign, fit: fit, width: double.infinity, height: double.infinity);
  Widget _champ(TextEditingController c, String ph, {ValueChanged<String>? f}) => TextField(
        controller: c,
        onChanged: f,
        maxLength: 60,
        style: texte(15),
        decoration: InputDecoration(
          hintText: ph,
          counterText: '',
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFFCFD5C9))),
          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: kN, width: 1.5)),
        ),
      );
  Widget? _message() => msg == null ? null : Padding(padding: const EdgeInsets.only(top: 10), child: Text(msg!, style: texte(13, c: kRouge, w: FontWeight.w600)));

  // ---------------------------------------------------------------- 1 · vos photos
  Widget _etape1() {
    final n = _choisies.length;
    return ListView(padding: const EdgeInsets.fromLTRB(18, 0, 18, 24), children: [
      _h2('Vos photos'),
      _p('Touchez pour choisir, jusqu’à $_maxPhotos photos. Elles restent sur le téléphone jusqu’à la commande.'),
      if (photos.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Text.rich(TextSpan(children: [
            TextSpan(text: '$n photo${n > 1 ? 's' : ''} choisie${n > 1 ? 's' : ''}', style: texte(13, w: FontWeight.w600)),
            TextSpan(text: ' · il en faut environ ${nb - 1} pour un livre de $nb pages'),
          ]), style: texte(13, c: _sous)),
        ),
      GridView.count(
        crossAxisCount: 3,
        mainAxisSpacing: 6,
        crossAxisSpacing: 6,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        children: [
          GestureDetector(
            onTap: _galerie,
            child: CustomPaint(
              painter: _Pointilles(),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [Text('+', style: titre(24)), Text('Galerie', style: texte(12, c: _sous))]),
            ),
          ),
          for (final p in photos)
            GestureDetector(
              onTap: () => setState(() => p.choisie = !p.choisie),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Stack(fit: StackFit.expand, children: [
                  Opacity(opacity: p.choisie ? 1 : .45, child: _img(p)),
                  Positioned(
                    top: 5,
                    right: 5,
                    child: Container(
                      width: 20,
                      height: 20,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(shape: BoxShape.circle, color: p.choisie ? kV : Colors.white70, border: Border.all(color: kN, width: 2)),
                      child: p.choisie ? const Icon(Icons.check, size: 12, color: kN) : null,
                    ),
                  ),
                ]),
              ),
            ),
        ],
      ),
      if (msg != null) _message()!,
    ]);
  }

  // ---------------------------------------------------------------- 2 · la couverture
  Widget _couverture(double l) {
    final clair = bande.computeLuminance() > .5, tc = clair ? kN : Colors.white;
    return Container(
      width: l,
      height: l * 210 / 148,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: bande, borderRadius: BorderRadius.circular(3), boxShadow: const [BoxShadow(color: Color(0x1F000000), blurRadius: 14, offset: Offset(0, 4))]),
      child: Column(children: [
        Expanded(flex: 78, child: couv == null ? Container(color: Colors.white54, alignment: Alignment.center, child: Text('+ photo', style: texte(11, c: _gris))) : _img(couv)),
        Expanded(
          flex: 22,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Text(titreC.text, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: GoogleFonts.outfit(fontSize: l / 12, fontWeight: FontWeight.w800, color: tc)),
              if (sousC.text.isNotEmpty) Text(sousC.text, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: texte(l / 24, c: clair ? _sous : const Color(0xFFCFD5C9))),
            ]),
          ),
        ),
      ]),
    );
  }

  Widget _plateau(void Function(_Photo) f, {Map<_Photo, int>? num}) {
    final L = _choisies;
    return GridView.count(
      crossAxisCount: 8,
      mainAxisSpacing: 4,
      crossAxisSpacing: 4,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      children: [
        for (final p in L)
          GestureDetector(
            onTap: () => f(p),
            child: Container(
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(5), border: sel == p || (etape == 2 && couv == p) ? Border.all(color: kN, width: 2) : null),
              child: Stack(fit: StackFit.expand, children: [
                _img(p),
                if (num?[p] != null)
                  Positioned(
                    right: 2,
                    bottom: 2,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      decoration: BoxDecoration(color: kN, borderRadius: BorderRadius.circular(4)),
                      child: Text('${num![p]}', style: texte(8, c: kV, w: FontWeight.w700)),
                    ),
                  ),
              ]),
            ),
          ),
      ],
    );
  }

  Widget _etape2() => ListView(padding: const EdgeInsets.fromLTRB(18, 0, 18, 24), children: [
        _h2('La couverture'),
        _p('Touchez une photo en bas pour la mettre en couverture.'),
        Container(
          padding: const EdgeInsets.symmetric(vertical: 16),
          decoration: BoxDecoration(color: _pale, borderRadius: BorderRadius.circular(14)),
          child: Center(child: _couverture(150)),
        ),
        _mini('Titre'),
        _champ(titreC, 'Mon livre photo', f: (_) => setState(() {})),
        _mini('Sous-titre'),
        _champ(sousC, 'Facultatif', f: (_) => setState(() {})),
        _mini('Couleur de la bande'),
        Row(children: [
          for (final c in _bandes)
            GestureDetector(
              onTap: () => setState(() => bande = c),
              child: Container(
                width: 30,
                height: 30,
                margin: const EdgeInsets.only(right: 10),
                decoration: BoxDecoration(shape: BoxShape.circle, color: c, border: Border.all(color: Colors.white, width: 2), boxShadow: [BoxShadow(color: bande == c ? kN : const Color(0xFFCFD5C9), spreadRadius: bande == c ? 2 : 1)]),
              ),
            ),
        ]),
        _mini('Photo de couverture'),
        _plateau((p) => setState(() => couv = p)),
      ]);

  // ---------------------------------------------------------------- 3 · les pages
  /// Cases d'une page (en fraction de la page), comme sur le site
  static List<Rect> _cases(int dispo, bool leg) {
    const m = .06, g = .03;
    final bas = leg ? .08 : 0.0, zw = 1 - 2 * m, zh = 1 - 2 * m * 148 / 210 - bas;
    final my = m * 148 / 210, gy = g * 148 / 210;
    if (dispo == 1) return [Rect.fromLTWH(m, my, zw, zh)];
    if (dispo == 2) {
      final hh = (zh - gy) / 2;
      return [Rect.fromLTWH(m, my, zw, hh), Rect.fromLTWH(m, my + hh + gy, zw, hh)];
    }
    final cw = (zw - g) / 2, ch = (zh - gy) / 2;
    return [Rect.fromLTWH(m, my, cw, ch), Rect.fromLTWH(m + cw + g, my, cw, ch), Rect.fromLTWH(m, my + ch + gy, cw, ch), Rect.fromLTWH(m + cw + g, my + ch + gy, cw, ch)];
  }

  Widget _page(_Page pg, double l, {bool edit = false}) {
    final h = l * 210 / 148, C = _cases(pg.dispo, pg.texte.isNotEmpty || edit);
    return Container(
      width: l,
      height: h,
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(edit ? 3 : 2), boxShadow: edit ? const [BoxShadow(color: Color(0x1F000000), blurRadius: 14, offset: Offset(0, 4))] : null, border: edit ? null : Border.all(color: const Color(0xFFDFE4DB))),
      child: Stack(children: [
        for (var i = 0; i < C.length; i++)
          Positioned(
            left: C[i].left * l,
            top: C[i].top * h,
            width: C[i].width * l,
            height: C[i].height * h,
            child: GestureDetector(
              onTap: edit ? () => _caseTouchee(pg, i) : null,
              child: pg.cases[i] != null
                  ? ClipRRect(borderRadius: BorderRadius.circular(2), child: _img(pg.cases[i]))
                  : edit
                      ? CustomPaint(painter: _Pointilles(r: 2), child: Center(child: Text('+ photo', style: texte(11, c: _gris))))
                      : const SizedBox(),
            ),
          ),
        if (pg.texte.isNotEmpty)
          Positioned(left: 6, right: 6, bottom: h * .02, height: h * .06, child: Center(child: Text(pg.texte, maxLines: 1, overflow: TextOverflow.ellipsis, style: texte(edit ? 11 : 5, w: FontWeight.w500, c: const Color(0xFF333333))))),
      ]),
    );
  }

  void _caseTouchee(_Page pg, int i) => setState(() {
        if (sel != null) {
          pg.cases[i] = sel;
          sel = null;
          msg = null;
        } else if (pg.cases[i] != null) {
          pg.cases[i] = null;
          msg = null;
        } else {
          msg = 'Touchez une photo en bas pour la placer ici.';
        }
      });

  void _placer(_Photo p) => setState(() {
        final pg = _pg(cur), i = pg.cases.indexOf(null);
        if (i >= 0 && sel == null) {
          pg.cases[i] = p;
          msg = null;
        } else {
          sel = sel == p ? null : p;
          msg = sel == null ? null : 'Touchez maintenant la photo de la page à remplacer.';
        }
      });

  void _auto() => setState(() {
        final u = <_Photo>{for (var i = 1; i < nb; i++) ..._pg(i).cases.whereType<_Photo>()};
        final libres = _choisies.where((p) => !u.contains(p) && p != couv).toList();
        if (libres.isEmpty) {
          msg = 'Toutes vos photos sont déjà placées.';
          return;
        }
        var k = 0;
        for (var i = 1; i < _dos && k < libres.length; i++) {
          final pg = _pg(i);
          for (var j = 0; j < pg.cases.length && k < libres.length; j++) {
            if (pg.cases[j] == null) pg.cases[j] = libres[k++];
          }
        }
        msg = k < libres.length ? '${libres.length - k} photo(s) n’ont pas trouvé de place : passez des pages à 2 ou 4 photos.' : null;
      });

  void _voir(int i) {
    if (i < 1 || i > _dos) return;
    setState(() {
      cur = i;
      sel = null;
      msg = null;
      legC.text = _pg(i).texte;
    });
  }

  Widget _etape3() {
    final pg = _pg(cur), num = <_Photo, int>{};
    for (var i = 1; i <= _dos; i++) {
      for (final c in _pg(i).cases) {
        if (c != null) num.putIfAbsent(c, () => i + 1);
      }
    }
    Widget fl(IconData ic, int vers) => GestureDetector(
          onTap: vers >= 1 && vers <= _dos ? () => _voir(vers) : null,
          child: Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: Icon(ic, size: 22, color: vers >= 1 && vers <= _dos ? kN : const Color(0xFFCFD5C9))),
        );
    return ListView(padding: const EdgeInsets.fromLTRB(18, 0, 18, 24), children: [
      _h2(cur == _dos ? 'Dos du livre' : 'Page ${cur + 1} sur $nb', fin: Row(children: [fl(Icons.chevron_left_rounded, cur - 1), fl(Icons.chevron_right_rounded, cur + 1)])),
      GestureDetector(
        onHorizontalDragEnd: (d) => (d.primaryVelocity ?? 0) < -200 ? _voir(cur + 1) : (d.primaryVelocity ?? 0) > 200 ? _voir(cur - 1) : null,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 16),
          decoration: BoxDecoration(color: _pale, borderRadius: BorderRadius.circular(14)),
          child: Center(child: _page(pg, 220, edit: true)),
        ),
      ),
      const SizedBox(height: 12),
      SizedBox(
        height: 50,
        child: ListView(scrollDirection: Axis.horizontal, children: [
          for (var i = 0; i <= _dos; i++)
            GestureDetector(
              onTap: i == 0 ? () => _aller(2) : () => _voir(i),
              child: Container(
                width: 36,
                margin: const EdgeInsets.only(right: 6),
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(3), border: i == cur ? Border.all(color: kN, width: 2) : null),
                child: Stack(children: [
                  Positioned.fill(child: i == 0 ? ClipRRect(borderRadius: BorderRadius.circular(2), child: Container(color: bande, child: _img(couv))) : FittedBox(child: _page(_pg(i), 34))),
                  Positioned(left: 0, right: 0, bottom: 2, child: Text(i == 0 ? 'C' : i == _dos ? 'Dos' : '${i + 1}', textAlign: TextAlign.center, style: texte(9, c: i == 0 || _pg(i).cases.any((c) => c != null) ? Colors.white : _gris, w: FontWeight.w600).copyWith(shadows: const [Shadow(blurRadius: 2, color: Colors.black38)]))),
                ]),
              ),
            ),
        ]),
      ),
      _mini('Photos sur cette page'),
      Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: _bord)),
        child: Row(children: [
          for (final n in [1, 2, 4])
            Expanded(
              child: InkWell(
                onTap: () => setState(() => pg.changer(n)),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(border: n == 1 ? null : const Border(left: BorderSide(color: _trait))),
                  child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [_rad(pg.dispo == n), const SizedBox(width: 6), Text('$n', style: texte(14))]),
                ),
              ),
            ),
        ]),
      ),
      _mini('Légende'),
      _champ(legC, 'Facultatif', f: (v) => setState(() => pg.texte = v.trim())),
      _mini('Vos photos · touchez-en une pour la placer'),
      _plateau(_placer, num: num),
      if (msg != null) _message()!,
      GestureDetector(
        onTap: _auto,
        child: _astuce(const TextSpan(children: [
          TextSpan(text: 'Pressé ? '),
          TextSpan(text: 'Placer mes photos automatiquement', style: TextStyle(color: kN, fontWeight: FontWeight.w700)),
          TextSpan(text: ' : vous pourrez ensuite déplacer ce que vous voulez.'),
        ])),
      ),
    ]);
  }

  // ---------------------------------------------------------------- 4 · commande
  Widget _etape4() => ListView(padding: const EdgeInsets.fromLTRB(18, 0, 18, 24), children: [
        _h2('Votre livre'),
        _p('Livre A5 · couverture 200 g · intérieur papier gloss · agrafé · imprimé à Chauché'),
        _mini('Nombre de pages'),
        Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: _bord)),
          child: Column(children: [
            for (final n in [20, 16, 12, 8])
              InkWell(
                onTap: () => setState(() {
                  nb = n;
                  videsVues = false;
                  if (cur > _dos) cur = _dos;
                }),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                  decoration: BoxDecoration(border: n == 20 ? null : const Border(top: BorderSide(color: _trait))),
                  child: Row(children: [
                    _rad(nb == n),
                    const SizedBox(width: 12),
                    Expanded(child: Text('$n pages', style: texte(15.5, w: FontWeight.w600))),
                    if (nb == n && prix != null) Text(_eur(prix!), style: texte(13, c: _gris)),
                  ]),
                ),
              ),
          ]),
        ),
        if (_perdues > 0) Padding(padding: const EdgeInsets.only(top: 8), child: Text('$_perdues page(s) avec des photos ne seront pas dans le livre (elles restent gardées si vous revenez à 20 pages).', style: texte(12.5, c: _sous))),
        _mini('Exemplaires'),
        Row(children: [
          Container(
            height: 36,
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(99), border: Border.all(color: const Color(0xFFCFD5C9))),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              _pas('−', qte > 1 ? () => setState(() => qte--) : null),
              SizedBox(width: 30, child: Text('$qte', textAlign: TextAlign.center, style: texte(15, w: FontWeight.w600))),
              _pas('+', qte < 20 ? () => setState(() => qte++) : null),
            ]),
          ),
        ]),
        _astuce(const TextSpan(children: [
          TextSpan(text: 'Le livre arrive dans '),
          TextSpan(text: 'votre panier de l’appli', style: TextStyle(color: kN, fontWeight: FontWeight.w700)),
          TextSpan(text: ', avec vos autres commandes. Vos photos partent à l’atelier seulement quand vous validez.'),
        ])),
        if (msg != null) _message()!,
      ]);

  int get _perdues => [for (var i = nb - 1; i < pages.length - 1; i++) pages[i]].where((p) => p.cases.any((c) => c != null)).length;

  Widget _pas(String t, VoidCallback? f) => GestureDetector(
        onTap: f,
        behavior: HitTestBehavior.opaque,
        child: SizedBox(width: 36, height: 36, child: Center(child: Text(t, style: texte(18, c: f == null ? const Color(0xFFCFD5C9) : kN)))),
      );

  // ---------------------------------------------------------------- PDF et envoi
  Future<void> _commander() async {
    if (envoi) return;
    if (prix == null) return setState(() => msg = 'Le livre photo est indisponible pour le moment.');
    final L = _livre;
    final vides = [for (var i = 1; i < L.length; i++) L[i]].where((p) => !p.cases.any((c) => c != null)).length;
    if (couv == null && vides == L.length - 1) return setState(() => msg = 'Placez au moins une photo dans votre livre.');
    if (vides > 0 && !videsVues) {
      return setState(() {
        videsVues = true;
        msg = '$vides page(s) sont vides : elles seront imprimées blanches. Touchez encore « Ajouter au panier » pour commander quand même.';
      });
    }
    setState(() {
      envoi = true;
      msg = null;
    });
    try {
      final chemin = await _pdf(L);
      if (mounted) setState(() => msg = 'Envoi de votre livre…');
      final r = await Api.envoyer('/api/commande-v2/creer', {
        'lignes': jsonEncode([
          {'nature': 'livre', 'pages': nb, 'qte': qte}
        ]),
        'panierId': await Api.panierId(),
        'canal': 'appli',
        'prixAttenduCentimes': '${(prix! * 100).round() * qte}',
      }, chemin, 'livre-photo.pdf');
      if (!r.ok || r.m['id'] == null) throw Exception(r.erreur);
      final lg = r.m['lignes'] is List && (r.m['lignes'] as List).isNotEmpty ? (r.m['lignes'] as List).first : null;
      final tot = r.m['total'] != null ? centimes(r.m['total']) : (prix! * 100).round() * qte;
      etat.ajouter(Ligne(lg is Map && lg['nom'] != null ? '${lg['nom']}' : 'Livre photo A5', '$nb pages A5 · couverture 200 g · intérieur gloss · agrafé · ${pl(qte, 'exemplaire')}', '', tot, id: '${r.m['id']}', qte: 1));
      if (!mounted) return;
      etat.aller(2);
      Navigator.of(context).popUntil((x) => x.isFirst);
    } catch (e) {
      if (!mounted) return;
      final t = e.toString();
      setState(() {
        envoi = false;
        msg = t.startsWith('Exception: ') ? t.substring(11) : 'Impossible de préparer le livre. Réessayez.';
      });
    }
  }

  /// Une image JPEG 1000 × 1414 par page A5, dessinée comme sur le site, puis un PDF
  Future<String> _pdf(List<_Page> L) async {
    final cache = <_Photo, ui.Image>{};
    Future<ui.Image> grande(_Photo p) async => cache[p] ??= (await (await ui.instantiateImageCodec(await File(p.chemin).readAsBytes(), targetWidth: _larg)).getNextFrame()).image;
    final doc = pw.Document();
    for (var i = 0; i < L.length; i++) {
      if (mounted) setState(() => msg = 'Préparation de votre livre… page ${i + 1} sur ${L.length}');
      final rec = ui.PictureRecorder(), c = Canvas(rec);
      const w = _larg * 1.0, h = _haut * 1.0;
      c.drawRect(const Rect.fromLTWH(0, 0, w, h), Paint()..color = Colors.white);
      if (i == 0) {
        c.drawRect(const Rect.fromLTWH(0, 0, w, h), Paint()..color = bande);
        if (couv != null) _couvrir(c, await grande(couv!), const Rect.fromLTWH(0, 0, w, h * .78));
        final tc = bande.computeLuminance() > .5 ? kN : Colors.white;
        _texte(c, titreC.text.trim(), GoogleFonts.outfit(fontSize: w / 12, fontWeight: FontWeight.w800, color: tc), h * .86);
        if (sousC.text.trim().isNotEmpty) _texte(c, sousC.text.trim(), GoogleFonts.inter(fontSize: w / 24, fontWeight: FontWeight.w600, color: tc), h * .93);
      } else {
        final pg = L[i], C = _cases(pg.dispo, pg.texte.isNotEmpty);
        for (var j = 0; j < C.length; j++) {
          final p = pg.cases[j];
          if (p != null) _couvrir(c, await grande(p), Rect.fromLTWH(C[j].left * w, C[j].top * h, C[j].width * w, C[j].height * h));
        }
        if (pg.texte.isNotEmpty) _texte(c, pg.texte, GoogleFonts.inter(fontSize: w / 28, fontWeight: FontWeight.w600, color: const Color(0xFF333333)), h * .95);
        if (i == L.length - 1 && !pg.cases.any((x) => x != null) && pg.texte.isEmpty) {
          _texte(c, 'Imprimé à l’Atelier Mika · atelier-mika.fr', GoogleFonts.inter(fontSize: w / 40, fontWeight: FontWeight.w600, color: const Color(0xFF9AA592)), h * .95);
        }
      }
      final im = await rec.endRecording().toImage(_larg, _haut);
      final rgba = (await im.toByteData(format: ui.ImageByteFormat.rawRgba))!;
      im.dispose();
      final jpg = img.encodeJpg(img.Image.fromBytes(width: _larg, height: _haut, bytes: rgba.buffer, numChannels: 4), quality: 82);
      doc.addPage(pw.Page(pageFormat: PdfPageFormat.a5, margin: pw.EdgeInsets.zero, build: (_) => pw.Image(pw.MemoryImage(jpg), fit: pw.BoxFit.fill)));
    }
    for (final x in cache.values) {
      x.dispose();
    }
    final f = File('${(await getTemporaryDirectory()).path}/livre-photo-${DateTime.now().millisecondsSinceEpoch}.pdf');
    await f.writeAsBytes(await doc.save());
    return f.path;
  }

  void _couvrir(Canvas c, ui.Image im, Rect r) {
    final s = math.max(r.width / im.width, r.height / im.height), sw = r.width / s, sh = r.height / s;
    c.drawImageRect(im, Rect.fromLTWH((im.width - sw) / 2, (im.height - sh) / 2, sw, sh), r, Paint()..filterQuality = FilterQuality.high);
  }

  void _texte(Canvas c, String t, TextStyle st, double y) {
    final tp = TextPainter(text: TextSpan(text: t, style: st), textAlign: TextAlign.center, textDirection: TextDirection.ltr, maxLines: 1, ellipsis: '…')..layout(maxWidth: _larg * .88);
    tp.paint(c, Offset((_larg - tp.width) / 2, y - tp.height / 2));
  }

  // ---------------------------------------------------------------- écran
  @override
  Widget build(BuildContext context) {
    final n = _choisies.length;
    // barre du bas blanche et bouton vert, comme la maquette L
    Widget barre(Widget enfant) => Container(
          padding: EdgeInsets.fromLTRB(18, 12, 18, 14 + MediaQuery.of(context).padding.bottom),
          decoration: const BoxDecoration(color: Colors.white, border: Border(top: BorderSide(color: kT))),
          child: enfant,
        );
    Widget vert(String t, VoidCallback f, {bool large = true, bool pale = false}) => GestureDetector(
          onTap: f,
          child: Container(
            width: large ? double.infinity : null,
            padding: EdgeInsets.symmetric(horizontal: 20, vertical: large ? 15 : 12),
            decoration: BoxDecoration(color: pale ? const Color(0xFFC9F5A8) : kV, borderRadius: BorderRadius.circular(99)),
            child: Text(t, textAlign: TextAlign.center, style: titre(large ? 16.5 : 15)),
          ),
        );
    final ttc = prix == null ? 0 : (prix! * 100).round() * qte;
    final bas = switch (etape) {
      1 => barre(vert('Continuer', n == 0 ? () => setState(() => msg = 'Choisissez au moins une photo dans la galerie.') : () => _aller(2), pale: n == 0)),
      2 => barre(vert('Continuer', () => _aller(3))),
      3 => barre(vert('Continuer', () => _aller(4))),
      _ => barre(Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text('Total TTC', style: texte(13, c: _sous)),
              Text(prix == null ? '—' : euros(ttc), style: titre(26)),
              if (prix != null) Text('dont TVA 20 % : ${euros(tvaDe(ttc))}', style: texte(12, c: _sous)),
            ]),
          ),
          envoi
              ? const SizedBox(width: 60, height: 44, child: Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: kN))))
              : vert('Ajouter au panier', _commander, large: false),
        ])),
    };
    return PopScope(
      canPop: etape == 1 && !envoi,
      onPopInvokedWithResult: (ok, _) {
        if (!ok && !envoi) _aller(etape - 1);
      },
      child: Scaffold(
        backgroundColor: Colors.white,
        appBar: const Haut(titreTxt: 'Livre photo', retour: true, panier: false),
        body: Column(children: [
          _etapes(),
          Expanded(child: switch (etape) { 1 => _etape1(), 2 => _etape2(), 3 => _etape3(), _ => _etape4() }),
        ]),
        bottomNavigationBar: bas,
      ),
    );
  }
}

/// Contour en pointillés (case vide, bouton Galerie)
class _Pointilles extends CustomPainter {
  final double r;
  _Pointilles({this.r = 8});
  @override
  void paint(Canvas canvas, Size s) {
    final p = Paint()
      ..color = const Color(0xFFB8BEB3)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final chemin = Path()..addRRect(RRect.fromRectAndRadius(Offset.zero & s, Radius.circular(r)));
    for (final m in chemin.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 9) {
        canvas.drawPath(m.extractPath(d, math.min(d + 5, m.length)), p);
      }
    }
  }

  @override
  bool shouldRepaint(_Pointilles o) => false;
}
