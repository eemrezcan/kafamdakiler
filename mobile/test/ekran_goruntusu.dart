import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Screenshots of the screens from the widget tests (K-0040 hand-over: Bugün, the form, the hour-by-hour view, Takvim). Nothing is
/// compared and nothing is written in a normal run; with `KD_EKRAN=<folder>` set each call writes `<folder>/<ad>.png`, drawn with
/// real fonts (Roboto of the Flutter SDK, Material and Lucide icons) instead of the test font's blocks.
///
/// The widget under test must sit inside a [RepaintBoundary] with [ekranAnahtari] (see [EkranSarmalayici]).
final ekranAnahtari = GlobalKey();

String? get _klasor => Platform.environment['KD_EKRAN'];

bool _fontlarYuklendi = false;

Future<void> _fontlariYukle() async {
  if (_fontlarYuklendi) return;
  _fontlarYuklendi = true;
  final kok = Platform.environment['FLUTTER_ROOT'] ?? '${Platform.environment['HOME']}/development/flutter';
  final klasor = '$kok/bin/cache/artifacts/material_fonts';
  Future<void> yukle(String aile, List<String> dosyalar) async {
    final yukleyici = FontLoader(aile);
    for (final d in dosyalar) {
      final dosya = File('$klasor/$d');
      if (dosya.existsSync()) yukleyici.addFont(Future.value(ByteData.sublistView(dosya.readAsBytesSync())));
    }
    await yukleyici.load();
  }

  await yukle('Roboto', ['Roboto-Regular.ttf']);
  await yukle('MaterialIcons', ['MaterialIcons-Regular.otf']);
  // The theme asks google_fonts for Inter by the names it gives the weights; Roboto stands in for them here.
  await yukle('Inter-Regular', ['Roboto-Regular.ttf']);
  await yukle('Inter-Medium', ['Roboto-Medium.ttf']);
  await yukle('Inter-SemiBold', ['Roboto-Bold.ttf']);
  await yukle('Inter_regular', ['Roboto-Regular.ttf']);
  await yukle('Inter_500', ['Roboto-Medium.ttf']);
  await yukle('Inter_600', ['Roboto-Bold.ttf']);
  await yukle('Inter_700', ['Roboto-Bold.ttf']);
  final lucide = File('${Platform.environment['HOME']}/.pub-cache/hosted/pub.dev/lucide_icons_flutter-4.0.1/assets/lucide.ttf');
  if (lucide.existsSync()) {
    final y = FontLoader('packages/lucide_icons_flutter/Lucide')..addFont(Future.value(ByteData.sublistView(lucide.readAsBytesSync())));
    await y.load();
  }
}

/// Call before `pumpWidget` of a screenshot test.
Future<void> ekranHazirla() async {
  if (_klasor == null) return;
  await _fontlariYukle();
}

/// Wraps [child] so [ekranGoruntusu] can find it.
class EkranSarmalayici extends StatelessWidget {
  const EkranSarmalayici({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => RepaintBoundary(key: ekranAnahtari, child: child);
}

/// Writes the picture of the screen as `<KD_EKRAN>/<ad>.png`; nothing happens without `KD_EKRAN`.
Future<void> ekranGoruntusu(WidgetTester tester, String ad) async {
  final klasor = _klasor;
  if (klasor == null) return;
  await tester.pump(const Duration(milliseconds: 300));
  await tester.runAsync(() async {
    final sinir = ekranAnahtari.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final resim = await sinir.toImage(pixelRatio: 2);
    final bytes = (await resim.toByteData(format: ui.ImageByteFormat.png))!;
    Directory(klasor).createSync(recursive: true);
    File('$klasor/$ad.png').writeAsBytesSync(bytes.buffer.asUint8List());
  });
}
