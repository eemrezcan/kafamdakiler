import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/models/eylem.dart';
import '../../utils/hatirlatici_hesap.dart';
import '../../utils/oneri_duzeltme.dart';
import 'oneri_view_model.dart';

// The suggestion cards of Yakala and Bildirimler, with the words of the web's `_OneriKarti`, `_Kurulamadi` and `_Kuruldu`.

/// "31 Eki 2026 12:00", Istanbul time, as the web writes it.
String zamanYazisi(DateTime an) => '${DateFormat('d MMM yyyy', 'tr').format(istanbulGunu(an))} ${istanbulSaati(an).kisa}';

/// Enough of a capture's text to know which one it was.
const _kaynakMetniEnUzun = 120;

/// Where a suggestion came from: the capture it was drawn from, or the name of the source. [yakalamaOkuyabilir] is the
/// `yakalama.oku` permission; without it the server does not send the capture's text.
String kaynakMetni(Eylem e, {bool yakalamaOkuyabilir = true}) {
  if (e.kaynak != 'yakala') {
    return const {'kullanici': 'Sen', 'ses': 'Ses', 'brifing': 'Brifing', 'mail': 'Mail', 'gmail': 'Gmail'}[e.kaynak] ?? e.kaynak;
  }
  final metin = e.yakalamaMetni;
  if (metin == null) return e.yakalamaId == null || !yakalamaOkuyabilir ? 'Yakalama' : 'Yakalanan fotoğraf';
  return metin.length <= _kaynakMetniEnUzun ? '«$metin»' : '«${metin.substring(0, _kaynakMetniEnUzun).trimRight()}…»';
}

final _mailDeseni = RegExp(r'^https://mail\.google\.com/mail/u/0/#inbox/[A-Za-z0-9]{1,64}$');

/// The link to the mail a suggestion came from: the last line of its reason, only when it is exactly that.
Uri? mailBaglantisi(Eylem e) {
  final son = (e.gerekce ?? '').split('\n').last.trim();
  return _mailDeseni.hasMatch(son) ? Uri.parse(son) : null;
}

/// Says how a decision went; a set up one offers "Geri al".
void oneriIletisiGoster(ScaffoldMessengerState mesaj, OneriViewModel viewModel, OneriSonucu? sonuc) {
  if (sonuc == null || !mesaj.mounted) return;
  final geriAl = sonuc.geriAl;
  mesaj
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(sonuc.ileti),
      duration: Duration(seconds: geriAl == null ? 4 : 8),
      persist: false,
      action: geriAl == null
          ? null
          : SnackBarAction(label: 'Geri al', onPressed: () async => oneriIletisiGoster(mesaj, viewModel, await viewModel.geriAl(geriAl))),
    ));
}

IconData _simge(String tur) => switch (tur) {
      'hatirlatici-kur' => LucideIcons.bell,
      'plan-ekle' => LucideIcons.listTodo,
      'gorev-ekle' || 'gorev-kapat' => LucideIcons.check,
      'takvim-ekle' => LucideIcons.calendarPlus,
      'takvim-tasi' => LucideIcons.calendar,
      _ => LucideIcons.sparkles,
    };

const _dugmeBoyu = Size(48, 48);

/// A button whose spoken name says which suggestion it decides.
Widget _adli(String ad, VoidCallback? onTap, Widget dugme) =>
    Semantics(label: ad, button: true, enabled: onTap != null, excludeSemantics: true, onTap: onTap, child: dugme);

