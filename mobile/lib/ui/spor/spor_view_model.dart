import '../../data/models/spor.dart';
import '../../data/repositories/esitleyici.dart';
import '../../data/repositories/spor_repository.dart';
import '../olcum/olcum_grafigi.dart';
import '../olcum/olcum_ortak.dart';

/// The workout start screen (K-0048): the open workout, whose turn it is, the chart and the history.
class SporViewModel extends OlcumViewModel<SporGorunumu> {
  SporViewModel({required SporRepository repo, required Esitleyici esitleyici})
      : _repo = repo,
        super([repo, esitleyici]) {
    grafik = GrafikDurumu<SporGrafik>(repo.grafik);
  }

  final SporRepository _repo;
  late final GrafikDurumu<SporGrafik> grafik;

  DateTime get bugun => _repo.bugun;

  @override
  Future<SporGorunumu> getir() => _repo.yenile();

  @override
  Future<SporGorunumu> yerelOku() => _repo.yerel(cevrimdisi: veri?.cevrimdisi ?? false);

  @override
  Future<void> yukle() async {
    await super.yukle();
    await grafik.yukle();
  }

  /// Starts the day (or an empty workout); the open one is returned when there is one.
  Future<(Antrenman?, String?)> basla([String? gunId]) async {
    Antrenman? antrenman;
    final hata = await dene(() async => antrenman = await _repo.basla(gunId));
    return (antrenman, hata);
  }

  Future<(Antrenman?, String?)> gecmisEkle(DateTime gun, String? gunId) async {
    Antrenman? antrenman;
    final hata = await dene(() async => antrenman = await _repo.gecmisEkle(gun, gunId));
    return (antrenman, hata);
  }

  @override
  void dispose() {
    grafik.dispose();
    super.dispose();
  }
}
