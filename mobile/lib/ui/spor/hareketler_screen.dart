import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../data/models/spor.dart';
import '../../utils/olcum_metinleri.dart';
import '../olcum/olcum_ortak.dart';
import 'hareketler_view_model.dart';

enum _Secenek { duzenle, arsiv, sil }

class HareketlerScreen extends StatelessWidget {
  const HareketlerScreen({super.key, required this.viewModel, required this.yazabilir});

  final HareketlerViewModel viewModel;
  final bool yazabilir;

  Future<void> _form(BuildContext context, [Hareket? h]) async {
    final kaydedildi = await showDialog<bool>(
      context: context,
      builder: (context) => _HareketDiyalogu(viewModel: viewModel, hareket: h),
    );
    if (kaydedildi == true && context.mounted) kisaMesaj(ScaffoldMessenger.of(context), 'Kaydedildi');
  }

  Future<void> _yap(BuildContext context, Future<String?> islem, String tamam) async {
    final mesaj = ScaffoldMessenger.of(context);
    final hata = await islem;
    kisaMesaj(mesaj, hata ?? tamam);
  }

  Future<void> _secenek(BuildContext context, _Secenek s, Hareket h) async {
    switch (s) {
      case _Secenek.duzenle:
        await _form(context, h);
      case _Secenek.arsiv:
        await _yap(context, viewModel.arsivle(h), h.arsivlendi ? 'Arşivden çıkarıldı' : 'Arşivlendi');
      case _Secenek.sil:
        final onay = await silSorusu(
          context,
          baslik: '${h.ad} silinsin mi?',
          metin: 'Geri alınamaz. Listeden kaldırıp saklamak istiyorsan arşivle.',
        );
        if (onay && context.mounted) await _yap(context, viewModel.sil(h), 'Hareket silindi');
    }
  }

  Widget _satir(BuildContext context, Hareket h) {
    final ek = [
      if (h.tur != HareketTuru.agirlik) h.tur.ad,
      if (h.tekDambil) 'tek dambıl',
      ?h.not,
    ].join(' · ');
    return ListTile(
      key: ValueKey('hareket-${h.id}'),
      contentPadding: EdgeInsets.zero,
      title: Text(h.ad),
      subtitle: ek.isEmpty ? null : Text(ek),
      onTap: () => context.push('/spor/hareket/${h.id}'),
      trailing: yazabilir
          ? PopupMenuButton<_Secenek>(
              tooltip: '${h.ad} seçenekleri',
              icon: const Icon(LucideIcons.ellipsisVertical),
              onSelected: (s) => _secenek(context, s, h),
              itemBuilder: (context) => [
                const PopupMenuItem(value: _Secenek.duzenle, child: Text('Düzenle')),
                PopupMenuItem(value: _Secenek.arsiv, child: Text(h.arsivlendi ? 'Arşivden çıkar' : 'Arşivle')),
                const PopupMenuItem(value: _Secenek.sil, child: Text('Sil')),
              ],
            )
          : null,
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Hareketler')),
        body: OlcumGovdesi<Hareketler>(
          viewModel: viewModel,
          govde: (context, veri) => [
            if (veri.cevrimdisi) const CevrimdisiNotu(),
            if (yazabilir) ...[
              FilledButton.icon(
                onPressed: () => _form(context),
                icon: const Icon(LucideIcons.plus, size: 18),
                label: const Text('Hareket ekle'),
              ),
              const SizedBox(height: 12),
            ],
            if (veri.hareketler.isEmpty)
              Bolum(children: [
                const Text('Henüz hareket yok.'),
                if (yazabilir) ...[
                  const SizedBox(height: 8),
                  const Soluk('Kendin ekle ya da yaygın hareketlerden kısa bir listeyle başla.'),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: () => _yap(context, viewModel.ornekleriEkle(), 'Örnek hareketler eklendi'),
                    child: const Text('Örnek hareketleri ekle'),
                  ),
                ],
              ])
            else
              for (final grup in KasGrubu.values)
                if (veri.hareketler.any((h) => h.kasGrubu == grup))
                  Bolum(
                    baslik: grup.ad,
                    children: [for (final h in veri.hareketler.where((h) => h.kasGrubu == grup)) _satir(context, h)],
                  ),
            if (veri.arsiv.isNotEmpty)
              ExpansionTile(
                title: Text('Arşiv (${veri.arsiv.length})'),
                tilePadding: EdgeInsets.zero,
                shape: const Border(),
                collapsedShape: const Border(),
                children: [for (final h in veri.arsiv) _satir(context, h)],
              ),
          ],
        ),
      );
}

