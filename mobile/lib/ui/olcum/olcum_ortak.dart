/// What the workout and weight screens share (K-0048): loading, errors and the small repeated parts.
library;

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

import '../../data/repositories/kilo_repository.dart';
import '../../data/repositories/spor_repository.dart';
import '../../utils/aliskanlik_gunu.dart';
import '../../utils/metin.dart';
import '../../utils/olcum_metinleri.dart';
import '../core/hata_metni.dart';
import '../core/widgets.dart';

/// Instead of "Henüz … yok" while the phone has never read the server's records: they may well be there.
const olcumBilinmiyor = 'Kayıtların henüz telefona alınamadı; bağlantı gelince görünür.';

/// A message for a failed write of these screens: the server's own sentence where it gives one.
String olcumHataMetni(Object hata) {
  if (hata is SporHatasi) return hata.mesaj;
  if (hata is KiloHatasi) return hata.mesaj;
  if (hata is DioException) {
    if (hata.response == null) return 'Bağlantı yok: bu değişiklik sunucuya yazılır. Bağlantı gelince tekrar dene.';
    final veri = hata.response?.data;
    if (hata.response?.statusCode == 409 && veri is Map && veri['detail'] is String) return veri['detail'] as String;
  }
  return hataMetni(hata);
}

/// Loads a screen's data and reloads it from the phone when what it listens to changes.
abstract class OlcumViewModel<T> extends ChangeNotifier {
  OlcumViewModel(this._dinlenenler) {
    for (final d in _dinlenenler) {
      d.addListener(yerelYukle);
    }
  }

  final List<Listenable> _dinlenenler;
  T? veri;
  String? hata;
  bool yukleniyor = true;
  bool _atildi = false;

  /// From the server, or from the phone without a connection.
  @protected
  Future<T> getir();

  /// From the phone only.
  @protected
  Future<T> yerelOku() => getir();

  Future<void> yukle() async {
    yukleniyor = true;
    haberVer();
    try {
      veri = await getir();
      hata = null;
    } catch (e) {
      hata = e is SporHatasi ? e.mesaj : hataMetni(e, islem: 'Yüklenemedi');
    }
    yukleniyor = false;
    haberVer();
  }

  Future<void> yerelYukle() async {
    // The first load has not finished: it reads what changed itself.
    if (veri == null) return;
    try {
      veri = await yerelOku();
      haberVer();
    } catch (_) {
      // What is on the screen stays.
    }
  }

  @protected
  void haberVer() {
    if (!_atildi) notifyListeners();
  }

  /// Runs a write; the message of its failure, or null.
  Future<String?> dene(Future<void> Function() islem) async {
    try {
      await islem();
      return null;
    } catch (e) {
      return olcumHataMetni(e);
    }
  }

  @override
  void dispose() {
    _atildi = true;
    for (final d in _dinlenenler) {
      d.removeListener(yerelYukle);
    }
    super.dispose();
  }
}

/// A short message at the bottom; [geriAl] adds "Geri al".
void kisaMesaj(ScaffoldMessengerState mesaj, String metin, {VoidCallback? geriAl}) {
  mesaj
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(metin),
      action: geriAl == null ? null : SnackBarAction(label: 'Geri al', onPressed: geriAl),
    ));
}

/// The loading, failed and loaded states of a screen's body.
class OlcumGovdesi<T> extends StatelessWidget {
  const OlcumGovdesi({super.key, required this.viewModel, required this.govde});

  final OlcumViewModel<T> viewModel;
  final List<Widget> Function(BuildContext context, T veri) govde;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: viewModel,
        builder: (context, _) {
          final veri = viewModel.veri;
          if (veri == null) {
            if (viewModel.yukleniyor) return const YuklemeIskeleti();
            return BosDurum(metin: viewModel.hata ?? 'Alınamadı.', dugme: 'Tekrar dene', onPressed: viewModel.yukle);
          }
          return RefreshIndicator(
            onRefresh: viewModel.yukle,
            child: OrtaGenislik(
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.manual,
                children: [
                  if (viewModel.hata != null) HataNotu(viewModel.hata!),
                  ...govde(context, veri),
                ],
              ),
            ),
          );
        },
      );
}

/// A panel: a small uppercase heading over its content, like the web's `.kd-panel`.
class Bolum extends StatelessWidget {
  const Bolum({super.key, this.baslik, required this.children});

  final String? baslik;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: kartAraligi),
      child: Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (baslik != null) ...[
                Semantics(
                  header: true,
                  child: Text(
                    trBuyuk(baslik!),
                    style: tema.textTheme.labelMedium?.copyWith(color: tema.colorScheme.onSurfaceVariant, letterSpacing: 0.8),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              ...children,
            ],
          ),
        ),
      ),
    );
  }
}

/// A grey line of explanation.
class Soluk extends StatelessWidget {
  const Soluk(this.metin, {super.key});

  final String metin;

  @override
  Widget build(BuildContext context) =>
      Text(metin, style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant));
}

class HataNotu extends StatelessWidget {
  const HataNotu(this.metin, {super.key});

  final String metin;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Semantics(liveRegion: true, child: Text(metin, style: TextStyle(color: Theme.of(context).colorScheme.error))),
      );
}

