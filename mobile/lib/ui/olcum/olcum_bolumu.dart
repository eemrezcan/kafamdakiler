import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../data/repositories/esitleyici.dart';
import '../../data/repositories/kilo_repository.dart';
import '../../data/repositories/kullanici_repository.dart';
import '../../data/repositories/spor_repository.dart';
import '../../utils/metin.dart';
import '../../utils/olcum_metinleri.dart';
import '../core/widgets.dart';
import '../kilo/kilo_sorusu.dart';
import 'olcum_ortak.dart';

typedef OlcumOzeti = ({SporGorunumu? spor, KiloGorunumu? kilo});

/// The two cards under the habits (K-0048). A kind the user may not read is null.
class OlcumOzetiViewModel extends OlcumViewModel<OlcumOzeti> {
  OlcumOzetiViewModel({required SporRepository spor, required KiloRepository kilo, required KullaniciRepository kullanici, this._esitleyici})
      : _spor = spor,
        _kilo = kilo,
        _kullanici = kullanici,
        _gorulenTazeleme = _esitleyici?.tazelemeSayisi ?? 0,
        super([spor, kilo, kullanici]) {
    _esitleyici?.addListener(_kuyrukDegisti);
  }

  final Esitleyici? _esitleyici;
  int _gorulenTazeleme;

  void _kuyrukDegisti() {
    final sayi = _esitleyici!.tazelemeSayisi;
    if (sayi == _gorulenTazeleme) return;
    _gorulenTazeleme = sayi;
    yukle();
  }

  @override
  void dispose() {
    _esitleyici?.removeListener(_kuyrukDegisti);
    super.dispose();
  }

  final SporRepository _spor;
  final KiloRepository _kilo;
  final KullaniciRepository _kullanici;

  DateTime get bugun => _kilo.bugun;

  /// The server's answer, or what the phone has when it cannot be read.
  static Future<T> _ya<T>(Future<T> Function() yenile, Future<T> Function() yerel) async {
    try {
      return await yenile();
    } catch (_) {
      return yerel();
    }
  }

  @override
  Future<OlcumOzeti> getir() async => (
        spor: _kullanici.izinVar('spor.oku') ? await _ya(_spor.yenile, _spor.yerel) : null,
        kilo: _kullanici.izinVar('kilo.oku') ? await _ya(_kilo.yenile, _kilo.yerel) : null,
      );

  @override
  Future<OlcumOzeti> yerelOku() async => (
        spor: _kullanici.izinVar('spor.oku') ? await _spor.yerel() : null,
        kilo: _kullanici.izinVar('kilo.oku') ? await _kilo.yerel() : null,
      );

  /// Starts the planned day; the workout's id, or why not.
  Future<(String?, String?)> basla(String gunId) async {
    String? id;
    final hata = await dene(() async => id = (await _spor.basla(gunId)).id);
    return (id, hata);
  }

  double? sapan(double kg) => sapanOnceki(veri?.kilo?.olcumler ?? const [], bugun, kg);

  Future<({bool kaydedildi, String metin})> kiloKaydet(double kg) async {
    var metin = '';
    final hata = await dene(() async => metin = await _kilo.kaydet(bugun, kg));
    return (kaydedildi: hata == null, metin: hata ?? metin);
  }
}

/// "Ölçüm": the Spor and Kilo cards, the same content as the web's.
class OlcumBolumu extends StatelessWidget {
  const OlcumBolumu({super.key, required this.viewModel});

  final OlcumOzetiViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    final kullanici = context.watch<KullaniciRepository>();
    return ListenableBuilder(
      listenable: viewModel,
      builder: (context, _) {
        final spor = viewModel.veri?.spor, kilo = viewModel.veri?.kilo;
        if (spor == null && kilo == null) return const SizedBox.shrink();
        final tema = Theme.of(context);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 16, bottom: 8),
              child: Semantics(
                header: true,
                child: Text(
                  trBuyuk('Ölçüm'),
                  style: tema.textTheme.labelMedium
                      ?.copyWith(color: tema.colorScheme.onSurfaceVariant, letterSpacing: 0.8, fontWeight: FontWeight.w600),
                ),
              ),
            ),
            if (spor != null) _SporKarti(viewModel: viewModel, veri: spor, yazabilir: kullanici.izinVar('spor.yaz')),
            if (kilo != null) _KiloKarti(viewModel: viewModel, veri: kilo, yazabilir: kullanici.izinVar('kilo.yaz')),
          ],
        );
      },
    );
  }
}

Future<void> _git(BuildContext context, OlcumOzetiViewModel viewModel, String yol) async {
  await context.push(yol);
  if (context.mounted) await viewModel.yukle();
}

