import 'dart:io';
import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'api.dart';
import 'theme.dart';
import 'commun.dart';
import 'etat.dart';

/// Version 3 (maquettes validées le 10/12/2026) : Mes devis (fenêtre du bas), Mes BAT et Mes factures.
/// Les documents viennent de tous les circuits du serveur (caisse, devis manuels, documents V2, factures auto) : le client voit tout au même endroit.

const kRougeTxt = Color(0xFFC62828);

String eurosDe(dynamic v) => '${(centimes(v) / 100).toStringAsFixed(2).replaceAll('.', ',')} €';

String dateFr(dynamic d) {
  final s = '${d ?? ''}';
  if (s.length >= 10 && s[4] == '-') return '${s.substring(8, 10)}/${s.substring(5, 7)}/${s.substring(0, 4)}';
  return s;
}

/// Un document de l'historique : référence, date, montant, statut et chemin de son PDF sur le serveur
class Doc {
  final String ref, date, statut, pdf;
  final dynamic total;
  final bool avoir;
  const Doc(this.ref, this.date, this.total, this.statut, this.pdf, {this.avoir = false});
}

Future<void> ouvrirPdf(BuildContext context, String chemin, String nom) async {
  final r = await Api.get(chemin);
  if (!context.mounted) return;
  if (!r.ok) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(r.statut == 0 ? r.erreur : 'PDF indisponible pour le moment.')));
    return;
  }
  final f = File('${(await getTemporaryDirectory()).path}/${nom.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_')}.pdf');
  await f.writeAsBytes(r.octets);
  await OpenFilex.open(f.path);
}

/// Pastille de statut (Accepté, Refusé, Payée, À régler, Avoir…)
Widget pastille(String t) {
  final l = t.toLowerCase();
  final vert = l.startsWith('accept') || l.startsWith('pay') || l.startsWith('valid') || l.startsWith('confirm');
  final jaune = l.contains('régler') || l.contains('attente') || l.contains('brouillon');
  final gris = l.startsWith('expir') || l.startsWith('avoir') || l.startsWith('annul');
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
    decoration: BoxDecoration(
      color: vert ? kD : jaune ? const Color(0xFFFFF4C2) : gris ? const Color(0xFFECEFEA) : Colors.white,
      borderRadius: BorderRadius.circular(99),
      border: (!vert && !jaune && !gris) ? Border.all(color: kN, width: 1.2) : null,
    ),
    child: Text(t, style: texte(11.5, c: vert ? const Color(0xFF2F7A06) : jaune ? const Color(0xFF7A5B00) : kN, w: FontWeight.w700)),
  );
}

/// Bouton « ↓ PDF » des historiques
class BoutonPdf extends StatefulWidget {
  final String chemin, nom;
  const BoutonPdf(this.chemin, this.nom, {super.key});
  @override
  State<BoutonPdf> createState() => _BoutonPdfState();
}

class _BoutonPdfState extends State<BoutonPdf> {
  bool occupe = false;
  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: occupe || widget.chemin.isEmpty
            ? null
            : () async {
                setState(() => occupe = true);
                await ouvrirPdf(context, widget.chemin, widget.nom);
                if (mounted) setState(() => occupe = false);
              },
        child: Container(
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10), border: Border.all(color: kN, width: 1.5)),
          child: occupe
              ? const Center(child: SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: kN)))
              : Row(mainAxisSize: MainAxisSize.min, children: [const Icon(Icons.download, size: 15), const SizedBox(width: 4), Text('PDF', style: texte(12.5, w: FontWeight.w800))]),
        ),
      );
}

/// Ligne d'historique : « REF · montant », date et pastille, bouton PDF
Widget ligneDoc(Doc d, {bool fond = false}) => Container(
      color: fond ? const Color(0xFFF7F8F6) : Colors.white,
      padding: const EdgeInsets.fromLTRB(14, 11, 12, 11),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${d.ref} · ${d.avoir ? '-' : ''}${eurosDe(d.total).replaceFirst('-', '')}', style: titre(15)),
            const SizedBox(height: 3),
            Row(children: [Text(dateFr(d.date), style: texte(12.5, c: kG)), if (d.statut.isNotEmpty) ...[const SizedBox(width: 8), pastille(d.statut)]]),
          ]),
        ),
        if (d.pdf.isNotEmpty) BoutonPdf(d.pdf, d.ref),
      ]),
    );

