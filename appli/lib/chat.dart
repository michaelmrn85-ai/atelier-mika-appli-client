import 'dart:typed_data';
import 'dart:async';
import 'dart:io';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:file_picker/file_picker.dart';
import 'scan.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'api.dart';
import 'etat.dart';
import 'theme.dart';
import 'commun.dart';
import 'horaires.dart';

/// Fenêtre du chat (maquette validée le 11/12/2026) : bouton rond flottant, la fenêtre s'ouvre au-dessus de l'écran,
/// un nouvel appui sur le bouton la referme. Pastille sur le bouton quand l'atelier a répondu et que la fenêtre est fermée.
class ChatFenetre extends ChangeNotifier {
  static final ChatFenetre i = ChatFenetre._();
  ChatFenetre._() {
    Timer.periodic(const Duration(seconds: 30), (_) => verifier());
    verifier();
  }
  bool ouvert = false;
  int nonLus = 0;
  void basculer() {
    ouvert = !ouvert;
    if (ouvert) nonLus = 0;
    notifyListeners();
  }

  void fermer() {
    if (!ouvert) return;
    ouvert = false;
    notifyListeners();
  }

  /// Fenêtre fermée : y a-t-il des réponses de l'atelier pas encore vues ?
  Future<void> verifier() async {
    if (ouvert) return;
    final p = await SharedPreferences.getInstance();
    final id = p.getString('chat_id') ?? '', jeton = p.getString('chat_jeton') ?? '';
    if (id.isEmpty) return;
    final r = await Api.get('/api/chat/$id', entetes: {'x-chat-jeton': jeton}, silencieux: true);
    if (!r.ok) return;
    final n = [for (final m in (r.m['messages'] as List? ?? [])) m].where((m) => m is Map && m['de'] != 'client').length;
    final vus = p.getInt('notif_chat_n') ?? 0;
    final nl = (n - vus).clamp(0, 99);
    if (nl != nonLus && !ouvert) {
      nonLus = nl;
      notifyListeners();
    }
  }
}

/// Chat avec l'atelier (heures de réponse réglées dans la Gestion)
class Chat extends StatefulWidget {
  const Chat({super.key});
  @override
  State<Chat> createState() => _ChatState();
}

class _ChatState extends State<Chat> {
  final DateTime _ouvertLe = DateTime.now(); // un message envoyé moins de 3 s après l'ouverture n'est pas d'une personne (robots de test)
  // Conversation réelle avec l'atelier (le même chat « Atelier Live » que le site : les réponses se font dans la Gestion)
  final msgs = <(String, bool, String?, String?)>[]; // texte, de moi ?, nom du fichier joint, identifiant du fichier
  final infos = <String, Map>{}; // fichier joint : type, taille, pages, format (maquette chat du 21/12/2026)
  final miniatures = <String, Uint8List>{};
  final _enCharge = <String>{};
  final c = TextEditingController();
  String id = '', jeton = '';
  Timer? minuteur;
  final defile = ScrollController();
  String vuLe = '', dernierClient = '';
  bool atelierEcrit = false, dernierDeMoi = false;
  DateTime _ecritLe = DateTime(2000);
  bool envoi = false;
  String? erreur;

  @override
  void initState() {
    super.initState();
    _reprendre();
    minuteur = Timer.periodic(const Duration(seconds: 3), (_) => _rafraichir());
    c.addListener(_ecrit);
  }

  @override
  void dispose() {
    minuteur?.cancel();
    defile.dispose();
    c.removeListener(_ecrit);
    super.dispose();
  }

