import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'tutoriel.dart';
import 'theme.dart';
import 'reprise.dart';
import 'etat.dart';
import 'api.dart';
import 'commun.dart';
import 'fichiers.dart';
import 'ajuster.dart';

const _orange = Color(0xFFFF8A00), _orangeF = Color(0xFFD96F00);

/// Tirages photo : nouveau parcours (maquette AG validée le 21/12/2026), le même que sur le site (photos.html).
/// Les photos restent en miniatures en haut (contour noir = en cours, vert = validée, rouge = reste à régler).
/// Une question par écran : format · cadrage (facultatif) · exemplaires · aperçu avec la vérification de la photo.
/// « Mêmes réglages pour toutes » puis « Valider cette photo » : les photos réglées pareil partent ensemble (une seule commande),
/// sauf une photo trop petite pour son format, qui reste à régler tant que le client n'a pas vu son alerte.
/// Les prix viennent de la Gestion (famille photo, /api/produits-v2) ; le serveur les confirme à la validation.

const _ap = 4;
const _etapes = ['Format', 'Cadrage', 'Exemplaires', 'Aperçu'];
const _rouge = Color(0xFFE5322D);
const _vertF = Color(0xFF2E6B00);
const _bord = Color(0xFFDFE4DB);
const _formats = [('10x15', '10 × 15 cm', 'le classique de l’album', 100.0, 150.0), ('13x18', '13 × 18 cm', 'à encadrer', 130.0, 180.0), ('a4', 'A4', '21 × 29,7 cm, grand tirage', 210.0, 297.0)];
double _r2(double v) => (v * 100).round() / 100;
String _eur(double v) => '${_r2(v).toStringAsFixed(2).replaceAll('.', ',')} €';
(String, String, String, double, double) _fmt(String k) => _formats.firstWhere((x) => x.$1 == k);

class _Ph {
  final String orig, nom;
  String chemin;
  int pxW = 0, pxH = 0;
  ui.Image? vign, image;
  bool pret = false, recadree = false;
  String? erreur;
  String etat = 'att'; // att | cur | ok | ko
  int etape = 1, max = 1;
  Map<String, dynamic>? srv; // {id, total, detail, n}
  Map<String, dynamic> c; // format, cadrage (entiere | remplir), qte
  _Ph(this.orig, this.nom, this.c) : chemin = orig;
  bool get paysage => pxW > pxH;
}

class ParcoursPhotos extends StatefulWidget {
  const ParcoursPhotos({super.key});
  @override
  State<ParcoursPhotos> createState() => _ParcoursPhotosState();
}

