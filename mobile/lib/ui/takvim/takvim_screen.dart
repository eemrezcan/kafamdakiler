import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/models/gun_gorunum.dart';
import '../../utils/metin.dart';
import '../core/renkler.dart';
import '../core/widgets.dart';
import '../gun/oge_sheet.dart';
import '../gun/saat_cizelgesi.dart';
import '../gun/tik.dart';
import '../gun/yapilacak_formu.dart';
import '../gun/yapilacak_satiri.dart';
import '../shell/ust_sag.dart';
import 'takvim_view_model.dart';

/// The Takvim tab (K-0024, K-0040): week or month, a dot per kind of thing on each day, the list of the chosen day with its load,
/// what is coming up, and ＋ for a new "yapılacak" (with the reminder switch).
class TakvimScreen extends StatelessWidget {
  const TakvimScreen({super.key, required this.viewModel, this.yazabilir = true});

  final TakvimViewModel viewModel;

  /// False (the Asistan account) hides ＋ and the write buttons.
  final bool yazabilir;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 64,
        title: ListenableBuilder(
          listenable: viewModel,
          builder: (context, _) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                trBuyuk(DateFormat('MMMM y', 'tr').format(viewModel.secili)),
                style: tema.textTheme.labelSmall?.copyWith(color: tema.colorScheme.onSurfaceVariant, letterSpacing: 0.8),
              ),
              const Text('Takvim'),
            ],
          ),
        ),
        actions: const [UstSagDugmeleri()],
      ),
      floatingActionButton: yazabilir
          ? FloatingActionButton(
              key: const ValueKey('takvim-yeni'),
              tooltip: 'Yeni yapılacak',
              onPressed: () => yapilacakFormuAc(context, viewModel: viewModel.gun, tarih: viewModel.secili, bugun: viewModel.bugun),
              child: const Icon(LucideIcons.plus),
            )
          : null,
      body: ListenableBuilder(
        listenable: Listenable.merge([viewModel, viewModel.gun]),
        builder: (context, _) => RefreshIndicator(
          onRefresh: viewModel.yukle,
          child: OrtaGenislik(child: _icerik(context)),
        ),
      ),
    );
  }

  Future<void> _yenidenBaglan(BuildContext context) async {
    final mesaj = ScaffoldMessenger.of(context);
    final sonuc = await viewModel.googleAdresiAl();
    if (sonuc.adres != null) {
      await launchUrl(sonuc.adres!, mode: LaunchMode.externalApplication);
    } else if (sonuc.hata != null) {
      mesaj
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(sonuc.hata!)));
    }
  }

  Widget _icerik(BuildContext context) {
    final tema = Theme.of(context);
    final gun = viewModel.gun.gun;
    final aralik = viewModel.aralik;
    final vm = viewModel.gun;
    final ust = <Widget>[
      if (viewModel.cevrimdisi || viewModel.gun.cevrimdisi)
        _Girinti(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              'Çevrimdışısın; son okunan takvim gösteriliyor.',
              style: TextStyle(color: tema.colorScheme.onSurfaceVariant),
            ),
          ),
        ),
      if (viewModel.googleYenidenBaglan)
        _Girinti(
          child: _GoogleUyarisi(onYenidenBaglan: yazabilir ? () => _yenidenBaglan(context) : null),
        ),
      _Girinti(
        child: SegmentedButton<TakvimGorunumu>(
          key: const ValueKey('takvim-gorunum'),
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: TakvimGorunumu.hafta, label: Text('Hafta')),
            ButtonSegment(value: TakvimGorunumu.ay, label: Text('Ay')),
          ],
          selected: {viewModel.gorunum},
          onSelectionChanged: (s) => viewModel.gorunumDegistir(s.first),
        ),
      ),
      const SizedBox(height: 8),
      _Girinti(child: _Gezgin(viewModel: viewModel)),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: viewModel.gorunum == TakvimGorunumu.hafta
            ? _HaftaSeridi(viewModel: viewModel, aralik: aralik)
            : _AyIzgarasi(viewModel: viewModel, aralik: aralik),
      ),
      if (viewModel.gorunum == TakvimGorunumu.ay) const _Girinti(child: _Aciklama()),
      if (viewModel.hata != null && aralik == null)
        _Girinti(
          child: Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(
              children: [
                Expanded(child: Text(viewModel.hata!, style: TextStyle(color: tema.colorScheme.error))),
                TextButton(onPressed: viewModel.yukle, child: const Text('Tekrar dene')),
              ],
            ),
          ),
        ),
      const SizedBox(height: 8),
      _Girinti(child: _GunBasligi(tarih: viewModel.secili, yuk: gun?.yuk)),
      _Girinti(child: Padding(padding: const EdgeInsets.only(bottom: 8), child: GorunumSecici(saatSaat: vm.saatSaat, onDegisti: (v) => vm.saatSaat = v))),
    ];
    final alt = <Widget>[
      const SizedBox(height: 8),
      if (aralik != null && aralik.yaklasan.isNotEmpty) ...[
        _Girinti(
          child: Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 4),
            child: Text(
              'YAKLAŞAN',
              style: tema.textTheme.labelMedium?.copyWith(color: tema.colorScheme.onSurfaceVariant, letterSpacing: 0.8, fontWeight: FontWeight.w600),
            ),
          ),
        ),
        // Each row names its day (sözleşme E1); a tap shows that day in the calendar. Ticking is done from the day's own list.
        _Girinti(
          child: YapilacakListesi(
            key: const ValueKey('takvim-yaklasan'),
            ogeler: aralik.yaklasan,
            gunGoster: true,
            onAc: (o) {
              if (o.tarih != null) viewModel.sec(o.tarih!);
            },
          ),
        ),
      ],
    ];
    // Room for the ＋ button under the last row. The strip and the grid use the width up to 8 dp from the edges, so a day cell
    // is at least 48 dp wide at 360 dp; everything else is held in [_Girinti] (16 dp from the edges).
    return CustomScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        SliverPadding(padding: const EdgeInsets.only(top: 8), sliver: SliverList(delegate: SliverChildListDelegate(ust))),
        if (gun == null || gun.ogeler.isEmpty)
          SliverToBoxAdapter(child: _Girinti(child: _GunBos(viewModel: viewModel, gun: gun)))
        else if (vm.saatSaat)
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: SliverToBoxAdapter(
              child: SaatCizelgesi(
                ogeler: gun.ogeler,
                simdi: vm.bugunMu ? () => vm.simdi : null,
                onAc: (o) => ogeAc(context, viewModel: vm, oge: o, yazabilir: yazabilir),
                onSaat: yazabilir ? vm.saatDegistir : null,
                onSure: yazabilir ? vm.sureDegistir : null,
              ),
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: GunListesiSliver(
              ogeler: gun.ogeler,
              onAc: (o) => ogeAc(context, viewModel: vm, oge: o, yazabilir: yazabilir),
              onYaptim: yazabilir ? (o) => tikAt(context, vm, o) : null,
              onYerDegistir: yazabilir ? vm.yerDegistir : null,
            ),
          ),
        if (gun != null && gun.ogeler.isNotEmpty && !vm.saatSaat)
          SliverToBoxAdapter(child: _Girinti(child: ListeYardimi(yazabilir: yazabilir))),
        SliverPadding(padding: const EdgeInsets.only(bottom: 96), sliver: SliverList(delegate: SliverChildListDelegate(alt))),
      ],
    );
  }
}

