import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../data/models/spor.dart';
import '../../data/repositories/spor_repository.dart';
import '../../utils/olcum_metinleri.dart';
import '../olcum/olcum_grafigi.dart';
import '../olcum/olcum_ortak.dart';
import 'spor_grafigi.dart';

typedef HareketVerisi = ({Hareket hareket, List<HareketGecmisi> gecmis, bool cevrimdisi});

/// One exercise: its chart and every time it was done.
class HareketViewModel extends OlcumViewModel<HareketVerisi> {
  HareketViewModel({required SporRepository repo, required this.id})
      : _repo = repo,
        super([repo]) {
    grafik = GrafikDurumu<SporGrafik>((aralik) => repo.grafik(aralik, hareketId: id));
  }

  final SporRepository _repo;
  final String id;
  late final GrafikDurumu<SporGrafik> grafik;

  DateTime get bugun => _repo.bugun;

  @override
  Future<HareketVerisi> getir() async {
    final hareket = await _repo.hareketOku(id);
    final gecmis = await _repo.hareketGecmisi(id);
    return (hareket: hareket.veri, gecmis: gecmis.veri, cevrimdisi: hareket.cevrimdisi || gecmis.cevrimdisi);
  }

  @override
  Future<void> yukle() async {
    await super.yukle();
    await grafik.yukle();
  }

  @override
  void dispose() {
    grafik.dispose();
    super.dispose();
  }
}

class HareketScreen extends StatelessWidget {
  const HareketScreen({super.key, required this.viewModel});

  final HareketViewModel viewModel;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: viewModel,
        builder: (context, _) => Scaffold(
          appBar: AppBar(title: Text(viewModel.veri?.hareket.ad ?? 'Hareket')),
          body: OlcumGovdesi<HareketVerisi>(viewModel: viewModel, govde: _govde),
        ),
      );

  List<Widget> _govde(BuildContext context, HareketVerisi veri) {
    final h = veri.hareket;
    final bugun = viewModel.bugun;
    return [
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Soluk('${h.kasGrubu.ad} · ${h.tur.ad}${h.tekDambil ? ' · tek dambıl' : ''}'),
      ),
      if (h.not != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(h.not!)),
      if (veri.cevrimdisi) const CevrimdisiNotu(),
      GrafikBolumu<SporGrafik>(durum: viewModel.grafik, icerik: (context, g) => hareketGrafigi(context, g, bugun, ad: h.ad)),
      Bolum(
        baslik: 'Geçmiş',
        children: [
          if (veri.gecmis.isEmpty) const Soluk('Bu hareket henüz yapılmadı.'),
          for (final g in veri.gecmis)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('${tarihAdi(g.gun, bugun)}${g.gunAdi == null ? '' : ' · ${g.gunAdi}'}'),
              subtitle: Text(g.setler
                  .map((s) => '${s.isinma ? 'I: ' : ''}${setMetni(h.tur, s.kilo, s.tekrar, s.saniye)}')
                  .join(' · ')),
              trailing: const Icon(LucideIcons.chevronRight),
              onTap: () => context.push('/spor/antrenman/${g.antrenmanId}'),
            ),
        ],
      ),
    ];
  }
}
