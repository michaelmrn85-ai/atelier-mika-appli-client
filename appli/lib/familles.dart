import 'parcours_photos.dart';
import 'parcours_grand.dart';
import 'parcours_supports.dart';
import 'parcours_plie.dart';
import 'parcours_bache.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'api.dart';
import 'commun.dart';
import 'hivernage.dart';
import 'theme.dart';
import 'etat.dart';
import 'deposer.dart';
import 'tarifs.dart';
import 'avent.dart';
import 'documents.dart' show eurosDe;

/// Version 3 (maquettes validées le 10/12/2026) : onglet Imprimer = les 4 familles, puis la page de chaque famille.
/// Tout se règle dans la Gestion (Vitrine → écrans « Imprimer », « Impression à l'atelier », « Supports com' », « Création atelier », « Saison ») :
/// l'appli lit la version PUBLIÉE (GET /api/vitrine → appli.ecrans). Sans réponse du serveur, ce sont les écrans d'origine (les mêmes que le serveur).

class Tuile {
  final String nom, sub, go, lien, ref, photo, img, icone;
  const Tuile(this.nom, this.sub, this.lien, {this.go = '', this.ref = '', this.photo = '', this.img = '', this.icone = ''});
  factory Tuile.de(Map t) => Tuile('${t['nom'] ?? ''}'.trim(), '${t['sub'] ?? ''}'.trim(), '${t['lien'] ?? ''}'.trim(),
      go: '${t['go'] ?? ''}'.trim(), ref: '${t['ref'] ?? ''}'.trim(), photo: '${t['photo'] ?? ''}'.trim(), img: '${t['img'] ?? ''}'.trim(), icone: '${t['icone'] ?? ''}'.trim());
}

class Ecran {
  final String titre, sub;
  final List<Tuile> tuiles;
  const Ecran(this.titre, this.sub, this.tuiles);
}

const familles = ['impression', 'supports', 'creation', 'saison'];

final Map<String, Ecran> ecransOrigine = {
  'imprimer': const Ecran('Nos familles', '', [
    Tuile('Impression à l’atelier', 'Documents, photos, affiches, plans, livrets… imprimés chez nous', 'famille.html?f=impression', img: 'documents.jpg', icone: 'print'),
    Tuile('Supports com’', 'Flyers, cartes de visite, bâches… pour faire connaître votre activité', 'famille.html?f=supports', img: 'flyers.jpg', icone: 'mega'),
    Tuile('Création atelier', 'Bons cadeaux, stickers, étiquettes, faire-part… découpés à l’atelier', 'famille.html?f=creation', icone: 'pen'),
    Tuile('Saison', 'Les produits de la saison', 'famille.html?f=saison', icone: 'snow'),
  ]),
  'impression': const Ecran('Impression à l’atelier', 'Imprimé chez nous, à Chauché', [
    Tuile('Impression de documents', 'A5, A4, A3 en volume · sous 24 h', 'imprimer.html?t=doc', img: 'documents.jpg'),
    Tuile('Impression photos', '10×15, 13×18, A4 · sous 24 h', 'imprimer.html?t=photo', img: 'photos.jpg'),
    Tuile('Affiches', 'A3, A2, A1 · sous 24 h', 'imprimer.html?t=affiche', img: 'affiches.jpg'),
    Tuile('Plans', 'A3, A2, A1 · sous 24 h', 'imprimer.html?t=plan', img: 'plans.jpg'),
    Tuile('Livret', 'A5 pour messe, baptême… · sous 24 h', 'replie.html?t=livret', img: 'brochures.jpg'),
    Tuile('Brochure', 'A4 pour catalogues, programmes… · sous 24 h', 'replie.html?t=catalogue', img: 'brochures.jpg'),
    Tuile('Dépliant', 'A5 ou A4 plié en deux · sous 24 h', 'replie.html?t=depliant', img: 'depliants.jpg'),
    Tuile('Livre photo', 'Votre livre, créé en ligne · imprimé à Chauché', 'livre-photo.html'),
  ]),
  'supports': const Ecran('Supports com’', 'Pour faire connaître votre activité', [
    Tuile('Flyers', 'A6, A5, DL, A4 · délai 5 jours', 'commander.html?p=flyer', img: 'flyers.jpg'),
    Tuile('Cartes de visite', 'Coins droits, arrondis, carrées · 3 jours', 'commander.html?p=cv', img: 'cartes.jpg'),
    Tuile('Set de table', 'A3 · prix selon la quantité', 'commander.html?p=set', img: 'sets.jpg'),
    Tuile('Bâche', 'PVC 510 g, au m² · sur mesure', 'bache.html', img: 'baches.jpg'),
  ]),
  'creation': const Ecran('Création atelier', 'Imprimé et découpé à l’atelier', []),
  'saison': const Ecran('Noël', 'Produit de saison', []),
};

/// Écrans publiés et produits de la Gestion (familles « creation » et « ephemere »)
class Familles extends ChangeNotifier {
  static final Familles i = Familles._();
  Familles._();
  Map<String, Ecran> ecrans = Map.of(ecransOrigine);
  List<Map> produits = [];
  bool _lu = false;
  /// Serveur (la Gestion) injoignable : rien n'est affiché ni calculé tant qu'il ne répond pas, aucune donnée de secours dans l'appli
  bool hs = false;
  /// Photos envoyées depuis la Gestion (Produits) : photo de chaque famille et de chaque groupe de produits, lues en direct comme le site
  Map familleVis = {}, groupeVis = {};
  /// Familles créées dans la Gestion (maquette W, 16/12/2026) : clés « l-… », affichées dès qu'elles ont un produit visible
  List<String> libres = [];
  List<String> get toutes => [...familles, ...libres.where((k) => tuiles(k).isNotEmpty)];
  bool estFamille(String? k) => k != null && (familles.contains(k) || libres.contains(k));

  String photoFamille(String k) {
    final f = familleVis[k];
    return f is Map ? '${f['photo'] ?? ''}' : '';
  }

