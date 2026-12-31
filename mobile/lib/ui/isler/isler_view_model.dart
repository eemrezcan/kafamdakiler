import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../data/models/isler.dart';
import '../../data/repositories/esitleyici.dart';
import '../../data/repositories/isler_repository.dart';
import '../core/hata_metni.dart';

/// Why the list could not be read, in the words of the web page.
typedef IslerSorunu = ({String baslik, String metin});

IslerSorunu _sorun(DioException e) {
  final veri = e.response?.data;
  final ayrinti = veri is Map ? (veri['detail'] ?? veri['title']) as String? : null;
  return switch (e.response?.statusCode) {
    null => (baslik: 'İşler alınamadı.', metin: 'İnternet bağlantını kontrol edip tekrar dene.'),
    403 => (baslik: 'İşleri görme iznin yok.', metin: 'İzni Sahip hesabı açar.'),
    503 => (baslik: 'İkinci beyin bu bilgisayara bağlı değil.', metin: 'Projeler ve görevler beyinden okunur; bağlanınca burada görünür.'),
    502 || 504 => (baslik: 'Projeler şu an okunamadı.', metin: ayrinti ?? 'Beyin cevap vermedi.'),
    final kod => (baslik: 'Projeler şu an okunamadı.', metin: 'Sunucu hata verdi ($kod).'),
  };
}

/// The İşler tab (K-0046): the projects with their tasks, what is open on the screen, the hidden projects (Sahip) and the writes.
class IslerViewModel extends ChangeNotifier {
  IslerViewModel({required this._repo, required this._esitleyici, required this._sahip})
      : _gorulenGonderim = _esitleyici.gonderimSayisi,
        _gorulenEsitleme = _repo.esitlemeSayisi {
    _repo.addListener(_repoDegisti);
    _esitleyici.addListener(_kuyrukDegisti);
  }

  final IslerRepository _repo;
  final Esitleyici _esitleyici;
  final bool Function() _sahip;
  int _gorulenGonderim;
  int _gorulenEsitleme;
  var _istekNo = 0;
  var _kapandi = false;

  Isler? _isler;
  Isler? get isler => _isler;

  bool _yukleniyor = false;
  bool get yukleniyor => _yukleniyor;

  bool _cevrimdisi = false;
  bool get cevrimdisi => _cevrimdisi;

  IslerSorunu? _hata;
  IslerSorunu? get sorun => _hata;

  /// Null while they are not known (not read yet, or no connection).
  List<GizliProje>? _gizlenenler;
  List<GizliProje>? get gizlenenler => _gizlenenler;

  /// What is open: project keys, `<key>/bekleyen`, `<key>/yapilan` and `_gizlenenler`.
  Set<String>? _acik;
  bool acikMi(String anahtar) => _acik?.contains(anahtar) ?? false;

  Future<void> ac(String anahtar) async {
    final acik = _acik ??= {};
    if (!acik.remove(anahtar)) acik.add(anahtar);
    notifyListeners();
    await _repo.acikOlanlariYaz(acik);
  }

  /// The kept copy first, then what is queued is sent and the server is read.
  Future<void> yukle() async {
    final no = ++_istekNo;
    _yukleniyor = true;
    notifyListeners();
    try {
      _acik ??= await _repo.acikOlanlar();
      _isler ??= await _repo.yerel();
      if (_isler != null) _bildir();
      await _esitleyici.gonder();
      _gorulenGonderim = _esitleyici.gonderimSayisi;
      if (_sahip()) {
        try {
          _gizlenenler = await _repo.gizlenenler();
        } on DioException {
          _gizlenenler = null;
        }
      }
      final sonuc = await _repo.oku();
      if (no == _istekNo) {
        _isler = sonuc.isler;
        _cevrimdisi = sonuc.cevrimdisi;
        _hata = null;
      }
    } on DioException catch (e) {
      if (no == _istekNo) {
        _hata = _sorun(e);
        _cevrimdisi = false;
        // A permission that was taken back takes the list with it.
        if (e.response?.statusCode == 403) _isler = null;
      }
    } finally {
      if (no == _istekNo) _yukleniyor = false;
      _bildir();
    }
  }

  Future<void> _yerelYenile() async {
    final yerel = await _repo.yerel();
    if (yerel != null) _isler = yerel;
    _bildir();
  }

  /// The app came back or the connection did: the list is read again; any other change only needs the kept copy.
  void _repoDegisti() {
    if (_repo.esitlemeSayisi == _gorulenEsitleme) {
      unawaited(_yerelYenile());
    } else {
      _gorulenEsitleme = _repo.esitlemeSayisi;
      unawaited(yukle());
    }
  }

  void _kuyrukDegisti() {
    if (_esitleyici.gonderimSayisi == _gorulenGonderim) {
      unawaited(_yerelYenile());
    } else {
      _gorulenGonderim = _esitleyici.gonderimSayisi;
      unawaited(yukle());
    }
  }

  Future<void> bugunAl(IslerGorev g) async {
    await _repo.bugunAl(g);
    unawaited(_esitleyici.gonder());
  }

  Future<void> bugundenCikar(IslerGorev g) async {
    await _repo.bugundenCikar(g);
    unawaited(_esitleyici.gonder());
  }

  Future<void> gorevEkle({required String proje, required YeniGorev gorev}) async {
    await _repo.gorevEkle(proje: proje, gorev: gorev);
    unawaited(_esitleyici.gonder());
  }

  /// Hides the project; a sentence for the person when it did not happen.
  Future<String?> gizle(IslerProje p) async {
    try {
      await _repo.gizle(p.kimlik!);
    } on BekleyenYazmaVar {
      return 'Bu projede gönderilmeyi bekleyen kayıt var; internet gelip gönderilince gizleyebilirsin.';
    } on DioException catch (e) {
      return cevrimdisiHata(e) ? 'Çevrimdışısın; projeyi gizlemek için internet gerekiyor.' : hataMetni(e, islem: 'Proje gizlenemedi');
    }
    _gizlenenler = [...?_gizlenenler?.where((g) => g.kimlik != p.kimlik), GizliProje(kimlik: p.kimlik!, ad: p.ad)];
    await _yerelYenile();
    unawaited(yukle());
    return null;
  }

  Future<String?> geriAc(GizliProje p) async {
    try {
      await _repo.geriAc(p.kimlik);
    } on DioException catch (e) {
      return cevrimdisiHata(e) ? 'Çevrimdışısın; projeyi geri açmak için internet gerekiyor.' : hataMetni(e, islem: 'Proje geri açılamadı');
    }
    _gizlenenler = [...?_gizlenenler?.where((g) => g.kimlik != p.kimlik)];
    await yukle();
    return null;
  }

  void _bildir() {
    if (!_kapandi) notifyListeners();
  }

  @override
  void dispose() {
    _kapandi = true;
    _repo.removeListener(_repoDegisti);
    _esitleyici.removeListener(_kuyrukDegisti);
    super.dispose();
  }
}
