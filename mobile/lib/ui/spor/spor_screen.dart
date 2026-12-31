import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../data/models/spor.dart';
import '../../data/repositories/spor_repository.dart';
import '../../utils/olcum_metinleri.dart';
import '../../utils/spor_hesap.dart';
import '../olcum/olcum_grafigi.dart';
import '../olcum/olcum_ortak.dart';
import 'spor_grafigi.dart';
import 'spor_view_model.dart';

/// "Bench press 3 × 8-10, …": what a planned day holds.
String gunOzeti(AntrenmanGunu gun) => [
      for (final h in gun.hareketler)
        if (!h.hareketArsivlendi) '${h.hareketAdi} ${hedefMetni(h.tur, h.setSayisi, h.tekrarAlt, h.tekrarUst)}',
    ].join(', ');

/// Workouts (K-0048): continue or start one, the chart and the history; days and exercises are one tap away.
class SporScreen extends StatefulWidget {
  const SporScreen({super.key, required this.viewModel, required this.yazabilir});

  final SporViewModel viewModel;
  final bool yazabilir;

  @override
  State<SporScreen> createState() => _SporScreenState();
}

class _SporScreenState extends State<SporScreen> {
  bool _digerAcik = false;
  bool _tumu = false;
  bool _basliyor = false;

  SporViewModel get _vm => widget.viewModel;

  Future<void> _ac(String id) async {
    await context.push('/spor/antrenman/$id');
    if (mounted) await _vm.yukle();
  }

  Future<void> _basla([String? gunId]) async {
    // A second tap while the first is still being written must not open a second page.
    if (_basliyor) return;
    _basliyor = true;
    try {
      final (antrenman, hata) = await _vm.basla(gunId);
      if (!mounted) return;
      if (antrenman == null) {
        kisaMesaj(ScaffoldMessenger.of(context), hata!);
        return;
      }
      await _ac(antrenman.id);
    } finally {
      _basliyor = false;
    }
  }

  Future<void> _gecmisEkle(List<AntrenmanGunu> gunler) async {
    final secim = await showDialog<({DateTime gun, String? gunId})>(
      context: context,
      builder: (context) => _GecmisEkleDiyalogu(bugun: _vm.bugun, gunler: gunler),
    );
    if (secim == null) return;
    final (antrenman, hata) = await _vm.gecmisEkle(secim.gun, secim.gunId);
    if (!mounted) return;
    if (antrenman == null) {
      kisaMesaj(ScaffoldMessenger.of(context), hata!);
      return;
    }
    await _ac(antrenman.id);
  }

  Future<void> _git(String yol) async {
    await context.push(yol);
    if (mounted) await _vm.yukle();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Spor')),
        body: OlcumGovdesi<SporGorunumu>(viewModel: _vm, govde: _govde),
      );

