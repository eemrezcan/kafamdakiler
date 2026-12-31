import 'dart:async';

import '../../data/models/kilo.dart';
import '../../data/repositories/esitleyici.dart';
import '../../data/repositories/kilo_repository.dart';
import '../olcum/olcum_grafigi.dart';
import '../olcum/olcum_ortak.dart';

/// The weight screen (K-0048): the measurements with the waiting writes, the chart and the target.
class KiloViewModel extends OlcumViewModel<KiloGorunumu> {
  KiloViewModel({required KiloRepository repo, required Esitleyici esitleyici})
      : _repo = repo,
        super([repo, esitleyici]) {
    grafik = GrafikDurumu<KiloGrafik>(repo.grafik);
  }

  final KiloRepository _repo;
  late final GrafikDurumu<KiloGrafik> grafik;

  DateTime get bugun => _repo.bugun;

  @override
  Future<KiloGorunumu> getir() => _repo.yenile();

  @override
  Future<KiloGorunumu> yerelOku() => _repo.yerel(cevrimdisi: veri?.cevrimdisi ?? false);

  /// The screen's first load and pull to refresh: the list, then the chart, which the sent entries change.
  @override
  Future<void> yukle() async {
    await super.yukle();
    await grafik.yukle();
  }

  /// The number this one is suspiciously far from, or null.
  double? sapan(DateTime gun, double kg) => sapanOnceki(veri?.olcumler ?? const [], gun, kg);

  /// Writes the day's weight; the sentence to show, and whether it was written.
  Future<({bool kaydedildi, String metin})> kaydet(DateTime gun, double kg) async {
    var metin = '';
    final hata = await dene(() async => metin = await _repo.kaydet(gun, kg));
    if (hata == null) unawaited(yukle());
    return (kaydedildi: hata == null, metin: hata ?? metin);
  }

  Future<String?> duzenle(KiloOlcumu olcum, DateTime gun, double kg) async {
    final hata = await dene(() => _repo.duzenle(olcum, gun: gun, kg: kg));
    if (hata == null) unawaited(yukle());
    return hata;
  }

  Future<String?> sil(KiloOlcumu olcum) async {
    final hata = await dene(() => _repo.sil(olcum));
    if (hata == null) unawaited(yukle());
    return hata;
  }

  Future<String?> hedefKaydet(double? kg) async {
    final hata = await dene(() => _repo.hedefKaydet(kg));
    if (hata == null) unawaited(yukle());
    return hata;
  }

  @override
  void dispose() {
    grafik.dispose();
    super.dispose();
  }
}