/// Says that what is shown is the last answer the phone kept.
class CevrimdisiNotu extends StatelessWidget {
  const CevrimdisiNotu({super.key, this.okunma});

  final DateTime? okunma;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Soluk(okunma == null
            ? 'Çevrimdışı: telefonda kalan kayıtlar gösteriliyor.'
            : 'Çevrimdışı: ${okunmaMetni(okunma!)} tarihinde alınan kayıt gösteriliyor.'),
      );
}

/// The numbers over a chart: a name above each value, wrapping on a narrow screen.
class Sayilar extends StatelessWidget {
  const Sayilar(this.sayilar, {super.key});

  final List<(String, String)> sayilar;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Wrap(
      spacing: 24,
      runSpacing: 12,
      children: [
        for (final (ad, deger) in sayilar)
          MergeSemantics(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(ad, style: tema.textTheme.bodySmall?.copyWith(color: tema.colorScheme.onSurfaceVariant)),
                Text(deger, style: tema.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
              ],
            ),
          ),
      ],
    );
  }
}

/// "1 ay / 3 ay / 6 ay / 1 yıl"; chips, so large text wraps instead of overflowing.
class AralikSecici extends StatelessWidget {
  const AralikSecici({super.key, required this.secili, required this.onSecildi});

  final String secili;
  final ValueChanged<String> onSecildi;

  static const araliklar = {'1a': '1 ay', '3a': '3 ay', '6a': '6 ay', '1y': '1 yıl'};

  @override
  Widget build(BuildContext context) => Wrap(
        spacing: 8,
        children: [
          for (final e in araliklar.entries)
            ChoiceChip(
              key: ValueKey('aralik-${e.key}'),
              label: Text(e.value),
              selected: secili == e.key,
              materialTapTargetSize: MaterialTapTargetSize.padded,
              onSelected: (_) => onSecildi(e.key),
            ),
        ],
      );
}

/// A question with a destructive answer; true when it was confirmed.
Future<bool> silSorusu(BuildContext context, {required String baslik, required String metin, String dugme = 'Sil'}) async {
  final onay = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(baslik),
      content: Text(metin),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Vazgeç')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: Theme.of(context).colorScheme.error),
          onPressed: () => Navigator.pop(context, true),
          child: Text(dugme),
        ),
      ],
    ),
  );
  return onay == true;
}

/// Asks for one line of text ("Gün ekle"); null when given up.
Future<String?> metinSorusu(
  BuildContext context, {
  required String baslik,
  required String etiket,
  required String dugme,
  String ilk = '',
  int enCok = 60,
}) =>
    showDialog<String>(
      context: context,
      builder: (context) => _MetinSorusu(baslik: baslik, etiket: etiket, dugme: dugme, ilk: ilk, enCok: enCok),
    );

class _MetinSorusu extends StatefulWidget {
  const _MetinSorusu({required this.baslik, required this.etiket, required this.dugme, required this.ilk, required this.enCok});

  final String baslik;
  final String etiket;
  final String dugme;
  final String ilk;
  final int enCok;

  @override
  State<_MetinSorusu> createState() => _MetinSorusuState();
}

class _MetinSorusuState extends State<_MetinSorusu> {
  late final _metin = TextEditingController(text: widget.ilk);

  @override
  void dispose() {
    _metin.dispose();
    super.dispose();
  }

  void _tamam() {
    final metin = _metin.text.trim();
    if (metin.isNotEmpty) Navigator.pop(context, metin);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        scrollable: true,
        title: Text(widget.baslik),
        content: TextField(
          controller: _metin,
          autofocus: true,
          maxLength: widget.enCok,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(labelText: widget.etiket),
          onSubmitted: (_) => _tamam(),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Vazgeç')),
          FilledButton(onPressed: _tamam, child: Text(widget.dugme)),
        ],
      );
}

/// "82,5" or "82.5" as a number; null when it is not one.
double? sayiOku(String metin) {
  final temiz = metin.trim().replaceAll(',', '.');
  return RegExp(r'^\d+(\.\d+)?$').hasMatch(temiz) ? double.parse(temiz) : null;
}

/// Picks a day up to [bugun]; date-only UTC, like every workout and weight day.
Future<DateTime?> gunSec(BuildContext context, {required DateTime ilk, required DateTime bugun}) async {
  DateTime yerel(DateTime g) => DateTime(g.year, g.month, g.day);
  final secilen = await showDatePicker(
    context: context,
    initialDate: yerel(ilk.isAfter(bugun) ? bugun : ilk),
    firstDate: DateTime(2000),
    lastDate: yerel(bugun),
  );
  return secilen == null ? null : yalnizGun(secilen);
}

/// A field that opens a picker when tapped.
class SecimAlani extends StatelessWidget {
  const SecimAlani({super.key, required this.etiket, required this.deger, required this.onTap, this.ikon});

  final String etiket;
  final String deger;
  final VoidCallback onTap;
  final IconData? ikon;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: InputDecorator(
            decoration: InputDecoration(labelText: etiket, suffixIcon: ikon == null ? null : Icon(ikon, size: 20)),
            child: Text(deger),
          ),
        ),
      );
}
