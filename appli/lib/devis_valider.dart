import 'package:flutter/material.dart';
import 'api.dart';
import 'theme.dart';

/// Devis à valider : le client les valide ou les refuse ici (plus par mail). Au lancement de l'appli, après le chargement,
/// chaque devis qui attend sa décision s'affiche en fenêtre.
String _eur(dynamic v) => '${(centimes(v) / 100).toStringAsFixed(2).replaceAll('.', ',')} €';

Future<List<Map<String, dynamic>>> devisAValider() async {
  final reponses = await Future.wait([
    Api.get('/api/compte/devis/a-valider'),
    Api.get('/api/compte/v2/devis'),
  ]);
  if (reponses.every((r) => !r.ok)) {
    throw StateError(reponses.first.erreur);
  }
  return [
    for (var i = 0; i < reponses.length; i++)
      if (reponses[i].ok && reponses[i].m['devis'] is List)
        for (final d in (reponses[i].m['devis'] as List).whereType<Map>())
          if (d['statut'] == 'attente') {...Map<String, dynamic>.from(d), 'v2': i == 1},
  ];
}

Future<void> ouvrirDevis(BuildContext context, Map<String, dynamic> devis) async {
  if (devis['v2'] != true) {
    Api.post('/api/compte/devis/${Uri.encodeComponent(devis['id'].toString())}/vu', {});
  }
  await showDialog(context: context, builder: (_) => DevisFenetre(devis));
}

Future<void> montrerDevisAValider(BuildContext context) async {
  if (!Api.connecte) return;
  try {
    for (final d in await devisAValider()) {
      if (!context.mounted) return;
      await ouvrirDevis(context, d);
    }
  } catch (_) {
    // Mes devis permet de réessayer après une indisponibilité du serveur.
  }
}

class BlocDevisClient extends StatefulWidget {
  const BlocDevisClient({super.key});
  @override
  State<BlocDevisClient> createState() => _BlocDevisClientState();
}

class _BlocDevisClientState extends State<BlocDevisClient> {
  late Future<List<Map<String, dynamic>>> _devis = devisAValider();

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _devis,
    builder: (context, resultat) {
      if (resultat.hasError) {
        return BoutonContour('Réessayer de charger les devis', () {
          setState(() => _devis = devisAValider());
        }, noir: true);
      }
      if (!resultat.hasData) return const Center(child: CircularProgressIndicator());
      final liste = resultat.data!;
      if (liste.isEmpty) return Text('Aucun devis à valider.', style: texte(14, c: kG));
      return Column(children: [
        for (final d in liste)
          ListTile(
            title: Text('Devis ${d['ref']}'),
            subtitle: const Text('À valider'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () async {
              await ouvrirDevis(context, d);
              if (mounted) setState(() => _devis = devisAValider());
            },
          )
      ]);
    },
  );
}

class DevisFenetre extends StatefulWidget {
  final Map<String, dynamic> d;
  const DevisFenetre(this.d, {super.key});
  @override
  State<DevisFenetre> createState() => _DevisFenetreState();
}

class _DevisFenetreState extends State<DevisFenetre> {
  bool occupe = false, fini = false;
  String? erreur, resultat;

