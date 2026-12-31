import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../utils/metin.dart';
import '../core/widgets.dart';
import '../shell/ust_sag.dart';
import 'fotograf.dart';
import 'yakala_view_model.dart';
import 'yakalama_satiri.dart';

/// The Yakala tab (K-0047/m05): the box on top, the captures under it, and the finished ones folded at the end. The same
/// order and words as the web page.
class YakalaScreen extends StatefulWidget {
  const YakalaScreen({super.key, required this.viewModel, this.fotografSecici = telefondanFotograf});

  final YakalaViewModel viewModel;
  final FotografSecici fotografSecici;

  @override
  State<YakalaScreen> createState() => _YakalaScreenState();
}

class _YakalaScreenState extends State<YakalaScreen> {
  final _metin = TextEditingController();
  final _odak = FocusNode();
  late final AppLifecycleListener _yasam;

  /// The tab is chosen and nothing covers it.
  bool _gorunur = false;
  bool _uygulamaAcik = true;
  int _gorulenDegisim = -1;
  int _gorulenOdak = 0;
  String? _kutuHatasi;
  bool _islenenlerAcik = false;

  YakalaViewModel get vm => widget.viewModel;

  @override
  void initState() {
    super.initState();
    vm.taslak.addListener(_taslakDegisti);
    _yasam = AppLifecycleListener(onStateChange: (durum) {
      _uygulamaAcik = durum == AppLifecycleState.resumed;
      _ondeMi();
    });
    _taslakDegisti();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // False on another tab and under a page that covers this one.
    _gorunur = TickerMode.valuesOf(context).enabled;
    _ondeMi();
  }

  /// After the frame: the view model notifies, which must not happen while the screen builds.
  void _ondeMi() => WidgetsBinding.instance
    ..addPostFrameCallback((_) {
      if (!mounted) return;
      if (!_gorunur && _odak.hasFocus) _odak.unfocus();
      vm.onde = _gorunur && _uygulamaAcik;
    })
    ..ensureVisualUpdate();

