import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../data/models/spor.dart';
import '../../utils/olcum_metinleri.dart';
import '../olcum/olcum_ortak.dart';
import 'antrenman_gunu_view_model.dart';
import 'hareket_secimi.dart';

/// One planned day: its name, exercises, set counts and targets.
class AntrenmanGunuScreen extends StatelessWidget {
  const AntrenmanGunuScreen({super.key, required this.viewModel, required this.yazabilir});

  final AntrenmanGunuViewModel viewModel;
  final bool yazabilir;

  Future<void> _yap(BuildContext context, Future<String?> islem, String tamam) async {
    final mesaj = ScaffoldMessenger.of(context);
    final hata = await islem;
    kisaMesaj(mesaj, hata ?? tamam);
  }

  Future<void> _hareketEkle(BuildContext context) async {
    final secilen = await hareketSec(context, baslik: 'Hareket ekle', hareketler: viewModel.hareketler);
    if (secilen != null && context.mounted) await _yap(context, viewModel.ekle(secilen), 'Hareket eklendi');
  }

  Future<void> _arsiv(BuildContext context, bool arsivlendi) async {
    final mesaj = ScaffoldMessenger.of(context);
    final hata = await viewModel.kaydet(arsivlendi: !arsivlendi);
    kisaMesaj(mesaj, hata ?? (arsivlendi ? 'Arşivden çıkarıldı' : 'Arşivlendi'));
    if (hata == null && context.mounted) context.pop();
  }

  Future<void> _sil(BuildContext context, String ad) async {
    final onay = await silSorusu(context, baslik: '$ad silinsin mi?', metin: 'Geri alınamaz.');
    if (!onay || !context.mounted) return;
    final mesaj = ScaffoldMessenger.of(context);
    final hata = await viewModel.sil();
    kisaMesaj(mesaj, hata ?? 'Gün silindi');
    if (hata == null && context.mounted) context.pop();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: viewModel,
        builder: (context, _) => PopScope(
          canPop: !viewModel.degisti,
          onPopInvokedWithResult: (kapandi, _) async {
            if (kapandi) return;
            final cik = await silSorusu(
              context,
              baslik: 'Kaydedilmemiş değişiklik var',
              metin: 'Çıkarsan yazdıkların kaydedilmez.',
              dugme: 'Çık',
            );
            if (cik && context.mounted) {
              viewModel.degisti = false;
              Navigator.of(context).pop();
            }
          },
          child: Scaffold(
            appBar: AppBar(title: Text(viewModel.veri?.ad ?? 'Antrenman günü')),
            body: OlcumGovdesi<AntrenmanGunu>(viewModel: viewModel, govde: _govde),
          ),
        ),
      );