  Future<void> _decider(String dec) async {
    setState(() { occupe = true; erreur = null; });
    final base = widget.d['v2'] == true ? '/api/compte/v2/devis' : '/api/compte/devis';
    final id = Uri.encodeComponent(widget.d['id'].toString());
    final r = await Api.post('$base/$id/decision', {'decision': dec, 'source': 'appli'});
    if (!mounted) return;
    if (r.ok) {
      setState(() { occupe = false; fini = true; resultat = dec; });
    } else {
      setState(() { occupe = false; erreur = r.erreur; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.d, T = (d['totaux'] is Map) ? d['totaux'] as Map : {};
    final lignes = (d['lignes'] is List) ? List.from(d['lignes'] as List) : [];
    return Dialog(
      backgroundColor: Colors.white,
      insetPadding: const EdgeInsets.all(18),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 22, 22, 20),
        child: fini
            ? Column(mainAxisSize: MainAxisSize.min, children: [
                Container(width: 70, height: 70, decoration: const BoxDecoration(color: kN, shape: BoxShape.circle), child: Icon(resultat == 'valide' ? Icons.check : Icons.close, color: kV, size: 38)),
                const SizedBox(height: 14),
                Text(resultat == 'valide' ? 'Devis validé' : 'Devis refusé', style: titre(22)),
                const SizedBox(height: 6),
                Text(resultat == 'valide' ? 'Merci ! Nous préparons votre commande. Vous la suivez dans l’appli.' : 'C’est noté. N’hésitez pas à nous écrire si vous voulez le modifier.', textAlign: TextAlign.center, style: texte(14, c: kG)),
                const SizedBox(height: 16),
                BoutonVert('Fermer', () => Navigator.pop(context)),
              ])
            : SingleChildScrollView(
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('DEVIS À VALIDER', style: texte(11.5, c: kG, w: FontWeight.w800)),
                  const SizedBox(height: 2),
                  Text('Devis ${d['ref'] ?? ''}', style: titre(21)),
                  const SizedBox(height: 12),
                  const Divider(height: 1),
                  for (final l in lignes)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Expanded(child: Text('${l['designation'] ?? ''}${(l['qte'] ?? 1) != 1 ? '  × ${l['qte']}' : ''}', style: texte(14))),
                        const SizedBox(width: 10),
                        Text(_eur((l['ttc'] is num ? l['ttc'] : 0) * (l['qte'] is num ? l['qte'] : 1)), style: texte(14, w: FontWeight.w700)),
                      ]),
                    ),
                  const Divider(height: 1, thickness: 1.5),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Row(children: [Expanded(child: Text('Total TTC', style: titre(16))), Text(_eur(T['ttc']), style: titre(18))]),
                  ),
                  Text('HT ${_eur(T['ht'])} · TVA 20 % ${_eur(T['tva'])}', style: texte(12.5, c: kG)),
                  if (erreur != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(erreur!, style: texte(13, c: const Color(0xFFB3261E)))),
                  const SizedBox(height: 14),
                  occupe
                      ? const SizedBox(height: 54, child: Center(child: CircularProgressIndicator(color: kN)))
                      : Column(children: [
                          BoutonVert('Valider mon devis', () => _decider('valide')),
                          const SizedBox(height: 8),
                          Row(children: [
                            Expanded(child: BoutonContour('Plus tard', () => Navigator.pop(context))),
                            const SizedBox(width: 8),
                            Expanded(child: BoutonContour('Refuser', () => _decider('refuse'))),
                          ]),
                        ]),
                ]),
              ),
      ),
    );
  }
}

/// Factures de l'atelier : brouillon tant que le solde n'est pas payé (acompte versé, reste à payer), confirmée ensuite (reste à payer 0 €).
class BlocFacturesAtelier extends StatefulWidget {
  const BlocFacturesAtelier({super.key});
  @override
  State<BlocFacturesAtelier> createState() => _BlocFacturesAtelierState();
}

class _BlocFacturesAtelierState extends State<BlocFacturesAtelier> {
  List L = [];
  @override
  void initState() {
    super.initState();
    Api.get('/api/compte/factures').then((r) {
      if (mounted && r.ok && r.m['factures'] is List) setState(() => L = List.from(r.m['factures'] as List));
    });
  }

  @override
  Widget build(BuildContext context) {
    if (L.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (final f in L)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Container(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            decoration: BoxDecoration(border: Border.all(color: kT, width: 1.5), borderRadius: BorderRadius.circular(16)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text('${f['statut'] == 'confirmee' ? 'Facture' : 'Facture (brouillon)'} ${f['ref']}', style: titre(15))),
                Text(f['statut'] == 'confirmee' ? 'Confirmée · payée' : f['statut'] == 'annulee' ? 'Annulée' : (f['acompte'] == true ? 'Brouillon · acompte reçu' : 'Brouillon · à payer'), style: texte(12.5, w: FontWeight.w800)),
              ]),
              const SizedBox(height: 8),
              Row(children: [Expanded(child: Text('Total TTC', style: texte(13.5, c: kG))), Text(_eur(f['ttc']), style: texte(13.5, w: FontWeight.w700))]),
              Row(children: [Expanded(child: Text('Déjà payé', style: texte(13.5, c: kG))), Text(_eur(f['paye']), style: texte(13.5, w: FontWeight.w700))]),
              Row(children: [Expanded(child: Text('Reste à payer', style: titre(14.5))), Text(_eur(f['reste']), style: titre(14.5))]),
              if (f['statut'] == 'brouillon') Padding(padding: const EdgeInsets.only(top: 6), child: Text('Cette facture sera confirmée dès que le solde sera payé. Paiement à l’atelier ou par virement.', style: texte(12.5, c: kG))),
            ]),
          ),
        ),
    ]);
  }
}