class _SporKarti extends StatelessWidget {
  const _SporKarti({required this.viewModel, required this.veri, required this.yazabilir});

  final OlcumOzetiViewModel viewModel;
  final SporGorunumu veri;
  final bool yazabilir;

  Future<void> _basla(BuildContext context, String gunId) async {
    final (id, hata) = await viewModel.basla(gunId);
    if (!context.mounted) return;
    if (id == null) {
      kisaMesaj(ScaffoldMessenger.of(context), hata!);
    } else {
      await _git(context, viewModel, '/spor/antrenman/$id');
    }
  }

  @override
  Widget build(BuildContext context) {
    final son = veri.son;
    final acik = veri.acik;
    final siradaki = veri.siradaki;
    return Bolum(
      children: [
        Semantics(header: true, child: Text('Spor', style: Theme.of(context).textTheme.titleMedium)),
        const SizedBox(height: 4),
        Soluk(veri.bilinmiyor ? olcumBilinmiyor : '${son == null ? 'Henüz antrenman yok.' : 'Son: ${son.gunAdi ?? 'Boş antrenman'} · ${tarihAdi(son.gun, viewModel.bugun)}'}'
            ' · bu hafta ${veri.buHafta}'),
        const SizedBox(height: 12),
        if (acik != null)
          FilledButton(
            onPressed: () => _git(context, viewModel, '/spor/antrenman/${acik.id}'),
            child: const Text('Antrenmana devam et'),
          )
        else if (siradaki != null && yazabilir)
          FilledButton(onPressed: () => _basla(context, siradaki.id), child: Text('${siradaki.ad} başlat')),
        TextButton(onPressed: () => _git(context, viewModel, '/spor'), child: const Text('Günler, grafik ve geçmiş')),
      ],
    );
  }
}

class _KiloKarti extends StatefulWidget {
  const _KiloKarti({required this.viewModel, required this.veri, required this.yazabilir});

  final OlcumOzetiViewModel viewModel;
  final KiloGorunumu veri;
  final bool yazabilir;

  @override
  State<_KiloKarti> createState() => _KiloKartiState();
}

class _KiloKartiState extends State<_KiloKarti> {
  final _kg = TextEditingController();
  String? _hata;
  bool _kaydediyor = false;

  @override
  void dispose() {
    _kg.dispose();
    super.dispose();
  }

  Future<void> _kaydet() async {
    if (_kaydediyor) return;
    final kg = sayiOku(_kg.text);
    if (kg == null) {
      setState(() => _hata = gecersizKilo);
      return;
    }
    _kaydediyor = true;
    try {
      final onceki = widget.viewModel.sapan(kg);
      if (onceki != null && !await kiloSorusu(context, onceki, kg)) return;
      final sonuc = await widget.viewModel.kiloKaydet(kg);
      if (!mounted) return;
      setState(() => _hata = sonuc.kaydedildi ? null : sonuc.metin);
      if (sonuc.kaydedildi) {
        _kg.clear();
        FocusManager.instance.primaryFocus?.unfocus();
        kisaMesaj(ScaffoldMessenger.of(context), sonuc.metin);
      }
    } finally {
      _kaydediyor = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final son = widget.veri.son;
    return Bolum(
      children: [
        Semantics(header: true, child: Text('Kilo', style: Theme.of(context).textTheme.titleMedium)),
        const SizedBox(height: 4),
        Soluk(son == null ? (widget.veri.bilinmiyor ? olcumBilinmiyor : 'Henüz ölçüm yok.') : 'Son: ${kgMetni(son.kg)} · ${tarihAdi(son.gun, widget.viewModel.bugun)}'),
        const SizedBox(height: 12),
        if (widget.yazabilir) ...[
          // The words stand above the field, as on the web: inside it they are cut off on a narrow phone.
          const ExcludeSemantics(child: Text('Bugünkü kilo (kg)')),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: Semantics(
                  label: 'Bugünkü kilo (kg)',
                  child: TextField(
                    key: const ValueKey('hizli-kilo'),
                    controller: _kg,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    textInputAction: TextInputAction.done,
                    maxLength: 10,
                    decoration: const InputDecoration(hintText: '82,5', counterText: ''),
                    onSubmitted: (_) => _kaydet(),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(onPressed: _kaydet, child: const Text('Kaydet')),
            ],
          ),
          if (_hata != null) Padding(padding: const EdgeInsets.only(top: 8), child: HataNotu(_hata!)),
        ],
        TextButton(onPressed: () => _git(context, widget.viewModel, '/kilo'), child: const Text('Grafik ve geçmiş')),
        const SizedBox(height: kartAraligi / 2),
      ],
    );
  }
}
