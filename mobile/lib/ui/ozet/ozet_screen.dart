import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../data/models/ozet.dart';
import '../../routing/router.dart';
import '../../utils/aliskanlik_gunu.dart';
import '../../utils/olcum_metinleri.dart';
import '../core/widgets.dart';
import 'ozet_view_model.dart';

/// "Haftalık özet" (K-0049), laid out like the web's /Ozet: the week selector, four numbers, what was left, then what was
/// done. A number or a section with no record behind it is not shown.
class OzetScreen extends StatelessWidget {
  const OzetScreen({super.key, required this.viewModel});

  final OzetViewModel viewModel;

  Future<void> _git(BuildContext context, String hafta) async {
    final messenger = ScaffoldMessenger.of(context);
    final mesaj = await viewModel.git(hafta);
    if (mesaj == null) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(mesaj)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Haftalık özet')),
      body: ListenableBuilder(
        listenable: viewModel,
        builder: (context, _) {
          final o = viewModel.ozet;
          if (o == null) {
            if (viewModel.hata != null) {
              return BosDurum(ikon: LucideIcons.cloudOff, metin: viewModel.hata!, dugme: 'Tekrar dene', onPressed: viewModel.yukle);
            }
            return const YuklemeIskeleti(yukseklik: 72);
          }
          return RefreshIndicator(
            onRefresh: viewModel.yukle,
            child: OrtaGenislik(
              child: ListView(
                key: ValueKey('ozet-${o.hafta}'),
                physics: const AlwaysScrollableScrollPhysics(),
                padding: listeKenarlari(ust: 8),
                children: _icerik(context, o),
              ),
            ),
          );
        },
      ),
    );
  }

  List<Widget> _icerik(BuildContext context, HaftalikOzet o) {
    final tema = Theme.of(context);
    final bugun = viewModel.bugun;
    final soluk = TextStyle(color: tema.colorScheme.onSurfaceVariant);
    return [
      Text('${tarihAdi(o.baslangic, bugun)} – ${tarihAdi(o.bitis, bugun)}', style: tema.textTheme.headlineSmall),
      if (!o.hazir) Text('Hafta sürüyor; sayılar şu ana kadar.', style: soluk),
      if (viewModel.cevrimdisi)
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            'Çevrimdışı: telefonda kayıtlı özet${viewModel.okunma == null ? '' : ' (${okunmaMetni(viewModel.okunma!)})'}.',
            key: const ValueKey('ozet-cevrimdisi'),
            style: soluk,
          ),
        ),
      const SizedBox(height: 8),
      Row(
        children: [
          IconButton.outlined(
            key: const ValueKey('ozet-onceki'),
            tooltip: 'Önceki hafta',
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            icon: const Icon(LucideIcons.chevronLeft),
            onPressed: () => _git(context, o.oncekiHafta),
          ),
          Expanded(child: Text(o.haftaAdi, textAlign: TextAlign.center, style: tema.textTheme.titleMedium)),
          IconButton.outlined(
            key: const ValueKey('ozet-sonraki'),
            tooltip: 'Sonraki hafta',
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            icon: const Icon(LucideIcons.chevronRight),
            onPressed: o.sonrakiHafta == null ? null : () => _git(context, o.sonrakiHafta!),
          ),
        ],
      ),
      const SizedBox(height: 8),
      if (o.bos)
        const BosKart(key: ValueKey('ozet-bos'), metin: 'Bu hafta için kayıt yok.')
      else ...[
        if (o.sayiVar) _Sayilar(o),
        _Bolum(
          baslik: 'Yapılmayanlar',
          satirlar: o.yapilmayanYok
              ? const [Padding(padding: EdgeInsets.fromLTRB(16, 0, 16, 12), child: Text('Bu hafta yapılmayan bir şey yok.'))]
              : _kalanlar(context, o),
        ),
        if (!o.yapilanYok) _Bolum(baslik: 'Yapılanlar', satirlar: _yapilanlar(context, o)),
      ],
    ];
  }

  static String _gunAdi(DateTime gun) => DateFormat('EEEE', 'tr').format(gun);

  static Widget _satir(BuildContext context, {required String baslik, required String alt, VoidCallback? onTap, Widget? sag}) => ListTile(
        minTileHeight: 56,
        title: Text(baslik),
        subtitle: Text(alt),
        trailing: sag ?? (onTap == null ? null : const Icon(LucideIcons.chevronRight, size: 18)),
        onTap: onTap,
      );

  List<Widget> _kalanlar(BuildContext context, HaftalikOzet o) => [
        for (final i in o.kalanIsler)
          _KalanIs(
            key: ValueKey('ozet-is-${i.id}'),
            baslik: i.baslik,
            alt: '${_gunAdi(i.gun)}${i.ertelemeSayisi > 0 ? ' · ${i.ertelemeSayisi} kez ertelendi' : ''}',
            eylem: viewModel.alindiMi(i.id)
                ? const Text('Bugüne alınacak')
                : i.gun == viewModel.bugun
                    ? null
                    : OutlinedButton(
                        key: ValueKey('bugune-al-${i.id}'),
                        style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)),
                        onPressed: () => viewModel.bugunAl(i),
                        child: const Text('Bugüne al'),
                      ),
          ),
        for (final a in o.tutmayanlar)
          _satir(context, baslik: a.ad, alt: 'Alışkanlık · ${a.yapilan}/${a.hedef} gün', onTap: () => context.push('/aliskanlik/${a.id}')),
        for (final h in o.kacanlar)
          _satir(
            context,
            baslik: h.baslik,
            alt: 'Kaçan hatırlatıcı · ${_gunAdi(h.an.toUtc().add(istanbulFarki))} ${saatMetni(h.an)}',
            onTap: () => context.push('/hatirlatici/${h.id}/duzenle'),
          ),
      ];

  List<Widget> _yapilanlar(BuildContext context, HaftalikOzet o) => [
        for (final a in o.aliskanliklar)
          _satir(
            context,
            baslik: a.ad,
            alt: '${a.yapilan}/${a.hedef} gün${a.toplam == null ? '' : ' · toplam ${ondalik(a.toplam!)} ${a.birim ?? ''}'}',
            onTap: () => context.push('/aliskanlik/${a.id}'),
          ),
        for (final k in o.kitaplar)
          _satir(
            context,
            baslik: k.ad,
            alt: '${ondalik(k.okunan)} ${k.birim}${k.bitenler.isEmpty ? '' : ' · biten: ${k.bitenler.join(', ')}'}',
            onTap: () => context.push('/aliskanlik/${k.id}'),
          ),
        if (o.spor case final spor?)
          _satir(
            context,
            baslik: 'Spor',
            alt: '${spor.antrenman} antrenman · ${spor.set} set · ${hacimMetni(spor.hacim)}',
            onTap: () => context.push(Rotalar.spor),
          ),
        for (final t in o.tartilar)
          _satir(
            context,
            baslik: t.ad,
            alt: t.adet == 1
                ? '${ondalik(t.son)} ${t.birim} · tek ölçüm'
                : '${ondalik(t.ilk)} → ${ondalik(t.son)} ${t.birim} (${t.fark > 0 ? '+' : ''}${ondalik(t.fark)} ${t.birim})',
            onTap: () => context.push(t.aliskanlikId == null ? Rotalar.kilo : '/aliskanlik/${t.aliskanlikId}'),
          ),
        // The phone has no list of reminders; Takvim shows them.
        if (o.hatirlaticilar case final h?)
          _satir(
            context,
            baslik: 'Hatırlatıcılar',
            alt: '${h.zamaninda} zamanında · ${h.gec} geç · ${h.ertelenen} erteleme',
            onTap: () => context.go(Rotalar.takvim),
          ),
        if (o.bitenIsler.isNotEmpty)
          ExpansionTile(
            key: const ValueKey('ozet-biten-isler'),
            title: Text('Biten işler (${o.bitenIsler.length})'),
            shape: const Border(),
            collapsedShape: const Border(),
            children: [for (final i in o.bitenIsler) ListTile(dense: true, title: Text(i.baslik), subtitle: Text(_gunAdi(i.gun)))],
          ),
      ];
}