  List<Widget> _govde(BuildContext context, SporGorunumu veri) {
    final acik = veri.acik;
    final siradaki = veri.siradaki;
    final digerleri = veri.gunler.where((g) => g.id != siradaki?.id).toList();
    final gosterilen = _tumu ? veri.gecmis : veri.gecmis.take(20).toList();
    final baslik = Theme.of(context).textTheme.titleMedium;
    return [
      if (!veri.bilinmiyor) Padding(padding: const EdgeInsets.only(bottom: 12), child: Soluk('Bu hafta ${veri.buHafta} antrenman')),
      if (veri.cevrimdisi) const CevrimdisiNotu(),
      if (acik != null)
        Bolum(
          baslik: 'Yarım kalan antrenman',
          children: [
            Text(acik.gunAdi ?? 'Boş antrenman', style: baslik),
            const SizedBox(height: 4),
            Soluk([
              tarihAdi(acik.gun, _vm.bugun),
              if (acik.baslangic != null) saatMetni(acik.baslangic!),
              '${onayliSayisi(acik)} set yapıldı',
            ].join(' · ')),
            const SizedBox(height: 12),
            FilledButton(onPressed: () => _ac(acik.id), child: const Text('Devam et')),
          ],
        )
      else if (widget.yazabilir) ...[
        Bolum(
          baslik: siradaki != null ? 'Sıradaki gün' : 'Antrenman',
          children: [
            if (siradaki != null) ...[
              Text(siradaki.ad, style: baslik),
              const SizedBox(height: 4),
              Soluk(gunOzeti(siradaki)),
              const SizedBox(height: 12),
              FilledButton(onPressed: () => _basla(siradaki.id), child: const Text('Başlat')),
              const SizedBox(height: 4),
              TextButton.icon(
                onPressed: () => setState(() => _digerAcik = !_digerAcik),
                icon: Icon(_digerAcik ? LucideIcons.chevronUp : LucideIcons.chevronDown, size: 18),
                label: const Text('Başka gün ya da boş antrenman'),
              ),
              if (_digerAcik) ...[
                for (final g in digerleri)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: OutlinedButton(onPressed: () => _basla(g.id), child: Text('${g.ad} başlat')),
                  ),
                const SizedBox(height: 8),
                OutlinedButton(onPressed: _basla, child: const Text('Boş antrenman başlat')),
              ],
            ] else ...[
              Soluk(veri.bilinmiyor
                  ? olcumBilinmiyor
                  : 'Henüz antrenman günü yok. Bir gün kurarsan antrenman hareketleri ve setleriyle hazır gelir.'),
              const SizedBox(height: 12),
              FilledButton(onPressed: () => _git('/spor/gunler'), child: const Text('Gün kur')),
              const SizedBox(height: 8),
              OutlinedButton(onPressed: _basla, child: const Text('Boş antrenman başlat')),
            ],
            TextButton(onPressed: () => _gecmisEkle(veri.gunler), child: const Text('Geçmiş tarihli antrenman ekle')),
          ],
        ),
      ],
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            OutlinedButton.icon(
              onPressed: () => _git('/spor/gunler'),
              icon: const Icon(LucideIcons.calendarDays, size: 18),
              label: const Text('Antrenman günleri'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => _git('/spor/hareketler'),
              icon: const Icon(LucideIcons.dumbbell, size: 18),
              label: const Text('Hareketler'),
            ),
          ],
        ),
      ),
      GrafikBolumu<SporGrafik>(durum: _vm.grafik, icerik: (context, g) => sporGrafigi(context, g, _vm.bugun)),
      Bolum(
        baslik: 'Geçmiş',
        children: [
          if (veri.gecmis.isEmpty) Soluk(veri.bilinmiyor ? olcumBilinmiyor : 'Henüz biten antrenman yok.'),
          for (final a in gosterilen)
            ListTile(
              key: ValueKey('antrenman-${a.id}'),
              contentPadding: EdgeInsets.zero,
              title: Text('${a.gunAdi ?? 'Boş antrenman'} · ${tarihAdi(a.gun, _vm.bugun)}'),
              subtitle: Text(ozetMetni(a)),
              trailing: const Icon(LucideIcons.chevronRight),
              onTap: () => _ac(a.id),
            ),
          if (veri.gecmis.length > gosterilen.length)
            TextButton(onPressed: () => setState(() => _tumu = true), child: const Text('Tümünü göster')),
        ],
      ),
    ];
  }
}

/// A workout of an earlier day written down afterwards.
class _GecmisEkleDiyalogu extends StatefulWidget {
  const _GecmisEkleDiyalogu({required this.bugun, required this.gunler});

  final DateTime bugun;
  final List<AntrenmanGunu> gunler;

  @override
  State<_GecmisEkleDiyalogu> createState() => _GecmisEkleDiyaloguState();
}

class _GecmisEkleDiyaloguState extends State<_GecmisEkleDiyalogu> {
  late DateTime _gun = widget.bugun.subtract(const Duration(days: 1));
  String? _gunId;

  @override
  Widget build(BuildContext context) => AlertDialog(
        scrollable: true,
        title: const Text('Geçmiş tarihli antrenman'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SecimAlani(
              etiket: 'Tarih',
              deger: tarihAdi(_gun, widget.bugun),
              ikon: LucideIcons.calendar,
              onTap: () async {
                final secilen = await gunSec(context, ilk: _gun, bugun: widget.bugun);
                if (secilen != null && mounted) setState(() => _gun = secilen);
              },
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String?>(
              initialValue: _gunId,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Gün'),
              items: [
                const DropdownMenuItem(value: null, child: Text('Boş antrenman')),
                for (final g in widget.gunler) DropdownMenuItem(value: g.id, child: Text(g.ad, overflow: TextOverflow.ellipsis)),
              ],
              onChanged: (v) => _gunId = v,
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Vazgeç')),
          FilledButton(onPressed: () => Navigator.pop(context, (gun: _gun, gunId: _gunId)), child: const Text('Ekle')),
        ],
      );
}
