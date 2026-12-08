import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../data/models/beyin.dart';
import '../../data/models/gun_gorunum.dart';
import '../../data/models/hatirlatici.dart';
import '../../data/repositories/beyin_repository.dart';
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
  late String? _proje = widget.duzenle?.proje;
  String? _gorev;
  var _hatirlatici = false;
  var _taslak = const HatirlaticiTaslagi();
  List<ProjeOzet> _projeler = const [];
  List<ProjeGorev> _gorevler = const [];
  var _gorevlerYukleniyor = false;
  String? _gorevHatasi;

  bool get _duzenleme => widget.duzenle != null;

  static TimeOfDay? _saatCoz(String? metin) {
    final s = metin == null ? null : Saat.coz(metin);
    return s == null ? null : TimeOfDay(hour: s.saat, minute: s.dakika);
  }

  @override
  void initState() {
    super.initState();
    // The projects the phone knows (the capture picker's list); offline too.
    context.read<BeyinRepository>().yerelProjeler().then((p) {
      if (mounted) setState(() => _projeler = p);
    });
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

  /// The open tasks of the project, to tie the to-do to one (the project page's list; needs the network).
  Future<void> _projeSecildi(String? proje) async {
    setState(() {
      _proje = proje;
      _gorev = null;
      _gorevler = const [];
      _gorevHatasi = null;
      _gorevlerYukleniyor = proje != null;
    });
    if (proje == null) return;
    try {
      final detay = await context.read<BeyinRepository>().proje(proje);
      if (!mounted || _proje != proje) return;
      setState(() {
        _gorevler = detay.acikGorevler;
        _gorevlerYukleniyor = false;
      });
    } on DioException {
      if (!mounted || _proje != proje) return;
      setState(() {
        _gorevlerYukleniyor = false;
        _gorevHatasi = 'Görevler alınamadı (bağlantı gerek).';
      });
    }
  }

  void _gorevSecildi(String? kimlik) {
    setState(() {
      _gorev = kimlik;
      final g = _gorevler.where((x) => x.kimlik == kimlik).firstOrNull;
      if (g == null) return;
      if (_baslik.text.trim().isEmpty) _baslik.text = g.baslik;
      // The task's own priority is the start, until the person picks one.
      if (!_oncelikElle) _oncelik = switch (g.oncelik) { 'yuksek' => 'yuksek', 'dusuk' => 'dusuk', _ => 'normal' };
    });
  }

  Future<void> _kaydet() async {
    if (!_form.currentState!.validate()) return;
    final nav = Navigator.of(context);
    final saat = _saat == null ? null : Saat(_saat!.hour, _saat!.minute).kisa;
    final baslik = _baslik.text.trim();
    final eski = widget.duzenle;
    if (eski != null) {
      await widget.viewModel.ogeDuzenle(
        eski,
        OgeDuzenle(baslik: baslik, saat: saat, tahminDk: _tahmin, sureDk: eski.sureDk, proje: _proje, oncelik: _oncelik),
      );
    } else {
      await widget.viewModel.ogeEkle(
        YeniOgeYaz(
          baslik: baslik,
          saat: saat,
          tahminDk: _tahmin,
          proje: _proje,
          oncelik: _oncelikElle || _gorev == null ? _oncelik : null,
          gorevKimligi: _gorev,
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
              if (!_duzenleme) ...[
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(color: tema.colorScheme.primary.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(8)),
                  child: Row(
                    children: [
                      Icon(LucideIcons.sparkles, size: 16, color: tema.colorScheme.primary),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'İstersen Asistan\'a söyle: "cuma 10\'da diş randevusu, bir gün önce hatırlat"',
                          style: tema.textTheme.bodySmall?.copyWith(color: tema.colorScheme.primary),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
              ],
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
                DropdownButtonFormField<String?>(
                  key: const ValueKey('yeni-proje'),
                  initialValue: _proje,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Proje'),
                  items: [
                    const DropdownMenuItem(value: null, child: Text('Yok')),
                    for (final p in _projeler) DropdownMenuItem(value: p.kimlik, child: Text(p.baslik, overflow: TextOverflow.ellipsis)),
                  ],
                  onChanged: _projeSecildi,
                )
              else
                DropdownButtonFormField<String?>(
                  key: const ValueKey('yeni-proje'),
                  initialValue: _projeler.any((p) => p.kimlik == _proje) ? _proje : null,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Proje'),
                  items: [
                    const DropdownMenuItem(value: null, child: Text('Yok')),
                    for (final p in _projeler) DropdownMenuItem(value: p.kimlik, child: Text(p.baslik, overflow: TextOverflow.ellipsis)),
                  ],
                  onChanged: (v) => setState(() => _proje = v),
                ),
              if (!_duzenleme && _proje != null) ...[
                const SizedBox(height: 8),
                if (_gorevlerYukleniyor)
                  const Padding(padding: EdgeInsets.symmetric(vertical: 8), child: LinearProgressIndicator())
                else if (_gorevHatasi != null)
                  Text(_gorevHatasi!, key: const ValueKey('yeni-gorev-hata'), style: TextStyle(color: tema.colorScheme.error))
                else
                  DropdownButtonFormField<String?>(
                    key: const ValueKey('yeni-gorev'),
                    initialValue: _gorev,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Göreve bağla', helperText: 'Yapılınca görev de biter'),
                    items: [
                      const DropdownMenuItem(value: null, child: Text('Bağlama')),
                      for (final g in _gorevler) DropdownMenuItem(value: g.kimlik, child: Text(g.baslik, overflow: TextOverflow.ellipsis)),
                    ],
                    onChanged: _gorevSecildi,
                  ),
              ],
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