/// The warning that Google's link is cut: the calendar's events are not being updated until it is made again.
class _GoogleUyarisi extends StatelessWidget {
  const _GoogleUyarisi({this.onYenidenBaglan});

  final VoidCallback? onYenidenBaglan;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Card(
        key: const ValueKey('takvim-google-uyari'),
        margin: EdgeInsets.zero,
        color: tema.colorScheme.errorContainer,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
          child: Row(
            children: [
              Icon(LucideIcons.triangleAlert, size: 18, color: tema.colorScheme.onErrorContainer),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Google Takvim bağlantısı koptu; etkinlikler güncellenmiyor.',
                  style: tema.textTheme.bodyMedium?.copyWith(color: tema.colorScheme.onErrorContainer),
                ),
              ),
              if (onYenidenBaglan != null)
                TextButton(
                  key: const ValueKey('takvim-google-baglan'),
                  onPressed: onYenidenBaglan,
                  style: TextButton.styleFrom(minimumSize: const Size(48, 48), foregroundColor: tema.colorScheme.onErrorContainer),
                  child: const Text('Yeniden bağlan'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// What stands where the day's list would: the skeleton while it loads, the error, or "nothing on this day".
class _GunBos extends StatelessWidget {
  const _GunBos({required this.viewModel, required this.gun});

  final TakvimViewModel viewModel;
  final GunGorunum? gun;

  @override
  Widget build(BuildContext context) {
    final vm = viewModel.gun;
    if (gun == null) {
      if (vm.yukleniyor) return const SizedBox(height: 120, child: YuklemeIskeleti(adet: 2, yukseklik: 48));
      return BosKart(metin: vm.hata ?? 'Gün alınamadı.', onTap: vm.yukle);
    }
    return const BosKart(key: ValueKey('takvim-gun-bos'), metin: 'Bu gün için bir şey yok.');
  }
}

/// 16 dp from the edges, for what is not the strip or the grid.
class _Girinti extends StatelessWidget {
  const _Girinti({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: child);
}

/// "‹  9 – 15 Kasım  ›" and "Bugün".
class _Gezgin extends StatelessWidget {
  const _Gezgin({required this.viewModel});

  final TakvimViewModel viewModel;

  String _etiket() {
    final r = viewModel.gorunenAralik;
    if (viewModel.gorunum == TakvimGorunumu.ay) return trBuyuk(DateFormat('MMMM y', 'tr').format(viewModel.secili));
    final g = DateFormat('d MMMM', 'tr');
    final ilk = r.baslangic.month == r.bitis.month ? DateFormat('d', 'tr').format(r.baslangic) : g.format(r.baslangic);
    return '$ilk – ${g.format(r.bitis)}';
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final gerek = viewModel.secili != viewModel.bugun;
    return Row(
      children: [
        IconButton(
          key: const ValueKey('takvim-geri'),
          tooltip: viewModel.gorunum == TakvimGorunumu.hafta ? 'Önceki hafta' : 'Önceki ay',
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          icon: const Icon(LucideIcons.chevronLeft),
          onPressed: () => viewModel.kaydir(-1),
        ),
        Expanded(child: Text(_etiket(), textAlign: TextAlign.center, style: tema.textTheme.titleSmall)),
        if (gerek) TextButton(key: const ValueKey('takvim-bugun'), onPressed: viewModel.bugunGit, child: const Text('Bugün')),
        IconButton(
          key: const ValueKey('takvim-ileri'),
          tooltip: viewModel.gorunum == TakvimGorunumu.hafta ? 'Sonraki hafta' : 'Sonraki ay',
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          icon: const Icon(LucideIcons.chevronRight),
          onPressed: () => viewModel.kaydir(1),
        ),
      ],
    );
  }
}

const _kisaGunler = ['Pzt', 'Sal', 'Çar', 'Per', 'Cum', 'Cmt', 'Paz'];

/// The kinds a day's dot can stand for, with the colour both clients use: to-do purple, task blue, reminder amber, event
/// turquoise, and red for a day that does not fit.
List<({String ad, Color renk, bool Function(TakvimGunu) var_})> _noktaTurleri(BuildContext context) => [
      (ad: 'Yapılacak', renk: Theme.of(context).colorScheme.primary, var_: (g) => g.sayilar.plan > 0),
      (ad: 'Görev', renk: aliskanlikRengi(context, 'blue'), var_: (g) => g.sayilar.gorev > 0),
      (ad: 'Hatırlatıcı', renk: aliskanlikRengi(context, 'amber'), var_: (g) => g.sayilar.hatirlatici > 0),
      (ad: 'Etkinlik', renk: aliskanlikRengi(context, 'teal'), var_: (g) => g.sayilar.etkinlik > 0),
      (ad: 'Sığmıyor', renk: Theme.of(context).colorScheme.error, var_: (g) => g.yukAsimi),
    ];

Widget _nokta(Color renk, {Key? key}) => Container(
      key: key,
      width: 5,
      height: 5,
      margin: const EdgeInsets.symmetric(horizontal: 1.5),
      decoration: BoxDecoration(shape: BoxShape.circle, color: renk),
    );

/// The dots under a day. On the chosen (filled) cell they sit on a light strip, so every colour stays readable.
class _Noktalar extends StatelessWidget {
  const _Noktalar({required this.gun, required this.secili});

  final TakvimGunu? gun;
  final bool secili;

  @override
  Widget build(BuildContext context) {
    final g = gun;
    final turler = g == null ? const <({String ad, Color renk, bool Function(TakvimGunu) var_})>[] : [for (final t in _noktaTurleri(context)) if (t.var_(g)) t];
    return SizedBox(
      height: 9,
      child: turler.isEmpty
          ? null
          : Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 1.5, vertical: 2),
                // Wider than one dot: a lone violet one would look like a hole in the violet cell.
                constraints: secili ? const BoxConstraints(minWidth: 20) : null,
                decoration: secili ? BoxDecoration(color: Theme.of(context).colorScheme.surface, borderRadius: BorderRadius.circular(5)) : null,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [for (final t in turler) _nokta(t.renk, key: ValueKey('nokta-${t.ad}'))],
                ),
              ),
            ),
    );
  }
}

/// What the dots mean, one line under the month grid (it wraps only when the text is very large).
class _Aciklama extends StatelessWidget {
  const _Aciklama();

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final stil = tema.textTheme.labelSmall?.copyWith(color: tema.colorScheme.onSurfaceVariant);
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Wrap(
        key: const ValueKey('takvim-aciklama'),
        alignment: WrapAlignment.center,
        spacing: 8,
        runSpacing: 2,
        children: [
          for (final t in _noktaTurleri(context))
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [_nokta(t.renk), const SizedBox(width: 2), Text(t.ad, style: stil)],
            ),
        ],
      ),
    );
  }
}