Widget cadreListe(List<Widget> l) => Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: kT, width: 1.5)),
      child: Column(children: [
        for (var i = 0; i < l.length; i++) ...[if (i > 0) const Divider(height: 1, color: kT), l[i]],
      ]),
    );

// ---------------------------------------------------------------- compteurs du Compte (badges)

class Compteurs extends ChangeNotifier {
  static final Compteurs i = Compteurs._();
  Compteurs._();
  int devis = 0, bats = 0;
  Future<void> charger() async {
    if (!Api.connecte) return;
    final d = await Api.get('/api/compte/devis/a-valider');
    if (d.ok && d.m['devis'] is List) devis = (d.m['devis'] as List).length;
    final b = await Api.get('/api/bat-v2/mes');
    if (b.ok && b.m['bats'] is List) bats = (b.m['bats'] as List).where((x) => x is Map && x['bat'] is Map && x['bat']['statut'] == 'attente').length;
    notifyListeners();
  }
}

// ---------------------------------------------------------------- Mes devis (fenêtre du bas)

Future<void> ouvrirMesDevis(BuildContext context) => showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => const FractionallySizedBox(heightFactor: 0.9, child: MesDevis()),
    ).then((_) => Compteurs.i.charger());

class MesDevis extends StatefulWidget {
  const MesDevis({super.key});
  @override
  State<MesDevis> createState() => _MesDevisState();
}

class _MesDevisState extends State<MesDevis> {
  List<Map> attente = [];
  List<Doc> histo = [];
  bool charge = false;
  String? occupe, erreur;
  final refuse = <String>{};

  @override
  void initState() {
    super.initState();
    _charger();
  }

  String _statut(String s) => switch (s) {
        'valide' || 'Accepté' => 'Accepté',
        'refuse' || 'Refusé' => 'Refusé',
        'expire' => 'Expiré',
        'attente' => 'En attente',
        _ => s.startsWith('En attente') ? 'En attente' : s,
      };

  Future<void> _charger() async {
    final a = await Api.get('/api/compte/devis/a-valider');
    final v2 = await Api.get('/api/compte/v2/devis');
    final dm = await Api.get('/api/compte/devis');
    await etat.charger();
    if (!mounted) return;
    final h = <Doc>[];
    for (final d in (v2.ok && v2.m['devis'] is List ? v2.m['devis'] as List : const [])) {
      if (d is Map && d['statut'] != 'attente') h.add(Doc('${d['ref'] ?? ''}', '${d['date'] ?? ''}', (d['totaux'] is Map) ? d['totaux']['ttc'] : 0, _statut('${d['statut']}'), '/api/compte/v2/factures/${d['id']}/pdf'));
    }
    for (final d in (dm.ok && dm.m['devis'] is List ? dm.m['devis'] as List : const [])) {
      if (d is Map && d['statut'] != 'attente') h.add(Doc('${d['ref'] ?? ''}', '${d['date'] ?? ''}', (d['totaux'] is Map) ? d['totaux']['ttc'] : 0, _statut('${d['statut']}'), ''));
    }
    for (final d in etat.devis) {
      h.add(Doc('${d['ref'] ?? d['num']}', '${d['date'] ?? ''}', d['total'], _statut('${d['statut'] ?? ''}'), '/api/compte/pdf/devis/${d['num']}'));
    }
    h.sort((x, y) => y.date.compareTo(x.date));
    setState(() {
      attente = [for (final d in (a.ok && a.m['devis'] is List ? a.m['devis'] as List : const [])) if (d is Map) d];
      histo = h;
      charge = true;
    });
  }

