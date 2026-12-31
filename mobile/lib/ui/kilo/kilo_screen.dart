import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../data/models/kilo.dart';
import '../../data/repositories/kilo_repository.dart';
import '../../utils/olcum_metinleri.dart';
import '../core/widgets.dart';
import '../olcum/olcum_grafigi.dart';
import '../olcum/olcum_ortak.dart';
import 'kilo_sorusu.dart';
import 'kilo_view_model.dart';

const _sayiKlavyesi = TextInputType.numberWithOptions(decimal: true);

/// Weight (K-0048): quick entry, the chart, the target, the four-week trend and the measurements.
class KiloScreen extends StatefulWidget {
  const KiloScreen({super.key, required this.viewModel, required this.yazabilir, this.hatirlaticiKurabilir = false});

  final KiloViewModel viewModel;
  final bool yazabilir;

  /// The reminder form is the owner's.
  final bool hatirlaticiKurabilir;

  @override
  State<KiloScreen> createState() => _KiloScreenState();
}

class _KiloScreenState extends State<KiloScreen> {
  final _kg = TextEditingController();
  final _hedef = TextEditingController();

  /// Null: today.
  DateTime? _gun;
  String? _hata;
  String? _hedefHatasi;
  double? _doluHedef;
  bool _kaydediyor = false;
  bool _tumu = false;

  KiloViewModel get _vm => widget.viewModel;

  @override
  void dispose() {
    _kg.dispose();
    _hedef.dispose();
    super.dispose();
  }

  Future<void> _kaydet() async {
    if (_kaydediyor) return;
    final kg = sayiOku(_kg.text);
    if (kg == null) {
      setState(() => _hata = gecersizKilo);
      return;
    }
    final gun = _gun ?? _vm.bugun;
    _kaydediyor = true;
    try {
      final onceki = _vm.sapan(gun, kg);
      if (onceki != null && !await kiloSorusu(context, onceki, kg)) return;
      final sonuc = await _vm.kaydet(gun, kg);
      if (!mounted) return;
      setState(() {
        _hata = sonuc.kaydedildi ? null : sonuc.metin;
        if (sonuc.kaydedildi) {
          _kg.clear();
          _gun = null;
        }
      });
      if (sonuc.kaydedildi) {
        FocusManager.instance.primaryFocus?.unfocus();
        kisaMesaj(ScaffoldMessenger.of(context), sonuc.metin);
      }
    } finally {
      _kaydediyor = false;
    }
  }

  Future<void> _hedefKaydet() async {
    final metin = _hedef.text.trim();
    final kg = metin.isEmpty ? null : sayiOku(metin);
    if (metin.isNotEmpty && kg == null) {
      setState(() => _hedefHatasi = gecersizKilo);
      return;
    }
    final hata = await _vm.hedefKaydet(kg);
    if (!mounted) return;
    setState(() => _hedefHatasi = hata);
    if (hata == null) {
      FocusManager.instance.primaryFocus?.unfocus();
      kisaMesaj(ScaffoldMessenger.of(context), kg == null ? 'Hedef kaldırıldı' : 'Hedef kaydedildi');
    }
  }

  Future<void> _duzenle(KiloOlcumu olcum) async {
    final kaydedildi = await showDialog<bool>(
      context: context,
      builder: (context) => _DuzenleDiyalogu(viewModel: _vm, olcum: olcum),
    );
    if (kaydedildi == true && mounted) kisaMesaj(ScaffoldMessenger.of(context), 'Ölçüm güncellendi');
  }

  Future<void> _sil(KiloOlcumu olcum) async {
    final onay = await silSorusu(
      context,
      baslik: 'Ölçüm silinsin mi?',
      metin: '${tarihAdi(olcum.gun, _vm.bugun)}: ${kgMetni(olcum.kg)}. Geri alınamaz.',
    );
    if (!onay) return;
    final hata = await _vm.sil(olcum);
    if (mounted) kisaMesaj(ScaffoldMessenger.of(context), hata ?? 'Ölçüm silindi');
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Kilo')),
        body: OlcumGovdesi<KiloGorunumu>(viewModel: _vm, govde: _govde),
      );

  List<Widget> _govde(BuildContext context, KiloGorunumu veri) {
    // The field follows the stored target until the user types another one.
    if (veri.hedefKg != _doluHedef) {
      _doluHedef = veri.hedefKg;
      _hedef.text = veri.hedefKg == null ? '' : ondalik(veri.hedefKg!);
    }
    final ortalama = veri.egilim?.guncelOrtalama;
    final hiz = veri.egilim?.haftalikHiz;
    return [
      if (ortalama != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Text(
            '7 günlük ortalama ${kgMetni(ortalama)}${hiz == null ? '' : ' · haftada ${farkMetni(hiz)}'}',
            style: Theme.of(context).textTheme.titleSmall,
          ),
        ),
      if (veri.cevrimdisi) const CevrimdisiNotu(),
      if (widget.yazabilir) _ekle(context),
      GrafikBolumu<KiloGrafik>(durum: _vm.grafik, icerik: _grafik),
      if (widget.yazabilir) _hedefBolumu(),
      ListenableBuilder(
        listenable: _vm.grafik,
        builder: (context, _) =>
            _vm.grafik.aralik == '1a' && veri.egilim != null ? _egilim(veri.egilim!) : const SizedBox.shrink(),
      ),
      _liste(context, veri),
    ];
  }

