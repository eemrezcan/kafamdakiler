import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../data/models/yakalama.dart';
import '../core/widgets.dart';
import '../oneriler/oneri_kartlari.dart';
import 'fotograf.dart';
import 'yakala_view_model.dart';

/// Above this a text is folded in its row.
bool _uzunMu(String metin) => metin.length > 240 || '\n'.allMatches(metin).length >= 5;

void _soyle(ScaffoldMessengerState mesaj, String metin) => mesaj
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(metin)));

/// "Sil" asks first.
Future<void> yakalamaSilSor(BuildContext context, YakalaViewModel viewModel, String id) async {
  final mesaj = ScaffoldMessenger.of(context);
  final onay = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      scrollable: true,
      title: const Text('Bu yakalama silinsin mi?'),
      content: const Text('Fotoğrafı ve bekleyen önerileri de silinir. Kurulmuş olanlar kalır.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Vazgeç')),
        FilledButton(key: const ValueKey('sil-onay'), onPressed: () => Navigator.pop(context, true), child: const Text('Sil')),
      ],
    ),
  );
  if (onay != true) return;
  await viewModel.sil(id);
  _soyle(mesaj, 'Silindi');
}

/// One capture of the list (K-0047/m02): its words and photo, where it is, its suggestions, and Düzenle and Sil.
class YakalamaKarti extends StatefulWidget {
  const YakalamaKarti({super.key, required this.viewModel, required this.satir, required this.fotografSecici});

  final YakalaViewModel viewModel;
  final YakalamaSatiri satir;
  final FotografSecici fotografSecici;

  @override
  State<YakalamaKarti> createState() => _YakalamaKartiState();
}

class _YakalamaKartiState extends State<YakalamaKarti> {
  bool _tamami = false;
  bool _oneriAcik = false;
  bool _duzenliyor = false;

  YakalamaSatiri get s => widget.satir;
  YakalaViewModel get vm => widget.viewModel;

