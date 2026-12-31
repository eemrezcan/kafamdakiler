import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../data/models/brifing.dart';
import '../../data/repositories/brifing_repository.dart';
import '../../data/repositories/hatirlatici_bildirim_yoneticisi.dart';
import '../../data/repositories/ozet_repository.dart';
import '../core/hata_metni.dart';

/// "Brifing ve haftalık özet" (the web's page of the same name): the settings the web shares. They are written to the
/// server at once, so they need a connection.
Future<void> brifingOzetAyarlariAc(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => const BrifingOzetSayfasi(),
  );
}

class BrifingOzetSayfasi extends StatefulWidget {
  const BrifingOzetSayfasi({super.key});

  @override
  State<BrifingOzetSayfasi> createState() => _BrifingOzetSayfasiState();
}

class _BrifingOzetSayfasiState extends State<BrifingOzetSayfasi> {
  BrifingAyari? _brifing;
  bool? _ozetBildirimi;
  String? _hata;
  bool _mesgul = false;

  @override
  void initState() {
    super.initState();
    _oku();
  }

  Future<void> _oku() async {
    final brifing = context.read<BrifingRepository>();
    final ozet = context.read<OzetRepository>();
    setState(() => _hata = null);
    try {
      final ayar = await brifing.sunucudanOku();
      final bildirim = await ozet.bildirim();
      if (mounted) {
        setState(() {
          _brifing = ayar;
          _ozetBildirimi = bildirim;
        });
      }
    } on Object catch (e) {
      if (mounted) setState(() => _hata = sunucuHataMetni(e, islem: 'Ayarlar okunamadı'));
    }
  }

  Future<void> _yaz(Future<void> Function() islem) async {
    if (_mesgul) return;
    setState(() {
      _mesgul = true;
      _hata = null;
    });
    try {
      await islem();
    } on Object catch (e) {
      if (mounted) setState(() => _hata = sunucuHataMetni(e, islem: 'Ayar kaydedilemedi'));
    } finally {
      if (mounted) setState(() => _mesgul = false);
    }
  }

  Future<void> _brifingYaz({required bool acik, required String saat}) {
    final repo = context.read<BrifingRepository>();
    final bildirimler = context.read<HatirlaticiBildirimYoneticisi>();
    return _yaz(() async {
      final yeni = await repo.sunucuyaYaz(acik: acik, saat: saat);
      if (mounted) setState(() => _brifing = yeni);
      // The phone's morning notification follows the hour.
      await bildirimler.kur();
    });
  }

  Future<void> _saatSec(BrifingAyari ayar) async {
    final secilen = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: ayar.saat, minute: ayar.dakika),
      helpText: 'Brifing saati',
    );
    if (secilen == null || !mounted) return;
    await _brifingYaz(acik: ayar.acik, saat: BrifingAyari(saat: secilen.hour, dakika: secilen.minute).saatMetni);
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final soluk = tema.textTheme.bodySmall?.copyWith(color: tema.colorScheme.onSurfaceVariant);
    final brifing = _brifing;
    final bildirim = _ozetBildirimi;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Brifing ve haftalık özet', style: tema.textTheme.titleLarge),
          const SizedBox(height: 12),
          if (_hata != null) ...[
            Text(_hata!, key: const ValueKey('ayar-hata'), style: TextStyle(color: tema.colorScheme.error)),
            if (brifing == null)
              TextButton(style: TextButton.styleFrom(minimumSize: const Size(48, 48)), onPressed: _oku, child: const Text('Tekrar dene')),
          ],
          if (brifing == null || bildirim == null)
            if (_hata == null) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())) else const SizedBox.shrink()
          else ...[
            Text('Sabah brifingi', style: tema.textTheme.titleMedium),
            Text('Bugün ekranının en üstünde, günün kısa özeti. Hiçbir şeyi değiştirmez, yalnız gösterir.', style: soluk),
            SwitchListTile(
              key: const ValueKey('brifing-acik'),
              contentPadding: EdgeInsets.zero,
              title: const Text('Brifing hazırlansın'),
              value: brifing.acik,
              onChanged: _mesgul ? null : (acik) => _brifingYaz(acik: acik, saat: brifing.saatMetni),
            ),
            ListTile(
              key: const ValueKey('brifing-saat'),
              contentPadding: EdgeInsets.zero,
              minTileHeight: 56,
              leading: const Icon(LucideIcons.clock),
              title: const Text('Hazırlanma saati'),
              subtitle: const Text('05:00 ve sonrası'),
              trailing: Text(brifing.saatMetni, style: tema.textTheme.titleMedium),
              onTap: _mesgul ? null : () => _saatSec(brifing),
            ),
            const Divider(),
            Text('Haftalık özet', style: tema.textTheme.titleMedium),
            Text('Pazar 21:00\'de hazır olur; profil menüsündeki "Haftalık özet"ten her zaman açılır.', style: soluk),
            SwitchListTile(
              key: const ValueKey('ozet-bildirim'),
              contentPadding: EdgeInsets.zero,
              title: const Text('Hazır olunca bildirim gelsin'),
              value: bildirim,
              onChanged: _mesgul
                  ? null
                  : (acik) => _yaz(() async {
                        await context.read<OzetRepository>().bildirimYaz(acik);
                        if (mounted) setState(() => _ozetBildirimi = acik);
                      }),
            ),
          ],
        ],
      ),
    );
  }
}
