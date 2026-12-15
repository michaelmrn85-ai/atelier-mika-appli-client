import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'api.dart';
import 'commun.dart';
import 'theme.dart';

/// Pop-up d'événement (maquette validée le 12/12/2026). Tout vient de la Gestion (Paramétrage → Événement) : photo, textes, lien, dates.
/// Aucune copie dans l'appli : si la Gestion ne donne rien, rien ne s'affiche.
class Evenement {
  final String id, photo, etiquette, titre, ligne, lien, bouton;
  Evenement(this.id, this.photo, this.etiquette, this.titre, this.ligne, this.lien, this.bouton);

  /// Tous les événements actifs du moment, dans l'ordre donné par la Gestion (par date d'événement)
  static Future<List<Evenement>> lireTous() async {
    try {
      final r = await Api.get('/api/appli/evenement', silencieux: true);
      if (!r.ok) return [];
      final liste = r.m['evenements'] is List ? r.m['evenements'] as List : (r.m['evenement'] is Map ? [r.m['evenement']] : const []);
      final out = <Evenement>[];
      for (final e in liste) {
        if (e is! Map) continue;
        final titre = '${e['titre'] ?? ''}'.trim(), photo = '${e['photo'] ?? ''}';
        if (titre.isEmpty || photo.isEmpty) continue;
        out.add(Evenement('${e['id'] ?? ''}', '${Api.base}$photo', '${e['etiquette'] ?? ''}'.trim(), titre, '${e['ligne'] ?? ''}'.trim(), '${e['lien'] ?? ''}'.trim(), '${e['bouton'] ?? ''}'.trim()));
      }
      return out;
    } catch (_) {
      return [];
    }
  }
}

String _jour() {
  final d = DateTime.now().toUtc().add(const Duration(hours: 1));
  return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

/// Les événements s'enchaînent, 4 secondes chacun, dans l'ordre de leur date
Future<void> montrerEvenements(BuildContext context, List<Evenement> liste) async {
  for (final e in liste) {
    if (!context.mounted) return;
    await montrerEvenement(context, e);
  }
}

/// Une fois par jour (et de nouveau si la Gestion le modifie), juste après le chargement : 4 secondes, ou la croix en haut à droite
Future<void> montrerEvenement(BuildContext context, Evenement? e) async {
  if (e == null) return;
  final marque = '${e.id}|${_jour()}';
  try {
    final p = await SharedPreferences.getInstance();
    if (p.getString('mkEvtNon') == e.id) return;
    if (p.getString('mkEvtVu') == marque) return;
    await p.setString('mkEvtVu', marque);
  } catch (_) {}
  if (!context.mounted) return;
  await showDialog(context: context, barrierDismissible: true, barrierColor: const Color(0xA60D0F0D), builder: (_) => _PopupEvenement(e));
}

class _PopupEvenement extends StatefulWidget {
  final Evenement e;
  const _PopupEvenement(this.e);
  @override
  State<_PopupEvenement> createState() => _PopupEvenementState();
}

class _PopupEvenementState extends State<_PopupEvenement> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 4))
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed && mounted) Navigator.of(context).maybePop();
    })
    ..forward();

  bool _non = false;

  Future<void> _nePlus(bool v) async {
    setState(() => _non = v);
    try {
      final p = await SharedPreferences.getInstance();
      if (v) { await p.setString('mkEvtNon', widget.e.id); } else if (p.getString('mkEvtNon') == widget.e.id) { await p.remove('mkEvtNon'); }
    } catch (_) {}
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final e = widget.e;
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 22, vertical: 24),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: Container(
          decoration: const BoxDecoration(color: Colors.white, border: Border(top: BorderSide(color: kV, width: 5))),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Stack(children: [
              Container(
                width: double.infinity,
                color: const Color(0xFFF2F4EE),
                constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.6),
                child: ImgSrv(e.photo, width: double.infinity, fit: BoxFit.contain, errorBuilder: (_, __, ___) => Container(height: 200, color: kD)),
              ),
              Positioned(
                top: 10,
                right: 10,
                child: GestureDetector(
                  onTap: () => Navigator.of(context).pop(),
                  child: Container(
                    width: 36,
                    height: 36,
                    decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle, boxShadow: [BoxShadow(color: Color(0x40000000), blurRadius: 8, offset: Offset(0, 2))]),
                    child: const Icon(Icons.close, size: 20, color: kN),
                  ),
                ),
              ),
            ]),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 0),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (e.etiquette.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    decoration: BoxDecoration(color: kV, borderRadius: BorderRadius.circular(99)),
                    child: Text(e.etiquette, style: texte(11, c: kN, w: FontWeight.w800)),
                  ),
                const SizedBox(height: 10),
                Text(e.titre, style: titre(21).copyWith(height: 1.15)),
                if (e.ligne.isNotEmpty) ...[const SizedBox(height: 4), Text(e.ligne, style: texte(13.5, c: kG))],
              ]),
            ),
            if (e.lien.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 0),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: kN, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 14), shape: const StadiumBorder()),
                    onPressed: () => launchUrl(Uri.parse(e.lien), mode: LaunchMode.externalApplication),
                    child: Text(e.bouton.isEmpty ? 'Je m’inscris' : e.bouton, style: titre(15, c: Colors.white)),
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 6, 18, 0),
              child: InkWell(
                onTap: () => _nePlus(!_non),
                child: Row(children: [
                  Checkbox(value: _non, activeColor: kN, checkColor: kV, onChanged: (v) => _nePlus(v ?? false)),
                  Expanded(child: Text('Ne plus afficher ce message', style: texte(13, c: kG, w: FontWeight.w600))),
                ]),
              ),
            ),
            const SizedBox(height: 4),
            AnimatedBuilder(
              animation: _c,
              builder: (_, __) => Align(alignment: Alignment.centerLeft, child: FractionallySizedBox(widthFactor: 1 - _c.value, child: Container(height: 5, color: kV))),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Écran de chargement : le M d'Atelier Mika qui pulse, tant que la Gestion n'a pas répondu et que les images de l'accueil ne sont pas toutes là
class EcranChargement extends StatefulWidget {
  const EcranChargement({super.key});
  @override
  State<EcranChargement> createState() => _EcranChargementState();
}

class _EcranChargementState extends State<EcranChargement> with SingleTickerProviderStateMixin {
  late final AnimationController _p = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200))..repeat(reverse: true);
  @override
  void dispose() {
    _p.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Container(
        color: Colors.white,
        alignment: Alignment.center,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ScaleTransition(
            scale: Tween<double>(begin: 0.92, end: 1.05).animate(CurvedAnimation(parent: _p, curve: Curves.easeInOut)),
            child: SvgPicture.asset('assets/logo/m-noir-vert.svg', width: 130),
          ),
          const SizedBox(height: 26),
          SizedBox(
            width: 150,
            height: 5,
            child: ClipRRect(borderRadius: BorderRadius.circular(3), child: const LinearProgressIndicator(color: kV, backgroundColor: Color(0xFFE8ECE4))),
          ),
        ]),
      );
}