  void _lire(Map conv) {
    final l = [
      for (final m in (conv['messages'] as List? ?? []))
        ((m as Map)['texte'].toString(), m['de'] == 'client', m['fichier'] is Map ? (m['fichier'] as Map)['nom'].toString() : null, m['fichier'] is Map ? (m['fichier'] as Map)['id'].toString() : null)
    ];
    for (final m in (conv['messages'] as List? ?? []).whereType<Map>()) {
      if (m['fichier'] is Map) infos['${(m['fichier'] as Map)['id']}'] = m['fichier'] as Map;
    }
    SharedPreferences.getInstance().then((p) => p.setInt('notif_chat_n', [for (final m in (conv['messages'] as List? ?? [])) m].where((m) => m is Map && m['de'] != 'client').length));   // messages déjà lus : pas de notification pour eux
    if (!mounted) return;
    final liste = (conv['messages'] as List? ?? []).whereType<Map>().toList();
    final nouveau = l.length != msgs.length;
    setState(() {
      msgs
        ..clear()
        ..addAll(l);
      vuLe = '${conv['vuAtelierLe'] ?? ''}';
      dernierDeMoi = liste.isNotEmpty && liste.last['de'] == 'client';
      dernierClient = dernierDeMoi ? '${liste.last['date'] ?? ''}' : '';
      atelierEcrit = conv['atelierEcrit'] == true;
    });
    if (nouveau || atelierEcrit) _enBas();
  }

