import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../data/models/aliskanlik.dart';
import '../../data/models/gun_gorunum.dart';
import '../../data/repositories/bildirim_izni.dart';
import '../../routing/router.dart';
import '../../utils/aliskanlik_gorunum.dart';
import '../../utils/aliskanlik_gunu.dart';
import '../../data/models/brifing.dart';
import '../brifing/brifing_karti.dart';
import '../../utils/metin.dart';
import '../../utils/olcum_metinleri.dart' show tarihAdi;
import '../core/widgets.dart';
import '../gun/gun_view_model.dart';
import '../oturum/okuma_kaydi_sheet.dart';
import '../gun/oge_sheet.dart';
import '../gun/saat_cizelgesi.dart';
import '../gun/tik.dart';
import '../gun/yapilacak_formu.dart';
import '../gun/yapilacak_satiri.dart';
import '../shell/ust_sag.dart';
import 'aliskanlik_seridi.dart';
import 'bildirim_kapali_uyarisi.dart';
import 'bugun_kartlari_view_model.dart';
import 'bugun_view_model.dart';
import 'devret_sheet.dart';
import 'dunden_bandi.dart';
import 'gun_ozeti_karti.dart';
import 'sayi_giris_dialog.dart';

/// The Bugün tab (K-0024, K-0040): the day's summary with its load, what yesterday left, today's habits as rings and the
/// one list of things to do (plan items, tasks, reminders and events), each with its own "yaptım".
class BugunScreen extends StatelessWidget {
  static final _dundenBasi = GlobalKey(debugLabel: 'dunden-basi');

  const BugunScreen({
    super.key,
    required this.viewModel,
    required this.gun,
    this.kartlar,
    this.bildirimIzni,
    this.yazabilir = true,
    this.brifingIstegi,
  });

  /// The habit strip's data and writes.
  final BugunViewModel viewModel;

  /// The day view: the summary, the load, the left-overs and the list.
  final GunViewModel gun;

  /// The briefing card; without it (tests) there is none.
  final BugunKartlariViewModel? kartlar;

  /// Set by a tap on the morning notification (a new value each time): the briefing comes open and the list starts at the top.
  final String? brifingIstegi;

  /// The "Bildirimler kapalı" warning near the top; without it (tests) there is no warning.
  final BildirimIzni? bildirimIzni;

  /// False (the Asistan account) hides the write buttons.
  final bool yazabilir;

