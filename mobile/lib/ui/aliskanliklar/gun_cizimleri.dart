import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat, NumberFormat;

import '../../data/models/gun.dart';
import '../../utils/aliskanlik_gorunum.dart';
import '../../utils/dogrulama.dart';
import '../../utils/metin.dart';

/// A panel of the habit's page (web `.kd-panel`): a small uppercase heading, an optional action on the right, the content.
class Panel extends StatelessWidget {
  const Panel({super.key, required this.baslik, required this.child, this.sonda});

  final String baslik;
  final Widget child;
  final Widget? sonda;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final ad = Text(
      trBuyuk(baslik),
      style: tema.textTheme.labelMedium?.copyWith(color: tema.colorScheme.onSurfaceVariant, letterSpacing: 0.8),
    );
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (sonda == null)
              ad
            else
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [ad, sonda!],
              ),
            const SizedBox(height: 12),
            child,
          ],
        ),
      ),
    );
  }
}

/// How many weeks the day map shows on a phone.
const haritaHaftasi = 5;

/// The last five weeks: seven rows (Monday first), a week per column, and the meaning of the colours.
class GunHaritasi extends StatelessWidget {
  const GunHaritasi({super.key, required this.gunler, required this.olusturulma, this.birim, required this.renk});

  /// Oldest first, ending today.
  final List<Gun> gunler;
  final DateTime olusturulma;
  final String? birim;
  final Color renk;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final bugun = gunler.last.tarih;
    final ilkPazartesi = bugun.subtract(Duration(days: bugun.weekday - 1 + 7 * (haritaHaftasi - 1)));
    final gorunen = {for (final g in gunler) if (!g.tarih.isBefore(ilkPazartesi)) g.tarih: g};

    BoxDecoration kutu(GunDurumu d) {
      final cizgi = tema.colorScheme.outlineVariant;
      return BoxDecoration(
        borderRadius: BorderRadius.circular(2),
        border: d == GunDurumu.planliDegil ? Border.all(color: cizgi) : null,
        color: switch (d) {
          GunDurumu.tamam => renk,
          GunDurumu.kismen => renk.withValues(alpha: 0.45),
          GunDurumu.yapilmadi => tema.colorScheme.outline.withValues(alpha: 0.35),
          GunDurumu.planliDegil => null,
          GunDurumu.yoktu => cizgi.withValues(alpha: cizgi.a * 0.25),
        },
      );
    }

    Widget hucre(DateTime tarih) {
      final g = gorunen[tarih];
      if (g == null) return const SizedBox.shrink();
      final d = gunDurumu(g, olusturulma);
      return Tooltip(
        message: '${DateFormat('d MMM, EEEE', 'tr').format(tarih)}: ${sayiMetni(g.miktar)} ${birim ?? ''}'.trimRight(),
        child: DecoratedBox(key: ValueKey('harita-${tarih.month}-${tarih.day}-${d.name}'), decoration: kutu(d), child: const SizedBox.expand()),
      );
    }

    Widget aciklama(GunDurumu d, String metin) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(width: 12, height: 12, decoration: kutu(d)),
            const SizedBox(width: 6),
            Text(metin, style: tema.textTheme.bodySmall?.copyWith(color: tema.colorScheme.onSurfaceVariant)),
          ],
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var gun = 0; gun < 7; gun++)
          Padding(
            padding: const EdgeInsets.only(bottom: 3),
            child: Row(
              children: [
                for (var hafta = 0; hafta < haritaHaftasi; hafta++) ...[
                  if (hafta > 0) const SizedBox(width: 3),
                  SizedBox.square(dimension: 34, child: hucre(ilkPazartesi.add(Duration(days: 7 * hafta + gun)))),
                ],
              ],
            ),
          ),
        const SizedBox(height: 9),
        Wrap(
          spacing: 16,
          runSpacing: 6,
          children: [
            aciklama(GunDurumu.tamam, 'hedef tamam'),
            aciklama(GunDurumu.kismen, 'kısmen'),
            aciklama(GunDurumu.yapilmadi, 'yapılmadı'),
            aciklama(GunDurumu.planliDegil, 'planlı değil'),
          ],
        ),
      ],
    );
  }
}

