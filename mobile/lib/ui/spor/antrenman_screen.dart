import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../data/models/spor.dart';
import '../../data/services/ekran_tutucu.dart';
import '../../utils/aliskanlik_gunu.dart';
import '../../utils/olcum_metinleri.dart';
import '../../utils/spor_hesap.dart';
import '../core/widgets.dart';
import '../olcum/olcum_ortak.dart';
import 'antrenman_view_model.dart';
import 'hareket_secimi.dart';
import 'set_satiri.dart';

/// A workout: its exercises and sets, finishing it, and what is changed about it afterwards (K-0048).
class AntrenmanScreen extends StatefulWidget {
  const AntrenmanScreen({super.key, required this.viewModel, required this.yazabilir, this.ekran = const WakelockTutucu()});

  final AntrenmanViewModel viewModel;
  final bool yazabilir;
  final EkranTutucu ekran;

  @override
  State<AntrenmanScreen> createState() => _AntrenmanScreenState();
}

enum _Secenek { degistir, yukari, asagi, atla, isinma, not, gecmis, cikar }

class _AntrenmanScreenState extends State<AntrenmanScreen> {
  bool _ekranAcik = false;
  bool _soruluyor = false;

  AntrenmanViewModel get _vm => widget.viewModel;

  @override
  void initState() {
    super.initState();
    _vm.addListener(_ekraniAyarla);
    _ekraniAyarla();
  }

  @override
  void dispose() {
    _vm.removeListener(_ekraniAyarla);
    if (_ekranAcik) widget.ekran.tut(false);
    super.dispose();
  }

  /// The screen stays on only while the workout is open.
  void _ekraniAyarla() {
    final a = _vm.veri;
    final acik = widget.yazabilir && a != null && !a.bitti;
    if (acik == _ekranAcik) return;
    _ekranAcik = acik;
    widget.ekran.tut(acik);
  }

  void _soyle(String? mesaj) {
    if (mesaj != null && mounted) kisaMesaj(ScaffoldMessenger.of(context), mesaj);
  }

  Future<void> _yap(Future<String?> islem) async => _soyle(await islem);

  // ---- Exercises ----

  Future<void> _hareketEkle() async {
    final secilen = await hareketSec(context, baslik: 'Hareket ekle', hareketler: _vm.hareketler);
    if (secilen != null) await _yap(_vm.hareketEkle(secilen));
  }

  Future<void> _hareketlereGit() async {
    await context.push('/spor/hareketler');
    if (mounted) await _vm.hareketleriYenile();
  }

  Future<void> _secenek(_Secenek secenek, AntrenmanHareketi h) async {
    switch (secenek) {
      case _Secenek.degistir:
        // Those of the same muscle group first.
        final digerleri = _vm.hareketler.where((x) => x.id != h.hareketId).toList();
        final sirali = [
          ...digerleri.where((x) => x.kasGrubu == h.kasGrubu),
          ...digerleri.where((x) => x.kasGrubu != h.kasGrubu),
        ];
        final secilen = await hareketSec(context, baslik: 'Bugünlük değiştir', hareketler: sirali, kasaGore: false);
        if (secilen != null) await _yap(_vm.hareketDegistir(h, secilen));
      case _Secenek.yukari:
        await _yap(_vm.tasi(h, -1));
      case _Secenek.asagi:
        await _yap(_vm.tasi(h, 1));
      case _Secenek.atla:
        await _yap(_vm.atla(h, true));
      case _Secenek.isinma:
        await _yap(_vm.setEkle(h, isinma: true));
      case _Secenek.not:
        final not = await showDialog<String>(context: context, builder: (context) => _NotDiyalogu(ilk: h.not ?? ''));
        if (not == null) return;
        final hata = await _vm.notKaydet(h, not);
        _soyle(hata ?? 'Not kaydedildi');
      case _Secenek.gecmis:
        await context.push('/spor/hareket/${h.hareketId}');
      case _Secenek.cikar:
        final onay = await silSorusu(
          context,
          baslik: '${h.ad} bu antrenmandan çıkarılsın mı?',
          metin: 'Setleri de silinir. Geri alınamaz.',
          dugme: 'Çıkar',
        );
        if (onay) await _yap(_vm.hareketCikar(h));
    }
  }