  Widget _durum(ThemeData tema) {
    final soluk = tema.textTheme.bodySmall?.copyWith(color: tema.colorScheme.onSurfaceVariant);
    final hatali = soluk?.copyWith(color: tema.colorScheme.error);
    final (metin, stil) = switch (s) {
      YakalamaSatiri(:final hata?) => ('Gönderilemedi: $hata', hatali),
      _ when s.gonderilecek => ('gönderilecek', soluk?.copyWith(color: tema.colorScheme.primary)),
      _ when s.beyneGitti => ('Beyne gitti', soluk),
      _ when s.okunuyor => ('Claude okuyor', soluk?.copyWith(color: tema.colorScheme.primary)),
      _ when s.okuma == YakalamaOkumasi.kapali => ('Claude\'a gitmedi', soluk),
      _ when s.okuma == YakalamaOkumasi.okunamadi => ('Okunamadı', hatali),
      _ => ('', soluk),
    };
    return Wrap(
      spacing: 12,
      children: [
        Text(zamanYazisi(s.yakalandiAt), style: soluk),
        if (metin.isNotEmpty) Text(metin, key: ValueKey('yakalama-durum-${s.id}'), style: stil),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final soluk = tema.colorScheme.onSurfaceVariant;
    final yazabilir = vm.yazabilir();
    final metin = s.metin;
    final uzun = metin != null && _uzunMu(metin);
    final fotografVar = s.fotografYolu != null || s.fotografId != null;
    final oneriler = vm.oneriler;
    final bekleyen = oneriler.yakalamaninBekleyenleri(s.id);
    final hatali = oneriler.yakalamaninHatalilari(s.id);

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (metin != null)
                Text(
                  metin,
                  maxLines: uzun && !_tamami ? 4 : null,
                  overflow: uzun && !_tamami ? TextOverflow.ellipsis : null,
                  style: tema.textTheme.bodyLarge,
                ),
              if (uzun)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 4)),
                    onPressed: () => setState(() => _tamami = !_tamami),
                    child: Text(_tamami ? 'Kısalt' : 'Tümünü gör'),
                  ),
                ),
              if (fotografVar) ...[
                if (metin != null) const SizedBox(height: 8),
                Align(alignment: Alignment.centerLeft, child: KucukFotograf(yol: s.fotografYolu, dosyaId: s.fotografId)),
              ],
              const SizedBox(height: 6),
              _durum(tema),
              if (yazabilir && s.okuma == YakalamaOkumasi.okunamadi && s.konum == YakalamaKonumu.sunucuda)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton(
                      key: ValueKey('yeniden-oku-${s.id}'),
                      onPressed: () => vm.yenidenOku(s.id),
                      child: const Text('Yeniden dene'),
                    ),
                  ),
                ),
              for (final e in hatali) KurulamayanKarti(key: ValueKey('kurulamadi-${e.id}'), viewModel: oneriler, eylem: e),
              if (hatali.isNotEmpty && s.konum == YakalamaKonumu.sunucuda && (s.claudeBaksin ?? true))
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text('Metni düzenlersen yeniden okunur.', style: TextStyle(color: soluk)),
                ),
              if (bekleyen.isNotEmpty) ...[
                Acilir(
                  key: ValueKey('oneri-ac-${s.id}'),
                  ad: '${bekleyen.length} öneri',
                  acik: _oneriAcik,
                  onTap: () => setState(() => _oneriAcik = !_oneriAcik),
                ),
                if (_oneriAcik)
                  for (final e in bekleyen) OneriKarti(key: ValueKey('oneri-${e.id}'), viewModel: oneriler, eylem: e),
              ],
              if (yazabilir && _duzenliyor && s.degistirilebilir)
                _DuzenleFormu(
                  viewModel: vm,
                  satir: s,
                  fotografSecici: widget.fotografSecici,
                  kapat: () => setState(() => _duzenliyor = false),
                )
              else if (yazabilir && s.konum != YakalamaKonumu.beyinde)
                Wrap(
                  alignment: WrapAlignment.end,
                  spacing: 4,
                  children: [
                    if (s.degistirilebilir)
                      TextButton(
                        key: ValueKey('duzenle-${s.id}'),
                        onPressed: () => setState(() => _duzenliyor = true),
                        child: const Text('Düzenle'),
                      ),
                    TextButton(
                      key: ValueKey('sil-${s.id}'),
                      style: TextButton.styleFrom(foregroundColor: tema.colorScheme.error),
                      onPressed: () => yakalamaSilSor(context, vm, s.id),
                      child: const Text('Sil'),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "Claude baksın": the whole line switches it.
class ClaudeAnahtari extends StatelessWidget {
  const ClaudeAnahtari({super.key, required this.acik, required this.onChanged});

  final bool acik;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => MergeSemantics(
        child: InkWell(
          onTap: () => onChanged(!acik),
          borderRadius: BorderRadius.circular(6),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Switch(value: acik, onChanged: onChanged),
                const SizedBox(width: 8),
                const Flexible(child: Text('Claude baksın')),
              ],
            ),
          ),
        ),
      );
}

class _DuzenleFormu extends StatefulWidget {
  const _DuzenleFormu({required this.viewModel, required this.satir, required this.fotografSecici, required this.kapat});

  final YakalaViewModel viewModel;
  final YakalamaSatiri satir;
  final FotografSecici fotografSecici;
  final VoidCallback kapat;

  @override
  State<_DuzenleFormu> createState() => _DuzenleFormuState();
}

class _DuzenleFormuState extends State<_DuzenleFormu> {
  late final _metin = TextEditingController(text: widget.satir.metin ?? '');
  late bool _claude = widget.satir.claudeBaksin ?? true;
  late final bool _claudeIlk = _claude;
  String? _yeniFotograf;
  bool _kaldir = false;
  String? _hata;
  bool _kaydediliyor = false;

  @override
  void dispose() {
    _metin.dispose();
    super.dispose();
  }

  Future<void> _fotografSec() async {
    final yol = await fotografSor(context, widget.fotografSecici);
    if (yol != null && mounted) {
      setState(() {
        _yeniFotograf = yol;
        _kaldir = false;
      });
    }
  }

