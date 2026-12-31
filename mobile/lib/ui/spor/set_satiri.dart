import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../data/models/spor.dart';
import '../../utils/olcum_metinleri.dart';
import '../../utils/spor_hesap.dart';
import '../olcum/olcum_ortak.dart';
import 'antrenman_view_model.dart';

/// One set of an exercise: weight with − and + by the exercise's step, reps or seconds, and a large "✓". A confirmed set of
/// an open workout is shown as text; a finished workout is corrected in place. Swiping to the left deletes, with "Geri al".
class SetSatiri extends StatefulWidget {
  const SetSatiri({
    super.key,
    required this.viewModel,
    required this.hareket,
    required this.set,
    required this.no,
    required this.sirada,
    required this.yazabilir,
    required this.bitti,
  });

  final AntrenmanViewModel viewModel;
  final AntrenmanHareketi hareket;
  final AntrenmanSeti set;

  /// Its number among the sets of its kind.
  final int no;
  final bool sirada;
  final bool yazabilir;
  final bool bitti;

  @override
  State<SetSatiri> createState() => _SetSatiriState();
}

class _SetSatiriState extends State<SetSatiri> {
  final _kilo = TextEditingController();
  final _sayi = TextEditingController();
  final _kiloOdagi = FocusNode();
  final _sayiOdagi = FocusNode();

  // The values of the set the fields last showed, to tell a change from outside from what is being typed.
  double? _sonKilo;
  int? _sonSayi;
  String? _hata;

  // "✓" and its undo sit at the same place: the second tap of a double one must not take the confirmation back.
  Timer? _yeniOnay;

  AntrenmanSeti get _set => widget.set;
  AntrenmanHareketi get _hareket => widget.hareket;
  bool get _sure => _hareket.tur == HareketTuru.sure;
  int? get _modelSayisi => _sure ? _set.saniye : _set.tekrar;

  /// A done set of a finished workout: written when the field is left, not on every key.
  bool get _duzeltme => widget.bitti && _set.onaylandi;

  String get _ad => '${_hareket.ad}, ${_set.isinma ? 'ısınma seti' : 'set'} ${widget.no}';

  @override
  void initState() {
    super.initState();
    _doldur();
    _kiloOdagi.addListener(_odakDegisti);
    _sayiOdagi.addListener(_odakDegisti);
  }

  void _doldur() {
    _sonKilo = _set.kilo;
    _sonSayi = _modelSayisi;
    _kilo.text = _sonKilo == null ? '' : ondalik(_sonKilo!);
    _sayi.text = _sonSayi?.toString() ?? '';
  }

  @override
  void didUpdateWidget(SetSatiri eski) {
    super.didUpdateWidget(eski);
    if (_set.kilo != _sonKilo) {
      _sonKilo = _set.kilo;
      if (sayiOku(_kilo.text) != _sonKilo) {
        _kilo.text = _sonKilo == null ? '' : ondalik(_sonKilo!);
        _hata = null;
      }
    }
    if (_modelSayisi != _sonSayi) {
      _sonSayi = _modelSayisi;
      if (int.tryParse(_sayi.text) != _sonSayi) _sayi.text = _sonSayi?.toString() ?? '';
    }
  }

  @override
  void dispose() {
    // A correction typed into a finished workout is not lost when the screen is left with the field still open.
    if (_duzeltme && widget.yazabilir) {
      final (kilo, sayi, hata) = _okunan();
      if (hata == null && (kilo != _set.kilo || sayi != _modelSayisi)) {
        final vm = widget.viewModel, hareket = _hareket, set = _set;
        scheduleMicrotask(() => vm.onayla(hareket, set, kilo: kilo, sayi: sayi));
      }
    }
    _yeniOnay?.cancel();
    _kilo.dispose();
    _sayi.dispose();
    _kiloOdagi.dispose();
    _sayiOdagi.dispose();
    super.dispose();
  }

  void _odakDegisti() {
    if (_duzeltme && !_kiloOdagi.hasFocus && !_sayiOdagi.hasFocus) _duzelt();
  }

  /// The fields' values, with the sentence of one that cannot be written.
  (double?, int?, String?) _okunan() {
    final kiloMetni = _kilo.text.trim(), sayiMetni = _sayi.text.trim();
    final kilo = sayiOku(kiloMetni);
    final sayi = int.tryParse(sayiMetni);
    if (kiloMetni.isNotEmpty && kilo == null) return (null, sayi, 'Kiloyu sayı olarak yaz, ör. 62,5.');
    if (sayiMetni.isNotEmpty && sayi == null) return (kilo, null, _sure ? 'Süreyi sayı olarak yaz.' : 'Tekrarı sayı olarak yaz.');
    final aday = AntrenmanSeti(id: _set.id, kilo: kilo, tekrar: _sure ? null : sayi, saniye: _sure ? sayi : null);
    return (kilo, sayi, degerHatasi(_hareket.tur, aday, onayli: false));
  }

