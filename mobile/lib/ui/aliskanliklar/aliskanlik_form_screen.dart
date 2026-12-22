import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:uuid/uuid.dart';

import '../../data/models/aliskanlik.dart';
import '../../data/models/enums.dart';
import '../../utils/aliskanlik_gorunum.dart';
import '../../utils/dogrulama.dart';
import '../../utils/metin.dart';
import '../core/ikonlar.dart';
import '../core/renkler.dart';
import '../core/widgets.dart';
import 'aliskanlik_form_view_model.dart';

/// Opens the form of a new habit, from the bottom like the other forms.
void aliskanlikFormuAc(BuildContext context) => context.push('/aliskanlik/yeni');

/// A page shown as a bottom sheet, so the form keeps its own address (and the router's role check).
class AlttanSayfa extends Page<void> {
  const AlttanSayfa({required this.child, super.key});

  final Widget child;

  @override
  Route<void> createRoute(BuildContext context) => ModalBottomSheetRoute<void>(
        settings: this,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (context) => (ModalRoute.of(context)!.settings as AlttanSayfa).child,
      );
}

/// What a new habit of a type starts with, the same as on the web: one name away from being saved.
const _oneriler = {
  AliskanlikTuru.sayac: (ikon: 'glass-water', renk: 'blue', hedef: '8', birim: 'bardak'),
  AliskanlikTuru.raf: (ikon: 'book-open', renk: 'violet', hedef: '30', birim: 'sayfa'),
};

/// Habit form, the same fields in the same order as the web window. A new habit starts with the Sayaç / Raf choice; the fields
/// below depend on it. Validation repeats the API rules (M05).
class AliskanlikFormScreen extends StatefulWidget {
  const AliskanlikFormScreen({super.key, required this.viewModel});

  final AliskanlikFormViewModel viewModel;

  @override
  State<AliskanlikFormScreen> createState() => _AliskanlikFormScreenState();
}

class _AliskanlikFormScreenState extends State<AliskanlikFormScreen> {
  final _form = GlobalKey<FormState>();
  final _ad = TextEditingController();
  final _hedef = TextEditingController(text: _oneriler[AliskanlikTuru.sayac]!.hedef);
  final _birim = TextEditingController(text: _oneriler[AliskanlikTuru.sayac]!.birim);
  final _ogeEtiketi = TextEditingController(text: 'Kitap');
  final _altBaslikEtiketi = TextEditingController(text: 'Yazar');
  final _haftalikSayi = TextEditingController(text: '3');

  var _tur = AliskanlikTuru.sayac;
  var _olcu = Olcu.sayili;
  var _yon = HedefYonu.enAz;
  var _siklik = Siklik.herGun;
  var _ikon = _oneriler[AliskanlikTuru.sayac]!.ikon;
  var _renk = _oneriler[AliskanlikTuru.sayac]!.renk;
  final _gunler = <HaftaGunu>{};
  String? _gunHatasi;

  /// The direction of the habit being edited: a yes/no "en çok" made earlier stays as it is.
  bool _evetEnCok = false;
  bool _dolduruldu = false;

  AliskanlikFormViewModel get _vm => widget.viewModel;

