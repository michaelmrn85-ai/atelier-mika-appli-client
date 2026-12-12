import 'package:flutter/material.dart';
import 'familles.dart';
import 'theme.dart';

String _sans(String x) => x
    .toLowerCase()
    .replaceAll(RegExp('[àâä]'), 'a')
    .replaceAll(RegExp('[éèêë]'), 'e')
    .replaceAll(RegExp('[îï]'), 'i')
    .replaceAll(RegExp('[ôö]'), 'o')
    .replaceAll(RegExp('[ùûü]'), 'u')
    .replaceAll('ç', 'c');

/// Loupe de l'en-tête : fenêtre de recherche parmi les familles et produits publiés dans la Gestion (rien n'est copié dans l'appli)
Future<void> ouvrirRecherche(BuildContext context) async {
  await Familles.i.charger();
  if (!context.mounted) return;
  await showDialog(context: context, builder: (_) => _Recherche(context));
}

class _Recherche extends StatefulWidget {
  final BuildContext parent;
  const _Recherche(this.parent);
  @override
  State<_Recherche> createState() => _RechercheState();
}

class _RechercheState extends State<_Recherche> {
  final champ = TextEditingController();
  String q = '';

  List<Tuile> get tout {
    final vus = <String>{};
    final l = <Tuile>[];
    for (final e in Familles.i.ecrans.values) {
      for (final t in e.tuiles) {
        if (t.nom.isEmpty || (t.lien.isEmpty && t.ref.isEmpty) || !vus.add(_sans(t.nom))) continue;
        l.add(t);
      }
    }
    for (final p in Familles.i.produits) {
      final n = '${p['nom'] ?? ''}'.trim();
      if (n.isEmpty || p['ttc'] is! num || !vus.add(_sans(n))) continue;
      l.add(Tuile(n, '${p['description'] ?? ''}', '', ref: '${p['ref'] ?? ''}'));
    }
    return l;
  }

  @override
  void dispose() {
    champ.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mots = _sans(q).split(' ').where((m) => m.isNotEmpty).toList();
    final trouves = [
      for (final t in tout)
        if (mots.every((m) => _sans('${t.nom} ${t.sub}').contains(m))) t
    ];
    return Dialog(
      backgroundColor: Colors.white,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 60),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Transform(transform: Matrix4.skewX(-0.25), alignment: Alignment.center, child: Container(width: 6, height: 22, decoration: BoxDecoration(color: kV, borderRadius: BorderRadius.circular(2)))),
            const SizedBox(width: 10),
            Expanded(child: Text('On imprime quoi aujourd’hui ?', style: titre(18))),
            IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close, color: kN)),
          ]),
          const SizedBox(height: 8),
          TextField(
            controller: champ,
            autofocus: true,
            onChanged: (v) => setState(() => q = v),
            style: texte(15),
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search, color: kG),
              hintText: 'Flyers, cartes de visite, bâche…',
              hintStyle: texte(15, c: kG),
              contentPadding: const EdgeInsets.symmetric(vertical: 12),
              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(26), borderSide: const BorderSide(color: kN, width: 2)),
              focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(26), borderSide: const BorderSide(color: kN, width: 2)),
            ),
          ),
          const SizedBox(height: 8),
          Flexible(
            child: trouves.isEmpty
                ? Padding(padding: const EdgeInsets.all(20), child: Center(child: Text('Aucun résultat', style: texte(14, c: kG))))
                : ListView.separated(
                    shrinkWrap: true,
                    itemCount: trouves.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (_, i) {
                      final t = trouves[i];
                      return ListTile(
                        contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                        title: Text(t.nom, style: titre(15), maxLines: 1, overflow: TextOverflow.ellipsis),
                        subtitle: t.sub.isEmpty ? null : Text(t.sub, style: texte(12.5, c: kG), maxLines: 1, overflow: TextOverflow.ellipsis),
                        trailing: const Icon(Icons.chevron_right, color: kG),
                        onTap: () {
                          Navigator.pop(context);
                          ouvrirTuile(widget.parent, t);
                        },
                      );
                    },
                  ),
          ),
        ]),
      ),
    );
  }
}
