import '../../data/models/spor.dart';
import '../../data/repositories/spor_repository.dart';
import '../olcum/olcum_ortak.dart';

/// One exercise of the day in the form. The numbers are text so that a refused save shows what was typed.
class GunSatiri {
  GunSatiri({required this.hareketId, required this.ad, required this.tur, this.id, this.arsivde = false, this.set = '3', this.alt = '8', this.ust = '12', this.isinma = '0'});

  final String? id;
  final String hareketId;
  final String ad;
  final HareketTuru tur;
  final bool arsivde;
  String set;
  String alt;
  String ust;
  String isinma;
}

/// Editing one planned day. The form is filled once and saved as a whole; needs a connection.
class AntrenmanGunuViewModel extends OlcumViewModel<AntrenmanGunu> {
  AntrenmanGunuViewModel({required this._repo, required this.id}) : super(const []);

  final SporRepository _repo;
  final String id;

  String ad = '';
  List<GunSatiri> satirlar = [];

  /// Exercises that can be added.
  List<Hareket> hareketler = const [];
  bool cevrimdisi = false;

  /// Something typed or moved that the server does not have yet.
  bool degisti = false;

  @override
  Future<AntrenmanGunu> getir() async {
    final cevap = await _repo.gunOku(id);
    cevrimdisi = cevap.cevrimdisi;
    await hareketleriOku();
    // A pull to refresh does not throw away what is being typed.
    if (!degisti) _doldur(cevap.veri);
    return cevap.veri;
  }

  Future<void> hareketleriOku() async {
    try {
      hareketler = (await _repo.hareketler()).veri;
    } catch (_) {
      // Without the list exercises cannot be added.
    }
    haberVer();
  }

  void _doldur(AntrenmanGunu gun) {
    ad = gun.ad;
    satirlar = [
      for (final h in gun.hareketler)
        GunSatiri(
          id: h.id,
          hareketId: h.hareketId,
          ad: h.hareketAdi,
          tur: h.tur,
          arsivde: h.hareketArsivlendi,
          set: '${h.setSayisi}',
          alt: '${h.tekrarAlt}',
          ust: '${h.tekrarUst}',
          isinma: '${h.isinmaSayisi}',
        ),
    ];
  }

  void yazildi() {
    if (!degisti) {
      degisti = true;
      haberVer();
    }
  }

  Map<String, dynamic>? _govde({required bool arsivlendi, required void Function(String) hata}) {
    final liste = <Map<String, dynamic>>[];
    for (final s in satirlar) {
      final set = int.tryParse(s.set.trim()), alt = int.tryParse(s.alt.trim()), ust = int.tryParse(s.ust.trim());
      // An empty warm-up count means none.
      final isinma = s.isinma.trim().isEmpty ? 0 : int.tryParse(s.isinma.trim());
      if (set == null || alt == null || ust == null || isinma == null) {
        hata('${s.ad}: sayıları tam sayı olarak yaz.');
        return null;
      }
      liste.add({'id': ?s.id, 'hareketId': s.hareketId, 'setSayisi': set, 'tekrarAlt': alt, 'tekrarUst': ust, 'isinmaSayisi': isinma});
    }
    return {'ad': ad.trim(), 'arsivlendi': arsivlendi, 'hareketler': liste};
  }

  /// Writes the whole day; null when saved.
  Future<String?> kaydet({bool? arsivlendi}) async {
    String? uyari;
    final govde = _govde(arsivlendi: arsivlendi ?? veri!.arsivlendi, hata: (m) => uyari = m);
    if (govde == null) return uyari;
    final hata = await dene(() async {
      veri = await _repo.gunKaydet(id, govde);
      degisti = false;
      _doldur(veri!);
    });
    haberVer();
    return hata;
  }

  /// Adding, moving and removing save the day at once, like the web; a failed save keeps the change in the form.
  Future<String?> ekle(Hareket h) {
    satirlar = [...satirlar, GunSatiri(hareketId: h.id, ad: h.ad, tur: h.tur)];
    degisti = true;
    haberVer();
    return kaydet();
  }

  Future<String?> cikar(GunSatiri s) {
    satirlar = [...satirlar]..remove(s);
    degisti = true;
    haberVer();
    return kaydet();
  }

  Future<String?> tasi(int i, int yon) {
    final liste = [...satirlar];
    final s = liste.removeAt(i);
    liste.insert(i + yon, s);
    satirlar = liste;
    degisti = true;
    haberVer();
    return kaydet();
  }

  Future<String?> sil() => dene(() => _repo.gunSil(id));
}
