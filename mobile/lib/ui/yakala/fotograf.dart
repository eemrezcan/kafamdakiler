import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/widgets.dart';

/// Picks a photo from the camera or the gallery and returns its path, or null when nothing was chosen. Replaced in tests.
typedef FotografSecici = Future<String?> Function(ImageSource kaynak);

Future<String?> telefondanFotograf(ImageSource kaynak) async =>
    (await ImagePicker().pickImage(source: kaynak, maxWidth: 1600, imageQuality: 85))?.path;

/// Asks "Kamera" or "Galeri" and picks. A refused permission or a broken camera is said in a line and writing goes on.
Future<String?> fotografSor(BuildContext context, FotografSecici sec) async {
  final mesaj = ScaffoldMessenger.of(context);
  final kaynak = await showModalBottomSheet<ImageSource>(
    context: context,
    builder: (context) => SafeArea(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              key: const ValueKey('foto-kamera'),
              minTileHeight: 56,
              leading: const Icon(LucideIcons.camera),
              title: const Text('Kamera'),
              onTap: () => Navigator.pop(context, ImageSource.camera),
            ),
            ListTile(
              key: const ValueKey('foto-galeri'),
              minTileHeight: 56,
              leading: const Icon(LucideIcons.images),
              title: const Text('Galeri'),
              onTap: () => Navigator.pop(context, ImageSource.gallery),
            ),
          ],
        ),
      ),
    ),
  );
  if (kaynak == null) return null;
  try {
    return await sec(kaynak);
  } on PlatformException catch (e) {
    mesaj
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(e.code.contains('denied')
            ? '${kaynak == ImageSource.camera ? 'Kamera' : 'Galeri'} izni verilmedi. Telefonun ayarlarından izin verebilirsin; yazarak devam edebilirsin.'
            : 'Fotoğraf alınamadı. Kamera ya da galeri iznini kontrol et.'),
      ));
    return null;
  }
}

/// A capture's photo: the phone's copy while it waits, else the server's file.
class YakalamaFotografi extends StatelessWidget {
  const YakalamaFotografi({super.key, this.yol, this.dosyaId, this.fit = BoxFit.cover});

  final String? yol;
  final String? dosyaId;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    final sunucudaki = ApiResim(dosyaId: dosyaId, fit: fit);
    final yerel = yol;
    if (yerel == null) return sunucudaki;
    return Image.file(File(yerel), fit: fit, gaplessPlayback: true, errorBuilder: (_, _, _) => sunucudaki);
  }
}

/// The small picture of a row; a tap shows it large, "Kapat" leaves.
class KucukFotograf extends StatelessWidget {
  const KucukFotograf({super.key, this.yol, this.dosyaId});

  final String? yol;
  final String? dosyaId;

  void _buyut(BuildContext context) => showDialog<void>(
        context: context,
        builder: (context) => Dialog(
          insetPadding: const EdgeInsets.all(16),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: InteractiveViewer(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 160),
                      child: YakalamaFotografi(yol: yol, dosyaId: dosyaId, fit: BoxFit.contain),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                OutlinedButton(onPressed: () => Navigator.pop(context), child: const Text('Kapat')),
              ],
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      label: 'Fotoğrafı büyüt',
      button: true,
      child: InkWell(
        key: const ValueKey('yakalama-foto'),
        onTap: () => _buyut(context),
        borderRadius: BorderRadius.circular(8),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: SizedBox(width: 96, height: 96, child: YakalamaFotografi(yol: yol, dosyaId: dosyaId)),
        ),
      ),
    );
  }
}
