import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat;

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
  });

  final List<double> miktarlar;
  final List<String> etiketler;
  final double? hedef;
  final Color renk;
  final Color cizgi;
  final Color hedefRengi;
  final TextStyle stil;
  final TextScaler olcek;

  /// The top of the value axis: the largest amount or the goal.
  double get tavan {
    final en = [...miktarlar, hedef ?? 0].fold<double>(0, math.max);
    return en <= 0 ? 1 : en;
  }

  TextPainter _yazi(String metin) =>
      TextPainter(text: TextSpan(text: metin, style: stil), textDirection: TextDirection.ltr, textScaler: olcek)..layout();

  @override
  void paint(Canvas canvas, Size size) {
    final ustYazi = _yazi(sayiMetni(tavan));
    final sol = ustYazi.width + 8;
    final alt = ustYazi.height + 6;
    final taban = size.height - alt;
    final yuk = taban - ustYazi.height / 2;
    final ust = ustYazi.height / 2;
    final boya = Paint()..color = cizgi;
    for (final pay in [0.0, 0.5, 1.0]) {
      final y = taban - yuk * pay;
      canvas.drawLine(Offset(sol, y), Offset(size.width, y), boya);
      final t = _yazi(sayiMetni(tavan * pay));
      t.paint(canvas, Offset(sol - 6 - t.width, y - t.height / 2));
    }
    final adim = (size.width - sol) / miktarlar.length;
    final dolgu = Paint()..color = renk;
    for (var i = 0; i < miktarlar.length; i++) {
      if (miktarlar[i] <= 0) continue;
      final h = yuk * (miktarlar[i] / tavan);
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(sol + adim * i + adim * 0.15, taban - h, adim * 0.7, h), const Radius.circular(2)),
        dolgu,
      );
    }
    final h = hedef;
    if (h != null) _kesikCiz(canvas, Offset(sol, math.max(ust, taban - yuk * (h / tavan))), size.width - sol, hedefRengi);
    // A date under every few bars, counted back from today, none running into the one after it.
    var sag = size.width + 8;
    for (var i = miktarlar.length - 1; i >= 0; i -= 7) {
      final t = _yazi(etiketler[i]);
      final x = math.min(sol + adim * (i + 0.5) - t.width / 2, size.width - t.width);
      if (x < sol || x + t.width + 8 > sag) continue;
      t.paint(canvas, Offset(x, taban + 6));
      sag = x;
    }
  }

  @override
  bool shouldRepaint(GrafikCizici eski) =>
      eski.miktarlar != miktarlar || eski.hedef != hedef || eski.renk != renk || eski.stil != stil || eski.olcek != olcek;
}
