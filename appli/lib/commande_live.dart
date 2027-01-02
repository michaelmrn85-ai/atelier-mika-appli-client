import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'api.dart';
import 'etat.dart';
import 'scan.dart';
import 'theme.dart';

/// AE « Commande en live » (maquette validée le 21/12/2026) : le client dépose ses fichiers et dit ce qu'il veut,
/// l'atelier prépare en direct (les lignes arrivent une par une), puis le client valide le devis et le BAT d'un seul geste.
/// Mêmes routes que le site : POST /api/live, GET /api/live/:id?j=, POST /api/live/:id/(message|decision)?j=

const _cle = 'commandes_live';
Future<List<Map<String, dynamic>>> _memo() async {
  try {
    final p = await SharedPreferences.getInstance();
    return List<Map<String, dynamic>>.from((jsonDecode(p.getString(_cle) ?? '[]') as List).map((e) => Map<String, dynamic>.from(e as Map)));
  } catch (_) {
    return [];
  }
}

Future<void> _garder(String id, String jeton) async {
  final p = await SharedPreferences.getInstance();
  final L = (await _memo()).where((x) => x['id'] != id).toList()..insert(0, {'id': id, 'jeton': jeton});
  await p.setString(_cle, jsonEncode(L.take(5).toList()));
}

String _eur(dynamic v) => '${((v is num ? v.toDouble() : double.tryParse('$v') ?? 0)).toStringAsFixed(2).replaceAll('.', ',')} €';
String _heure(String iso) {
  final d = DateTime.tryParse(iso)?.toLocal();
  return d == null ? '' : '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
}

Widget _dot({Color c = kV}) => Container(width: 9, height: 9, decoration: BoxDecoration(color: c, shape: BoxShape.circle, boxShadow: [BoxShadow(color: c.withValues(alpha: .35), spreadRadius: 3)]));

/// Carte de l'accueil : « Commande en live » avec « Fichiers » et « Photo »
class CarteCommandeLive extends StatefulWidget {
  const CarteCommandeLive({super.key});
  @override
  State<CarteCommandeLive> createState() => _CarteCommandeLiveState();
}

class _CarteCommandeLiveState extends State<CarteCommandeLive> {
  bool enLigne = true;
  String sous = '';   // maquette T : « jusqu'à 19 h » / « Réouverture lundi à 9 h »
  Map<String, dynamic>? enCours;
  @override
  void initState() {
    super.initState();
    Api.get('/api/chat/statut', silencieux: true).then((r) {
      if (mounted && r.ok) {
        setState(() {
          enLigne = r.m['enLigne'] == true;
          final j = r.m['jusqua'], o = r.m['reouverture'];
          sous = enLigne ? (j != null ? 'Réponse en quelques minutes jusqu’à $j' : '') : (o != null ? 'Réouverture $o' : '');
        });
      }
    });
    _memo().then((L) {
      if (mounted && L.isNotEmpty) setState(() => enCours = L.first);
    });
  }

