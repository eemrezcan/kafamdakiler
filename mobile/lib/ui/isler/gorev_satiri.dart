import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../data/models/isler.dart';
import '../core/dugme_stilleri.dart';

/// Where a project's name starts, after the chevron; its tasks stand in line with it.
const islerGirintisi = 42.0;

/// One task of a project: its title and, when there is something to say (its day, a high priority), one grey line; a tap shows the
/// next step and what it waits for. At the right "Bugüne al"; "Bugünde ✓", which takes it off today's list again; or "Bugünde",
/// nothing to press, when only its day puts it there (K-0046/m05).
class GorevSatiri extends StatefulWidget {
  const GorevSatiri({
    super.key,
    required this.gorev,
    required this.bugun,
    required this.bugunAlabilir,
    required this.onBugunAl,
    required this.onBugundenCikar,
  });

  final IslerGorev gorev;
  final DateTime bugun;
  final bool bugunAlabilir;
  final Future<void> Function() onBugunAl;
  final Future<void> Function() onBugundenCikar;

  @override
  State<GorevSatiri> createState() => _GorevSatiriState();
}

class _GorevSatiriState extends State<GorevSatiri> {
  var _acik = false;

  IslerGorev get _g => widget.gorev;

  String? get _gun {
    if (_g.gecikmeGun != null) return '${_g.gecikmeGun} gün gecikti';
    final bitis = _g.bitis;
    if (bitis == null) return null;
    if (bitis == widget.bugun) return 'Bugün bitiyor';
    return DateFormat(bitis.year == widget.bugun.year ? 'd MMMM' : 'd MMMM yyyy', 'tr').format(bitis);
  }

  Future<void> _bugun(BuildContext context, Future<void> Function() yaz, String metin) async {
    final mesaj = ScaffoldMessenger.of(context);
    await yaz();
    mesaj
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(metin)));
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final soluk = tema.colorScheme.onSurfaceVariant;
    final gun = _gun;
    final gecikti = _g.gecikmeGun != null;
    final yazilar = [?gun, if (_g.oncelik == 'yuksek') 'yüksek öncelik', if (_g.yerel) _g.bugunde == BugundeHali.yapilacak ? 'gönderilecek, Bugün\'e de alınacak' : 'gönderilecek'];
    final islem = _islem(context);
    return DecoratedBox(
      decoration: BoxDecoration(border: gecikti ? Border(left: BorderSide(color: tema.colorScheme.error, width: 4)) : null),
      position: DecorationPosition.foreground,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Semantics(
                  expanded: _acik,
                  child: InkWell(
                    onTap: () => setState(() => _acik = !_acik),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 56),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(islerGirintisi, 8, 8, 8),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(_g.baslik, style: tema.textTheme.bodyLarge),
                            if (yazilar.isNotEmpty)
                              Text(
                                yazilar.join(' · '),
                                style: tema.textTheme.bodySmall?.copyWith(color: gecikti ? tema.colorScheme.error : soluk),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              if (islem != null) Padding(padding: const EdgeInsets.only(right: 12), child: islem),
            ],
          ),
          if (_acik) Padding(padding: const EdgeInsets.fromLTRB(islerGirintisi, 0, 16, 12), child: _ayrinti(context)),
        ],
      ),
    );
  }

  Widget? _islem(BuildContext context) {
    final renk = Theme.of(context).colorScheme;
    Widget yazi(String? okunan) => Semantics(
          label: okunan,
          excludeSemantics: okunan != null,
          child: Text('Bugünde', style: TextStyle(color: renk.onSurfaceVariant)),
        );
    if (_g.yerel) return null;
    return switch (_g.bugunde) {
      BugundeHali.vakti => yazi('Vakti geldiği için Bugün\'de'),
      BugundeHali.yapilacak when !widget.bugunAlabilir => yazi(null),
      BugundeHali.yok when !widget.bugunAlabilir => null,
      BugundeHali.yapilacak => Semantics(
          label: 'Bugünde, çıkar: ${_g.baslik}',
          button: true,
          excludeSemantics: true,
          onTap: () => _bugun(context, widget.onBugundenCikar, 'Bugün\'den çıkarıldı'),
          child: FilledButton.tonal(
            key: ValueKey('bugunde-${_g.kimlik}'),
            // Filled, so it stands apart from "Bugüne al" at a glance.
            style: kompaktDugme(context).copyWith(
              backgroundColor: WidgetStatePropertyAll(renk.primary),
              foregroundColor: WidgetStatePropertyAll(renk.surface),
            ),
            onPressed: () => _bugun(context, widget.onBugundenCikar, 'Bugün\'den çıkarıldı'),
            // The check is an icon: not every font has the character.
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [Text('Bugünde'), SizedBox(width: 4), Icon(LucideIcons.check, size: 16)],
            ),
          ),
        ),
      BugundeHali.yok => Semantics(
          label: 'Bugüne al: ${_g.baslik}',
          button: true,
          excludeSemantics: true,
          onTap: () => _bugun(context, widget.onBugunAl, 'Bugüne alındı'),
          child: OutlinedButton(
            key: ValueKey('bugune-al-${_g.kimlik}'),
            style: kompaktDugme(context).copyWith(
              foregroundColor: WidgetStatePropertyAll(renk.primary),
              side: WidgetStatePropertyAll(BorderSide(color: renk.primary.withValues(alpha: 0.35))),
            ),
            onPressed: () => _bugun(context, widget.onBugunAl, 'Bugüne alındı'),
            child: const Text('Bugüne al'),
          ),
        ),
    };
  }

  Widget _ayrinti(BuildContext context) {
    final tema = Theme.of(context);
    bool dolu(String? m) => m != null && m.trim().isNotEmpty;
    final bos = !dolu(_g.sonrakiAdim) && !dolu(_g.beklemeKosulu) && _g.bekledigi.isEmpty;
    // "bekliyor" says nothing more next to what it waits for; "engelli" does.
    final durum = _g.durum == 'engelli' || (_g.durum == 'bekliyor' && bos);
    final satirlar = [
      if (dolu(_g.sonrakiAdim)) ('Sonraki adım', _g.sonrakiAdim!),
      if (dolu(_g.beklemeKosulu)) ('Bekleme koşulu', _g.beklemeKosulu!),
      if (_g.bekledigi.isNotEmpty) ('Önce bitmesi gereken', _g.bekledigi.join(', ')),
      if (durum) ('Durum', _g.durum) else if (bos) ('Sonraki adım', 'Yazılmamış.'),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (ad, deger) in satirlar) ...[
          Text(ad, style: tema.textTheme.labelSmall?.copyWith(color: tema.colorScheme.onSurfaceVariant)),
          Padding(padding: const EdgeInsets.only(bottom: 6), child: Text(deger, style: tema.textTheme.bodyMedium)),
        ],
      ],
    );
  }
}
