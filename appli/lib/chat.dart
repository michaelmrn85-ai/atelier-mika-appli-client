import 'dart:async';
import 'dart:io';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'api.dart';
import 'etat.dart';
import 'theme.dart';
import 'commun.dart';
import 'horaires.dart';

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
  final c = TextEditingController();
  String id = '', jeton = '';
  Timer? minuteur;
  bool envoi = false;
  String? erreur;

  @override
  void initState() {
    super.initState();
    _reprendre();
    minuteur = Timer.periodic(const Duration(seconds: 6), (_) => _rafraichir());
  }

  @override
  void dispose() {
    minuteur?.cancel();
    super.dispose();
  }

  void _lire(Map conv) {
    final l = [
      for (final m in (conv['messages'] as List? ?? []))
        ((m as Map)['texte'].toString(), m['de'] == 'client', m['fichier'] is Map ? (m['fichier'] as Map)['nom'].toString() : null, m['fichier'] is Map ? (m['fichier'] as Map)['id'].toString() : null)
    ];
    SharedPreferences.getInstance().then((p) => p.setInt('notif_chat_n', [for (final m in (conv['messages'] as List? ?? [])) m].where((m) => m is Map && m['de'] != 'client').length));   // messages déjà lus : pas de notification pour eux
    if (!mounted) return;
    setState(() {
      msgs
        ..clear()
        ..addAll(l);
    });
  }

  Future<void> _reprendre() async {
    final p = await SharedPreferences.getInstance();
    id = p.getString('chat_id') ?? '';
    jeton = p.getString('chat_jeton') ?? '';
    if (id.isEmpty && Api.connecte) {
      final r = await Api.get('/api/chat/reprise/moi');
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
    final r = await Api.get('/api/chat/$id?vu=1', entetes: {'x-chat-jeton': jeton});
    if (r.ok) _lire(r.m);
  }

  Future<void> _ouvrirFichier(String fid, String nom) async {
    final r = await Api.get('/api/chat/$id/fichier/${Uri.encodeComponent(fid)}', entetes: {'x-chat-jeton': jeton});
    if (!mounted) return;
    if (!r.ok) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Le fichier n’est pas disponible pour le moment.')));
      return;
    }
    final f = File('${(await getTemporaryDirectory()).path}/${nom.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_')}');
    await f.writeAsBytes(r.octets);
    await OpenFilex.open(f.path);
  }

  Future<void> _joindre() async {
    if (envoi) return;
    final r = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png', 'webp']);
    if (r == null || r.files.isEmpty || r.files.first.path == null) return;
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
    final u = await Api.envoyer('/api/chat/$id/fichier', {'message': c.text.trim()}, r.files.first.path, r.files.first.name, champ: 'fichier', entetes: {'x-chat-jeton': jeton});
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

  @override
  Widget build(BuildContext context) => ColoredBox(
        color: const Color(0xFFF4F6F2),
        child: Column(children: [
          Container(
            width: double.infinity,
            padding: EdgeInsets.fromLTRB(18, 16 + MediaQuery.of(context).padding.top, 18, 16),
            decoration: const BoxDecoration(color: kN, border: Border(bottom: BorderSide(color: kV, width: 5))),
            child: Row(children: [
              Container(
                width: 34,
                height: 34,
                alignment: Alignment.center,
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(9), border: Border.all(color: Colors.white, width: 2)),
                child: Text.rich(TextSpan(children: [TextSpan(text: 'M', style: titre(20, c: Colors.white)), TextSpan(text: '.', style: titre(20, c: kV))])),
              ),
              const SizedBox(width: 12),
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Messages', style: titre(18, c: Colors.white)),
                Text('Atelier Mika', style: texte(12, c: const Color(0xFFC9D2C4), w: FontWeight.w500)),
              ]),
            ]),
          ),
          Expanded(
            child: ListView(padding: const EdgeInsets.all(16), children: [
              Container(
                padding: const EdgeInsets.fromLTRB(12, 9, 12, 9),
                decoration: BoxDecoration(color: Horaires.i.chatOuvert ? kD : const Color(0xFFFEF3C7), borderRadius: BorderRadius.circular(12)),
                child: Row(children: [
                  Container(width: 9, height: 9, decoration: BoxDecoration(color: Horaires.i.chatOuvert ? const Color(0xFF2F9E0A) : const Color(0xFFD97706), borderRadius: BorderRadius.circular(5))),
                  const SizedBox(width: 8),
                  Expanded(
                      child: Text(Horaires.i.chatOuvert ? 'L’atelier vous répond tous les jours ${Horaires.i.texteChat}.' : 'Le chat est fermé pour le moment. Écrivez-nous : nous vous répondons dès ${Horaires.i.texteChat.replaceFirst('de ', '').split(' à ').first}.',
                          style: texte(12.5, c: Horaires.i.chatOuvert ? const Color(0xFF2D3A28) : const Color(0xFF92400E)))),
                ]),
              ),
              espace(12),
              if (msgs.isEmpty)
                Align(
                    alignment: Alignment.centerLeft,
                    child: Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        constraints: const BoxConstraints(maxWidth: 330),
                        padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFDFE4DB), width: 1.5)),
                        child: Text(noel() ? 'Bonjour et joyeuses fêtes ! Comment pouvons-nous vous aider ?' : 'Bonjour, comment pouvons-nous vous aider ?', style: texte(14).copyWith(height: 1.45)))),
              if (erreur != null) Padding(padding: const EdgeInsets.only(bottom: 10), child: Text(erreur!, style: texte(13, c: const Color(0xFFB3261E), w: FontWeight.w700))),
              for (final m in msgs)
                Align(
                  alignment: m.$2 ? Alignment.centerRight : Alignment.centerLeft,
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.85),
                    padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                    decoration: BoxDecoration(
                        color: m.$2 ? kN : Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: m.$2 ? null : Border.all(color: const Color(0xFFDFE4DB), width: 1.5)),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      if (m.$1.isNotEmpty) Text(m.$1, style: texte(14, c: m.$2 ? Colors.white : kN).copyWith(height: 1.45)),
                      if (m.$3 != null)
                        InkWell(
                          onTap: m.$4 == null ? null : () => _ouvrirFichier(m.$4!, m.$3!),
                          child: Container(
                            margin: EdgeInsets.only(top: m.$1.isNotEmpty ? 6 : 0),
                            padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                            decoration: BoxDecoration(color: m.$2 ? const Color(0x26FFFFFF) : const Color(0xFFF1FAEA), borderRadius: BorderRadius.circular(10)),
                            child: Row(mainAxisSize: MainAxisSize.min, children: [
                              _trombone(m.$2 ? Colors.white : kN),
                              const SizedBox(width: 8),
                              Flexible(child: Text(m.$3!, style: texte(13, c: m.$2 ? Colors.white : kN, w: FontWeight.w600), overflow: TextOverflow.ellipsis)),
                            ]),
                          ),
                        ),
                    ]),
                  ),
                ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: Row(children: [
              GestureDetector(
                onTap: _joindre,
                child: Container(
                    width: 44,
                    height: 44,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: kN, width: 1.5)),
                    child: _trombone(kN)),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Container(
                  height: 44,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(color: Colors.white, border: Border.all(color: const Color(0xFFCFD6C8), width: 1.5), borderRadius: BorderRadius.circular(12)),
                  child: TextField(
                    controller: c,
                    onSubmitted: (_) => _envoyer(),
                    style: texte(14),
                    decoration: InputDecoration(border: InputBorder.none, isDense: true, contentPadding: const EdgeInsets.symmetric(vertical: 13), hintText: 'Votre message…', hintStyle: texte(14, c: kG)),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              GestureDetector(
                onTap: _envoyer,
                child: Container(
                    height: 44,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: kV, borderRadius: BorderRadius.circular(12)),
                    child: Text('Envoyer', style: texte(14, w: FontWeight.w800))),
              ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 2, 16, 8),
            child: Text('Vos messages sont conservés 12 mois (données personnelles).', textAlign: TextAlign.center, style: texte(11, c: kG)),
          ),
        ]),
      );
}