  /// Clé de groupe de la Gestion qui correspond au lien d'une tuile (mêmes liens que le site)
  String photoGroupe(Tuile t) {
    final l = t.lien;
    String g = '';
    if (l.startsWith('imprimer.html')) {
      g = l.contains('t=photo') ? 'g|photo' : l.contains('t=plan') ? 'g|plan' : l.contains('t=affiche') ? 'g|affiche' : 'g|cop-a4-nb';
    } else if (l.startsWith('replie.html')) {
      g = l.contains('t=livret') ? 'g|livret' : l.contains('t=depliant') ? 'g|depliant' : 'g|catalogue';
    } else if (l.startsWith('bache.html')) {
      g = 'g|bache';
    } else if (l.startsWith('livre-photo.html')) {
      g = 'g|livre-photo';
    }
    var v = g.isEmpty ? '' : '${groupeVis[g] ?? ''}';
    if (v.isEmpty && g == 'g|plan') v = '${groupeVis['g|traceur'] ?? ''}';
    if (v.isEmpty && g.isEmpty) {
      // supports de com' (flyers, cartes, set de table…) : mêmes photos que le site, clé « g|sup-<produit>-<format> »
      final n = '${t.nom} $l'.toLowerCase();
      String sans(String x) => x.toLowerCase().replaceAll(RegExp('[àâä]'), 'a').replaceAll(RegExp('[éèêë]'), 'e').replaceAll(RegExp('[îï]'), 'i').replaceAll(RegExp('[ôö]'), 'o').replaceAll(RegExp('[ùûü]'), 'u').replaceAll('ç', 'c');
      final mt = n.contains('flyer') ? 'flyer' : n.contains('carte') || n.contains('p=cv') ? 'carte' : n.contains('set') ? 'set' : n.contains('menu') ? 'menu' : '';
      // clés exactes que la Gestion enregistre et que le site lit (« g|sup-<produit>-<format> », avec ou sans tirets)
      for (final g in Tarifs.supportsGestion) {
        if (mt.isEmpty || !sans('${g['produit']}').contains(mt)) continue;
        final b = sans('${g['produit']}-${g['format']}');
        for (final c in ['g|sup-${b.replaceAll(RegExp('[^a-z0-9]+'), '')}', 'g|sup-${b.replaceAll(RegExp('[^a-z0-9]+'), '-')}']) {
          final v = '${groupeVis[c] ?? ''}';
          if (v.isNotEmpty) return v;
        }
      }
      final mot = n.contains('flyer') ? 'flyer' : n.contains('carte') || n.contains('p=cv') ? 'carte' : n.contains('set') ? 'set' : n.contains('menu') ? 'menu' : '';
      if (mot.isNotEmpty) {
        for (final e in groupeVis.entries) {
          if ('${e.key}'.startsWith('g|sup-') && '${e.key}'.replaceAll('-', '').contains(mot) && '${e.value}'.isNotEmpty) return '${e.value}';
        }
      }
    }
    return v;
  }

  Future<void>? _enCours;
  bool _dejaLu = false;
  /// `silencieux` : sans l'écran « M » (lancement : l'accueil a déjà le sien ; rechargements une fois l'appli lancée)
  Future<void> charger({bool force = false, bool silencieux = false}) {
    if (_lu && !force) return Future.value();
    return _enCours ??= _lire(silencieux || _dejaLu).whenComplete(() => _enCours = null);
  }

  Future<void> _lire(bool sil) async {
    // tout part en même temps (avant : 5 lectures l'une après l'autre)
    final lus = await Future.wait<Object?>([
      Api.get('/api/vitrine', silencieux: sil),
      Api.get('/api/produits-v2/visuels', silencieux: sil),
      Api.get('/api/produits-v2', silencieux: sil),
      Tarifs.chargerBache(silencieux: sil),
      Tarifs.charger(silencieux: sil),
      Api.get('/api/produits-v2/familles', silencieux: true),
    ]);
    final r = lus[0] as Rep, v = lus[1] as Rep, p = lus[2] as Rep;
    if (r.ok && r.m['appli'] is Map && (r.m['appli'] as Map)['ecrans'] is Map) {
      final e = (r.m['appli'] as Map)['ecrans'] as Map;
      final n = Map.of(ecransOrigine);
      for (final k in ecransOrigine.keys) {
        final z = e[k];
        if (z is! Map) continue;
        final t = [for (final x in (z['tuiles'] is List ? z['tuiles'] as List : const [])) if (x is Map) Tuile.de(x)].where((t) => t.nom.isNotEmpty || t.ref.isNotEmpty).toList();
        final ti = '${z['titre'] ?? ''}'.trim();
        n[k] = Ecran(ti.isEmpty ? ecransOrigine[k]!.titre : ti, '${z['sub'] ?? ''}'.trim(), k == 'imprimer' && t.isEmpty ? ecransOrigine[k]!.tuiles : t);
      }
      ecrans = n;
    }
    if (v.ok) {
      familleVis = v.m['familles'] is Map ? Map.of(v.m['familles'] as Map) : {};
      groupeVis = v.m['groupes'] is Map ? v.m['groupes'] as Map : {};
    }
    final fl = lus[5] as Rep;
    if (fl.ok && fl.m['familles'] is List) {
      final L = [for (final f in fl.m['familles'] as List) if (f is Map && '${f['cle'] ?? ''}'.startsWith('l-')) f];
      libres = [for (final f in L) '${f['cle']}'];
      for (final f in L) {
        ecrans['${f['cle']}'] = Ecran('${f['nom'] ?? ''}', '${f['texte'] ?? ''}', const []);
        if ('${f['photo'] ?? ''}'.isNotEmpty) familleVis['${f['cle']}'] = {'photo': '${f['photo']}'};
      }
    }
    final ok = p.ok && p.m['produits'] is List;
    if (ok) {
      produits = [for (final x in p.m['produits'] as List) if (x is Map && x['actifAppli'] != false) x];
    }
    hs = !ok || !Tarifs.lu;
    _lu = !hs;
    if (_lu) _dejaLu = true;
    notifyListeners();
  }

