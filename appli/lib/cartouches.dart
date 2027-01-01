import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'shell.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:url_launcher/url_launcher.dart';
import 'api.dart';
import 'commun.dart';
import 'theme.dart';
import 'etat.dart';
import 'documents.dart' show eurosDe;

/// Famille « Cartouches et toners » (maquette O validée le 15/12/2026, écrans 4 et 5).
/// Tout vient du serveur (tarif importé dans la Gestion) : /api/cartouches/v2/liste et /api/cartouches/v2/fiche/<id>.
/// Le prix est relu par le serveur à l'ajout au panier (remise pro comprise) ; le panier est le même que pour les impressions.

const _tri = SweepGradient(colors: [Color(0xFF00A6E0), Color(0xFF00A6E0), Color(0xFFE0007A), Color(0xFFE0007A), Color(0xFFFFD400), Color(0xFFFFD400)], stops: [0, .33, .33, .66, .66, 1]);
const _coul = <String, Color>{
  'n': kN, 'p': Color(0xFF3A3F3A), 'a': Color(0xFF2B2B2B), 'c': Color(0xFF00A6E0), 'm': Color(0xFFE0007A), 'j': Color(0xFFFFD400), 'q': Color(0xFF7FD3F2), 's': Color(0xFFF08CC4),
  'g': Color(0xFF8A8F8A), 'l': Color(0xFFC4C8C4), 'd': Color(0xFF5A5E5A), 'r': Color(0xFFD62020), 'v': Color(0xFF1E9E3A), 'b': Color(0xFF2A55C9),
};
// ---- maquette U (16/12/2026) : fenêtre « i », pastilles Vendée et garantie ----
Widget _rond(String t, {Color f = kN, Color c = Colors.white, double d = 16}) => Container(width: d, height: d, alignment: Alignment.center, decoration: BoxDecoration(color: f, shape: BoxShape.circle), child: Text(t, style: titre(d * .66).copyWith(color: c, height: 1)));
Widget _pastV(String t, {VoidCallback? onTap, bool i = false}) => GestureDetector(
      onTap: onTap,
      child: Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4), decoration: BoxDecoration(color: kV, borderRadius: BorderRadius.circular(99)), child: Row(mainAxisSize: MainAxisSize.min, children: [Flexible(child: Text(t, style: texte(12, w: FontWeight.w700))), if (i) ...[const SizedBox(width: 5), _rond('i')]])),
    );
Widget pastillesCartouches(BuildContext context) => Wrap(spacing: 6, runSpacing: 6, children: [_pastV('Venues de Vendée'), _pastV('Garantie jusqu’à 3 ans · à vie en toner'), _pastV('Compatible, remanufacturée ou d’origine', i: true, onTap: () => infoCartouches(context))]);
const _typesInfo = [
  ('v', 'Compatible neuve', 'Une cartouche neuve, fabriquée par un autre fabricant que la marque de l’imprimante, pour fonctionner exactement comme l’originale.', 'Le meilleur prix', '1 an (Petit prix)\n3 ans (Switch)\nÀ vie en toner Switch'),
  ('o', 'Remanufacturée', 'Une cartouche d’origine vide, collectée, nettoyée, contrôlée puis remplie à nouveau dans l’usine française de ProLaser.', 'Le choix écologique : la cartouche est réutilisée au lieu d’être jetée', '3 ans en jet d’encre\nÀ vie en toner'),
  ('k', 'D’origine', 'Fabriquée par la marque de l’imprimante (HP, Canon, Brother, Epson…).', 'La cartouche du fabricant', 'Garantie du fabricant'),
];
const _stBadge = {'v': (Color(0xFFE4F7D0), Color(0xFF2E6B00)), 'o': (Color(0xFFE3F1FF), Color(0xFF155A96)), 'r': (Color(0xFFFFE3E0), Color(0xFFA01010)), 'g': (Color(0xFFF1F3EF), Color(0xFF3A3F3A)), 'k': (Color(0xFFEEF1EA), kN)};
void ouvrirDoc(String url) => launchUrl(Uri.parse(url.startsWith('http') ? url : '${Api.base}$url'), mode: LaunchMode.externalApplication);
void infoCartouches(BuildContext context) {
  Navigator.of(context).push(MaterialPageRoute(fullscreenDialog: true, builder: (ctx) {
    Widget lig(String l, String v) => Padding(padding: const EdgeInsets.only(top: 6), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(l.toUpperCase(), style: texte(11, c: kG, w: FontWeight.w700).copyWith(letterSpacing: .5)), Text(v, style: texte(14))]));
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 24), children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: Text('Compatible, remanufacturée ou d’origine ?', style: titre(24))),
            const SizedBox(width: 10),
            GestureDetector(onTap: () => Navigator.of(ctx).pop(), child: Container(width: 40, height: 40, alignment: Alignment.center, decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: kN, width: 1.5)), child: const Icon(Icons.close, size: 20, color: kN))),
          ]),
          const SizedBox(height: 6),
          Text('Les trois impriment pareil dans ton imprimante. Ce qui change : d’où vient la cartouche, son prix et sa garantie.', style: texte(14, c: kG)),
          const SizedBox(height: 14),
          Container(
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xFFDFE4DB), width: 1.5)),
            child: Column(children: [
              for (var n = 0; n < _typesInfo.length; n++)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                  decoration: BoxDecoration(border: n == 0 ? null : const Border(top: BorderSide(color: Color(0xFFEEF1EA)))),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Container(padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2), decoration: BoxDecoration(color: _stBadge[_typesInfo[n].$1]!.$1, borderRadius: BorderRadius.circular(99)), child: Text(_typesInfo[n].$2, style: texte(12, c: _stBadge[_typesInfo[n].$1]!.$2, w: FontWeight.w800))),
                    lig('C’est quoi ?', _typesInfo[n].$3), lig('Pourquoi la choisir', _typesInfo[n].$4), lig('Garantie', _typesInfo[n].$5),
                  ]),
                ),
            ]),
          ),
          const SizedBox(height: 12),
          Text.rich(TextSpan(style: texte(13, c: kG), children: [
            const TextSpan(text: 'Nos cartouches compatibles et remanufacturées viennent de ProLaser, en Vendée. Conseils d’installation : '),
            WidgetSpan(child: GestureDetector(onTap: () => ouvrirDoc('/documents/prolaser-bien-installer.pdf'), child: Text('Bien installer sa cartouche (PDF)', style: texte(13, w: FontWeight.w700).copyWith(decoration: TextDecoration.underline)))),
          ])),
        ]),
      ),
    );
  }));
}

