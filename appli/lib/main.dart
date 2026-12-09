import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'theme.dart';
import 'splash.dart';
import 'connexion.dart';
import 'shell.dart';
import 'api.dart';
import 'etat.dart';
import 'vitrine.dart';
import 'horaires.dart';
import 'notif.dart';
import 'push.dart';
import 'miseajour.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle.light);
  Notif.demarrer();
  runApp(const AtelierMika());
  Future.delayed(const Duration(seconds: 4), () => MiseAJour.verifier(() => navCle.currentContext, 'd’Atelier Mika'));
}

class AtelierMika extends StatelessWidget {
  const AtelierMika({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Atelier Mika',
        navigatorKey: navCle,
        debugShowCheckedModeBanner: false,
        theme: theme(),
        home: const Demarrage(),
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
    _suite();
  }

  Future<void> _suite() async {
    await Api.init();
    final prefs = await SharedPreferences.getInstance();
    etat.charger();
    Horaires.i.charger();
    Vitrine.i.charger();
    Notif.autoriser();
    Push.demarrer();
    await Future.delayed(const Duration(milliseconds: 4600));
    if (!mounted) return;
    final deja = prefs.getBool('acces') ?? false;
    Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => deja ? const Coquille() : const Connexion()));
  }

  @override
  Widget build(BuildContext context) => const Splash();
}