class _ParcoursPhotosState extends State<ParcoursPhotos> {
  String? _modif; // maquette AR : ligne du panier en cours de modification
  Map<String, double>? T; // format → prix TTC du tirage (promo comprise)
  final F = <_Ph>[];
  int cur = -1;
  bool envoi = false;
  String? err;
  final _defil = ScrollController();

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
      final y = _Ph(ch, nom, {'format': '${x['format'] ?? _dispo.first.$1}', 'cadrage': x['bord'] == 'sans_bord' ? 'remplir' : 'entiere', 'qte': math.max(1, ((x['qte'] as num?)?.toInt() ?? 1))});
      F.add(y);
      an.add(_analyser(y));
    }
    setState(() => cur = F.isEmpty ? -1 : 0);
    await Future.wait(an);
    if (!mounted) return;
    for (final f in F) {
      if (f.erreur != null) continue;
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
    _tarifs().then((t) {
      if (!mounted) return;
      if (t.isEmpty) {
        // Tarifs photo de la Gestion indisponibles : on garde l'ancien écran
        Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => MesFichiers(ProdPhoto())));
        return;
      }
      setState(() => T = t);
    });
  }

  Future<Map<String, double>> _tarifs() async {
    final r = await Api.get('/api/produits-v2');
    final P = r.ok && r.m['produits'] is List ? r.m['produits'] as List : const [];
    final t = <String, double>{};
    for (final p in P) {
      if (p is! Map || p['famille'] != 'photo' || p['actif'] == false || p['actifAppli'] == false || p['ttc'] is! num || (p['ttc'] as num) <= 0) continue;
      final k = '${p['format'] ?? ''}'.toLowerCase();
      if (t.containsKey(k) || !_formats.any((x) => x.$1 == k)) continue;
      final ttc = (p['ttc'] as num).toDouble(), pr = p['promo'];
      t[k] = pr is Map && pr['ttc'] is num && (pr['ttc'] as num) < ttc ? (pr['ttc'] as num).toDouble() : ttc;
    }
    return t;
  }

  List<(String, String, String, double, double)> get _dispo => [for (final x in _formats) if (T!.containsKey(x.$1)) x];

  // ---------------------------------------------------------------- photos et analyse
  Future<void> _choisir() async {
    final r = await FilePicker.platform.pickFiles(type: FileType.image, allowMultiple: true);
    if (r == null || !mounted) return;
    final n = F.length;
    for (final f in r.files) {
      if (f.path == null) continue;
      final x = _Ph(f.path!, f.name, {'format': _dispo.first.$1, 'cadrage': 'entiere', 'qte': 1});
      F.add(x);
      _analyser(x);
    }
    if (F.length == n) return;
    setState(() {
      if (cur < 0 || F[cur].etat == 'ok') cur = n;
    });
  }

  Future<void> _analyser(_Ph f) async {
    try {
      final octets = await File(f.chemin).readAsBytes();
      if (octets.length > 60 * 1024 * 1024) throw Exception('« ${f.nom} » dépasse 60 Mo.');
      final d = await ui.ImageDescriptor.encoded(await ui.ImmutableBuffer.fromUint8List(octets));
      f.pxW = d.width;
      f.pxH = d.height;
      f.vign = (await (await ui.instantiateImageCodec(octets, targetWidth: f.pxW >= f.pxH ? 160 : null, targetHeight: f.pxW < f.pxH ? 160 : null)).getNextFrame()).image;
      f.image = (await (await ui.instantiateImageCodec(octets, targetWidth: f.pxW >= f.pxH ? math.min(900, f.pxW) : null, targetHeight: f.pxW < f.pxH ? math.min(900, f.pxH) : null)).getNextFrame()).image;
    } catch (e) {
      f.erreur = e is Exception ? e.toString().replaceFirst('Exception: ', '') : 'Impossible de lire « ${f.nom} ». Choisissez une photo JPEG ou PNG.';
    }
    f.pret = true;
    if (mounted) setState(() {});
  }

  // ---------------------------------------------------------------- calculs
  double _prix(_Ph f, [Map<String, dynamic>? x]) {
    final c = {...f.c, ...?x};
    return _r2((T![c['format']] ?? 0) * (c['qte'] as int));
  }

  /// Le tirage dans le sens de la photo (mm)
  (double, double) _mm(_Ph f) {
    final d = _fmt(f.c['format']);
    return f.paysage ? (d.$5, d.$4) : (d.$4, d.$5);
  }

  int _ppp(_Ph f) => (math.min(f.pxW, f.pxH) / (_fmt(f.c['format']).$4 / 25.4)).round();
  bool _faible(_Ph f) => f.pxW > 0 && _ppp(f) < 150;
  bool _ratioOk(_Ph f) {
    final d = _fmt(f.c['format']), a = math.max(f.pxW, f.pxH) / math.max(1, math.min(f.pxW, f.pxH)), b = d.$5 / d.$4;
    return (a - b).abs() / b < 0.04;
  }

  List<_Ph> _pareilles(_Ph f) => [
        for (final x in F)
          if (x.etat != 'ok' && x.pret && x.erreur == null && x.c['format'] == f.c['format'] && x.c['qte'] == f.c['qte'] && x.c['cadrage'] == f.c['cadrage'] && (x == f || !_faible(x))) x
      ];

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

  void _copier(_Ph de, _Ph vers) {
    vers.c = {...de.c};
    if (vers.c['cadrage'] == 'entiere' && vers.recadree) {
      vers.chemin = vers.orig;
      vers.recadree = false;
    }
    vers.etape = _ap;
    vers.max = _ap;
  }

  void _haut() => _defil.hasClients ? _defil.animateTo(0, duration: const Duration(milliseconds: 250), curve: Curves.easeOut) : null;

  // ---------------------------------------------------------------- envoi
  Future<void> _valider(List<_Ph> groupe) async {
    final f0 = groupe.first, c = f0.c;
    final ligne = {'nature': 'photo', 'format': c['format'], 'qte': c['qte'], 'n': groupe.length, 'bord': c['cadrage'] == 'remplir' ? 'sans_bord' : 'avec_bord'};
    final r = await Api.envoyerPlusieurs('/api/commande-v2/creer', {'lignes': jsonEncode([ligne]), 'panierId': await Api.panierId(), 'canal': 'appli'}, [for (final f in groupe) (f.chemin, f.nom)]);
    if (!r.ok || r.m['id'] == null) throw Exception(r.erreur);
    final tot = r.m['total'] != null ? centimes(r.m['total']) : (_prix(f0) * groupe.length * 100).round();
    final d = 'Tirage ${_fmt(c['format']).$2} brillant · ${pl(c['qte'] as int, 'tirage')}${c['cadrage'] == 'remplir' ? ' · sans marge' : ''}';
    final id = r.m['id'].toString();
    for (var i = 0; i < groupe.length; i++) {
      groupe[i].srv = {'id': id, 'total': i == 0 ? tot : 0, 'detail': d, 'n': groupe.length};
      groupe[i].etat = 'ok';
    }
  }

  Future<void> _suivant(_Ph f) async {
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
      await _valider(_pareilles(f));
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
        err = t.startsWith('Exception: ') && t.length > 11 ? t.substring(11) : 'L’envoi des photos n’a pas abouti. Vérifiez votre connexion et réessayez.';
      });
    }
  }

  /// Une ligne de panier par commande (les photos validées ensemble)
  List<(String, String, int, int)> _groupes() {
    final vus = <String, (String, String, int, int)>{};
    for (final f in F) {
      final s = f.srv;
      if (s == null) continue;
      final id = s['id'] as String;
      if (vus.containsKey(id)) continue;
      final n = s['n'] as int;
      vus[id] = (id, '${n > 1 ? '$n photos' : f.nom} · ${s['detail']}', s['total'] as int, n);
    }
    return vus.values.toList();
  }

  void _auPanier() {
    etat.remplace = _modif; // maquette AR : la nouvelle ligne prend la place de l'ancienne
    for (final g in _groupes()) {
      etat.ajouter(Ligne('Tirages photo', g.$2, 'assets/img/photos.jpg', g.$3, id: g.$1, qte: 1));
    }
    etat.aller(2);
    Navigator.of(context).popUntil((r) => r.isFirst);
  }

  void _retirer() => setState(() {
        final f = F[cur];
        // une photo validée avec d'autres : sa commande est commune, on remet tout le groupe à régler
        if (f.srv != null) {
          final id = f.srv!['id'];
          for (final x in F) {
            if (x.srv != null && x.srv!['id'] == id) {
              x.srv = null;
              x.etat = 'cur';
            }
          }
        }
        F.removeAt(cur);
        cur = F.isEmpty ? -1 : math.min(cur, F.length - 1);
        if (cur >= 0 && F[cur].etat == 'ok' && F.any((x) => x.etat != 'ok')) cur = F.indexWhere((x) => x.etat != 'ok');
        err = null;
      });

  Future<void> _recadrer(_Ph f) async {
    final mm = _mm(f), d = _fmt(f.c['format']);
    final r = await Navigator.of(context).push<Ajuste>(MaterialPageRoute(builder: (_) => AjusterFichier(chemin: f.orig, nom: f.nom, zone: Zone(mm.$1, mm.$2, 0, true, 'Tirage ${d.$2}'))));
    if (r == null || !mounted) return;
    setState(() {
      f.chemin = r.chemin;
      f.recadree = true;
      f.c['cadrage'] = 'remplir';
      f.pret = false;
    });
    final octets = await File(r.chemin).readAsBytes();
    try {
      final dsc = await ui.ImageDescriptor.encoded(await ui.ImmutableBuffer.fromUint8List(octets));
      f.pxW = dsc.width;
      f.pxH = dsc.height;
      f.image = (await (await ui.instantiateImageCodec(octets, targetWidth: f.pxW >= f.pxH ? math.min(900, f.pxW) : null, targetHeight: f.pxW < f.pxH ? math.min(900, f.pxH) : null)).getNextFrame()).image;
      f.vign = (await (await ui.instantiateImageCodec(octets, targetWidth: f.pxW >= f.pxH ? 160 : null, targetHeight: f.pxW < f.pxH ? 160 : null)).getNextFrame()).image;
    } catch (_) {}
    if (mounted) setState(() => f.pret = true);
  }

  // ---------------------------------------------------------------- éléments d'affichage
  Widget _mini(_Ph f, int i) {
    final (lab, coul) = switch (f.etat) {
      'ok' => ('validée', _vertF),
      'ko' => ('à faire', kG),
      'cur' => ('en cours', _orangeF),
      _ => (f.erreur != null ? 'illisible' : f.pret ? (f.max > 1 || f.etape == _ap ? _fmt(f.c['format']).$2.replaceAll(' cm', '') : 'à régler') : 'lecture…', kG),
    };
    final contour = switch (f.etat) { 'ok' => kV, 'cur' => _orange, _ => const Color(0xFFC3CABD) };   // 24/12 : en cours orange, les autres gris dès le départ
    return GestureDetector(
      onTap: () => setState(() {
        cur = i;
        err = null;
      }),
      child: SizedBox(
        width: 72,
        child: Column(children: [
          Stack(clipBehavior: Clip.none, children: [
            Container(
              width: 56, height: 62, margin: const EdgeInsets.all(4),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(7), border: Border.all(color: const Color(0xFFCFD6CA))),
              foregroundDecoration: BoxDecoration(borderRadius: BorderRadius.circular(8), border: Border.all(color: contour, width: f.etat == 'ok' || f.etat == 'cur' ? 2.5 : 2, strokeAlign: BorderSide.strokeAlignOutside)),
              clipBehavior: Clip.antiAlias,
              alignment: Alignment.center,
              child: f.vign != null ? RawImage(image: f.vign, fit: BoxFit.contain) : Text('…', style: titre(18, c: kG)),
            ),
            if (f.etat == 'ok')
              Positioned(right: 0, top: 0, child: Container(width: 19, height: 19, alignment: Alignment.center, decoration: BoxDecoration(color: f.etat == 'ok' ? kV : _rouge, shape: BoxShape.circle), child: Text(f.etat == 'ok' ? '✓' : '!', style: titre(10.5, c: f.etat == 'ok' ? kN : Colors.white)))),
          ]),
          const SizedBox(height: 3),
          Text(f.nom, maxLines: 1, overflow: TextOverflow.ellipsis, style: texte(11, w: FontWeight.w700)),
          Text(lab, maxLines: 1, style: texte(10.5, c: coul, w: f.etat == 'att' ? FontWeight.w500 : FontWeight.w700)),
        ]),
      ),
    );
  }

  Widget _bande() {
    final f = cur >= 0 && cur < F.length ? F[cur] : null;
    final lien = F.length > 1 && f != null && f.etat != 'ok' && f.pret && f.erreur == null;
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 10, 8, 8),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: _bord, width: 1.5)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Wrap(runSpacing: 6, children: [
          for (var i = 0; i < F.length; i++) _mini(F[i], i),
          GestureDetector(
            onTap: envoi ? null : _choisir,
            child: SizedBox(
              width: 72,
              child: Column(children: [
                Container(width: 56, height: 62, margin: const EdgeInsets.all(4), alignment: Alignment.center, decoration: BoxDecoration(borderRadius: BorderRadius.circular(7), border: Border.all(color: const Color(0xFFB9C2B3), width: 2)), child: Text('+', style: titre(22, c: kG))),
                const SizedBox(height: 3),
                Text('Ajouter', style: texte(11, w: FontWeight.w700)),
                Text('des photos', style: texte(10.5, c: kG)),
              ]),
            ),
          ),
        ]),
        if (lien)
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 6, 4, 2),
            child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
              Text('Touchez une photo pour la régler · ', style: texte(12, c: kG)),
              GestureDetector(
                onTap: () => setState(() {
                  for (final x in F) {
                    if (x != f && x.etat != 'ok' && x.pret && x.erreur == null) _copier(f, x);
                  }
                }),
                child: Text('Mêmes réglages pour toutes', style: texte(12.5, w: FontWeight.w700).copyWith(decoration: TextDecoration.underline, decorationColor: kV, decorationThickness: 3)),
              ),
            ]),
          ),
      ]),
    );
  }

  Widget _puces(_Ph f) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(children: [
          for (var i = 1; i <= _ap; i++)
            GestureDetector(
              onTap: i <= f.max ? () => setState(() => f.etape = i) : null,
              child: Container(
                margin: const EdgeInsets.only(right: 6),
                padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                decoration: BoxDecoration(color: i == f.etape ? kN : i < f.max || (i <= f.max && i != f.etape) ? kD : const Color(0xFFE6EAE1), borderRadius: BorderRadius.circular(99)),
                child: Text(i < f.etape - 1 && f.etape >= 3 ? '$i ✓' : '$i · ${_etapes[i - 1]}${i != f.etape && i <= f.max ? ' ✓' : ''}', style: texte(12, c: i == f.etape ? kV : i <= f.max ? const Color(0xFF2F7A0C) : kG, w: FontWeight.w700)),
              ),
            ),
        ]),
      );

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

  Widget _s(String t) => Text(t, style: texte(13.5, c: kG));

  /// Le tirage dessiné : photo entière (bandes blanches) ou tirage rempli (photo coupée au centre)
  Widget _tirage(_Ph f, double largeur, {String? cadrage}) {
    final mm = _mm(f), remplir = (cadrage ?? f.c['cadrage']) == 'remplir';
    return Container(
      width: largeur,
      height: largeur * mm.$2 / mm.$1,
      decoration: const BoxDecoration(color: Colors.white, boxShadow: [BoxShadow(color: Color(0x33000000), blurRadius: 14, offset: Offset(0, 5))]),
      clipBehavior: Clip.hardEdge,
      child: f.image == null ? null : RawImage(image: f.image, fit: remplir ? BoxFit.cover : BoxFit.contain),
    );
  }

  // ---------------------------------------------------------------- questions
  (String, String?, List<Widget>) _question(_Ph f) {
    final c = f.c;
    if (!f.pret) return ('Lecture de votre photo…', null, [const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator(color: kN)))]);
    if (f.erreur != null) return ('Cette photo ne peut pas être lue', null, [Text(f.erreur!, style: texte(14, c: const Color(0xFFB3261E), w: FontWeight.w700))]);
    switch (f.etape) {
      case 1:
        return ('Quel format de tirage ?', 'Tirage sur papier photo brillant.', [
          for (final x in _dispo) _opt(c['format'] == x.$1, x.$2, x.$3, _eur(T![x.$1]!), () => setState(() {
                c['format'] = x.$1;
                if (f.recadree) {
                  f.chemin = f.orig;
                  f.recadree = false;
                  _analyser(f);
                }
              })),
        ]);
      case 2:
        Widget carte(String k, String t, String s) => Expanded(
              child: GestureDetector(
                onTap: () => setState(() {
                  c['cadrage'] = k;
                  if (k == 'entiere' && f.recadree) {
                    f.chemin = f.orig;
                    f.recadree = false;
                    _analyser(f);
                  }
                }),
                child: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: c['cadrage'] == k ? kN : _bord, width: c['cadrage'] == k ? 2 : 1.5), boxShadow: c['cadrage'] == k ? const [BoxShadow(color: kV, spreadRadius: 3)] : null),
                  child: Column(children: [
                    SizedBox(height: 84, child: Center(child: LayoutBuilder(builder: (_, bc) => _tirage(f, math.min(bc.maxWidth * 0.8, 76 * _mm(f).$1 / _mm(f).$2), cadrage: k)))),
                    const SizedBox(height: 8),
                    Text(t, textAlign: TextAlign.center, style: texte(13, w: FontWeight.w800)),
                    Text(s, textAlign: TextAlign.center, style: texte(11.5, c: kG)),
                  ]),
                ),
              ),
            );
        return ('Comment la placer ?', _ratioOk(f) ? 'Votre photo a déjà les proportions d’un ${_fmt(c['format']).$2} : vous pouvez passer.' : 'Votre photo n’a pas tout à fait les proportions d’un ${_fmt(c['format']).$2}.', [
          const SizedBox(height: 4),
          Row(children: [carte('entiere', 'Photo entière', 'fines bandes blanches'), const SizedBox(width: 10), carte('remplir', 'Remplir le tirage', 'je choisis ce qui est coupé')]),
          const SizedBox(height: 10),
          GestureDetector(
            onTap: () => _recadrer(f),
            child: Container(height: 46, alignment: Alignment.center, decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: _bord, width: 1.5)), child: Row(mainAxisSize: MainAxisSize.min, children: [const Icon(Icons.crop, size: 18), const SizedBox(width: 6), Text(f.recadree ? 'Recadrée ✓ · modifier' : 'Recadrer avec le doigt', style: titre(14))])),
          ),
        ]);
      case 3:
        Widget b(String t, int d) => GestureDetector(
              onTap: () => setState(() => c['qte'] = ((c['qte'] as int) + d).clamp(1, 500)),
              child: Container(width: 44, height: 44, alignment: Alignment.center, decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFCFD6CA), width: 1.5)), child: Text(t, style: titre(18))),
            );
        return ('Combien de tirages de cette photo ?', null, [
          Row(children: [
            b('−', -1),
            const SizedBox(width: 8),
            Container(width: 86, height: 44, alignment: Alignment.center, decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: kN, width: 2), boxShadow: const [BoxShadow(color: kV, spreadRadius: 3)]), child: Text('${c['qte']}', style: texte(16, w: FontWeight.w700))),
            const SizedBox(width: 8),
            b('+', 1),
            const Spacer(),
            Text(_eur(_prix(f)), style: titre(16)),
          ]),
          const SizedBox(height: 12),
          _s('${_eur(T![c['format']]!)} le tirage ${_fmt(c['format']).$2}.'),
        ]);
      default:
        final d = _fmt(c['format']);
        return ('Voici ce qui sera imprimé', null, [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: const Color(0xFFE6EAE1), borderRadius: BorderRadius.circular(14)),
            child: Center(child: LayoutBuilder(builder: (_, bc) => _tirage(f, math.min(bc.maxWidth * 0.62, 170 * _mm(f).$1 / _mm(f).$2)))),
          ),
          const SizedBox(height: 10),
          Row(children: [
            Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4), decoration: BoxDecoration(color: const Color(0xFFFFF2D6), borderRadius: BorderRadius.circular(99)), child: Text('Tirage ${d.$2} · brillant', style: texte(12, c: const Color(0xFF8A5A00), w: FontWeight.w800))),
            const Spacer(),
            Text('${pl(c['qte'] as int, 'tirage')} · ${_eur(_prix(f))}', style: texte(13, w: FontWeight.w700)),
          ]),
          const SizedBox(height: 8),
          _s(c['cadrage'] == 'remplir' ? 'Votre photo remplit tout le tirage : ce qui dépasse est coupé.' : _ratioOk(f) ? 'Votre photo remplit tout le tirage.' : 'Votre photo est imprimée entière : les bandes blanches viennent de ses proportions.'),
          const SizedBox(height: 16),
          Text('Vérification de la photo', style: titre(16)),
          ..._verifs(f),
        ]);
    }
  }

  List<Widget> _verifs(_Ph f) {
    final d = _fmt(f.c['format']), ppp = _ppp(f);
    final L = <(String, String)>[
      ('v', 'Photo lisible, ${f.pxW} × ${f.pxH} pixels'),
      ppp < 150 ? ('o', 'Qualité faible pour un ${d.$2} ($ppp ppp) : le tirage peut être flou. Choisissez un format plus petit.') : ('v', 'Qualité suffisante pour un ${d.$2} ($ppp ppp)'),
      if (!_ratioOk(f) && f.c['cadrage'] != 'remplir') ('o', 'Proportions différentes du tirage : fines bandes blanches. Choisissez « Remplir le tirage » à la question 2 pour les éviter.'),
    ];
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

  // ---------------------------------------------------------------- écran
  @override
  Widget build(BuildContext context) {
    if (T == null) return Scaffold(backgroundColor: const Color(0xFFF4F6F2), body: Column(children: const [EnteteM('Imprimer', 'Mes photos'), Expanded(child: Center(child: CircularProgressIndicator(color: kN)))]));
    _etats();
    final f = cur >= 0 && cur < F.length ? F[cur] : null;
    final nOk = F.where((x) => x.etat == 'ok').length, tous = F.isNotEmpty && nOk == F.length;
    final totalOk = _groupes().fold<int>(0, (a, g) => a + g.$3);
    final enCours = f != null && f.etat != 'ok' && f.pret && f.erreur == null ? (_prix(f) * 100).round() : 0;
    final reste = F.where((x) => x.etat != 'ok' && x != f).length;
    final corps = <Widget>[];
    if (_modif != null) corps.add(const BandeauModif());
    if (F.isEmpty) {
      corps.addAll([
        Row(children: [
          Transform(transform: Matrix4.skewX(-0.3), child: Container(width: 6, height: 24, color: kV)),
          const SizedBox(width: 10),
          Flexible(child: Text('Imprimer mes photos', style: titre(22))),
        ]),
        const SizedBox(height: 6),
        _s('Choisissez une ou plusieurs photos. Chaque photo a ses propres réglages, ou les mêmes pour toutes.'),
        const SizedBox(height: 14),
        GestureDetector(
          onTap: _choisir,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 16),
            decoration: BoxDecoration(color: const Color(0xFFFAFDF7), borderRadius: BorderRadius.circular(18), border: Border.all(color: const Color(0xFFB9C4B4), width: 2.5)),
            child: Column(children: [
              const Icon(Icons.add_photo_alternate_outlined, size: 34),
              const SizedBox(height: 8),
              Text('Choisir mes photos', style: titre(19)),
              const SizedBox(height: 4),
              Text('JPEG ou PNG · plusieurs photos possibles · ${_dispo.map((x) => x.$2).join(', ')}', textAlign: TextAlign.center, style: texte(13, c: kG)),
            ]),
          ),
        ),
      ]);
    } else {
      corps.add(_bande());
      corps.add(const SizedBox(height: 12));
      if (tous) {
        corps.add(Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
          decoration: BoxDecoration(color: kD, borderRadius: BorderRadius.circular(14)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('✓ ${F.length > 1 ? 'Toutes les photos sont validées.' : 'Votre photo est validée.'}', style: texte(14, c: _vertF, w: FontWeight.w700)),
            const SizedBox(height: 6),
            for (final g in _groupes())
              Container(
                padding: const EdgeInsets.symmetric(vertical: 8),
                decoration: const BoxDecoration(border: Border(top: BorderSide(color: Color(0xFFD6EDC4)))),
                child: Row(children: [Expanded(child: Text(g.$2, style: texte(13))), const SizedBox(width: 8), Text(euros(g.$3), style: texte(13.5, w: FontWeight.w800))]),
              ),
          ]),
        ));
      } else if (nOk > 0 && f != null && f.etat != 'ok') {
        // 23/12 : plus d'erreur rouge après une photo validée ; on indique la photo à régler maintenant
        final reste = F.where((x) => x.etat != 'ok' && !identical(x, f)).length;
        corps.add(Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: kV, width: 2)),
          child: Row(children: [
            Container(width: 28, height: 28, alignment: Alignment.center, decoration: const BoxDecoration(shape: BoxShape.circle, color: kN), child: const Icon(Icons.arrow_forward_rounded, size: 16, color: kV)),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${pl(nOk, 'photo validée')} ✓', style: texte(12, c: kG, w: FontWeight.w600)),
                Text('Photo ${F.indexOf(f) + 1} sur ${F.length} : ${f.nom}', style: titre(14.5), maxLines: 2, overflow: TextOverflow.ellipsis),
                Text(reste == 0 ? 'C’est la dernière, ensuite le panier.' : 'Encore ${pl(reste, 'photo')} ensuite.', style: texte(12, c: kG)),
              ]),
            ),
          ]),
        ));
      }
      if (f != null && f.etat == 'ok' && !tous) {
        corps.addAll([
          Text(f.nom, style: texte(12.5, c: kG, w: FontWeight.w700)),
          const SizedBox(height: 4),
          Text('Photo validée ✓', style: titre(19)),
          const SizedBox(height: 6),
          _s(f.srv!['detail'] as String),
          const SizedBox(height: 14),
          GestureDetector(onTap: _retirer, child: Container(height: 46, alignment: Alignment.center, decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: kN, width: 1.5)), child: Text('Retirer cette photo', style: titre(14.5)))),
        ]);
      } else if (f != null && f.etat != 'ok') {
        final q = _question(f);
        corps.addAll([
          if (f.pret && f.erreur == null) ...[_puces(f), const SizedBox(height: 12)],
          if (f.pret && f.erreur == null) Text('Question ${f.etape} sur $_ap · ${f.nom}${f.etape == 2 ? ' · facultatif' : ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: texte(12.5, c: kG, w: FontWeight.w700)),
          const SizedBox(height: 4),
          Text(q.$1, style: titre(19)),
          if (q.$2 != null) ...[const SizedBox(height: 4), _s(q.$2!)],
          const SizedBox(height: 6),
          ...q.$3,
        ]);
      }
      if (err != null) corps.add(Padding(padding: const EdgeInsets.only(top: 10), child: Text(err!, style: texte(13.5, c: const Color(0xFFB3261E), w: FontWeight.w700))));
    }

    Widget? bas;
    if (F.isEmpty) {
      bas = null;
    } else if (tous) {
      bas = _bas(null, '${_modif != null ? 'Enregistrer dans le panier' : (_modif != null ? 'Enregistrer dans le panier' : 'Ajouter au panier')} · ${euros(totalOk)}', _auPanier, null, info: 'Total ${euros(totalOk)} TTC');
    } else if (f != null && f.etat == 'ok') {
      final j = F.indexWhere((x) => x.etat != 'ok');
      bas = _bas(null, 'Régler ${F[j].nom}', () => setState(() => cur = j), null);
    } else if (f != null) {
      final ok = f.pret && f.erreur == null;
      final n = ok && f.etape == _ap ? _pareilles(f).length : 1;
      final lab = envoi ? 'Envoi…' : f.etape == _ap ? (n > 1 ? 'Valider les $n photos' : 'Valider cette photo') : 'Question suivante : ${_etapes[f.etape].toLowerCase()}';
      bas = _bas(
        !ok || f.etape <= 1 ? Icons.delete_outline : Icons.arrow_back,
        lab,
        ok && !envoi ? () => _suivant(f) : null,
        envoi ? null : (!ok || f.etape <= 1 ? _retirer : () => setState(() {
              f.etape--;
              err = null;
            })),
        info: 'Total ${euros(totalOk + enCours * (f.etape == _ap ? n : 1))} TTC${reste > 0 ? ' · $reste autre${reste > 1 ? 's' : ''} photo${reste > 1 ? 's' : ''} à régler' : ''}',
      );
    }
    return PopScope(
      canPop: f == null || f.etat == 'ok' || f.etape <= 1 || !f.pret || f.erreur != null,
      onPopInvokedWithResult: (pop, _) {
        if (!pop && f != null && f.etape > 1) setState(() => f.etape--);
      },
      child: Scaffold(
        backgroundColor: const Color(0xFFF4F6F2),
        body: Column(children: [
          const EnteteM('Imprimer', 'Mes photos'),
          Expanded(child: ListView(controller: _defil, padding: const EdgeInsets.fromLTRB(16, 12, 16, 20), children: corps)),
        ]),
        bottomNavigationBar: bas,
      ),
    );
  }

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
