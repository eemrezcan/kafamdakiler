import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:intl/intl.dart';

import '../../data/models/gun_gorunum.dart';
import '../core/renkler.dart';
import '../bugun/sayi_giris_dialog.dart';
import 'gun_view_model.dart';
import 'hatirlatici_alanlari.dart';
import 'yapilacak_formu.dart';
import 'yapilacak_satiri.dart';

/// The sheet of one row (K-0024, K-0040): add or change its reminder, carry it to tomorrow, edit or delete a to-do, pull a late task to
/// the day, enter the real time, see its estimate. [yazabilir] false (the Asistan account) leaves only the information.
///
/// Every action is kept on the phone at once ([GunViewModel]) and the sheet closes.
Future<void> ogeAc(BuildContext context, {required GunViewModel viewModel, required Yapilacak oge, required bool yazabilir}) {
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (sheetContext) => _OgeSayfasi(viewModel: viewModel, oge: oge, yazabilir: yazabilir, kok: context),
  );
}

class _OgeSayfasi extends StatefulWidget {
  const _OgeSayfasi({required this.viewModel, required this.oge, required this.yazabilir, required this.kok});

  final GunViewModel viewModel;
  final Yapilacak oge;
  final bool yazabilir;
  final BuildContext kok;

  @override
  State<_OgeSayfasi> createState() => _OgeSayfasiState();
}

class _OgeSayfasiState extends State<_OgeSayfasi> {
  late bool _hatirlaticiAcik = widget.oge.hatirlatici != null;
  late HatirlaticiTaslagi _taslak = HatirlaticiTaslagi.ozetten(widget.oge.hatirlatici);
  final _bolum = GlobalKey();

  Yapilacak get _oge => widget.oge;
  GunViewModel get _vm => widget.viewModel;

  /// A row with a bag-less reminder is edited in the reminder's own form; a plan item or task carries its reminder here.
  bool get _bagsizHatirlatici => _oge.tur == YapilacakTuru.hatirlatici;
  bool get _hatirlaticiKurulabilir => widget.yazabilir && !_oge.yerel && _oge.tur != YapilacakTuru.etkinlik && !_bagsizHatirlatici;
  bool get _devredilebilir => widget.yazabilir && !_oge.yerel && _oge.tur != YapilacakTuru.etkinlik && !_oge.yapildi;
  bool get _duzenlenebilir => widget.yazabilir && !_oge.yerel && _oge.yapilacakMi;

  /// A task row (a late one, say) becomes a to-do of the shown day.
  bool get _cekilebilir => widget.yazabilir && !_oge.yerel && _oge.tur == YapilacakTuru.gorev && !_oge.yapildi;
  bool get _sureGirilebilir => widget.yazabilir && !_oge.yerel && _oge.yapilacakMi;

  Future<void> _kaydet() async {
    final nav = Navigator.of(context);
    if (_hatirlaticiAcik) {
      await _vm.hatirlaticiYaz(_oge, _taslak.govde());
    } else if (_oge.hatirlatici != null) {
      await _vm.hatirlaticiSil(_oge);
    }
    nav.pop();
  }

  Future<void> _devret() async {
    final nav = Navigator.of(context);
    await _vm.yarinaDevret([_oge]);
    nav.pop();
  }

  Future<void> _duzenle() async {
    final nav = Navigator.of(context);
    final kok = widget.kok;
    nav.pop();
    if (!kok.mounted) return;
    await yapilacakFormuAc(kok, viewModel: _vm, tarih: _vm.tarih, bugun: _vm.bugun, duzenle: _oge);
  }

