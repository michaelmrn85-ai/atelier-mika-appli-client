import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'theme.dart';
import 'etat.dart';
import 'api.dart';
import 'commun.dart';

/// Demande de devis (brochures, cartes de fidélité…) : arrive dans la Gestion comme sur le site
class Devis extends StatefulWidget {
  final String produit;
  const Devis({super.key, required this.produit});
  @override
  State<Devis> createState() => _DevisState();
}

class _DevisState extends State<Devis> {
  final qte = TextEditingController(), detail = TextEditingController(), email = TextEditingController(), tel = TextEditingController(), nom = TextEditingController();
  bool envoi = false, fait = false;
  String? erreur;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) => setState(() {
          final pr = etat.profil;
          email.text = pr != null ? etat.emailCommande : (p.getString('visiteur_email') ?? '');
          tel.text = pr != null ? etat.telCommande : (p.getString('visiteur_tel') ?? '');
          nom.text = pr != null ? (pr['nom'] ?? '').toString() : (p.getString('visiteur_nom') ?? '');
        }));
  }

  Future<void> _envoyer() async {
    if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$').hasMatch(email.text.trim())) return setState(() => erreur = 'Votre e-mail est obligatoire pour recevoir votre devis.');
    if (tel.text.replaceAll(RegExp(r'\D'), '').length < 9) return setState(() => erreur = 'Votre numéro de téléphone est obligatoire.');
    setState(() {
      envoi = true;
      erreur = null;
    });
    final r = await Api.envoyer('/api/upload', {
      'meta': '[]',
      'support': jsonEncode({'type': widget.produit, 'quantite': int.tryParse(qte.text.trim()) ?? 0, 'detail': detail.text.trim()}),
      'panierId': await Api.panierId(),
      'parcours': 'devis',
      'intention': 'devis',
    }, null, null);
    if (!r.ok || r.m['id'] == null) {
      if (mounted) setState(() {
        envoi = false;
        erreur = r.erreur;
      });
      return;
    }
    final p = etat.profil ?? {};
    final f = await Api.post('/api/orders/${r.m['id']}/finaliser', {
      'nom': nom.text.trim(), 'email': email.text.trim(), 'telephone': tel.text.trim(),
      'typeClient': (p['type'] ?? 'particulier').toString(), 'mode': 'devis', 'notes': 'Demande faite depuis l’appli Android',
    });
    if (!mounted) return;
    setState(() {
      envoi = false;
      fait = f.ok;
      erreur = f.ok ? null : f.erreur;
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: Haut(titreTxt: 'Demande de devis', retour: true, panier: false),
        body: fait
            ? Padding(
                padding: const EdgeInsets.all(28),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Container(width: 76, height: 76, decoration: const BoxDecoration(color: kN, shape: BoxShape.circle), child: const Icon(Icons.check, color: kV, size: 40)),
                  espace(14),
                  Text('Demande envoyée', style: titre(24)),
                  espace(8),
                  Text('L’atelier vous répond par e-mail avec votre devis pour : ${widget.produit}.', textAlign: TextAlign.center, style: texte(14.5, c: kG)),
                ]),
              )
            : ListView(padding: const EdgeInsets.all(16), children: [
                Text(widget.produit, style: titre(22)),
                espace(6),
                Text('Ce produit se chiffre sur mesure : décrivez votre besoin, l’atelier vous envoie un devis.', style: texte(14, c: kG)),
                espace(16),
                Champ('Quantité souhaitée', qte, type: TextInputType.number),
                espace(12),
                Champ('Précisions (format, papier, finitions…)', detail),
                espace(12),
                Champ('Nom', nom),
                espace(12),
                Champ('E-mail', email, requis: true, type: TextInputType.emailAddress),
                espace(12),
                Champ('Téléphone', tel, requis: true, type: TextInputType.phone),
                if (erreur != null) ...[espace(12), Text(erreur!, style: texte(13, c: const Color(0xFFB3261E), w: FontWeight.w700))],
              ]),
        bottomNavigationBar: fait
            ? BarreBouton(BoutonVert('Retour au catalogue', () => Navigator.of(context).pop()))
            : BarreBouton(envoi ? const SizedBox(height: 54, child: Center(child: CircularProgressIndicator(color: kN))) : BoutonVert('Envoyer ma demande', _envoyer)),
      );
}
