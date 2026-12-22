import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../data/models/gun_gorunum.dart';
import '../../utils/aliskanlik_gunu.dart';
import '../core/renkler.dart';

/// One block of the schedule: a row with an hour, from [bas] to [bit] (minutes since midnight).
class SaatBlogu {
  const SaatBlogu(this.oge, this.bas, this.bit);

  final Yapilacak oge;
  final int bas;
  final int bit;

  int get sure => bit - bas;
}

/// How long a row is drawn: an event by its end hour, a to-do by its estimate; without either 30 minutes (and never under 15, so a
/// block can be grabbed).
int blokSuresi(Yapilacak o) {
  final bas = o.baslangicDk ?? 0;
  final bitis = saatDakika(o.bitisSaati);
  final dk = o.tur == YapilacakTuru.etkinlik && bitis != null && bitis > bas ? bitis - bas : (o.tahminDk ?? 30);
  return dk < 15 ? 15 : dk;
}

/// The rows of the day that have an hour, as blocks in the order of the clock (all-day events are not blocks).
List<SaatBlogu> saatBloklari(Iterable<Yapilacak> ogeler) {
  final liste = [
    for (final o in ogeler)
      if (o.baslangicDk != null) SaatBlogu(o, o.baslangicDk!, o.baslangicDk! + blokSuresi(o)),
  ]..sort((a, b) => a.bas.compareTo(b.bas));
  return liste;
}

/// The to-dos that wait for an hour: open, without one, and the kind that can be given one.
List<Yapilacak> saatsizYapilacaklar(Iterable<Yapilacak> ogeler) => [for (final o in ogeler) if (o.siralanabilir) o];

/// The colour of a block: a to-do or task by its priority (red, purple, grey; none counts as normal), an event turquoise, a
/// reminder amber.
Color blokRengi(BuildContext context, Yapilacak o) => switch (o.tur) {
      YapilacakTuru.etkinlik => aliskanlikRengi(context, 'teal'),
      YapilacakTuru.hatirlatici => aliskanlikRengi(context, 'amber'),
      _ => oncelikRengi(context, o.oncelik) ?? Theme.of(context).colorScheme.primary,
    };

/// Where a block sits next to the ones it overlaps: lane [serit] of [seritSayisi].
class _Yerlesim {
  _Yerlesim(this.blok, this.serit);

  final SaatBlogu blok;
  final int serit;
  int seritSayisi = 1;
}

List<_Yerlesim> _yerlestir(List<SaatBlogu> bloklar) {
  final sonuc = <_Yerlesim>[];
  var kume = <_Yerlesim>[];
  final seritSonlari = <int>[];
  void kumeyiKapat() {
    for (final y in kume) {
      y.seritSayisi = seritSonlari.length;
    }
    kume = [];
    seritSonlari.clear();
  }

  for (final b in bloklar) {
    if (seritSonlari.isNotEmpty && seritSonlari.every((s) => s <= b.bas)) kumeyiKapat();
    var serit = seritSonlari.indexWhere((s) => s <= b.bas);
    if (serit < 0) {
      serit = seritSonlari.length;
      seritSonlari.add(b.bit);
    } else {
      seritSonlari[serit] = b.bit;
    }
    final y = _Yerlesim(b, serit);
    kume.add(y);
    sonuc.add(y);
  }
  kumeyiKapat();
  return sonuc;
}

/// The hour-by-hour view of a day (K-0040): the rows with an hour as blocks as long as their estimate (an event as long as it is).
/// With [yazabilir]:
/// - a long press on a to-do's block picks it up; moving it up or down changes its hour ([onSaat], in steps of [adim] minutes);
/// - dragging the handle at the bottom edge of its block changes the estimate ([onSure]);
/// - a to-do without an hour, from the strip above, is dragged onto the hours and gets the hour it is dropped on.
/// Google's events, reminders, tasks and done rows stay where they are.
///
/// Own widget rather than a package: the ones that move and stretch blocks (`kalender`, 0.x) bring their own controllers, week and
/// month layouts and four more dependencies for what is one column of blocks here, and the drags need tests that this keeps simple.
class SaatCizelgesi extends StatefulWidget {
  const SaatCizelgesi({
    super.key,
    required this.ogeler,
    required this.onAc,
    this.onSaat,
    this.onSure,
    this.saatYuksekligi = 56,
    this.adim = 15,
    this.simdi,
  });