  Future<void> _decider(Map d, String dec) async {
    setState(() { occupe = '${d['id']}'; erreur = null; });
    final r = await Api.post('/api/compte/devis/${d['id']}/decision', {'decision': dec, 'source': 'appli'});
    if (!mounted) return;
    setState(() => occupe = null);
    if (!r.ok) {
      setState(() => erreur = r.erreur);
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(dec == 'valide' ? 'Devis accepté : nous préparons votre commande.' : 'Devis refusé : c’est noté.')));
    await _charger();
  }

  Widget _aValider(Map d) {
    final T = (d['totaux'] is Map) ? d['totaux'] as Map : {};
    final lignes = (d['lignes'] is List) ? List.from(d['lignes'] as List) : [];
    final id = '${d['id']}', v2 = id.startsWith('dv');
    final resume = lignes.isEmpty ? '' : lignes.map((l) => '${l['designation'] ?? ''}${(l['qte'] ?? 1) != 1 ? ' · ${l['qte']} ex.' : ''}').join('\n');
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: kT, width: 1.5)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          color: kD,
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [Expanded(child: Text('${d['ref'] ?? ''}', style: titre(18))), Text(dateFr(d['date']), style: texte(12.5, c: kG))]),
            if (resume.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text(resume, style: texte(14))),
            if ((d['valableJusqu'] ?? '').toString().isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text('Valable jusqu’au ${dateFr(d['valableJusqu'])}', style: texte(12.5, c: kG))),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
          child: Column(children: [
            Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Expanded(
                child: v2
                    ? GestureDetector(
                        onTap: () => ouvrirPdf(context, '/api/compte/v2/factures/$id/pdf', '${d['ref'] ?? 'devis'}'),
                        child: Row(children: [
                          const Icon(Icons.description_outlined, size: 16, color: Color(0xFF2F7A06)),
                          const SizedBox(width: 6),
                          Text('Voir le devis (PDF)', style: texte(14, c: const Color(0xFF2F7A06), w: FontWeight.w700).copyWith(decoration: TextDecoration.underline)),
                        ]),
                      )
                    : const SizedBox.shrink(),
              ),
              Column(crossAxisAlignment: CrossAxisAlignment.end, children: [Text('Total TTC', style: texte(12, c: kG)), Text(eurosDe(T['ttc']), style: titre(22))]),
            ]),
            const SizedBox(height: 12),
            if (occupe == id)
              const SizedBox(height: 52, child: Center(child: CircularProgressIndicator(color: kN)))
            else
              Row(children: [
                Expanded(child: BoutonContour('Refuser', () => _decider(d, 'refuse'), noir: true)),
                const SizedBox(width: 10),
                Expanded(flex: 2, child: BoutonVert('Accepter le devis', () => _decider(d, 'valide'))),
              ]),
          ]),
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) => Column(children: [
        const SizedBox(height: 10),
        Container(width: 40, height: 4, decoration: BoxDecoration(color: kT, borderRadius: BorderRadius.circular(2))),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 8, 4),
          child: Row(children: [const Expanded(child: TitreSection('Mes devis', s: 22)), IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close))]),
        ),
        Expanded(
          child: !charge
              ? const Center(child: CircularProgressIndicator(color: kN))
              : ListView(padding: const EdgeInsets.fromLTRB(18, 6, 18, 24), children: [
                  const TitreSection('À valider', s: 17),
                  const SizedBox(height: 10),
                  if (attente.isEmpty) Padding(padding: const EdgeInsets.only(bottom: 12), child: Text('Aucun devis à valider pour le moment.', style: texte(14, c: kG))),
                  for (final d in attente) _aValider(d),
                  if (erreur != null) Padding(padding: const EdgeInsets.only(bottom: 10), child: Text(erreur!, style: texte(13, c: kRougeTxt, w: FontWeight.w700))),
                  const SizedBox(height: 8),
                  const TitreSection('Historique', s: 17),
                  const SizedBox(height: 10),
                  if (histo.isEmpty) Text('Vos devis passés s’afficheront ici.', style: texte(14, c: kG)) else cadreListe([for (final (i, d) in histo.indexed) ligneDoc(d, fond: i.isOdd)]),
                ]),
        ),
      ]);
}

// ---------------------------------------------------------------- Mes BAT

class MesBat extends StatefulWidget {
  const MesBat({super.key});
  @override
  State<MesBat> createState() => _MesBatState();
}

class _MesBatState extends State<MesBat> {
  List<Map> bats = [];
  bool charge = false;
  String? occupe, erreur, refusId;
  final texteRefus = TextEditingController();
  final apercus = <String, File>{};

  @override
  void initState() {
    super.initState();
    _charger();
  }

  Future<void> _charger() async {
    final r = await Api.get('/api/bat-v2/mes');
    if (!mounted) return;
    setState(() {
      bats = [for (final x in (r.ok && r.m['bats'] is List ? r.m['bats'] as List : const [])) if (x is Map && x['bat'] is Map) x];
      charge = true;
    });
    final premier = bats.where((x) => x['bat']['statut'] == 'attente' && x['bat']['fichier'] == true).firstOrNull;
    if (premier != null) _apercu(premier);
    Compteurs.i.charger();
  }