/// The fields of an exercise; a refusal stays in the dialog with what was typed.
class _HareketDiyalogu extends StatefulWidget {
  const _HareketDiyalogu({required this.viewModel, this.hareket});

  final HareketlerViewModel viewModel;
  final Hareket? hareket;

  @override
  State<_HareketDiyalogu> createState() => _HareketDiyaloguState();
}

class _HareketDiyaloguState extends State<_HareketDiyalogu> {
  late final _ad = TextEditingController(text: widget.hareket?.ad ?? '');
  late final _adim = TextEditingController(text: ondalik(widget.hareket?.artisAdimi ?? 2.5));
  late final _not = TextEditingController(text: widget.hareket?.not ?? '');
  late KasGrubu _kas = widget.hareket?.kasGrubu ?? KasGrubu.gogus;
  late HareketTuru _tur = widget.hareket?.tur ?? HareketTuru.agirlik;
  late bool _tekDambil = widget.hareket?.tekDambil ?? false;
  String? _hata;
  bool _kaydediyor = false;

  @override
  void dispose() {
    _ad.dispose();
    _adim.dispose();
    _not.dispose();
    super.dispose();
  }

  Future<void> _kaydet() async {
    if (_kaydediyor) return;
    final ad = _ad.text.trim();
    final adim = sayiOku(_adim.text);
    final uyari = ad.isEmpty
        ? 'Ad zorunlu.'
        : (adim == null || adim < 0.5 || adim > 20)
            ? 'Artış adımı 0,5 ile 20 arasında olmalı.'
            : null;
    if (uyari != null) {
      setState(() => _hata = uyari);
      return;
    }
    _kaydediyor = true;
    final not = _not.text.trim();
    final hata = await widget.viewModel.kaydet(
      widget.hareket?.id,
      HareketYaz(
        ad: ad,
        kasGrubu: _kas,
        tur: _tur,
        tekDambil: _tekDambil,
        artisAdimi: adim!,
        not: not.isEmpty ? null : not,
        arsivlendi: widget.hareket?.arsivlendi ?? false,
      ),
    );
    _kaydediyor = false;
    if (!mounted) return;
    if (hata == null) {
      Navigator.pop(context, true);
    } else {
      setState(() => _hata = hata);
    }
  }

  @override
  Widget build(BuildContext context) {
    final h = widget.hareket;
    // Open whenever something under it differs from a new exercise, so a stored value is never hidden.
    final ayrintiAcik = h != null && (h.artisAdimi != 2.5 || h.tekDambil || h.not != null || h.tur != HareketTuru.agirlik);
    return AlertDialog(
      scrollable: true,
      title: Text(h == null ? 'Hareket ekle' : 'Hareketi düzenle'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _ad,
            autofocus: h == null,
            maxLength: 100,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Ad', counterText: ''),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<KasGrubu>(
            initialValue: _kas,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Kas grubu'),
            items: [for (final k in KasGrubu.values) DropdownMenuItem(value: k, child: Text(k.ad))],
            onChanged: (v) => _kas = v ?? _kas,
          ),
          ExpansionTile(
            title: const Text('Ayrıntı'),
            tilePadding: EdgeInsets.zero,
            childrenPadding: const EdgeInsets.only(top: 8),
            shape: const Border(),
            collapsedShape: const Border(),
            initiallyExpanded: ayrintiAcik,
            maintainState: true,
            children: [
              DropdownButtonFormField<HareketTuru>(
                initialValue: _tur,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Tür'),
                items: [for (final t in HareketTuru.values) DropdownMenuItem(value: t, child: Text(t.ad))],
                onChanged: (v) => _tur = v ?? _tur,
              ),
              CheckboxListTile(
                value: _tekDambil,
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: const Text('Kilo tek dambılın (hacim iki katı sayılır)'),
                onChanged: (v) => setState(() => _tekDambil = v ?? false),
              ),
              TextField(
                controller: _adim,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Artış adımı (kg)'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _not,
                maxLength: 500,
                minLines: 1,
                maxLines: 3,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(labelText: 'Not (her antrenmanda görünür)', counterText: ''),
              ),
            ],
          ),
          if (_hata != null) HataNotu(_hata!),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Vazgeç')),
        FilledButton(onPressed: _kaydet, child: Text(h == null ? 'Ekle' : 'Kaydet')),
      ],
    );
  }
}
