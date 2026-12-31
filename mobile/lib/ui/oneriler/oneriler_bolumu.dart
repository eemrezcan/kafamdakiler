import 'package:flutter/material.dart';

import '../../data/models/eylem.dart';
import '../../utils/metin.dart';
import '../../utils/oneri_duzeltme.dart';
import '../core/widgets.dart';
import 'oneri_kartlari.dart';
import 'oneri_view_model.dart';

/// "Öneriler (N)" on top of Bildirimler, as on the web: the waiting ones, the ones that could not be set up and the last
/// set up ones.
class OnerilerBolumu extends StatefulWidget {
  const OnerilerBolumu({super.key, required this.viewModel, this.yakalamaOkuyabilir = true});

  final OneriViewModel viewModel;
  final bool yakalamaOkuyabilir;

  @override
  State<OnerilerBolumu> createState() => _OnerilerBolumuState();
}

// Kept alive: what is typed into "Düzelt" must survive scrolling down to the notifications.
class _OnerilerBolumuState extends State<OnerilerBolumu> with AutomaticKeepAliveClientMixin {
  bool _kurulanlarAcik = false;

  @override
  bool get wantKeepAlive => true;

  Future<void> _geriAl(Eylem e) async {
    final mesaj = ScaffoldMessenger.of(context);
    final vm = widget.viewModel;
    oneriIletisiGoster(mesaj, vm, await vm.geriAl(e));
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final tema = Theme.of(context);
    final soluk = TextStyle(color: tema.colorScheme.onSurfaceVariant);
    final vm = widget.viewModel;
    final bekleyenler = vm.bekleyenler;
    final kurulanlar = vm.kurulanlar;
    String kaynak(Eylem e) => kaynakMetni(e, yakalamaOkuyabilir: widget.yakalamaOkuyabilir);

    return Column(
      key: const ValueKey('oneriler-bolumu'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Semantics(
            header: true,
            child: Text(
              trBuyuk('Öneriler (${bekleyenler.length})'),
              style: tema.textTheme.labelMedium
                  ?.copyWith(color: tema.colorScheme.onSurfaceVariant, letterSpacing: 0.8, fontWeight: FontWeight.w600),
            ),
          ),
        ),
        if (vm.hata != null)
          Padding(padding: const EdgeInsets.only(top: 8), child: Text(vm.hata!, style: TextStyle(color: tema.colorScheme.error))),
        if (bekleyenler.isEmpty && vm.hata == null)
          Padding(padding: const EdgeInsets.only(top: 8), child: Text('Bekleyen öneri yok.', style: soluk)),
        for (final e in bekleyenler) OneriKarti(key: ValueKey('oneri-${e.id}'), viewModel: vm, eylem: e, kaynak: kaynak(e)),
        for (final e in vm.hatalilar)
          KurulamayanKarti(key: ValueKey('kurulamadi-${e.id}'), viewModel: vm, eylem: e, kaynak: kaynak(e)),
        if (kurulanlar.isNotEmpty) ...[
          Acilir(
            key: const ValueKey('son-kurulanlar'),
            ad: 'Son kurulanlar (${kurulanlar.length})',
            acik: _kurulanlarAcik,
            onTap: () => setState(() => _kurulanlarAcik = !_kurulanlarAcik),
          ),
          if (_kurulanlarAcik)
            for (final e in kurulanlar)
              Padding(
                key: ValueKey('kurulan-${e.id}'),
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(kurulanMetni(e)),
                          Text(zamanYazisi(e.uygulamaAni ?? e.createdAt), style: tema.textTheme.bodySmall?.merge(soluk)),
                        ],
                      ),
                    ),
                    if (vm.onaylayabilir() && e.geriAlinabilir) ...[
                      const SizedBox(width: 8),
                      Semantics(
                        label: 'Geri al: ${kurulanMetni(e)}',
                        button: true,
                        excludeSemantics: true,
                        onTap: () => _geriAl(e),
                        child: OutlinedButton(
                          key: ValueKey('geri-al-${e.id}'),
                          onPressed: vm.islemde(e.id) ? null : () => _geriAl(e),
                          child: const Text('Geri al'),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
        ],
      ],
    );
  }
}