  final List<Yapilacak> ogeler;
  final void Function(Yapilacak) onAc;

  /// A to-do's hour changed: the row and the new hour in minutes since midnight. Null turns moving off.
  final void Function(Yapilacak oge, int dakika)? onSaat;

  /// A to-do's estimate changed: the row and the new length in minutes. Null turns stretching off.
  final void Function(Yapilacak oge, int dakika)? onSure;

  /// Height of one hour in dp.
  final double saatYuksekligi;

  /// The minutes a drag snaps to.
  final int adim;

  /// The clock behind the "şu an" line; null (any day but today) draws none.
  final DateTime Function()? simdi;

  /// The drawn hours: from [baslangicSaat] to [bitisSaat], wider when a row falls outside them.
  static const baslangicSaat = 7;
  static const bitisSaat = 22;

  @override
  State<SaatCizelgesi> createState() => _SaatCizelgesiState();
}

class _SaatCizelgesiState extends State<SaatCizelgesi> {
  final _izgara = GlobalKey();

  /// The block that is being moved or stretched: its row and the start and length it shows now.
  String? _surukleKimlik;
  int _sureBas = 0;
  int _sureUzun = 0;
  double _toplamDy = 0;
  int _ilkBas = 0;
  int _ilkUzun = 0;

  /// The place an incoming to-do would take, while it is over the hours (minutes since midnight).
  int? _birakmaDk;

  /// Moves the "şu an" line as the minutes pass.
  Timer? _saatTiki;

  @override
  void initState() {
    super.initState();
    _tikiAyarla();
  }

  @override
  void didUpdateWidget(SaatCizelgesi eski) {
    super.didUpdateWidget(eski);
    _tikiAyarla();
  }

  void _tikiAyarla() {
    if (widget.simdi == null) {
      _saatTiki?.cancel();
      _saatTiki = null;
    } else {
      _saatTiki ??= Timer.periodic(const Duration(minutes: 1), (_) => setState(() {}));
    }
  }

  @override
  void dispose() {
    _saatTiki?.cancel();
    super.dispose();
  }

  /// Minutes since midnight on the wall clock in Istanbul (K-0014).
  int? get _simdiDk {
    final an = widget.simdi?.call();
    if (an == null) return null;
    final yerel = an.toUtc().add(istanbulFarki);
    return yerel.hour * 60 + yerel.minute;
  }

  bool get _tasinabilir => widget.onSaat != null;
  double get _dakikaBasinaDp => widget.saatYuksekligi / 60;

  int _ilk(List<SaatBlogu> b) => b.isEmpty ? SaatCizelgesi.baslangicSaat * 60 : (b.first.bas ~/ 60 * 60).clamp(0, SaatCizelgesi.baslangicSaat * 60);
  int _son(List<SaatBlogu> b) {
    final enGec = b.isEmpty ? 0 : b.map((x) => x.bit).reduce((a, c) => a > c ? a : c);
    final sonSaat = ((enGec + 59) ~/ 60 * 60);
    return sonSaat > SaatCizelgesi.bitisSaat * 60 ? (sonSaat > 24 * 60 ? 24 * 60 : sonSaat) : SaatCizelgesi.bitisSaat * 60;
  }

  int _yak(double dakika) => ((dakika / widget.adim).round() * widget.adim);

  // Moving a block: long press, then up and down.
  void _tasimaBasla(SaatBlogu b) {
    setState(() {
      _surukleKimlik = b.oge.kimlik;
      _ilkBas = b.bas;
      _ilkUzun = b.sure;
      _sureBas = b.bas;
      _sureUzun = b.sure;
      _toplamDy = 0;
    });
  }

  void _tasimaGuncelle(double dy, int ilkDk, int sonDk) {
    setState(() {
      _toplamDy = dy;
      _sureBas = _yak(_ilkBas + dy / _dakikaBasinaDp).clamp(ilkDk, sonDk - _sureUzun).toInt();
    });
  }

  void _tasimaBitir(SaatBlogu b) {
    final yeni = _sureBas;
    setState(() => _surukleKimlik = null);
    if (yeni != b.bas) widget.onSaat?.call(b.oge, yeni);
  }

  // Stretching a block: the handle at its bottom edge.
  void _boyutBasla(SaatBlogu b) {
    setState(() {
      _surukleKimlik = b.oge.kimlik;
      _ilkBas = b.bas;
      _ilkUzun = b.sure;
      _sureBas = b.bas;
      _sureUzun = b.sure;
      _toplamDy = 0;
    });
  }