  // ---- The workout ----

  Future<void> _bitir() async {
    if (_soruluyor) return;
    _soruluyor = true;
    try {
      FocusManager.instance.primaryFocus?.unfocus();
      final a = _vm.veri!;
      final yapilan = onayliSayisi(a);
      final onaysiz = onaysizSayisi(a);
      final gunFarkli = yapilan > 0 && await _vm.gunFarkli();
      if (!mounted) return;
      var gunuGuncelle = false;
      // Nothing to ask: everything was done and the day is as planned.
      if (yapilan == 0 || onaysiz > 0 || gunFarkli) {
        final secim = await showDialog<bool>(
          context: context,
          builder: (context) => _BitirDiyalogu(yapilan: yapilan, onaysiz: onaysiz, gunFarkli: gunFarkli),
        );
        if (secim == null || !mounted) return;
        gunuGuncelle = secim;
      }
      final mesaj = ScaffoldMessenger.of(context);
      final (sonuc, hata) = await _vm.bitir(gunuGuncelle: gunuGuncelle);
      if (!mounted) return;
      if (sonuc == null) {
        _soyle(hata);
        return;
      }
      kisaMesaj(
        mesaj,
        !sonuc.kaydedildi
            ? 'Onaylanan set olmadığı için antrenman kaydedilmedi'
            : [
                'Antrenman bitti',
                if (sonuc.atilanSet > 0) '${sonuc.atilanSet} onaylanmamış set kaydedilmedi',
                if (sonuc.gunGuncellendi) 'gün güncellendi',
              ].join('; '),
      );
      context.pop();
    } finally {
      _soruluyor = false;
    }
  }

  Future<void> _bilgi() async {
    final a = _vm.veri!;
    final kaydedildi = await showDialog<bool>(context: context, builder: (context) => _BilgiDiyalogu(viewModel: _vm, antrenman: a));
    if (kaydedildi == true) _soyle('Kaydedildi');
  }

  Future<void> _gunOlarak() async {
    final ad = await metinSorusu(
      context,
      baslik: 'Gün olarak kaydet',
      etiket: 'Yeni günün adı',
      dugme: 'Kaydet',
      ilk: _vm.veri!.gunAdi ?? '',
    );
    if (ad == null) return;
    final hata = await _vm.gunOlarakKaydet(ad);
    _soyle(hata ?? 'Gün olarak kaydedildi');
  }

  Future<void> _sil() async {
    final a = _vm.veri!;
    final onay = await silSorusu(
      context,
      baslik: 'Antrenman silinsin mi?',
      metin: '${a.gunAdi ?? 'Boş antrenman'}, ${tarihAdi(a.gun, _vm.bugun)}: ${onayliSayisi(a)} yapılan set. Geri alınamaz.',
    );
    if (!onay || !mounted) return;
    final mesaj = ScaffoldMessenger.of(context);
    final hata = await _vm.sil();
    if (!mounted) return;
    if (hata != null) return _soyle(hata);
    kisaMesaj(mesaj, 'Antrenman silindi');
    context.pop();
  }

