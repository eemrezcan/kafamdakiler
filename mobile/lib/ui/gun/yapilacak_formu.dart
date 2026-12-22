import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../data/models/beyin.dart';
import '../../data/models/gun_gorunum.dart';
import '../../data/models/hatirlatici.dart';
import '../../data/repositories/beyin_repository.dart';
import 'gorev_secici.dart';
import 'gun_view_model.dart';
import 'hatirlatici_alanlari.dart';

/// The "yapılacak" form (K-0040): a new one on [tarih], or with [duzenle] the change of an existing to-do. A bottom sheet; what is
/// entered is kept on the phone and sent when there is a connection.
Future<void> yapilacakFormuAc(
  BuildContext context, {
  required GunViewModel viewModel,
  required DateTime tarih,
  required DateTime bugun,
  Yapilacak? duzenle,
}) {
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => YapilacakFormu(viewModel: viewModel, tarih: tarih, bugun: bugun, duzenle: duzenle),
  );
}

/// The estimate choices of the form, in minutes.
const tahminSecenekleri = [15, 30, 60, 120];

/// The longest title and the range of an estimate the API takes (M05: the same rules on the phone and on the server).
const baslikEnCok = 200;
const tahminEnAz = 1;
const tahminEnCok = 720;

/// The title field's message, or null when it is fine.
String? yapilacakBasligiHatasi(String? v) {
  final b = (v ?? '').trim();
  if (b.isEmpty) return 'Bir şey yaz.';
  if (b.length > baslikEnCok) return 'En çok $baslikEnCok karakter.';
  return null;
}

/// The estimate field's message ("" is no estimate), or null when it is fine.
String? tahminHatasi(String? v) {
  final t = (v ?? '').trim();
  if (t.isEmpty) return null;
  final n = int.tryParse(t);
  if (n == null || n < tahminEnAz || n > tahminEnCok) return '$tahminEnAz ile $tahminEnCok dakika arası bir sayı yaz.';
  return null;
}

class YapilacakFormu extends StatefulWidget {
  const YapilacakFormu({super.key, required this.viewModel, required this.tarih, required this.bugun, this.duzenle});

  final GunViewModel viewModel;

  /// The day the form starts on (the chosen day of Takvim; today when that is past).
  final DateTime tarih;
  final DateTime bugun;

  /// The to-do being changed; null for a new one.
  final Yapilacak? duzenle;

  @override
  State<YapilacakFormu> createState() => _YapilacakFormuState();
}

class _YapilacakFormuState extends State<YapilacakFormu> {
  final _form = GlobalKey<FormState>();
  late final _baslik = TextEditingController(text: widget.duzenle?.baslik);
  late final _tahminAlani = TextEditingController(text: widget.duzenle?.tahminDk?.toString() ?? '');
  late DateTime _gun = widget.tarih.isBefore(widget.bugun) ? widget.bugun : widget.tarih;
  late TimeOfDay? _saat = _saatCoz(widget.duzenle?.saat);
  late String _oncelik = widget.duzenle?.oncelik ?? 'normal';
  var _oncelikElle = false;
  AcikGorev? _gorev;
  var _hatirlatici = false;
  var _taslak = const HatirlaticiTaslagi();

  /// Null while they are being read, or when they could not be ([_gorevHatasi]).
  List<AcikGorev>? _gorevler;
  var _gorevHatasi = false;

  bool get _duzenleme => widget.duzenle != null;

  static TimeOfDay? _saatCoz(String? metin) {
    final s = metin == null ? null : Saat.coz(metin);
    return s == null ? null : TimeOfDay(hour: s.saat, minute: s.dakika);
  }

  @override
  void initState() {
    super.initState();
    if (!_duzenleme) _gorevleriOku();
  }

  /// The open tasks "Göreve bağla" offers. Without them (offline, an older server, no brain) the form still works.
  Future<void> _gorevleriOku() async {
    setState(() => _gorevHatasi = false);
    try {
      final liste = await context.read<BeyinRepository>().acikGorevler();
      if (mounted) setState(() => _gorevler = liste);
    } on DioException {
      if (mounted) setState(() => _gorevHatasi = true);
    }
  }

  @override
  void dispose() {
    _baslik.dispose();
    _tahminAlani.dispose();
    super.dispose();
  }

