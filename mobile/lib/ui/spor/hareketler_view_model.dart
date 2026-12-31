import '../../data/models/spor.dart';
import '../../data/repositories/spor_repository.dart';
import '../olcum/olcum_ortak.dart';

typedef Hareketler = ({List<Hareket> hareketler, List<Hareket> arsiv, bool cevrimdisi});

/// The exercises (K-0048). Managing them needs a connection.
class HareketlerViewModel extends OlcumViewModel<Hareketler> {
  HareketlerViewModel({required SporRepository repo})
      : _repo = repo,
        super([repo]);

  final SporRepository _repo;

  @override
  Future<Hareketler> getir() async {
    final liste = await _repo.hareketler();
    final arsiv = await _repo.hareketler(arsiv: true);
    return (hareketler: liste.veri, arsiv: arsiv.veri, cevrimdisi: liste.cevrimdisi || arsiv.cevrimdisi);
  }

  Future<String?> kaydet(String? id, HareketYaz yaz) => dene(() => _repo.hareketKaydet(id, yaz));

  Future<String?> arsivle(Hareket h) => kaydet(
        h.id,
        HareketYaz(
          ad: h.ad,
          kasGrubu: h.kasGrubu,
          tur: h.tur,
          tekDambil: h.tekDambil,
          artisAdimi: h.artisAdimi,
          not: h.not,
          arsivlendi: !h.arsivlendi,
        ),
      );

  Future<String?> sil(Hareket h) => dene(() => _repo.hareketiSil(h.id));

  Future<String?> ornekleriEkle() => dene(_repo.ornekleriEkle);
}
