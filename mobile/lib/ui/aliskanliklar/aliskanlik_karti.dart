import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../config/app_theme.dart';
import '../../data/models/aliskanlik.dart';
import '../../data/models/enums.dart';
import '../../data/models/gun.dart';
import '../../data/models/oge.dart';
import '../../utils/aliskanlik_gorunum.dart';
import '../../utils/dogrulama.dart';
import '../../utils/metin.dart';
import '../bugun/aliskanlik_seridi.dart' show halkaDurumu;
import '../core/ikonlar.dart';
import '../core/renkler.dart';
import '../core/widgets.dart';
import '../oturum/okuma_kaydi_sheet.dart';

typedef MiktarDegisti = void Function(Aliskanlik aliskanlik, double yeniMiktar);

String yuzdeMetni(double oran) => NumberFormat.percentPattern('tr').format(oran);

/// One habit of the Alışkanlıklar list, the same order as the web card: header, today's progress, the quick entry and the last
/// seven days.
class AliskanlikKarti extends StatelessWidget {
  const AliskanlikKarti({
    super.key,
    required this.aliskanlik,
    required this.onTik,
    required this.onMiktar,
    required this.onSayiGir,
    this.yazabilir = true,
  });

  final Aliskanlik aliskanlik;
  final VoidCallback onTik;
  final MiktarDegisti onMiktar;
  final VoidCallback onSayiGir;

  /// False (the Asistan account) leaves out every write control.
  final bool yazabilir;

  @override
  Widget build(BuildContext context) {
    final a = aliskanlik;
    final renk = aliskanlikRengi(context, a.renk);
    final raf = a.tur == AliskanlikTuru.raf;
    final Widget? giris = raf
        ? _RafGirisi(aliskanlik: a, renk: renk, yazabilir: yazabilir)
        : !yazabilir
            ? null
            : a.olcu == Olcu.evetHayir
                ? _Tik(aliskanlik: a, renk: renk, onTik: onTik)
                : _Adimlar(aliskanlik: a, renk: renk, onMiktar: onMiktar, onSayiGir: onSayiGir);
    // The chosen colour tints the card's surface and border; text keeps the theme colours (K-0022 addendum).
    return Card(
      key: ValueKey('kart-${a.id}'),
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      color: kartZemini(context, renk),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: kartCercevesi(context, renk)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Baslik(aliskanlik: a, yazabilir: yazabilir),
            if (a.olcu != Olcu.evetHayir || raf) ...[
              const SizedBox(height: 14),
              _Ilerleme(aliskanlik: a, renk: renk),
            ],
            if (giris != null) ...[const SizedBox(height: 14), giris],
            if (a.sonGunler.isNotEmpty) ...[
              const SizedBox(height: 14),
              Divider(height: 1, color: Theme.of(context).colorScheme.outlineVariant),
              const SizedBox(height: 12),
              SonGunlerSeridi(aliskanlik: a),
            ],
          ],
        ),
      ),
    );
  }
}

/// Icon, name and "Her gün · Seri 3"; the icon and the name open the habit's page. A counter in minutes has its stopwatch here.
class _Baslik extends StatelessWidget {
  const _Baslik({required this.aliskanlik, required this.yazabilir});

  final Aliskanlik aliskanlik;
  final bool yazabilir;

