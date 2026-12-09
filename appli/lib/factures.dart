import 'dart:io';
import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'api.dart';
import 'theme.dart';
import 'etat.dart';
import 'commun.dart';
import 'devis_valider.dart';

/// Factures du client : les mêmes que dans son espace du site, lues sur le serveur. Le PDF est celui de la facturation.
class Factures extends StatefulWidget {
  /// genre : 'facture' (Mes factures) ou 'devis' (Mes devis) : même écran, même PDF
  const Factures({super.key, this.genre = 'facture'});
  final String genre;
  @override
  State<Factures> createState() => _FacturesState();
}

class _FacturesState extends State<Factures> {
  String? occupe;

  String _date(dynamic d) {
    final s = '$d';
    if (s.length >= 10 && s[4] == '-') return '${s.substring(8, 10)}/${s.substring(5, 7)}/${s.substring(0, 4)}';
    return s;
  }

  Future<void> _pdf(Map f) async {
    setState(() => occupe = '${f['num']}');
    final r = await Api.get('/api/compte/pdf/${widget.genre}/${f['num']}');
    if (!mounted) return;
    setState(() => occupe = null);
    if (!r.ok) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(r.statut == 0 ? r.erreur : 'PDF indisponible pour le moment.')));
      return;
    }
    final dossier = await getTemporaryDirectory();
    final fichier = File('${dossier.path}/${widget.genre}-${f['num']}.pdf');
    await fichier.writeAsBytes(r.octets);
    await OpenFilex.open(fichier.path);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: Haut(titreTxt: widget.genre == 'devis' ? 'Mes devis' : 'Mes factures', retour: true, panier: false),
        body: ListenableBuilder(
          listenable: etat,
          builder: (_, __) => ListView(padding: const EdgeInsets.all(16), children: [
            if (widget.genre != 'devis') const BlocFacturesAtelier(),
            if ((widget.genre == 'devis' ? etat.devis : etat.factures).isEmpty) Text(widget.genre == 'devis' ? 'Vous n’avez pas encore de devis.' : 'Vous n’avez pas encore de facture.', style: texte(14, c: kG)),
            for (final f in (widget.genre == 'devis' ? etat.devis : etat.factures))
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: GestureDetector(
                  onTap: () => _pdf(f),
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                    decoration: BoxDecoration(border: Border.all(color: kT, width: 1.5), borderRadius: BorderRadius.circular(16)),
                    child: Row(children: [
                      Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('${widget.genre == 'devis' ? 'Devis' : 'Facture'} ${f['ref'] ?? f['num']}', style: titre(15)),
                        const SizedBox(height: 2),
                        Text('${_date(f['date'])} · ${f['statut'] ?? ''}', style: texte(12.5, c: kG)),
                      ])),
                      Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                        Text(euros(centimes(f['total'])), style: titre(15)),
                        const SizedBox(height: 3),
                        occupe == '${f['num']}'
                            ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: kN))
                            : Text('PDF ↓', style: texte(12.5, w: FontWeight.w700)),
                      ]),
                    ]),
                  ),
                ),
              ),
          ]),
        ),
      );
}

/// Maquette A02 « Mes documents » : devis et factures sur une seule page, avec le PDF de chacun
class MesDocuments extends StatefulWidget {
  const MesDocuments({super.key});
  @override
  State<MesDocuments> createState() => _MesDocumentsState();
}

class _MesDocumentsState extends State<MesDocuments> {
  String? occupe;

  @override
  void initState() {
    super.initState();
    etat.charger();
  }

  String _date(dynamic d) {
    final s = '$d';
    if (s.length >= 10 && s[4] == '-') return '${s.substring(8, 10)}/${s.substring(5, 7)}/${s.substring(0, 4)}';
    return s;
  }

  Future<void> _pdf(String genre, Map f) async {
    setState(() => occupe = '$genre${f['num']}');
    final r = await Api.get('/api/compte/pdf/$genre/${f['num']}');
    if (!mounted) return;
    setState(() => occupe = null);
    if (!r.ok) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(r.statut == 0 ? r.erreur : 'PDF indisponible pour le moment.')));
      return;
    }
    final dossier = await getTemporaryDirectory();
    final fichier = File('${dossier.path}/$genre-${f['num']}.pdf');
    await fichier.writeAsBytes(r.octets);
    await OpenFilex.open(fichier.path);
  }

  Widget _bloc(String titreBloc, String genre, List<Map<String, dynamic>> l, String vide) => Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: kN, width: 2)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(titreBloc, style: titre(15)),
          const SizedBox(height: 6),
          if (l.isEmpty) Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text(vide, style: texte(13.5, c: kG))),
          for (final f in l)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${f['ref'] ?? f['num']}', style: texte(13.5, w: FontWeight.w700)),
                  Text('${_date(f['date'])} · ${euros(centimes(f['total']))} TTC${genre == 'facture' && '${f['statut'] ?? ''}'.isNotEmpty ? ' · ${'${f['statut']}'.toLowerCase()}' : ''}', style: texte(13.5, c: kG)),
                ])),
                GestureDetector(
                  onTap: occupe == null ? () => _pdf(genre, f) : null,
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 34, minWidth: 54),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: kN, width: 1.5)),
                    child: occupe == '$genre${f['num']}'
                        ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: kN))
                        : Text('PDF', style: texte(12.5, w: FontWeight.w800)),
                  ),
                ),
              ]),
            ),
        ]),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: const Color(0xFFF4F6F2),
        body: ListenableBuilder(
          listenable: etat,
          builder: (_, __) => Column(children: [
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
                  Text('Mes documents', style: titre(18, c: Colors.white)),
                  Text('Devis et factures', style: texte(12, c: const Color(0xFFC9D2C4), w: FontWeight.w500)),
                ]),
              ]),
            ),
            Expanded(
              child: RefreshIndicator(
                onRefresh: etat.charger,
                child: ListView(padding: const EdgeInsets.all(16), children: [
                  _bloc('Devis', 'devis', etat.devis, 'Aucun devis pour le moment.'),
                  espace(12),
                  _bloc('Factures', 'facture', etat.factures, 'Aucune facture pour le moment.'),
                  espace(12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                    decoration: BoxDecoration(color: const Color(0xFFF1FAEA), borderRadius: BorderRadius.circular(18), border: Border.all(color: kN, width: 2)),
                    child: Text('Vos devis et factures se retrouvent ici et sur le site, au même numéro client. Touchez PDF pour les voir ou les télécharger.', style: texte(13).copyWith(height: 1.5)),
                  ),
                ]),
              ),
            ),
          ]),
        ),
      );
}