  Map? produit(String ref) => produits.where((p) => p['ref'] == ref).firstOrNull;

  /// Les produits d'une famille ; Création et Saison se remplissent seules avec les produits de la Gestion tant que la liste est vide
  List<Tuile> tuiles(String k) {
    var t = ecrans[k]?.tuiles ?? const <Tuile>[];
    if (k.startsWith('l-')) {
      t = [for (final p in produits.where((p) => p['famille'] == 'libre' && p['fl'] == k && p['ttc'] is num)) Tuile('${p['nom']}', '${p['description'] ?? ''}', '', ref: '${p['ref']}')];
    } else if (t.isEmpty && (k == 'creation' || k == 'saison')) {
      t = [for (final p in produits.where((p) => p['famille'] == (k == 'saison' ? 'ephemere' : 'creation') && p['ttc'] is num)) Tuile('${p['nom']}', '${p['description'] ?? ''}', '', ref: '${p['ref']}')];
    }
    // un produit qui n'est pas (ou plus) dans la Gestion, ou désactivé pour l'appli, n'apparaît pas
    return t.where((x) => x.ref.isNotEmpty && x.lien.isEmpty ? produit(x.ref) != null : dansGestion(x.lien)).toList();
  }

  /// Le produit d'un lien existe-t-il dans la Gestion (actif pour l'appli) ? Sans réponse du serveur, on ne cache rien.
  bool dansGestion(String l) {
    if (produits.isEmpty || l.isEmpty || l.startsWith('famille.html')) return true;
    bool fam(String f) => produits.any((p) => p['famille'] == f);
    bool sup(String mot) => Tarifs.supportsGestion.any((g) => '${g['produit']}'.toLowerCase().contains(mot));
    if (l.startsWith('imprimer.html')) {
      if (l.contains('t=photo')) return fam('photo');
      if (l.contains('t=plan') || l.contains('t=affiche')) return fam('traceur');
      return fam('impression');
    }
    if (l.startsWith('replie.html')) return fam(l.contains('t=livret') ? 'livret' : l.contains('t=depliant') ? 'depliant' : 'catalogue');
    if (l.startsWith('livrets.html')) return fam('livret') || fam('catalogue');
    if (l.startsWith('depliants.html')) return fam('depliant');
    // maquette AP : sets de table, menus et cartes de fidélité n'apparaissent que s'ils existent dans Gestion › Supports com'
    String? mot(String x) => x.contains('t=set') || x.contains('p=set') ? 'set' : x.contains('t=menu') || x.contains('p=menu') ? 'menu' : x.contains('t=fid') || x.contains('p=fid') ? 'fidélité' : null;
    if (l.startsWith('flyers.html')) return sup(mot(l) ?? 'flyer');
    if (l.startsWith('cartes-de-visite.html')) return sup('carte');
    if (l.startsWith('commander.html')) return l.contains('support=') || l.contains('p=brochure') ? true : sup(l.contains('p=cv') ? 'carte' : mot(l) ?? 'flyer');
    if (l.startsWith('bache.html')) return fam('bache');
    if (l.startsWith('livre-photo.html')) return fam('livre');
    return true;
  }

  String nomFamille(String k) => k == 'saison' ? (ecrans['saison']?.titre ?? 'Saison') : (ecrans[k]?.titre ?? '');
}


IconData iconeDe(String nom, String icone) {
  switch (icone) {
    case 'print':
      return Icons.print_outlined;
    case 'mega':
      return Icons.campaign_outlined;
    case 'pen':
      return Icons.edit_outlined;
    case 'snow':
      return Icons.ac_unit;
  }
  final n = nom.toLowerCase();
  if (n.contains('calendrier') || n.contains('set')) return Icons.calendar_today_outlined;
  if (n.contains('vœux') || n.contains('voeux') || n.contains('invitation') || n.contains('faire-part')) return Icons.mail_outline;
  if (n.contains('étiquette') || n.contains('etiquette')) return Icons.sell_outlined;
  if (n.contains('cadeau') || n.contains('kit')) return Icons.card_giftcard_outlined;
  if (n.contains('sticker') || n.contains('autocollant')) return Icons.sticky_note_2_outlined;
  if (n.contains('tee') || n.contains('flocage') || n.contains('textile')) return Icons.checkroom_outlined;
  if (n.contains('coloriage') || n.contains('cahier')) return Icons.menu_book_outlined;
  return Icons.inventory_2_outlined;
}

/// Visuel d'une tuile : photo envoyée dans la Gestion, image de l'appli, photo du produit, sinon pictogramme sur fond vert pâle
/// Prix d'un produit de la Gestion : l'ancien prix est barré quand une promo est en cours, le prix promo est affiché à côté
Widget prixProduit(Map p, TextStyle st) {
  final t = (p['ttc'] as num).toDouble();
  final pr = p['promo'] is Map && (p['promo'] as Map)['ttc'] is num ? ((p['promo'] as Map)['ttc'] as num).toDouble() : t;
  if (pr >= t) return Text(eurosDe(t), style: st, maxLines: 1, overflow: TextOverflow.ellipsis);
  return Text.rich(
      TextSpan(children: [
        TextSpan(text: eurosDe(pr), style: st.copyWith(fontWeight: FontWeight.w800)),
        const TextSpan(text: '  '),
        TextSpan(text: eurosDe(t), style: st.copyWith(decoration: TextDecoration.lineThrough, color: kG)),
      ]),
      maxLines: 1,
      overflow: TextOverflow.ellipsis);
}

/// Adresse de la photo d'une tuile (photo de la tuile, du groupe, ou du produit), vide si elle n'en a pas
String urlTuile(Tuile t) {
  final p = t.ref.isNotEmpty ? Familles.i.produit(t.ref) : null;
  final gp = Familles.i.photoGroupe(t);
  if (t.photo.isNotEmpty) return '${Api.base}/accueil-photo/${t.photo}?v=${Api.vPhoto}';
  if (gp.isNotEmpty) return '${Api.base}/accueil-photo/$gp?v=${Api.vPhoto}';
  if (p != null && '${p['photoUrl'] ?? ''}'.startsWith('/')) return '${Api.base}${p['photoUrl']}?v=${Api.vPhoto}';
  return '';
}