/// Icône propre à chaque produit (maquette P, mêmes dessins que le site : cartouches-icones.js) :
/// cartouche jet d'encre, flacon, toner (cartouche laser allongée), tambour, bac de récupération
const _hex = {'n': '#0d0f0d', 'p': '#3a3f3a', 'a': '#2b2b2b', 'c': '#00a6e0', 'm': '#e0007a', 'j': '#ffd400', 't': 'url(#mkTri)', 'q': '#7fd3f2', 's': '#f08cc4', 'g': '#8a8f8a', 'l': '#c4c8c4', 'd': '#5a5e5a', 'r': '#d62020', 'v': '#1e9e3a', 'b': '#2a55c9'};
const _triSvg = '<linearGradient id="mkTri" x1="0" y1="0" x2="1" y2="0"><stop offset="0" stop-color="#00a6e0"/><stop offset=".33" stop-color="#00a6e0"/><stop offset=".33" stop-color="#e0007a"/><stop offset=".66" stop-color="#e0007a"/><stop offset=".66" stop-color="#ffd400"/><stop offset="1" stop-color="#ffd400"/></linearGradient>';
const _s = 'stroke="#0d0f0d" stroke-width="3" stroke-linejoin="round"';
String _c(String k) => _hex[k] ?? '#0d0f0d';
final _pieces = <String, (double, double, String Function(String))>{
  'encre': (40, 62, (c) => '<rect x="11" y="1.5" width="18" height="7" rx="2" fill="#0d0f0d"/><rect x="2.5" y="7.5" width="35" height="47" rx="6" fill="#fff" $_s/><rect x="8" y="14" width="24" height="5" rx="2" fill="#dfe4db"/><rect x="8" y="25" width="24" height="24" rx="3.5" fill="${_c(c)}"/><rect x="14" y="54" width="12" height="6" rx="1.5" fill="#0d0f0d"/>'),
  'flacon': (38, 66, (c) => '<rect x="12" y="1.5" width="14" height="11" rx="2.5" fill="#0d0f0d"/><rect x="14.5" y="12" width="9" height="6" fill="#fff" $_s/><path d="M8 18h22a6 6 0 0 1 6 6v34a6 6 0 0 1-6 6H8a6 6 0 0 1-6-6V24a6 6 0 0 1 6-6z" fill="#fff" $_s/><rect x="7" y="34" width="24" height="25" rx="4" fill="${_c(c)}"/><rect x="7" y="24" width="24" height="5" rx="2" fill="#dfe4db"/>'),
  'toner': (100, 42, (c) => '<path d="M14 9V5a3 3 0 0 1 3-3h20a3 3 0 0 1 3 3v4" fill="none" $_s/><rect x="2.5" y="9" width="86" height="28" rx="6" fill="#fff" $_s/><rect x="8" y="27" width="75" height="6" rx="3" fill="${_c(c)}"/><rect x="8" y="15" width="40" height="5" rx="2" fill="#dfe4db"/><rect x="88" y="13" width="9" height="20" rx="2.5" fill="#0d0f0d"/>'),
  'tambour': (100, 42, (c) => '<rect x="2.5" y="5" width="95" height="32" rx="7" fill="#fff" $_s/><rect x="10" y="13" width="80" height="16" rx="8" fill="#2f7a0c" stroke="#0d0f0d" stroke-width="2.5"/><rect x="14" y="17" width="72" height="3" rx="1.5" fill="#79ff22" opacity=".7"/>'),
  'bac': (80, 46, (c) => '<path d="M4 10h72l-6 32H10z" fill="#fff" $_s/><rect x="14" y="26" width="52" height="10" rx="3" fill="#3a3f3a"/><rect x="2.5" y="4" width="75" height="8" rx="3" fill="#0d0f0d"/>'),
};

/// Icône d'un produit : plusieurs couleurs côte à côte (cartouches, flacons) ou en grille 2 × 2 (toners)
Widget iconeCartouche(String sorte, List codes, {double h = 90}) {
  final f = sorte == 'tete' ? 'encre' : sorte == 'bacLaser' ? 'bac' : _pieces.containsKey(sorte) ? sorte : 'encre';
  final p = _pieces[f]!;
  var L = [for (final x in codes) '$x'].where((x) => x.isNotEmpty).take(4).toList();
  if (L.isEmpty || f == 'tambour' || f == 'bac') L = [f == 'tambour' || f == 'bac' ? '' : 'n'];
  final grille = f == 'toner' && L.length > 1, n = L.length, col = grille ? 2 : n, lig = (n / col).ceil();
  const g = 10.0;
  final w = col * p.$1 + (col - 1) * g, hh = lig * p.$2 + (lig - 1) * g;
  final corps = StringBuffer();
  for (var i = 0; i < n; i++) {
    corps.write('<g transform="translate(${(i % col) * (p.$1 + g)} ${(i ~/ col) * (p.$2 + g)})">${p.$3(L[i])}</g>');
  }
  final haut = f == 'encre' || f == 'flacon' ? h : h * (grille ? .95 : .5);
  return SvgPicture.string('<svg xmlns="http://www.w3.org/2000/svg" viewBox="-2 -2 ${w + 4} ${hh + 4}"><defs>$_triSvg</defs>$corps</svg>', height: haut);
}

Widget dessinCartouches(List pastilles, String sorte, {double l = 30, double h = 62}) => iconeCartouche(sorte, pastilles, h: h);

/// Photo ProLaser du produit (maquette 2.2-R, 25/12/2026) ; le dessin reste si la photo n'existe pas ou n'arrive pas
Widget photoOuDessin(dynamic photo, Widget dessin, {double h = 90}) {
  final p = '${photo ?? ''}';
  if (p.isEmpty) return dessin;
  return Image.network(p.startsWith('http') ? p : '${Api.base}$p', height: h, fit: BoxFit.contain, errorBuilder: (_, __, ___) => dessin);
}