  void _ouvrir(String mode) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => NouvelleCommandeLive(mode: mode)));

  @override
  Widget build(BuildContext context) {
    // Maquette 2.2-A : sur une ligne (badge + titre à gauche, Fichiers / Photo à droite)
    Widget bouton(IconData ic, String t, String mode) => GestureDetector(
          onTap: () => _ouvrir(mode),
          child: Container(
            height: 42,
            padding: const EdgeInsets.symmetric(horizontal: 9),
            decoration: BoxDecoration(color: kV, borderRadius: BorderRadius.circular(11)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(ic, size: 16, color: kN), const SizedBox(width: 4), Text(t, style: titre(13))]),
          ),
        );
    return Container(
      margin: const EdgeInsets.only(bottom: 16, right: 5),
      decoration: BoxDecoration(color: kN, borderRadius: BorderRadius.circular(16), boxShadow: const [BoxShadow(color: kV, offset: Offset(5, 5))]),
      padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: BoxDecoration(color: enLigne ? kV : const Color(0xFF2B302B), borderRadius: BorderRadius.circular(99)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Container(width: 7, height: 7, decoration: BoxDecoration(color: enLigne ? kN : const Color(0xFF9AA394), shape: BoxShape.circle)),
                  const SizedBox(width: 6),
                  Flexible(child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(enLigne ? 'Ouvert · en direct' : 'Fermé · préparé dès l’ouverture', maxLines: 1, style: texte(10.5, w: FontWeight.w700, c: enLigne ? kN : const Color(0xFFC8CFC5))))),
                ]),
              ),
              const SizedBox(height: 4),
              Text('Commande en live', style: titre(18, c: Colors.white), maxLines: 1, overflow: TextOverflow.ellipsis),
              if (sous.isNotEmpty) Text(sous, style: texte(11.5, c: const Color(0xFFB8C0B3)), maxLines: 2, overflow: TextOverflow.ellipsis),
            ]),
          ),
          const SizedBox(width: 6),
          bouton(Icons.attach_file, 'Fichiers', 'fichiers'),
          const SizedBox(width: 6),
          bouton(Icons.photo_camera_outlined, 'Photo', 'photo'),
        ]),
        if (enCours != null)
          GestureDetector(
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => SuiviCommandeLive('${enCours!['id']}', '${enCours!['jeton']}'))),
            child: Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Row(children: [
                _dot(),
                const SizedBox(width: 9),
                Expanded(child: Text('Suivre ma commande en live ${enCours!['id']}', style: texte(13.5, w: FontWeight.w700, c: Colors.white))),
                const Icon(Icons.chevron_right, color: kV),
              ]),
            ),
          ),
      ]),
    );
  }
}

class _Fic {
  final String chemin, nom;
  final int taille;
  _Fic(this.chemin, this.nom, this.taille);
  bool get image => RegExp(r'\.(jpe?g|png|webp)$', caseSensitive: false).hasMatch(nom);
}

/// Nouvelle demande : fichiers, explication, prénom et mail ou téléphone
class NouvelleCommandeLive extends StatefulWidget {
  final String mode;
  const NouvelleCommandeLive({super.key, this.mode = 'fichiers'});
  @override
  State<NouvelleCommandeLive> createState() => _NouvelleCommandeLiveState();
}

class _NouvelleCommandeLiveState extends State<NouvelleCommandeLive> {
  final fics = <_Fic>[];
  final msg = TextEditingController(), prenom = TextEditingController(), contact = TextEditingController();
  String erreur = '';
  bool envoi = false;
  final ouvertLe = DateTime.now();   // 3.6 : durée de remplissage envoyée au serveur (un robot envoie en moins d'une seconde)

  @override
  void initState() {
    super.initState();
    final p = etat.profil ?? {};
    prenom.text = '${p['prenom'] ?? ''}'.trim();
    contact.text = '${p['email'] ?? p['telephone'] ?? ''}'.trim();
    WidgetsBinding.instance.addPostFrameCallback((_) => widget.mode == 'photo' ? _photo() : _fichiers());
  }

  Future<void> _photo() async {
    final l = await scanner(context, pages: 5);
    for (var i = 0; i < l.length; i++) {
      await _ajouter(l[i], 'photo-${DateTime.now().millisecondsSinceEpoch}-${i + 1}.jpg');
    }
  }

