import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../data/models/gun_gorunum.dart';
import '../../data/repositories/esitleyici.dart';
import '../../data/repositories/gun_repository.dart';

/// The new order of a day's to-dos without an hour after the row at [eski] was dropped at [yeni] (Flutter's `onReorderItem` numbers: [yeni] is the place after the row was taken out), as
/// their `m:` ids first to last; null when that row cannot be moved or the order does not change. A priority group stays together:
/// a row dropped among another group's rows is put back among its own, at the place that matches.
List<String>? siraHesapla(List<Yapilacak> ogeler, int eski, int yeni) {
  if (eski < 0 || eski >= ogeler.length || !ogeler[eski].siralanabilir) return null;
  final tasinan = ogeler[eski];
  final kopya = [...ogeler]..removeAt(eski);
  kopya.insert(yeni.clamp(0, kopya.length), tasinan);
  final adaylar = [for (final o in kopya) if (o.siralanabilir) o];
  final sirali = [for (final (i, o) in adaylar.indexed) (o: o, i: i)]
    ..sort((a, b) {
      final c = oncelikSirasi(a.o.oncelik).compareTo(oncelikSirasi(b.o.oncelik));
      return c != 0 ? c : a.i.compareTo(b.i);
    });
  final yeniSira = [for (final x in sirali) x.o.kimlik];
  final eskiSira = [for (final o in ogeler) if (o.siralanabilir) o.kimlik];
  return yeniSira.join('|') == eskiSira.join('|') ? null : yeniSira;
}

/// One day of the day view, for Bugün and for the day list of Takvim (K-0024, sözleşme §1).
///
/// Writes go to the phone's queue first and the day is shown again from the cache with the queue on top; the sender runs in
/// the background. The first load shows a skeleton, a refresh keeps the day on screen.
class GunViewModel extends ChangeNotifier {
  GunViewModel({required this._repo, required this._esitleyici, DateTime? tarih})
      : _tarih = tarih ?? _repo.bugun,
        _gorulenGonderim = _esitleyici.gonderimSayisi,
        _gorulenSurum = _repo.sunucuSurumu {
    _repo.addListener(_yerelYenile);
    _esitleyici.addListener(_kuyrukDegisti);
  }

  final GunRepository _repo;
  final Esitleyici _esitleyici;
  int _gorulenGonderim;
  int _gorulenSurum;
  var _kapandi = false;

  DateTime _tarih;
  DateTime get tarih => _tarih;

  /// The clock, for the "now" line of the schedule.
  DateTime get simdi => _repo.simdi;

  /// Today by the shared rule (the day turns at 05:00).
  DateTime get bugun => _repo.bugun;

  /// True while the view shows today (the day's own rows and the "left over" band belong to it).
  bool get bugunMu => _tarih == _repo.bugun;

  var _saatSaat = false;

  /// True while the rows are shown hour by hour instead of as a list (Bugün and Takvim's chosen day share the choice).
  bool get saatSaat => _saatSaat;
  set saatSaat(bool v) {
    if (v == _saatSaat) return;
    _saatSaat = v;
    notifyListeners();
  }

  GunGorunum? _gun;
  GunGorunum? get gun => _gun;

  bool _yukleniyor = false;
  bool get yukleniyor => _yukleniyor;

  bool _cevrimdisi = false;
  bool get cevrimdisi => _cevrimdisi;

  String? _hata;
  String? get hata => _hata;

  /// Which load is the latest: an answer that arrives after the person moved to another day is dropped.
  var _istekNo = 0;

  /// Sends what is queued, then reads the day.
  Future<void> yukle() async {
    final no = ++_istekNo;
    _yukleniyor = true;
    _hata = null;
    notifyListeners();
    try {
      await _esitleyici.gonder();
      final sonuc = await _repo.oku(_tarih);
      if (no == _istekNo) {
        _gun = sonuc.gun;
        _cevrimdisi = sonuc.cevrimdisi;
      }
    } on DioException catch (e) {
      if (no == _istekNo) {
        _hata = e.response != null
            ? 'Gün alınamadı (sunucu hatası ${e.response!.statusCode}). Aşağı çekip tekrar dene.'
            : 'Gün alınamadı. İnternet bağlantını kontrol edip tekrar dene.';
      }
    } finally {
      if (no == _istekNo) _yukleniyor = false;
      if (!_kapandi) notifyListeners();
    }
  }

  /// Shows another day: the cached copy at once when there is one, then the server's.
  Future<void> tarihDegistir(DateTime tarih) async {
    if (tarih == _tarih) return;
    _tarih = tarih;
    _gun = null;
    _hata = null;
    notifyListeners();
    await _yerelYenile();
    await yukle();
  }

  Future<void> _yerelYenile() async {
    final yerel = await _repo.yerel(_tarih);
    if (_kapandi) return;
    if (yerel != null) {
      _gun = yerel;
      notifyListeners();
    }
    if (_repo.sunucuSurumu != _gorulenSurum) {
      _gorulenSurum = _repo.sunucuSurumu;
      await yukle();
    }
  }