  Future<void> _sil() async {
    final onay = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Silinsin mi?'),
        content: Text('"${_oge.baslik}" ve ona bağlı hatırlatıcılar silinir.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Vazgeç')),
          FilledButton(key: const ValueKey('oge-sil-onay'), onPressed: () => Navigator.pop(context, true), child: const Text('Sil')),
        ],
      ),
    );
    if (onay != true || !mounted) return;
    final nav = Navigator.of(context);
    await _vm.ogeSil(_oge);
    nav.pop();
  }

  Future<void> _bugunCek() async {
    final nav = Navigator.of(context);
    await _vm.bugunCek(_oge);
    nav.pop();
  }

  /// The real time of a to-do: a number of minutes, kept with the to-do.
  Future<void> _sureGir() async {
    final yeni = await sayiGirisDialogu(context, baslik: 'Gerçek süre', mevcut: (_oge.sureDk ?? _oge.tahminDk ?? 0).toDouble(), birim: 'dk');
    if (yeni == null || !mounted) return;
    final dk = yeni.round();
    if (dk < 1 || dk > 1440) return;
    final nav = Navigator.of(context);
    await _vm.ogeDuzenle(_oge, OgeDuzenle(baslik: _oge.baslik, saat: _oge.saat, tahminDk: _oge.tahminDk, sureDk: dk, proje: _oge.proje, oncelik: _oge.oncelik));
    nav.pop();
  }

  void _hatirlaticiDuzenle() {
    final router = GoRouter.of(widget.kok);
    final id = _oge.hatirlaticiId;
    Navigator.pop(context);
    if (id != null) router.push('/hatirlatici/$id/duzenle');
  }

  void _hatirlaticiBolumuneGit() {
    setState(() => _hatirlaticiAcik = true);
    final c = _bolum.currentContext;
    if (c != null) Scrollable.ensureVisible(c, duration: const Duration(milliseconds: 200));
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final soluk = tema.colorScheme.onSurfaceVariant;
    final alt = [
      DateFormat('d MMMM', 'tr').format(_vm.tarih),
      if (_oge.tahminDk != null) 'tahmin ${sureMetni(_oge.tahminDk!)}',
      if (_oge.sureDk != null && _oge.yapilacakMi) 'gerçek ${sureMetni(_oge.sureDk!)}',
      if (_oge.oncelik != null && _oge.yapilacakMi) 'öncelik ${oncelikAdi(_oge.oncelik).toLowerCase()}',
      if (_oge.projeGorunen != null) _oge.projeGorunen!,
    ].join(' · ');
    // What the line above does not say: the event's hours, the place, lateness, the repeat.
    final ek = yapilacakAyrintilari(_oge, ozet: false);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(_oge.baslik, style: tema.textTheme.titleLarge),
            const SizedBox(height: 2),
            Text(alt, style: tema.textTheme.bodyMedium?.copyWith(color: soluk)),
            if (ek.isNotEmpty) Text(ek.map((p) => p.metin).join(' · '), style: tema.textTheme.bodySmall?.copyWith(color: soluk)),
            if (_oge.tur == YapilacakTuru.etkinlik)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text('Takvim etkinliği: buradan yalnız görülür.', style: tema.textTheme.bodyMedium?.copyWith(color: soluk)),
              ),
            if (_oge.yerel)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text('Henüz gönderilmedi; bağlantı gelince gönderilecek.', style: tema.textTheme.bodyMedium?.copyWith(color: soluk)),
              ),
            const SizedBox(height: 12),
            _EylemIzgarasi(
              eylemler: [
                if (_hatirlaticiKurulabilir) _Eylem(anahtar: 'oge-hatirlatici', ikon: LucideIcons.bell, ad: 'Hatırlatıcı', onTap: _hatirlaticiBolumuneGit),
                if (_devredilebilir) _Eylem(anahtar: 'oge-devret', ikon: LucideIcons.arrowRight, ad: 'Yarına devret', onTap: _devret),
                if (_cekilebilir) _Eylem(anahtar: 'oge-bugune-cek', ikon: LucideIcons.calendarPlus, ad: 'Bugüne çek', onTap: _bugunCek),
                if (_duzenlenebilir) _Eylem(anahtar: 'oge-duzenle', ikon: LucideIcons.pencil, ad: 'Düzenle', onTap: _duzenle),
                if (_sureGirilebilir) _Eylem(anahtar: 'oge-sure', ikon: LucideIcons.timer, ad: 'Gerçek süre', onTap: _sureGir),
                if (_duzenlenebilir) _Eylem(anahtar: 'oge-sil', ikon: LucideIcons.trash2, ad: 'Sil', onTap: _sil),
              ],
            ),
            if (_bagsizHatirlatici && widget.yazabilir && _oge.hatirlaticiId != null)
              OutlinedButton.icon(
                key: const ValueKey('oge-hatirlatici-duzenle'),
                onPressed: _hatirlaticiDuzenle,
                icon: const Icon(LucideIcons.pencil),
                label: const Text('Hatırlatıcıyı düzenle'),
              ),
            if (_hatirlaticiKurulabilir) ...[
              const Divider(),
              SwitchListTile(
                key: _bolum,
                contentPadding: EdgeInsets.zero,
                title: const Text('Hatırlatıcı'),
                value: _hatirlaticiAcik,
                onChanged: (v) => setState(() => _hatirlaticiAcik = v),
              ),
              if (_hatirlaticiAcik)
                HatirlaticiAlanlari(taslak: _taslak, varsayilanSaat: _oge.saat, onDegisti: (t) => setState(() => _taslak = t)),
              const SizedBox(height: 12),
              FilledButton(key: const ValueKey('oge-kaydet'), onPressed: _kaydet, child: const Text('Kaydet')),
            ],
          ],
        ),
      ),
    );
  }
}

/// The actions in even columns: three across (four of them as two by two), so none is left alone on a line at phone widths.
class _EylemIzgarasi extends StatelessWidget {
  const _EylemIzgarasi({required this.eylemler});

  final List<Widget> eylemler;

  @override
  Widget build(BuildContext context) {
    final sutun = eylemler.length == 4 ? 2 : 3;
    return LayoutBuilder(
      builder: (context, kisit) => Wrap(
        children: [for (final e in eylemler) SizedBox(width: (kisit.maxWidth / sutun).floorToDouble(), child: e)],
      ),
    );
  }
}

class _Eylem extends StatelessWidget {
  const _Eylem({required this.anahtar, required this.ikon, required this.ad, required this.onTap});

  final String anahtar;
  final IconData ikon;
  final String ad;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return InkWell(
      key: ValueKey(anahtar),
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 72),
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(color: tema.colorScheme.primary.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(10)),
                child: Icon(ikon, size: 20, color: tema.colorScheme.primary),
              ),
              const SizedBox(height: 4),
              Text(ad, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: tema.textTheme.labelSmall),
            ],
          ),
        ),
      ),
    );
  }
}
