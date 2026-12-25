import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'evenement.dart';
import 'theme.dart';
import 'splash.dart';
import 'connexion.dart';
import 'shell.dart';
import 'api.dart';
import 'mesure.dart';
import 'etat.dart';
import 'vitrine.dart';
import 'horaires.dart';
import 'notif.dart';
import 'push.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  Notif.demarrer();
  runApp(const AtelierMika());
  Mesure.demarrer();
}

class AtelierMika extends StatelessWidget {
  const AtelierMika({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Atelier Mika',
        navigatorKey: navCle,
        navigatorObservers: [Mesure.observateur],
        debugShowCheckedModeBanner: false,
        theme: theme(),
        home: const Demarrage(),
        // L'écran « M » recouvre tout seulement au lancement de l'appli ; ensuite (retour de Michaël, 25/12/2026 : « c'est chiant »),
        // un chargement montre juste une fine barre verte sous l'en-tête, sans cacher l'écran ni bloquer les doigts
        builder: (context, child) => Stack(children: [
          if (child != null) child,
          ListenableBuilder(
            listenable: Charge.i,
            builder: (ctx, __) => !Charge.i.visible
                ? const SizedBox.shrink()
                : Charge.i.imagesDuLancement
                    ? const Positioned.fill(child: AbsorbPointer(child: EcranChargement()))
                    : Positioned(
                        top: MediaQuery.of(ctx).padding.top + 56,
                        left: 0,
                        right: 0,
                        child: const IgnorePointer(child: SizedBox(height: 3, child: LinearProgressIndicator(color: kV, backgroundColor: Colors.transparent)))),
          ),
        ]),
      );
}

/// Lancement : animation, puis connexion (ou accueil si le client est déjà passé par la connexion)
class Demarrage extends StatefulWidget {
  const Demarrage({super.key});
  @override
  State<Demarrage> createState() => _DemarrageState();
}

class _DemarrageState extends State<Demarrage> {
  @override
  void initState() {
    super.initState();
    Charge.i.bloque = true;
    _suite();
  }

  Future<void> _suite() async {
    await Api.init();
    final prefs = await SharedPreferences.getInstance();
    etat.charger();
    Horaires.i.charger();
    Vitrine.i.charger();
    Preparation.lancer(); // l'accueil se prépare pendant l'animation
    Notif.autoriser();
    Push.demarrer();
    await Future.delayed(const Duration(milliseconds: 4600));
    if (!mounted) return;
    final deja = prefs.getBool('acces') ?? false;
    if (!deja) Charge.i.bloque = false;
    Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => deja ? const Coquille() : const Connexion()));
  }

  @override
  Widget build(BuildContext context) => const Splash();
}