  // Liste affichée à l'envers (le dernier message en bas, visible dès l'ouverture) : « en bas » = position 0
  void _enBas() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (defile.hasClients) defile.animateTo(0, duration: const Duration(milliseconds: 200), curve: Curves.easeOut);
      });

  // Trois petits points côté atelier : on le prévient que le client écrit (au plus une fois toutes les 3 s)
  void _ecrit() {
    if (id.isEmpty) return;
    final vide = c.text.trim().isEmpty;
    if (vide) {
      _ecritLe = DateTime(2000);
      Api.post('/api/chat/$id/ecrit', {'stop': true}, entetes: {'x-chat-jeton': jeton});
      return;
    }
    if (DateTime.now().difference(_ecritLe) < const Duration(seconds: 3)) return;
    _ecritLe = DateTime.now();
    Api.post('/api/chat/$id/ecrit', {}, entetes: {'x-chat-jeton': jeton});
  }

  String get _vuTexte {
    if (!dernierDeMoi || vuLe.isEmpty || dernierClient.isEmpty || vuLe.compareTo(dernierClient) < 0) return '';
    final d = DateTime.tryParse(vuLe)?.toLocal();
    return d == null ? 'Vu' : 'Vu à ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
  }

  Future<void> _reprendre() async {
    final p = await SharedPreferences.getInstance();
    id = p.getString('chat_id') ?? '';
    jeton = p.getString('chat_jeton') ?? '';
    if (id.isEmpty && Api.connecte) {
      final r = await Api.get('/api/chat/reprise/moi', silencieux: true);
      if (r.ok && r.m['id'] != null) {
        id = r.m['id'].toString();
        jeton = r.m['jeton'].toString();
        await p.setString('chat_id', id);
        await p.setString('chat_jeton', jeton);
      }
    }
    await _rafraichir();
  }

  Future<void> _rafraichir() async {
    if (id.isEmpty) return;
    final r = await Api.get('/api/chat/$id?vu=1', entetes: {'x-chat-jeton': jeton}, silencieux: true);
    if (r.ok) _lire(r.m);
  }

  Future<void> _ouvrirFichier(String fid, String nom) async {
    final r = await Api.get('/api/chat/$id/fichier/${Uri.encodeComponent(fid)}', entetes: {'x-chat-jeton': jeton}, silencieux: true);
    if (!mounted) return;
    if (!r.ok) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Le fichier n’est pas disponible pour le moment.')));
      return;
    }
    final f = File('${(await getTemporaryDirectory()).path}/${nom.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_')}');
    await f.writeAsBytes(r.octets);
    await OpenFilex.open(f.path);
  }

  // Le trombone ouvre un choix : prendre une photo, choisir dans la galerie ou choisir un fichier
  Future<void> _choixJoindre() async {
    if (envoi) return;
    Widget opt(IconData ic, String t, String st, String k) => InkWell(
          onTap: () => Navigator.pop(context, k),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 4),
            child: Row(children: [
              Container(width: 42, height: 42, decoration: BoxDecoration(color: kN, borderRadius: BorderRadius.circular(12)), child: Icon(ic, color: kV, size: 21)),
              const SizedBox(width: 14),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(t, style: texte(15, w: FontWeight.w700)), Text(st, style: texte(12, c: kG))])),
            ]),
          ),
        );
    final k = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Center(child: Container(width: 42, height: 5, decoration: BoxDecoration(color: const Color(0xFFD5DBD0), borderRadius: BorderRadius.circular(9)))),
            const SizedBox(height: 12),
            Text('Joindre un fichier', style: titre(17)),
            const SizedBox(height: 6),
            opt(Icons.photo_camera_outlined, 'Prendre une photo', 'Avec l’appareil photo', 'photo'),
            const Divider(height: 1, color: Color(0xFFEEF1EA)),
            opt(Icons.image_outlined, 'Choisir dans la galerie', 'Une image de ton téléphone', 'galerie'),
            const Divider(height: 1, color: Color(0xFFEEF1EA)),
            opt(Icons.description_outlined, 'Choisir un fichier', 'PDF, JPG, PNG · 25 Mo max', 'fichier'),
          ]),
        ),
      ),
    );
    if (k == null || !mounted) return;
    String? chemin, nom;
    if (k == 'photo') {
      final l = await scanner(context, pages: 1);
      if (l.isEmpty) return;
      chemin = l.first;
      nom = 'photo-${DateTime.now().millisecondsSinceEpoch}.jpg';
    } else {
      final r = await FilePicker.platform.pickFiles(type: k == 'galerie' ? FileType.image : FileType.custom, allowedExtensions: k == 'galerie' ? null : ['pdf', 'jpg', 'jpeg', 'png', 'webp']);
      if (r == null || r.files.isEmpty || r.files.first.path == null) return;
      chemin = r.files.first.path!;
      nom = r.files.first.name;
    }
    if (!RegExp(r'\.(pdf|jpe?g|png|webp)$', caseSensitive: false).hasMatch(nom)) {
      if (mounted) setState(() => erreur = 'Ce fichier n’est pas accepté : JPG, PNG, WEBP ou PDF uniquement.');
      return;
    }
    if (await File(chemin).length() > 25 * 1024 * 1024) {
      if (mounted) setState(() => erreur = 'Fichier trop lourd : 25 Mo au maximum.');
      return;
    }
    await _joindre(chemin, nom);
  }

  Future<void> _joindre(String chemin, String nomFichier) async {
    if (envoi) return;
    setState(() {
      envoi = true;
      erreur = null;
    });
    final p = await SharedPreferences.getInstance();
    if (id.isEmpty) {
      // pas encore de conversation : on l'ouvre avec un premier message, puis on joint le fichier
      final pr = etat.profil;
      final nom = pr != null ? (pr['prenom'] ?? pr['nom'] ?? '').toString() : (p.getString('visiteur_nom') ?? '');
      final contact = pr != null ? '${etat.emailCommande} ${etat.telCommande}'.trim() : '${p.getString('visiteur_email') ?? ''} ${p.getString('visiteur_tel') ?? ''}'.trim();
      final o = await Api.post('/api/chat', {'nom': nom.isEmpty ? 'Client de l’appli' : nom, 'contact': contact, 'message': 'Bonjour, je vous envoie un fichier.', 'motif': 'fichiers', 'page': 'Appli Android'});
      if (o.ok && o.m['id'] != null) {
        id = o.m['id'].toString();
        jeton = o.m['jeton'].toString();
        await p.setString('chat_id', id);
        await p.setString('chat_jeton', jeton);
      } else {
        if (mounted) setState(() {
          envoi = false;
          erreur = o.erreur;
        });
        return;
      }
    }
    final u = await Api.envoyer('/api/chat/$id/fichier', {'message': c.text.trim()}, chemin, nomFichier, champ: 'fichier', entetes: {'x-chat-jeton': jeton});
    if (!mounted) return;
    if (u.ok) {
      c.clear();
      _lire(u.m);
    } else {
      erreur = u.erreur;
    }
    setState(() => envoi = false);
  }

  Future<void> _envoyer() async {
    final t = c.text.trim();
    if (t.isEmpty || envoi) return;
    if (id.isEmpty && DateTime.now().difference(_ouvertLe) < const Duration(seconds: 3)) return;
    setState(() {
      envoi = true;
      erreur = null;
    });
    final p = await SharedPreferences.getInstance();
    Rep r;
    if (id.isEmpty) {
      final pr = etat.profil;
      final nom = pr != null ? (pr['prenom'] ?? pr['nom'] ?? '').toString() : (p.getString('visiteur_nom') ?? '');
      final contact = pr != null ? '${etat.emailCommande} ${etat.telCommande}'.trim() : '${p.getString('visiteur_email') ?? ''} ${p.getString('visiteur_tel') ?? ''}'.trim();
      r = await Api.post('/api/chat', {'nom': nom.isEmpty ? 'Client de l’appli' : nom, 'contact': contact, 'message': t, 'motif': 'autre', 'page': 'Appli Android'});
      if (r.ok && r.m['id'] != null) {
        id = r.m['id'].toString();
        jeton = r.m['jeton'].toString();
        await p.setString('chat_id', id);
        await p.setString('chat_jeton', jeton);
      }
    } else {
      r = await Api.post('/api/chat/$id/message', {'message': t}, entetes: {'x-chat-jeton': jeton});
    }
    if (!mounted) return;
    if (r.ok) {
      c.clear();
      final conv = r.m['conversation'] is Map ? r.m['conversation'] as Map : r.m;
      _lire(conv);
    } else {
      erreur = r.erreur;
    }
    setState(() => envoi = false);
  }

  Widget _trombone(Color couleur) => Icon(Icons.attach_file, size: 16, color: couleur);

  bool _estImage(String? fid) => fid != null && RegExp(r'\.(jpe?g|png|webp)$', caseSensitive: false).hasMatch(fid);
  String _poids(num o) => o >= 1048576 ? '${(o / 1048576).toStringAsFixed(1).replaceAll('.', ',')} Mo' : '${(o / 1024).round().clamp(1, 1023)} Ko';
  Future<void> _chargerMiniature(String fid) async {
    if (_enCharge.contains(fid) || miniatures.containsKey(fid)) return;
    _enCharge.add(fid);
    final r = await Api.get('/api/chat/$id/fichier/${Uri.encodeComponent(fid)}', entetes: {'x-chat-jeton': jeton}, silencieux: true);
    _enCharge.remove(fid);
    if (r.ok && r.octets.isNotEmpty && mounted) setState(() => miniatures[fid] = Uint8List.fromList(r.octets));
  }

  // Image : miniature (touche pour l'ouvrir) ; PDF : étiquette avec format, pages et poids
  Widget _piece((String, bool, String?, String?) m) {
    final fid = m.$4, moi = m.$2;
    if (_estImage(fid)) {
      final b = miniatures[fid];
      if (b == null) _chargerMiniature(fid!);
      return GestureDetector(
        onTap: () => _ouvrirFichier(fid!, m.$3!),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: Container(
            width: 180, height: 120, color: moi ? const Color(0x26FFFFFF) : const Color(0xFFF1F3EF),
            child: b == null ? Center(child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: moi ? kV : kN))) : Image.memory(b, fit: BoxFit.cover),
          ),
        ),
      );
    }
    final i = infos[fid] ?? const {};
    final det = [if ('${i['format'] ?? ''}'.isNotEmpty) '${i['format']}', if (i['pages'] is num) '${i['pages']} page${(i['pages'] as num) > 1 ? 's' : ''}', if (i['taille'] is num) _poids(i['taille'] as num)].join(' · ');
    return InkWell(
      onTap: fid == null ? null : () => _ouvrirFichier(fid, m.$3!),
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
        decoration: BoxDecoration(color: moi ? const Color(0x1AFFFFFF) : const Color(0xFFF4F6F2), borderRadius: BorderRadius.circular(10)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Container(padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 6), decoration: BoxDecoration(color: kV, borderRadius: BorderRadius.circular(6)), child: Text(RegExp(r'\.pdf$', caseSensitive: false).hasMatch(m.$3!) ? 'PDF' : 'FIC', style: titre(10, c: kN))),
          const SizedBox(width: 10),
          Flexible(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text(m.$3!, style: texte(13, c: moi ? Colors.white : kN, w: FontWeight.w700), overflow: TextOverflow.ellipsis),
              if (det.isNotEmpty) Text(det, style: texte(11.5, c: moi ? const Color(0xB3FFFFFF) : kG)),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _bulle(BuildContext context, (String, bool, String?, String?) m) => Align(
        alignment: m.$2 ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          margin: const EdgeInsets.only(bottom: 8),
          constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.68),
          padding: const EdgeInsets.fromLTRB(12, 9, 12, 9),
          decoration: BoxDecoration(
              color: m.$2 ? kN : Colors.white,
              borderRadius: BorderRadius.only(
                  topLeft: const Radius.circular(16), topRight: const Radius.circular(16), bottomLeft: Radius.circular(m.$2 ? 16 : 5), bottomRight: Radius.circular(m.$2 ? 5 : 16)),
              border: m.$2 ? null : Border.all(color: const Color(0xFFE3E8DF), width: 1.5)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (m.$3 != null) _piece(m),
            if (m.$1.isNotEmpty) Padding(padding: EdgeInsets.only(top: m.$3 != null ? 6 : 0), child: Text(m.$1, style: texte(13.5, c: m.$2 ? Colors.white : kN).copyWith(height: 1.4))),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final vu = _vuTexte;
    // éléments du fil, du plus récent au plus ancien (liste à l'envers)
    final fil = <Widget>[
      if (atelierEcrit) ...[
        Padding(padding: const EdgeInsets.only(left: 4, bottom: 6), child: Text('L’atelier écrit…', style: texte(11.5, c: kG))),
        const Align(alignment: Alignment.centerLeft, child: TroisPoints()),
      ],
      if (vu.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
            const Icon(Icons.done_all, size: 15, color: Color(0xFF2F7A06)),
            const SizedBox(width: 3),
            Text(vu, style: texte(11.5, c: const Color(0xFF2F7A06), w: FontWeight.w700)),
          ]),
        ),
      for (final m in msgs.reversed) _bulle(context, m),
      if (msgs.isEmpty)
        Align(
            alignment: Alignment.centerLeft,
            child: Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.fromLTRB(12, 9, 12, 9),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFE3E8DF), width: 1.5)),
                child: Text(noel() ? 'Bonjour et joyeuses fêtes ! Comment pouvons-nous vous aider ?' : 'Bonjour, comment pouvons-nous vous aider ?', style: texte(13.5).copyWith(height: 1.4)))),
    ];
    return Material(
      color: Colors.white,
      elevation: 12,
      shadowColor: const Color(0x55000000),
      borderRadius: BorderRadius.circular(22),
      clipBehavior: Clip.antiAlias,
      child: Column(children: [
        Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Color(0xFFEEF1EA)))),
          child: Row(children: [
            Container(width: 38, height: 38, alignment: Alignment.center, decoration: const BoxDecoration(color: kN, shape: BoxShape.circle), child: Padding(padding: const EdgeInsets.all(8), child: SvgPicture.asset('assets/logo/m-blanc-vert.svg', fit: BoxFit.contain))),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Atelier Mika', style: titre(16)),
                Row(children: [
                  Container(width: 8, height: 8, decoration: BoxDecoration(color: Horaires.i.chatOuvert ? kV : const Color(0xFFD97706), shape: BoxShape.circle, border: Border.all(color: Horaires.i.chatOuvert ? const Color(0xFF2F7A06) : const Color(0xFF92400E)))),
                  const SizedBox(width: 5),
                  Flexible(
                      child: Text(Horaires.i.chatOuvert ? 'En ligne · répond en quelques minutes' : 'Fermé pour le moment · réponse dès l’ouverture',
                          maxLines: 1, overflow: TextOverflow.ellipsis, style: texte(12, c: Horaires.i.chatOuvert ? const Color(0xFF2F7A06) : const Color(0xFF92400E), w: FontWeight.w700))),
                ]),
              ]),
            ),
          ]),
        ),
        Expanded(
          child: ColoredBox(
            color: const Color(0xFFFAFBF8),
            child: ListView(reverse: true, controller: defile, padding: const EdgeInsets.fromLTRB(12, 12, 12, 4), children: fil),
          ),
        ),
        if (erreur != null) Padding(padding: const EdgeInsets.fromLTRB(12, 4, 12, 0), child: Text(erreur!, style: texte(12.5, c: const Color(0xFFB3261E), w: FontWeight.w700))),
        Container(
          padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
          decoration: const BoxDecoration(border: Border(top: BorderSide(color: Color(0xFFEEF1EA)))),
          child: Row(children: [
            GestureDetector(
              onTap: _choixJoindre,
              child: Container(width: 40, height: 40, alignment: Alignment.center, decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: kN, width: 1.5)), child: _trombone(kN)),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Container(
                height: 42,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(border: Border.all(color: const Color(0xFFDFE4DA), width: 1.5), borderRadius: BorderRadius.circular(21)),
                child: TextField(
                  controller: c,
                  onSubmitted: (_) => _envoyer(),
                  style: texte(14),
                  decoration: InputDecoration(border: InputBorder.none, isDense: true, contentPadding: const EdgeInsets.symmetric(vertical: 12), hintText: 'Votre message…', hintStyle: texte(14, c: kG)),
                ),
              ),
            ),
            const SizedBox(width: 8),
            GestureDetector(
              onTap: _envoyer,
              child: Container(
                  width: 40,
                  height: 40,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(color: kV, shape: BoxShape.circle),
                  child: envoi ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: kN)) : const Icon(Icons.send_rounded, size: 18, color: kN)),
            ),
          ]),
        ),
      ]),
    );
  }
}