/// Pastille de gamme sur la photo (maquette 2.2-R)
Widget? pastilleGamme(dynamic gamme) {
  final g = {'premium': ('Petit prix', kV, kN), 'switch': ('Switch', kV, kN), 'switchre': ('Switch RE', const Color(0xFFD9F3EC), const Color(0xFF0F5C4A)), 'oem': ('Origine', const Color(0xFFECEEE9), const Color(0xFF3C423A))}['$gamme'];
  if (g == null) return null;
  return Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5), decoration: BoxDecoration(color: g.$2, borderRadius: BorderRadius.circular(99)), child: Text(g.$1, style: texte(11.5, c: g.$3, w: FontWeight.w700)));
}

/// Les 4 types de produits (maquette P) : [clé, libellé, icône]
const typesCartouches = [('encre', 'Cartouches jet d’encre'), ('flacon', 'Flacons d’encre'), ('toner', 'Toners laser'), ('tambour', 'Tambours et bacs')];

Widget _pastilleCoul(String code, {double t = 14, Color bord = kN}) => Container(width: t, height: t, decoration: (code == 't' ? const BoxDecoration(gradient: _tri, shape: BoxShape.circle) : BoxDecoration(color: _coul[code] ?? const Color(0xFFCCCCCC), shape: BoxShape.circle)).copyWith(border: Border.all(color: bord, width: 1.5)));

// ---------------------------------------------------------------- page famille (écran 4)

class PageCartouches extends StatefulWidget {
  const PageCartouches({super.key});
  @override
  State<PageCartouches> createState() => _PageCartouchesState();
}

class _PageCartouchesState extends State<PageCartouches> {
  final q = TextEditingController();
  Timer? _frappe;
  String marque = '', imprimante = '', type = '';
  bool charge = false;
  String? erreur;
  Map? res;
  static const marques = ['HP', 'Canon', 'Epson', 'Brother', 'Samsung', 'Lexmark', 'Kyocera', 'Xerox'];

  @override
  void dispose() {
    _frappe?.cancel();
    q.dispose();
    super.dispose();
  }

  Future<void> _chercher() async {
    final t = q.text.trim();
    if (t.length < 2 && marque.isEmpty && imprimante.isEmpty && type.isEmpty) {
      setState(() => res = null);
      return;
    }
    setState(() { charge = true; erreur = null; });
    final p = {if (imprimante.isNotEmpty) 'imprimante': imprimante else if (t.length >= 2) 'q': t, if (marque.isNotEmpty) 'marque': marque, if (type.isNotEmpty) 'type': type};
    final r = await Api.get('/api/cartouches/v2/liste?${Uri(queryParameters: p).query}', silencieux: true);
    if (!mounted) return;
    setState(() {
      charge = false;
      if (r.ok) { res = r.m; } else { res = null; erreur = r.erreur; }
    });
  }

  String get _titre {
    final m = res;
    if (m == null) return '';
    if (imprimante.isNotEmpty) return 'Pour la $imprimante';
    final imps = m['imprimantes'] is List ? m['imprimantes'] as List : const [];
    if (m['parImprimante'] == true && imps.length == 1) return 'Pour la ${(imps.first as Map)['aff']}';
    if (q.text.trim().length >= 2) return 'Cartouches';
    final ty = _typesCourts.where((x) => x.$1 == type).firstOrNull?.$2.toLowerCase();
    return [if (marque.isNotEmpty) marque, if (ty != null) ty].join(' · ').ifEmpty('Cartouches et toners');
  }

  // ---- maquette X (16/12/2026) : fond blanc, plus de pastilles vertes, recherche en direct ----
  static const _typesCourts = [('encre', 'Jet d’encre'), ('flacon', 'Flacons'), ('toner', 'Toners'), ('tambour', 'Tambours')];
  static const _exemples = ['Envy 6020', 'DCP-L3550', 'TN-243', '305 XL'];

  void _tape(String _) {
    imprimante = '';
    setState(() {});
    _frappe?.cancel();
    _frappe = Timer(const Duration(milliseconds: 350), _chercher);
  }

  void _exemple(String e) {
    q.text = e;
    q.selection = TextSelection.collapsed(offset: e.length);
    imprimante = '';
    _chercher();
  }