  @override
  void dispose() {
    for (final c in [_ad, _hedef, _birim, _ogeEtiketi, _altBaslikEtiketi, _haftalikSayi]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Fills the fields once, when the habit being edited has arrived.
  void _doldur(Aliskanlik a) {
    _dolduruldu = true;
    _ad.text = a.ad;
    _tur = a.tur;
    _olcu = a.olcu;
    _yon = a.hedefYonu;
    _hedef.text = sayiMetni(a.gunlukHedef);
    _birim.text = a.birim ?? '';
    _ogeEtiketi.text = a.ogeEtiketi ?? '';
    _altBaslikEtiketi.text = a.altBaslikEtiketi ?? '';
    _siklik = a.siklik;
    _haftalikSayi.text = a.haftalikSayi?.toString() ?? '3';
    _gunler
      ..clear()
      ..addAll(a.gunler ?? const []);
    _ikon = a.ikon;
    _renk = a.renk;
    _evetEnCok = a.olcu == Olcu.evetHayir && a.hedefYonu == HedefYonu.enCok;
  }

  /// Changing the type swaps the suggestions that were left as they were.
  void _turDegistir(AliskanlikTuru tur) {
    final eski = _oneriler[_tur]!, yeni = _oneriler[tur]!;
    if (_ikon == eski.ikon) _ikon = yeni.ikon;
    if (_renk == eski.renk) _renk = yeni.renk;
    if (_hedef.text == eski.hedef) _hedef.text = yeni.hedef;
    if (_birim.text == eski.birim) _birim.text = yeni.birim;
    _tur = tur;
    if (_raf) {
      _olcu = Olcu.sayili;
      _yon = HedefYonu.enAz;
    }
  }

  bool get _raf => _tur == AliskanlikTuru.raf;
  bool get _sayili => _raf || _olcu == Olcu.sayili;

  Future<void> _kaydet() async {
    final gunHatasi = _siklik == Siklik.belirliGunler && _gunler.isEmpty ? 'En az bir gün seç.' : null;
    setState(() => _gunHatasi = gunHatasi);
    if (!_form.currentState!.validate() || gunHatasi != null) return;

    String? bos(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();
    final yaz = AliskanlikYaz(
      id: _vm.duzenleme ? _vm.duzenlenenId : const Uuid().v7(),
      ad: _ad.text.trim(),
      tur: _tur,
      ikon: _ikon,
      renk: _renk,
      olcu: _sayili ? Olcu.sayili : Olcu.evetHayir,
      hedefYonu: _raf
          ? HedefYonu.enAz
          : _sayili
              ? _yon
              : _evetEnCok
                  ? HedefYonu.enCok
                  : HedefYonu.enAz,
      gunlukHedef: _sayili ? sayiCoz(_hedef.text) : null,
      birim: _sayili ? bos(_birim) : null,
      ogeEtiketi: _raf ? bos(_ogeEtiketi) : null,
      altBaslikEtiketi: _raf ? bos(_altBaslikEtiketi) : null,
      siklik: _siklik,
      haftalikSayi: _siklik == Siklik.haftadaN ? int.parse(_haftalikSayi.text.trim()) : null,
      gunler: _siklik == Siklik.belirliGunler
          ? (HaftaGunu.values.where(_gunler.contains).toList())
          : null,
      arsivlendi: _vm.mevcut?.arsivlendi ?? false,
    );
    if (await _vm.kaydet(yaz) && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Kaydedildi')));
      context.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _vm,
      builder: (context, _) {
        if (_vm.mevcut != null && !_dolduruldu) _doldur(_vm.mevcut!);
        return Scaffold(
          appBar: AppBar(
            automaticallyImplyLeading: false,
            title: Text(_vm.duzenleme ? 'Alışkanlığı düzenle' : 'Yeni alışkanlık'),
            actions: [IconButton(tooltip: 'Kapat', icon: const Icon(LucideIcons.x), onPressed: () => context.pop())],
          ),
          body: _vm.yukleniyor
              ? const Center(child: CircularProgressIndicator())
              : (_vm.duzenleme && _vm.mevcut == null)
                  ? BosDurum(metin: _vm.hata ?? 'Alışkanlık bulunamadı.', dugme: 'Tekrar dene', onPressed: _vm.yukle)
                  // The list's explicit padding replaces its automatic one, so SafeArea keeps Kaydet above the system bar.
                  : SafeArea(top: false, child: OrtaGenislik(child: _formu(context))),
        );
      },
    );
  }

  Widget _formu(BuildContext context) {
    final tema = Theme.of(context);
    final soluk = tema.textTheme.bodySmall?.copyWith(color: tema.colorScheme.onSurfaceVariant);

    Widget etiket(String metin) => Padding(
          padding: const EdgeInsets.only(top: 16, bottom: 8),
          child: Text(
            trBuyuk(metin),
            style: tema.textTheme.labelMedium?.copyWith(color: tema.colorScheme.onSurfaceVariant, letterSpacing: 0.8),
          ),
        );
    Widget secim<T>(List<(T, String)> secenekler, T secili, ValueChanged<T> onSecildi) => Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (deger, ad) in secenekler)
              ChoiceChip(label: Text(ad), selected: deger == secili, onSelected: (_) => setState(() => onSecildi(deger))),
          ],
        );

    return Form(
      key: _form,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!_vm.duzenleme) ...[
              etiket('Tür'),
              secim([(AliskanlikTuru.sayac, 'Sayaç'), (AliskanlikTuru.raf, 'Raf')], _tur, _turDegistir),
              const SizedBox(height: 4),
              Text(
                _raf ? 'Kitap, dizi, kurs: nereye kadar geldin?' : 'Su iç, meditasyon, en çok 2 kahve: günlük sayı ya da tik.',
                style: soluk,
              ),
            ] else
              Text('Tür: ${_raf ? 'Raf' : 'Sayaç'} (sonradan değişmez)', style: soluk),
            etiket('Ad'),
            TextFormField(
              key: const ValueKey('form-ad'),
              controller: _ad,
              textCapitalization: TextCapitalization.sentences,
              validator: (v) => zorunluMetin(v, 'Ad', max: 100),
            ),
            etiket('İkon'),
            _IkonSecici(secili: _ikon, onSecildi: (k) => setState(() => _ikon = k)),
            etiket('Renk'),
            _RenkSecici(secili: _renk, onSecildi: (k) => setState(() => _renk = k)),
            if (!_raf) ...[
              etiket('Ölçü'),
              secim([(Olcu.sayili, 'Sayılı'), (Olcu.evetHayir, 'Evet / hayır')], _olcu, (o) {
                _olcu = o;
                if (o == Olcu.evetHayir) _yon = HedefYonu.enAz;
              }),
            ],
            if (_sayili) ...[
              if (!_raf) ...[
                etiket('Hedef yönü'),
                secim([(HedefYonu.enAz, 'En az'), (HedefYonu.enCok, 'En çok')], _yon, (y) => _yon = y),
              ],
              const SizedBox(height: 16),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _hedef,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
                      decoration: const InputDecoration(labelText: 'Günlük hedef', errorMaxLines: 3),
                      validator: (v) => hedefDogrula(v, _raf ? HedefYonu.enAz : _yon),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      controller: _birim,
                      decoration: const InputDecoration(labelText: 'Birim', errorMaxLines: 3),
                      validator: (v) => zorunluMetin(v, 'Birim', max: 30),
                    ),
                  ),
                ],
              ),
            ],
            if (_raf) ...[
              const SizedBox(height: 16),
              TextFormField(
                controller: _ogeEtiketi,
                decoration: const InputDecoration(labelText: 'Öğe adı', hintText: 'Kitap, Dizi, Kurs'),
                validator: (v) => zorunluMetin(v, 'Öğe adı', max: 30),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _altBaslikEtiketi,
                decoration: const InputDecoration(labelText: 'Alt başlık adı', hintText: 'Yazar, Sezon, Hoca'),
                validator: (v) => (v?.trim().length ?? 0) > 30 ? 'Alt başlık adı en çok 30 karakter olabilir.' : null,
              ),
            ],
            etiket('Sıklık'),
            secim(
              [(Siklik.herGun, 'Her gün'), (Siklik.haftadaN, 'Haftada N gün'), (Siklik.belirliGunler, 'Belirli günler')],
              _siklik,
              (s) => _siklik = s,
            ),
            if (_siklik == Siklik.haftadaN) ...[
              const SizedBox(height: 16),
              TextFormField(
                controller: _haftalikSayi,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(labelText: 'Haftada kaç gün?', errorMaxLines: 3),
                validator: haftalikSayiDogrula,
              ),
            ],
            if (_siklik == Siklik.belirliGunler) ...[
              etiket('Günler'),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final g in HaftaGunu.values)
                    FilterChip(
                      label: Text(gunAdlari[g]!),
                      selected: _gunler.contains(g),
                      onSelected: (v) => setState(() {
                        v ? _gunler.add(g) : _gunler.remove(g);
                        _gunHatasi = null;
                      }),
                    ),
                ],
              ),
              if (_gunHatasi != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(_gunHatasi!, style: TextStyle(color: tema.colorScheme.error)),
                ),
            ],
            if (_vm.hata != null) ...[
              const SizedBox(height: 16),
              Text(_vm.hata!, style: TextStyle(color: tema.colorScheme.error)),
            ],
            const SizedBox(height: 24),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
              onPressed: _vm.kaydediliyor ? null : _kaydet,
              child: _vm.kaydediliyor
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text('Kaydet'),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
              onPressed: () => context.pop(),
              child: const Text('Vazgeç'),
            ),
          ],
        ),
      ),
    );
  }
}

