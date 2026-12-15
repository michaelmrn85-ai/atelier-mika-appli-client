import 'dart:io';
import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';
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
  final dynamic total, paye, reste;
  final bool avoir;
  /// Suivi Chorus Pro (factures des administrations), tel que le serveur l'envoie ; null sinon
  final Map? chorus;
  const Doc(this.ref, this.date, this.total, this.statut, this.pdf, {this.avoir = false, this.chorus, this.paye, this.reste});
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
  /// Sans l'icône ↓ (Mes factures, maquette D du 15/12/2026)
  final bool simple;
  const BoutonPdf(this.chemin, this.nom, {super.key, this.simple = false});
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
              : Row(mainAxisSize: MainAxisSize.min, children: [if (!widget.simple) ...[const Icon(Icons.download, size: 15), const SizedBox(width: 4)], Text('PDF', style: texte(12.5, w: FontWeight.w800))]),
        ),
      );
}

/// Ligne d'historique : « REF · montant », date et pastille, bouton PDF.
/// Facture Chorus Pro : pastille noire « Chorus Pro » + son état, chevron, et la ligne ouvre le détail (maquette D validée le 15/12/2026).
Widget ligneDoc(Doc d, {bool fond = false, VoidCallback? onTap, bool pdfSimple = false}) {
  final c = d.chorus;
  final ligne = Container(
    color: fond ? const Color(0xFFF7F8F6) : Colors.white,
    padding: const EdgeInsets.fromLTRB(14, 11, 12, 11),
    child: Row(children: [
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${d.ref} · ${d.avoir ? '-' : ''}${eurosDe(d.total).replaceFirst('-', '')}', style: titre(15)),
          const SizedBox(height: 3),
          Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
            Text(dateFr(d.date), style: texte(12.5, c: kG)),
            if (c != null) ...[pastilleChorus(), pastilleEtatChorus(c)] else if (d.statut.isNotEmpty) pastille(d.statut),
          ]),
        ]),
      ),
      if (d.pdf.isNotEmpty) BoutonPdf(d.pdf, d.ref, simple: pdfSimple),
      if (c != null && onTap != null) Padding(padding: const EdgeInsets.only(left: 10), child: Text('›', style: titre(18).copyWith(fontWeight: FontWeight.w800))),
    ]),
  );
  return c != null && onTap != null ? GestureDetector(behavior: HitTestBehavior.opaque, onTap: onTap, child: ligne) : ligne;
}

// ---------------------------------------------------------------- Chorus Pro (administrations)

const _kRougeFond = Color(0xFFFFE1E0), _kRouge = Color(0xFFA3161B), _kTrait = Color(0xFFC9D0C4), _kGrisClair = Color(0xFF8A9285);
const _etapesChorus = ['Déposée', 'Reçue par le service', 'Service fait', 'Mise en paiement', 'Payée'];

int etapeChorus(Map c) => (c['etape'] is num) ? (c['etape'] as num).toInt() : 0;

Widget _pa(String t, Color fond, Color c) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: fond, borderRadius: BorderRadius.circular(99)),
      child: Text(t, style: texte(11.5, c: c, w: FontWeight.w700)),
    );

Widget pastilleChorus() => _pa('Chorus Pro', kN, kV);

Widget pastilleEtatChorus(Map c) {
  final n = etapeChorus(c);
  if (c['rejetee'] == true) return _pa('Rejetée', _kRougeFond, _kRouge);
  if (n >= 5) return _pa('Payée', kD, const Color(0xFF2F7A06));
  return _pa(n == 0 ? 'À déposer' : _etapesChorus[n - 1], const Color(0xFFFFF4C2), const Color(0xFF7A5B00));
}

Future<void> ouvrirChorusPro() => launchUrl(Uri.parse('https://chorus-pro.gouv.fr'), mode: LaunchMode.externalApplication);

Future<void> ouvrirDetailChorus(BuildContext context, Doc d) => showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => FractionallySizedBox(heightFactor: 0.9, child: DetailChorus(d)),
    );

