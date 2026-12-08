import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../data/models/gun_gorunum.dart';
import '../../data/models/hatirlatici.dart';
import '../core/renkler.dart';
import 'hatirlatici_alanlari.dart';

/// The grey line under a row's title: place, project, "2 günden 1.", "3 gün gecikti", how often it repeats.
String yapilacakAltMetni(Yapilacak o) {
  final parcalar = <String>[
    if (o.yer != null && o.yer!.isNotEmpty) o.yer!,
    if (o.proje != null && o.proje!.isNotEmpty) o.proje!,
    if (o.gecikmeGun != null && o.gecikmeGun! > 0) '${o.gecikmeGun} gün gecikti',
    if (o.hatirlatici != null && o.hatirlatici!.tekrar != Tekrar.yok) tekrarMetni(o.hatirlatici!),
    if (o.sureDk != null && o.tur == YapilacakTuru.plan) 'gerçek ${sureMetni(o.sureDk!)}',
    if (o.yerel) 'gönderilecek',
  ];
  return parcalar.join(' · ');
}

/// One row of the one list (plan item, task, reminder, event): the hour, the title, the estimate, the bell or repeat sign
/// and the "yaptım" box. Tapping the row opens the row's sheet; the box is its own tap target (48 dp).
class YapilacakSatiri extends StatelessWidget {
  const YapilacakSatiri({super.key, required this.oge, required this.onAc, this.onYaptim, this.gunGoster = false});

  final Yapilacak oge;
  final VoidCallback onAc;

  /// Null hides the box's action (an event, a row not sent yet, or someone who may not write).
  final VoidCallback? onYaptim;

  /// The first column names the row's day ("18 Kas") instead of its hour: the upcoming list (sözleşme E1).
  final bool gunGoster;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final soluk = tema.colorScheme.onSurfaceVariant;
    final alt = yapilacakAltMetni(oge);
    final h = oge.hatirlatici;
    final serit = oge.yapildi ? null : oncelikRengi(context, oge.tur == YapilacakTuru.etkinlik ? null : oge.oncelik);
    return InkWell(
      onTap: onAc,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Padding(
          padding: const EdgeInsets.only(left: 0),
          child: Row(
            children: [
              // The priority stripe on the left edge (it is part of the row, not a decoration of the list).
              Semantics(
                label: serit == null ? null : 'Öncelik: ${oncelikAdi(oge.oncelik).toLowerCase()}',
                child: Container(
                  key: ValueKey('oncelik-${oge.kimlik}'),
                  width: 4,
                  margin: const EdgeInsets.symmetric(vertical: 6),
                  decoration: BoxDecoration(color: serit, borderRadius: const BorderRadius.horizontal(right: Radius.circular(3))),
                  constraints: const BoxConstraints(minHeight: 44),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: gunGoster ? 62 : 46,
                child: Text(
                  gunGoster && oge.tarih != null ? DateFormat('d MMM', 'tr').format(oge.tarih!) : (oge.saat ?? ''),
                  style: tema.textTheme.labelLarge?.copyWith(color: tema.colorScheme.primary, fontWeight: FontWeight.w600),
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        oge.baslik,
                        style: tema.textTheme.bodyLarge?.copyWith(
                          decoration: oge.yapildi ? TextDecoration.lineThrough : null,
                          color: oge.yapildi ? soluk : null,
                        ),
                      ),
                      if (alt.isNotEmpty) Text(alt, style: tema.textTheme.bodySmall?.copyWith(color: soluk)),
                    ],
                  ),
                ),
              ),
              if (oge.tahminDk != null)
                Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // A mark for an estimate Claude gave (the person's own is plain).
                      if (oge.tahminKimden == 'claude') Padding(padding: const EdgeInsets.only(right: 3), child: Icon(LucideIcons.sparkles, size: 12, color: soluk, semanticLabel: 'Claude tahmini')),
                      Text(sureMetni(oge.tahminDk!), key: ValueKey('tahmin-${oge.kimlik}'), style: tema.textTheme.bodySmall?.copyWith(color: soluk)),
                    ],
                  ),
                ),
              if (oge.tur == YapilacakTuru.etkinlik)
                Padding(padding: const EdgeInsets.only(left: 8), child: Icon(LucideIcons.calendar, size: 16, color: soluk))
              else if (h != null)
                Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: Icon(
                    h.tekrar == Tekrar.yok ? LucideIcons.bell : LucideIcons.repeat,
                    size: 16,
                    color: tema.colorScheme.primary,
                    semanticLabel: 'Hatırlatıcı var',
                  ),
                ),
              if (oge.yapilabilir)
                SizedBox(
                  width: 48,
                  height: 48,
                  child: Checkbox(
                    key: ValueKey('yaptim-${oge.kimlik}'),
                    value: oge.yapildi,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
                    onChanged: onYaptim == null ? null : (_) => onYaptim!(),
                  ),
                )
              else
                const SizedBox(width: 12),
            ],
          ),
        ),
      ),
    );
  }
}