  Future<void> _kaydet() async {
    if (_kaydediliyor) return;
    setState(() => _kaydediliyor = true);
    final mesaj = ScaffoldMessenger.of(context);
    final satir = widget.satir;
    final hata = await widget.viewModel.duzenle(
      satir,
      metin: _metin.text,
      // Not known and not touched: the server keeps what it has.
      claudeBaksin: satir.claudeBaksin == null && _claude == _claudeIlk ? null : _claude,
      yeniFotograf: _yeniFotograf,
      fotografKaldir: _kaldir,
    );
    if (!mounted) return;
    if (hata != null) {
      setState(() {
        _hata = hata;
        _kaydediliyor = false;
      });
      return;
    }
    _soyle(mesaj, 'Kaydedildi');
    widget.kapat();
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final satir = widget.satir;
    final fotografVar = satir.fotografYolu != null || satir.fotografId != null;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            container: true,
            child: TextField(
              key: const ValueKey('duzenle-metin'),
              controller: _metin,
              minLines: 3,
              maxLines: 8,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Metin', alignLabelWithHint: true),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              OutlinedButton.icon(
                key: const ValueKey('duzenle-foto'),
                onPressed: _fotografSec,
                icon: const Icon(LucideIcons.imagePlus, size: 18),
                label: Text(fotografVar || _yeniFotograf != null ? 'Fotoğrafı değiştir' : 'Fotoğraf ekle'),
              ),
              if (_yeniFotograf != null)
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: SizedBox(width: 64, height: 64, child: YakalamaFotografi(yol: _yeniFotograf)),
                ),
              if (fotografVar && _yeniFotograf == null)
                MergeSemantics(
                  child: InkWell(
                    onTap: () => setState(() => _kaldir = !_kaldir),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 48),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Checkbox(value: _kaldir, onChanged: (v) => setState(() => _kaldir = v ?? false)),
                          const Flexible(child: Text('Fotoğrafı kaldır')),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          ClaudeAnahtari(acik: _claude, onChanged: (v) => setState(() => _claude = v)),
          if (_hata != null) Text(_hata!, style: TextStyle(color: tema.colorScheme.error)),
          const SizedBox(height: 4),
          Wrap(
            alignment: WrapAlignment.end,
            spacing: 8,
            runSpacing: 4,
            children: [
              TextButton(onPressed: widget.kapat, child: const Text('Vazgeç')),
              FilledButton(
                key: const ValueKey('duzenle-kaydet'),
                onPressed: _kaydediliyor ? null : _kaydet,
                child: const Text('Kaydet'),
              ),
            ],
          ),
          const SizedBox(height: 4),
        ],
      ),
    );
  }
}

/// A finished capture, folded under "İşlenenler".
class IslenenSatiri extends StatelessWidget {
  const IslenenSatiri({super.key, required this.viewModel, required this.satir});

  final YakalaViewModel viewModel;
  final YakalamaSatiri satir;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final soluk = tema.textTheme.bodySmall?.copyWith(color: tema.colorScheme.onSurfaceVariant);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(satir.metin ?? 'Fotoğraf', maxLines: 2, overflow: TextOverflow.ellipsis),
          Text(zamanYazisi(satir.yakalandiAt), style: soluk),
          if (satir.hata != null) Text('Gönderilemedi: ${satir.hata}', style: soluk?.copyWith(color: tema.colorScheme.error)),
          if (viewModel.yazabilir())
            Wrap(
              alignment: WrapAlignment.end,
              spacing: 4,
              children: [
                TextButton(
                  key: ValueKey('geri-koy-${satir.id}'),
                  onPressed: () async {
                    final mesaj = ScaffoldMessenger.of(context);
                    await viewModel.geriKoy(satir.id);
                    _soyle(mesaj, 'Geri kondu');
                  },
                  child: const Text('Geri koy'),
                ),
                TextButton(
                  key: ValueKey('sil-${satir.id}'),
                  style: TextButton.styleFrom(foregroundColor: tema.colorScheme.error),
                  onPressed: () => yakalamaSilSor(context, viewModel, satir.id),
                  child: const Text('Sil'),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