/// Détail d'une facture Chorus Pro : totaux, codes, suivi en 5 étapes datées, « Ouvrir Chorus Pro » et le PDF. Rien ne se paie dans l'appli.
class DetailChorus extends StatefulWidget {
  final Doc d;
  const DetailChorus(this.d, {super.key});
  @override
  State<DetailChorus> createState() => _DetailChorusState();
}

class _DetailChorusState extends State<DetailChorus> {
  bool occupe = false;

  static const _textes = [
    'L’atelier dépose la facture sur Chorus Pro : vous la retrouverez ensuite sur la plateforme.',
    'La facture est sur Chorus Pro : votre service va la recevoir puis la valider (« service fait »).',
    'Votre service a reçu la facture : il doit maintenant la valider (« service fait ») sur Chorus Pro.',
    'Le comptable public va mettre la facture en paiement : le virement arrive ensuite à l’atelier.',
    'Le comptable public a mis la facture en paiement : le virement arrive à l’atelier dans les prochains jours.',
  ];

  Widget _ligneTotal(String a, String b, {bool gras = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(children: [
          Expanded(child: Text(a, style: texte(14, w: gras ? FontWeight.w800 : FontWeight.w400))),
          Text(b, style: texte(14, w: gras ? FontWeight.w800 : FontWeight.w400)),
        ]),
      );

  Widget _etape(int i, int n, Map dates) {
    final fait = i < n, cours = i == n, num = i + 1;
    final date = '${dates['$num'] ?? ''}';
    final sous = fait ? (date.isEmpty ? '' : dateFr(date)) : cours ? 'en cours' : '';
    return IntrinsicHeight(
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(
          width: 22,
          child: Column(children: [
            Container(
              width: 22,
              height: 22,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: fait ? kN : cours ? kV : Colors.white,
                border: Border.all(color: fait || cours ? kN : _kTrait, width: 2),
              ),
              child: fait ? const Icon(Icons.check, size: 12, color: kV) : Text('$num', style: titre(11, c: cours ? kN : _kGrisClair).copyWith(fontWeight: FontWeight.w800)),
            ),
            if (i < 4) Expanded(child: Container(width: 2, color: fait ? kN : _kTrait)),
          ]),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Padding(
            padding: EdgeInsets.only(bottom: i < 4 ? 12 : 0),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(_etapesChorus[i], style: texte(14, c: fait || cours ? kN : _kGrisClair, w: fait || cours ? FontWeight.w700 : FontWeight.w600)),
              if (sous.isNotEmpty) Text(sous, style: texte(12, c: kG)),
            ]),
          ),
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.d, c = d.chorus ?? const {};
    final n = etapeChorus(c), rejet = c['rejetee'] == true;
    final dates = c['dates'] is Map ? c['dates'] as Map : const {};
    final depot = '${c['depotLe'] ?? ''}';
    final motif = '${c['motif'] ?? ''}';
    final bord = rejet ? const Color(0xFFD8262C) : kV;
    return Column(children: [
      const SizedBox(height: 10),
      Container(width: 40, height: 4, decoration: BoxDecoration(color: kT, borderRadius: BorderRadius.circular(2))),
      Padding(
        padding: const EdgeInsets.fromLTRB(18, 14, 8, 4),
        child: Row(children: [Expanded(child: TitreSection('Facture ${d.ref}', s: 22)), IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close))]),
      ),
      Expanded(
        child: ListView(padding: const EdgeInsets.fromLTRB(18, 6, 18, 24), children: [
          Container(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: kT, width: 1.5)),
            child: Column(children: [
              _ligneTotal('Total TTC', eurosDe(d.total)),
              _ligneTotal('Déjà payé', eurosDe(d.paye)),
              const Padding(padding: EdgeInsets.only(top: 4, bottom: 4), child: Divider(height: 1, color: kT)),
              _ligneTotal('Reste à payer', eurosDe(d.reste), gras: true),
            ]),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: rejet ? const Color(0xFFFFF1F0) : kD, borderRadius: BorderRadius.circular(16), border: Border.all(color: bord, width: 2)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Transform(transform: Matrix4.skewX(-0.25), alignment: Alignment.center, child: Container(width: 6, height: 19, decoration: BoxDecoration(color: rejet ? const Color(0xFFD8262C) : kV, borderRadius: BorderRadius.circular(2)))),
                const SizedBox(width: 10),
                Expanded(child: Text(rejet ? 'Rejetée par Chorus Pro' : 'Paiement via Chorus Pro', style: titre(17))),
              ]),
              const SizedBox(height: 6),
              Text.rich(
                TextSpan(style: texte(13, c: const Color(0xFF4A4F4A)).copyWith(height: 1.5), children: [
                  TextSpan(text: depot.isEmpty ? 'Pas encore déposée\n' : 'Déposée le ${dateFr(depot)}\n'),
                  const TextSpan(text: 'Code service '),
                  TextSpan(text: '${c['service'] ?? ''}'.isEmpty ? '—' : '${c['service']}', style: texte(13, w: FontWeight.w700)),
                  const TextSpan(text: ' · N° d’engagement '),
                  TextSpan(text: '${c['engagement'] ?? ''}'.isEmpty ? '—' : '${c['engagement']}', style: texte(13, w: FontWeight.w700)),
                ]),
              ),
              if (rejet) ...[
                if (motif.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text.rich(TextSpan(style: texte(13.5).copyWith(height: 1.5), children: [TextSpan(text: 'Motif : ', style: texte(13.5, w: FontWeight.w700)), TextSpan(text: motif)])),
                ],
                const SizedBox(height: 8),
                Text.rich(TextSpan(style: texte(13.5).copyWith(height: 1.5), children: [
                  const TextSpan(text: 'L’atelier a été prévenu : il corrige la facture et la dépose à nouveau. Vous n’avez rien à faire. Si le code service a changé, indiquez-le dans '),
                  TextSpan(text: 'Mon compte', style: texte(13.5, w: FontWeight.w700)),
                  const TextSpan(text: '.'),
                ])),
              ] else ...[
                const SizedBox(height: 12),
                for (var i = 0; i < 5; i++) _etape(i, n, dates),
                const SizedBox(height: 12),
                if (n < 5)
                  Text.rich(TextSpan(style: texte(13.5).copyWith(height: 1.5), children: [
                    TextSpan(text: '${_textes[n.clamp(0, 4)]} '),
                    TextSpan(text: 'Rien à payer dans l’appli.', style: texte(13.5, w: FontWeight.w700)),
                  ]))
                else
                  Text('Payée via Chorus Pro${'${c['payeeLe'] ?? ''}'.isEmpty ? '' : ' le ${dateFr(c['payeeLe'])}'} (virement reçu par l’atelier).', style: texte(13.5).copyWith(height: 1.5)),
              ],
            ]),
          ),
          if (!rejet && depot.isNotEmpty && n < 5) ...[
            const SizedBox(height: 12),
            GestureDetector(
              onTap: ouvrirChorusPro,
              child: Container(height: 48, alignment: Alignment.center, decoration: BoxDecoration(color: kV, borderRadius: BorderRadius.circular(14)), child: Text('Ouvrir Chorus Pro ↗', style: titre(15).copyWith(fontWeight: FontWeight.w800))),
            ),
          ],
          if (d.pdf.isNotEmpty) ...[
            const SizedBox(height: 10),
            GestureDetector(
              onTap: occupe
                  ? null
                  : () async {
                      setState(() => occupe = true);
                      await ouvrirPdf(context, d.pdf, d.ref);
                      if (mounted) setState(() => occupe = false);
                    },
              child: Container(
                height: 46,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: kN, width: 2)),
                child: occupe
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: kN))
                    : Text('Voir la facture (PDF)', style: titre(15).copyWith(fontWeight: FontWeight.w800)),
              ),
            ),
          ],
        ]),
      ),
    ]);
  }
}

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
    final d = await Api.get('/api/compte/devis/a-valider', silencieux: true);
    if (d.ok && d.m['devis'] is List) devis = (d.m['devis'] as List).length;
    final b = await Api.get('/api/bat-v2/mes', silencieux: true);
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