  Widget _barre() {
    final plein = q.text.isNotEmpty;
    return Container(
      height: 54,
      padding: const EdgeInsets.only(left: 14, right: 6),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: kN, width: 2.5), boxShadow: const [BoxShadow(color: kV, offset: Offset(4, 4))]),
      child: Row(children: [
        const Icon(Icons.search, size: 22, color: kN),
        const SizedBox(width: 10),
        Expanded(
          child: TextField(
            controller: q,
            textInputAction: TextInputAction.search,
            onChanged: _tape,
            onSubmitted: (_) { _frappe?.cancel(); imprimante = ''; _chercher(); },
            style: texte(16, w: FontWeight.w600),
            decoration: InputDecoration(border: InputBorder.none, isDense: true, contentPadding: const EdgeInsets.symmetric(vertical: 14), hintText: 'Imprimante ou référence${marque.isNotEmpty ? ' $marque' : ''}', hintStyle: texte(15, c: const Color(0xFF8A9186), w: FontWeight.w500)),
          ),
        ),
        if (plein)
          GestureDetector(
            onTap: () { q.clear(); _frappe?.cancel(); imprimante = ''; _chercher(); },
            child: Container(width: 28, height: 28, margin: const EdgeInsets.only(right: 8), alignment: Alignment.center, decoration: const BoxDecoration(color: Color(0xFFEEF0EC), shape: BoxShape.circle), child: const Icon(Icons.close, size: 16, color: kG)),
          )
        else
          GestureDetector(
            onTap: () { imprimante = ''; _chercher(); },
            child: Container(width: 42, height: 42, alignment: Alignment.center, decoration: BoxDecoration(color: kV, borderRadius: BorderRadius.circular(12)), child: const Icon(Icons.arrow_forward, size: 20, color: kN)),
          ),
      ]),
    );
  }

  // 2.2-U4 : quatre cartes avec une vraie photo (ProLaser), encadré vert clair épais, vert vif quand la carte est choisie
  static const _typesSous = {'encre': ('Cartouches', 'jet d’encre'), 'flacon': ('Flacons', 'd’encre'), 'toner': ('Toners', 'laser'), 'tambour': ('Tambours', 'et bacs')};
  Widget _types() => GridView.count(
        crossAxisCount: 2,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 1.05,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        children: [
          for (final ty in _typesCourts)
            GestureDetector(
              onTap: () {
                setState(() => type = type == ty.$1 ? '' : ty.$1);
                _chercher();
              },
              child: Container(
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: type == ty.$1 ? kV : const Color(0xFFCFF5B4), width: 3)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(child: Padding(padding: const EdgeInsets.fromLTRB(8, 8, 8, 0), child: Center(child: Image.asset('assets/cartouches/type-${ty.$1}.jpg', fit: BoxFit.contain)))),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(11, 6, 11, 10),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(_typesSous[ty.$1]!.$1, style: titre(14.5)),
                      Text(_typesSous[ty.$1]!.$2, style: texte(11.5, c: kG)),
                    ]),
                  ),
                ]),
              ),
            ),
        ],
      );

  Widget _marques() => SizedBox(
        height: 36,
        child: ListView(scrollDirection: Axis.horizontal, children: [
          for (final m in marques)
            Padding(
              padding: const EdgeInsets.only(right: 7),
              child: GestureDetector(
                onTap: () { setState(() => marque = marque == m ? '' : m); imprimante = ''; _chercher(); },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: marque == m ? kN : Colors.white, borderRadius: BorderRadius.circular(99), border: Border.all(color: marque == m ? kN : const Color(0xFFE4E7E2), width: 1.5)),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [Text(m, style: titre(14).copyWith(color: marque == m ? kV : kN)), if (marque == m) ...[const SizedBox(width: 4), const Icon(Icons.close, size: 15, color: kV)]]),
                ),
              ),
            ),
        ]),
      );

  Widget _etiquette(String t) => Padding(padding: const EdgeInsets.fromLTRB(2, 16, 2, 8), child: Text(t.toUpperCase(), style: texte(12, c: kG, w: FontWeight.w700).copyWith(letterSpacing: .7)));

  Widget _imprimantes(List imps) => Container(
        margin: const EdgeInsets.only(top: 8, right: 5, bottom: 5),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: kN, width: 2), boxShadow: const [BoxShadow(color: kV, offset: Offset(5, 5))]),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(padding: const EdgeInsets.fromLTRB(14, 12, 14, 4), child: Text('IMPRIMANTES', style: texte(11.5, c: kG, w: FontWeight.w700).copyWith(letterSpacing: .7))),
          for (var n = 0; n < imps.length; n++)
            InkWell(
              onTap: () { FocusScope.of(context).unfocus(); setState(() => imprimante = '${(imps[n] as Map)['nom']}'); _chercher(); },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(border: n == 0 ? null : const Border(top: BorderSide(color: Color(0xFFF0F2EE)))),
                child: Row(children: [
                  Container(width: 34, height: 34, alignment: Alignment.center, decoration: BoxDecoration(borderRadius: BorderRadius.circular(10), border: Border.all(color: const Color(0xFFE4E7E2), width: 1.5)), child: const Icon(Icons.print_outlined, size: 19, color: kN)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text.rich(_surligne('${(imps[n] as Map)['aff'] ?? (imps[n] as Map)['nom']}', q.text.trim()), style: texte(14.5, w: FontWeight.w600)),
                      if ((imps[n] as Map)['n'] is num) Text('${(imps[n] as Map)['n']} cartouche${((imps[n] as Map)['n'] as num) > 1 ? 's' : ''}', style: texte(12, c: kG)),
                    ]),
                  ),
                  const Icon(Icons.chevron_right, size: 22, color: Color(0xFF8A9186)),
                ]),
              ),
            ),
        ]),
      );

  // la partie tapée est surlignée en vert clair (sans tenir compte des majuscules, espaces et tirets)
  TextSpan _surligne(String t, String tape) {
    final norm = tape.toLowerCase().replaceAll(RegExp(r'[\s\-]'), '');
    if (norm.isEmpty) return TextSpan(text: t);
    final carte = <int>[];
    final b = StringBuffer();
    for (var i = 0; i < t.length; i++) {
      final c = t[i].toLowerCase();
      if (RegExp(r'[\s\-]').hasMatch(c)) continue;
      b.write(c);
      carte.add(i);
    }
    final k = b.toString().indexOf(norm);
    if (k < 0) return TextSpan(text: t);
    final d = carte[k], f = carte[k + norm.length - 1] + 1;
    return TextSpan(children: [TextSpan(text: t.substring(0, d)), TextSpan(text: t.substring(d, f), style: const TextStyle(backgroundColor: Color(0xFFE9FFD9), fontWeight: FontWeight.w700)), TextSpan(text: t.substring(f))]);
  }

  @override
  Widget build(BuildContext context) {
    final fiches = res?['fiches'] is List ? res!['fiches'] as List : const [];
    final imps = res?['imprimantes'] is List && imprimante.isEmpty && q.text.trim().length >= 2 ? res!['imprimantes'] as List : const [];
    final total = res?['total'] is num ? (res!['total'] as num).toInt() : fiches.length;
    final tape = q.text.trim().length >= 2;
    return Scaffold(
      backgroundColor: Colors.white,
      bottomNavigationBar: barreOnglets(context, -4),
      body: Column(children: [
        const EnteteM('Cartouches et toners', ''),
        Expanded(
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 18, 16, 30), keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag, children: [
            _barre(),
            if (tape && imps.isNotEmpty) _imprimantes(imps),
            if (!tape) ...[
              if (marque.isEmpty && imprimante.isEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(2, 9, 2, 0),
                  child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, runSpacing: 4, children: [
                    Text('Ex. : ', style: texte(12.5, c: kG)),
                    for (var n = 0; n < _exemples.length; n++) ...[
                      if (n > 0) Text(' · ', style: texte(12.5, c: kG)),
                      GestureDetector(
                        onTap: () => _exemple(_exemples[n]),
                        child: Container(decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Color(0xFFB9BEB5), width: 1))), child: Text(_exemples[n], style: texte(12.5, w: FontWeight.w600))),
                      ),
                    ],
                  ]),
                ),
              const SizedBox(height: 16),
              _types(),
              _etiquette('Marque'),
              _marques(),
            ],
            if (charge) const Padding(padding: EdgeInsets.all(30), child: Center(child: CircularProgressIndicator(color: kN))),
            if (!charge && erreur != null) Padding(padding: const EdgeInsets.only(top: 14), child: Text(erreur!, style: texte(14, c: kG))),
            if (!charge && res == null && erreur == null) ...[_aide(), _info()],
            if (!charge && res != null) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(2, 18, 2, 10),
                child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                  Transform(transform: Matrix4.skewX(-0.25), alignment: Alignment.center, child: Container(width: 5, height: 18, decoration: BoxDecoration(color: kV, borderRadius: BorderRadius.circular(2)))),
                  const SizedBox(width: 10),
                  Expanded(child: Text(_titre, style: titre(18), maxLines: 2, overflow: TextOverflow.ellipsis)),
                  if (fiches.isNotEmpty) Text('$total résultat${total > 1 ? 's' : ''}', style: texte(12.5, c: kG)),
                ]),
              ),
              if (imprimante.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: GestureDetector(
                    onTap: () { setState(() => imprimante = ''); _chercher(); },
                    child: Text('← Revenir aux imprimantes', style: texte(13, w: FontWeight.w600).copyWith(decoration: TextDecoration.underline)),
                  ),
                ),
              if (fiches.isEmpty) Text('Aucune cartouche trouvée. Vérifiez le modèle ou la référence, ou écrivez-nous par le chat : on la trouve avec vous.', style: texte(14, c: kG)),
              for (final f in fiches) CarteCartouche(f as Map),
            ],
          ]),
        ),
      ]),
    );
  }

  Widget _aide() {
    Widget l(String n, String t, String s) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(width: 26, height: 26, alignment: Alignment.center, decoration: BoxDecoration(color: kV, borderRadius: BorderRadius.circular(8)), child: Text(n, style: titre(14))),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(t, style: titre(15.5)), const SizedBox(height: 2), Text(s, style: texte(13, c: kG).copyWith(height: 1.4))])),
        ]);
    return Container(
      margin: const EdgeInsets.only(top: 18),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFE4E7E2), width: 1.5)),
      child: Column(children: [
        l('1', 'Le modèle de l’imprimante', 'Sur le devant ou le dessus : « DCP-L3550 », « Envy 6020 »…'),
        const SizedBox(height: 14),
        l('2', 'Ou la référence de la cartouche', 'Sur la cartouche ou sa boîte : « TN-243 », « 305 », « 603 XL »…'),
      ]),
    );
  }

  Widget _info() => GestureDetector(
        onTap: () => infoCartouches(context),
        child: Padding(
          padding: const EdgeInsets.only(top: 14),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(padding: const EdgeInsets.only(top: 1), child: _rond('i', d: 18)),
            const SizedBox(width: 8),
            Expanded(child: Text('Compatible, remanufacturée ou d’origine · ProLaser, en Vendée · garantie jusqu’à 3 ans, à vie en toner', style: texte(12.5, c: kG))),
          ]),
        ),
      );
}