  @override
  Widget build(BuildContext context) {
    final a = aliskanlik;
    final tema = Theme.of(context);
    final renk = aliskanlikRengi(context, a.renk);
    final seri = seriMetni(a);
    void ac() => context.push('/aliskanlik/${a.id}');
    return Row(
      children: [
        Expanded(
          child: InkWell(
            onTap: ac,
            borderRadius: BorderRadius.circular(6),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Row(
                children: [
                  CircleAvatar(
                    backgroundColor: renk.withValues(alpha: 0.16),
                    child: Icon(lucideIkonu(a.ikon), color: renk, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          a.ad,
                          style: tema.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600, height: 1.2),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          '${siklikMetni(a)}${seri.isEmpty ? '' : ' · $seri'}',
                          style: KdYazi.of(context).sayi.copyWith(fontSize: 12, color: tema.colorScheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (yazabilir && a.dakikaliSayac)
          IconButton(
            tooltip: 'Kronometre',
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            icon: const Icon(LucideIcons.timer),
            onPressed: () => context.push('/aliskanlik/${a.id}/kronometre'),
          ),
      ],
    );
  }
}

/// The bar (always amount / goal: the habit colour, green once an "at least" goal is reached, red once a limit is passed) and
/// "2 / 8 bardak" under it.
class _Ilerleme extends StatelessWidget {
  const _Ilerleme({required this.aliskanlik, required this.renk});

  final Aliskanlik aliskanlik;
  final Color renk;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final durum = halkaDurumu(aliskanlik);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LinearProgressIndicator(
          value: durum.oran,
          minHeight: 8,
          borderRadius: BorderRadius.circular(4),
          color: durum.asildi
              ? tema.colorScheme.error
              : durum.tamam
                  ? tamamRengi(context)
                  : renk,
        ),
        const SizedBox(height: 6),
        Text(bugunMetni(aliskanlik), style: KdYazi.of(context).sayi.copyWith(fontSize: 13)),
      ],
    );
  }
}

/// Yes/no habit: one full-width button in the habit colour, filled once done (web `.kd-tick`).
class _Tik extends StatelessWidget {
  const _Tik({required this.aliskanlik, required this.renk, required this.onTik});

  final Aliskanlik aliskanlik;
  final Color renk;
  final VoidCallback onTik;

  @override
  Widget build(BuildContext context) {
    final yapildi = (aliskanlik.bugun?.miktar ?? 0) >= 1;
    return Tooltip(
      message: yapildi ? 'Yapıldı; geri almak için dokun' : 'Yapıldı olarak işaretle',
      child: yapildi
          ? FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: renk, foregroundColor: Theme.of(context).colorScheme.onPrimary),
              onPressed: onTik,
              icon: const Icon(LucideIcons.check, size: 20),
              label: const Text('Yapıldı · geri al'),
            )
          : OutlinedButton.icon(
              style: OutlinedButton.styleFrom(foregroundColor: renk, side: BorderSide(color: renk)),
              onPressed: onTik,
              icon: const Icon(LucideIcons.check, size: 20),
              label: const Text('Yaptım'),
            ),
    );
  }
}

/// Counter: − [today's amount] +, square controls as on the web; + is filled with the habit colour.
class _Adimlar extends StatelessWidget {
  const _Adimlar({required this.aliskanlik, required this.renk, required this.onMiktar, required this.onSayiGir});

  final Aliskanlik aliskanlik;
  final Color renk;
  final MiktarDegisti onMiktar;
  final VoidCallback onSayiGir;