// ---------------------------------------------------------------- Mes factures (fenêtre du bas, comme Mes devis)

Future<void> ouvrirMesFactures(BuildContext context) => showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => const FractionallySizedBox(heightFactor: 0.9, child: MesFactures()),
    );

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
      L.add(Doc('${f['ref'] ?? ''}', '${f['date'] ?? ''}', f['ttc'], av ? 'Avoir' : st(f), '/api/compte/v2/factures/${f['id']}/pdf',
          avoir: av, chorus: !av && f['chorus'] is Map && f['statut'] != 'annulee' ? f['chorus'] as Map : null, paye: f['paye'], reste: f['reste']));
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
    final aRegler = liste.where((d) => d.statut == 'À régler').toList();
    final histo = liste.where((d) => d.statut != 'À régler').toList();
    // Même présentation que « Mes devis » (fenêtre du bas, demandé par Michael le 11/12/2026)
    return Column(children: [
      const SizedBox(height: 10),
      Container(width: 40, height: 4, decoration: BoxDecoration(color: kT, borderRadius: BorderRadius.circular(2))),
      Padding(
        padding: const EdgeInsets.fromLTRB(18, 14, 8, 4),
        child: Row(children: [const Expanded(child: TitreSection('Mes factures', s: 22)), IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close))]),
      ),
      Expanded(
        child: !charge
            ? const Center(child: CircularProgressIndicator(color: kN))
            : RefreshIndicator(
                onRefresh: _charger,
                child: ListView(padding: const EdgeInsets.fromLTRB(18, 6, 18, 24), children: [
                  if (filtres.length > 1) ...[
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      for (final f in filtres)
                        GestureDetector(
                          onTap: () => setState(() => filtre = f),
                          child: Container(
                            height: 36,
                            padding: const EdgeInsets.symmetric(horizontal: 15),
                            decoration: BoxDecoration(color: f == filtre ? kN : Colors.white, borderRadius: BorderRadius.circular(99), border: f == filtre ? null : Border.all(color: kT, width: 1.5)),
                            child: Center(widthFactor: 1, child: Text(f, style: texte(13.5, c: f == filtre ? kV : kN, w: FontWeight.w700))),
                          ),
                        ),
                    ]),
                    const SizedBox(height: 16),
                  ],
                  const TitreSection('À régler', s: 17),
                  const SizedBox(height: 10),
                  if (aRegler.isEmpty) Padding(padding: const EdgeInsets.only(bottom: 12), child: Text('Aucune facture à régler pour le moment.', style: texte(14, c: kG))) else ...[cadreListe([for (final (i, d) in aRegler.indexed) ligneDoc(d, fond: i.isOdd, onTap: () => ouvrirDetailChorus(context, d), pdfSimple: true)]), const SizedBox(height: 12)],
                  const SizedBox(height: 8),
                  const TitreSection('Historique', s: 17),
                  const SizedBox(height: 10),
                  if (histo.isEmpty) Text('Vos factures s’afficheront ici.', style: texte(14, c: kG)) else cadreListe([for (final (i, d) in histo.indexed) ligneDoc(d, fond: i.isOdd, onTap: () => ouvrirDetailChorus(context, d), pdfSimple: true)]),
                  if (docs.any((d) => d.chorus != null)) ...[
                    const SizedBox(height: 12),
                    Text('Les factures déposées sur Chorus Pro se règlent par votre administration sur la plateforme : touchez une facture pour suivre où elle en est.', style: texte(12.5, c: kG).copyWith(height: 1.45)),
                  ],
                ]),
              ),
      ),
    ]);
  }
}