class _HaftaSeridi extends StatelessWidget {
  const _HaftaSeridi({required this.viewModel, required this.aralik});

  final TakvimViewModel viewModel;
  final TakvimAraligi? aralik;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final basi = viewModel.gorunenAralik.baslangic;
    return Row(
      children: [
        for (var i = 0; i < 7; i++)
          Expanded(
            child: Builder(builder: (context) {
              final gun = DateTime.utc(basi.year, basi.month, basi.day + i);
              final secili = gun == viewModel.secili;
              final bugun = gun == viewModel.bugun;
              return Semantics(
                button: true,
                selected: secili,
                label: DateFormat('d MMMM EEEE', 'tr').format(gun),
                excludeSemantics: true,
                child: InkWell(
                  key: ValueKey('takvim-gun-${gun.day}-${gun.month}'),
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => viewModel.sec(gun),
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 64),
                    margin: const EdgeInsets.symmetric(horizontal: 1),
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    decoration: BoxDecoration(
                      color: secili ? tema.colorScheme.primary : null,
                      borderRadius: BorderRadius.circular(10),
                      border: bugun && !secili ? Border.all(color: tema.colorScheme.primary) : null,
                    ),
                    child: Column(
                      children: [
                        Text(_kisaGunler[i], style: tema.textTheme.labelSmall?.copyWith(color: secili ? tema.colorScheme.onPrimary : tema.colorScheme.onSurfaceVariant)),
                        const SizedBox(height: 2),
                        Text(
                          '${gun.day}',
                          style: tema.textTheme.titleMedium?.copyWith(color: secili ? tema.colorScheme.onPrimary : null, fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 2),
                        _Noktalar(gun: aralik?.gun(gun), secili: secili),
                      ],
                    ),
                  ),
                ),
              );
            }),
          ),
      ],
    );
  }
}