  Widget _ekle(BuildContext context) {
    final gun = _gun ?? _vm.bugun;
    return Bolum(
      baslik: 'Tartı ekle',
      children: [
        TextField(
          key: const ValueKey('kilo-alani'),
          controller: _kg,
          keyboardType: _sayiKlavyesi,
          textInputAction: TextInputAction.done,
          maxLength: 10,
          decoration: const InputDecoration(labelText: 'Kilo (kg)', hintText: '82,5', counterText: ''),
          onSubmitted: (_) => _kaydet(),
        ),
        const SizedBox(height: 12),
        SecimAlani(
          etiket: 'Gün',
          deger: tarihAdi(gun, _vm.bugun),
          ikon: LucideIcons.calendar,
          onTap: () async {
            final secilen = await gunSec(context, ilk: gun, bugun: _vm.bugun);
            if (secilen != null && mounted) setState(() => _gun = secilen == _vm.bugun ? null : secilen);
          },
        ),
        const SizedBox(height: 12),
        if (_hata != null) HataNotu(_hata!),
        FilledButton(onPressed: _kaydet, child: const Text('Kaydet')),
        const SizedBox(height: 8),
        const Soluk('Günde tek ölçüm tutulur; aynı güne yeniden yazarsan üstüne yazılır. İster her gün, ister haftada bir tartıl.'),
        if (widget.hatirlaticiKurabilir)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => context.push(Uri(
                path: '/hatirlatici/yeni',
                queryParameters: const {'baslik': 'Tartıl', 'tekrar': 'haftalik'},
              ).toString()),
              icon: const Icon(LucideIcons.bell, size: 18),
              label: const Text('Tartı hatırlatıcısı kur'),
            ),
          ),
      ],
    );
  }

  List<Widget> _grafik(BuildContext context, KiloGrafik g) {
    final bugun = _vm.bugun;
    final haftalik = g.adim == 'hafta';
    final donem = '${tarihAdi(g.baslangic, bugun)} – ${tarihAdi(g.bitis, bugun)}';
    if (g.olcumSayisi == 0) {
      return [Soluk(donem), const SizedBox(height: 8), const Soluk('Bu dönemde ölçüm yok.')];
    }
    final hedef = g.hedefKg;
    final fark = g.fark == null ? 'tek ölçüm' : farkMetni(g.fark!);
    String ya(double? kg) => kg == null ? 'ölçüm yok' : kgMetni(kg);
    String gunler(KiloNoktasi n) =>
        n.tarih == n.bitis ? tarihAdi(n.tarih, bugun) : '${tarihAdi(n.tarih, bugun)} – ${tarihAdi(n.bitis, bugun)}';
    return [
      Soluk('$donem${haftalik ? ' · haftalık ortalama' : ''}'),
      const SizedBox(height: 12),
      Sayilar([
        ('İlk', kgMetni(g.ilk!)),
        ('Son', kgMetni(g.son!)),
        ('Fark', fark),
        ('En düşük', kgMetni(g.enDusuk!)),
        ('En yüksek', kgMetni(g.enYuksek!)),
      ]),
      const SizedBox(height: 12),
      OlcumGrafigi(
        ozet: 'Kilo grafiği, $donem: ilk ${kgMetni(g.ilk!)}, son ${kgMetni(g.son!)}, en düşük ${kgMetni(g.enDusuk!)}, '
            'en yüksek ${kgMetni(g.enYuksek!)}${hedef == null ? '' : ', hedef ${kgMetni(hedef)}'}.',
        cizgiGrafik: true,
        sifirdan: false,
        degerler: [for (final n in g.noktalar) n.ortalama],
        noktalar: haftalik ? null : [for (final n in g.noktalar) n.kg],
        hedef: hedef,
        etiketler: [for (final n in g.noktalar) kisaTarih(n.tarih)],
      ),
      const SizedBox(height: 8),
      Soluk('${haftalik ? 'Çizgi haftalık ortalama.' : 'Çizgi 7 günlük ortalama, soluk noktalar tek tartılar.'}'
          '${hedef == null ? '' : ' Kesik çizgi hedef: ${kgMetni(hedef)}.'}'),
      SayiTablosu(
        basliklar: [haftalik ? 'Hafta' : 'Gün', if (!haftalik) 'Tartı', haftalik ? 'Ortalama' : '7 günlük ortalama'],
        satirlar: [
          for (final n in g.noktalar) [gunler(n), if (!haftalik) ya(n.kg), ya(n.ortalama)],
        ],
      ),
    ];
  }

  Widget _hedefBolumu() => Bolum(
        baslik: 'Hedef kilo (isteğe bağlı)',
        children: [
          TextField(
            key: const ValueKey('hedef-alani'),
            controller: _hedef,
            keyboardType: _sayiKlavyesi,
            textInputAction: TextInputAction.done,
            maxLength: 10,
            decoration: const InputDecoration(labelText: 'Hedef (kg); boş bırakırsan kalkar', counterText: ''),
            onSubmitted: (_) => _hedefKaydet(),
          ),
          const SizedBox(height: 12),
          if (_hedefHatasi != null) HataNotu(_hedefHatasi!),
          OutlinedButton(onPressed: _hedefKaydet, child: const Text('Hedefi kaydet')),
        ],
      );

  Widget _egilim(KiloEgilimi e) => Bolum(
        baslik: 'Son dört hafta',
        children: [
          if (!e.yeterli)
            const Soluk('Yetersiz kayıt: eğilim için dört haftanın en az ikisinde ölçüm gerekir.')
          else
            Sayilar([('Ortalama', kgMetni(e.ortalama!)), ('Fark', farkMetni(e.fark!))]),
          const SizedBox(height: 8),
          for (final h in e.haftalar)
            MergeSemantics(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Expanded(child: Soluk('${kisaTarih(h.baslangic)} – ${kisaTarih(h.bitis)}')),
                    Text(h.ortalama == null ? 'ölçüm yok' : kgMetni(h.ortalama!)),
                  ],
                ),
              ),
            ),
        ],
      );

  Widget _liste(BuildContext context, KiloGorunumu veri) {
    final gosterilen = _tumu ? veri.olcumler : veri.olcumler.take(30).toList();
    return Bolum(
      baslik: 'Ölçümler',
      children: [
        if (veri.olcumler.isEmpty)
          Soluk(veri.bilinmiyor ? olcumBilinmiyor : widget.yazabilir ? 'Henüz ölçüm yok. İlk tartını yukarıdan ekle.' : 'Henüz ölçüm yok.'),
        for (final o in gosterilen)
          ListTile(
            key: ValueKey('olcum-${o.id}'),
            contentPadding: EdgeInsets.zero,
            title: Text(kgMetni(o.kg)),
            subtitle: Text(tarihAdi(o.gun, _vm.bugun)),
            trailing: widget.yazabilir
                ? PopupMenuButton<bool>(
                    tooltip: 'Ölçüm seçenekleri',
                    icon: const Icon(LucideIcons.ellipsisVertical),
                    onSelected: (duzenle) => duzenle ? _duzenle(o) : _sil(o),
                    itemBuilder: (context) => const [
                      PopupMenuItem(value: true, child: Text('Düzenle')),
                      PopupMenuItem(value: false, child: Text('Sil')),
                    ],
                  )
                : null,
          ),
        if (veri.olcumler.length > gosterilen.length)
          TextButton(onPressed: () => setState(() => _tumu = true), child: const Text('Tümünü göster')),
        if (widget.yazabilir && veri.olcumler.isNotEmpty) const SizedBox(height: kartAraligi),
      ],
    );
  }
}