Widget visuelTuile(Tuile t, double l, double h, {double r = 14, Color fond = kD}) {
  Widget picto() => Container(width: l, height: h, color: fond, child: Icon(iconeDe(t.nom, t.icone), size: h * 0.4, color: fond == kN ? kV : kN));
  final u = urlTuile(t);
  final w = u.isEmpty ? picto() : ImgSrv(u, width: l, height: h, fit: BoxFit.cover, errorBuilder: (_, __, ___) => picto());
  return ClipRRect(borderRadius: BorderRadius.circular(r), child: w);
}

/// Photo d'une famille (celle envoyée dans la Gestion) ; à défaut, la photo de son premier produit
Widget visuelFamille(String k, double l, double h, {double r = 14}) {
  final ph = Familles.i.photoFamille(k);
  if (ph.isNotEmpty) {
    return ClipRRect(
        borderRadius: BorderRadius.circular(r),
        child: ImgSrv('${Api.base}/accueil-photo/$ph?v=${Api.vPhoto}', width: l, height: h, fit: BoxFit.cover, errorBuilder: (_, __, ___) => Container(width: l, height: h, color: kD)));
  }
  final t = Familles.i.tuiles(k);
  return t.isNotEmpty ? visuelTuile(t.first, l, h, r: r) : Container(width: l, height: h, decoration: BoxDecoration(color: kD, borderRadius: BorderRadius.circular(r)));
}

/// Livre photo : nom, prix et description viennent de la Gestion ; la création du livre se fait dans l'éditeur en ligne du site
class LivrePhoto extends StatelessWidget {
  const LivrePhoto({super.key});
  @override
  Widget build(BuildContext context) {
    final p = Familles.i.produits.where((x) => x['famille'] == 'livre').firstOrNull;
    final prix = p != null && p['ttc'] is num ? '${(p['ttc'] as num).toStringAsFixed(2).replaceAll('.', ',')} €' : '';
    return Scaffold(
      appBar: const Haut(titreTxt: 'Livre photo', retour: true, panier: false),
      body: ListView(padding: const EdgeInsets.all(18), children: [
        Text('${p?['nom'] ?? 'Livre photo'}', style: titre(22)),
        if (prix.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text('$prix TTC', style: titre(18))),
        if ('${p?['description'] ?? ''}'.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 10), child: Text('${p?['description']}', style: texte(15, c: kG))),
        const SizedBox(height: 18),
        Text('Le livre se crée dans l’éditeur en ligne d’Atelier Mika, puis il est imprimé et relié à Chauché.', style: texte(14.5, c: kG)),
        const SizedBox(height: 20),
        BoutonVert('Créer mon livre', () => launchUrl(Uri.parse('${Api.base}/livre-photo.html'), mode: LaunchMode.externalApplication)),
      ]),
    );
  }
}

/// Ce qu'ouvre une tuile (mêmes liens que le site)
Widget? ecranDe(Tuile t) {
  final l = t.lien;
  if (l.startsWith('photos.html')) return const ParcoursPhotos();
  final tS = RegExp(r't=(set|menu|fid)\b').firstMatch(l)?[1];
  if (l.startsWith('flyers.html')) return ParcoursSupports(type: tS ?? 'flyer'); // maquette AI ; sets, menus, cartes de fidélité : maquette AP
  if (l.startsWith('cartes-de-visite.html')) return const ParcoursSupports(type: 'cv');
  if (l.startsWith('grand-format.html')) return ParcoursGrand(type: l.contains('t=affiche') ? 'affiche' : 'plan'); // maquette AH
  if (l.startsWith('imprimer.html')) {
    if (l.contains('t=photo') || l.contains('photos.html')) return const ParcoursPhotos(); // maquette AG
    if (l.contains('t=plan')) return const ParcoursGrand(type: 'plan');
    if (l.contains('t=affiche')) return const ParcoursGrand(type: 'affiche');
    return const Deposer();
  }
  if (l.startsWith('commander.html')) {
    if (l.contains('p=cv')) return const ParcoursSupports(type: 'cv'); // maquette AI
    if (l.contains('p=flyer')) return const ParcoursSupports(type: 'flyer');
    final su = (RegExp(r'support=([^&]+)').firstMatch(l)?[1] ?? '').toLowerCase();
    if (RegExp(r'^flyer').hasMatch(su)) return const ParcoursSupports(type: 'flyer');
    if (RegExp(r'^cartes?devisite').hasMatch(su)) return const ParcoursSupports(type: 'cv');
    final p = RegExp(r'p=(set|menu|fid)\b').firstMatch(l)?[1] ?? (su.startsWith('set') ? 'set' : su.startsWith('menu') ? 'menu' : su.contains('fidelite') ? 'fid' : null); // maquette AP : même parcours que les flyers
    if (p != null) return ParcoursSupports(type: p);
    if (l.contains('p=brochure')) return const ParcoursPlie(type: 'livret');
    return null;
  }
  if (l.startsWith('bache.html')) return const ParcoursBache(); // maquette AL
  if (l.startsWith('livrets.html')) return const ParcoursPlie(type: 'livret');
  if (l.startsWith('depliants.html')) return const ParcoursPlie(type: 'depliant');
  if (l.startsWith('livre-photo.html')) return const LivrePhoto();
  if (l.startsWith('atelier.html')) return ParcoursPlie(type: l.contains('t=depliant') ? 'depliant' : 'livret'); // maquette AP
  if (l.startsWith('replie.html')) {
    if (l.contains('t=depliant')) return const ParcoursPlie(type: 'depliant'); // maquette AL
    return const ParcoursPlie(type: 'livret');
  }
  if (t.ref.isNotEmpty) {
    final p = Familles.i.produit(t.ref);
    if (p != null && (p['famille'] == 'ephemere' || p['famille'] == 'creation' || p['famille'] == 'libre')) return FicheProduit(p);
  }
  return null;
}