  void _goster(String? hata) {
    if (mounted && hata != _hata) setState(() => _hata = hata);
  }

  /// A key was typed. An unconfirmed set keeps it at once, so it survives the app being closed.
  Future<void> _yazildi() async {
    final (kilo, sayi, hata) = _okunan();
    _goster(hata);
    if (hata != null || _duzeltme) return;
    _goster(await widget.viewModel.degerYaz(_hareket, _set, kilo: kilo, sayi: sayi));
  }

  Future<void> _duzelt() async {
    final (kilo, sayi, hata) = _okunan();
    if (hata != null) return _goster(hata);
    if (kilo == _set.kilo && sayi == _modelSayisi) return _goster(null);
    _goster(await widget.viewModel.onayla(_hareket, _set, kilo: kilo, sayi: sayi));
  }

  Future<void> _onayla() async {
    final (kilo, sayi, hata) = _okunan();
    if (hata != null) return _goster(hata);
    final sonuc = await widget.viewModel.onayla(_hareket, _set, kilo: kilo, sayi: sayi);
    _goster(sonuc);
    if (sonuc != null) return;
    _yeniOnay = Timer(const Duration(milliseconds: 500), () {});
    unawaited(HapticFeedback.lightImpact());
    FocusManager.instance.primaryFocus?.unfocus();
  }

  void _adimla(int yon) {
    final simdiki = sayiOku(_kilo.text) ?? 0;
    final yeni = math.min(math.max(simdiki + yon * _hareket.artisAdimi, 0), enCokAntrenmanKilosu);
    final metin = ondalik(yeni.toDouble());
    _kilo.value = TextEditingValue(text: metin, selection: TextSelection.collapsed(offset: metin.length));
    _yazildi();
  }