/// Correcting a measurement; a refusal stays in the dialog with what was typed.
class _DuzenleDiyalogu extends StatefulWidget {
  const _DuzenleDiyalogu({required this.viewModel, required this.olcum});

  final KiloViewModel viewModel;
  final KiloOlcumu olcum;

  @override
  State<_DuzenleDiyalogu> createState() => _DuzenleDiyaloguState();
}

class _DuzenleDiyaloguState extends State<_DuzenleDiyalogu> {
  late final _kg = TextEditingController(text: ondalik(widget.olcum.kg));
  late DateTime _gun = widget.olcum.gun;
  String? _hata;

  @override
  void dispose() {
    _kg.dispose();
    super.dispose();
  }

  Future<void> _kaydet() async {
    final kg = sayiOku(_kg.text);
    final hata = kg == null ? gecersizKilo : await widget.viewModel.duzenle(widget.olcum, _gun, kg);
    if (!mounted) return;
    if (hata == null) {
      Navigator.pop(context, true);
    } else {
      setState(() => _hata = hata);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bugun = widget.viewModel.bugun;
    return AlertDialog(
      scrollable: true,
      title: const Text('Ölçümü düzenle'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _kg,
            keyboardType: _sayiKlavyesi,
            decoration: const InputDecoration(labelText: 'Kilo (kg)'),
            onSubmitted: (_) => _kaydet(),
          ),
          const SizedBox(height: 12),
          SecimAlani(
            etiket: 'Gün',
            deger: tarihAdi(_gun, bugun),
            onTap: () async {
              final secilen = await gunSec(context, ilk: _gun, bugun: bugun);
              if (secilen != null && mounted) setState(() => _gun = secilen);
            },
          ),
          if (_hata != null) ...[const SizedBox(height: 12), HataNotu(_hata!)],
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Vazgeç')),
        FilledButton(onPressed: _kaydet, child: const Text('Kaydet')),
      ],
    );
  }
}
