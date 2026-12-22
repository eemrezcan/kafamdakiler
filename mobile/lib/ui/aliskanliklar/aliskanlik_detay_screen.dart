import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../config/app_theme.dart';
import '../../data/models/aliskanlik.dart';
import '../../data/models/enums.dart';
import '../../data/models/oturum.dart';
import '../../data/repositories/kullanici_repository.dart';
import '../../utils/aliskanlik_gorunum.dart';
import '../../utils/dogrulama.dart';
import '../../utils/metin.dart';
import '../core/ikonlar.dart';
import '../core/renkler.dart';
import '../core/widgets.dart';
import '../oturum/okuma_kaydi_sheet.dart';
import 'aliskanlik_detay_view_model.dart';
import 'aliskanlik_karti.dart' show yuzdeMetni;
import 'gun_cizimleri.dart';
import 'raf_bolumu.dart';

enum _Menu { duzenle, arsivle, sil }

class AliskanlikDetayScreen extends StatelessWidget {
  const AliskanlikDetayScreen({super.key, required this.viewModel});

  final AliskanlikDetayViewModel viewModel;

  Future<void> _menu(BuildContext context, _Menu secim) async {
    final mesaj = ScaffoldMessenger.of(context);
    final router = GoRouter.of(context);
    switch (secim) {
      case _Menu.duzenle:
        router.push('/aliskanlik/${viewModel.id}/duzenle');
      case _Menu.arsivle:
        final yeniArsiv = !viewModel.aliskanlik!.arsivlendi;
        final hata = await viewModel.arsivDegistir();
        mesaj.showSnackBar(SnackBar(
          content: Text(hata ?? (yeniArsiv ? 'Arşivlendi' : 'Arşivden çıkarıldı')),
        ));
      case _Menu.sil:
        final onay = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Alışkanlık silinsin mi?'),
            content: Text(
              '"${viewModel.aliskanlik!.ad}" ve tüm kayıtları, öğeleri, oturumları ve fotoğrafları silinir. Bu geri alınamaz.',
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Vazgeç')),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: Theme.of(context).colorScheme.error),
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Sil'),
              ),
            ],
          ),
        );
        if (onay != true) return;
        final hata = await viewModel.sil();
        if (hata != null) {
          mesaj.showSnackBar(SnackBar(content: Text(hata)));
        } else {
          mesaj.showSnackBar(const SnackBar(content: Text('Silindi')));
          router.pop();
        }
    }
  }

  @override
  Widget build(BuildContext context) {
    final sahip = context.watch<KullaniciRepository>().sahip;
    final tema = Theme.of(context);
    return ListenableBuilder(
      listenable: viewModel,
      builder: (context, _) {
        final a = viewModel.aliskanlik;
        return Scaffold(
          appBar: AppBar(
            title: Text(
              trBuyuk('Alışkanlıklar'),
              style: tema.textTheme.labelMedium?.copyWith(color: tema.colorScheme.onSurfaceVariant, letterSpacing: 0.8),
            ),
            titleSpacing: 0,
            actions: [
              if (sahip && a != null)
                PopupMenuButton<_Menu>(
                  tooltip: 'Diğer işlemler',
                  icon: const Icon(LucideIcons.ellipsisVertical),
                  onSelected: (s) => _menu(context, s),
                  itemBuilder: (context) => [
                    const PopupMenuItem(value: _Menu.duzenle, child: Text('Düzenle')),
                    PopupMenuItem(value: _Menu.arsivle, child: Text(a.arsivlendi ? 'Arşivden çıkar' : 'Arşivle')),
                    PopupMenuItem(value: _Menu.sil, child: Text('Sil', style: TextStyle(color: Theme.of(context).colorScheme.error))),
                  ],
                ),
            ],
          ),
          body: a == null
              ? (viewModel.yukleniyor
                  ? const Center(child: CircularProgressIndicator())
                  : BosDurum(
                      metin: viewModel.hata ?? 'Alışkanlık bulunamadı.',
                      dugme: 'Tekrar dene',
                      onPressed: viewModel.yukle,
                    ))
              : RefreshIndicator(
                  onRefresh: viewModel.yukle,
                  child: OrtaGenislik(child: _Icerik(viewModel: viewModel, aliskanlik: a, sahip: sahip)),
                ),
        );
      },
    );
  }
}

class _Icerik extends StatelessWidget {
  const _Icerik({required this.viewModel, required this.aliskanlik, required this.sahip});

  final AliskanlikDetayViewModel viewModel;
  final Aliskanlik aliskanlik;
  final bool sahip;