class _AyIzgarasi extends StatelessWidget {
  const _AyIzgarasi({required this.viewModel, required this.aralik});

  final TakvimViewModel viewModel;
  final TakvimAraligi? aralik;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final basi = viewModel.gorunenAralik.baslangic;
    final ay = viewModel.secili.month;
    return Column(
      children: [
        Row(
          children: [
            for (final g in _kisaGunler)
              Expanded(child: Center(child: Text(g, style: tema.textTheme.labelSmall?.copyWith(color: tema.colorScheme.onSurfaceVariant)))),
          ],
        ),
        for (var hafta = 0; hafta < ayHaftaSayisi(viewModel.secili); hafta++)
          Row(
            children: [
              for (var i = 0; i < 7; i++)
                Expanded(
                  child: Builder(builder: (context) {
                    final gun = DateTime.utc(basi.year, basi.month, basi.day + hafta * 7 + i);
                    final secili = gun == viewModel.secili;
                    final bugun = gun == viewModel.bugun;
                    final digerAy = gun.month != ay;
                    return Semantics(
                      button: true,
                      selected: secili,
                      label: DateFormat('d MMMM EEEE', 'tr').format(gun),
                      excludeSemantics: true,
                      child: InkWell(
                        key: ValueKey('takvim-gun-${gun.day}-${gun.month}'),
                        borderRadius: BorderRadius.circular(8),
                        onTap: () => viewModel.sec(gun),
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 48),
                          alignment: Alignment.center,
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          decoration: BoxDecoration(
                            color: secili ? tema.colorScheme.primary : null,
                            borderRadius: BorderRadius.circular(8),
                            border: bugun && !secili ? Border.all(color: tema.colorScheme.primary) : null,
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                '${gun.day}',
                                style: tema.textTheme.bodyMedium?.copyWith(
                                  color: secili ? tema.colorScheme.onPrimary : (digerAy ? tema.colorScheme.outline : null),
                                ),
                              ),
                              const SizedBox(height: 2),
                              _Noktalar(gun: aralik?.gun(gun), secili: secili),
                            ],
                          ),
                        ),
                      ),
                    );
                  }),
                ),
            ],
          ),
      ],
    );
  }
}

/// "Salı 10 Kasım" and the day's load, over its list.
class _GunBasligi extends StatelessWidget {
  const _GunBasligi({required this.tarih, required this.yuk});

  final DateTime tarih;
  final GunYuku? yuk;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              trBuyuk(DateFormat('EEEE d MMMM', 'tr').format(tarih)),
              key: const ValueKey('takvim-gun-adi'),
              overflow: TextOverflow.ellipsis,
              style: tema.textTheme.labelMedium?.copyWith(color: tema.colorScheme.onSurfaceVariant, letterSpacing: 0.8, fontWeight: FontWeight.w600),
            ),
          ),
          if (yuk != null && yuk!.kapasiteDk > 0) ...[
            const SizedBox(width: 8),
            Text(
              '${sureMetni(yuk!.toplamDk)} / ${sureMetni(yuk!.kapasiteDk)}',
              key: const ValueKey('takvim-gun-yuku'),
              style: tema.textTheme.labelMedium?.copyWith(color: yuk!.asimDk > 0 ? tema.colorScheme.error : tema.colorScheme.onSurfaceVariant),
            ),
          ],
        ],
      ),
    );
  }
}
