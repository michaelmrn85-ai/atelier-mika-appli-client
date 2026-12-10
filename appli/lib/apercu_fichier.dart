import 'dart:io';

import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';
import 'package:pdfx/pdfx.dart';

import 'ajuster.dart';
import 'theme.dart';

/// Aperçu du fichier local qui sera envoyé avec la commande.
class ApercuFichier extends StatefulWidget {
  final String chemin, nom;
  const ApercuFichier({super.key, required this.chemin, required this.nom});

  @override
  State<ApercuFichier> createState() => _ApercuFichierState();
}

class _ApercuFichierState extends State<ApercuFichier> {
  PdfControllerPinch? _pdf;

  @override
  void initState() {
    super.initState();
    if (widget.chemin.toLowerCase().endsWith('.pdf')) {
      _pdf = PdfControllerPinch(document: PdfDocument.openFile(widget.chemin));
    }
  }

  @override
  void dispose() {
    _pdf?.dispose();
    super.dispose();
  }

  Future<void> _ouvrirAvec() async {
    String? erreur;
    try {
      final resultat = await OpenFilex.open(widget.chemin);
      erreur = switch (resultat.type) {
        ResultType.done => null,
        ResultType.noAppToOpen =>
          'Aucune application installée ne peut lire ce format.',
        _ => 'Impossible d’ouvrir ce fichier.',
      };
    } catch (_) {
      erreur = 'Impossible d’ouvrir ce fichier.';
    }
    if (mounted && erreur != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(erreur)));
    }
  }

  Widget _ouvertureExterne(String message) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(message, textAlign: TextAlign.center, style: texte(14)),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _ouvrirAvec,
              icon: const Icon(Icons.open_in_new),
              label: const Text('Ouvrir avec…'),
            ),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final pdf = _pdf;
    return Scaffold(
      backgroundColor: const Color(0xFFF4F6F2),
      appBar: Haut(
          titreTxt: 'Aperçu du fichier',
          sousTitre: widget.nom,
          retour: true,
          panier: false),
      body: pdf != null
          ? PdfViewPinch(
              controller: pdf,
              builders: PdfViewPinchBuilders<Object?>(
                options: null,
                errorBuilder: (_, __) =>
                    _ouvertureExterne('Impossible d’afficher ce PDF.'),
              ),
            )
          : estImageFichier(widget.chemin)
              ? InteractiveViewer(
                  maxScale: 5,
                  child: Center(
                    child: Image.file(
                      File(widget.chemin),
                      fit: BoxFit.contain,
                      errorBuilder: (_, __, ___) => _ouvertureExterne(
                          'Impossible d’afficher cette image.'),
                    ),
                  ),
                )
              : _ouvertureExterne(
                  'Ce format s’ouvre avec une application compatible sur votre appareil.'),
    );
  }
}