class _Cerceve extends StatelessWidget {
  const _Cerceve({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
        decoration: BoxDecoration(
          border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
      );
}

/// One waiting suggestion (K-0044/m02): what it is, where it came from, Düzelt, Kur and Yoksay.
class OneriKarti extends StatefulWidget {
  const OneriKarti({super.key, required this.viewModel, required this.eylem, this.kaynak});

  final OneriViewModel viewModel;
  final Eylem eylem;

  /// Null on the capture's own row.
  final String? kaynak;

  @override
  State<OneriKarti> createState() => _OneriKartiState();
}

class _OneriKartiState extends State<OneriKarti> {
  late bool _duzelt;
  late final TextEditingController _baslik;
  late String _gun;
  late String _saat;

  /// The refused correction the fields already hold.
  DuzeltmeDenemesi? _dolan;

  @override
  void initState() {
    super.initState();
    final alanlar = oneriAlanlari(widget.eylem);
    final deneme = _dolan = widget.viewModel.deneme(widget.eylem.id);
    _duzelt = deneme != null;
    _baslik = TextEditingController(text: deneme?.baslik ?? alanlar.baslik ?? '');
    _gun = deneme?.gun ?? alanlar.gun ?? '';
    _saat = deneme?.saat ?? alanlar.saat ?? '';
  }

  // The refusal can arrive after the card is already back (another write went through in the same send).
  @override
  void didUpdateWidget(OneriKarti eski) {
    super.didUpdateWidget(eski);
    final deneme = widget.viewModel.deneme(widget.eylem.id);
    if (deneme == null || deneme == _dolan) return;
    _dolan = deneme;
    _duzelt = true;
    _baslik.text = deneme.baslik ?? _baslik.text;
    _gun = deneme.gun ?? _gun;
    _saat = deneme.saat ?? _saat;
  }

  @override
  void dispose() {
    _baslik.dispose();
    super.dispose();
  }

  Future<void> _kur() async {
    final alanlar = oneriAlanlari(widget.eylem);
    final mesaj = ScaffoldMessenger.of(context);
    final vm = widget.viewModel;
    // Untouched fields are no correction.
    final duzeltme = _duzelt
        ? (
            baslik: alanlar.baslik == null ? null : _baslik.text,
            gun: alanlar.gun == null ? null : _gun,
            saat: alanlar.saat == null ? null : _saat,
          )
        : null;
    oneriIletisiGoster(mesaj, vm, await vm.kur(widget.eylem, duzeltme: duzeltme));
  }

  Future<void> _yoksay({bool birDahaOnerme = false}) async {
    final mesaj = ScaffoldMessenger.of(context);
    final vm = widget.viewModel;
    oneriIletisiGoster(mesaj, vm, await vm.yoksay(widget.eylem, birDahaOnerme: birDahaOnerme));
  }

  Future<void> _birDahaSor() async {
    final onay = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: const Text('Bir daha önerilmesin mi?'),
        content: Text(
            'Bu öneri yoksayılır ve “${widget.eylem.turAdi}” türünde yeni öneri gelmez. Yönetim sayfasından geri açılır.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Vazgeç')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Bir daha önerme')),
        ],
      ),
    );
    if (onay == true && mounted) await _yoksay(birDahaOnerme: true);
  }

  Future<void> _gunSec() async {
    final simdiki = DateTime.tryParse(_gun) ?? DateTime.now();
    final secilen = await showDatePicker(
      context: context,
      initialDate: simdiki,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100, 12, 31),
    );
    if (secilen != null && mounted) setState(() => _gun = DateFormat('yyyy-MM-dd').format(secilen));
  }

  Future<void> _saatSec() async {
    final parcalar = _saat.split(':');
    final secilen = await showTimePicker(
      context: context,
      initialTime: parcalar.length == 2
          ? TimeOfDay(hour: int.tryParse(parcalar[0]) ?? 9, minute: int.tryParse(parcalar[1]) ?? 0)
          : const TimeOfDay(hour: 9, minute: 0),
      builder: (context, child) =>
          MediaQuery(data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true), child: child!),
    );
    if (secilen == null || !mounted) return;
    String iki(int s) => s.toString().padLeft(2, '0');
    setState(() => _saat = '${iki(secilen.hour)}:${iki(secilen.minute)}');
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final soluk = tema.textTheme.bodySmall?.copyWith(color: tema.colorScheme.onSurfaceVariant);
    final e = widget.eylem;
    final vm = widget.viewModel;
    final alanlar = oneriAlanlari(e);
    final baglanti = widget.kaynak == null ? null : mailBaglantisi(e);
    final bekle = vm.islemde(e.id);

    return _Cerceve(
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 2, right: 10),
              child: Icon(_simge(e.tur), size: 18, color: tema.colorScheme.primary, semanticLabel: e.turAdi),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(okunurMetin(e.ozet), style: tema.textTheme.bodyLarge),
                  if (widget.kaynak != null) Text(widget.kaynak!, style: soluk),
                  if (baglanti != null)
                    TextButton(
                      style: TextButton.styleFrom(minimumSize: _dugmeBoyu, padding: EdgeInsets.zero, alignment: Alignment.centerLeft),
                      onPressed: () => launchUrl(baglanti, mode: LaunchMode.externalApplication),
                      child: const Text('Mailde aç'),
                    ),
                  if (e.eminDegil) Text('Claude emin değil; kurmadan önce bak.', style: soluk),
                ],
              ),
            ),
            // Beside the title, not in the button row, where a phone's width would leave it alone on a line of its own.
            if (vm.onaylayabilir())
              PopupMenuButton<void>(
                key: ValueKey('oneri-diger-${e.id}'),
                tooltip: 'Diğer: ${okunurMetin(e.ozet)}',
                enabled: !bekle,
                icon: const Icon(LucideIcons.ellipsisVertical, size: 20),
                style: IconButton.styleFrom(minimumSize: _dugmeBoyu),
                itemBuilder: (_) => [PopupMenuItem(onTap: _birDahaSor, child: const Text('Bir daha önerme'))],
              ),
          ],
        ),
        if (vm.onaylayabilir()) ...[
          if (_duzelt) ...[
            const SizedBox(height: 8),
            if (alanlar.baslik != null)
              TextField(
                key: ValueKey('duzelt-baslik-${e.id}'),
                controller: _baslik,
                maxLength: 200,
                minLines: 1,
                maxLines: 3,
                textInputAction: TextInputAction.done,
                decoration: const InputDecoration(labelText: 'Başlık', counterText: ''),
              ),
            if (alanlar.gun != null) ...[
              const SizedBox(height: 8),
              _Secim(
                key: ValueKey('duzelt-gun-${e.id}'),
                ad: alanlar.gunEtiketi,
                deger: _gun.isEmpty ? '' : _gunYazisi(_gun),
                onSec: _gunSec,
                onTemizle: () => setState(() => _gun = ''),
              ),
            ],
            if (alanlar.saat != null) ...[
              const SizedBox(height: 8),
              _Secim(
                key: ValueKey('duzelt-saat-${e.id}'),
                ad: 'Saat',
                deger: _saat,
                onSec: _saatSec,
                onTemizle: () => setState(() => _saat = ''),
              ),
            ],
          ],
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (alanlar.varMi)
                _adli(
                  'Düzelt: ${okunurMetin(e.ozet)}',
                  () => setState(() => _duzelt = !_duzelt),
                  OutlinedButton(
                    key: ValueKey('oneri-duzelt-${e.id}'),
                    onPressed: () => setState(() => _duzelt = !_duzelt),
                    child: const Text('Düzelt'),
                  ),
                ),
              _adli(
                'Kur: ${okunurMetin(e.ozet)}',
                bekle ? null : _kur,
                FilledButton(key: ValueKey('oneri-kur-${e.id}'), onPressed: bekle ? null : _kur, child: const Text('Kur')),
              ),
              _adli(
                'Yoksay: ${okunurMetin(e.ozet)}',
                bekle ? null : _yoksay,
                OutlinedButton(
                  key: ValueKey('oneri-yoksay-${e.id}'),
                  onPressed: bekle ? null : _yoksay,
                  child: const Text('Yoksay'),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

String _gunYazisi(String gun) {
  final g = DateTime.tryParse(gun);
  return g == null ? gun : DateFormat('d MMMM yyyy', 'tr').format(g);
}

/// A day or a time of "Düzelt": a tap picks it, the cross empties it (the server then says whether it may be empty).
class _Secim extends StatelessWidget {
  const _Secim({super.key, required this.ad, required this.deger, required this.onSec, required this.onTemizle});

  final String ad;
  final String deger;
  final VoidCallback onSec;
  final VoidCallback onTemizle;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onSec,
      borderRadius: BorderRadius.circular(6),
      child: InputDecorator(
        isEmpty: deger.isEmpty,
        decoration: InputDecoration(
          labelText: ad,
          suffixIcon: deger.isEmpty
              ? null
              : IconButton(tooltip: '$ad alanını temizle', icon: const Icon(LucideIcons.x, size: 18), onPressed: onTemizle),
        ),
        child: Text(deger),
      ),
    );
  }
}

/// A suggestion that could not be set up (K-0044/m06): why, a second try where it is safe, and Yoksay.
class KurulamayanKarti extends StatelessWidget {
  const KurulamayanKarti({super.key, required this.viewModel, required this.eylem, this.kaynak});

  final OneriViewModel viewModel;
  final Eylem eylem;
  final String? kaynak;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final soluk = tema.colorScheme.onSurfaceVariant;
    // The tried payload, so a correction made before it failed shows.
    final metin = kurulanMetni(eylem);
    final bekle = viewModel.islemde(eylem.id);

    Future<void> yap(Future<OneriSonucu?> Function() karar) async {
      final mesaj = ScaffoldMessenger.of(context);
      oneriIletisiGoster(mesaj, viewModel, await karar());
    }

    void dene() => yap(() => viewModel.kur(eylem));
    void yoksay() => yap(() => viewModel.yoksay(eylem));

    return _Cerceve(
      children: [
        Text.rich(TextSpan(children: [
          TextSpan(text: 'Kurulamadı: ', style: TextStyle(color: tema.colorScheme.error, fontWeight: FontWeight.w600)),
          TextSpan(text: metin),
        ])),
        if (eylem.hataMesaji != null) Text(eylem.hataMesaji!, style: TextStyle(color: soluk)),
        if (kaynak != null) Text(kaynak!, style: tema.textTheme.bodySmall?.copyWith(color: soluk)),
        if (viewModel.onaylayabilir()) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              if (eylem.yenidenDenenir)
                _adli(
                  'Yeniden dene: $metin',
                  bekle ? null : dene,
                  OutlinedButton(
                    key: ValueKey('kurulamadi-dene-${eylem.id}'),
                    onPressed: bekle ? null : dene,
                    child: const Text('Yeniden dene'),
                  ),
                ),
              _adli(
                'Yoksay: $metin',
                bekle ? null : yoksay,
                OutlinedButton(
                  key: ValueKey('kurulamadi-yoksay-${eylem.id}'),
                  onPressed: bekle ? null : yoksay,
                  child: const Text('Yoksay'),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}