  @override
  Widget build(BuildContext context) {
    final a = aliskanlik;
    final tema = Theme.of(context);
    final soluk = tema.colorScheme.onSurfaceVariant;
    final renk = aliskanlikRengi(context, a.renk);
    final gunler = viewModel.gunler;
    final kayitVar = gunler != null && gunler.any((g) => g.miktar > 0);
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        Row(
          children: [
            CircleAvatar(
              radius: 23,
              backgroundColor: renk.withValues(alpha: 0.16),
              child: Icon(lucideIkonu(a.ikon), color: renk, size: 24),
            ),
            const SizedBox(width: 12),
            Expanded(child: Text(a.ad, style: tema.textTheme.headlineSmall)),
          ],
        ),
        const SizedBox(height: 8),
        Text(hedefSatiri(a), style: TextStyle(color: soluk)),
        if (a.arsivlendi)
          const Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: EdgeInsets.only(top: 8),
              child: Chip(avatar: Icon(LucideIcons.archive, size: 16), label: Text('Arşivde')),
            ),
          ),
        const SizedBox(height: 16),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Istatistik(etiket: 'Güç', deger: yuzdeMetni(a.guc)),
              const SizedBox(width: 12),
              _Istatistik(etiket: a.siklik == Siklik.haftadaN ? 'Seri (hafta)' : 'Seri', deger: '${a.seri}'),
              const SizedBox(width: 12),
              _Istatistik(etiket: 'En uzun seri', deger: '${a.enUzunSeri}'),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Text(
          'Güç, düzenin: yaptığın her gün artar, kaçırınca biraz düşer; tek kaçırma sıfırlamaz.',
          style: tema.textTheme.bodySmall?.copyWith(color: soluk),
        ),
        if (a.tur == AliskanlikTuru.raf) ...[
          const SizedBox(height: 16),
          RafBolumu(
            aliskanlik: a,
            ogeler: viewModel.ogeler,
            bugun: viewModel.bugun,
            sahip: sahip,
            onOkudum: () => okumaKaydiAc(context, aliskanlik: a, raftaAcik: true),
          ),
        ],
        const SizedBox(height: 16),
        if (gunler == null)
          Text('Günler ve grafik için internet bağlantısı gerekir.', style: TextStyle(color: soluk))
        else if (!kayitVar)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Text('Henüz kayıt yok.', textAlign: TextAlign.center, style: TextStyle(color: soluk)),
          )
        else ...[
          Panel(
            baslik: 'Günler',
            child: GunHaritasi(gunler: gunler, olusturulma: a.olusturulma, birim: a.birim, renk: renk),
          ),
          if (a.olcu == Olcu.sayili) ...[
            const SizedBox(height: 16),
            Panel(
              baslik: 'Günlük miktar (${a.birim ?? ''})',
              child: MiktarGrafigi(
                gunler: gunler.length > 30 ? gunler.sublist(gunler.length - 30) : gunler,
                hedef: a.gunlukHedef,
                birim: a.birim ?? '',
                renk: renk,
              ),
            ),
          ],
        ],
        if (viewModel.oturumlar.isNotEmpty) ...[
          const SizedBox(height: 16),
          _SonOturumlar(oturumlar: viewModel.oturumlar),
        ],
      ],
    );
  }
}

class _SonOturumlar extends StatelessWidget {
  const _SonOturumlar({required this.oturumlar});

  final List<Oturum> oturumlar;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final soluk = tema.textTheme.bodySmall?.copyWith(color: tema.colorScheme.onSurfaceVariant);
    return Panel(
      key: const ValueKey('detay-oturumlar'),
      baslik: 'Son oturumlar',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, o) in oturumlar.indexed) ...[
            if (i > 0) Divider(height: 1, color: tema.colorScheme.outlineVariant),
            InkWell(
              onTap: () => context.push('/oge/${o.ogeId}'),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${o.ogeAd ?? ''} · ${sayiMetni(o.baslangicKonum)} → ${sayiMetni(o.bitisKonum)}'),
                    const SizedBox(height: 2),
                    Text(
                      '${DateFormat('d MMMM', 'tr').format(o.tarih)}${(o.dakika ?? 0) > 0 ? ' · ${_sure(o.dakika!)}' : ''}',
                      style: soluk,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// "40 dk", "2 sa 5 dk", as on the web.
  String _sure(int dk) => dk < 60
      ? '$dk dk'
      : dk % 60 == 0
          ? '${dk ~/ 60} sa'
          : '${dk ~/ 60} sa ${dk % 60} dk';
}

/// A stat box like the web's `.kd-stat`: hairline border, small uppercase label on top, the value below.
class _Istatistik extends StatelessWidget {
  const _Istatistik({required this.etiket, required this.deger});

  final String etiket;
  final String deger;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: tema.colorScheme.surface,
          border: Border.all(color: tema.colorScheme.outlineVariant),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              trBuyuk(etiket),
              style: tema.textTheme.labelSmall?.copyWith(color: tema.colorScheme.onSurfaceVariant, letterSpacing: 0.6),
            ),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(deger, style: KdYazi.of(context).sayi.copyWith(fontSize: 22, fontWeight: FontWeight.w600)),
            ),
          ],
        ),
      ),
    );
  }
}