/// Carte d'une fiche (écran 4) : dessin à gauche, nom, détail, « dès » prix
class CarteCartouche extends StatelessWidget {
  final Map f;
  const CarteCartouche(this.f, {super.key});
  @override
  Widget build(BuildContext context) {
    final pn = f['prixNormal'] is num ? (f['prixNormal'] as num).toDouble() : null;
    final ult = f['ultime'] is num ? (f['ultime'] as num).round() : null;
    final rv = f['rachat'] is Map && (f['rachat'] as Map)['parVide'] is num ? ((f['rachat'] as Map)['parVide'] as num).toDouble() : 0.0;
    return GestureDetector(
      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => FicheCartouche('${f['id']}', '${f['titre']}'))),
      child: Stack(clipBehavior: Clip.none, children: [
      Container(
        // 2.2-W : l'encadré de la carte « Carte Postale » du site (bord noir, ombre verte décalée)
        margin: const EdgeInsets.only(bottom: 14, right: 6),
        padding: const EdgeInsets.all(9),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: kN, width: 2), boxShadow: const [BoxShadow(color: kV, offset: Offset(5, 5))]),
        child: Row(children: [
          SizedBox(width: 72, height: 72, child: FittedBox(fit: BoxFit.scaleDown, child: photoOuDessin(f['photo'], iconeCartouche('${f['sorte']}', f['pastilles'] is List ? f['pastilles'] as List : const [], h: 58), h: 64))),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${f['titre']}', style: titre(15.5)),
              const SizedBox(height: 1),
              Text('${f['sous']}', style: texte(12.5, c: kG), maxLines: 2, overflow: TextOverflow.ellipsis),
              const SizedBox(height: 6),
              Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                Text('dès ', style: texte(11.5, c: kG)),
                if (pn != null) Text('${eurosDe(pn)} ', style: texte(12, c: const Color(0xFF8A9186)).copyWith(decoration: TextDecoration.lineThrough)),
                Text(eurosDe((f['prixMin'] as num).toDouble()), style: titre(19)),
              ]),
            ]),
          ),
          if (ult != null) ...[const SizedBox(width: 8), pastilleUltime(ult)],
          const SizedBox(width: 6),
          Container(width: 30, height: 30, decoration: const BoxDecoration(color: Color(0xFFF1FFE5), shape: BoxShape.circle), child: const Icon(Icons.chevron_right_rounded, size: 20, color: kN)),
        ]),
      ),
      if (rv > 0) Positioned(top: -10, left: 28, child: Macaron(rv, 1, taille: 54)),
      ]),
    );
  }
}

// ---------------------------------------------------------------- fiche (écran 5)

class FicheCartouche extends StatefulWidget {
  final String id, titreTxt;
  const FicheCartouche(this.id, this.titreTxt, {super.key});
  @override
  State<FicheCartouche> createState() => _FicheCartoucheState();
}