void ouvrirTuile(BuildContext context, Tuile t) {
  final m = RegExp(r'^famille\.html\?f=([a-z0-9-]+)').firstMatch(t.lien);
  if (m != null && Familles.i.estFamille(m[1])) {
    etat.famille = m[1];
    etat.maj();
    return;
  }
  final hs = Hivernage.horsSaison(t.lien); // maquette AP : livrets et dépliants reviennent le 4 janvier
  if (hs != null) { fenetreHivernage(context, hs); return; }
  final e = ecranDe(t);
  if (e != null) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => e));
  } else {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Ce produit arrive bientôt dans l’appli. Écrivez-nous par le chat.')));
  }
}

// ---------------------------------------------------------------- onglet Imprimer

class Imprimer extends StatefulWidget {
  const Imprimer({super.key});
  @override
  State<Imprimer> createState() => _ImprimerState();
}

class _ImprimerState extends State<Imprimer> {
  @override
  void initState() {
    super.initState();
    Familles.i.charger();
    Tarifs.chargerBache();
  }

  // Plus de page « Nos familles » : on arrive toujours directement dans la famille choisie sur l'accueil
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([Familles.i, etat]),
        builder: (_, __) => PageFamille(etat.famille ?? 'impression'),
      );
}

/// Ligne d'un produit (image, nom, détail, chevron)
class LigneProduit extends StatelessWidget {
  final Tuile t;
  const LigneProduit(this.t, {super.key});
  @override
  Widget build(BuildContext context) {
    final p = t.ref.isNotEmpty ? Familles.i.produit(t.ref) : null;
    final nom = t.nom.isNotEmpty ? t.nom : '${p?['nom'] ?? ''}';
    final sub = t.sub.isNotEmpty ? t.sub : (p != null && p['ttc'] is num ? eurosDe(p['ttc']) : '');
    // 2.2-W : l'encadré de la carte « Carte Postale » du site — bord noir, ombre verte décalée, remise en pastille verte
    final ttc = p != null && p['ttc'] is num ? (p['ttc'] as num).toDouble() : null;
    final promo = p != null && p['promo'] is Map && (p['promo'] as Map)['ttc'] is num ? ((p['promo'] as Map)['ttc'] as num).toDouble() : null;
    final remise = ttc != null && promo != null && promo < ttc ? ((1 - promo / ttc) * 100).round() : 0;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => ouvrirTuile(context, t),
      child: Container(
        margin: const EdgeInsets.only(top: 6, bottom: 12, right: 6),
        padding: const EdgeInsets.all(9),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: kN, width: 2), boxShadow: const [BoxShadow(color: kV, offset: Offset(5, 5))]),
        child: Row(children: [
          Stack(clipBehavior: Clip.none, children: [
            grisHivernage(t.lien, visuelTuile(Tuile(nom, sub, t.lien, ref: t.ref, photo: t.photo, img: t.img, icone: t.icone), 78, 78, r: 11), court: true),
            if (remise > 0)
              Positioned(
                top: -13,
                right: -14,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(color: kV, borderRadius: BorderRadius.circular(99), border: Border.all(color: kN, width: 2)),
                  child: Text('−$remise %', style: titre(11)),
                ),
              ),
          ]),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(nom, style: titre(15.5)),
              if (t.sub.isEmpty && ttc != null) ...[
                const SizedBox(height: 4),
                Text.rich(
                  TextSpan(children: [
                    if (remise > 0) TextSpan(text: '${eurosDe(ttc)}  ', style: texte(12, c: const Color(0xFF8A9285)).copyWith(decoration: TextDecoration.lineThrough)),
                    TextSpan(text: eurosDe(promo != null && promo < ttc ? promo : ttc), style: titre(15)),
                    TextSpan(text: ' TTC', style: texte(12, c: kG)),
                  ]),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ] else if (sub.isNotEmpty) ...[const SizedBox(height: 3), Text(sub, style: texte(13, c: kG), maxLines: 2, overflow: TextOverflow.ellipsis)],
              if (aventVautTuile(t.lien, nom)) const BadgeAvent(),
            ]),
          ),
          const SizedBox(width: 6),
          Container(width: 30, height: 30, decoration: const BoxDecoration(color: Color(0xFFF1FFE5), shape: BoxShape.circle), child: const Icon(Icons.chevron_right_rounded, size: 20, color: kN)),
        ]),
      ),
    );
  }
}

/// Filtres (puces) de chaque famille, gardés seulement s'ils trouvent au moins un produit
const _filtres = {
  'impression': [('Documents', ['document']), ('Photos', ['photo']), ('Grand format', ['affiche', 'plan']), ('Livrets', ['livret', 'brochure', 'dépliant'])],
  'supports': [('Flyers', ['flyer']), ('Cartes', ['carte']), ('Grand format', ['bâche', 'set', 'affiche', 'kakémono', 'roll'])],
  'creation': [('Cadeaux', ['cadeau']), ('Stickers', ['sticker', 'étiquette', 'autocollant']), ('Fêtes', ['faire-part', 'invitation', 'mariage', 'baptême'])],
  'saison': [('Calendriers', ['calendrier']), ('Cartes', ['carte', 'vœux']), ('Étiquettes', ['étiquette'])],
};

class PageFamille extends StatefulWidget {
  final String k;
  const PageFamille(this.k, {super.key});
  @override
  State<PageFamille> createState() => _PageFamilleState();
}

class _PageFamilleState extends State<PageFamille> {
  String filtre = 'Tout';
  bool soloAvent = false;

  void _retour() {
    etat.famille = null;
    etat.aller(0);
  }

