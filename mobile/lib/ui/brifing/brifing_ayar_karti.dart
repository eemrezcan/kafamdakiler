import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../data/models/brifing.dart';
import '../../data/repositories/brifing_repository.dart';
import '../../data/repositories/hatirlatici_bildirim_yoneticisi.dart';

/// This phone's morning notification, on or off. It comes at the briefing's hour, which is the same setting as the web's
/// ("Brifing ve haftalık özet").
class BrifingAyarKarti extends StatefulWidget {
  const BrifingAyarKarti({super.key});

  @override
  State<BrifingAyarKarti> createState() => _BrifingAyarKartiState();
}

class _BrifingAyarKartiState extends State<BrifingAyarKarti> {
  BrifingAyari _ayar = BrifingAyari.varsayilan;

  @override
  void initState() {
    super.initState();
    context.read<BrifingRepository>().ayar().then((a) {
      if (mounted) setState(() => _ayar = a);
    });
  }

  Future<void> _yaz(bool acik) async {
    final repo = context.read<BrifingRepository>();
    final bildirimler = context.read<HatirlaticiBildirimYoneticisi>();
    setState(() => _ayar = BrifingAyari(acik: _ayar.acik, saat: _ayar.saat, dakika: _ayar.dakika, bildirim: acik));
    await repo.bildirimYaz(acik);
    // Turning it on asks for the notification permission (a no-op when it was given).
    if (acik) await bildirimler.izinIste();
    await bildirimler.kur();
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      child: SwitchListTile(
        key: const ValueKey('brifing-bildirim'),
        secondary: const Icon(LucideIcons.bellRing),
        title: const Text('Sabah bildirimi'),
        subtitle: Text(!_ayar.bildirim
            ? 'Kapalı'
            : _ayar.acik
                ? 'Brifing saatinde (${_ayar.saatMetni}) haber verir'
                : 'Brifing kapalı olduğu için bildirim gelmez'),
        value: _ayar.bildirim,
        onChanged: _yaz,
      ),
    );
  }
}