  Future<void> _sil() async {
    final mesaj = ScaffoldMessenger.of(context);
    final vm = widget.viewModel, hareket = _hareket, set = _set;
    final yer = hareket.setler.indexWhere((s) => s.id == set.id);
    final hata = vm.setSil(hareket, set);
    kisaMesaj(mesaj, '${set.isinma ? 'Isınma seti' : 'Set'} silindi', geriAl: () => vm.setGeriAl(hareket, set, yer));
    final sonuc = await hata;
    if (sonuc != null) kisaMesaj(mesaj, sonuc);
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final renkler = tema.colorScheme;
    final satir = Container(
      padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
      decoration: widget.sirada
          ? BoxDecoration(color: renkler.primary.withValues(alpha: 0.09), borderRadius: BorderRadius.circular(8))
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!widget.yazabilir || (_set.onaylandi && !widget.bitti)) _yazili(context) else _alanlar(context),
          if (_hata != null)
            Padding(
              padding: const EdgeInsets.only(top: 4, left: 24),
              child: Semantics(liveRegion: true, child: Text(_hata!, style: tema.textTheme.bodySmall?.copyWith(color: renkler.error))),
            ),
        ],
      ),
    );
    if (!widget.yazabilir) return satir;
    return Semantics(
      customSemanticsActions: {const CustomSemanticsAction(label: 'Sil'): _sil},
      child: Dismissible(
        key: ValueKey('set-kaydir-${_set.id}'),
        direction: DismissDirection.endToStart,
        onDismissed: (_) => _sil(),
        background: Container(
          alignment: Alignment.centerRight,
          padding: const EdgeInsets.only(right: 16),
          color: renkler.errorContainer,
          child: Icon(LucideIcons.trash2, color: renkler.onErrorContainer),
        ),
        child: satir,
      ),
    );
  }

  Widget _no(BuildContext context) => SizedBox(
        width: MediaQuery.textScalerOf(context).scale(20),
        child: Text(
          _set.isinma ? 'I' : '${widget.no}',
          semanticsLabel: _set.isinma ? 'Isınma' : null,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleSmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
      );

  Widget _yazili(BuildContext context) {
    final metin = setMetni(_hareket.tur, _set.kilo, _set.tekrar, _set.saniye);
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 56),
      child: Row(
        children: [
          _no(context),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _set.onaylandi ? metin : '$metin (yapılmadı)',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          if (widget.yazabilir)
            IconButton.filled(
              tooltip: '$_ad: onayı geri al',
              constraints: const BoxConstraints(minWidth: 56, minHeight: 56),
              isSelected: true,
              icon: const Icon(LucideIcons.check),
              onPressed: () async {
                if (_yeniOnay?.isActive ?? false) return;
                _goster(await widget.viewModel.onayiGeriAl(_hareket, _set));
              },
            ),
        ],
      ),
    );
  }

  Widget _alan(TextEditingController metin, FocusNode odak, String etiket, {required bool ondalikli, required String anahtar}) =>
      Semantics(
        label: '$_ad: ${etiket.startsWith('kg') || etiket == 'ek kg' ? 'kilo' : etiket}',
        child: _Kaydirilabilir(odak: odak, child: TextField(
          key: ValueKey('$anahtar-${_set.id}'),
          controller: metin,
          focusNode: odak,
          selectAllOnFocus: true,
          textAlign: TextAlign.center,
          keyboardType: TextInputType.numberWithOptions(decimal: ondalikli),
          textInputAction: TextInputAction.done,
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(ondalikli ? r'[0-9.,]' : r'[0-9]')),
            LengthLimitingTextInputFormatter(ondalikli ? 7 : 4),
          ],
          decoration: InputDecoration(
            labelText: etiket,
            floatingLabelBehavior: FloatingLabelBehavior.always,
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 14),
          ),
          onChanged: (_) => _yazildi(),
          onSubmitted: (_) {
            if (_duzeltme) _duzelt();
          },
        )),
      );

  Widget _alanlar(BuildContext context) {
    final kgBaslik = _hareket.tur == HareketTuru.vucutAgirligi ? 'ek kg' : (_hareket.tekDambil ? 'kg (tek)' : 'kg');
    Widget adim(int yon) => IconButton(
          tooltip: '$_ad: kiloyu ${yon < 0 ? 'azalt' : 'artır'}',
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          padding: EdgeInsets.zero,
          icon: Icon(yon < 0 ? LucideIcons.minus : LucideIcons.plus, size: 20),
          onPressed: () => _adimla(yon),
        );
    final kilo = _alan(_kilo, _kiloOdagi, kgBaslik, ondalikli: true, anahtar: 'kilo');
    final sayi = _alan(_sayi, _sayiOdagi, _sure ? 'saniye' : 'tekrar', ondalikli: false, anahtar: 'sayi');
    Widget onay(double genislik) {
      final kayitli = widget.bitti;
      return IconButton.outlined(
        key: ValueKey('onay-${_set.id}'),
        tooltip: '$_ad: ${kayitli ? 'kaydet' : 'yapıldı'}',
        constraints: BoxConstraints(minWidth: genislik, minHeight: 56),
        style: IconButton.styleFrom(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          side: BorderSide(color: Theme.of(context).colorScheme.primary, width: widget.sirada ? 2 : 1),
        ),
        icon: const Icon(LucideIcons.check),
        onPressed: _onayla,
      );
    }

    return LayoutBuilder(
      builder: (context, kisit) {
        // One line when everything fits: the number, − weight +, reps and "✓"; otherwise two.
        final tekSatir = kisit.maxWidth >= 160 + 136 * MediaQuery.textScalerOf(context).scale(1);
        if (tekSatir) {
          return Row(
            children: [
              _no(context),
              adim(-1),
              Expanded(flex: 6, child: kilo),
              adim(1),
              Expanded(flex: 5, child: sayi),
              const SizedBox(width: 6),
              onay(52),
            ],
          );
        }
        return Column(
          children: [
            Row(children: [_no(context), adim(-1), Expanded(child: kilo), adim(1)]),
            const SizedBox(height: 8),
            Row(
              children: [
                SizedBox(width: MediaQuery.textScalerOf(context).scale(20)),
                Expanded(child: sayi),
                const SizedBox(width: 8),
                onay(72),
              ],
            ),
          ],
        );
      },
    );
  }
}

/// A text field takes every sideways drag for its cursor, and the fields are most of the row: until it is focused it only
/// takes the tap, so the row can be swiped away from anywhere.
class _Kaydirilabilir extends StatelessWidget {
  const _Kaydirilabilir({required this.odak, required this.child});

  final FocusNode odak;
  final Widget child;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: odak,
        builder: (context, child) => GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: odak.hasFocus ? null : odak.requestFocus,
          child: AbsorbPointer(absorbing: !odak.hasFocus, child: child),
        ),
        child: child,
      );
}