  /// Aperçu image du BAT (PNG ou JPG) ; un PDF s'ouvre avec « Voir en grand »
  Future<void> _apercu(Map x) async {
    final nom = '${x['bat']['nomFichier'] ?? ''}'.toLowerCase();
    if (!(nom.endsWith('.png') || nom.endsWith('.jpg') || nom.endsWith('.jpeg'))) return;
    final r = await Api.get('/api/bat-v2/${Uri.encodeComponent('${x['id']}')}/fichier');
    if (!r.ok || !mounted) return;
    final f = File('${(await getTemporaryDirectory()).path}/bat-${'${x['id']}'.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_')}.${nom.split('.').last}');
    await f.writeAsBytes(r.octets);
    if (mounted) setState(() => apercus['${x['id']}'] = f);
  }

  Future<void> _voir(Map x) async {
    final nom = '${x['bat']['nomFichier'] ?? 'bat'}'.replaceAll(RegExp(r'\.[a-z0-9]+$', caseSensitive: false), '');
    final r = await Api.get('/api/bat-v2/${Uri.encodeComponent('${x['id']}')}/fichier');
    if (!mounted) return;
    if (!r.ok) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Le BAT n’est pas disponible pour le moment.')));
      return;
    }
    final ext = '${x['bat']['nomFichier'] ?? 'bat.pdf'}'.split('.').last;
    final f = File('${(await getTemporaryDirectory()).path}/${nom.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_')}.$ext');
    await f.writeAsBytes(r.octets);
    await OpenFilex.open(f.path);
  }

  Future<void> _decider(Map x, bool accepte) async {
    final id = '${x['id']}';
    if (!accepte && refusId != id) {
      setState(() { refusId = id; erreur = null; });
      return;
    }
    setState(() { occupe = id; erreur = null; });
    final r = await Api.post('/api/bat-v2/decision', {'id': id, 'decision': accepte ? 'accepte' : 'refuse', 'texte': texteRefus.text.trim()});
    if (!mounted) return;
    setState(() => occupe = null);
    if (!r.ok) {
      setState(() => erreur = r.erreur);
      return;
    }
    texteRefus.clear();
    refusId = null;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(accepte ? 'BAT accepté : nous lançons l’impression.' : 'Corrections envoyées à l’atelier.')));
    await etat.charger();
    await _charger();
  }

  String _titre(Map x) => '${x['titre'] ?? 'Votre commande'}';
  String _ref(Map x) => 'BAT n°${x['bat']['n'] ?? 1} · ${x['commande'] ?? ''}';

  Widget _grand(Map x) {
    final id = '${x['id']}', b = x['bat'] as Map, ap = apercus[id];
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: kT, width: 1.5)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          height: 150,
          color: const Color(0xFFF2F4F0),
          child: Stack(children: [
            Center(
              child: ap != null
                  ? Padding(padding: const EdgeInsets.all(12), child: Image.file(ap, fit: BoxFit.contain))
                  : Container(
                      width: 92,
                      height: 122,
                      decoration: BoxDecoration(color: Colors.white, boxShadow: const [BoxShadow(color: Color(0x22000000), blurRadius: 8, offset: Offset(0, 2))], borderRadius: BorderRadius.circular(3)),
                      child: const Icon(Icons.picture_as_pdf_outlined, size: 34, color: kG),
                    ),
            ),
            if (b['fichier'] == true)
              Positioned(
                right: 10,
                bottom: 10,
                child: GestureDetector(
                  onTap: () => _voir(x),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10), border: Border.all(color: kT)),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [const Icon(Icons.open_in_full, size: 14), const SizedBox(width: 6), Text('Voir en grand', style: texte(12.5, w: FontWeight.w700))]),
                  ),
                ),
              ),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [Expanded(child: Text(_ref(x), style: titre(17))), Text(dateFr(b['envoye']), style: texte(12.5, c: kG))]),
            Text(_titre(x), style: texte(14)),
            if ('${b['commentaire'] ?? ''}'.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text('Message de l’atelier : ${b['commentaire']}', style: texte(13, c: kG))),
            const SizedBox(height: 12),
            if (refusId == id) ...[
              TextField(controller: texteRefus, maxLines: 3, style: texte(14.5), decoration: InputDecoration(hintText: 'Dites-nous ce qu’il faut corriger', border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)))),
              const SizedBox(height: 10),
            ],
            if (erreur != null && (occupe == null)) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(erreur!, style: texte(13, c: kRougeTxt, w: FontWeight.w700))),
            if (occupe == id)
              const SizedBox(height: 52, child: Center(child: CircularProgressIndicator(color: kN)))
            else
              Row(children: [
                Expanded(child: BoutonContour(refusId == id ? 'Envoyer' : 'Refuser', () => _decider(x, false), noir: true)),
                const SizedBox(width: 10),
                Expanded(flex: 2, child: BoutonVert('Accepter le BAT', () => _decider(x, true))),
              ]),
            const SizedBox(height: 8),
            Text('Si vous refusez, une case s’ouvre pour dire à l’atelier quoi corriger.', style: texte(12.5, c: kG)),
          ]),
        ),
      ]),
    );
  }

  Widget _petit(Map x) => Container(
        margin: const EdgeInsets.only(top: 12),
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: kT, width: 1.5)),
        child: Row(children: [
          Container(width: 40, height: 50, decoration: BoxDecoration(color: const Color(0xFFF2F4F0), borderRadius: BorderRadius.circular(4)), child: const Icon(Icons.image_outlined, color: kG, size: 20)),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(_ref(x), style: titre(15)), Text(_titre(x), style: texte(13, c: kG))])),
          GestureDetector(
            onTap: () {
              setState(() => bats = [x, ...bats.where((y) => y != x)]);
              _apercu(x);
            },
            child: Container(height: 38, padding: const EdgeInsets.symmetric(horizontal: 14), alignment: Alignment.center, decoration: BoxDecoration(color: kV, borderRadius: BorderRadius.circular(10)), child: Text('Vérifier', style: titre(14))),
          ),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final att = bats.where((x) => x['bat']['statut'] == 'attente').toList();
    final fini = bats.where((x) => x['bat']['statut'] != 'attente').toList();
    return Scaffold(
      body: Column(children: [
        const EnteteM('Mes BAT', 'À valider avant impression'),
        Expanded(
          child: !charge
              ? const Center(child: CircularProgressIndicator(color: kN))
              : RefreshIndicator(
                  onRefresh: _charger,
                  child: ListView(padding: const EdgeInsets.fromLTRB(18, 16, 18, 24), children: [
                    Text('Vérifiez l’aperçu avant impression. Rien n’est imprimé sans votre accord.', style: texte(14, c: kG)),
                    const SizedBox(height: 14),
                    TitreSection('À valider (${att.length})', s: 17),
                    const SizedBox(height: 10),
                    if (att.isEmpty) Text('Aucun BAT à valider pour le moment.', style: texte(14, c: kG)),
                    if (att.isNotEmpty) _grand(att.first),
                    for (final x in att.skip(1)) _petit(x),
                    const SizedBox(height: 20),
                    const TitreSection('Historique', s: 17),
                    const SizedBox(height: 10),
                    if (fini.isEmpty)
                      Text('Vos BAT validés ou refusés s’afficheront ici.', style: texte(14, c: kG))
                    else
                      cadreListe([
                        for (final (i, x) in fini.indexed)
                          GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: x['bat']['fichier'] == true ? () => _voir(x) : null,
                            child: Container(
                              color: i.isOdd ? const Color(0xFFF7F8F6) : Colors.white,
                              padding: const EdgeInsets.fromLTRB(14, 11, 12, 11),
                              child: Row(children: [
                                Expanded(
                                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                    Text('${_titre(x)} · BAT n°${x['bat']['n'] ?? 1}', style: titre(15)),
                                    const SizedBox(height: 3),
                                    Row(children: [
                                      Text('${dateFr(x['bat']['envoye'])} · ${x['commande'] ?? ''}', style: texte(12.5, c: kG)),
                                      const SizedBox(width: 8),
                                      pastille(x['bat']['statut'] == 'accepte' ? 'Accepté' : 'Refusé'),
                                    ]),
                                  ]),
                                ),
                                const Icon(Icons.chevron_right, color: kG),
                              ]),
                            ),
                          ),
                      ]),
                  ]),
                ),
        ),
      ]),
    );
  }
}