class _IkonSecici extends StatelessWidget {
  const _IkonSecici({required this.secili, required this.onSecildi});

  final String secili;
  final ValueChanged<String> onSecildi;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).colorScheme;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final MapEntry(:key, :value) in ikonlar.entries)
          Semantics(
            label: key,
            selected: key == secili,
            button: true,
            child: InkWell(
              onTap: () => onSecildi(key),
              borderRadius: BorderRadius.circular(10),
              child: Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: key == secili ? tema.primary.withValues(alpha: 0.16) : null,
                  border: Border.all(color: key == secili ? tema.primary : tema.outlineVariant, width: key == secili ? 2 : 1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(value, color: key == secili ? tema.primary : tema.onSurface),
              ),
            ),
          ),
      ],
    );
  }
}

class _RenkSecici extends StatelessWidget {
  const _RenkSecici({required this.secili, required this.onSecildi});

  final String secili;
  final ValueChanged<String> onSecildi;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final key in renkAnahtarlari)
          Semantics(
            label: key,
            selected: key == secili,
            button: true,
            child: InkWell(
              onTap: () => onSecildi(key),
              customBorder: const CircleBorder(),
              child: Container(
                width: 48,
                height: 48,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: key == secili
                      ? Border.all(color: Theme.of(context).colorScheme.onSurface, width: 3)
                      : null,
                ),
                child: CircleAvatar(radius: 16, backgroundColor: aliskanlikRengi(context, key)),
              ),
            ),
          ),
      ],
    );
  }
}