  @override
  Widget build(BuildContext context) {
    final a = aliskanlik;
    final tema = Theme.of(context);
    final miktar = a.bugun?.miktar ?? 0;
    final d = adim(a);
    final adimAdi = d == 1 ? 'Bir' : sayiMetni(d);
    final cizgi = tema.inputDecorationTheme.enabledBorder?.borderSide.color ?? tema.colorScheme.outline;
    const kare = Size(48, 48);
    return Row(
      children: [
        IconButton.outlined(
          tooltip: '$adimAdi azalt',
          style: IconButton.styleFrom(minimumSize: kare, side: BorderSide(color: cizgi)),
          icon: const Icon(LucideIcons.minus),
          onPressed: miktar > 0 ? () => onMiktar(a, miktar - d) : null,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Semantics(
            button: true,
            label: 'Bugünkü miktarı yaz',
            child: InkWell(
              key: ValueKey('sayi-${a.id}'),
              onTap: onSayiGir,
              borderRadius: BorderRadius.circular(6),
              child: Container(
                constraints: const BoxConstraints(minHeight: 48),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: tema.inputDecorationTheme.fillColor,
                  border: Border.all(color: cizgi),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(sayiMetni(miktar), style: KdYazi.of(context).sayi.copyWith(fontSize: 18, fontWeight: FontWeight.w500)),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        IconButton.filled(
          tooltip: '$adimAdi artır',
          style: IconButton.styleFrom(minimumSize: kare, backgroundColor: renk, foregroundColor: tema.colorScheme.onPrimary),
          icon: const Icon(LucideIcons.plus),
          onPressed: () => onMiktar(a, miktar + d),
        ),
      ],
    );
  }
}

/// The shelf part of a card: the book in progress (a cover picker when there are several), or the way to add one.
class _RafGirisi extends StatelessWidget {
  const _RafGirisi({required this.aliskanlik, required this.renk, required this.yazabilir});

  final Aliskanlik aliskanlik;
  final Color renk;
  final bool yazabilir;

  @override
  Widget build(BuildContext context) {
    final a = aliskanlik;
    if (a.devamEdenler.length == 1) return _DevamEdenOge(aliskanlik: a, oge: a.devamEdenler.first, renk: renk, yazabilir: yazabilir);
    if (a.devamEdenler.length > 1) return _DevamEdenSecici(aliskanlik: a, renk: renk, yazabilir: yazabilir);
    final etiket = a.ogeEtiketi ?? 'Öğe';
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 12,
      runSpacing: 8,
      children: [
        Text(
          'Devam eden ${trKucuk(etiket)} yok.',
          style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
        if (yazabilir) FilledButton(onPressed: () => context.push('/raf/${a.id}/oge-yeni'), child: Text('$etiket ekle')),
      ],
    );
  }
}

/// Several items in progress: a row of small covers to pick from, and the
/// chosen item below. The API sends the most recently read item first, so the
/// card opens on it. More than [_enCokKapak] items: the rest are on the habit's page.
class _DevamEdenSecici extends StatefulWidget {
  const _DevamEdenSecici({required this.aliskanlik, required this.renk, required this.yazabilir});

  final Aliskanlik aliskanlik;
  final Color renk;
  final bool yazabilir;

  @override
  State<_DevamEdenSecici> createState() => _DevamEdenSeciciState();
}

const _enCokKapak = 5;

class _DevamEdenSeciciState extends State<_DevamEdenSecici> {
  String? _seciliId;

  @override
  Widget build(BuildContext context) {
    final a = widget.aliskanlik;
    final tema = Theme.of(context);
    final gorunen = a.devamEdenler.take(_enCokKapak).toList();
    final kalan = a.devamEdenler.length - gorunen.length;
    // The chosen item may have left the list (finished elsewhere): fall back to the first.
    final secili = gorunen.firstWhere((o) => o.id == _seciliId, orElse: () => gorunen.first);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final o in gorunen)
              Semantics(
                label: o.ad,
                selected: o.id == secili.id,
                button: true,
                child: Tooltip(
                  message: o.ad,
                  child: InkWell(
                    onTap: () => setState(() => _seciliId = o.id),
                    borderRadius: BorderRadius.circular(8),
                    child: AnimatedOpacity(
                      duration: const Duration(milliseconds: 150),
                      opacity: o.id == secili.id ? 1 : 0.55,
                      child: Container(
                        padding: const EdgeInsets.all(2),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: o.id == secili.id ? widget.renk : Colors.transparent,
                            width: 2,
                          ),
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(5),
                          child: SizedBox(
                            width: 40,
                            height: 56,
                            child: ApiResim(dosyaId: dosyaIdUrlden(o.fotografUrl), yedekIkon: lucideIkonu(a.ikon)),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            if (kalan > 0)
              Semantics(
                label: '$kalan tane daha, rafa git',
                button: true,
                child: InkWell(
                  onTap: () => context.push('/aliskanlik/${a.id}'),
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    width: 44,
                    height: 60,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: tema.colorScheme.outline),
                    ),
                    child: Text('+$kalan', style: TextStyle(color: tema.colorScheme.onSurfaceVariant)),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        _DevamEdenOge(aliskanlik: a, oge: secili, renk: widget.renk, yazabilir: widget.yazabilir, kapakGoster: false),
      ],
    );
  }
}

class _DevamEdenOge extends StatelessWidget {
  const _DevamEdenOge({required this.aliskanlik, required this.oge, required this.renk, required this.yazabilir, this.kapakGoster = true});

  /// The habit the item belongs to: the reading entry sheet needs its goal and its other items.
  final Aliskanlik aliskanlik;
  final OgeOzet oge;
  final Color renk;
  final bool yazabilir;

  /// False when the cover is already shown in the picker row above.
  final bool kapakGoster;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final rakam = KdYazi.of(context).sayi.copyWith(fontSize: 12);
    final toplam = oge.toplam != null ? ' / ${sayiMetni(oge.toplam)}' : '';
    final oran = oge.ilerleme == null ? '' : ' · ${yuzdeMetni(oge.ilerleme!)}';
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (kapakGoster) ...[
          InkWell(
            onTap: () => context.push('/oge/${oge.id}'),
            borderRadius: BorderRadius.circular(8),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: SizedBox(
                width: 64,
                height: 92,
                child: ApiResim(dosyaId: dosyaIdUrlden(oge.fotografUrl), yedekIkon: lucideIkonu(aliskanlik.ikon)),
              ),
            ),
          ),
          const SizedBox(width: 12),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              InkWell(
                onTap: () => context.push('/oge/${oge.id}'),
                child: Text(oge.ad, style: tema.textTheme.titleSmall, maxLines: 2, overflow: TextOverflow.ellipsis),
              ),
              if (oge.altBaslik != null)
                Text(
                  oge.altBaslik!,
                  style: tema.textTheme.bodySmall?.copyWith(color: tema.colorScheme.onSurfaceVariant),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              const SizedBox(height: 6),
              if (oge.ilerleme != null)
                LinearProgressIndicator(
                  value: oge.ilerleme!.clamp(0, 1).toDouble(),
                  minHeight: 4,
                  borderRadius: BorderRadius.circular(2),
                  color: renk,
                ),
              const SizedBox(height: 4),
              Text('${sayiMetni(oge.guncelKonum)}$toplam ${aliskanlik.birim ?? ''}$oran', style: rakam),
              if (yazabilir) ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    FilledButton(
                      key: ValueKey('okudum-${oge.id}'),
                      style: FilledButton.styleFrom(backgroundColor: renk, foregroundColor: tema.colorScheme.onPrimary),
                      onPressed: () => okumaKaydiAc(context, aliskanlik: aliskanlik, ogeId: oge.id),
                      child: const Text('Okudum'),
                    ),
                    const SizedBox(width: 8),
                    IconButton.outlined(
                      key: ValueKey('kronometre-${oge.id}'),
                      tooltip: 'Kronometre',
                      style: IconButton.styleFrom(minimumSize: const Size(48, 48), side: BorderSide(color: renk)),
                      onPressed: () => context.push('/oge/${oge.id}/oturum'),
                      icon: Icon(LucideIcons.timer, size: 20, color: renk),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// The last seven days, today on the right: a dot per day and the day's short name.
class SonGunlerSeridi extends StatelessWidget {
  const SonGunlerSeridi({super.key, required this.aliskanlik});

  final Aliskanlik aliskanlik;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final renk = aliskanlikRengi(context, aliskanlik.renk);
    final bugun = aliskanlik.bugun?.tarih ?? aliskanlik.sonGunler.lastOrNull?.tarih;
    String anlat(Gun g) => '${DateFormat('d MMM', 'tr').format(g.tarih)}: ${sayiMetni(g.miktar)} ${aliskanlik.birim ?? ''}'.trimRight();
    return Row(
      key: ValueKey('son-gunler-${aliskanlik.id}'),
      children: [
        for (final g in aliskanlik.sonGunler)
          Expanded(
            child: Semantics(
              label: '${anlat(g)}, ${_durumAdi(gunDurumu(g, aliskanlik.olusturulma))}',
              excludeSemantics: true,
              child: Column(
                children: [
                  CustomPaint(
                    key: ValueKey('nokta-${g.tarih.day}-${gunDurumu(g, aliskanlik.olusturulma).name}'),
                    size: const Size.square(14),
                    painter: _NoktaCizici(
                      durum: gunDurumu(g, aliskanlik.olusturulma),
                      renk: renk,
                      bos: tema.colorScheme.outline,
                      soluk: tema.colorScheme.outlineVariant,
                    ),
                  ),
                  const SizedBox(height: 4),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      gunKisa(g.tarih),
                      style: tema.textTheme.labelSmall?.copyWith(
                        color: g.tarih == bugun ? tema.colorScheme.onSurface : tema.colorScheme.onSurfaceVariant,
                        fontWeight: g.tarih == bugun ? FontWeight.w700 : FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

String _durumAdi(GunDurumu d) => switch (d) {
      GunDurumu.tamam => 'hedef tamam',
      GunDurumu.kismen => 'kısmen',
      GunDurumu.yapilmadi => 'yapılmadı',
      GunDurumu.planliDegil => 'planlı değil',
      GunDurumu.yoktu => 'alışkanlık henüz yoktu',
    };

/// The web's `.kd-dot`: full, half, an empty ring, or a dashed faint ring for a day that did not count.
class _NoktaCizici extends CustomPainter {
  const _NoktaCizici({required this.durum, required this.renk, required this.bos, required this.soluk});

  final GunDurumu durum;
  final Color renk;
  final Color bos;
  final Color soluk;

  @override
  void paint(Canvas canvas, Size size) {
    final merkez = size.center(Offset.zero);
    final r = size.width / 2 - 0.75;
    final cerceve = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final dolgu = Paint()..color = renk;
    switch (durum) {
      case GunDurumu.tamam:
        canvas.drawCircle(merkez, r + 0.75, dolgu);
      case GunDurumu.kismen:
        canvas.drawArc(Rect.fromCircle(center: merkez, radius: r), math.pi / 2, math.pi, false, dolgu);
        canvas.drawCircle(merkez, r, cerceve..color = renk);
      case GunDurumu.yapilmadi:
        canvas.drawCircle(merkez, r, cerceve..color = bos);
      case GunDurumu.planliDegil || GunDurumu.yoktu:
        const parca = 8;
        for (var i = 0; i < parca; i++) {
          canvas.drawArc(Rect.fromCircle(center: merkez, radius: r), i * 2 * math.pi / parca, math.pi / parca, false, cerceve..color = soluk);
        }
    }
  }

  @override
  bool shouldRepaint(_NoktaCizici eski) => eski.durum != durum || eski.renk != renk || eski.bos != bos || eski.soluk != soluk;
}