  // ---- Drawing ----

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: _vm,
        builder: (context, _) => Scaffold(
          appBar: AppBar(title: Text(_vm.veri == null ? 'Antrenman' : _vm.veri!.gunAdi ?? 'Boş antrenman')),
          body: OlcumGovdesi<Antrenman>(viewModel: _vm, govde: _govde),
        ),
      );

  List<Widget> _govde(BuildContext context, Antrenman a) {
    final hareketler = _vm.gorunenHareketler;
    final baslangic = a.baslangic, bitis = a.bitis;
    final setler = setSayisi(a), kg = hacim(a);
    return [
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Soluk([
          tarihAdi(a.gun, _vm.bugun),
          if (baslangic != null) '${saatMetni(baslangic)}${bitis == null ? '' : '–${saatMetni(bitis)}'}',
          ?sureMetni(baslangic, bitis),
          '$setler set',
          if (kg > 0) hacimMetni(kg),
        ].join(' · ')),
      ),
      if (a.not != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(a.not!)),
      if (hareketler.isEmpty)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Soluk(widget.yazabilir ? 'Henüz hareket yok. Aşağıdan ekle.' : 'Henüz hareket yok.'),
        ),
      for (final (i, h) in hareketler.indexed) _hareket(context, a, h, ilk: i == 0, son: i == hareketler.length - 1),
      if (widget.yazabilir) ...[
        if (_vm.hareketler.isEmpty) ...[
          const Soluk('Önce hareket ekle.'),
          const SizedBox(height: 8),
          OutlinedButton(onPressed: _hareketlereGit, child: const Text('Hareketler')),
        ] else
          OutlinedButton.icon(
            onPressed: _hareketEkle,
            icon: const Icon(LucideIcons.plus, size: 18),
            label: const Text('Hareket ekle'),
          ),
        const SizedBox(height: kartAraligi),
        if (!a.bitti) ...[
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
            onPressed: _bitir,
            child: const Text('Antrenmanı bitir'),
          ),
          const SizedBox(height: kartAraligi),
        ],
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            TextButton(onPressed: _bilgi, child: const Text('Gün, saat ve not')),
            if (a.hareketler.isNotEmpty) TextButton(onPressed: _gunOlarak, child: const Text('Gün olarak kaydet')),
            TextButton(
              style: TextButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.error),
              onPressed: _sil,
              child: const Text('Antrenmanı sil'),
            ),
          ],
        ),
      ],
    ];
  }

  Widget _hareket(BuildContext context, Antrenman a, AntrenmanHareketi h, {required bool ilk, required bool son}) {
    final tema = Theme.of(context);
    final setler = _vm.gorunenSetler(h);
    final alt = h.tekrarAlt, ust = h.tekrarUst;
    final gecen = h.gecenSefer;
    final oneri = h.oneri;
    final onayliVar = h.setler.any((s) => s.onaylandi);
    var isinmaNo = 0, no = 0;
    return Padding(
      key: ValueKey('hareket-${h.id}'),
      padding: const EdgeInsets.only(bottom: kartAraligi),
      child: Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const SizedBox(width: 4),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Semantics(header: true, child: Text(h.ad, style: tema.textTheme.titleMedium)),
                          if (alt != null && ust != null)
                            Soluk(hedefMetni(h.tur, h.hedefSet ?? h.setler.where((s) => !s.isinma).length, alt, ust)),
                        ],
                      ),
                    ),
                  ),
                  if (widget.yazabilir)
                    PopupMenuButton<_Secenek>(
                      tooltip: '${h.ad} seçenekleri',
                      icon: const Icon(LucideIcons.ellipsisVertical),
                      onSelected: (s) => _secenek(s, h),
                      itemBuilder: (context) => [
                        if (!a.bitti && !onayliVar && _vm.hareketler.any((x) => x.id != h.hareketId))
                          const PopupMenuItem(value: _Secenek.degistir, child: Text('Bugünlük değiştir')),
                        if (!a.bitti && !ilk) const PopupMenuItem(value: _Secenek.yukari, child: Text('Yukarı taşı')),
                        if (!a.bitti && !son) const PopupMenuItem(value: _Secenek.asagi, child: Text('Aşağı taşı')),
                        if (!a.bitti && !h.atlandi) const PopupMenuItem(value: _Secenek.atla, child: Text('Bugün atla')),
                        if (!h.atlandi) const PopupMenuItem(value: _Secenek.isinma, child: Text('Isınma seti ekle')),
                        const PopupMenuItem(value: _Secenek.not, child: Text('Not')),
                        const PopupMenuItem(value: _Secenek.gecmis, child: Text('Geçmişi ve grafiği')),
                        const PopupMenuItem(value: _Secenek.cikar, child: Text('Hareketi çıkar')),
                      ],
                    ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (h.not != null) Text(h.not!, style: tema.textTheme.bodySmall),
                    if (gecen != null)
                      Soluk('Geçen sefer (${tarihAdi(gecen.gun, _vm.bugun)}): '
                          '${gecen.setler.map((s) => setMetni(h.tur, s.kilo, s.tekrar, s.saniye)).join(' · ')}'),
                    if (oneri != null && widget.yazabilir && !a.bitti && !h.atlandi) ...[
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(oneri.artir ? 'Geçen sefer hepsi tamamdı.' : 'Üç antrenmandır hedefin altında.'),
                          OutlinedButton(
                            onPressed: () => _yap(_vm.oneriUygula(h)),
                            child: Text('${kgMetni(oneri.kilo)} dene'),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 8),
                  ],
                ),
              ),
              if (h.atlandi) ...[
                const Padding(padding: EdgeInsets.symmetric(horizontal: 4), child: Soluk('Bugün atlandı.')),
                if (widget.yazabilir)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(onPressed: () => _yap(_vm.atla(h, false)), child: const Text('Atlamayı geri al')),
                  ),
              ] else ...[
                for (final s in setler)
                  SetSatiri(
                    key: ValueKey('set-${s.id}'),
                    viewModel: _vm,
                    hareket: h,
                    set: s,
                    no: s.isinma ? ++isinmaNo : ++no,
                    sirada: s.id == _vm.siradakiSet,
                    yazabilir: widget.yazabilir,
                    bitti: a.bitti,
                  ),
                if (widget.yazabilir)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () => _yap(_vm.setEkle(h)),
                      icon: const Icon(LucideIcons.plus, size: 18),
                      label: const Text('Set ekle'),
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _NotDiyalogu extends StatefulWidget {
  const _NotDiyalogu({required this.ilk});

  final String ilk;

  @override
  State<_NotDiyalogu> createState() => _NotDiyaloguState();
}

class _NotDiyaloguState extends State<_NotDiyalogu> {
  late final _metin = TextEditingController(text: widget.ilk);

  @override
  void dispose() {
    _metin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        scrollable: true,
        title: const Text('Hareket notu'),
        content: TextField(
          controller: _metin,
          autofocus: true,
          maxLength: 500,
          minLines: 2,
          maxLines: 4,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(labelText: 'Not (her antrenmanda görünür)'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Vazgeç')),
          FilledButton(onPressed: () => Navigator.pop(context, _metin.text), child: const Text('Notu kaydet')),
        ],
      );
}

/// What finishing would lose or change; true also updates the planned day.
class _BitirDiyalogu extends StatefulWidget {
  const _BitirDiyalogu({required this.yapilan, required this.onaysiz, required this.gunFarkli});

  final int yapilan;
  final int onaysiz;
  final bool gunFarkli;

  @override
  State<_BitirDiyalogu> createState() => _BitirDiyaloguState();
}

class _BitirDiyaloguState extends State<_BitirDiyalogu> {
  bool _guncelle = false;

  @override
  Widget build(BuildContext context) {
    final hic = widget.yapilan == 0;
    return AlertDialog(
      scrollable: true,
      title: Text(hic
          ? 'Hiç set onaylanmadı.'
          : widget.onaysiz > 0
              ? '${widget.onaysiz} set onaylanmadı.'
              : 'Antrenmanı bitir'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (hic) const Text('Bitirirsen antrenman kaydedilmez.'),
          if (!hic && widget.onaysiz > 0) const Text('Bitirirsen bu setler kaydedilmez.'),
          if (widget.gunFarkli) ...[
            const SizedBox(height: 12),
            const Text('Hareketler ya da set sayıları günden farklı.'),
            RadioGroup<bool>(
              groupValue: _guncelle,
              onChanged: (v) => setState(() => _guncelle = v ?? false),
              child: const Column(
                children: [
                  RadioListTile(value: false, title: Text('Yalnız bugün'), contentPadding: EdgeInsets.zero),
                  RadioListTile(value: true, title: Text('Günü de güncelle'), contentPadding: EdgeInsets.zero),
                ],
              ),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Geri dön')),
        FilledButton(
          onPressed: () => Navigator.pop(context, _guncelle),
          child: Text(hic || widget.onaysiz > 0 ? 'Yine de bitir' : 'Bitir'),
        ),
      ],
    );
  }
}

/// Day, times and note. Times are Istanbul's; one before 05:00 is in the night after the workout's day.
class _BilgiDiyalogu extends StatefulWidget {
  const _BilgiDiyalogu({required this.viewModel, required this.antrenman});

  final AntrenmanViewModel viewModel;
  final Antrenman antrenman;

  @override
  State<_BilgiDiyalogu> createState() => _BilgiDiyaloguState();
}

class _BilgiDiyaloguState extends State<_BilgiDiyalogu> {
  late DateTime _gun = widget.antrenman.gun;
  late TimeOfDay? _basla = _saat(widget.antrenman.baslangic);
  late TimeOfDay? _bitis = _saat(widget.antrenman.bitis);
  late final _not = TextEditingController(text: widget.antrenman.not ?? '');
  String? _hata;

  static TimeOfDay? _saat(DateTime? an) {
    if (an == null) return null;
    final yerel = an.toUtc().add(istanbulFarki);
    return TimeOfDay(hour: yerel.hour, minute: yerel.minute);
  }

  @override
  void dispose() {
    _not.dispose();
    super.dispose();
  }

  Future<TimeOfDay?> _sec(TimeOfDay? ilk) => showTimePicker(
        context: context,
        initialTime: ilk ?? const TimeOfDay(hour: 18, minute: 0),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
          child: child!,
        ),
      );

  /// An untouched time keeps its seconds.
  DateTime? _an(TimeOfDay? saat, DateTime? eski) {
    if (saat == null) return null;
    if (saat == _saat(eski) && _gun == widget.antrenman.gun) return eski;
    return gunAni(_gun, saat.hour, saat.minute);
  }

  Future<void> _kaydet() async {
    final hata = await widget.viewModel.bilgiKaydet(
      gun: _gun,
      baslangic: _an(_basla, widget.antrenman.baslangic),
      bitis: _an(_bitis, widget.antrenman.bitis),
      not: _not.text,
    );
    if (!mounted) return;
    if (hata == null) {
      Navigator.pop(context, true);
    } else {
      setState(() => _hata = hata);
    }
  }

  @override
  Widget build(BuildContext context) {
    String saat(TimeOfDay? s) => s == null ? '—' : '${s.hour.toString().padLeft(2, '0')}:${s.minute.toString().padLeft(2, '0')}';
    return AlertDialog(
      scrollable: true,
      title: const Text('Gün, saat ve not'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SecimAlani(
            etiket: 'Gün',
            deger: tarihAdi(_gun, widget.viewModel.bugun),
            ikon: LucideIcons.calendar,
            onTap: () async {
              final secilen = await gunSec(context, ilk: _gun, bugun: widget.viewModel.bugun);
              if (secilen != null && mounted) setState(() => _gun = secilen);
            },
          ),
          const SizedBox(height: 12),
          SecimAlani(
            etiket: 'Başlangıç saati',
            deger: saat(_basla),
            ikon: LucideIcons.clock,
            onTap: () async {
              final secilen = await _sec(_basla);
              if (secilen != null && mounted) setState(() => _basla = secilen);
            },
          ),
          if (widget.antrenman.bitti) ...[
            const SizedBox(height: 12),
            SecimAlani(
              etiket: 'Bitiş saati',
              deger: saat(_bitis),
              ikon: LucideIcons.clock,
              onTap: () async {
                final secilen = await _sec(_bitis);
                if (secilen != null && mounted) setState(() => _bitis = secilen);
              },
            ),
          ],
          const SizedBox(height: 12),
          TextField(
            controller: _not,
            maxLength: 500,
            minLines: 2,
            maxLines: 4,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Not'),
          ),
          if (_hata != null) HataNotu(_hata!),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Vazgeç')),
        FilledButton(onPressed: _kaydet, child: const Text('Kaydet')),
      ],
    );
  }
}