class _FicheCartoucheState extends State<FicheCartouche> {
  Map? F;
  String? erreur, couleur;
  Map? offre;
  int qte = 1;
  bool occupe = false, tout = false;

  @override
  void initState() {
    super.initState();
    _lire();
  }

  Future<void> _lire() async {
    final r = await Api.get('/api/cartouches/v2/fiche/${Uri.encodeComponent(widget.id)}', silencieux: true);
    if (!mounted) return;
    setState(() {
      if (!r.ok) { erreur = r.erreur; return; }
      F = r.m;
      final c = F!['couleurs'] is List && (F!['couleurs'] as List).isNotEmpty ? (F!['couleurs'] as List).first as Map : null;
      couleur = c == null ? null : '${c['label']}';
      offre = _offres.firstOrNull;
    });
  }

  List<Map> get _offres => [for (final o in (F?['offres'] is List ? F!['offres'] as List : const [])) if (o is Map && o['couleur'] == couleur) o];

  Future<void> _ajouter() async {
    final o = offre;
    if (o == null) return;
    setState(() { occupe = true; erreur = null; });
    final r = await Api.envoyer('/api/commande-v2/creer', {
      'lignes': jsonEncode([{'nature': 'cartouche', 'id': o['id'], 'qte': qte}]),
      'panierId': await Api.panierId(),
      'canal': 'appli',
      'prixAttenduCentimes': '${((o['prix'] as num).toDouble() * qte * 100).round()}',
    }, null, null);
    if (!mounted) return;
    setState(() => occupe = false);
    if (!r.ok) {
      setState(() => erreur = r.erreur);
      return;
    }
    final l = r.m['lignes'] is List && (r.m['lignes'] as List).isNotEmpty ? (r.m['lignes'] as List).first as Map : const {};
    // maquette R : nom de la fiche, couleur et gamme, référence Atelier Mika, éco-participation
    final eco = l['eco'] is num ? (l['eco'] as num).toDouble() * qte : 0.0;
    final detail = [if ('${l['variante'] ?? ''}'.isNotEmpty) '${l['variante']}', '$qte × ${eurosDe((o['prix'] as num).toDouble())}', if ('${l['ref'] ?? ''}'.isNotEmpty) 'Réf. ${l['ref']}', if (eco > 0) 'dont éco-participation ${eurosDe(eco)}'].join(' · ');
    final rv = o['rachat'] is Map ? o['rachat'] as Map : const {};
    etat.ajouter(Ligne('${F?['titre'] ?? l['nom'] ?? 'Cartouche'}', detail, 'assets/img/documents.jpg', centimes(r.m['total']), id: '${r.m['id']}', qte: qte, rachat: rv['montant'] is num ? (rv['montant'] as num).toDouble() * qte : 0, vides: rv['nb'] is num ? (rv['nb'] as num).toInt() * qte : 0));
    etat.famille = null;
    etat.aller(2);
    Navigator.of(context).popUntil((r) => r.isFirst);
  }