  @override
  Widget build(BuildContext context) {
    final F = Familles.i, k = widget.k;
    final tout = F.tuiles(k);
    bool va(Tuile t, List<String> mots) => mots.any((m) => t.nom.toLowerCase().contains(m));
    final puces = [for (final f in _filtres[k] ?? const <(String, List<String>)>[]) if (tout.any((t) => va(t, f.$2))) f];
    final mots = puces.where((f) => f.$1 == filtre).firstOrNull?.$2;
    final nbAvent = tout.where((t) => aventVautTuile(t.lien, t.nom)).length;
    var liste = mots == null ? tout : tout.where((t) => va(t, mots)).toList();
    if (soloAvent && nbAvent > 0) liste = liste.where((t) => aventVautTuile(t.lien, t.nom)).toList();
    final e = F.ecrans[k];
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (fait, _) {
        if (!fait) _retour();
      },
      child: Column(children: [
        // En-tête blanc de la charte 2027 : « ‹ / Famille 🛒 » sur une ligne, puis la phrase d'accroche en petit
        Container(
          width: double.infinity,
          color: Colors.white,
          padding: EdgeInsets.fromLTRB(4, 6 + MediaQuery.of(context).padding.top, 8, 6),
          child: Row(children: [
            IconButton(onPressed: _retour, icon: const Icon(Icons.arrow_back, color: kN)),
            Transform(transform: Matrix4.skewX(-0.25), alignment: Alignment.center, child: Container(width: 6, height: 24, decoration: BoxDecoration(color: kV, borderRadius: BorderRadius.circular(2)))),
            const SizedBox(width: 10),
            Expanded(child: Text(F.nomFamille(k), style: titre(19), maxLines: 1, overflow: TextOverflow.ellipsis)),
            IconButton(
              onPressed: () {
                etat.famille = null;
                etat.aller(2);
              },
              icon: const Icon(Icons.shopping_cart_outlined, color: kN),
            ),
          ]),
        ),
        if ((e?.sub ?? '').isNotEmpty) Padding(padding: const EdgeInsets.fromLTRB(20, 0, 16, 0), child: Align(alignment: Alignment.centerLeft, child: Text(e!.sub, style: texte(13, c: kG)))),
        Expanded(
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 14, 16, 90), children: [
            if (nbAvent > 0) CarteAventListe(nb: nbAvent, actif: soloAvent, onTap: () => setState(() => soloAvent = !soloAvent)),
            if (puces.isNotEmpty)
              SizedBox(
                height: 40,
                child: ListView(scrollDirection: Axis.horizontal, children: [
                  for (final f in ['Tout', ...puces.map((p) => p.$1)])
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: GestureDetector(
                        onTap: () => setState(() => filtre = f),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(color: f == filtre ? kN : null, border: f == filtre ? null : Border.all(color: kT, width: 1.5), borderRadius: BorderRadius.circular(20)),
                          child: Text(f, style: texte(14, c: f == filtre ? kV : kN, w: FontWeight.w700)),
                        ),
                      ),
                    ),
                ]),
              ),
            if (puces.isNotEmpty) const SizedBox(height: 6),
            if (liste.isEmpty)
              Padding(padding: const EdgeInsets.only(top: 16), child: Text('Les produits de cette famille arrivent bientôt. Une idée ? Écrivez-nous par le chat.', style: texte(14, c: kG))),
            for (final t in liste) LigneProduit(t),
          ]),
        ),
      ]),
    );
  }
}

// ---------------------------------------------------------------- fiche d'un produit de la Gestion (Création atelier, Saison)

class FicheProduit extends StatefulWidget {
  final Map p;
  const FicheProduit(this.p, {super.key});
  @override
  State<FicheProduit> createState() => _FicheProduitState();
}

class _FicheProduitState extends State<FicheProduit> {
  int _ph = 0;
  int qte = 1;
  bool occupe = false;
  String? erreur;
  Map get p => widget.p;

  // Création atelier « à tailles » (modèle 2) : une taille de la liste ou « Sur mesure » ; le prix est calculé par le serveur
  String? tailleSel;
  final lc = TextEditingController(), hc = TextEditingController();
  Map? prixSel;
  // Choix du client : impression couleur ou noir et blanc (prix automatique) ; enveloppe facultative
  String impression = 'couleur';
  bool avecEnv = false;
  bool get auto => creation != null && creation!['calculAuto'] == true;
  Map? get envOpt {
    final e = creation?['enveloppe'];
    if (e is! Map || e['actif'] != true) return null;
    final m = e['modeles'] is Map ? (e['modeles'] as Map)['$tailleSel'] : null;
    final r = m is Map ? m : e['defaut'];
    return r is Map ? r : null;
  }
  bool get aTailles => creation != null && creation!['modele'] == 2 && creation!['tailles'] is List && (creation!['tailles'] as List).isNotEmpty;
  bool get persoActif => aTailles && creation!['perso'] is Map && (creation!['perso'] as Map)['actif'] == true;

  @override
  void initState() {
    super.initState();
    if (aTailles) {
      tailleSel = '${((creation!['tailles'] as List).first as Map)['nom']}';
      _calculer();
    }
  }

  @override
  void dispose() {
    lc.dispose();
    hc.dispose();
    super.dispose();
  }

  double _cm(TextEditingController c) => double.tryParse(c.text.trim().replaceAll(',', '.')) ?? 0;

  Future<void> _calculer() async {
    if (!aTailles || tailleSel == null) return;
    final perso = tailleSel == 'perso';
    if (perso && (_cm(lc) <= 0 || _cm(hc) <= 0)) {
      setState(() { prixSel = null; erreur = null; });
      return;
    }
    final q = {'ref': '${p['ref']}', 'taille': tailleSel!, 'quantite': '$qte', if (auto) 'impression': impression, if (avecEnv && envOpt != null) 'enveloppe': 'avec', if (perso) 'largeur': '${_cm(lc) * 10}', if (perso) 'hauteur': '${_cm(hc) * 10}'};
    final r = await Api.get('/api/produits-v2/creation-prix?${Uri(queryParameters: q).query}', silencieux: true);
    if (!mounted) return;
    setState(() {
      if (r.ok) {
        prixSel = r.m;
        erreur = null;
      } else {
        prixSel = null;
        erreur = r.erreur;
      }
    });
  }

