import '../../data/models/spor.dart';
import '../../data/repositories/spor_repository.dart';
import '../../utils/spor_hesap.dart';
import '../olcum/olcum_ortak.dart';

/// One workout being done or corrected. This screen is the only writer of the document while it is open, so it does not
/// reload on the repository's changes: the object the fields edit stays the same.
class AntrenmanViewModel extends OlcumViewModel<Antrenman> {
  AntrenmanViewModel({required this._repo, required this.id}) : super(const []);

  final SporRepository _repo;
  final String id;

  /// The exercises "Hareket ekle" and "Bugünlük değiştir" choose from.
  List<Hareket> hareketler = const [];

  /// Added to a finished workout on this screen: shown before they are confirmed.
  final yeniSetler = <String>{};
  final yeniSatirlar = <String>{};

  DateTime get bugun => _repo.bugun;
  Antrenman get _a => veri!;

  @override
  Future<Antrenman> getir() async {
    final a = (await _repo.antrenman(id)).veri;
    await _hareketleriOku();
    return a;
  }

  Future<void> _hareketleriOku() async {
    try {
      hareketler = (await _repo.hareketler()).veri;
    } catch (_) {
      // Without the list exercises cannot be added; the workout itself works.
    }
  }

  Future<void> hareketleriYenile() async {
    await _hareketleriOku();
    haberVer();
  }

  /// A finished workout shows what was done, and what is being added to it.
  List<AntrenmanSeti> gorunenSetler(AntrenmanHareketi h) =>
      [for (final s in h.setler) if (!_a.bitti || s.onaylandi || yeniSetler.contains(s.id)) s];

  List<AntrenmanHareketi> get gorunenHareketler =>
      [for (final h in _a.hareketler) if (!_a.bitti || gorunenSetler(h).isNotEmpty || yeniSatirlar.contains(h.id)) h];

  /// The set whose turn it is.
  String? get siradakiSet => _a.bitti
      ? null
      : [for (final h in _a.hareketler) if (!h.atlandi) ...h.setler.where((s) => !s.onaylandi)].firstOrNull?.id;

  /// Runs a change and redraws at once: the document changes before it is written.
  Future<String?> _yap(Future<void> Function() islem) {
    final sonuc = dene(islem);
    haberVer();
    return sonuc;
  }

  // ---- Sets ----

  /// What is typed in a set that is not confirmed; a new weight goes on to the later sets of its kind.
  Future<String?> degerYaz(AntrenmanHareketi h, AntrenmanSeti s, {required double? kilo, required int? sayi}) {
    final sure = h.tur == HareketTuru.sure;
    if (kilo != s.kilo && !_a.bitti) {
      for (final sonraki in h.setler.where((x) => x.isinma == s.isinma && x.sira > s.sira && !x.onaylandi)) {
        sonraki.kilo = kilo;
      }
    }
    s
      ..kilo = kilo
      ..tekrar = sure ? null : sayi
      ..saniye = sure ? sayi : null;
    return _yap(() => _repo.setKaydet(_a, h, s));
  }

  /// "✓": done, or (in a finished workout) written.
  Future<String?> onayla(AntrenmanHareketi h, AntrenmanSeti s, {required double? kilo, required int? sayi}) async {
    final sure = h.tur == HareketTuru.sure;
    final aday = AntrenmanSeti(
      id: s.id,
      kilo: kilo,
      tekrar: sure ? null : sayi,
      saniye: sure ? sayi : null,
    );
    final hata = degerHatasi(h.tur, aday, onayli: true);
    if (hata != null) return hata;
    if (kilo != s.kilo && !_a.bitti) {
      for (final sonraki in h.setler.where((x) => x.isinma == s.isinma && x.sira > s.sira && !x.onaylandi)) {
        sonraki.kilo = kilo;
      }
    }
    s
      ..kilo = aday.kilo
      ..tekrar = aday.tekrar
      ..saniye = aday.saniye
      ..onayAni ??= _a.bitti ? _a.baslangic ?? _repo.simdi : _repo.simdi
      ..onaylandi = true;
    return _yap(() => _repo.setKaydet(_a, h, s));
  }

  Future<String?> onayiGeriAl(AntrenmanHareketi h, AntrenmanSeti s) {
    s
      ..onaylandi = false
      ..onayAni = null;
    return _yap(() => _repo.setKaydet(_a, h, s, onayKalkti: true));
  }