/// A to-do that was left: the button goes under the words when the line is too narrow for both.
class _KalanIs extends StatelessWidget {
  const _KalanIs({super.key, required this.baslik, required this.alt, this.eylem});

  final String baslik;
  final String alt;
  final Widget? eylem;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 12, 6),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(baslik, style: tema.textTheme.bodyLarge),
              Text(alt, style: tema.textTheme.bodySmall?.copyWith(color: tema.colorScheme.onSurfaceVariant)),
            ],
          ),
          ?eylem,
        ],
      ),
    );
  }
}

class _Sayilar extends StatelessWidget {
  const _Sayilar(this.o);

  final HaftalikOzet o;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final sayilar = [
      if (o.toplamIs != null) ('Biten iş', '${o.bitenIs} / ${o.toplamIs}'),
      if (o.kitapGunu != null) ('Kitap günü', '${o.kitapGunu}'),
      if (o.antrenman != null) ('Antrenman', '${o.antrenman}'),
      if (o.kiloDegisimi != null) ('Ortalama kilo', farkMetni(o.kiloDegisimi!)),
    ];
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: LayoutBuilder(
        builder: (context, kisit) {
          // Two to a row on a phone, all in one row where there is room, one under another when the text is large.
          final buyuk = MediaQuery.textScalerOf(context).scale(1) > 1.4;
          final sutun = buyuk ? 1 : (kisit.maxWidth >= 560 ? sayilar.length : 2);
          final genislik = (kisit.maxWidth - (sutun - 1) * 8) / sutun;
          return Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (ad, deger) in sayilar)
                SizedBox(
                  width: genislik,
                  child: Card(
                    margin: EdgeInsets.zero,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(ad, style: tema.textTheme.bodySmall?.copyWith(color: tema.colorScheme.onSurfaceVariant)),
                          Text(deger, style: tema.textTheme.titleLarge),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _Bolum extends StatelessWidget {
  const _Bolum({required this.baslik, required this.satirlar});

  final String baslik;
  final List<Widget> satirlar;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Text(baslik, style: tema.textTheme.titleMedium),
          ),
          ...satirlar,
        ],
      ),
    );
  }
}