  int? get _tahmin => int.tryParse(_tahminAlani.text.trim());

  String get _saatMetni => _saat == null ? '—' : Saat(_saat!.hour, _saat!.minute).kisa;

  Future<void> _gunSec() async {
    final b = widget.bugun;
    final secilen = await showDatePicker(
      context: context,
      initialDate: DateTime(_gun.year, _gun.month, _gun.day),
      firstDate: DateTime(b.year, b.month, b.day),
      lastDate: DateTime(b.year + 2, b.month, b.day),
    );
    if (secilen != null) setState(() => _gun = DateTime.utc(secilen.year, secilen.month, secilen.day));
  }

  Future<void> _saatSec() async {
    final secilen = await showTimePicker(context: context, initialTime: _saat ?? const TimeOfDay(hour: 9, minute: 0), helpText: 'Saat');
    if (secilen != null) setState(() => _saat = secilen);
  }

  Future<void> _gorevSec() async {
    final gorevler = _gorevler;
    if (gorevler == null) {
      if (_gorevHatasi) await _gorevleriOku();
      return;
    }
    final secilen = await gorevSeciciAc(context, gorevler);
    if (secilen == null || !mounted) return;
    setState(() {
      _gorev = secilen;
      if (_baslik.text.trim().isEmpty) _baslik.text = secilen.baslik;
      // The task's own priority is the start, until the person picks one.
      if (!_oncelikElle) _oncelik = switch (secilen.oncelik) { 'yuksek' => 'yuksek', 'dusuk' => 'dusuk', _ => 'normal' };
    });
  }

  /// The task is let go: its priority goes with it.
  void _gorevBirak() => setState(() {
        _gorev = null;
        if (!_oncelikElle) _oncelik = 'normal';
      });

