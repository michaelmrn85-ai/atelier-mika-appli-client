import 'dart:io';
import 'package:cunning_document_scanner/cunning_document_scanner.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'api.dart';
import 'deposer.dart';
import 'etat.dart';
import 'shell.dart';
import 'theme.dart';

/// Scanner de l'appli (maquette validée le 11/12/2026) : bords repérés automatiquement, page redressée et éclaircie (outil du téléphone)
Future<List<String>> scanner(BuildContext context, {int pages = 10}) async {
  try {
    final r = await CunningDocumentScanner.getPictures(noOfPages: pages, isGalleryImportAllowed: true);
    return r ?? <String>[];
  } catch (_) {
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Le scanner n’a pas pu s’ouvrir. Vérifiez l’autorisation de la caméra.')));
    return <String>[];
  }
}

Future<File> _pdf(List<String> pages) async {
  final doc = pw.Document();
  for (final p in pages) {
    final img = pw.MemoryImage(await File(p).readAsBytes());
    doc.addPage(pw.Page(pageFormat: PdfPageFormat.a4, margin: pw.EdgeInsets.zero, build: (_) => pw.Center(child: pw.Image(img, fit: pw.BoxFit.contain))));
  }
  final dir = await getApplicationDocumentsDirectory();
  final f = File('${dir.path}/scan-${DateTime.now().millisecondsSinceEpoch}.pdf');
  await f.writeAsBytes(await doc.save());
  return f;
}

class ScanDoc extends StatefulWidget {
  const ScanDoc({super.key});
  @override
  State<ScanDoc> createState() => _ScanDocState();
}

class _ScanDocState extends State<ScanDoc> {
  List<String> pages = [];
  bool occupe = false;

  Future<void> _scan() async {
    final r = await scanner(context);
    if (r.isNotEmpty && mounted) setState(() => pages = [...pages, ...r]);
  }

  Future<void> _enregistrer({bool imprimer = false}) async {
    if (pages.isEmpty || occupe) return;
    setState(() => occupe = true);
    try {
      final f = await _pdf(pages);
      if (!mounted) return;
      if (imprimer) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('PDF enregistré (${f.path.split('/').last}) : choisissez-le dans vos fichiers.')));
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => const Deposer()));
      } else {
        await OpenFilex.open(f.path);
      }
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Impossible de créer le PDF.')));
    }
    if (mounted) setState(() => occupe = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const Haut(titreTxt: 'Scanner un document', retour: true, panier: false),
        // le menu du bas reste visible pendant le scan (retour de Michaël, 25/12/2026)
        bottomNavigationBar: barreOnglets(context, -2),
        body: ListView(padding: const EdgeInsets.all(18), children: [
          if (pages.isEmpty)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 34, horizontal: 16),
              alignment: Alignment.center,
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: kT, width: 2)),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.document_scanner_outlined, size: 40),
                const SizedBox(height: 10),
                Text('Aucune page scannée', style: titre(16)),
                const SizedBox(height: 4),
                Text('Placez le document sur une table : les bords sont repérés, la page est redressée et éclaircie. Vos pages deviennent un seul PDF.', textAlign: TextAlign.center, style: texte(13, c: kG)),
              ]),
            )
          else ...[
            Wrap(spacing: 10, runSpacing: 10, alignment: WrapAlignment.center, children: [
              for (var i = 0; i < pages.length; i++)
                Stack(children: [
                  Container(
                      decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: kT, width: 2)),
                      child: ClipRRect(borderRadius: BorderRadius.circular(10), child: Image.file(File(pages[i]), width: 100, height: 134, fit: BoxFit.cover))),
                  Positioned(
                      top: 4,
                      right: 4,
                      child: GestureDetector(
                          onTap: () => setState(() => pages.removeAt(i)),
                          child: Container(decoration: const BoxDecoration(color: kN, shape: BoxShape.circle), padding: const EdgeInsets.all(3), child: const Icon(Icons.close, size: 14, color: Colors.white)))),
                ]),
            ]),
            const SizedBox(height: 14),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: kT, width: 2)),
              child: Column(children: [
                Text('${pages.length} page${pages.length > 1 ? 's' : ''} scannée${pages.length > 1 ? 's' : ''}', style: titre(15)),
                Text('Ajoutez-en d’autres ou terminez', style: texte(12.5, c: kG)),
              ]),
            ),
          ],
          const SizedBox(height: 18),
          BoutonVert(pages.isEmpty ? 'Scanner une page' : 'Ajouter une page', _scan),
          if (pages.isNotEmpty) ...[
            const SizedBox(height: 10),
            BoutonContour('Imprimer à l’atelier (${pages.length} p.)', () => _enregistrer(imprimer: true), noir: true),
            const SizedBox(height: 10),
            BoutonContour('Enregistrer en PDF', _enregistrer),
          ],
        ]),
      );
}

