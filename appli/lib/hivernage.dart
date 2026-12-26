import 'package:flutter/material.dart';
import 'api.dart';
import 'theme.dart';

/// Mode hivernage (maquette AP validée le 22/12/2026) : du 22 décembre 2026 (avancé, à la demande de Michaël) au 31 décembre 2026 inclus.
/// Restent en vente : documents A5 et A4, plans et affiches, photos, tous les supports de com', cartouches.
/// Reviennent le 1er janvier : impression A3 de documents, livrets et dépliants faits à l'atelier.
/// Retrait à l'atelier provisoire de Montréverd ; particuliers : paiement par carte dans l'appli uniquement.
class Hivernage extends ChangeNotifier {
  Hivernage._();
  static final i = Hivernage._();
  bool? _serveur;
  String adresse = '2 rue des Sabotiers, 85260 Montréverd';
  bool _charge = false;

  /// Date du téléphone en secours, le serveur a le dernier mot (il peut forcer le mode)
  bool get actif {
    if (_serveur != null) return _serveur!;
    final d = DateTime.now(), j = d.year * 10000 + d.month * 100 + d.day;
    return j >= 20261222 && j <= 20261231; // avancé au 22/12 à la demande de Michaël
  }

  Future<void> charger() async {
    if (_charge) return;
    _charge = true;
    final r = await Api.get('/api/hivernage', silencieux: true);
    if (!r.ok) { _charge = false; return; }
    _serveur = r.m['actif'] == true;
    final rt = r.m['retrait'];
    if (rt is Map && '${rt['adresse'] ?? ''}'.isNotEmpty) adresse = '${rt['adresse']}';
    notifyListeners();
  }

  static final _off = RegExp(r'^(livrets|depliants|replie|atelier)\.html|commander\.html\?p=brochure');
  /// Nom du produit qui revient le 1er janvier, ou null s'il reste en vente
  static String? horsSaison(String lien) {
    if (!i.actif || !_off.hasMatch(lien)) return null;
    return lien.startsWith('depliants') || lien.contains('t=depliant') ? 'Dépliants' : 'Livrets et catalogues';
  }
}

/// Bandeau noir de l'accueil
class BandeauHivernage extends StatelessWidget {
  const BandeauHivernage({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Hivernage.i,
        builder: (_, __) => !Hivernage.i.actif
            ? const SizedBox.shrink()
            : Container(
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 14),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(color: kN, borderRadius: BorderRadius.circular(14)),
                child: Text.rich(TextSpan(children: [
                  TextSpan(text: '❄ Mode hivernage · 22 → 31 déc.\n', style: titre(14, c: kV)),
                  TextSpan(text: 'On imprime toujours. Retrait à l’atelier provisoire de Montréverd, paiement par carte dans l’appli.', style: texte(13, c: const Color(0xFFC8CFC5))),
                ])),
              ),
      );
}

/// Visuel grisé + pastille « De retour le 1er janvier »
Widget grisHivernage(String lien, Widget visuel, {bool court = false}) {
  if (Hivernage.horsSaison(lien) == null) return visuel;
  return Stack(children: [
    Opacity(opacity: .5, child: ColorFiltered(colorFilter: const ColorFilter.matrix([.33, .33, .33, 0, 0, .33, .33, .33, 0, 0, .33, .33, .33, 0, 0, 0, 0, 0, 1, 0]), child: visuel)),
    Positioned(
      top: 6,
      left: 6,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(color: kN, borderRadius: BorderRadius.circular(99)),
        child: Text(court ? '❄ 1er janvier' : '❄ De retour le 1er janvier', style: titre(10, c: Colors.white)),
      ),
    ),
  ]);
}

/// Fenêtre « De retour le 1er janvier » avec « Me prévenir au retour »
Future<void> fenetreHivernage(BuildContext context, String nom) => showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => _Prevenir(nom),
    );

class _Prevenir extends StatefulWidget {
  final String nom;
  const _Prevenir(this.nom);
  @override
  State<_Prevenir> createState() => _PrevenirState();
}

class _PrevenirState extends State<_Prevenir> {
  final mail = TextEditingController();
  String? msg;
  bool ok = false, envoi = false;

  Future<void> _go() async {
    final m = mail.text.trim();
    if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$').hasMatch(m)) return setState(() => msg = 'Votre e-mail n’est pas complet.');
    setState(() { envoi = true; msg = null; });
    final r = await Api.post('/api/hivernage/prevenir', {'email': m, 'produit': widget.nom});
    if (!mounted) return;
    setState(() { envoi = false; ok = r.ok; msg = r.ok ? null : 'L’enregistrement n’a pas marché, réessayez.'; });
  }

  @override
  void dispose() {
    mail.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
        child: SafeArea(
          top: false,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Padding(padding: const EdgeInsets.only(top: 3, right: 10), child: Transform(transform: Matrix4.skewX(-0.32), child: Container(width: 6, height: 20, color: kV))),
              Expanded(child: Text('${widget.nom} : de retour le 1er janvier', style: titre(20))),
            ]),
            const SizedBox(height: 8),
            Text('L’atelier est en mode hivernage du 22 au 31 décembre. Ce produit revient le vendredi 1er janvier. Laissez votre e-mail : on vous prévient dès qu’il est de nouveau disponible.', style: texte(14, c: kG)),
            const SizedBox(height: 14),
            if (ok)
              Container(width: double.infinity, padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: kD, borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFF79C043), width: 1.5)), child: Text('✓ C’est noté : vous recevrez un e-mail le 1er janvier.', style: texte(14, w: FontWeight.w700)))
            else ...[
              TextField(controller: mail, keyboardType: TextInputType.emailAddress, autofillHints: const [AutofillHints.email], decoration: const InputDecoration(hintText: 'Votre e-mail')),
              if (msg != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(msg!, style: texte(13, c: const Color(0xFFB3261E), w: FontWeight.w600))),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                height: 50,
                child: ElevatedButton(
                  onPressed: envoi ? null : _go,
                  style: ElevatedButton.styleFrom(elevation: 0, backgroundColor: kV, foregroundColor: kN, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                  child: Text(envoi ? 'Envoi…' : 'Me prévenir au retour', style: titre(15)),
                ),
              ),
            ],
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: OutlinedButton(
                onPressed: () => Navigator.of(context).pop(),
                style: OutlinedButton.styleFrom(side: const BorderSide(color: kN, width: 1.5), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                child: Text('Fermer', style: titre(15)),
              ),
            ),
          ]),
        ),
      );
}