  int get unite {
    final t = (p['ttc'] as num).toDouble();
    final pr = p['promo'] is Map && (p['promo'] as Map)['ttc'] is num ? ((p['promo'] as Map)['ttc'] as num).toDouble() : t;
    return ((pr < t ? pr : t) * 100).round();
  }

  Map? get creation => p['creation'] is Map ? p['creation'] as Map : null;

  Future<void> _ajouter() async {
    if (aTailles && prixSel == null) {
      setState(() => erreur = tailleSel == 'perso' ? 'Indiquez la largeur et la hauteur souhaitées.' : 'Choisissez une taille.');
      return;
    }
    setState(() { occupe = true; erreur = null; });
    final r = await Api.envoyer('/api/commande-v2/creer', {
      'lignes': jsonEncode([
        {'ref': p['ref'], 'qte': qte, if (aTailles) 'taille': tailleSel, if (aTailles && tailleSel == 'perso') 'largeur': _cm(lc) * 10, if (aTailles && tailleSel == 'perso') 'hauteur': _cm(hc) * 10, if (aTailles && auto) 'impression': impression, if (aTailles && avecEnv && envOpt != null) 'enveloppe': 'avec', if (aTailles && avecEnv && envOpt != null) 'enveloppeId': envOpt!['id']}
      ]),
      'panierId': await Api.panierId(),
      'canal': 'appli',
    }, null, null);
    if (!mounted) return;
    setState(() => occupe = false);
    if (!r.ok) {
      setState(() => erreur = r.erreur);
      return;
    }
    final c = creation;
    etat.ajouter(Ligne('${p['nom']}', aTailles ? '${prixSel?['libelle'] ?? ''} · $qte pièce(s)' : c != null ? '$qte lot(s) de ${c['quantite']} pièces' : 'Quantité : $qte', 'assets/img/documents.jpg', centimes(r.m['total']), id: '${r.m['id']}', qte: qte));
    etat.famille = null;
    etat.aller(2);
    Navigator.of(context).popUntil((r) => r.isFirst);
  }