  Future<void> _tik(BuildContext context, Aliskanlik a) async {
    final mesaj = ScaffoldMessenger.of(context);
    final onceki = await viewModel.tikDegistir(a);
    mesaj
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(onceki >= 1 ? '${a.ad}: işaret kaldırıldı' : '${a.ad}: yapıldı'),
        action: SnackBarAction(label: 'Geri al', onPressed: () => viewModel.miktarYaz(a, onceki)),
        persist: false,
      ));
  }

  Future<void> _sayiGir(BuildContext context, Aliskanlik a) async {
    final yeni = await sayiGirisDialogu(context, baslik: a.ad, mevcut: a.bugun?.miktar ?? 0, birim: a.birim);
    if (yeni != null) await viewModel.miktarYaz(a, yeni);
  }

  @override
  Widget build(BuildContext context) {
    final bugun = gun.tarih;
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 64,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              trBuyuk(DateFormat('EEEE, d MMMM', 'tr').format(bugun)),
              style: Theme.of(context).textTheme.labelSmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant, letterSpacing: 0.8),
            ),
            const Text('Bugün'),
          ],
        ),
        actions: const [UstSagDugmeleri()],
      ),
      floatingActionButton: yazabilir
          ? FloatingActionButton(
              key: const ValueKey('bugun-yeni'),
              heroTag: 'bugun-yeni',
              tooltip: 'Yeni yapılacak',
              onPressed: () => yapilacakFormuAc(context, viewModel: gun, tarih: gun.tarih, bugun: gun.bugun),
              child: const Icon(LucideIcons.plus),
            )
          : null,
      body: ListenableBuilder(
        listenable: Listenable.merge([viewModel, gun, ?kartlar]),
        builder: (context, _) {
          final g = gun.gun;
          if (g == null) {
            if (gun.yukleniyor) return const YuklemeIskeleti();
            return BosDurum(metin: gun.hata ?? 'Gün alınamadı.', dugme: 'Tekrar dene', onPressed: gun.yukle);
          }
          return RefreshIndicator(
            onRefresh: () => Future.wait([gun.yukle(), viewModel.yukle(), ?kartlar?.yukle()]),
            child: OrtaGenislik(child: _liste(context, g)),
          );
        },
      ),
    );
  }

  Future<void> _kartIslemi(BuildContext context, Future<String?> Function() islem) async {
    final mesaj = ScaffoldMessenger.of(context);
    final hata = await islem();
    if (hata == null) return;
    mesaj
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(hata)));
  }

  /// The one action of each row of the briefing, the same as the web's: a row whose action would do nothing has none.
  BrifingIsi? _brifingIsi(BuildContext context, GunGorunum g, BrifingSatiri satir) => switch (satir.tur) {
        'kapasite' when yazabilir && g.yuk.asimDk > 0 && devredilecekler(g).isNotEmpty => (ad: 'Taşı', yap: () => devretAc(context, viewModel: gun)),
        'kalan' when yazabilir && g.dundenKalanlar.isNotEmpty => (
            ad: 'Bak',
            yap: () {
              final hedef = _dundenBasi.currentContext;
              if (hedef != null) Scrollable.ensureVisible(hedef, duration: const Duration(milliseconds: 250));
            },
          ),
        'hatirlatici' => (
            ad: 'Aç',
            yap: () => yazabilir && satir.bagliKimlikler.length == 1
                ? context.push('/hatirlatici/${satir.bagliKimlikler.single}/duzenle')
                : context.go(Rotalar.takvim),
          ),
        'onay' => (ad: 'Öneriler', yap: () => context.push(Rotalar.bildirimler)),
        'takvim' => (ad: 'Aç', yap: () => context.go('${Rotalar.takvim}?gun=${tarihMetni(gun.tarih)}')),
        _ => null,
      };

  Widget _liste(BuildContext context, GunGorunum g) {
    final tema = Theme.of(context);
    final planli = viewModel.planli;
    final devretAday = devredilecekler(g);
    final brifing = kartlar?.brifing;
    final ustte = <Widget>[
      if (gun.cevrimdisi || viewModel.cevrimdisi)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Text(
            'Çevrimdışısın; kaydettiklerin telefona yazılıyor, bağlantı gelince gönderilecek.',
            style: TextStyle(color: tema.colorScheme.onSurfaceVariant),
          ),
        ),
      if (bildirimIzni != null) BildirimKapaliUyarisi(izin: bildirimIzni!),
      if (brifing != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: BrifingKarti(
            brifing: brifing,
            acik: kartlar!.acik,
            onAcKapat: kartlar!.acKapat,
            isi: (satir) => _brifingIsi(context, g, satir),
            cevrimdisi: kartlar!.cevrimdisi,
            mesgul: kartlar!.mesgul,
            onYenile: kartlar!.yonetebilir ? () => _kartIslemi(context, kartlar!.yenile) : null,
            onKapat: kartlar!.yonetebilir ? () => _kartIslemi(context, kartlar!.bugunlukKapat) : null,
          ),
        ),
      if (kartlar?.hafta case final hafta?)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Card(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            child: ListTile(
              key: const ValueKey('hafta-bitti'),
              minTileHeight: 56,
              leading: const Icon(LucideIcons.calendarCheck),
              title: const Text('Hafta bitti'),
              subtitle: Text('${tarihAdi(hafta.baslangic, gun.tarih)} – ${tarihAdi(hafta.bitis, gun.tarih)} özeti hazır'),
              trailing: const Icon(LucideIcons.chevronRight, size: 18),
              onTap: () => context.push('${Rotalar.ozet}?hafta=${hafta.hafta}'),
            ),
          ),
        ),
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: GunOzetiKarti(
          gun: g,
          sayimla: brifing != null,
          onDevret: yazabilir && devretAday.isNotEmpty ? () => devretAc(context, viewModel: gun) : null,
          onYarinaBak: () => context.go(Rotalar.takvim),
        ),
      ),
      // Where the briefing's "Bak" goes.
      SizedBox.shrink(key: _dundenBasi),
      for (final d in g.dundenKalanlar)
        DundenBandi(
          dunden: d,
          onAl: yazabilir ? () => gun.bugunAl(d) : null,
          onBirak: yazabilir ? () => gun.dundenBirak(d) : null,
        ),
      if (planli.isNotEmpty) ...[
        _Baslik('Alışkanlıklar', eylem: 'Tümü', onEylem: () => context.go(Rotalar.aliskanliklar)),
        AliskanlikSeridi(
          aliskanliklar: planli,
          yazabilir: yazabilir,
          onTik: (a) => _tik(context, a),
          onArti: (a) => viewModel.miktarYaz(a, (a.bugun?.miktar ?? 0) + adim(a)),
          onSayiGir: (a) => _sayiGir(context, a),
          onRafAc: (a) => okumaKaydiAc(context, aliskanlik: a),
        ),
      ],
      _Baslik('Yapılacaklar · ${g.acikSayi}', eylem: 'Takvim', onEylem: () => context.go(Rotalar.takvim)),
      Padding(padding: const EdgeInsets.only(bottom: 8), child: GorunumSecici(saatSaat: gun.saatSaat, onDegisti: (v) => gun.saatSaat = v)),
    ];
    return CustomScrollView(
      // A new list after a tap on the notification: it starts at the top, where the briefing is.
      key: ValueKey('bugun-liste-${brifingIstegi ?? ''}'),
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          sliver: SliverList(delegate: SliverChildListDelegate(ustte)),
        ),
        if (g.ogeler.isEmpty)
          const SliverPadding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            sliver: SliverToBoxAdapter(child: BosKart(key: ValueKey('gun-bos'), metin: 'Bugün için yapılacak yok.')),
          )
        else if (gun.saatSaat)
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: SliverToBoxAdapter(
              child: SaatCizelgesi(
                ogeler: g.ogeler,
                simdi: gun.bugunMu ? () => gun.simdi : null,
                onAc: (o) => ogeAc(context, viewModel: gun, oge: o, yazabilir: yazabilir),
                onSaat: yazabilir ? gun.saatDegistir : null,
                onSure: yazabilir ? gun.sureDegistir : null,
              ),
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: GunListesiSliver(
              ogeler: g.ogeler,
              onAc: (o) => ogeAc(context, viewModel: gun, oge: o, yazabilir: yazabilir),
              onYaptim: yazabilir ? (o) => tikAt(context, gun, o) : null,
              onYerDegistir: yazabilir ? gun.yerDegistir : null,
            ),
          ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
          sliver: SliverToBoxAdapter(
            child: g.ogeler.isEmpty || gun.saatSaat
                ? null
                : ListeYardimi(yazabilir: yazabilir),
          ),
        ),
      ],
    );
  }
}

class _Baslik extends StatelessWidget {
  const _Baslik(this.metin, {this.eylem, this.onEylem});

  final String metin;
  final String? eylem;
  final VoidCallback? onEylem;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(
              trBuyuk(metin),
              style: tema.textTheme.labelMedium?.copyWith(color: tema.colorScheme.onSurfaceVariant, letterSpacing: 0.8, fontWeight: FontWeight.w600),
            ),
          ),
          if (eylem != null) TextButton(onPressed: onEylem, style: TextButton.styleFrom(minimumSize: const Size(48, 48)), child: Text(eylem!)),
        ],
      ),
    );
  }
}