// ---------------------------------------------------------------- Mes factures

class MesFactures extends StatefulWidget {
  const MesFactures({super.key});
  @override
  State<MesFactures> createState() => _MesFacturesState();
}

class _MesFacturesState extends State<MesFactures> {
  List<Doc> docs = [];
  bool charge = false;
  String filtre = 'Toutes';

  @override
  void initState() {
    super.initState();
    _charger();
  }

  Future<void> _charger() async {
    await etat.charger();
    final v2 = await Api.get('/api/compte/v2/factures');
    final auto = await Api.get('/api/compte/factures');
    if (!mounted) return;
    final L = <Doc>[];
    String st(Map f) => f['statut'] == 'annulee' ? 'Annulée' : (centimes(f['reste']) <= 0 ? 'Payée' : 'À régler');
    for (final f in (v2.ok && v2.m['factures'] is List ? v2.m['factures'] as List : const [])) {
      if (f is! Map) continue;
      final av = f['type'] == 'avoir';
      L.add(Doc('${f['ref'] ?? ''}', '${f['date'] ?? ''}', f['ttc'], av ? 'Avoir' : st(f), '/api/compte/v2/factures/${f['id']}/pdf', avoir: av));
    }
    for (final f in (auto.ok && auto.m['factures'] is List ? auto.m['factures'] as List : const [])) {
      if (f is Map) L.add(Doc('${f['ref'] ?? ''}', '${f['date'] ?? ''}', f['ttc'], st(f), '/api/compte/facture-auto/${Uri.encodeComponent('${f['cle']}')}/pdf'));
    }
    for (final f in etat.factures) {
      final s = '${f['statut'] ?? ''}';
      L.add(Doc('${f['ref'] ?? f['num']}', '${f['date'] ?? ''}', f['total'], s.toLowerCase().startsWith('pay') ? 'Payée' : (s.isEmpty ? '' : 'À régler'), '/api/compte/pdf/facture/${f['num']}'));
    }
    L.sort((a, b) => b.date.compareTo(a.date));
    setState(() {
      docs = L;
      charge = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final annees = {for (final d in docs) if (d.date.length >= 4) d.date.substring(0, 4)}.toList()..sort((a, b) => b.compareTo(a));
    final filtres = ['Toutes', ...annees, if (docs.any((d) => d.avoir)) 'Avoirs'];
    final liste = docs.where((d) => filtre == 'Toutes' || (filtre == 'Avoirs' ? d.avoir : d.date.startsWith(filtre))).toList();
    return Scaffold(
      body: Column(children: [
        const EnteteM('Mes factures', 'Historique en PDF'),
        Expanded(
          child: !charge
              ? const Center(child: CircularProgressIndicator(color: kN))
              : RefreshIndicator(
                  onRefresh: _charger,
                  child: ListView(padding: const EdgeInsets.fromLTRB(18, 16, 18, 24), children: [
                    Text('Toutes vos factures en PDF, à ouvrir, enregistrer ou partager.', style: texte(14, c: kG)),
                    const SizedBox(height: 14),
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      for (final f in filtres)
                        GestureDetector(
                          onTap: () => setState(() => filtre = f),
                          child: Container(
                            height: 38,
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            decoration: BoxDecoration(color: f == filtre ? kN : Colors.white, borderRadius: BorderRadius.circular(99), border: f == filtre ? null : Border.all(color: kT, width: 1.5)),
                            child: Center(widthFactor: 1, child: Text(f, style: texte(13.5, c: f == filtre ? kV : kN, w: FontWeight.w700))),
                          ),
                        ),
                    ]),
                    const SizedBox(height: 14),
                    if (liste.isEmpty)
                      Text('Aucune facture pour le moment.', style: texte(14, c: kG))
                    else
                      Container(
                        clipBehavior: Clip.antiAlias,
                        decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: kT, width: 1.5)),
                        child: Column(children: [
                          Container(
                            color: kN,
                            padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                            child: Row(children: [Expanded(child: Text('Facture', style: texte(13, c: Colors.white, w: FontWeight.w700))), Text('PDF', style: texte(13, c: Colors.white, w: FontWeight.w700))]),
                          ),
                          for (final (i, d) in liste.indexed) ...[if (i > 0) const Divider(height: 1, color: kT), ligneDoc(d, fond: i.isOdd)],
                        ]),
                      ),
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                      decoration: BoxDecoration(color: kD, borderRadius: BorderRadius.circular(14)),
                      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Transform(transform: Matrix4.skewX(-0.25), child: Container(width: 4, height: 18, color: kV)),
                        const SizedBox(width: 10),
                        Expanded(child: Text('Le PDF s’ouvre dans l’appli : vous pouvez l’enregistrer ou l’envoyer (e-mail, comptable…).', style: texte(13.5))),
                      ]),
                    ),
                  ]),
                ),
        ),
      ]),
    );
  }
}