/// Trois petits points qui rebondissent (l'autre est en train d'écrire)
class TroisPoints extends StatefulWidget {
  const TroisPoints({super.key});
  @override
  State<TroisPoints> createState() => _TroisPointsState();
}

class _TroisPointsState extends State<TroisPoints> with SingleTickerProviderStateMixin {
  late final AnimationController a = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200))..repeat();

  @override
  void dispose() {
    a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 4),
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: const BorderRadius.only(topLeft: Radius.circular(16), topRight: Radius.circular(16), bottomRight: Radius.circular(16), bottomLeft: Radius.circular(5)),
            border: Border.all(color: const Color(0xFFE3E8DF), width: 1.5)),
        child: AnimatedBuilder(
          animation: a,
          builder: (_, __) => Row(mainAxisSize: MainAxisSize.min, children: [
            for (var k = 0; k < 3; k++) ...[
              if (k > 0) const SizedBox(width: 5),
              Builder(builder: (_) {
                final t = ((a.value - k * 0.13) % 1.0);
                final h = t < 0.3 ? (t / 0.3) : t < 0.6 ? (1 - (t - 0.3) / 0.3) : 0.0;
                return Transform.translate(
                  offset: Offset(0, -5 * h),
                  child: Container(width: 7, height: 7, decoration: BoxDecoration(color: kG.withOpacity(0.55 + 0.45 * h), shape: BoxShape.circle)),
                );
              }),
            ],
          ]),
        ),
      );
}
