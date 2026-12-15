import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

/// Photo du serveur gardée sur le téléphone (16/12/2026) : au lancement suivant, elle s'affiche tout de suite, sans téléchargement.
/// - Les photos de l'accueil et des familles sont demandées à la bonne taille (?w=1200) : bien plus légères que l'original.
/// - Une photo déjà sur le téléphone est montrée tout de suite, puis vérifiée une fois par lancement auprès du serveur
///   (If-Modified-Since) : si elle a changé dans la Gestion, la nouvelle version remplace l'ancienne.
class PhotoDisque extends ImageProvider<PhotoDisque> {
  final String url;
  const PhotoDisque(this.url);

  /// Adresse sans le numéro de version (?v=…), qui change toutes les 30 minutes : c'est le nom de la photo sur le téléphone
  String get cle {
    final u = Uri.tryParse(url);
    if (u == null) return url;
    final q = Map.of(u.queryParameters)..remove('v');
    return u.replace(query: q.isEmpty ? '' : Uri(queryParameters: q).query).toString().replaceAll(RegExp(r'\?$'), '');
  }

  /// Adresse téléchargée : les photos de l'accueil et des familles à 1200 px de large
  String get adresse {
    if (!url.contains('/accueil-photo/')) return url;
    final u = Uri.parse(url);
    return u.replace(queryParameters: {...u.queryParameters, 'w': '1200'}).toString();
  }

  @override
  Future<PhotoDisque> obtainKey(ImageConfiguration configuration) => SynchronousFuture<PhotoDisque>(this);

  @override
  ImageStreamCompleter loadImage(PhotoDisque key, ImageDecoderCallback decode) =>
      OneFrameImageStreamCompleter(_charger(decode), informationCollector: () => [DiagnosticsProperty<String>('Photo', url)]);

  Future<ImageInfo> _charger(ImageDecoderCallback decode) async {
    final f = await _fichier();
    Uint8List? octets;
    if (f != null && await f.exists()) {
      try {
        octets = await f.readAsBytes();
        _verifier(f); // en arrière-plan : la photo a-t-elle changé dans la Gestion ?
      } catch (_) {
        octets = null;
      }
    }
    if (octets == null || octets.isEmpty) {
      final r = await http.get(Uri.parse(adresse)).timeout(const Duration(seconds: 25));
      if (r.statusCode != 200 || r.bodyBytes.isEmpty) throw Exception('Photo indisponible (${r.statusCode})');
      octets = r.bodyBytes;
      await _ecrire(f, octets);
    }
    final codec = await decode(await ui.ImmutableBuffer.fromUint8List(octets));
    final frame = await codec.getNextFrame();
    return ImageInfo(image: frame.image);
  }

  static final Set<String> _verifiees = {};
  void _verifier(File f) {
    if (!_verifiees.add(cle)) return;
    () async {
      try {
        final le = await f.lastModified();
        final r = await http.get(Uri.parse(adresse), headers: {'If-Modified-Since': HttpDate.format(le.toUtc())}).timeout(const Duration(seconds: 25));
        if (r.statusCode == 200 && r.bodyBytes.isNotEmpty) {
          await _ecrire(f, r.bodyBytes);
          PaintingBinding.instance.imageCache.evict(this); // la nouvelle version s'affiche au prochain affichage
        }
      } catch (_) {}
    }();
  }

  static Future<void> _ecrire(File? f, Uint8List o) async {
    if (f == null) return;
    try {
      final tmp = File('${f.path}.tmp');
      await tmp.writeAsBytes(o, flush: true);
      await tmp.rename(f.path);
    } catch (_) {}
  }

  static Directory? _dossier;
  Future<File?> _fichier() async {
    try {
      _dossier ??= Directory('${(await getApplicationSupportDirectory()).path}/photos');
      if (!await _dossier!.exists()) await _dossier!.create(recursive: true);
      return File('${_dossier!.path}/${_hache(cle)}.img');
    } catch (_) {
      return null; // pas de dossier : la photo est simplement téléchargée
    }
  }

  /// Nom de fichier stable d'un lancement à l'autre (deux FNV-1a 32 bits)
  static String _hache(String s) {
    int fnv(int h) {
      for (final c in s.codeUnits) {
        h = ((h ^ c) * 0x01000193) & 0xFFFFFFFF;
      }
      return h;
    }

    return '${fnv(0x811c9dc5).toRadixString(16)}${fnv(0x2f6b1a37).toRadixString(16)}';
  }

  @override
  bool operator ==(Object other) => other is PhotoDisque && other.cle == cle;
  @override
  int get hashCode => cle.hashCode;
  @override
  String toString() => 'PhotoDisque("$url")';
}