  Future<void> _fichiers() async {
    final r = await FilePicker.platform.pickFiles(allowMultiple: true, type: FileType.custom, allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png', 'webp', 'doc', 'docx']);
    if (r == null) return;
    for (final f in r.files) {
      if (f.path != null) await _ajouter(f.path!, f.name);
    }
  }

  Future<void> _ajouter(String chemin, String nom) async {
    final t = await File(chemin).length();
    setState(() {
      erreur = '';
      if (fics.length >= 10) {
        erreur = '10 fichiers au maximum.';
      } else if (t > 100 * 1024 * 1024) {
        erreur = '« $nom » dépasse 100 Mo.';
      } else if (fics.fold<int>(0, (s, x) => s + x.taille) + t > 250 * 1024 * 1024) {
        erreur = '250 Mo au total au maximum.';
      } else {
        fics.add(_Fic(chemin, nom, t));
      }
    });
  }

  Future<void> _envoyer() async {
    final c = contact.text.trim();
    setState(() => erreur = prenom.text.trim().isEmpty
        ? 'Indiquez votre prénom.'
        : !RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$').hasMatch(c) && c.replaceAll(RegExp(r'\D'), '').length < 9
            ? 'Indiquez votre adresse e-mail ou votre téléphone.'
            : fics.isEmpty && msg.text.trim().length < 5
                ? 'Déposez au moins un fichier ou expliquez ce que vous voulez.'
                : '');
    if (erreur.isNotEmpty || envoi) return;
    setState(() => envoi = true);
    try {
      final rq = http.MultipartRequest('POST', Uri.parse('${Api.base}/api/live'));
      rq.headers.addAll({'Accept': 'application/json', ...Api.enteteCompte});
      rq.fields.addAll({'prenom': prenom.text.trim(), 'contact': c, 'message': msg.text.trim(), 'canal': 'appli', 'duree': '${DateTime.now().difference(ouvertLe).inMilliseconds}'});
      for (final f in fics) {
        rq.files.add(await http.MultipartFile.fromPath('fichiers', f.chemin, filename: f.nom));
      }
      final r = await http.Response.fromStream(await rq.send().timeout(const Duration(minutes: 10)));
      final j = jsonDecode(utf8.decode(r.bodyBytes));
      if (r.statusCode == 200 && j is Map && j['ok'] == true) {
        await _garder('${j['id']}', '${j['jeton']}');
        if (!mounted) return;
        Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => SuiviCommandeLive('${j['id']}', '${j['jeton']}')));
        return;
      }
      setState(() => erreur = j is Map && j['erreur'] != null ? '${j['erreur']}' : 'Envoi impossible : réessayez.');
    } catch (_) {
      setState(() => erreur = 'Pas de connexion à internet. Réessayez.');
    }
    if (mounted) setState(() => envoi = false);
  }

  InputDecoration _deco(String h) => InputDecoration(
        hintText: h,
        hintStyle: texte(14, c: const Color(0xFF8A918A)),
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFCFD6C8), width: 1.5)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: kN, width: 1.5)),
      );

  @override
  Widget build(BuildContext context) {
    Widget chip(String t) => GestureDetector(
          onTap: () => setState(() => msg.text = msg.text.trim().isEmpty ? t : '${msg.text.trim()} · $t'),
          child: Container(padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6), decoration: BoxDecoration(border: Border.all(color: kT, width: 1.5), borderRadius: BorderRadius.circular(99), color: Colors.white), child: Text('+ $t', style: texte(12.5, w: FontWeight.w600))),
        );
    return Scaffold(
      backgroundColor: const Color(0xFFF4F6F2),
      appBar: AppBar(backgroundColor: kN, foregroundColor: Colors.white, title: Text('Commande en live', style: titre(19, c: Colors.white))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text('Pas envie de tout configurer ?\nDéposez vos fichiers, on s’occupe du reste.', style: titre(19)),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(child: _gros(Icons.attach_file, 'Fichiers', _fichiers)),
          const SizedBox(width: 10),
          Expanded(child: _gros(Icons.photo_camera_outlined, 'Photo', _photo)),
        ]),
        const SizedBox(height: 4),
        Text('PDF, JPG, PNG, Word… · 10 fichiers · 250 Mo au total', style: texte(12, c: kG)),
        for (var i = 0; i < fics.length; i++)
          Container(
            margin: const EdgeInsets.only(top: 8),
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(color: Colors.white, border: Border.all(color: kT, width: 1.5), borderRadius: BorderRadius.circular(12)),
            child: Row(children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: fics[i].image
                    ? Image.file(File(fics[i].chemin), width: 40, height: 40, fit: BoxFit.cover, cacheWidth: 120)
                    : Container(width: 40, height: 40, color: kN, alignment: Alignment.center, child: Text(fics[i].nom.split('.').last.toUpperCase(), style: titre(10, c: kV))),
              ),
              const SizedBox(width: 10),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(fics[i].nom, style: texte(13, w: FontWeight.w700), maxLines: 1, overflow: TextOverflow.ellipsis), Text(_poids(fics[i].taille), style: texte(12, c: kG))])),
              IconButton(onPressed: () => setState(() => fics.removeAt(i)), icon: const Icon(Icons.close, color: Color(0xFFB3261E), size: 20), tooltip: 'Retirer'),
            ]),
          ),
        const SizedBox(height: 14),
        TextField(controller: msg, minLines: 4, maxLines: 8, style: texte(14.5), decoration: _deco('Expliquez ce que vous voulez, avec vos mots : produit, quantité, format, papier, date souhaitée…')),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, children: [chip('500 flyers A5'), chip('Affiche A3'), chip('Cartes de visite'), chip('Je ne sais pas encore')]),
        const SizedBox(height: 14),
        TextField(controller: prenom, style: texte(14.5), textCapitalization: TextCapitalization.words, decoration: _deco('Votre prénom *')),
        const SizedBox(height: 10),
        TextField(controller: contact, style: texte(14.5), keyboardType: TextInputType.emailAddress, decoration: _deco('Mail ou téléphone *')),
        if (erreur.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 10), child: Text(erreur, style: texte(13.5, w: FontWeight.w700, c: const Color(0xFFB3261E)))),
        const SizedBox(height: 16),
        GestureDetector(
          onTap: _envoyer,
          child: Container(
            height: 56,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: envoi ? kV.withValues(alpha: .5) : kV, borderRadius: BorderRadius.circular(14)),
            child: Text(envoi ? 'Envoi en cours…' : 'Envoyer ma demande à l’atelier →', style: titre(16.5)),
          ),
        ),
        const SizedBox(height: 8),
        Text('Gratuit et sans engagement : vous ne payez que si vous validez.', style: texte(12.5, c: kG)),
        const SizedBox(height: 30),
      ]),
    );
  }

  Widget _gros(IconData ic, String t, VoidCallback f) => GestureDetector(
        onTap: f,
        child: Container(
          height: 64,
          decoration: BoxDecoration(color: const Color(0xFFF6FFF0), border: Border.all(color: const Color(0xFF79C043), width: 2), borderRadius: BorderRadius.circular(14)),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [Icon(ic, color: kN), const SizedBox(width: 8), Text(t, style: titre(16))]),
        ),
      );
}

