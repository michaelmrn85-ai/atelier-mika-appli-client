import 'package:flutter/material.dart';
import 'api.dart';
import 'theme.dart';
import 'etat.dart';
import 'commun.dart';

/// « Ce que je dois » (maquette validée le 17/12/2026) : acompte payé, reste à payer dès que la commande est prête, retirée ou livrée,
/// et choix du moyen de paiement selon le profil. Particulier : carte ou à l'atelier. Pro, association, administration : carte,
/// virement instantané, virement classique ou chèque. Tout vient du serveur : rien n'est calculé dans l'appli.
String _eur(dynamic v) => '${(centimes(v) / 100).toStringAsFixed(2).replaceAll('.', ',')} €';

Future<void> ouvrirCeQueJeDois(BuildContext context) => showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => const FractionallySizedBox(heightFactor: 0.9, child: CeQueJeDois()),
    );

class CeQueJeDois extends StatefulWidget {
  const CeQueJeDois({super.key});
  @override
  State<CeQueJeDois> createState() => _CeQueJeDoisState();
}

class _CeQueJeDoisState extends State<CeQueJeDois> {
  List<Map> lignes = [];
  dynamic total = 0;
  bool charge = false;
  final Map<String, String> retours = {};

  static const _etape = {'en_cours': 'En préparation', 'prete': 'Prête au retrait', 'terminee': 'Retirée ou livrée'};
  static const _moyen = {
    'cb': 'Carte bancaire',
    'virement_instantane': 'Virement instantané',
    'virement': 'Virement classique',
    'cheque': 'Chèque',
    'atelier': 'À l’atelier (carte ou espèces)',
  };

  @override
  void initState() {
    super.initState();
    _charger();
  }

  Future<void> _charger() async {
    final r = await Api.get('/api/compte/v2/ce-que-je-dois');
    if (!mounted) return;
    setState(() {
      lignes = r.ok && r.m['commandes'] is List ? [for (final x in r.m['commandes'] as List) if (x is Map) x] : [];
      total = r.ok ? r.m['totalARegler'] : 0;
      charge = true;
    });
  }

  Future<void> _payer(Map l, String moyen) async {
    final id = '${l['id']}';
    final r = await Api.post('/api/compte/v2/ce-que-je-dois/${Uri.encodeComponent(id)}/payer', {'moyen': moyen});
    if (!mounted) return;
    if (!r.ok) {
      setState(() => retours[id] = r.erreur);
      return;
    }
    final url = '${r.m['url'] ?? ''}';
    if (url.isNotEmpty) {
      await Etat.ouvrirPaiement(url);
      await _charger();
      return;
    }
    if (r.m['message'] != null) {
      setState(() => retours[id] = '${r.m['message']}');
    } else {
      final iban = '${r.m['iban'] ?? ''}', bic = '${r.m['bic'] ?? ''}';
      setState(() => retours[id] = 'Virement de ${_eur(r.m['montant'])} à ${r.m['titulaire'] ?? 'EI Michael Moreno'}\nIBAN : $iban${bic.isEmpty ? '' : '\nBIC : $bic'}\nRéférence à indiquer : ${r.m['reference']}');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      const SizedBox(height: 10),
      Container(width: 40, height: 4, decoration: BoxDecoration(color: kT, borderRadius: BorderRadius.circular(2))),
      Padding(
        padding: const EdgeInsets.fromLTRB(18, 14, 8, 4),
        child: Row(children: [const Expanded(child: TitreSection('Ce que je dois', s: 22)), IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close))]),
      ),
      Expanded(
        child: !charge
            ? const Center(child: CircularProgressIndicator(color: kN))
            : RefreshIndicator(
                onRefresh: _charger,
                child: ListView(padding: const EdgeInsets.fromLTRB(18, 6, 18, 24), children: [
                  if (lignes.isEmpty)
                    Padding(padding: const EdgeInsets.only(top: 20), child: Text('Rien à payer pour le moment.', style: texte(15, c: kG)))
                  else ...[
                    Text(centimes(total) > 0 ? 'À régler maintenant : ${_eur(total)}' : 'Vos commandes sont en préparation : le reste se règle dès qu’elles sont prêtes.', style: texte(14.5, c: kG)),
                    const SizedBox(height: 12),
                    for (final l in lignes) _carte(l),
                  ],
                ]),
              ),
      ),
    ]);
  }

  Widget _carte(Map l) {
    final id = '${l['id']}', aRegler = l['aRegler'] == true, etape = '${l['etape']}';
    final ac = l['acompte'] is Map ? l['acompte'] as Map : const {};
    final moyens = l['moyens'] is List ? [for (final m in l['moyens'] as List) '$m'] : <String>[];
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: aRegler ? kN : kT, width: 2)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text('Devis ${l['ref']}', style: texte(16, w: FontWeight.w800))),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
            decoration: BoxDecoration(color: etape == 'en_cours' ? kT : kV, borderRadius: BorderRadius.circular(99)),
            child: Text(_etape[etape] ?? etape, style: texte(12.5, w: FontWeight.w700)),
          ),
        ]),
        const SizedBox(height: 8),
        Text('Total TTC ${_eur(l['total'])}', style: texte(14)),
        Text(ac['paye'] == true ? 'Acompte payé : − ${_eur(ac['montant'])}' : 'Acompte à payer : ${_eur(ac['montant'])}', style: texte(14)),
        const SizedBox(height: 4),
        Text('Reste à payer ${_eur(l['reste'])}', style: texte(19, w: FontWeight.w800)),
        if (aRegler) ...[
          const SizedBox(height: 12),
          for (final (i, m) in moyens.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: GestureDetector(
                onTap: () => _payer(l, m),
                child: Container(
                  height: 48,
                  decoration: BoxDecoration(color: i == 0 ? kV : Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: kN, width: 2)),
                  child: Center(child: Text(_moyen[m] ?? m, style: texte(14.5, w: FontWeight.w800))),
                ),
              ),
            ),
          if (retours[id] != null)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: const Color(0xFFF1FFE5), borderRadius: BorderRadius.circular(12)),
              child: SelectableText(retours[id]!, style: texte(13.5)),
            ),
        ],
      ]),
    );
  }
}
