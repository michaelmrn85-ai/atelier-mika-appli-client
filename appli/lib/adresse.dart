import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'theme.dart';

/// Adresse en trois cases : Rue, Code postal, Ville (maquette validée le 14/12/2026), avec aide à la saisie ou saisie à la main.
/// [complete] garde « rue, code postal ville », comme sur le site : ce que le serveur reçoit ne change pas.
class AdresseTrois extends StatefulWidget {
  final TextEditingController complete;
  final String cpSecours, villeSecours;
  final VoidCallback? onFin;
  const AdresseTrois(this.complete, {super.key, this.cpSecours = '', this.villeSecours = '', this.onFin});
  @override
  State<AdresseTrois> createState() => _AdresseTroisState();
}

class _AdresseTroisState extends State<AdresseTrois> {
  final rue = TextEditingController(), cp = TextEditingController(), ville = TextEditingController();
  final fRue = FocusNode(), fCp = FocusNode(), fVille = FocusNode();
  List<Map<String, String>> propositions = [];
  Timer? attente;
  int tour = 0;
  bool aLaMain = false;

  @override
  void initState() {
    super.initState();
    final v = widget.complete.text.replaceAll(RegExp(r'\s+'), ' ').trim();
    final m = RegExp(r'^(.*?)[\s,]*\b(\d{5})\b[\s,]*(.*)$').firstMatch(v);
    if (m != null) {
      rue.text = m.group(1)!.replaceAll(RegExp(r'[\s,]+$'), '');
      cp.text = m.group(2)!;
      ville.text = m.group(3)!.trim();
    } else {
      rue.text = v;
      cp.text = widget.cpSecours;
      ville.text = widget.villeSecours;
    }
    _joindre();
    fRue.addListener(() {
      if (!fRue.hasFocus && mounted) _fermer();
    });
  }

  @override
  void dispose() {
    attente?.cancel();
    for (final c in [rue, cp, ville]) {
      c.dispose();
    }
    for (final f in [fRue, fCp, fVille]) {
      f.dispose();
    }
    super.dispose();
  }

  void _joindre() {
    final bas = '${cp.text.trim()} ${ville.text.trim()}'.trim();
    widget.complete.text = [rue.text.trim(), bas].where((x) => x.isNotEmpty).join(', ');
  }

  void _fermer() {
    tour++;
    attente?.cancel();
    if (propositions.isNotEmpty) setState(() => propositions = []);
  }

  void _chercher(String saisie) {
    _joindre();
    attente?.cancel();
    final q = saisie.trim();
    final n = ++tour;
    if (aLaMain || q.length < 3) {
      if (propositions.isNotEmpty) setState(() => propositions = []);
      return;
    }
    attente = Timer(const Duration(milliseconds: 250), () async {
      try {
        final r = await http.get(Uri.https('data.geopf.fr', '/geocodage/search/', {'q': q, 'limit': '5', 'autocomplete': '1'})).timeout(const Duration(seconds: 8));
        if (!mounted || n != tour || !fRue.hasFocus || r.statusCode != 200) return;
        final liste = <Map<String, String>>[];
        for (final f in (jsonDecode(utf8.decode(r.bodyBytes))['features'] as List? ?? [])) {
          final p = f['properties'] as Map? ?? {};
          if (p['name'] != null) liste.add({'rue': '${p['name']}', 'cp': '${p['postcode'] ?? ''}', 'ville': '${p['city'] ?? ''}'});
        }
        setState(() => propositions = liste);
      } catch (_) {
        // pas de réseau ou service indisponible : le client saisit à la main
      }
    });
  }

  void _choisir(Map<String, String> a) {
    rue.text = a['rue']!;
    cp.text = a['cp']!;
    ville.text = a['ville']!;
    _joindre();
    _fermer();
    FocusManager.instance.primaryFocus?.unfocus();
    widget.onFin?.call();
  }

  Widget _case(String label, TextEditingController c, FocusNode f, {String aide = '', TextInputType type = TextInputType.text, ValueChanged<String>? change}) =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: texte(13, w: FontWeight.w700)),
        const SizedBox(height: 6),
        TextField(
          controller: c,
          focusNode: f,
          keyboardType: type,
          onChanged: change ?? (_) => _joindre(),
          style: texte(15),
          decoration: InputDecoration(
            isDense: true,
            hintText: aide,
            hintStyle: texte(15, c: const Color(0xFF9AA295)),
            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
            enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: kT, width: 1.5)),
            focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: kN, width: 2)),
          ),
        ),
      ]);

  Widget _menu() => TextFieldTapRegion(
        child: Container(
          margin: const EdgeInsets.only(top: 4),
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: kN, width: 1.5)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (var i = 0; i < propositions.length; i++)
              InkWell(
                onTap: () => _choisir(propositions[i]),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                  decoration: BoxDecoration(color: i == 0 ? const Color(0xFFE9FFD9) : Colors.white, border: const Border(bottom: BorderSide(color: Color(0xFFEEF1EA)))),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(propositions[i]['rue']!, style: texte(14, w: FontWeight.w600)),
                    Text('${propositions[i]['cp']} ${propositions[i]['ville']}', style: texte(12, c: kG)),
                  ]),
                ),
              ),
            InkWell(
              onTap: () {
                aLaMain = true;
                _fermer();
                fCp.requestFocus();
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                child: Text('Saisir l’adresse à la main', style: texte(14, w: FontWeight.w500).copyWith(decoration: TextDecoration.underline)),
              ),
            ),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) => Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onFocusChange: (dedans) {
          if (!dedans) widget.onFin?.call();
        },
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _case('Rue', rue, fRue, aide: 'Numéro et nom de la rue', type: TextInputType.streetAddress, change: _chercher),
          if (propositions.isNotEmpty) _menu(),
          const SizedBox(height: 12),
          Row(children: [
            SizedBox(width: 120, child: _case('Code postal', cp, fCp, aide: '85…', type: TextInputType.number)),
            const SizedBox(width: 12),
            Expanded(child: _case('Ville', ville, fVille, aide: 'Ville')),
          ]),
        ]),
      );
}