  Widget _badge(Map b) {
    final c = _stBadge['${b['c']}'] ?? _stBadge['g']!;
    final i = b['i'] == 1 || b['i'] == true;
    final w = Container(margin: const EdgeInsets.only(top: 5, right: 5), padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2), decoration: BoxDecoration(color: c.$1, borderRadius: BorderRadius.circular(99)), child: Row(mainAxisSize: MainAxisSize.min, children: [Flexible(child: Text('${b['t']}', style: texte(11, c: c.$2, w: FontWeight.w800))), if (i) ...[const SizedBox(width: 4), _rond('i', d: 15)]]));
    return i ? GestureDetector(onTap: () => infoCartouches(context), child: w) : w;
  }

  Widget _garantie(String t) => Container(margin: const EdgeInsets.only(top: 5, right: 5), padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2), decoration: BoxDecoration(color: kN, borderRadius: BorderRadius.circular(7)), child: Text(t, style: texte(11, c: Colors.white, w: FontWeight.w800)));

  Widget _arg(String t, String s) => Container(width: double.infinity, margin: const EdgeInsets.only(bottom: 8), padding: const EdgeInsets.fromLTRB(13, 10, 13, 10), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xFFDFE4DB), width: 1.5)), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(t, style: titre(14)), Text(s, style: texte(12.5, c: kG))]));

  List<Widget> _arguments(Map f) {
    final L = (f['offres'] as List).cast<Map>();
    if (!L.any((o) => o['gamme'] != 'oem')) return const [];
    final laser = !['encre', 'tete', 'flacon'].contains('${f['sorte']}'), sw = L.any((o) => o['gamme'] == 'switch' || o['gamme'] == 'switchre');
    final g = sw ? (laser ? ('Garantie à vie', 'Toners Switch et Switch RE · 1 an en Petit prix') : ('Garantie 3 ans', 'Gammes Switch et Switch RE en jet d’encre · à vie en toner laser')) : ('Garantie 1 an', 'Gamme Petit prix · The Premium Solution');
    return [const SizedBox(height: 4), _arg(g.$1, g.$2), _arg('Venue de Vendée', 'ProLaser, fabricant vendéen de cartouches depuis 1999'), _arg('Compatibilité garantie', 'Avec les imprimantes listées sur la fiche, garantie par ProLaser')];
  }

  List<Widget> _documents(Map f) {
    final D = f['documents'] is List ? (f['documents'] as List).cast<Map>() : const <Map>[];
    if (D.isEmpty) return const [];
    return [
      _lab('DOCUMENTS UTILES'),
      for (final d in D)
        GestureDetector(
          onTap: () => ouvrirDoc('${d['url']}'),
          child: Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xFFDFE4DB), width: 1.5)),
            child: Row(children: [
              Container(width: 34, height: 42, alignment: Alignment.center, decoration: BoxDecoration(color: kN, borderRadius: BorderRadius.circular(7)), child: Text('PDF', style: titre(10.5).copyWith(color: kV))),
              const SizedBox(width: 10),
              Expanded(child: Text('${d['titre']}', style: titre(14))),
              Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6), decoration: BoxDecoration(borderRadius: BorderRadius.circular(9), border: Border.all(color: kN, width: 1.5)), child: Text('Ouvrir', style: titre(12.5))),
            ]),
          ),
        ),
      for (final d in D.where((d) => '${d['alerte'] ?? ''}'.isNotEmpty))
        Container(padding: const EdgeInsets.all(11), decoration: BoxDecoration(color: const Color(0xFFFFF6E0), borderRadius: BorderRadius.circular(12)), child: Text.rich(TextSpan(style: texte(12.5), children: [TextSpan(text: 'Imprimante ${f['marque']} : ', style: const TextStyle(fontWeight: FontWeight.w800)), TextSpan(text: '${d['alerte']}')]))),
    ];
  }

  Widget _lab(String t) => Padding(padding: const EdgeInsets.fromLTRB(0, 14, 0, 7), child: Text(t, style: texte(11.5, c: kG, w: FontWeight.w800).copyWith(letterSpacing: 1)));

  @override
  Widget build(BuildContext context) {
    final f = F;
    final prix = offre != null ? (offre!['prix'] as num).toDouble() : 0.0;
    return Scaffold(
      backgroundColor: Colors.white,
      bottomNavigationBar: barreOnglets(context, -4),
      body: Column(children: [
        EnteteM(f != null ? '${f['titre']}' : widget.titreTxt, ''),
        Expanded(
          child: f == null
              ? Center(child: erreur != null ? Padding(padding: const EdgeInsets.all(24), child: Text(erreur!, style: texte(14, c: kG))) : const CircularProgressIndicator(color: kN))
              : ListView(padding: const EdgeInsets.fromLTRB(14, 14, 14, 18), children: [
                  Container(
                    height: 170,
                    width: double.infinity,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: kN, width: 2), boxShadow: const [BoxShadow(color: kV, offset: Offset(5, 5))]),
                    child: () {
                      final c = (f['couleurs'] as List).cast<Map>().where((c) => c['label'] == couleur).firstOrNull;
                      final codes = '${c?['codes'] ?? ''}'.split('').where((x) => x.isNotEmpty).toList();
                      final pill = offre?['photo'] != null && '${offre?['photo']}'.isNotEmpty ? pastilleGamme(offre?['gamme']) : null;
                      return Stack(fit: StackFit.expand, children: [
                        Center(child: photoOuDessin(offre?['photo'], iconeCartouche('${f['sorte']}', codes, h: 100), h: 140)),
                        if (pill != null) Positioned(top: 10, left: 10, child: pill),
                        if (offre?['rachat'] is Map && (offre!['rachat'] as Map)['montant'] is num) Positioned(top: 8, right: 8, child: Macaron(((offre!['rachat'] as Map)['montant'] as num).toDouble(), ((offre!['rachat'] as Map)['nb'] as num?)?.toInt() ?? 1, taille: 84)),
                      ]);
                    }(),
                  ),
                  const SizedBox(height: 12),
                  Text('${f['titre']}', style: titre(21)),
                  const SizedBox(height: 6),
                  Wrap(spacing: 8, runSpacing: 6, children: [
                    for (final t in (f['tags'] as List).skip(1).expand((x) => '$x'.split(' · '))) Container(padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 4), decoration: BoxDecoration(color: const Color(0xFFE9ECE6), borderRadius: BorderRadius.circular(99)), child: Text('$t', style: texte(12.5, w: FontWeight.w700))),
                    if ((f['offres'] as List).any((o) => o is Map && o['gamme'] != 'oem')) Container(padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 4), decoration: BoxDecoration(color: kN, borderRadius: BorderRadius.circular(99)), child: Text('Venue de Vendée', style: texte(12.5, c: kV, w: FontWeight.w700))),
                  ]),
                  _lab('COULEUR'),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    for (final c in (f['couleurs'] as List).cast<Map>())
                      GestureDetector(
                        onTap: () => setState(() { final g = offre?['gamme']; couleur = '${c['label']}'; if (!_offres.contains(offre)) offre = _offres.where((o) => o['gamme'] == g).firstOrNull ?? _offres.firstOrNull; }),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
                          decoration: BoxDecoration(color: couleur == c['label'] ? kN : Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: kN, width: 1.5)),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            if ('${c['p']}'.isNotEmpty) ...[_pastilleCoul('${c['p']}', bord: couleur == c['label'] ? Colors.white : kN), const SizedBox(width: 8)],
                            Text('${c['label']}', style: texte(13, c: couleur == c['label'] ? Colors.white : kN, w: FontWeight.w700)),
                          ]),
                        ),
                      ),
                  ]),
                  _lab('GAMME'),
                  for (final o in _offres)
                    GestureDetector(
                      onTap: () => setState(() => offre = o),
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 12, right: 5),
                        padding: const EdgeInsets.all(10.5),
                        decoration: BoxDecoration(color: o == offre ? const Color(0xFFF1FFE5) : Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: kN, width: 2), boxShadow: [BoxShadow(color: o == offre ? kV : const Color(0xFFCFF5B4), offset: const Offset(5, 5))]),
                        child: Row(children: [
                          Container(
                            width: 20, height: 20, padding: const EdgeInsets.all(3),
                            decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: kN, width: 2)),
                            child: o == offre ? Container(decoration: const BoxDecoration(color: kN, shape: BoxShape.circle)) : null,
                          ),
                          const SizedBox(width: 9),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text('${o['titre']}', style: titre(14.5)),
                              // écran 5 de la maquette : la référence pour l'origine, la capacité quand il y en a deux ; le reste se lit sur les mentions
                              if (_sousCourt(o).isNotEmpty) Padding(padding: const EdgeInsets.only(top: 2), child: Text(_sousCourt(o), style: texte(12.5, c: kG))),
                              Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [for (final b in (o['badges'] is List ? o['badges'] as List : const [])) _badge(b as Map), if ('${o['garantie'] ?? ''}'.isNotEmpty) _garantie('${o['garantie']}')]),
                            ]),
                          ),
                          const SizedBox(width: 9),
                          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                            // Carte Ultime : pastille or « −26 % » (comme sur le site)
                            if (o['ultime'] == true && o['prixNormal'] is num) Container(margin: const EdgeInsets.only(bottom: 3), padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1), decoration: BoxDecoration(borderRadius: BorderRadius.circular(7), border: Border.all(color: const Color(0xFFA87F22)), gradient: const LinearGradient(colors: [Color(0xFFC9A13B), Color(0xFFF7E08A), Color(0xFFD8B04A), Color(0xFFFFF3BD), Color(0xFFC99A32)])), child: Text('−${(100 - (o['prix'] as num) / (o['prixNormal'] as num) * 100).round()} %', style: titre(11.5))),
                            if (o['prixNormal'] is num) Text(eurosDe((o['prixNormal'] as num).toDouble()), style: texte(11.5, c: kG).copyWith(decoration: TextDecoration.lineThrough)),
                            Text(eurosDe((o['prix'] as num).toDouble()), style: titre(18)),
                            if (o['eco'] is num && (o['eco'] as num) > 0) Text('dont éco-part. ${eurosDe((o['eco'] as num).toDouble())}', style: texte(11, c: kG)),
                          ]),
                        ]),
                      ),
                    ),
                  // maquette R : l'éco-participation, comprise dans le prix
                  if (offre != null && offre!['eco'] is num && (offre!['eco'] as num) > 0)
                    Align(alignment: Alignment.centerLeft, child: Container(margin: const EdgeInsets.only(bottom: 8), padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2), decoration: BoxDecoration(color: kV, borderRadius: BorderRadius.circular(6)), child: Text('dont éco-participation ${eurosDe((offre!['eco'] as num).toDouble() * qte)}', style: texte(12.5, w: FontWeight.w700)))),
                  if (f['pro'] == true) Text('Votre remise de ${f['remisePct'] ?? 10} % est déduite.', style: texte(12.5, c: const Color(0xFF2E6B00), w: FontWeight.w700)),
                  ..._arguments(f),
                  if ((f['imprimantes'] as List).isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: GestureDetector(
                        onTap: () => setState(() => tout = !tout),
                        child: Text.rich(TextSpan(style: texte(12.5, c: kG), children: [
                          TextSpan(text: 'Compatible avec ${_imps(f, tout)}'),
                          if ((f['imprimantes'] as List).length > 5) TextSpan(text: tout ? ' Réduire' : '… Voir les ${(f['imprimantes'] as List).length} imprimantes', style: const TextStyle(color: Color(0xFF2F7A0C), fontWeight: FontWeight.w800)),
                        ])),
                      ),
                    ),
                  ..._documents(f),
                  if (erreur != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(erreur!, style: texte(13, c: const Color(0xFFC62828), w: FontWeight.w700))),
                ]),
        ),
        if (f != null)
          Container(
            decoration: const BoxDecoration(color: Colors.white, border: Border(top: BorderSide(color: Color(0xFFDFE4DB), width: 1.5))),
            padding: EdgeInsets.fromLTRB(14, 12, 14, 12 + MediaQuery.of(context).padding.bottom),
            child: Row(children: [
              Container(
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: kN, width: 1.5)),
                child: Row(children: [
                  GestureDetector(onTap: () => setState(() => qte = qte > 1 ? qte - 1 : 1), child: Padding(padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9), child: Text('−', style: titre(16)))),
                  Padding(padding: const EdgeInsets.symmetric(horizontal: 6), child: Text('$qte', style: titre(16))),
                  GestureDetector(onTap: () => setState(() => qte = qte < 50 ? qte + 1 : 50), child: Padding(padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9), child: Text('+', style: titre(16)))),
                ]),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: GestureDetector(
                  onTap: occupe || offre == null ? null : _ajouter,
                  child: Container(
                    height: 46,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: kV, borderRadius: BorderRadius.circular(14)),
                    child: occupe ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: kN)) : Text('Ajouter · ${eurosDe(prix * qte)}', style: titre(15)),
                  ),
                ),
              ),
            ]),
          ),
      ]),
    );
  }

  String _sousCourt(Map o) {
    final m = RegExp(r'référence (.+)$').firstMatch('${o['sous']}');
    return [if (o['gamme'] == 'oem' && m != null) 'Référence ${m[1]}', if ('${o['capa']}'.isNotEmpty) '${o['capa']}'].join(' · ');
  }

  String _imps(Map f, bool tout) {
    final m = '${f['marque']} ';
    final L = (f['imprimantes'] as List).map((x) => '$x').toList();
    final v = tout ? L : L.take(5).toList();
    return [for (var i = 0; i < v.length; i++) i > 0 && v[i].startsWith(m) ? v[i].substring(m.length) : v[i]].join(', ');
  }
}