  Future<void> _kaydet() async {
    if (!_form.currentState!.validate()) return;
    final nav = Navigator.of(context);
    final saat = _saat == null ? null : Saat(_saat!.hour, _saat!.minute).kisa;
    final baslik = _baslik.text.trim();
    final eski = widget.duzenle;
    if (eski != null) {
      await widget.viewModel.ogeDuzenle(
        eski,
        // The form has no project field: the value the row has is kept.
        OgeDuzenle(baslik: baslik, saat: saat, tahminDk: _tahmin, sureDk: eski.sureDk, proje: eski.proje, oncelik: _oncelik),
      );
    } else {
      await widget.viewModel.ogeEkle(
        YeniOgeYaz(
          baslik: baslik,
          saat: saat,
          tahminDk: _tahmin,
          proje: _gorev?.proje,
          projeAdi: _gorev?.projeAdi,
          oncelik: _oncelikElle || _gorev == null ? _oncelik : null,
          gorevKimligi: _gorev?.kimlik,
          hatirlatici: _hatirlatici ? _taslak.govde() : null,
        ),
        tarih: _gun,
      );
    }
    nav.pop();
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        child: Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(_duzenleme ? 'Yapılacağı düzenle' : 'Yeni yapılacak', style: tema.textTheme.titleLarge),
              const SizedBox(height: 12),
              TextFormField(
                key: const ValueKey('yeni-baslik'),
                controller: _baslik,
                autofocus: !_duzenleme,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(labelText: 'Ne yapılacak?', hintText: 'örn. E-kampüsü kontrol et'),
                validator: yapilacakBasligiHatasi,
              ),
              const SizedBox(height: 4),
              if (!_duzenleme)
                ListTile(
                  key: const ValueKey('yeni-gun'),
                  contentPadding: EdgeInsets.zero,
                  minTileHeight: 48,
                  leading: const Icon(LucideIcons.calendar),
                  title: const Text('Gün'),
                  trailing: Text(DateFormat('d MMMM', 'tr').format(_gun), style: tema.textTheme.titleMedium),
                  onTap: _gunSec,
                ),
              ListTile(
                key: const ValueKey('yeni-saat'),
                contentPadding: EdgeInsets.zero,
                minTileHeight: 48,
                leading: const Icon(LucideIcons.clock),
                title: const Text('Saat (isteğe bağlı)'),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(_saatMetni, style: tema.textTheme.titleMedium),
                    if (_saat != null)
                      IconButton(
                        tooltip: 'Saati kaldır',
                        constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                        icon: const Icon(LucideIcons.x),
                        onPressed: () => setState(() => _saat = null),
                      ),
                  ],
                ),
                onTap: _saatSec,
              ),
              const SizedBox(height: 4),
              Text('Süre tahmini', style: tema.textTheme.labelLarge),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final dk in tahminSecenekleri)
                    ChoiceChip(
                      key: ValueKey('tahmin-$dk'),
                      label: Text(sureMetni(dk)),
                      selected: _tahmin == dk,
                      onSelected: (s) => setState(() => _tahminAlani.text = s ? '$dk' : ''),
                    ),
                ],
              ),
              TextFormField(
                key: const ValueKey('yeni-tahmin'),
                controller: _tahminAlani,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'ya da elle (dakika)', hintText: 'örn. 45'),
                validator: tahminHatasi,
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 12),
              Text('Öncelik', style: tema.textTheme.labelLarge),
              const SizedBox(height: 6),
              SegmentedButton<String>(
                key: const ValueKey('yeni-oncelik'),
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: 'yuksek', label: Text('Yüksek')),
                  ButtonSegment(value: 'normal', label: Text('Normal')),
                  ButtonSegment(value: 'dusuk', label: Text('Düşük')),
                ],
                selected: {_oncelik},
                onSelectionChanged: (s) => setState(() {
                  _oncelik = s.first;
                  _oncelikElle = true;
                }),
              ),
              const SizedBox(height: 12),
              if (_duzenleme && widget.duzenle!.gorevKimligi != null)
                ListTile(
                  key: const ValueKey('yeni-bagli-gorev'),
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(LucideIcons.link),
                  title: const Text('Bağlı görev'),
                  subtitle: Text(widget.duzenle!.gorevKimligi!),
                )
              else if (!_duzenleme)
                _GorevAlani(
                  yukleniyor: _gorevler == null && !_gorevHatasi,
                  hata: _gorevHatasi,
                  secili: _gorev,
                  onTap: _gorevSec,
                  onBirak: _gorevBirak,
                ),
              if (!_duzenleme) ...[
                SwitchListTile(
                  key: const ValueKey('yeni-hatirlatici'),
                  contentPadding: EdgeInsets.zero,
                  secondary: const Icon(LucideIcons.bell),
                  title: const Text('Hatırlatıcı ekle'),
                  value: _hatirlatici,
                  onChanged: (v) => setState(() => _hatirlatici = v),
                ),
                if (_hatirlatici)
                  HatirlaticiAlanlari(taslak: _taslak, varsayilanSaat: _saat == null ? null : _saatMetni, onDegisti: (t) => setState(() => _taslak = t)),
              ],
              const SizedBox(height: 16),
              FilledButton(key: const ValueKey('yeni-ekle'), onPressed: _kaydet, child: Text(_duzenleme ? 'Kaydet' : 'Ekle')),
            ],
          ),
        ),
      ),
    );
  }
}

/// "Göreve bağla": opens the searchable list of open tasks; says so when they cannot be read.
class _GorevAlani extends StatelessWidget {
  const _GorevAlani({required this.yukleniyor, required this.hata, required this.secili, required this.onTap, required this.onBirak});

  final bool yukleniyor;
  final bool hata;
  final AcikGorev? secili;
  final VoidCallback onTap;
  final VoidCallback onBirak;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final g = secili;
    final metin = hata ? 'Görevler şu an okunamadı' : (yukleniyor ? 'Görevler okunuyor…' : g?.baslik ?? 'Görev seç');
    return InkWell(
      key: const ValueKey('yeni-gorev'),
      borderRadius: BorderRadius.circular(6),
      onTap: yukleniyor ? null : onTap,
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: 'Göreve bağla',
          helperText: g == null ? null : 'Yapılınca görev de biter',
          suffixIcon: g == null
              ? Icon(hata ? LucideIcons.refreshCw : LucideIcons.chevronDown, size: 18)
              : IconButton(tooltip: 'Bağı kaldır', icon: const Icon(LucideIcons.x, size: 18), onPressed: onBirak),
        ),
        child: Text(
          metin,
          key: hata ? const ValueKey('yeni-gorev-hata') : null,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: g == null || hata ? tema.textTheme.bodyLarge?.copyWith(color: tema.colorScheme.onSurfaceVariant) : tema.textTheme.bodyLarge,
        ),
      ),
    );
  }
}