  void _taslakDegisti() {
    final taslak = vm.taslak;
    if (taslak.disDegisim != _gorulenDegisim) {
      _gorulenDegisim = taslak.disDegisim;
      if (_metin.text != taslak.metin) {
        _metin.value = TextEditingValue(text: taslak.metin, selection: TextSelection.collapsed(offset: taslak.metin.length));
      }
    }
    if (taslak.odakIstegi != _gorulenOdak) {
      _gorulenOdak = taslak.odakIstegi;
      _odaklan();
    }
    final uyari = taslak.uyariyiAl();
    if (uyari != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _soyle(uyari);
      });
    }
  }

  /// The box is ready for writing: the cursor goes after what is there and the keyboard opens.
  void _odaklan() => WidgetsBinding.instance
    ..addPostFrameCallback((_) {
      if (!mounted || !vm.yazabilir()) return;
      _odak.requestFocus();
      _metin.selection = TextSelection.collapsed(offset: _metin.text.length);
      // A field that already had the focus does not bring the keyboard back by itself.
      unawaited(SystemChannels.textInput.invokeMethod<void>('TextInput.show'));
    })
    ..ensureVisualUpdate();

  @override
  void dispose() {
    vm.taslak.removeListener(_taslakDegisti);
    _yasam.dispose();
    _metin.dispose();
    _odak.dispose();
    super.dispose();
  }

  void _soyle(String metin) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(metin)));

  Future<void> _kaydet() async {
    final sonuc = await vm.kaydet();
    if (!mounted) return;
    setState(() => _kutuHatasi = sonuc.hata);
    if (sonuc.kaydedildi) _soyle('Kaydedildi');
  }

  Future<void> _fotografSec() async {
    final yol = await fotografSor(context, widget.fotografSecici);
    if (yol == null || !mounted) return;
    String? neden;
    try {
      neden = await vm.taslak.fotografKoy(yol);
    } on Exception {
      neden = 'Fotoğraf alınamadı. Yeniden seç.';
    }
    if (mounted) setState(() => _kutuHatasi = neden);
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 64,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              trBuyuk('Aklındakiler'),
              style: tema.textTheme.labelSmall?.copyWith(color: tema.colorScheme.onSurfaceVariant, letterSpacing: 0.8),
            ),
            const Text('Yakala'),
          ],
        ),
        actions: const [UstSagDugmeleri()],
      ),
      body: ListenableBuilder(
        listenable: Listenable.merge([vm, vm.oneriler, vm.taslak]),
        builder: (context, _) => RefreshIndicator(
          onRefresh: vm.yukle,
          child: Align(
            alignment: Alignment.topCenter,
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              child: OrtaGenislik(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (vm.yazabilir()) _kutu(context),
                    ..._liste(context),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _kutu(BuildContext context) {
    final tema = Theme.of(context);
    final soluk = tema.colorScheme.onSurfaceVariant;
    final foto = vm.taslak.fotografYolu;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                container: true,
                child: TextField(
                  key: const ValueKey('yakala-metin'),
                  controller: _metin,
                  focusNode: _odak,
                  minLines: 3,
                  maxLines: 8,
                  keyboardType: TextInputType.multiline,
                  textCapitalization: TextCapitalization.sentences,
                  // The limit is said, not enforced: a long shared text is not cut off without a word.
                  maxLength: yakalamaMetinSiniri,
                  maxLengthEnforcement: MaxLengthEnforcement.none,
                  buildCounter: (context, {required currentLength, required isFocused, maxLength}) =>
                      currentLength > yakalamaMetinSiniri - 500 ? Text('$currentLength / $maxLength') : null,
                  decoration: const InputDecoration(hintText: 'Aklındakini yaz…'),
                  onChanged: (metin) {
                    // What the person types wins over a sentence still on its way from the recognizer.
                    unawaited(vm.dikteDurdur());
                    vm.taslak.metinYaz(metin);
                    if (_kutuHatasi != null) setState(() => _kutuHatasi = null);
                  },
                ),
              ),
              if (_kutuHatasi != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Semantics(liveRegion: true, child: Text(_kutuHatasi!, style: TextStyle(color: tema.colorScheme.error))),
                ),
              if (vm.dinliyor)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text('Dinliyorum… konuşmayı bitirince durur.', style: TextStyle(color: soluk)),
                ),
              if (vm.dikteMesaji != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(vm.dikteMesaji!, style: TextStyle(color: tema.colorScheme.error)),
                ),
              if (foto != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Wrap(
                    spacing: 12,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: SizedBox(
                          key: const ValueKey('kutu-foto'),
                          width: 96,
                          height: 96,
                          child: YakalamaFotografi(yol: foto),
                        ),
                      ),
                      OutlinedButton(onPressed: vm.taslak.fotografKaldir, child: const Text('Fotoğrafı kaldır')),
                    ],
                  ),
                ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    key: const ValueKey('yakala-foto'),
                    onPressed: _fotografSec,
                    icon: const Icon(LucideIcons.imagePlus, size: 18),
                    label: const Text('Fotoğraf'),
                  ),
                  OutlinedButton.icon(
                    key: const ValueKey('yakala-dikte'),
                    onPressed: vm.dikteAc,
                    icon: Icon(vm.dinliyor ? LucideIcons.square : LucideIcons.mic, size: 18),
                    label: Text(vm.dinliyor ? 'Durdur' : 'Dikte'),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 4,
                children: [
                  ClaudeAnahtari(key: const ValueKey('yakala-claude'), acik: vm.taslak.claudeBaksin, onChanged: vm.taslak.claudeYaz),
                  FilledButton(
                    key: const ValueKey('yakala-kaydet'),
                    onPressed: vm.kaydediliyor ? null : _kaydet,
                    child: const Text('Kaydet'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _liste(BuildContext context) {
    final tema = Theme.of(context);
    final soluk = TextStyle(color: tema.colorScheme.onSurfaceVariant);
    if (!vm.okuyabilir()) return [Text('Yakalamaları görme yetkin yok.', textAlign: TextAlign.center, style: soluk)];
    if (!vm.hazir) {
      return [
        for (var i = 0; i < 3; i++)
          Container(
            height: 72,
            margin: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(color: tema.colorScheme.outlineVariant, borderRadius: BorderRadius.circular(12)),
          ),
      ];
    }
    final acik = vm.acik;
    final islenenler = vm.islenenler;
    return [
      if (vm.cevrimdisi)
        Padding(padding: const EdgeInsets.only(bottom: 12), child: Text('Çevrimdışısın; son okunan yakalamalar gösteriliyor.', style: soluk)),
      for (final hata in [vm.hata, vm.oneriler.hata])
        if (hata != null)
          Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(hata, style: TextStyle(color: tema.colorScheme.error))),
      // With nothing read there is nothing to call empty.
      if (acik.isEmpty && vm.hata == null)
        Padding(
          key: const ValueKey('yakala-bos'),
          padding: const EdgeInsets.symmetric(vertical: 24),
          child: Column(
            children: [
              Text('Burada bekleyen yakalama yok.', textAlign: TextAlign.center, style: tema.textTheme.titleMedium),
              const SizedBox(height: 4),
              Text('Aklına geleni yukarıya yaz ya da fotoğrafını ekle.', textAlign: TextAlign.center, style: soluk),
            ],
          ),
        ),
      for (final s in acik) YakalamaKarti(key: ValueKey('yakalama-${s.id}'), viewModel: vm, satir: s, fotografSecici: widget.fotografSecici),
      if (vm.islenenSayisi > 0) ...[
        Acilir(
          key: const ValueKey('islenenler'),
          ad: 'İşlenenler (${vm.islenenSayisi})',
          acik: _islenenlerAcik,
          onTap: () => setState(() => _islenenlerAcik = !_islenenlerAcik),
        ),
        if (_islenenlerAcik) ...[
          for (final s in islenenler) ...[
            const Divider(height: 1),
            IslenenSatiri(key: ValueKey('islenen-${s.id}'), viewModel: vm, satir: s),
          ],
          if (vm.islenenSayisi > islenenler.length) Text('En yeni ${islenenler.length} tanesi gösteriliyor.', style: soluk),
        ],
      ],
    ];
  }
}