String _poids(int o) => o < 1048576 ? '${(o / 1024).round().clamp(1, 1023)} Ko' : '${(o / 1048576).toStringAsFixed(1).replaceAll('.', ',')} Mo';

/// Suivi en direct : ce que l'atelier prépare, ses questions, puis devis + BAT à valider d'un geste
class SuiviCommandeLive extends StatefulWidget {
  final String id, jeton;
  const SuiviCommandeLive(this.id, this.jeton, {super.key});
  @override
  State<SuiviCommandeLive> createState() => _SuiviCommandeLiveState();
}

class _SuiviCommandeLiveState extends State<SuiviCommandeLive> {
  Map<String, dynamic>? d;
  String erreur = '', paie = 'cb';
  bool batOk = false, occupe = false;
  Timer? t;
  final rep = TextEditingController();
  String get _q => '?j=${Uri.encodeQueryComponent(widget.jeton)}';
  String get _base => '/api/live/${Uri.encodeComponent(widget.id)}';

  @override
  void initState() {
    super.initState();
    _charger();
    t = Timer.periodic(const Duration(seconds: 3), (_) => _charger());
  }

  @override
  void dispose() {
    t?.cancel();
    super.dispose();
  }

  Future<void> _charger() async {
    final r = await Api.get('$_base$_q', silencieux: true);
    if (!mounted) return;
    if (r.ok) {
      setState(() => d = Map<String, dynamic>.from(r.m['demande'] as Map));
    } else if (d == null) {
      setState(() => erreur = r.erreur);
    }
  }