  Future<String?> setSil(AntrenmanHareketi h, AntrenmanSeti s) => _yap(() => _repo.setSil(_a, h, s));

  Future<String?> setGeriAl(AntrenmanHareketi h, AntrenmanSeti s, int yer) => _yap(() => _repo.setGeriAl(_a, h, s, yer));

  Future<String?> setEkle(AntrenmanHareketi h, {bool isinma = false}) {
    final once = {for (final s in h.setler) s.id};
    final sonuc = dene(() => _repo.setEkle(_a, h, isinma: isinma));
    yeniSetler.addAll([for (final s in h.setler) if (!once.contains(s.id)) s.id]);
    haberVer();
    return sonuc;
  }

  // ---- Exercises ----

  Future<String?> atla(AntrenmanHareketi h, bool atlandi) {
    h.atlandi = atlandi;
    return _yap(() => _repo.kaydet(_a));
  }

  Future<String?> tasi(AntrenmanHareketi h, int yon) {
    final liste = _a.hareketler;
    final i = liste.indexOf(h), j = i + yon;
    if (i < 0 || j < 0 || j >= liste.length) return Future.value();
    liste[i] = liste[j];
    liste[j] = h;
    for (final (sira, x) in liste.indexed) {
      x.sira = sira + 1;
    }
    return _yap(() => _repo.kaydet(_a));
  }

  /// "62,5 kg dene": the working sets that are left.
  Future<String?> oneriUygula(AntrenmanHareketi h) {
    for (final s in h.setler.where((s) => !s.isinma && !s.onaylandi)) {
      s.kilo = h.oneri!.kilo;
    }
    return _yap(() => _repo.kaydet(_a));
  }

  Future<String?> hareketEkle(Hareket hareket) async {
    final once = {for (final h in _a.hareketler) h.id};
    final hata = await dene(() => _repo.hareketEkle(_a, hareket));
    yeniSatirlar.addAll([for (final h in _a.hareketler) if (!once.contains(h.id)) h.id]);
    haberVer();
    return hata;
  }

  Future<String?> hareketDegistir(AntrenmanHareketi eski, Hareket yeni) async {
    final hata = await dene(() => _repo.hareketDegistir(_a, eski, yeni));
    haberVer();
    return hata;
  }

  Future<String?> hareketCikar(AntrenmanHareketi h) => _yap(() => _repo.hareketSil(_a, h));

  /// The note belongs to the exercise, so it needs a connection.
  Future<String?> notKaydet(AntrenmanHareketi h, String not) async {
    final hata = await dene(() async {
      final hareket = (await _repo.hareketOku(h.hareketId)).veri;
      final yeni = not.trim().isEmpty ? null : not.trim();
      await _repo.hareketKaydet(
        hareket.id,
        HareketYaz(
          ad: hareket.ad,
          kasGrubu: hareket.kasGrubu,
          tur: hareket.tur,
          tekDambil: hareket.tekDambil,
          artisAdimi: hareket.artisAdimi,
          not: yeni,
          arsivlendi: hareket.arsivlendi,
        ),
      );
      for (final x in _a.hareketler.where((x) => x.hareketId == h.hareketId)) {
        x.not = yeni;
      }
      await _repo.kaydet(_a);
    });
    haberVer();
    return hata;
  }

  // ---- The workout ----

  Future<String?> bilgiKaydet({required DateTime gun, DateTime? baslangic, DateTime? bitis, String? not}) =>
      _yap(() => _repo.bilgiKaydet(_a, gun: gun, baslangic: baslangic, bitis: bitis, not: not));

  Future<String?> gunOlarakKaydet(String ad) => dene(() => _repo.gunOlarakKaydet(id, ad));

  Future<String?> sil() => dene(() => _repo.sil(_a));

  /// Whether finishing should ask about updating the planned day.
  Future<bool> gunFarkli() async {
    final gun = await _repo.gunu(_a);
    return gun != null && yapiDegisti(_a, gun);
  }

  Future<(BitirmeSonucu?, String?)> bitir({bool gunuGuncelle = false}) async {
    BitirmeSonucu? sonuc;
    final hata = await dene(() async => sonuc = await _repo.bitir(_a, gunuGuncelle: gunuGuncelle));
    return (sonuc, hata);
  }
}