  void _boyutGuncelle(double dy, int sonDk) {
    setState(() => _sureUzun = _yak(_ilkUzun + dy / _dakikaBasinaDp).clamp(widget.adim, 720).clamp(widget.adim, sonDk - _sureBas).toInt());
  }

  void _boyutBitir(SaatBlogu b) {
    final yeni = _sureUzun;
    setState(() => _surukleKimlik = null);
    if (yeni != b.sure) widget.onSure?.call(b.oge, yeni);
  }

  int? _noktadanDakika(Offset global, int ilkDk, int sonDk) {
    final kutu = _izgara.currentContext?.findRenderObject() as RenderBox?;
    if (kutu == null) return null;
    final yerel = kutu.globalToLocal(global);
    if (yerel.dx < 0 || yerel.dx > kutu.size.width || yerel.dy < -20 || yerel.dy > kutu.size.height + 20) return null;
    return _yak(ilkDk + yerel.dy / _dakikaBasinaDp).clamp(ilkDk, sonDk - 15).toInt();
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final bloklar = saatBloklari(widget.ogeler);
    final tumGun = [for (final o in widget.ogeler) if (o.tumGun && o.tur == YapilacakTuru.etkinlik) o];
    final bekleyenler = _tasinabilir ? saatsizYapilacaklar(widget.ogeler) : <Yapilacak>[];
    final ilkDk = _ilk(bloklar);
    final sonDk = _son(bloklar);
    final yukseklik = (sonDk - ilkDk) * _dakikaBasinaDp;
    final yerlesim = _yerlestir(bloklar);
    final sol = MediaQuery.textScalerOf(context).scale(48);
    final simdiDk = _simdiDk;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final o in tumGun)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Card(
              margin: EdgeInsets.zero,
              color: aliskanlikRengi(context, 'teal').withValues(alpha: 0.16),
              child: ListTile(dense: true, leading: const Icon(LucideIcons.calendar, size: 18), title: Text(o.baslik), onTap: () => widget.onAc(o)),
            ),
          ),
        if (bekleyenler.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text(
              'Saati yok: basılı tutup saate sürükle',
              style: tema.textTheme.labelMedium?.copyWith(color: tema.colorScheme.onSurfaceVariant),
            ),
          ),
          Wrap(
            key: const ValueKey('cizelge-saatsiz'),
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final o in bekleyenler)
                LongPressDraggable<Yapilacak>(
                  key: ValueKey('saatsiz-${o.kimlik}'),
                  data: o,
                  feedback: Material(
                    elevation: 6,
                    borderRadius: BorderRadius.circular(18),
                    child: _SaatsizCip(oge: o, vurgulu: true),
                  ),
                  childWhenDragging: Opacity(opacity: 0.4, child: _SaatsizCip(oge: o)),
                  onDragUpdate: (d) {
                    final dk = _noktadanDakika(d.globalPosition, ilkDk, sonDk);
                    if (dk != _birakmaDk) setState(() => _birakmaDk = dk);
                  },
                  onDragEnd: (_) => setState(() => _birakmaDk = null),
                  child: GestureDetector(onTap: () => widget.onAc(o), child: _SaatsizCip(oge: o)),
                ),
            ],
          ),
          const SizedBox(height: 10),
        ],
        DragTarget<Yapilacak>(
          onWillAcceptWithDetails: (_) => widget.onSaat != null,
          onAcceptWithDetails: (d) {
            // The feedback chip is held by its middle: the finger's line is its centre.
            final dk = _noktadanDakika(d.offset + const Offset(0, 18), ilkDk, sonDk);
            setState(() => _birakmaDk = null);
            if (dk != null) widget.onSaat?.call(d.data, dk);
          },
          builder: (context, _, _) => Container(
            key: _izgara,
            height: yukseklik,
            decoration: BoxDecoration(color: tema.cardTheme.color ?? tema.colorScheme.surfaceContainerLow, borderRadius: BorderRadius.circular(12)),
            clipBehavior: Clip.antiAlias,
            child: LayoutBuilder(
              builder: (context, kisit) {
                final genislik = kisit.maxWidth - sol - 8;
                return Stack(
                  clipBehavior: Clip.hardEdge,
                  children: [
                    for (var dk = ilkDk; dk < sonDk; dk += 60) ...[
                      Positioned(
                        left: 0,
                        top: (dk - ilkDk) * _dakikaBasinaDp,
                        width: sol,
                        child: Padding(
                          padding: const EdgeInsets.only(left: 8, top: 2),
                          child: Text(dakikaSaat(dk), style: tema.textTheme.labelSmall?.copyWith(color: tema.colorScheme.onSurfaceVariant)),
                        ),
                      ),
                      Positioned(left: sol, right: 0, top: (dk - ilkDk) * _dakikaBasinaDp, height: 1, child: ColoredBox(color: tema.colorScheme.outlineVariant)),
                    ],
                    if (_birakmaDk != null)
                      Positioned(
                        key: const ValueKey('cizelge-birakma'),
                        left: sol,
                        right: 8,
                        top: (_birakmaDk! - ilkDk) * _dakikaBasinaDp,
                        height: 30 * _dakikaBasinaDp,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: tema.colorScheme.primary.withValues(alpha: 0.15),
                            border: Border.all(color: tema.colorScheme.primary),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Align(alignment: Alignment.topLeft, child: Padding(padding: const EdgeInsets.all(4), child: Text(dakikaSaat(_birakmaDk!), style: tema.textTheme.labelSmall))),
                        ),
                      ),
                    for (final y in yerlesim) _blok(context, y, ilkDk, sonDk, genislik, sol),
                    if (simdiDk != null && simdiDk >= ilkDk && simdiDk < sonDk)
                      Positioned(
                        key: const ValueKey('cizelge-simdi'),
                        left: sol - 4,
                        right: 0,
                        top: (simdiDk - ilkDk) * _dakikaBasinaDp - 4,
                        height: 8,
                        child: IgnorePointer(
                          child: Semantics(
                            label: 'Şu an ${dakikaSaat(simdiDk)}',
                            child: Row(
                              children: [
                                Container(width: 8, height: 8, decoration: BoxDecoration(shape: BoxShape.circle, color: tema.colorScheme.error)),
                                Expanded(child: Container(height: 2, color: tema.colorScheme.error)),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _blok(BuildContext context, _Yerlesim y, int ilkDk, int sonDk, double genislik, double sol) {
    final tema = Theme.of(context);
    final b = y.blok;
    final o = b.oge;
    final suruklenen = _surukleKimlik == o.kimlik;
    final bas = suruklenen ? _sureBas : b.bas;
    final uzun = suruklenen ? _sureUzun : b.sure;
    final etkinlik = o.tur == YapilacakTuru.etkinlik;
    final hareketli = _tasinabilir && o.yapilacakMi && !o.yerel && !o.yapildi;
    final seritGenislik = genislik / y.seritSayisi;
    final serit = blokRengi(context, o);
    final renk = serit.withValues(alpha: o.yapildi ? 0.10 : 0.18);
    final yukseklik = uzun * _dakikaBasinaDp;
    final saatMetni = '${dakikaSaat(bas)}–${dakikaSaat(bas + uzun)}${suruklenen ? ' · ${sureMetni(uzun)}' : ''}';
    final saatStili = tema.textTheme.labelSmall?.copyWith(color: tema.colorScheme.onSurface.withValues(alpha: 0.85));
    final baslikStili = tema.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600, decoration: o.yapildi ? TextDecoration.lineThrough : null);
    final olcek = MediaQuery.textScalerOf(context);
    // Two lines when both fit; a short block says both on one.
    final ikiSatir = yukseklik >= olcek.scale((baslikStili?.fontSize ?? 12) + (saatStili?.fontSize ?? 11)) * 1.4 + 3;
    final saatYazisi = Text(saatMetni, key: suruklenen ? const ValueKey('blok-bilgi') : null, maxLines: 1, softWrap: false, style: saatStili);
    Widget baslikYazisi() => Text(o.baslik, maxLines: 1, overflow: TextOverflow.ellipsis, style: baslikStili);
    return Positioned(
      key: ValueKey('blok-${o.kimlik}'),
      left: sol + y.serit * seritGenislik,
      top: (bas - ilkDk) * _dakikaBasinaDp,
      width: seritGenislik - 2,
      height: yukseklik,
      child: GestureDetector(
        onTap: () => widget.onAc(o),
        onLongPressStart: hareketli ? (_) => _tasimaBasla(b) : null,
        onLongPressMoveUpdate: hareketli ? (d) => _tasimaGuncelle(d.offsetFromOrigin.dy, ilkDk, sonDk) : null,
        onLongPressEnd: hareketli ? (_) => _tasimaBitir(b) : null,
        onLongPressCancel: hareketli ? () => setState(() => _surukleKimlik = null) : null,
        child: Stack(
          children: [
            Positioned.fill(
              child: Material(
                elevation: suruklenen ? 6 : 0,
                color: renk,
                borderRadius: BorderRadius.circular(6),
                clipBehavior: Clip.antiAlias,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(width: 4, color: serit),
                    Expanded(
                      // A block shorter than its text is clipped, never an overflow.
                      child: ClipRect(
                        child: OverflowBox(
                          alignment: Alignment.topLeft,
                          minHeight: 0,
                          maxHeight: double.infinity,
                          child: Padding(
                            padding: EdgeInsets.fromLTRB(6, ikiSatir ? 3 : 0, 4, 0),
                            child: ikiSatir
                                ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [baslikYazisi(), saatYazisi])
                                : Row(
                                    children: [
                                      Flexible(flex: 2, child: baslikYazisi()),
                                      const SizedBox(width: 4),
                                      Flexible(child: ClipRect(child: saatYazisi)),
                                    ],
                                  ),
                          ),
                        ),
                      ),
                    ),
                    if (etkinlik) Padding(padding: const EdgeInsets.all(4), child: Icon(LucideIcons.lock, size: 12, color: tema.colorScheme.onSurfaceVariant)),
                  ],
                ),
              ),
            ),
            if (hareketli && widget.onSure != null)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: 20,
                child: GestureDetector(
                  key: ValueKey('boyut-${o.kimlik}'),
                  behavior: HitTestBehavior.opaque,
                  // From the touch-down, so the first few dp of the finger's way are not lost to the slop.
                  dragStartBehavior: DragStartBehavior.down,
                  onVerticalDragStart: (_) => _boyutBasla(b),
                  onVerticalDragUpdate: (d) => _boyutGuncelle(d.primaryDelta == null ? 0 : (_toplamDy += d.primaryDelta!), sonDk),
                  onVerticalDragEnd: (_) {
                    _toplamDy = 0;
                    _boyutBitir(b);
                  },
                  // No bar on a one-line block: it would cross the text (the drag still works).
                  child: !ikiSatir ? null : Align(
                    alignment: Alignment.bottomCenter,
                    child: Container(width: 28, height: 4, margin: const EdgeInsets.only(bottom: 3), decoration: BoxDecoration(color: serit, borderRadius: BorderRadius.circular(2))),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _SaatsizCip extends StatelessWidget {
  const _SaatsizCip({required this.oge, this.vurgulu = false});

  final Yapilacak oge;
  final bool vurgulu;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final serit = oncelikRengi(context, oge.oncelik) ?? tema.colorScheme.outline;
    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: vurgulu ? tema.colorScheme.primaryContainer : tema.colorScheme.surface,
          border: Border.all(color: tema.colorScheme.outlineVariant),
          borderRadius: BorderRadius.circular(18),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 36, maxWidth: 260),
          child: IntrinsicHeight(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(width: 4, color: serit),
                Flexible(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    child: Text(
                      oge.tahminDk == null ? oge.baslik : '${oge.baslik} · ${sureMetni(oge.tahminDk!)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      // The theme leaves `primaryContainer` at `primary`: the text on it is `onPrimary`.
                      style: vurgulu ? tema.textTheme.bodySmall?.copyWith(color: tema.colorScheme.onPrimary) : tema.textTheme.bodySmall,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// "Liste | Saat saat": the two looks of the day's rows.
class GorunumSecici extends StatelessWidget {
  const GorunumSecici({super.key, required this.saatSaat, required this.onDegisti});

  final bool saatSaat;
  final ValueChanged<bool> onDegisti;

  @override
  Widget build(BuildContext context) {
    return SegmentedButton<bool>(
      key: const ValueKey('gun-gorunum'),
      showSelectedIcon: false,
      style: const ButtonStyle(visualDensity: VisualDensity.compact),
      segments: const [
        ButtonSegment(value: false, label: Text('Liste'), icon: Icon(LucideIcons.list, size: 16)),
        ButtonSegment(value: true, label: Text('Saat saat'), icon: Icon(LucideIcons.clock, size: 16)),
      ],
      selected: {saatSaat},
      onSelectionChanged: (s) => onDegisti(s.first),
    );
  }
}