extension _Vide on String {
  String ifEmpty(String d) => isEmpty ? d : this;
}

/// Pastille dorée de l'Offre Ultime (−26 %), la même sur la liste et la fiche
Widget pastilleUltime(int pct) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(7), border: Border.all(color: const Color(0xFFA87F22)), gradient: const LinearGradient(colors: [Color(0xFFC9A13B), Color(0xFFF7E08A), Color(0xFFD8B04A), Color(0xFFFFF3BD), Color(0xFFC99A32)])),
      child: Text('−$pct %', style: titre(11.5)),
    );


/// Macaron vert « Je rachète ta vide X € » (maquette validée le 02/01/2027), comme sur le site
class Macaron extends StatelessWidget {
  final double montant;
  final int nb; // 0 : montant seul (panier)
  final double taille;
  const Macaron(this.montant, this.nb, {super.key, this.taille = 96});
  @override
  Widget build(BuildContext context) {
    final k = taille / 96;
    return Transform.rotate(
      angle: -0.14,
      child: Container(
        width: taille,
        height: taille,
        decoration: BoxDecoration(color: kV, shape: BoxShape.circle, border: Border.all(color: kN, width: 2), boxShadow: const [BoxShadow(color: kN, offset: Offset(3, 3))]),
        alignment: Alignment.center,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (nb > 0) Text(nb > 1 ? 'Je rachète\ntes $nb vides' : 'Je rachète\nta vide', textAlign: TextAlign.center, style: texte(10.5 * k, w: FontWeight.w600).copyWith(height: 1.1)),
          Text(eurosDe(montant), style: titre((nb > 0 ? 22 : 17) * k)),
        ]),
      ),
    );
  }
}