/// Boîte aux lettres du Père Noël (saison seulement) : la liste est scannée avec le même outil et arrive dans la Gestion
bool boiteOuverte() => false; // retirée le 22/12/2026 à la demande de Michaël (la boîte est fermée)

class LettrePereNoel extends StatefulWidget {
  const LettrePereNoel({super.key});
  @override
  State<LettrePereNoel> createState() => _LettrePereNoelState();
}

class _LettrePereNoelState extends State<LettrePereNoel> {
  final prenom = TextEditingController(), contact = TextEditingController();
  List<String> pages = [];
  bool occupe = false, adulte = false, envoyee = false, charge = true;
  String erreur = '';
  Map droit = {};

  @override
  void initState() {
    super.initState();
    final p = etat.profil;
    contact.text = '${p?['email'] ?? p?['telephone'] ?? ''}';
    _droit();
  }

  /// Le serveur dit si le client est identifié et s'il a commandé le Kit du Père Noël (et combien de lettres il a déjà déposées)
  Future<void> _droit() async {
    final r = await Api.get('/api/pere-noel/droit');
    if (!mounted) return;
    setState(() {
      droit = r.ok ? r.m : {};
      charge = false;
    });
  }

  void _autreLettre() => setState(() {
        prenom.clear();
        pages = [];
        adulte = false;
        envoyee = false;
        erreur = '';
      });