/// The rows in one card with a hairline between them (the upcoming list and other lists that are not dragged).
class YapilacakListesi extends StatelessWidget {
  const YapilacakListesi({super.key, required this.ogeler, required this.onAc, this.onYaptim, this.gunGoster = false});

  final List<Yapilacak> ogeler;

  /// See [YapilacakSatiri.gunGoster].
  final bool gunGoster;
  final void Function(Yapilacak) onAc;
  final void Function(Yapilacak)? onYaptim;

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var i = 0; i < ogeler.length; i++) ...[
            if (i > 0) Divider(height: 1, color: Theme.of(context).colorScheme.outlineVariant),
            YapilacakSatiri(
              oge: ogeler[i],
              gunGoster: gunGoster,
              onAc: () => onAc(ogeler[i]),
              onYaptim: onYaptim == null || !ogeler[i].yapilabilir || ogeler[i].yerel ? null : () => onYaptim!(ogeler[i]),
            ),
          ],
        ],
      ),
    );
  }
}

/// The day's list as a sliver, for Bugün and for the day of Takvim: the same rows as [YapilacakListesi], and with [onYerDegistir] a
/// long press on a to-do without an hour picks it up to drag it ([siraHesapla] decides where it may go). Rows that cannot move
/// (timed ones, tasks, reminders, events, done ones) do not react to the long press.
class GunListesiSliver extends StatelessWidget {
  const GunListesiSliver({super.key, required this.ogeler, required this.onAc, this.onYaptim, this.onYerDegistir});

  final List<Yapilacak> ogeler;
  final void Function(Yapilacak) onAc;
  final void Function(Yapilacak)? onYaptim;

  /// The row at the first index was dropped at the second (Flutter's `onReorderItem` numbers); null turns dragging off.
  final void Function(int eski, int yeni)? onYerDegistir;

  Widget _satir(BuildContext context, int i) {
    final tema = Theme.of(context);
    final o = ogeler[i];
    final ilk = i == 0, son = i == ogeler.length - 1;
    final yuvarlak = BorderRadius.vertical(top: Radius.circular(ilk ? 12 : 0), bottom: Radius.circular(son ? 12 : 0));
    Widget satir = Material(
      key: ValueKey('satir-${o.kimlik}'),
      color: tema.cardTheme.color ?? tema.colorScheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(borderRadius: yuvarlak),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!ilk) Divider(height: 1, color: tema.colorScheme.outlineVariant),
          YapilacakSatiri(
            oge: o,
            onAc: () => onAc(o),
            onYaptim: onYaptim == null || !o.yapilabilir || o.yerel ? null : () => onYaptim!(o),
          ),
        ],
      ),
    );
    if (onYerDegistir != null) {
      satir = ReorderableDelayedDragStartListener(key: ValueKey(o.kimlik), index: i, enabled: o.siralanabilir, child: satir);
    } else {
      satir = KeyedSubtree(key: ValueKey(o.kimlik), child: satir);
    }
    return satir;
  }

  @override
  Widget build(BuildContext context) {
    if (onYerDegistir == null) {
      return SliverList.builder(itemCount: ogeler.length, itemBuilder: _satir);
    }
    return SliverReorderableList(
      itemCount: ogeler.length,
      itemBuilder: _satir,
      onReorderItem: onYerDegistir!,
      proxyDecorator: (child, index, animation) => Material(
        elevation: 6,
        borderRadius: BorderRadius.circular(12),
        color: Colors.transparent,
        child: child,
      ),
    );
  }
}