/// The amount of each day as bars with the dashed goal line; drawn by hand, the app has no chart package.
class MiktarGrafigi extends StatelessWidget {
  const MiktarGrafigi({super.key, required this.gunler, this.hedef, required this.birim, required this.renk});

  final List<Gun> gunler;
  final double? hedef;
  final String birim;
  final Color renk;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final soluk = tema.colorScheme.onSurfaceVariant;
    final stil = (tema.textTheme.bodySmall ?? const TextStyle()).copyWith(color: soluk, fontSize: 11);
    Widget anahtar(Widget simge, String metin) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [simge, const SizedBox(width: 6), Text(metin, style: stil)],
        );
    return Column(
      children: [
        if (hedef != null)
          Wrap(
            spacing: 16,
            children: [
              anahtar(Container(width: 24, height: 10, color: renk), birim),
              anahtar(CustomPaint(size: const Size(24, 2), painter: _KesikCizgi(soluk)), 'Hedef'),
            ],
          ),
        const SizedBox(height: 8),
        Semantics(
          label: 'Son 30 günün günlük miktar grafiği',
          child: SizedBox(
            height: 160,
            width: double.infinity,
            child: CustomPaint(
              key: const ValueKey('miktar-grafigi'),
              painter: GrafikCizici(
                miktarlar: [for (final g in gunler) g.miktar],
                etiketler: [for (final g in gunler) DateFormat('d MMM', 'tr').format(g.tarih)],
                hedef: hedef,
                renk: renk,
                cizgi: tema.colorScheme.outlineVariant,
                hedefRengi: soluk,
                stil: stil,
                olcek: MediaQuery.textScalerOf(context),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _KesikCizgi extends CustomPainter {
  const _KesikCizgi(this.renk);

  final Color renk;

  @override
  void paint(Canvas canvas, Size size) => _kesikCiz(canvas, Offset(0, size.height / 2), size.width, renk);

  @override
  bool shouldRepaint(_KesikCizgi eski) => eski.renk != renk;
}

void _kesikCiz(Canvas canvas, Offset bas, double uzunluk, Color renk) {
  final boya = Paint()
    ..color = renk
    ..strokeWidth = 1.5;
  for (var x = 0.0; x < uzunluk; x += 9) {
    canvas.drawLine(bas.translate(x, 0), bas.translate(math.min(x + 5, uzunluk), 0), boya);
  }
}

/// The app's own chart: bars or a line over equal slots, an optional dashed target and faded single points. A missing value
/// (null) draws nothing, and breaks the line.
class GrafikCizici extends CustomPainter {
  const GrafikCizici({
    required this.miktarlar,
    required this.etiketler,
    required this.hedef,
    required this.renk,
    required this.cizgi,
    required this.hedefRengi,
    required this.stil,
    required this.olcek,
    this.cizgiGrafik = false,
    this.noktalar,
    this.sifirdan = true,
    this.tamSayi = false,
    this.etiketAraligi = 7,
  });

  final List<double?> miktarlar;
  final List<String> etiketler;
  final double? hedef;
  final Color renk;
  final Color cizgi;
  final Color hedefRengi;
  final TextStyle stil;
  final TextScaler olcek;

  /// A line through the values instead of bars.
  final bool cizgiGrafik;

  /// Single measurements behind the line, drawn as faded dots.
  final List<double?>? noktalar;

  /// Whether the value axis starts at zero; a weight line does not.
  final bool sifirdan;

  /// Counts: the axis shows whole numbers only.
  final bool tamSayi;

  /// A date under every this many slots, counted back from the last one; 1 lets the widths decide.
  final int etiketAraligi;

  List<double> get _degerler => [
        for (final v in [...miktarlar, ...?noktalar, hedef]) ?v,
      ];

  /// The bottom of the value axis.
  double get dip {
    final degerler = _degerler;
    if (sifirdan || degerler.isEmpty) return 0;
    final en = degerler.reduce(math.min), enCok = degerler.reduce(math.max);
    return math.max(0, (en - math.max(1, (enCok - en) * 0.1)).floorToDouble());
  }

  /// The top of the value axis: the largest amount or the goal.
  double get tavan {
    final en = _degerler.fold<double>(0, math.max);
    if (!sifirdan) return (en + math.max(1, (en - dip) * 0.1)).ceilToDouble();
    if (tamSayi) return math.max(2, (en / 2).ceil() * 2).toDouble();
    if (en < 100) return en <= 0 ? 1 : en;
    // Large amounts (the volume of a workout) get a round top, so the middle line is a round number too.
    final basamak = math.pow(10, (math.log(en) / math.ln10 + 1e-9).floor()).toDouble();
    return [1, 2, 3, 4, 5, 6, 8, 10].map((k) => k * basamak).firstWhere((v) => v >= en, orElse: () => en);
  }

  TextPainter _yazi(String metin) =>
      TextPainter(text: TextSpan(text: metin, style: stil), textDirection: TextDirection.ltr, textScaler: olcek)..layout();

  @override
  void paint(Canvas canvas, Size size) {
    final alt0 = dip, ust0 = tavan;
    final aralik = ust0 - alt0 <= 0 ? 1.0 : ust0 - alt0;
    final eksen = [for (final pay in [0.0, 0.5, 1.0]) _yazi(NumberFormat('#,##0.#', 'tr').format(alt0 + aralik * pay))];
    final ustYazi = eksen.last;
    final sol = eksen.map((t) => t.width).reduce(math.max) + 8;
    final alt = ustYazi.height + 6;
    final taban = size.height - alt;
    final yuk = taban - ustYazi.height / 2;
    final ust = ustYazi.height / 2;
    double yukseklik(double v) => taban - yuk * ((v - alt0) / aralik);

    final boya = Paint()..color = cizgi;
    for (var i = 0; i < 3; i++) {
      final y = taban - yuk * (i / 2);
      canvas.drawLine(Offset(sol, y), Offset(size.width, y), boya);
      eksen[i].paint(canvas, Offset(sol - 6 - eksen[i].width, y - eksen[i].height / 2));
    }

    if (miktarlar.isEmpty) return;
    final adim = (size.width - sol) / miktarlar.length;
    double orta(int i) => sol + adim * (i + 0.5);

    final soluklar = noktalar;
    if (soluklar != null) {
      final soluk = Paint()..color = renk.withValues(alpha: 0.35);
      for (var i = 0; i < soluklar.length; i++) {
        final v = soluklar[i];
        if (v != null) canvas.drawCircle(Offset(orta(i), yukseklik(v)), 3, soluk);
      }
    }

    if (cizgiGrafik) {
      final kalem = Paint()
        ..color = renk
        ..strokeWidth = 2
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round;
      final dolu = Paint()..color = renk;
      for (var i = 0; i < miktarlar.length; i++) {
        final v = miktarlar[i];
        if (v == null) continue;
        final once = i > 0 ? miktarlar[i - 1] : null;
        final sonra = i + 1 < miktarlar.length ? miktarlar[i + 1] : null;
        if (once != null) canvas.drawLine(Offset(orta(i - 1), yukseklik(once)), Offset(orta(i), yukseklik(v)), kalem);
        // A value without neighbours would not show as a line; few values get their points marked too.
        if ((once == null && sonra == null) || miktarlar.length <= 12) canvas.drawCircle(Offset(orta(i), yukseklik(v)), 3, dolu);
      }
    } else {
      final dolgu = Paint()..color = renk;
      for (var i = 0; i < miktarlar.length; i++) {
        final v = miktarlar[i];
        if (v == null || v <= alt0) continue;
        final y = yukseklik(v);
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(sol + adim * i + adim * 0.15, y, adim * 0.7, taban - y), const Radius.circular(2)),
          dolgu,
        );
      }
    }
    final h = hedef;
    if (h != null) _kesikCiz(canvas, Offset(sol, math.max(ust, yukseklik(h))), size.width - sol, hedefRengi);
    // A date under every few slots, counted back from the last one, none running into the one after it.
    var sag = size.width + 8;
    for (var i = miktarlar.length - 1; i >= 0; i -= etiketAraligi) {
      final t = _yazi(etiketler[i]);
      final x = math.min(orta(i) - t.width / 2, size.width - t.width);
      if (x < sol || x + t.width + 8 > sag) continue;
      t.paint(canvas, Offset(x, taban + 6));
      sag = x;
    }
  }

  @override
  bool shouldRepaint(GrafikCizici eski) =>
      eski.miktarlar != miktarlar ||
      eski.noktalar != noktalar ||
      eski.hedef != hedef ||
      eski.renk != renk ||
      eski.stil != stil ||
      eski.olcek != olcek;
}
