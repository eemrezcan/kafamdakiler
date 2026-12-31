import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../data/models/brifing.dart';
import '../../utils/olcum_metinleri.dart';

/// The one action of a row of the briefing: its word and what it does.
typedef BrifingIsi = ({String ad, VoidCallback yap});

/// The morning briefing on top of Bugün (K-0049), laid out like the web's: closed it says the hour and one sentence; a tap
/// opens it in place, one row per card with its one action.
class BrifingKarti extends StatelessWidget {
  const BrifingKarti({
    super.key,
    required this.brifing,
    required this.acik,
    required this.onAcKapat,
    required this.isi,
    this.cevrimdisi = false,
    this.mesgul = false,
    this.onYenile,
    this.onKapat,
  });

  final Brifing brifing;
  final bool acik;
  final VoidCallback onAcKapat;

  /// The action of a row, or null when it has nothing to do.
  final BrifingIsi? Function(BrifingSatiri) isi;

  final bool cevrimdisi;

  /// A request is on its way: the two buttons wait.
  final bool mesgul;

  /// Both null for someone who may not manage the briefing.
  final VoidCallback? onYenile;
  final VoidCallback? onKapat;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final soluk = tema.colorScheme.onSurfaceVariant;
    return Card(
      key: const ValueKey('brifing-karti'),
      clipBehavior: Clip.antiAlias,
      // The web's tint: a little of the accent over the surface.
      color: Color.alphaBlend(tema.colorScheme.primary.withValues(alpha: 0.09), tema.colorScheme.surface),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: tema.colorScheme.primary.withValues(alpha: 0.28)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            button: true,
            expanded: acik,
            child: InkWell(
              key: const ValueKey('brifing-ac'),
              onTap: onAcKapat,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(LucideIcons.sun, size: 14, color: tema.colorScheme.primary),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  'Sabah brifingi · ${saatMetni(brifing.uretimAni)}',
                                  style: tema.textTheme.labelMedium?.copyWith(color: tema.colorScheme.primary, fontWeight: FontWeight.w600),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(brifing.cumle ?? '', key: const ValueKey('brifing-cumle'), style: tema.textTheme.bodyMedium),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Icon(acik ? LucideIcons.chevronUp : LucideIcons.chevronDown, size: 20, color: soluk),
                  ],
                ),
              ),
            ),
          ),
          if (acik) ...[
            for (final satir in brifing.satirlar) ...[const Divider(height: 1), _satir(tema, satir)],
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: cevrimdisi
                  ? Padding(
                      padding: const EdgeInsets.all(8),
                      child: Text('Çevrimdışı: telefonda kayıtlı brifing gösteriliyor.', style: tema.textTheme.bodySmall?.copyWith(color: soluk)),
                    )
                  : Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      children: [
                        if (onYenile != null)
                          TextButton(
                            key: const ValueKey('brifing-yenile'),
                            style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                            onPressed: mesgul || brifing.kalanYenileme == 0 ? null : onYenile,
                            child: Text('Yenile (${brifing.kalanYenileme} hak)'),
                          ),
                        if (onKapat != null)
                          TextButton(
                            key: const ValueKey('brifing-kapat'),
                            style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                            onPressed: mesgul ? null : onKapat,
                            child: const Text('Bugünlük kapat'),
                          ),
                      ],
                    ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _satir(ThemeData tema, BrifingSatiri satir) {
    final eylem = isi(satir);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(satir.baslik, style: tema.textTheme.titleSmall),
                Text(satir.metin, style: tema.textTheme.bodySmall?.copyWith(color: tema.colorScheme.onSurfaceVariant)),
              ],
            ),
          ),
          if (eylem != null)
            TextButton(
              key: ValueKey('brifing-is-${satir.tur}'),
              style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: eylem.yap,
              child: Text(eylem.ad),
            ),
        ],
      ),
    );
  }
}