  var _gorulenTik = 0;

  void _kuyrukDegisti() {
    final tik = _esitleyici.tikDegisimi;
    // An answered tick made on another screen (the notification list) shows here at once, offline too.
    final tikDegisti = tik != _gorulenTik;
    _gorulenTik = tik;
    if (_esitleyici.gonderimSayisi != _gorulenGonderim) {
      _gorulenGonderim = _esitleyici.gonderimSayisi;
      yukle();
    } else if (tikDegisti) {
      unawaited(_yerelYenile());
    }
  }

  // Writes.

  /// "Yaptım" on [oge] (or taking it back); see [GunRepository.yaptim]. [sureDk] is the real time entered with the tick.
  Future<String?> yaptim(Yapilacak oge, {int? sureDk, TikSecimi? secim}) async {
    final kayit = await _repo.yaptim(_tarih, oge, sureDk: sureDk, secim: secim);
    unawaited(_esitleyici.gonder());
    return kayit;
  }

  /// "Geri al" of a "bugünlük" tick.
  Future<void> yaptimGeriAl(String kayitId) async {
    await _repo.yaptimGeriAl(kayitId);
    unawaited(_esitleyici.gonder());
  }

  /// A new row on [tarih] (the shown day when none is given).
  Future<void> ogeEkle(YeniOgeYaz yaz, {DateTime? tarih}) async {
    await _repo.ogeEkle(tarih ?? _tarih, yaz);
    unawaited(_esitleyici.gonder());
  }

  /// Changes the to-do [oge]'s own fields.
  Future<void> ogeDuzenle(Yapilacak oge, OgeDuzenle duzenle) async {
    await _repo.ogeDuzenle(_tarih, oge, duzenle);
    unawaited(_esitleyici.gonder());
  }

  Future<void> ogeSil(Yapilacak oge) async {
    await _repo.ogeSil(_tarih, oge);
    unawaited(_esitleyici.gonder());
  }

  /// "Bugüne çek": the task row [oge] becomes a to-do of the shown day.
  Future<void> bugunCek(Yapilacak oge) async {
    await _repo.bugunCek(_tarih, oge);
    unawaited(_esitleyici.gonder());
  }

  /// A drag in the list: the row at [eski] was dropped at [yeni] (Flutter's `onReorderItem` numbers: [yeni] is the place after the row was taken out). Only a to-do without an hour moves,
  /// and it stays in its priority group; the new order of those to-dos is kept and sent in one write.
  Future<void> yerDegistir(int eski, int yeni) async {
    final g = _gun;
    if (g == null) return;
    final sira = siraHesapla(g.ogeler, eski, yeni);
    if (sira == null) return;
    await _repo.sirala(_tarih, sira);
    unawaited(_esitleyici.gonder());
  }

  /// The block of [oge] was dropped at [dakika] past midnight (the schedule): its hour becomes that, rounded to [adim] minutes.
  Future<void> saatDegistir(Yapilacak oge, int dakika, {int adim = 15}) {
    final yuvarlak = ((dakika / adim).round() * adim).clamp(0, 24 * 60 - adim);
    return ogeDuzenle(oge, _duzenle(oge, saat: dakikaSaat(yuvarlak)));
  }

  /// The end of the block of [oge] was dragged: its estimate becomes [dakika] (kept inside what the API takes).
  Future<void> sureDegistir(Yapilacak oge, int dakika, {int adim = 15}) {
    final yuvarlak = ((dakika / adim).round() * adim).clamp(adim, 720);
    return ogeDuzenle(oge, _duzenle(oge, tahminDk: yuvarlak));
  }

  OgeDuzenle _duzenle(Yapilacak o, {String? saat, int? tahminDk}) => OgeDuzenle(
        baslik: o.baslik,
        saat: saat ?? o.saat,
        tahminDk: tahminDk ?? o.tahminDk,
        sureDk: o.sureDk,
        proje: o.proje,
        oncelik: o.oncelik,
      );

  Future<void> hatirlaticiYaz(Yapilacak oge, HatirlaticiGovde govde) async {
    await _repo.hatirlaticiYaz(_tarih, oge, govde);
    unawaited(_esitleyici.gonder());
  }

  Future<void> hatirlaticiSil(Yapilacak oge) async {
    await _repo.hatirlaticiSil(_tarih, oge);
    unawaited(_esitleyici.gonder());
  }

  Future<void> yarinaDevret(Iterable<Yapilacak> ogeler) async {
    await _repo.yarinaDevret(_tarih, ogeler);
    unawaited(_esitleyici.gonder());
  }

  Future<void> bugunAl(DundenKalan d) async {
    await _repo.bugunAl(_tarih, d);
    unawaited(_esitleyici.gonder());
  }

  Future<void> dundenBirak(DundenKalan d) async {
    await _repo.dundenBirak(_tarih, d);
    unawaited(_esitleyici.gonder());
  }

  @override
  void dispose() {
    _kapandi = true;
    _repo.removeListener(_yerelYenile);
    _esitleyici.removeListener(_kuyrukDegisti);
    super.dispose();
  }
}