  Widget _pastille(String t, bool on, VoidCallback f) => GestureDetector(
        onTap: f,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(color: on ? kN : Colors.white, borderRadius: BorderRadius.circular(99), border: Border.all(color: kN, width: 1.5)),
          child: Text(t, style: texte(13.5, c: on ? const Color(0xFF79FF22) : kN, w: FontWeight.w700)),
        ),
      );

  Widget _champCm(String label, TextEditingController c) => TextField(
        controller: c,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        onChanged: (_) => _calculer(),
        decoration: InputDecoration(
          labelText: label,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: kT, width: 1.5)),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: kT, width: 1.5)),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final c = creation;
    final desc = aTailles ? '${p['description'] ?? ''}' : c != null ? 'Lot de ${c['quantite']} pièces · ${c['largeur']} × ${c['hauteur']} mm' : '${p['description'] ?? ''}';
    final t = Tuile('${p['nom']}', '', '', ref: '${p['ref']}');
    final eco = p['ecoParticipationTtc'] is num ? (p['ecoParticipationTtc'] as num).toDouble() : 0.0;
    // fiche produit universelle (maquette W) : plusieurs photos et une garantie
    final photos = [for (final u in (p['photos'] is List ? p['photos'] as List : const [])) if ('$u'.startsWith('/accueil-photo/')) '$u'];
    final garantie = '${p['garantie'] ?? ''}'.trim();
    if (_ph >= photos.length) _ph = 0;
    return Scaffold(
      appBar: Haut(titreTxt: '${p['nom']}', retour: true),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        // Maquette validée (fiche produit de saison) : photo à gauche ; nom, prix, éco-participation et délai à droite ; puis la description
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          photos.length > 1
              ? ClipRRect(borderRadius: BorderRadius.circular(16), child: ImgSrv('${Api.base}${photos[_ph]}?v=${Api.vPhoto}', width: 150, height: 150, fit: BoxFit.cover, errorBuilder: (_, __, ___) => Container(width: 150, height: 150, color: kD)))
              : visuelTuile(t, 150, 150, r: 16),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${p['nom']}', style: titre(19)),
              if (garantie.isNotEmpty)
                Container(
                  margin: const EdgeInsets.only(top: 6),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(color: const Color(0xFFE8F1FF), borderRadius: BorderRadius.circular(99)),
                  child: Text('Garantie $garantie', style: texte(12, c: const Color(0xFF1D4ED8), w: FontWeight.w700)),
                ),
              const SizedBox(height: 8),
              Text.rich(TextSpan(children: [TextSpan(text: eurosDe(unite / 100), style: titre(24)), if (unite < ((p['ttc'] as num).toDouble() * 100).round()) TextSpan(text: '  ${eurosDe(p['ttc'])}', style: texte(15, c: kG).copyWith(decoration: TextDecoration.lineThrough)), TextSpan(text: aTailles ? ' TTC la pièce · à partir de' : c != null ? ' TTC le lot' : ' TTC', style: texte(12, c: kG))])),
              if (eco > 0) Padding(padding: const EdgeInsets.only(top: 4), child: Text('dont éco-participation ${eurosDe(eco)}', style: texte(12, c: kG))),
              if (p['delai'] is num)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Row(children: [const Icon(Icons.schedule, size: 16), const SizedBox(width: 6), Flexible(child: Text('Délai : ${p['delai']} jour${(p['delai'] as num) > 1 ? 's' : ''}', style: texte(13, w: FontWeight.w700)))]),
                ),
            ]),
          ),
        ]),
        if (photos.length > 1)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Wrap(spacing: 8, runSpacing: 8, children: [
              for (var i = 0; i < photos.length; i++)
                GestureDetector(
                  onTap: () => setState(() => _ph = i),
                  child: Container(
                    decoration: BoxDecoration(borderRadius: BorderRadius.circular(10), border: Border.all(color: i == _ph ? kN : kT, width: 2)),
                    child: ClipRRect(borderRadius: BorderRadius.circular(8), child: ImgSrv('${Api.base}${photos[i]}?v=${Api.vPhoto}', width: 52, height: 52, fit: BoxFit.cover, errorBuilder: (_, __, ___) => Container(width: 52, height: 52, color: kD))),
                  ),
                ),
            ]),
          ),
        if (desc.isNotEmpty) ...[
          const SizedBox(height: 18),
          const TitreSection('Description', s: 17),
          Padding(padding: const EdgeInsets.only(top: 8), child: Text(desc, style: texte(14.5, c: kG))),
        ],
        // Maquette validée le 14/12/2026 : flocage sur papier transfert
        if (aTailles && creation!['papierCle'] == 'transfert_clair')
          Container(
            margin: const EdgeInsets.only(top: 18),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(color: const Color(0xFFF1FFE5), borderRadius: BorderRadius.circular(12)),
            child: Text.rich(TextSpan(style: texte(14, c: kN), children: const [
              TextSpan(text: 'Tee-shirt non fourni. ', style: TextStyle(fontWeight: FontWeight.w800)),
              TextSpan(text: 'Vous recevez votre motif imprimé et découpé ; vous le posez vous-même au fer, chez vous. Textile blanc ou clair uniquement.'),
            ])),
          ),
        if (aTailles) ...[
          const SizedBox(height: 18),
          const TitreSection('Taille', s: 17),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final t in (creation!['tailles'] as List))
              _pastille('${(t as Map)['nom']}${t['ttc'] is num ? ' · ${eurosDe((t['ttc'] as num).toDouble())}' : ''}', tailleSel == '${t['nom']}', () {
                tailleSel = '${t['nom']}';
                _calculer();
              }),
            if (persoActif)
              _pastille('Sur mesure', tailleSel == 'perso', () {
                tailleSel = 'perso';
                _calculer();
              }),
          ]),
          if (tailleSel == 'perso') ...[
            const SizedBox(height: 10),
            Row(children: [
              Expanded(child: _champCm('Largeur (cm)', lc)),
              const SizedBox(width: 10),
              Expanded(child: _champCm('Hauteur (cm)', hc)),
            ]),
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                  'De ${((creation!['perso'] as Map)['largeurMin'] as num) / 10} × ${((creation!['perso'] as Map)['hauteurMin'] as num) / 10} cm à ${((creation!['perso'] as Map)['largeurMax'] as num) / 10} × ${((creation!['perso'] as Map)['hauteurMax'] as num) / 10} cm',
                  style: texte(12.5, c: kG)),
            ),
          ],
          if (auto) ...[
            const SizedBox(height: 18),
            const TitreSection('Impression', s: 17),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              _pastille('Couleur', impression == 'couleur', () { setState(() => impression = 'couleur'); _calculer(); }),
              _pastille('Noir et blanc', impression == 'nb', () { setState(() => impression = 'nb'); _calculer(); }),
            ]),
          ],
          if (envOpt != null) ...[
            const SizedBox(height: 18),
            const TitreSection('Enveloppe (facultatif)', s: 17),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              _pastille('Sans enveloppe', !avecEnv, () { setState(() => avecEnv = false); _calculer(); }),
              _pastille('Avec enveloppe ${envOpt!['nom']} ${('${envOpt!['couleur']}').toLowerCase()} · + ${eurosDe((envOpt!['pv'] as num).toDouble())} l’unité', avecEnv, () { setState(() => avecEnv = true); _calculer(); }),
            ]),
          ],
          if (prixSel != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text('${prixSel!['libelle']} · ${eurosDe((prixSel!['prixUnitaire'] as num).toDouble())} la pièce${prixSel!['enveloppe'] is Map ? '\n${(prixSel!['enveloppe'] as Map)['quantite']} enveloppe(s) ${(prixSel!['enveloppe'] as Map)['nom']} : ${eurosDe(((prixSel!['enveloppe'] as Map)['total'] as num).toDouble())}' : ''}', style: texte(13.5, w: FontWeight.w700)),
            ),
        ],
        const SizedBox(height: 18),
        Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: kT, width: 1.5)),
          child: Row(children: [
            Expanded(child: Text(aTailles ? 'Nombre de pièces' : c != null ? 'Nombre de lots' : 'Quantité', style: texte(14.5, w: FontWeight.w600))),
            IconButton(onPressed: qte > 1 ? () { setState(() => qte--); _calculer(); } : null, icon: const Icon(Icons.remove_circle_outline)),
            Text('$qte', style: titre(18)),
            IconButton(onPressed: qte < 99 ? () { setState(() => qte++); _calculer(); } : null, icon: const Icon(Icons.add_circle_outline)),
          ]),
        ),
        if (erreur != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(erreur!, style: texte(13, c: const Color(0xFFC62828), w: FontWeight.w700))),
      ]),
      bottomNavigationBar: Container(
        margin: EdgeInsets.fromLTRB(16, 8, 16, 12 + MediaQuery.of(context).padding.bottom),
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xFFDFE4DB), width: 1.5)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Expanded(child: Text.rich(TextSpan(children: [TextSpan(text: eurosDe(aTailles ? (prixSel != null ? (prixSel!['total'] as num).toDouble() : 0.0) : unite * qte / 100), style: titre(20)), TextSpan(text: ' TTC', style: texte(12, c: kG))]))),
          GestureDetector(
            onTap: occupe ? null : _ajouter,
            child: Container(
              height: 44,
              padding: const EdgeInsets.symmetric(horizontal: 18),
              alignment: Alignment.center,
              decoration: BoxDecoration(color: kN, borderRadius: BorderRadius.circular(12)),
              child: occupe
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : Text('Ajouter au panier', style: texte(14, c: Colors.white, w: FontWeight.w800)),
            ),
          ),
        ]),
      ),
    );
  }
}