  List<Widget> _govde(BuildContext context, AntrenmanGunu gun) {
    final satirlar = viewModel.satirlar;
    return [
      if (gun.arsivlendi) const Padding(padding: EdgeInsets.only(bottom: 12), child: Soluk('Arşivde: sırada önerilmez.')),
      if (viewModel.cevrimdisi) const CevrimdisiNotu(),
      if (yazabilir)
        Bolum(children: [
          TextFormField(
            key: ValueKey('gun-adi-${gun.ad}'),
            initialValue: viewModel.ad,
            maxLength: 60,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Günün adı', counterText: ''),
            onChanged: (v) {
              viewModel.ad = v;
              viewModel.yazildi();
            },
          ),
        ]),
      for (final (i, s) in satirlar.indexed) _satir(context, i, s, satirlar.length),
      if (satirlar.isEmpty) const Padding(padding: EdgeInsets.only(bottom: 12), child: Soluk('Henüz hareket yok.')),
      if (yazabilir) ...[
        if (viewModel.hareketler.isEmpty) ...[
          const Soluk('Önce hareket ekle.'),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: () async {
              await context.push('/spor/hareketler');
              await viewModel.hareketleriOku();
            },
            child: const Text('Hareketler'),
          ),
        ] else ...[
          OutlinedButton.icon(
            onPressed: () => _hareketEkle(context),
            icon: const Icon(LucideIcons.plus, size: 18),
            label: const Text('Hareket ekle'),
          ),
          const SizedBox(height: 8),
          const Soluk('En az ve en çok aynı olabilir. Süre hareketinde sayılar saniyedir.'),
        ],
        const SizedBox(height: 12),
        FilledButton(onPressed: () => _yap(context, viewModel.kaydet(), 'Kaydedildi'), child: const Text('Günü kaydet')),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton(
              onPressed: () => _arsiv(context, gun.arsivlendi),
              child: Text(gun.arsivlendi ? 'Arşivden çıkar' : 'Arşivle'),
            ),
            if (!gun.kullanildi)
              TextButton(
                style: TextButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.error),
                onPressed: () => _sil(context, gun.ad),
                child: const Text('Günü sil'),
              ),
          ],
        ),
        if (gun.kullanildi)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Soluk('Bu günle antrenman yapıldığı için silinmez; arşivleyebilirsin.'),
          ),
      ],
    ];
  }

  Widget _satir(BuildContext context, int i, GunSatiri s, int adet) {
    final ad = '${s.ad}${s.arsivde ? ' (arşivde)' : ''}';
    final birim = s.tur == HareketTuru.sure ? 'saniye' : 'tekrar';
    final anahtar = s.id ?? '${s.hareketId}-$i';
    if (!yazabilir) {
      final set = int.tryParse(s.set) ?? 0, alt = int.tryParse(s.alt) ?? 0, ust = int.tryParse(s.ust) ?? 0;
      return Bolum(children: [
        Text(ad, style: Theme.of(context).textTheme.titleMedium),
        Soluk(hedefMetni(s.tur, set, alt, ust)),
      ]);
    }
    Widget sayi(String etiket, String deger, ValueChanged<String> yaz) => TextFormField(
          key: ValueKey('$anahtar-$etiket'),
          initialValue: deger,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(4)],
          decoration: InputDecoration(labelText: etiket),
          onChanged: (v) {
            yaz(v);
            viewModel.yazildi();
          },
        );
    // Side by side where both labels can be read whole, else one under the other.
    Widget ikili(Widget sol, Widget sag) => LayoutBuilder(
          builder: (context, kisit) => kisit.maxWidth >= 250 * MediaQuery.textScalerOf(context).scale(1)
              ? Row(children: [Expanded(child: sol), const SizedBox(width: 12), Expanded(child: sag)])
              : Column(children: [sol, const SizedBox(height: 12), sag]),
        );
    Widget ok(int yon, bool acik) => IconButton(
          tooltip: '${s.ad} ${yon < 0 ? 'yukarı' : 'aşağı'}',
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          icon: Icon(yon < 0 ? LucideIcons.arrowUp : LucideIcons.arrowDown, size: 20),
          onPressed: acik ? () => _yap(context, viewModel.tasi(i, yon), 'Kaydedildi') : null,
        );
    return KeyedSubtree(
      key: ValueKey('gun-satiri-$anahtar'),
      child: Bolum(children: [
        Row(
          children: [
            Expanded(child: Text(ad, style: Theme.of(context).textTheme.titleMedium)),
            ok(-1, i > 0),
            ok(1, i < adet - 1),
          ],
        ),
        const SizedBox(height: 8),
        ikili(sayi('Set', s.set, (v) => s.set = v), sayi('Isınma seti', s.isinma, (v) => s.isinma = v)),
        const SizedBox(height: 12),
        ikili(sayi('En az $birim', s.alt, (v) => s.alt = v), sayi('En çok $birim', s.ust, (v) => s.ust = v)),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            style: TextButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.error),
            onPressed: () => _yap(context, viewModel.cikar(s), 'Hareket çıkarıldı'),
            child: const Text('Günden çıkar'),
          ),
        ),
      ]),
    );
  }
}
