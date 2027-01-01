import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:in_app_update/in_app_update.dart';

/// Pop-up « Mise à jour disponible » (Google Play) : au démarrage, si une version plus récente est publiée,
/// bouton « Mettre à jour » (téléchargement par Google Play) puis « Redémarrer » pour l'installer.
class MiseAJour {
  static bool _deja = false;

  static Future<void> verifier(BuildContext? Function() contexte, String de) async {
    if (_deja || !Platform.isAndroid) return;
    _deja = true;
    try {
      final info = await InAppUpdate.checkForUpdate();
      if (info.updateAvailability != UpdateAvailability.updateAvailable) return;
      final ctx = contexte();
      if (ctx == null || !ctx.mounted) return;
      final go = await showDialog<bool>(context: ctx, builder: (_) => _Pop(prete: false, de: de));
      if (go != true) return;
      late StreamSubscription<InstallStatus> abo;
      abo = InAppUpdate.installUpdateListener.listen((s) async {
        if (s != InstallStatus.downloaded) return;
        await abo.cancel();
        final c2 = contexte();
        if (c2 == null || !c2.mounted) return;
        final re = await showDialog<bool>(context: c2, builder: (_) => _Pop(prete: true, de: de));
        if (re == true) await InAppUpdate.completeFlexibleUpdate();
      });
      await InAppUpdate.startFlexibleUpdate();
    } catch (_) {
      // pas installée depuis Google Play, ou Play indisponible : aucun pop-up
    }
  }
}

class _Pop extends StatelessWidget {
  final bool prete;
  final String de;
  const _Pop({required this.prete, required this.de});
  static const _noir = Color(0xFF0D0F0D), _vert = Color(0xFF79FF22), _gris = Color(0xFF4A4F4A);

  @override
  Widget build(BuildContext context) => Dialog(
        backgroundColor: Colors.white,
        insetPadding: const EdgeInsets.symmetric(horizontal: 28),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400), // tablette et Chromebook : carte compacte au milieu, pas sur toute la largeur
          child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 14),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 50, height: 50,
              decoration: const BoxDecoration(color: _noir, shape: BoxShape.circle),
              child: Icon(prete ? Icons.refresh : Icons.download, color: _vert, size: 26),
            ),
            const SizedBox(height: 14),
            Text(prete ? 'Mise à jour installée' : 'Mise à jour disponible',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: _noir)),
            const SizedBox(height: 8),
            Text(
                prete
                    ? 'La mise à jour est téléchargée. Redémarre l’appli pour l’utiliser.'
                    : 'Une nouvelle version $de est prête. Mets à jour pour profiter des dernières nouveautés.',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 14, height: 1.4, color: _gris)),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                style: FilledButton.styleFrom(
                    backgroundColor: _noir, foregroundColor: _vert,
                    padding: const EdgeInsets.symmetric(vertical: 14), shape: const StadiumBorder()),
                onPressed: () => Navigator.pop(context, true),
                child: Text(prete ? 'Redémarrer' : 'Mettre à jour',
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: _vert)),
              ),
            ),
            if (!prete)
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Plus tard', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: _gris)),
              ),
          ]),
        ),
        ),
      );
}
