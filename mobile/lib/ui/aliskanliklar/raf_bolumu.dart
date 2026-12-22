import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../config/app_theme.dart';
import '../../data/models/aliskanlik.dart';
import '../../data/models/enums.dart';
import '../../data/models/oge.dart';
import '../../utils/dogrulama.dart';
import '../../utils/metin.dart';
import '../core/ikonlar.dart';
import '../core/renkler.dart';
import '../core/widgets.dart';
import 'gun_cizimleri.dart';

/// The shelves, in the web's order.
const rafSekmeleri = [
  (OgeDurumu.devam, 'Devam'),
  (OgeDurumu.siradaki, 'Sıradaki'),
  (OgeDurumu.bitti, 'Bitti'),
  (OgeDurumu.birakildi, 'Bırakıldı'),
];

/// The shelf of a shelf habit on its own page: "Kitap ekle" and "Okudum", the items by shelf as covers (empty shelves are left
/// out) and the yearly summary of the finished ones.
class RafBolumu extends StatelessWidget {
  const RafBolumu({
    super.key,
    required this.aliskanlik,
    required this.ogeler,
    required this.bugun,
    required this.sahip,
    required this.onOkudum,
  });

  final Aliskanlik aliskanlik;
  final List<Oge> ogeler;
  final DateTime bugun;
  final bool sahip;
  final VoidCallback onOkudum;

  /// The order inside a shelf, as on the web: waiting and reading ones oldest first, finished by finish day, given up newest first.
  List<Oge> _raftakiler(OgeDurumu durum) {
    final liste = [for (final o in ogeler) if (o.durum == durum) o];
    switch (durum) {
      case OgeDurumu.devam || OgeDurumu.siradaki:
        liste.sort((a, b) => a.olusturulma.compareTo(b.olusturulma));
      case OgeDurumu.bitti:
        liste.sort((a, b) => (b.bitisTarihi ?? bugun).compareTo(a.bitisTarihi ?? bugun));
      case OgeDurumu.birakildi:
        liste.sort((a, b) => b.olusturulma.compareTo(a.olusturulma));
    }
    return liste;
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final a = aliskanlik;
    final etiket = a.ogeEtiketi ?? 'Öğe';
    final kucuk = etiket.toLowerCase();
    final soluk = tema.colorScheme.onSurfaceVariant;
    final renk = aliskanlikRengi(context, a.renk);
    final devamVar = ogeler.any((o) => o.durum == OgeDurumu.devam);
    final bitenler = _raftakiler(OgeDurumu.bitti);
    final yillar = <int, (int, double)>{};
    for (final o in bitenler) {
      final yil = (o.bitisTarihi ?? bugun).year;
      final (adet, miktar) = yillar[yil] ?? (0, 0.0);
      yillar[yil] = (adet + 1, miktar + o.guncelKonum - o.baslangicKonumu);
    }

    return Panel(
      key: const ValueKey('detay-raf'),
      baslik: 'Raf',
      sonda: !sahip
          ? null
          : Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.end,
              children: [
                OutlinedButton(onPressed: () => context.push('/raf/${a.id}/oge-yeni'), child: Text('$etiket ekle')),
                if (devamVar) FilledButton(onPressed: onOkudum, child: const Text('Okudum')),
              ],
            ),
      child: ogeler.isEmpty
          ? Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(
                children: [
                  const Text('Raf boş.', textAlign: TextAlign.center),
                  const SizedBox(height: 4),
                  Text(
                    'İlk $kucuk ekle; nereye kadar geldiğini "Okudum" ile kaydedersin.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: soluk),
                  ),
                ],
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final (durum, ad) in rafSekmeleri)
                  if (_raftakiler(durum) case final liste when liste.isNotEmpty) ...[
                    _AltBaslik('$ad · ${liste.length}'),
                    Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [for (final o in liste) _Kapak(oge: o, ikon: lucideIkonu(a.ikon), renk: renk)],
                    ),
                    const SizedBox(height: 16),
                  ],
                if (yillar.isNotEmpty) ...[
                  const _AltBaslik('Yıl özeti'),
                  Table(
                    border: TableBorder(horizontalInside: BorderSide(color: tema.colorScheme.outlineVariant)),
                    children: [
                      TableRow(children: [
                        for (final b in ['Yıl', 'Biten $kucuk', 'Toplam ${a.birim ?? ''}'])
                          _Hucre(trBuyuk(b), stil: tema.textTheme.labelSmall?.copyWith(color: soluk)),
                      ]),
                      for (final yil in yillar.keys.toList()..sort((x, y) => y.compareTo(x)))
                        TableRow(children: [
                          _Hucre('$yil'),
                          _Hucre('${yillar[yil]!.$1}'),
                          _Hucre(sayiMetni(yillar[yil]!.$2), stil: KdYazi.of(context).sayi),
                        ]),
                    ],
                  ),
                ],
              ],
            ),
    );
  }
}

class _AltBaslik extends StatelessWidget {
  const _AltBaslik(this.metin);

  final String metin;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        trBuyuk(metin),
        style: tema.textTheme.labelMedium?.copyWith(color: tema.colorScheme.onSurfaceVariant, letterSpacing: 0.8),
      ),
    );
  }
}

class _Hucre extends StatelessWidget {
  const _Hucre(this.metin, {this.stil});

  final String metin;
  final TextStyle? stil;

  @override
  Widget build(BuildContext context) =>
      Padding(padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4), child: Text(metin, style: stil));
}

class _Kapak extends StatelessWidget {
  const _Kapak({required this.oge, required this.ikon, required this.renk});

  final Oge oge;
  final IconData ikon;
  final Color renk;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final soluk = tema.textTheme.bodySmall?.copyWith(color: tema.colorScheme.onSurfaceVariant);
    return SizedBox(
      width: 100,
      child: InkWell(
        onTap: () => context.push('/oge/${oge.id}'),
        borderRadius: BorderRadius.circular(8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: SizedBox(width: 100, height: 134, child: ApiResim(dosyaId: oge.fotografId, yedekIkon: ikon)),
            ),
            const SizedBox(height: 6),
            Text(oge.ad, style: tema.textTheme.labelLarge, maxLines: 2, overflow: TextOverflow.ellipsis),
            if (oge.altBaslik != null) Text(oge.altBaslik!, style: soluk, maxLines: 1, overflow: TextOverflow.ellipsis),
            if (oge.durum == OgeDurumu.devam && oge.ilerleme != null) ...[
              const SizedBox(height: 4),
              LinearProgressIndicator(value: oge.ilerleme!.clamp(0, 1).toDouble(), minHeight: 4, color: renk),
            ],
            if (oge.durum == OgeDurumu.bitti && oge.puan != null) Text('${oge.puan} / 5', style: soluk),
          ],
        ),
      ),
    );
  }
}