  Future<void> _poster(String u, Map<String, dynamic> corps) async {
    if (occupe) return;
    setState(() {
      occupe = true;
      erreur = '';
    });
    final r = await Api.post('$_base/$u$_q', corps);
    if (!mounted) return;
    setState(() {
      occupe = false;
      if (r.ok) {
        d = Map<String, dynamic>.from(r.m['demande'] as Map);
      } else {
        erreur = r.erreur;
      }
    });
    final url = '${r.m['url'] ?? ''}';
    if (r.ok && url.isNotEmpty) await launchUrl(Uri.parse(url.startsWith('http') ? url : '${Api.base}$url'), mode: LaunchMode.externalApplication);
  }

  void _ecrire([String? texte]) {
    final x = (texte ?? rep.text).trim();
    if (x.isEmpty) return;
    rep.clear();
    _poster('message', {'texte': x});
  }

  Future<void> _modifier() async {
    final c = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text('Demander une modification', style: titre(18)),
        content: TextField(controller: c, minLines: 3, maxLines: 6, autofocus: true, decoration: const InputDecoration(hintText: 'Que faut-il modifier ?')),
        actions: [TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Annuler')), TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Envoyer'))],
      ),
    );
    if (ok == true) _poster('decision', {'decision': 'modifier', 'texte': c.text});
  }

  String _fichierUrl(Map f, {bool mini = false}) => '${Api.base}$_base/fichier/${Uri.encodeComponent('${f['id']}')}$_q${mini ? '&mini=1' : ''}';

  @override
  Widget build(BuildContext context) {
    final x = d;
    final statut = '${x?['statut'] ?? ''}';
    final devis = statut == 'devis' || statut == 'valide';
    final enLigne = x?['atelierEnLigne'] == true;
    return Scaffold(
      backgroundColor: const Color(0xFFF4F6F2),
      appBar: AppBar(
        backgroundColor: kN,
        foregroundColor: Colors.white,
        toolbarHeight: 66,
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(statut == 'devis' ? 'Devis + BAT à valider' : 'Ma commande en live', style: titre(19, c: Colors.white)),
          const SizedBox(height: 3),
          if (x != null)
            statut == 'devis' && x['devis'] != null
                ? Text('${x['devis']['ref']} · ${_eur(x['devis']['total'])} TTC', style: texte(12.5, c: const Color(0xFFC8CFC5)))
                : Row(children: [
                    _dot(c: enLigne ? kV : const Color(0xFF9AA394)),
                    const SizedBox(width: 8),
                    Flexible(child: Text(statut == 'valide' ? 'Validée · merci !' : enLigne ? 'L’atelier prépare votre commande…' : 'L’atelier prépare dès que possible', style: texte(12.5, c: const Color(0xFFC8CFC5)), overflow: TextOverflow.ellipsis)),
                  ]),
        ]),
      ),
      body: x == null
          ? Center(child: Text(erreur.isEmpty ? 'Chargement…' : erreur, style: texte(14)))
          : devis
              ? _ecranDevis(x)
              : _ecranPrepa(x, enLigne),
    );
  }

  Widget _ligne(Map l, {bool nouvelle = false}) => Container(
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(color: nouvelle ? const Color(0xFFF6FFF0) : Colors.white, border: Border.all(color: nouvelle ? const Color(0xFF79C043) : kT, width: 1.5), borderRadius: BorderRadius.circular(12)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${l['nom']}', style: texte(14, w: FontWeight.w600)),
              if (nouvelle)
                Text('● vient d’être ajouté', style: texte(12, w: FontWeight.w700, c: const Color(0xFF2F7A06)))
              else if ('${l['detail'] ?? ''}'.isNotEmpty || (l['qte'] ?? 1) != 1)
                Text([if ((l['qte'] ?? 1) != 1) '${l['qte']} ex.', if ('${l['detail'] ?? ''}'.isNotEmpty) '${l['detail']}'].join(' · '), style: texte(12, c: kG)),
            ]),
          ),
          Text(_eur(l['total']), style: texte(14, w: FontWeight.w700)),
        ]),
      );

  Widget _bulle(Map m) {
    final moi = m['de'] != 'atelier';
    return Align(
      alignment: moi ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(top: 8),
        constraints: const BoxConstraints(maxWidth: 280),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(color: moi ? kN : Colors.white, border: moi ? null : Border.all(color: const Color(0xFFE1E7DC)), borderRadius: BorderRadius.circular(14)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${m['texte']}', style: texte(14, c: moi ? Colors.white : kN)),
          Text('${moi ? 'Vous' : 'Atelier'} · ${_heure('${m['le']}')}', style: texte(11, c: moi ? const Color(0xFFC8CFC5) : kG)),
        ]),
      ),
    );
  }

  Widget _saisie() => Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Row(children: [
          Expanded(
            child: TextField(
              controller: rep,
              onSubmitted: (_) => _ecrire(),
              style: texte(14),
              decoration: InputDecoration(hintText: 'Écrire à l’atelier…', isDense: true, filled: true, fillColor: Colors.white, contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12), border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFCFD6C8)))),
            ),
          ),
          const SizedBox(width: 8),
          IconButton.filled(onPressed: () => _ecrire(), style: IconButton.styleFrom(backgroundColor: kN, foregroundColor: kV), icon: const Icon(Icons.send), tooltip: 'Envoyer'),
        ]),
      );

  Widget _ecranPrepa(Map x, bool enLigne) {
    final lignes = (x['lignes'] as List? ?? []).cast<Map>();
    final msgs = (x['messages'] as List? ?? []).cast<Map>();
    final nFic = (x['fichiers'] as List? ?? []).length;
    final derniere = msgs.isNotEmpty && msgs.last['de'] == 'atelier';
    bool recente(Map l) => DateTime.now().difference(DateTime.tryParse('${l['ajouteLe']}') ?? DateTime(2000)).inSeconds < 30;
    return ListView(padding: const EdgeInsets.all(14), children: [
      Align(
        alignment: Alignment.centerRight,
        child: Container(
          constraints: const BoxConstraints(maxWidth: 300),
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
          decoration: BoxDecoration(color: kN, borderRadius: BorderRadius.circular(16)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${x['message'] ?? ''}'.isEmpty ? 'Mes fichiers' : '${x['message']}', style: texte(14, c: Colors.white), maxLines: 3, overflow: TextOverflow.ellipsis),
            Text('${nFic > 0 ? '📎 $nFic fichier${nFic > 1 ? 's' : ''} · ' : ''}${_heure('${x['creeLe']}')}', style: texte(11.5, c: const Color(0xFFC8CFC5))),
          ]),
        ),
      ),
      const SizedBox(height: 16),
      Text('Ce que l’atelier prépare', style: titre(16)),
      if (lignes.isEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(enLigne ? 'L’atelier ouvre votre demande : les produits arrivent ici.' : 'Votre demande est bien arrivée : vous êtes prévenu dès que l’atelier la prépare.', style: texte(13.5, c: kG))),
      for (final l in lignes) _ligne(l, nouvelle: recente(l)),
      if (lignes.isNotEmpty)
        Padding(padding: const EdgeInsets.only(top: 10), child: Row(children: [Text('Total en cours', style: texte(13.5, c: kG)), const Spacer(), Text(_eur(x['total']), style: titre(17))])),
      if (enLigne)
        Align(
          alignment: Alignment.centerLeft,
          child: Container(
            margin: const EdgeInsets.only(top: 10),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFE1E7DC))),
            child: Row(mainAxisSize: MainAxisSize.min, children: List.generate(3, (_) => Container(margin: const EdgeInsets.symmetric(horizontal: 2), width: 7, height: 7, decoration: const BoxDecoration(color: kG, shape: BoxShape.circle)))),
          ),
        ),
      for (final m in msgs) _bulle(m),
      if (derniere)
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Row(children: [
            for (final r in ['Oui', 'Non'])
              Expanded(child: Padding(padding: const EdgeInsets.only(right: 8), child: _pilule(r, () => _ecrire(r)))),
            Expanded(child: _pilule('Répondre…', () => FocusScope.of(context).requestFocus(_focus))),
          ]),
        ),
      Focus(focusNode: _focus, child: _saisie()),
      if (erreur.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(erreur, style: texte(13, w: FontWeight.w700, c: const Color(0xFFB3261E)))),
      const SizedBox(height: 30),
    ]);
  }

  final _focus = FocusNode();
  Widget _pilule(String t, VoidCallback f) => GestureDetector(
        onTap: f,
        child: Container(height: 46, alignment: Alignment.center, decoration: BoxDecoration(color: Colors.white, border: Border.all(color: kN, width: 1.5), borderRadius: BorderRadius.circular(14)), child: Text(t, style: titre(15))),
      );

  Widget _ecranDevis(Map x) {
    final valide = x['statut'] == 'valide';
    final bats = ((x['bat'] as List? ?? []).isNotEmpty ? x['bat'] as List : x['fichiers'] as List? ?? []).cast<Map>();
    final lignes = (x['lignes'] as List? ?? []).cast<Map>();
    final cmd = x['commande'] is Map ? x['commande'] as Map : null;
    final total = x['devis'] != null ? x['devis']['total'] : x['total'];
    return ListView(padding: const EdgeInsets.all(14), children: [
      Container(
        height: 230,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: const Color(0xFFE9ECE6), borderRadius: BorderRadius.circular(14)),
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: bats.length,
          separatorBuilder: (_, __) => const SizedBox(width: 10),
          itemBuilder: (_, i) {
            final f = bats[i];
            return GestureDetector(
              onTap: () => launchUrl(Uri.parse(_fichierUrl(f)), mode: LaunchMode.externalApplication),
              child: Container(
                width: 150,
                decoration: const BoxDecoration(color: Colors.white, boxShadow: [BoxShadow(color: Color(0x22000000), blurRadius: 14, offset: Offset(0, 5))]),
                child: f['mini'] == true
                    ? Image.network(_fichierUrl(f, mini: true), fit: BoxFit.contain, errorBuilder: (_, __, ___) => const Icon(Icons.image_outlined))
                    : Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Container(padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 11), decoration: BoxDecoration(color: kN, borderRadius: BorderRadius.circular(8)), child: Text('PDF', style: titre(12, c: kV))),
                        const SizedBox(height: 8),
                        Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: Text('${f['nom']}', textAlign: TextAlign.center, style: texte(11.5, w: FontWeight.w600), maxLines: 2, overflow: TextOverflow.ellipsis)),
                        Text([if ('${f['format'] ?? ''}'.isNotEmpty) '${f['format']}', if ((f['pages'] ?? 0) > 0) '${f['pages']} p.'].join(' · '), style: texte(11, c: kG)),
                        Text('toucher pour ouvrir', style: texte(10.5, c: kG)),
                      ]),
              ),
            );
          },
        ),
      ),
      const SizedBox(height: 4),
      for (final l in lignes) _ligne(l),
      Padding(padding: const EdgeInsets.only(top: 12), child: Row(children: [Text('Total', style: titre(22)), const Spacer(), Text(_eur(total), style: titre(22))])),
      if ('${x['delai'] ?? ''}'.isNotEmpty) Text('${x['delai']}'[0].toUpperCase() + '${x['delai']}'.substring(1), style: texte(13, c: kG)),
      if ('${x['mot'] ?? ''}'.isNotEmpty)
        Container(margin: const EdgeInsets.only(top: 10), padding: const EdgeInsets.all(11), decoration: BoxDecoration(color: kD, border: Border.all(color: const Color(0xFF79C043)), borderRadius: BorderRadius.circular(12)), child: Text('« ${x['mot']} »\nAtelier Mika', style: texte(13.5))),
      const SizedBox(height: 14),
      if (!valide) ...[
        GestureDetector(
          onTap: () => setState(() => batOk = !batOk),
          child: Row(children: [
            Container(width: 26, height: 26, decoration: BoxDecoration(color: batOk ? kN : Colors.white, border: Border.all(color: kN, width: 2), borderRadius: BorderRadius.circular(7)), child: batOk ? const Icon(Icons.check, size: 17, color: kV) : null),
            const SizedBox(width: 12),
            Expanded(child: Text('J’ai vérifié le BAT et j’accepte le devis de ${_eur(total)} TTC', style: texte(14.5, w: FontWeight.w600))),
          ]),
        ),
        const SizedBox(height: 12),
        Row(children: [
          for (final p in [['cb', 'Payer en ligne'], ['atelier', 'Payer au retrait'], if (x['pro'] == true) ['virement', 'Virement']])
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(right: 6),
                child: GestureDetector(
                  onTap: () => setState(() => paie = p[0]),
                  child: Container(height: 42, alignment: Alignment.center, decoration: BoxDecoration(color: paie == p[0] ? kN : Colors.white, border: Border.all(color: paie == p[0] ? kN : const Color(0xFFCFD6C8), width: 1.5), borderRadius: BorderRadius.circular(12)), child: Text(p[1], style: texte(12.5, w: FontWeight.w700, c: paie == p[0] ? kV : kN))),
                ),
              ),
            ),
        ]),
        const SizedBox(height: 12),
        GestureDetector(
          onTap: () => batOk ? _poster('decision', {'decision': 'valider', 'batOk': true, 'devisOk': true, 'paiement': paie}) : setState(() => erreur = 'Cochez « J’ai vérifié le BAT » pour valider.'),
          child: Container(height: 56, alignment: Alignment.center, decoration: BoxDecoration(color: batOk && !occupe ? kV : kV.withValues(alpha: .45), borderRadius: BorderRadius.circular(14)), child: Text(occupe ? 'Validation…' : 'Valider le devis et le BAT', style: titre(17))),
        ),
        const SizedBox(height: 10),
        GestureDetector(onTap: _modifier, child: Container(height: 50, alignment: Alignment.center, decoration: BoxDecoration(color: Colors.white, border: Border.all(color: kN, width: 1.5), borderRadius: BorderRadius.circular(14)), child: Text('Demander une modification', style: titre(15.5)))),
        Padding(padding: const EdgeInsets.only(top: 10), child: Text('Ensuite, la commande part en fabrication. Vous choisissez retrait, livraison ou point relais.', style: texte(12.5, c: kG))),
      ] else ...[
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: Colors.white, border: Border.all(color: kN, width: 2), borderRadius: BorderRadius.circular(16), boxShadow: const [BoxShadow(color: kV, offset: Offset(5, 5))]),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Merci ${x['prenom']} !', style: titre(19)),
            const SizedBox(height: 6),
            Text(cmd != null && cmd['paiementAttendu'] == true ? 'Devis et BAT validés. Votre commande part en fabrication dès le paiement.' : 'Devis et BAT validés : votre commande est en fabrication.', style: texte(14)),
            if (cmd != null && cmd['paiementAttendu'] == true && '${cmd['lienPaiement'] ?? ''}'.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: BoutonVert('Payer ${_eur(total)} en ligne', () { final u = '${cmd['lienPaiement']}'; launchUrl(Uri.parse(u.startsWith('http') ? u : '${Api.base}$u'), mode: LaunchMode.externalApplication); }),
              ),
            Padding(padding: const EdgeInsets.only(top: 10), child: Text('Vous recevez une notification pour choisir retrait, livraison ou point relais.', style: texte(12.5, c: kG))),
          ]),
        ),
      ],
      if (erreur.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 10), child: Text(erreur, style: texte(13, w: FontWeight.w700, c: const Color(0xFFB3261E)))),
      const SizedBox(height: 16),
      for (final m in (x['messages'] as List? ?? []).cast<Map>()) _bulle(m),
      _saisie(),
      const SizedBox(height: 30),
    ]);
  }
}