  Widget _blocage(String titreTxt, String texteTxt, String bouton, VoidCallback f) => Center(
      child: Padding(
          padding: const EdgeInsets.all(26),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(width: 70, height: 70, decoration: const BoxDecoration(color: kD, shape: BoxShape.circle), child: const Icon(Icons.mail_outline, size: 34)),
            const SizedBox(height: 16),
            Text(titreTxt, style: titre(22), textAlign: TextAlign.center),
            const SizedBox(height: 8),
            Text(texteTxt, textAlign: TextAlign.center, style: texte(15, c: kG)),
            const SizedBox(height: 20),
            SizedBox(width: 260, child: BoutonVert(bouton, f)),
          ])));

  Future<void> _poster() async {
    if (prenom.text.trim().isEmpty) return setState(() => erreur = 'Indiquez le prénom de l’enfant.');
    if (pages.isEmpty) return setState(() => erreur = 'Scannez d’abord la liste.');
    if (contact.text.trim().isEmpty) return setState(() => erreur = 'Indiquez un téléphone ou un e-mail d’adulte.');
    if (!adulte) return setState(() => erreur = 'Un adulte doit cocher la case pour envoyer la liste.');
    setState(() {
      occupe = true;
      erreur = '';
    });
    try {
      final f = await _pdf(pages);
      final r = await http.post(Uri.parse('${Api.base}/api/pere-noel'), headers: {
        ...Api.enteteCompte,
        'Content-Type': 'application/pdf',
        'X-Prenom': Uri.encodeComponent(prenom.text.trim()),
        'X-Contact': Uri.encodeComponent(contact.text.trim()),
        'X-Adulte': '1',
      }, body: await f.readAsBytes()).timeout(const Duration(seconds: 40));
      if (r.statusCode >= 200 && r.statusCode < 300) {
        if (mounted) {
          setState(() {
            envoyee = true;
            droit = {...droit, 'deposees': ((droit['deposees'] is num ? droit['deposees'] as num : 0) + 1).toInt()};
          });
        }
      } else {
        if (mounted) {
          setState(() => erreur = r.statusCode == 401
              ? 'Connectez-vous à votre compte pour envoyer la lettre au Père Noël.'
              : r.statusCode == 403 && !r.body.contains('fermée')
                  ? 'La lettre au Père Noël est réservée aux clients qui ont commandé le Kit du Père Noël.'
                  : r.statusCode == 429 && r.body.contains('maximum') ? 'Vous avez déjà déposé toutes les lettres permises avec ce compte.'
                  : r.body.contains('fermée') ? 'La boîte aux lettres est fermée : la dernière liste était attendue le 22 décembre.' : 'L’envoi n’a pas abouti. Réessayez.');
        }
      }
    } catch (_) {
      if (mounted) setState(() => erreur = 'Pas de connexion. Réessayez.');
    }
    if (mounted) setState(() => occupe = false);
  }

  Widget _champ(String label, TextEditingController c, {String? aide}) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: titre(14)),
          const SizedBox(height: 6),
          TextField(
            controller: c,
            decoration: InputDecoration(
              hintText: aide,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: kT, width: 1.5)),
              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: kT, width: 1.5)),
              focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: kN, width: 1.5)),
            ),
          ),
        ]),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const Haut(titreTxt: 'Lettre au Père Noël', retour: true, panier: false),
        body: charge
            ? const Center(child: CircularProgressIndicator(color: kN))
            : droit['connecte'] != true
                ? _blocage('Connectez-vous', 'La lettre au Père Noël s’envoie depuis votre compte, une fois le Kit du Père Noël commandé.', 'Me connecter', () {
                    Navigator.of(context).pop();
                    etat.aller(4);
                  })
                : droit['kit'] != true
                    ? _blocage('Le Kit du Père Noël d’abord', 'La boîte aux lettres est réservée aux clients qui ont commandé le Kit du Père Noël. Votre compte n’en a pas encore de payé ou de confirmé.', 'Voir les produits de Noël', () {
                        Navigator.of(context).pop();
                        etat.famille = 'saison';
                        etat.aller(1);
                      })
                    : envoyee
            ? Center(
                child: Padding(
                    padding: const EdgeInsets.all(26),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Container(width: 70, height: 70, decoration: const BoxDecoration(color: kV, shape: BoxShape.circle), child: const Icon(Icons.check, size: 38)),
                      const SizedBox(height: 16),
                      Text('Lettre postée !', style: titre(24)),
                      const SizedBox(height: 8),
                      Text('Le Père Noël a bien reçu la liste de ${prenom.text.trim()}.', textAlign: TextAlign.center, style: texte(15, c: kG)),
                      const SizedBox(height: 20),
                      SizedBox(width: 260, child: BoutonVert('Lettre d’un autre enfant', _autreLettre)),
                      const SizedBox(height: 10),
                      SizedBox(width: 260, child: BoutonContour('Fermer', () => Navigator.of(context).pop(), noir: true)),
                    ])))
            : ListView(padding: const EdgeInsets.all(18), children: [
                Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(color: kD, borderRadius: BorderRadius.circular(16)),
                    child: Text('Envoie la liste de ton enfant au Père Noël. Vous pouvez poster plusieurs lettres (${droit['deposees'] ?? 0} sur ${droit['max'] ?? 5} déjà postées).', style: texte(14, w: FontWeight.w600))),
                const SizedBox(height: 16),
                _champ('Prénom de l’enfant', prenom),
                _champ('Téléphone ou e-mail d’un adulte', contact),
                Text('Sa liste', style: titre(14)),
                const SizedBox(height: 6),
                BoutonContour(pages.isEmpty ? 'Scanner la liste' : '${pages.length} page(s) · scanner à nouveau', () async {
                  final r = await scanner(context, pages: 3);
                  if (r.isNotEmpty && mounted) setState(() => pages = r);
                }, noir: true),
                const SizedBox(height: 12),
                CheckboxListTile(
                    value: adulte,
                    onChanged: (v) => setState(() => adulte = v ?? false),
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    activeColor: kN,
                    title: Text('Je suis un adulte et j’envoie cette liste avec l’enfant.', style: texte(13.5))),
                if (erreur.isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: 10), child: Text(erreur, style: texte(13.5, c: const Color(0xFFB42318), w: FontWeight.w700))),
                BoutonVert(occupe ? 'Envoi…' : 'Poster la lettre', occupe ? () {} : _poster),
              ]),
      );
}
