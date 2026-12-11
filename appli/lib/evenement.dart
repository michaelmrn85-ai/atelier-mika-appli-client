import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'theme.dart';

/// Événement dont Atelier Mika est partenaire : Randonnée La Mogette (Chauché VTT), dimanche 28 février 2027.
/// Montré une seule fois par appareil, juste après le chargement, jusqu'au jour de l'événement.
const _lienInscription = 'https://www.helloasso.com/associations/chauche-vtt/evenements/rando-mogette-2027-chauche-vtt';

DateTime _paris() => DateTime.now().toUtc().add(const Duration(hours: 1));

/// L'événement reste visible jusqu'au 28 février 2027 : carte permanente sur l'accueil, qui rouvre la page à tout moment
bool evenementEnCours() => !_paris().isAfter(DateTime(2027, 2, 28, 23, 59));

Future<void> ouvrirEvenement(BuildContext context) => showDialog(
    context: context, barrierDismissible: false, barrierColor: kN, useSafeArea: false, builder: (_) => const _EcranEvenement());

class CarteEvenement extends StatelessWidget {
  const CarteEvenement({super.key});
  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: () => ouvrirEvenement(context),
        child: Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: kN, borderRadius: BorderRadius.circular(18)),
          child: Row(children: [
            Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(color: kV, borderRadius: BorderRadius.circular(14)),
                child: const Icon(Icons.directions_bike_outlined, size: 28, color: kN)),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Randonnée La Mogette', style: titre(17, c: Colors.white)),
                const SizedBox(height: 2),
                Text('Dimanche 28 février 2027 · Chauché VTT', style: texte(13.5, c: Colors.white70)),
              ]),
            ),
            const Icon(Icons.chevron_right, color: Colors.white),
          ]),
        ),
      );
}

Future<void> montrerEvenement(BuildContext context) async {
  final d = _paris();
  if (d.isAfter(DateTime(2027, 2, 28, 23, 59))) return;
  try {
    final p = await SharedPreferences.getInstance();
    if (p.getBool('mkMogette2027') == true) return;
    await p.setBool('mkMogette2027', true);
  } catch (_) {}
  if (!context.mounted) return;
  await showDialog(
      context: context,
      barrierDismissible: false,
      barrierColor: kN,
      useSafeArea: false,
      builder: (_) => const _EcranEvenement());
}

class _EcranEvenement extends StatelessWidget {
  const _EcranEvenement();

  @override
  Widget build(BuildContext context) {
    return Dialog.fullscreen(
      backgroundColor: kN,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              SvgPicture.asset('assets/logo/logo-complet-blanc-vert.svg', height: 34),
              const Spacer(),
              InkWell(
                onTap: () => Navigator.of(context).pop(),
                borderRadius: BorderRadius.circular(22),
                child: Container(
                  width: 44,
                  height: 44,
                  decoration: const BoxDecoration(color: Color(0xFF1B231E), shape: BoxShape.circle),
                  child: const Icon(Icons.close, color: Colors.white, size: 22),
                ),
              ),
            ]),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(color: kV, borderRadius: BorderRadius.circular(99)),
              child: Text('ATELIER MIKA · PARTENAIRE', style: texte(12, c: kN, w: FontWeight.w800)),
            ),
            const SizedBox(height: 12),
            Text('On soutient la Randonnée La Mogette',
                style: texte(22, c: Colors.white, w: FontWeight.w800).copyWith(height: 1.15)),
            const SizedBox(height: 6),
            Text('Dimanche 28 février 2027 · Chauché · 32ᵉ édition, organisée par Chauché VTT',
                style: texte(14, c: const Color(0xFFC3CBBD))),
            const SizedBox(height: 14),
            Expanded(
              child: Center(
                child: Stack(clipBehavior: Clip.none, alignment: Alignment.bottomCenter, children: [
                  Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: kV, width: 3),
                      boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 24, offset: Offset(0, 10))],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(15),
                      child: Image.asset('assets/img/mogette.jpg', fit: BoxFit.contain),
                    ),
                  ),
                  Positioned(
                    bottom: -14,
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(8, 6, 14, 6),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(99),
                        boxShadow: const [BoxShadow(color: Colors.black45, blurRadius: 12, offset: Offset(0, 5))],
                      ),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Container(
                          width: 26,
                          height: 26,
                          decoration: BoxDecoration(color: kN, borderRadius: BorderRadius.circular(8)),
                          padding: const EdgeInsets.all(4),
                          child: SvgPicture.asset('assets/logo/m-blanc-vert.svg'),
                        ),
                        const SizedBox(width: 8),
                        Text('Imprimé par Atelier Mika', style: texte(12.5, c: kN, w: FontWeight.w800)),
                      ]),
                    ),
                  ),
                ]),
              ),
            ),
            const SizedBox(height: 28),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                style: FilledButton.styleFrom(
                    backgroundColor: kV,
                    foregroundColor: kN,
                    padding: const EdgeInsets.symmetric(vertical: 15),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                onPressed: () => launchUrl(Uri.parse(_lienInscription), mode: LaunchMode.externalApplication),
                child: Text('S’inscrire à la randonnée', style: texte(15, c: kN, w: FontWeight.w800)),
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: Color(0xFF3B463F), width: 2),
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                onPressed: () => Navigator.of(context).pop(),
                child: Text('Continuer vers l’appli', style: texte(14.5, c: Colors.white, w: FontWeight.w700)),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}
