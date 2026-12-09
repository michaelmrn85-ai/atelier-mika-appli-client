import 'package:flutter/material.dart';
import 'api.dart';
import 'theme.dart';
import 'commun.dart';

/// Pages propres à l'appli (ne dépendent d'aucun site) : textes légaux et tarifs lus sur le serveur de l'appli.

String _eur(num v) => '${v.toStringAsFixed(2).replaceAll('.', ',')} €';

/// Page légale : mentions légales, CGV, confidentialité, cookies (blocs h / p / ul / table)
class LegalEcran extends StatefulWidget {
  final String slug, titreTxt;
  const LegalEcran(this.slug, this.titreTxt, {super.key});
  @override
  State<LegalEcran> createState() => _LegalEcranState();
}

class _LegalEcranState extends State<LegalEcran> {
  List<dynamic>? blocs;
  String maj = '';
  bool erreur = false;

  @override
  void initState() {
    super.initState();
    _charger();
  }

  Future<void> _charger() async {
    final r = await Api.get('/api/appli/legal/${widget.slug}');
    if (!mounted) return;
    setState(() {
      if (r.ok && r.m['blocs'] is List) {
        blocs = r.m['blocs'] as List;
        maj = '${r.m['maj'] ?? ''}';
      } else {
        erreur = true;
      }
    });
  }

  Widget _bloc(dynamic b) {
    final t = b['t'], v = b['v'];
    if (t == 'h') {
      return Padding(padding: const EdgeInsets.only(top: 22, bottom: 6), child: Text('$v', style: titre(17)));
    }
    if (t == 'ul') {
      return Column(children: [
        for (final x in (v as List))
          Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('•  ', style: texte(14.5, c: kN, w: FontWeight.w700)),
                Expanded(child: Text('$x', style: texte(14.5))),
              ])),
      ]);
    }
    if (t == 'table') {
      return Container(
        margin: const EdgeInsets.only(top: 4, bottom: 6),
        decoration: BoxDecoration(border: Border.all(color: kT, width: 1.5), borderRadius: BorderRadius.circular(14)),
        child: Column(children: [
          for (final (i, l) in (v as List).indexed)
            Container(
              padding: const EdgeInsets.fromLTRB(14, 11, 14, 11),
              decoration: BoxDecoration(border: i == 0 ? null : const Border(top: BorderSide(color: kT))),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${(l as List).first}', style: texte(12.5, c: kG, w: FontWeight.w700)),
                const SizedBox(height: 3),
                Text((l as List).skip(1).join(' · '), style: texte(14.5)),
              ]),
            ),
        ]),
      );
    }
    return Padding(padding: const EdgeInsets.only(bottom: 8), child: Text('$v', style: texte(14.5).copyWith(height: 1.45)));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: Haut(titreTxt: widget.titreTxt, retour: true, panier: false),
        body: erreur
            ? Center(
                child: Padding(
                    padding: const EdgeInsets.all(28),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Text('Cette page n’est pas disponible pour le moment.', textAlign: TextAlign.center, style: texte(14.5, c: kG)),
                      const SizedBox(height: 14),
                      BoutonContour('Réessayer', () {
                        setState(() => erreur = false);
                        _charger();
                      }),
                    ])))
            : blocs == null
                ? const Center(child: CircularProgressIndicator(color: kN))
                : ListView(padding: const EdgeInsets.fromLTRB(18, 14, 18, 30), children: [
                    if (maj.isNotEmpty) Text('Mise à jour : $maj', style: texte(12.5, c: kG)),
                    for (final b in blocs!) _bloc(b),
                  ]),
      );
}

/// Tarifs : lus dans le catalogue de la Gestion (Produits), prix TTC / HT, promos barrées
class TarifsEcran extends StatefulWidget {
  const TarifsEcran({super.key});
  @override
  State<TarifsEcran> createState() => _TarifsEcranState();
}

class _TarifsEcranState extends State<TarifsEcran> {
  List<dynamic>? sections;
  bool erreur = false, ht = false;

