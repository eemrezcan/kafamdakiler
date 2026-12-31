import '../../data/models/spor.dart';
import '../../data/repositories/spor_repository.dart';
import '../olcum/olcum_ortak.dart';

typedef Gunler = ({List<AntrenmanGunu> gunler, List<AntrenmanGunu> arsiv, bool cevrimdisi});

/// The planned days and their order (K-0048). Managing them needs a connection.
class GunlerViewModel extends OlcumViewModel<Gunler> {
  GunlerViewModel({required SporRepository repo})
      : _repo = repo,
        super([repo]);

  final SporRepository _repo;

  @override
  Future<Gunler> getir() async {
    final gunler = await _repo.gunler();
    final arsiv = await _repo.gunler(arsiv: true);
    return (gunler: gunler.veri, arsiv: arsiv.veri, cevrimdisi: gunler.cevrimdisi || arsiv.cevrimdisi);
  }

  /// Adds an empty day; the new day, or why not.
  Future<(AntrenmanGunu?, String?)> ekle(String ad) async {
    AntrenmanGunu? gun;
    final hata = await dene(() async => gun = await _repo.gunKaydet(null, {'ad': ad, 'hareketler': const <Object>[]}));
    return (gun, hata);
  }

  Future<String?> tasi(int i, int yon) {
    final idler = [for (final g in veri!.gunler) g.id];
    final id = idler.removeAt(i);
    idler.insert(i + yon, id);
    return dene(() => _repo.gunSirala(idler));
  }
}