  @override
  void initState() {
    super.initState();
    _charger();
  }

  Future<void> _charger() async {
    final r = await Api.get('/api/appli/tarifs');
    if (!mounted) return;
    setState(() {
      if (r.ok && r.m['sections'] is List) {
        sections = r.m['sections'] as List;
      } else {
        erreur = true;
      }
    });
  }

  Widget _ligne(Map l, bool premier) {
    final promo = l['promo'] is Map ? l['promo'] as Map : null;
    num prix(Map m) => (ht ? m['ht'] : m['ttc']) as num;
    final base = prix(l);
    final fin = DateTime.tryParse((promo?['fin'] ?? '').toString());
    const mois = ['janvier', 'février', 'mars', 'avril', 'mai', 'juin', 'juillet', 'août', 'septembre', 'octobre', 'novembre', 'décembre'];
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 11, 14, 11),
      decoration: BoxDecoration(border: premier ? null : const Border(top: BorderSide(color: kT))),
      child: Row(children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${l['nom']}', style: texte(14.5)),
          if (fin != null) Text('Promotion jusqu’au ${fin.day} ${mois[fin.month - 1]}', style: texte(12, c: kG)),
        ])),
        const SizedBox(width: 10),
        if (promo != null) ...[
          Text(_eur(base), style: texte(13, c: kG).copyWith(decoration: TextDecoration.lineThrough)),
          const SizedBox(width: 8),
          Text(_eur(prix(promo)), style: texte(15, c: kN, w: FontWeight.w800)),
        ] else
          Text('${l['indicatif'] == true ? 'dès ' : ''}${_eur(base)}', style: texte(15, w: FontWeight.w800)),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const Haut(titreTxt: 'Tarifs', retour: true, panier: false),
        body: erreur
            ? Center(
                child: Padding(
                    padding: const EdgeInsets.all(28),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Text('Les tarifs ne sont pas disponibles pour le moment.', textAlign: TextAlign.center, style: texte(14.5, c: kG)),
                      const SizedBox(height: 14),
                      BoutonContour('Réessayer', () {
                        setState(() => erreur = false);
                        _charger();
                      }),
                    ])))
            : sections == null
                ? const Center(child: CircularProgressIndicator(color: kN))
                : ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 30), children: [
                    Row(children: [
                      for (final (i, t) in ['TTC', 'HT'].indexed)
                        Expanded(
                          child: GestureDetector(
                            onTap: () => setState(() => ht = i == 1),
                            child: Container(
                              margin: EdgeInsets.only(right: i == 0 ? 8 : 0),
                              padding: const EdgeInsets.symmetric(vertical: 11),
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                  color: (ht ? 1 : 0) == i ? kN : Colors.transparent,
                                  border: Border.all(color: (ht ? 1 : 0) == i ? kN : kT, width: 1.5),
                                  borderRadius: BorderRadius.circular(14)),
                              child: Text(t, style: texte(14, c: (ht ? 1 : 0) == i ? kV : kN, w: FontWeight.w700)),
                            ),
                          ),
                        ),
                    ]),
                    const SizedBox(height: 6),
                    Text('Prix ${ht ? 'hors taxes' : 'toutes taxes comprises (TVA 20 %)'}. Les paliers tiennent compte du nombre de pages imprimées, exemplaires compris. Le panier indique le total avec le papier et les options choisis.', style: texte(12.5, c: kG)),
                    for (final s in sections!) ...[
                      Padding(padding: const EdgeInsets.only(top: 22, bottom: 8), child: Text('${s['titre']}', style: titre(16.5))),
                      Container(
                        decoration: BoxDecoration(border: Border.all(color: kT, width: 1.5), borderRadius: BorderRadius.circular(14)),
                        child: Column(children: [
                          for (final (i, l) in (s['lignes'] as List).indexed) _ligne(l as Map, i == 0),
                        ]),
                      ),
                    ],
                  ]),
      );
}
