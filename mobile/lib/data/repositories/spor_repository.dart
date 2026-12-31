import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../../utils/aliskanlik_gunu.dart';
import '../../utils/spor_hesap.dart';
import '../models/spor.dart';
import '../services/api_service.dart';
import '../services/database/app_database.dart';
import 'esitleyici.dart';
import 'olcum_kuyrugu.dart';
import 'olcum_onbellek.dart';

/// What the start screen of the workouts shows.
class SporGorunumu {
  const SporGorunumu({
    this.acik,
    this.siradakiGunId,
    this.gunler = const [],
    this.gecmis = const [],
    this.buHafta = 0,
    this.cevrimdisi = false,
    this.bilinmiyor = false,
  });

  /// The unfinished workout on the phone.
  final Antrenman? acik;
  final String? siradakiGunId;

  /// The planned days outside the archive, in their order.
  final List<AntrenmanGunu> gunler;

  /// Finished workouts, newest first.
  final List<AntrenmanOzeti> gecmis;
  final int buHafta;
  final bool cevrimdisi;

  /// The phone never read the server's list, and has nothing of its own to show either.
  final bool bilinmiyor;

  AntrenmanOzeti? get son => gecmis.firstOrNull;
  AntrenmanGunu? get siradaki => gunler.where((g) => g.id == siradakiGunId).firstOrNull;
}

class BitirmeSonucu {
  const BitirmeSonucu({required this.kaydedildi, this.atilanSet = 0, this.gunGuncellendi = false});

  final bool kaydedildi;
  final int atilanSet;
  final bool gunGuncellendi;
}

/// A rule of the phone that stops an action; [mesaj] is for the user.
class SporHatasi implements Exception {
  const SporHatasi(this.mesaj);

  final String mesaj;

  @override
  String toString() => mesaj;
}

/// Workouts (K-0048). The workout being done lives in the phone's database and every change is written there first; the
/// server gets the start and each confirmed set while it is open, and the whole workout in one request when it is
/// finished, so a connection is never needed. Days and exercises are managed online.
///
/// Listeners are told when something the screens show changed.
class SporRepository extends ChangeNotifier {
  SporRepository({required this._api, required this._db, required Esitleyici esitleyici, DateTime Function()? simdi})
      : _esitleyici = esitleyici,
        _saat = simdi ?? DateTime.now {
    _kuyruk = OlcumKuyrugu(_db, esitleyici, _saat);
    _onbellek = OlcumOnbellegi(_db, _saat);
  }

  static const _uuid = Uuid();
  static const _yol = '/api/spor';

  final ApiService _api;
  final AppDatabase _db;
  final Esitleyici _esitleyici;
  final DateTime Function() _saat;
  late final OlcumKuyrugu _kuyruk;
  late final OlcumOnbellegi _onbellek;

  DateTime get bugun => aliskanlikGunu(_saat());
  DateTime get simdi => _saat().toUtc();

  Future<void> _sira = Future.value();

  /// One change after another: a set confirmed while the one before is still being written must not overtake it.
  Future<T> _sirayla<T>(Future<T> Function() is_) {
    final sonuc = _sira.then((_) => is_());
    _sira = sonuc.then((_) {}, onError: (_) {});
    return sonuc;
  }

  /// Completes when the changes made so far are on the phone's disk.
  Future<void> yazilanlariBekle() => _sira;

  // ---- The workouts on the phone ----

  Future<List<Antrenman>> _belgeler() async {
    final satirlar = await _db.select(_db.antrenmanKayitlari).get();
    return [for (final s in satirlar) Antrenman.fromJson(jsonDecode(s.govde) as Map<String, dynamic>)]..sort(yeniOnce);
  }

  Future<Antrenman?> _belge(String id) async {
    final satir = await (_db.select(_db.antrenmanKayitlari)..where((t) => t.id.equals(id))).getSingleOrNull();
    return satir == null ? null : Antrenman.fromJson(jsonDecode(satir.govde) as Map<String, dynamic>);
  }

  Future<void> _belgeYaz(Antrenman a) => _db
      .into(_db.antrenmanKayitlari)
      .insertOnConflictUpdate(AntrenmanKayitlariCompanion.insert(id: a.id, govde: jsonEncode(a.toJson())));

  Future<void> _belgeSil(String id) => (_db.delete(_db.antrenmanKayitlari)..where((t) => t.id.equals(id))).go();

  /// Ids of the workouts deleted on the phone (a refused deletion brings the workout back).
  Future<Set<String>> _silinenler() async => {
        for (final b in await _kuyruk.kayitlar([BekleyenTur.antrenmanSil]))
          if (b.hata == null) b.hedefId,
      };

  Future<Antrenman?> _acikBelge() async {
    final silinen = await _silinenler();
    final acik = (await _belgeler()).where((a) => !a.bitti && !silinen.contains(a.id));
    return acik.where((a) => a.degisti).firstOrNull ?? acik.firstOrNull;
  }

  // ---- Reading ----

  Future<T?> _onbellekten<T>(String anahtar, T Function(Object? json) cevir) async {
    final json = await _onbellek.oku(anahtar);
    return json == null ? null : cevir(json);
  }

  Future<List<AntrenmanGunu>> _onbellekGunleri() async => (await _onbellekten(
        'spor.gunler',
        (j) => olcumListesi(j, AntrenmanGunu.fromJson),
      ))
          ?.where((g) => !g.arsivlendi)
          .toList() ??
      [];

  /// Sends what waits, reads the server and returns [yerel]; without a connection what the phone has.
  Future<SporGorunumu> yenile() async {
    await _esitleyici.gonderVeBekle();
    try {
      await _sirayla(_sunucudanAl);
    } on DioException catch (e) {
      if (!baglantiYok(e)) rethrow;
      return yerel(cevrimdisi: true);
    }
    return yerel();
  }

  Future<Object?> _cek(String anahtar, String yol, {Map<String, dynamic>? sorgu}) async {
    final veri = await _api.olcumOku(yol, sorgu: sorgu);
    await _onbellek.yaz(anahtar, veri);
    return veri;
  }

  Future<void> _sunucudanAl() async {
    final durum = SporDurumu.fromJson(Map<String, dynamic>.from(await _cek('spor.durum', '$_yol/durum') as Map));
    final gunler = olcumListesi(await _cek('spor.gunler', '$_yol/gunler'), AntrenmanGunu.fromJson);
    await _cek('spor.hareketler', '$_yol/hareketler');
    await _cek('spor.ozetler', '$_yol/antrenmanlar', sorgu: {'adet': 500});
    for (final g in gunler) {
      try {
        await _cek('spor.hazirlik/${g.id}', '$_yol/gunler/${g.id}/hazirlik');
      } on DioException catch (e) {
        if (e.response?.statusCode != 404) rethrow; // deleted meanwhile
      }
    }
    await _acigiAl(durum);
    await _temizle(durum);
  }

  Antrenman _sunucuBelgesi(Object? json) {
    final a = Antrenman.fromJson(Map<String, dynamic>.from(json as Map))..sunucudan = true;
    a.ayna = !a.bitti;
    for (final h in a.hareketler) {
      for (final s in h.setler) {
        s.sunucuda = true;
      }
    }
    return a;
  }

  /// The workout that is open on the server (started on the web) is kept on the phone, so it can be continued offline. A
  /// copy that was changed here wins over the server's.
  Future<void> _acigiAl(SporDurumu durum) async {
    final id = durum.acik?.id;
    if (id == null) return;
    final kayitlar = await _kuyruk.kayitlar([BekleyenTur.antrenmanSil, BekleyenTur.antrenmanBitir], hedefId: id);
    if (kayitlar.any((b) => b.hata == null && !b.gonderildi)) return;
    final yerelAcik = await _acikBelge();
    if (yerelAcik != null && yerelAcik.id != id) return;
    final yerelBelge = await _belge(id);
    if (yerelBelge != null && (yerelBelge.bitti || yerelBelge.degisti)) return;
    await _belgeYaz(_sunucuBelgesi(await _api.olcumOku('$_yol/antrenmanlar/$id')));
  }

  /// Drops the phone's copies the server has the whole of.
  Future<void> _temizle(SporDurumu durum) async {
    for (final a in await _belgeler()) {
      final kayitlar = await _kuyruk.kayitlar(
        [for (final t in BekleyenTur.values) if (t.index >= BekleyenTur.antrenmanBaslat.index && t.index <= BekleyenTur.antrenmanSil.index) t],
        hedefId: a.id,
      );
      if (kayitlar.any((b) => !b.gonderildi)) continue;
      if (a.bitti) {
        await _belgeSil(a.id);
      } else if (a.id != durum.acik?.id && (a.sunucudan || kayitlar.any((b) => b.tur == BekleyenTur.antrenmanBaslat))) {
        // Open on the phone, not the open one on the server any more: finished or deleted elsewhere.
        try {
          final sunucudaki = await _api.olcumOku('$_yol/antrenmanlar/${a.id}') as Map;
          if (sunucudaki['bitti'] == true) await _belgeSil(a.id);
        } on DioException catch (e) {
          if (e.response?.statusCode != 404) rethrow;
          await _belgeSil(a.id);
        }
      }
    }
  }

  /// The cache with what was done on the phone laid over it; no network.
  Future<SporGorunumu> yerel({bool cevrimdisi = false}) async {
    final gunler = await _onbellekGunleri();
    final durum = await _onbellekten('spor.durum', (j) => SporDurumu.fromJson(Map<String, dynamic>.from(j as Map)));
    final ozetler = await _onbellekten('spor.ozetler', (j) => olcumListesi(j, AntrenmanOzeti.fromJson)) ?? [];
    final silinen = await _silinenler();
    final biten = [
      for (final a in await _belgeler())
        if (a.bitti && !silinen.contains(a.id) && onayliSayisi(a) > 0) a,
    ];

    final yerelIdler = {for (final a in biten) a.id};
    final gecmis = [
      for (final o in ozetler)
        if (o.bitti && !yerelIdler.contains(o.id) && !silinen.contains(o.id)) o,
      for (final a in biten) _ozet(a),
    ]..sort((a, b) {
        final gun = b.gun.compareTo(a.gun);
        return gun != 0 ? gun : (b.baslangic ?? b.gun).compareTo(a.baslangic ?? a.gun);
      });

    // The server said whose turn it is; a workout it does not know yet moves the turn on.
    var siradaki = durum?.siradakiGunId;
    final sonGunlu = biten.where((a) => a.gunId != null).firstOrNull;
    final son = durum?.son;
    if (sonGunlu != null && (son == null || son.id == sonGunlu.id || !sonGunlu.gun.isBefore(son.gun))) {
      siradaki = siradakiGun(gunler, sonGunlu.gunId);
    }
    if (!gunler.any((g) => g.id == siradaki)) siradaki = siradakiGun(gunler, null);

    final bugunGunu = bugun;
    final pazartesi = DateTime.utc(bugunGunu.year, bugunGunu.month, bugunGunu.day - (bugunGunu.weekday - 1));
    return SporGorunumu(
      acik: await _acikBelge(),
      siradakiGunId: siradaki,
      gunler: gunler,
      gecmis: gecmis,
      buHafta: gecmis.where((a) => !a.gun.isBefore(pazartesi)).length,
      cevrimdisi: cevrimdisi,
      bilinmiyor: gecmis.isEmpty && await _onbellek.oku('spor.ozetler') == null,
    );
  }

  static AntrenmanOzeti _ozet(Antrenman a) => AntrenmanOzeti(
        id: a.id,
        gun: a.gun,
        gunAdi: a.gunAdi,
        baslangic: a.baslangic,
        bitis: a.bitis,
        hareketSayisi: a.hareketler.where((h) => h.setler.any((s) => s.onaylandi)).length,
        setSayisi: setSayisi(a),
        hacim: hacim(a),
      );

  /// One workout: the phone's copy, else the server's (kept for offline).
  Future<OlcumCevabi<Antrenman>> antrenman(String id) async {
    await _sira;
    final belge = await _belge(id);
    if (belge != null) return OlcumCevabi(belge);
    return _onbellek.getir(_api, 'spor.antrenman/$id', '$_yol/antrenmanlar/$id', _sunucuBelgesi);
  }

  // ---- Starting ----

  /// Starts the planned day [gunId], or an empty workout; with one already open that one is returned.
  Future<Antrenman> basla([String? gunId]) => _sirayla(() async {
        final acik = await _acikBelge();
        if (acik != null) return acik;
        final a = await _hazirla(gunId, bugun)
          ..baslangic = simdi
          ..ayna = true
          ..degisti = true;
        await _kuyruk.islem(() async {
          await _belgeYaz(a);
          await _kuyruk.ekle(BekleyenTur.antrenmanBaslat, a.id, {'istek': _baslatIstegi(a), 'ayna': true});
        });
        notifyListeners();
        return a;
      });

  /// A workout of an earlier day written down afterwards; it is sent when finished.
  Future<Antrenman> gecmisEkle(DateTime gun, String? gunId) => _sirayla(() async {
        if (await _acikBelge() != null) throw const SporHatasi('Açık bir antrenman var; önce onu bitir ya da sil.');
        final a = await _hazirla(gunId, yalnizGun(gun))..degisti = true;
        await _belgeYaz(a);
        notifyListeners();
        return a;
      });

  Map<String, dynamic> _baslatIstegi(Antrenman a) => {
        'id': a.id,
        'gunId': ?a.gunId,
        'gun': tarihMetni(a.gun),
        'baslangic': ?a.baslangic?.toIso8601String(),
        'not': ?a.not,
        'hareketler': [for (final h in a.hareketler) {..._satir(h), 'atlandi': h.atlandi, 'setler': const <Object>[]}],
      };

  static Map<String, dynamic> _satir(AntrenmanHareketi h) => {
        'id': h.id,
        'hareketId': h.hareketId,
        'hedefSet': ?h.hedefSet,
        'tekrarAlt': ?h.tekrarAlt,
        'tekrarUst': ?h.tekrarUst,
      };

  /// A new workout filled the way the server would fill it: out of the answer kept for the day, with what was done on the
  /// phone since laid over it.
  Future<Antrenman> _hazirla(String? gunId, DateTime gun) async {
    Antrenman a;
    if (gunId == null) {
      a = Antrenman(id: _uuid.v7(), gun: gun);
    } else {
      final hazir = await _hazirlik(gunId);
      a = hazir == null ? await _gunden(gunId, gun) : _kimliklendir(hazir, gun);
    }
    final biten = (await _belgeler()).where((b) => b.bitti).toList();
    yerelGecmisiUygula(a, biten);
    return a;
  }

  Future<Map<String, dynamic>?> _hazirlik(String gunId) async {
    final anahtar = 'spor.hazirlik/$gunId';
    var json = await _onbellek.oku(anahtar);
    if (json == null) {
      try {
        json = await _cek(anahtar, '$_yol/gunler/$gunId/hazirlik');
      } on DioException catch (e) {
        if (!baglantiYok(e)) rethrow;
      }
    }
    return json == null ? null : Map<String, dynamic>.from(json as Map);
  }

  /// Every start gets its own ids: the kept answer may be used more than once.
  Antrenman _kimliklendir(Map<String, dynamic> hazir, DateTime gun) {
    final a = Antrenman.fromJson({
      ...hazir,
      'id': _uuid.v7(),
      'gun': tarihMetni(gun),
      'baslangic': null,
      'hareketler': [
        for (final h in hazir['hareketler'] as List)
          {
            ...Map<String, dynamic>.from(h as Map),
            'id': _uuid.v7(),
            'setler': [
              for (final s in h['setler'] as List) {...Map<String, dynamic>.from(s as Map), 'id': _uuid.v7()},
            ],
          },
      ],
    });
    return a;
  }

  /// Without a prepared answer: the day's own exercises, the weights empty and the reps at the lower target.
  Future<Antrenman> _gunden(String gunId, DateTime gun) async {
    final sablon = (await _onbellekGunleri()).where((g) => g.id == gunId).firstOrNull;
    if (sablon == null) throw const SporHatasi('Bu gün telefonda yok; bağlantı gelince tekrar dene.');
    final hareketler = await _onbellekten('spor.hareketler', (j) => olcumListesi(j, Hareket.fromJson)) ?? [];
    final a = Antrenman(id: _uuid.v7(), gun: gun, gunId: gunId, gunAdi: sablon.ad);
    for (final g in sablon.hareketler.where((g) => !g.hareketArsivlendi)) {
      final h = hareketler.where((h) => h.id == g.hareketId).firstOrNull;
      final satir = _yeniSatir(
        h ?? Hareket(id: g.hareketId, ad: g.hareketAdi, kasGrubu: KasGrubu.diger, tur: g.tur),
        sira: a.hareketler.length + 1,
      )
        ..hedefSet = g.setSayisi
        ..tekrarAlt = g.tekrarAlt
        ..tekrarUst = g.tekrarUst;
      _setleriDoldur(satir, const [], isinma: g.isinmaSayisi, calisma: g.setSayisi);
      a.hareketler.add(satir);
    }
    return a;
  }

  static AntrenmanHareketi _yeniSatir(Hareket h, {required int sira}) => AntrenmanHareketi(
        id: _uuid.v7(),
        hareketId: h.id,
        ad: h.ad,
        kasGrubu: h.kasGrubu,
        tur: h.tur,
        tekDambil: h.tekDambil,
        artisAdimi: h.artisAdimi,
        not: h.not,
        sira: sira,
      );

  static void _setleriDoldur(AntrenmanHareketi h, List<AntrenmanSeti> kaynak, {required int isinma, required int calisma}) {
    for (var i = 0; i < isinma + calisma; i++) {
      final isinmaMi = i < isinma;
      final d = setDegeri(kaynak, isinma: isinmaMi, sira: isinmaMi ? i : i - isinma, tur: h.tur, hedef: h.tekrarAlt);
      h.setler.add(AntrenmanSeti(id: _uuid.v7(), sira: i + 1, isinma: isinmaMi, kilo: d.kilo, tekrar: d.tekrar, saniye: d.saniye));
    }
  }

  // ---- Changing a workout ----

  /// Keeps what was typed or confirmed in the set [s] of [h]. A confirmed set goes to the server; [onayKalkti] takes a set
  /// that was confirmed back from it.
  Future<void> setKaydet(Antrenman a, AntrenmanHareketi h, AntrenmanSeti s, {bool onayKalkti = false}) {
    a.degisti = true;
    final set = s.toJson()
      ..remove('sira')
      ..remove('sunucuda')
      ..removeWhere((_, v) => v == null);
    final satir = _satir(h);
    final sunucuda = s.sunucuda;
    return _degistir(a, () async {
      if (set['onaylandi'] == true) {
        await _setYaz(a, satir, set);
      } else if (onayKalkti) {
        await _setKaldir(a, set['id'] as String, sunucuda: sunucuda);
      }
    });
  }

  Future<void> setSil(Antrenman a, AntrenmanHareketi h, AntrenmanSeti s) {
    h.setler.removeWhere((x) => x.id == s.id);
    a.degisti = true;
    return _degistir(a, () => _setKaldir(a, s.id, sunucuda: s.sunucuda));
  }

  /// Puts a deleted set back at its place ("Geri al").
  Future<void> setGeriAl(Antrenman a, AntrenmanHareketi h, AntrenmanSeti s, int yer) {
    if (h.setler.any((x) => x.id == s.id)) return Future.value();
    h.setler.insert(yer.clamp(0, h.setler.length), s);
    s.sunucuda = false;
    return setKaydet(a, h, s);
  }

  /// Writes the workout and queues what the server has to hear of the change: [kuyrukla] unless the finishing request is
  /// still waiting (it is rewritten instead), and nothing for a past workout that is not finished yet.
  Future<void> _degistir(Antrenman a, Future<void> Function() kuyrukla) => _sirayla(() async {
        await _kuyruk.islem(() async {
          await _belgeYaz(a);
          if (await _bitirmeyiYenile(a)) return;
          if (a.ayna || a.bitti) await kuyrukla();
        });
        notifyListeners();
      });

  Future<void> _setYaz(Antrenman a, Map<String, dynamic> satir, Map<String, dynamic> set) async {
    final govde = {'ayna': !a.bitti, 'satir': satir, 'set': set};
    final kayitlar = await _kuyruk.kayitlar([BekleyenTur.antrenmanSet, BekleyenTur.antrenmanSetSil], hedefId: a.id);
    await _kuyruk.dus(kayitlar.where((b) =>
        b.tur == BekleyenTur.antrenmanSetSil && OlcumKuyrugu.govde(b)['setId'] == set['id'] && OlcumKuyrugu.degistirilebilir(b)));
    final bekleyen = kayitlar
        .where((b) =>
            b.tur == BekleyenTur.antrenmanSet &&
            (OlcumKuyrugu.govde(b)['set'] as Map)['id'] == set['id'] &&
            OlcumKuyrugu.degistirilebilir(b))
        .lastOrNull;
    if (bekleyen == null) {
      await _kuyruk.ekle(BekleyenTur.antrenmanSet, a.id, govde);
    } else {
      await _kuyruk.degistir(bekleyen, govde);
    }
  }

  /// Takes the set off the queue and, when the server has it or may have it, off the server too.
  Future<void> _setKaldir(Antrenman a, String setId, {required bool sunucuda}) async {
    final kayitlar = await _kuyruk.kayitlar([BekleyenTur.antrenmanSet, BekleyenTur.antrenmanBitir], hedefId: a.id);
    final setinkiler =
        kayitlar.where((b) => b.tur == BekleyenTur.antrenmanSet && (OlcumKuyrugu.govde(b)['set'] as Map)['id'] == setId).toList();
    await _kuyruk.dus(setinkiler.where(OlcumKuyrugu.degistirilebilir));
    final gitmis = sunucuda ||
        setinkiler.any(OlcumKuyrugu.ulasmis) ||
        kayitlar.any((b) => b.tur == BekleyenTur.antrenmanBitir && OlcumKuyrugu.ulasmis(b));
    if (gitmis) await _kuyruk.ekle(BekleyenTur.antrenmanSetSil, a.id, {'ayna': !a.bitti, 'setId': setId});
  }

  /// While a workout finished here has not reached the server, a correction writes the one request that carries it. With
  /// its last set deleted there is nothing to send ("Geri al" brings the request back).
  Future<bool> _bitirmeyiYenile(Antrenman a) async {
    if (!a.bitirildi) return false;
    final kayitlar = await _kuyruk.kayitlar(_antrenmanTurleri, hedefId: a.id);
    final bitirmeler = kayitlar.where((b) => b.tur == BekleyenTur.antrenmanBitir).toList();
    if (bitirmeler.any(OlcumKuyrugu.ulasmis)) return false;
    final bekleyen = bitirmeler.lastOrNull;
    final silmeler = kayitlar.where((b) => b.tur == BekleyenTur.antrenmanSil && OlcumKuyrugu.degistirilebilir(b));
    if (onayliSayisi(a) == 0) {
      if (bekleyen != null) await _kuyruk.dus([bekleyen]);
      // The open copy the server may have of it goes too.
      if (silmeler.isEmpty && (a.sunucudan || kayitlar.any((b) => OlcumKuyrugu.ulasmis(b)))) {
        await _kuyruk.ekle(BekleyenTur.antrenmanSil, a.id, const {});
      }
      return true;
    }
    // The request carries the whole workout: what waits behind it (written while it was in the air) is part of it now.
    await _kuyruk.dus([
      ...silmeler,
      ...kayitlar.where((b) =>
          b.tur != BekleyenTur.antrenmanBitir &&
          b.tur != BekleyenTur.antrenmanSil &&
          !b.gonderildi &&
          OlcumKuyrugu.degistirilebilir(b)),
    ]);
    if (bekleyen == null) {
      await _kuyruk.ekle(BekleyenTur.antrenmanBitir, a.id, {'istek': _bitirIstegi(a)});
    } else {
      await _kuyruk.degistir(bekleyen, {'istek': _bitirIstegi(a)});
    }
    return true;
  }

  Future<void> hareketSil(Antrenman a, AntrenmanHareketi h) {
    a.hareketler.removeWhere((x) => x.id == h.id);
    a.degisti = true;
    return _degistir(a, () => _satirKaldir(a, h.id));
  }

  Future<void> _satirKaldir(Antrenman a, String satirId) async {
    final kayitlar = await _kuyruk.kayitlar([BekleyenTur.antrenmanBaslat, BekleyenTur.antrenmanSet], hedefId: a.id);
    await _kuyruk.dus(kayitlar.where((b) =>
        b.tur == BekleyenTur.antrenmanSet &&
        (OlcumKuyrugu.govde(b)['satir'] as Map)['id'] == satirId &&
        OlcumKuyrugu.degistirilebilir(b)));
    final baslat = kayitlar.where((b) => b.tur == BekleyenTur.antrenmanBaslat && OlcumKuyrugu.degistirilebilir(b)).lastOrNull;
    if (baslat == null) {
      await _kuyruk.ekle(BekleyenTur.antrenmanHareketSil, a.id, {'ayna': !a.bitti, 'satirId': satirId});
    } else {
      // The server has not heard of the workout yet: the row is simply left out of the start.
      await _kuyruk.degistir(baslat, {'istek': _baslatIstegi(a), 'ayna': true});
    }
  }

  /// A change the server only learns of with the finished workout: skipping, the order, a set or an exercise that is not
  /// confirmed yet.
  Future<void> kaydet(Antrenman a) {
    a.degisti = true;
    return _degistir(a, () async {});
  }

  /// A new set of [h] with the values the last one has.
  Future<void> setEkle(Antrenman a, AntrenmanHareketi h, {bool isinma = false}) {
    final ayni = sirali(h.setler).where((s) => s.isinma == isinma).toList();
    if (ayni.length >= (isinma ? enCokIsinma : enCokSet)) {
      throw SporHatasi(isinma ? 'Bir harekette en çok $enCokIsinma ısınma seti olur.' : 'Bir harekette en çok $enCokSet set olur.');
    }
    final onceki = ayni.lastOrNull;
    final d = onceki == null
        ? setDegeri(const [], isinma: isinma, sira: 0, tur: h.tur, hedef: h.tekrarAlt)
        : (kilo: onceki.kilo, tekrar: onceki.tekrar, saniye: onceki.saniye);
    final s = AntrenmanSeti(
      id: _uuid.v7(),
      sira: 1 + h.setler.fold(0, (en, s) => s.sira > en ? s.sira : en),
      isinma: isinma,
      kilo: d.kilo,
      tekrar: d.tekrar,
      saniye: d.saniye,
    );
    h.setler.add(s);
    // A finished workout holds done sets only.
    if (a.bitti) {
      s
        ..onaylandi = true
        ..onayAni = a.baslangic ?? simdi;
      if (degerHatasi(h.tur, s, onayli: true) != null) s.onaylandi = false;
    }
    return a.bitti && s.onaylandi ? setKaydet(a, h, s) : kaydet(a);
  }

  /// The last time the [no]th row of [hareketId] was done (K-0048/m16), as its sets with whose they were: the phone's
  /// finished workouts first, then the server's history (kept for offline), then what was prepared for the days.
  Future<({GecenSefer? gecen, List<AntrenmanSeti> setler})> _kaynak(String hareketId, Antrenman a, int no) async {
    final biten = (await _belgeler()).where((b) => b.bitti && b.id != a.id).toList();
    final yerel = kaynakSatir(biten, hareketId, a.gunId, no);
    if (yerel != null) return (gecen: gecenSeferi(yerel.antrenman, yerel.setler), setler: yerel.setler);

    try {
      await _cek('spor.gecmis/$hareketId', '$_yol/hareketler/$hareketId/gecmis');
    } on DioException catch (e) {
      // A refusal (the exercise is gone) leaves the sets empty; so does being offline with nothing kept.
      if (!baglantiYok(e) && e.response?.statusCode != 404) rethrow;
    }
    final gecmis = (await _onbellekten('spor.gecmis/$hareketId', (j) => olcumListesi(j, HareketGecmisi.fromJson)) ?? [])
        .where((g) => g.antrenmanId != a.id)
        .toList();
    final ayniGun = gecmis.where((g) => a.gunAdi != null && g.gunAdi == a.gunAdi).toList();
    final adaylar = ayniGun.isNotEmpty ? ayniGun : gecmis;
    if (adaylar.isNotEmpty) return _gecmisSatiri(adaylar, hareketId, no);

    for (final g in await _onbellekGunleri()) {
      final hazir = await _onbellekten('spor.hazirlik/${g.id}', (j) => Antrenman.fromJson(Map<String, dynamic>.from(j as Map)));
      final satirlar = [
        for (final h in hazir?.hareketler ?? const <AntrenmanHareketi>[])
          if (h.hareketId == hareketId && h.gecenSefer != null) h,
      ];
      final gecen = (no < satirlar.length ? satirlar[no] : satirlar.firstOrNull)?.gecenSefer;
      if (gecen != null) return (gecen: gecen, setler: _gecenSetler(gecen.setler));
    }
    return (gecen: null, setler: const <AntrenmanSeti>[]);
  }

  /// The history lists the sets of a workout together; the rows are only apart in the workout itself. Offline without it
  /// the list is used as it is.
  Future<({GecenSefer? gecen, List<AntrenmanSeti> setler})> _gecmisSatiri(List<HareketGecmisi> adaylar, String hareketId, int no) async {
    // A later row may not be in the newest workout; a few older ones are looked at.
    for (final n in {no, 0}) {
      for (final g in adaylar.take(n == 0 ? 1 : 5)) {
        try {
          final detay = (await _onbellek.getir(_api, 'spor.antrenman/${g.antrenmanId}', '$_yol/antrenmanlar/${g.antrenmanId}', _sunucuBelgesi))
              .veri;
          final setler = onaylilar(detay, hareketId, n);
          if (setler.isNotEmpty) return (gecen: gecenSeferi(detay, setler), setler: setler);
        } on DioException catch (e) {
          if (!baglantiYok(e) && e.response?.statusCode != 404) rethrow;
        }
      }
    }
    final son = adaylar.first;
    final setler = _gecenSetler(son.setler);
    final calisma = [for (final s in son.setler) if (!s.isinma) s];
    return (gecen: calisma.isEmpty ? null : GecenSefer(antrenmanId: son.antrenmanId, gun: son.gun, setler: calisma), setler: setler);
  }

  static List<AntrenmanSeti> _gecenSetler(List<GecenSet> setler) =>
      [for (final s in setler) AntrenmanSeti(id: '', isinma: s.isinma, kilo: s.kilo, tekrar: s.tekrar, saniye: s.saniye, onaylandi: true)];

  /// "Hareket ekle" during a workout: as many sets as the last time, else three, with its values.
  Future<void> hareketEkle(Antrenman a, Hareket hareket) async {
    final (:gecen, setler: kaynak) = await _kaynak(hareket.id, a, a.hareketler.where((h) => h.hareketId == hareket.id).length);
    final satir = _yeniSatir(hareket, sira: 1 + a.hareketler.fold(0, (en, h) => h.sira > en ? h.sira : en))..gecenSefer = gecen;
    final calisma = kaynak.where((s) => !s.isinma).length;
    satir.hedefSet = calisma > 0 ? calisma : varsayilanSet;
    // A finished workout holds done sets only: its sets are added one by one.
    if (!a.bitti) {
      _setleriDoldur(satir, kaynak, isinma: kaynak.where((s) => s.isinma).length, calisma: satir.hedefSet!);
    }
    a.hareketler.add(satir);
    await kaydet(a);
  }

  /// "Bugünlük değiştir": another exercise in the same place with the same set counts, while nothing of it is confirmed.
  Future<void> hareketDegistir(Antrenman a, AntrenmanHareketi eski, Hareket yeni) async {
    if (eski.setler.any((s) => s.onaylandi)) {
      throw const SporHatasi('Onaylanmış seti olan hareket değiştirilemez; yeni hareket ekleyebilirsin.');
    }
    final no = a.hareketler.where((h) => h.hareketId == yeni.id && h.id != eski.id && h.sira < eski.sira).length;
    final (:gecen, setler: kaynak) = await _kaynak(yeni.id, a, no);
    final satir = _yeniSatir(yeni, sira: eski.sira)
      ..hedefSet = eski.hedefSet
      ..gecenSefer = gecen;
    // Reps and seconds are not the same target.
    if ((eski.tur == HareketTuru.sure) == (yeni.tur == HareketTuru.sure)) {
      satir
        ..tekrarAlt = eski.tekrarAlt
        ..tekrarUst = eski.tekrarUst;
    }
    _setleriDoldur(satir, kaynak, isinma: eski.setler.where((s) => s.isinma).length, calisma: eski.setler.where((s) => !s.isinma).length);
    final yer = a.hareketler.indexWhere((h) => h.id == eski.id);
    if (yer < 0) return;
    a.hareketler[yer] = satir;
    a.degisti = true;
    await _degistir(a, () => _satirKaldir(a, eski.id));
  }

  /// Day, times and note of the workout.
  Future<void> bilgiKaydet(Antrenman a, {required DateTime gun, DateTime? baslangic, DateTime? bitis, String? not}) {
    gun = yalnizGun(gun);
    if (gun.isAfter(bugun)) throw const SporHatasi('Gelecek bir güne antrenman yazılamaz.');
    if (baslangic != null && bitis != null && bitis.isBefore(baslangic)) {
      throw const SporHatasi('Bitiş, başlangıçtan önce olamaz.');
    }
    final sinir = simdi.add(const Duration(minutes: 5));
    if ((baslangic?.isAfter(sinir) ?? false) || (bitis?.isAfter(sinir) ?? false)) {
      throw const SporHatasi('Saat gelecekte olamaz.');
    }
    a
      ..gun = gun
      ..baslangic = baslangic
      ..bitis = a.bitti ? bitis : null
      ..not = (not == null || not.trim().isEmpty) ? null : not.trim()
      ..degisti = true;
    final istek = {
      'gun': tarihMetni(a.gun),
      'baslangic': a.baslangic?.toIso8601String(),
      'bitis': a.bitis?.toIso8601String(),
      'not': a.not,
    };
    return _degistir(a, () async {
      if (!a.bitti) {
        final baslat = (await _kuyruk.kayitlar([BekleyenTur.antrenmanBaslat], hedefId: a.id)).where(OlcumKuyrugu.degistirilebilir).lastOrNull;
        if (baslat != null) await _kuyruk.degistir(baslat, {'istek': _baslatIstegi(a), 'ayna': true});
        return;
      }
      final bekleyen = (await _kuyruk.kayitlar([BekleyenTur.antrenmanDuzenle], hedefId: a.id)).where(OlcumKuyrugu.degistirilebilir).lastOrNull;
      if (bekleyen == null) {
        await _kuyruk.ekle(BekleyenTur.antrenmanDuzenle, a.id, {'istek': istek});
      } else {
        await _kuyruk.degistir(bekleyen, {'istek': istek});
      }
    });
  }

  // ---- Finishing and deleting ----

  Map<String, dynamic> _bitirIstegi(Antrenman a) => {
        'id': a.id,
        'gunId': ?a.gunId,
        'gun': tarihMetni(a.gun),
        'baslangic': ?a.baslangic?.toIso8601String(),
        'bitti': true,
        'bitis': ?a.bitis?.toIso8601String(),
        'gunuGuncelle': a.gunuGuncelle,
        'not': ?a.not,
        'hareketler': [
          for (final h in [...a.hareketler]..sort((x, y) => x.sira.compareTo(y.sira)))
            if (h.setler.isNotEmpty)
              {
                ..._satir(h),
                'atlandi': h.atlandi,
                'setler': [
                  for (final s in sirali(h.setler))
                    {
                      'id': s.id,
                      'isinma': s.isinma,
                      'kilo': ?s.kilo,
                      'tekrar': ?s.tekrar,
                      'saniye': ?s.saniye,
                      'onaylandi': s.onaylandi,
                      'onayAni': ?s.onayAni?.toIso8601String(),
                    },
                ],
              },
        ],
      };

  /// The planned day of [a], when it has one the phone knows.
  Future<AntrenmanGunu?> gunu(Antrenman a) async => (await _onbellekGunleri()).where((g) => g.id == a.gunId).firstOrNull;

  /// Ends the workout. Without a confirmed set it is not kept; otherwise it goes to the server in one request, now or when
  /// there is a connection. [gunuGuncelle] writes today's exercises and set counts back to the planned day.
  Future<BitirmeSonucu> bitir(Antrenman a, {bool gunuGuncelle = false}) async {
    if (onayliSayisi(a) == 0) {
      await sil(a);
      return const BitirmeSonucu(kaydedildi: false);
    }
    final atilan = onaysizSayisi(a);
    final sablon = gunuGuncelle ? await gunu(a) : null;
    final basildi = simdi;
    final sonOnay = [for (final h in a.hareketler) for (final s in h.setler) if (s.onaylandi) s.onayAni ?? basildi]
        .reduce((x, y) => x.isAfter(y) ? x : y);
    final baslangic = a.baslangic;
    var bitis = baslangic == null ? null : bitisAni(basildi, sonOnay);
    if (bitis != null && bitis.isBefore(baslangic!)) bitis = baslangic;
    a
      ..bitti = true
      ..bitis = bitis
      ..gunuGuncelle = sablon != null
      ..bitirildi = true
      ..degisti = true;
    if (sablon == null) {
      // Only what was done is kept; with the day to update the whole plan of today has to be told.
      for (final h in a.hareketler) {
        h.setler.removeWhere((s) => !s.onaylandi);
      }
      a.hareketler.removeWhere((h) => h.setler.isEmpty);
    }

    await _sirayla(() async {
      await _kuyruk.islem(() async {
        final kayitlar = await _kuyruk.kayitlar(_antrenmanTurleri, hedefId: a.id);
        // The one request carries everything: what never left the phone goes away.
        await _kuyruk.dus(kayitlar.where((b) => !b.gonderildi && OlcumKuyrugu.degistirilebilir(b)));
        await _belgeYaz(a);
        await _kuyruk.ekle(BekleyenTur.antrenmanBitir, a.id, {'istek': _bitirIstegi(a)});
      });
      if (sablon != null) await _gunuOnbellekteGuncelle(gunuYaz(sablon, a));
      notifyListeners();
    });
    return BitirmeSonucu(kaydedildi: true, atilanSet: atilan, gunGuncellendi: sablon != null);
  }

  static final _antrenmanTurleri = [
    for (final t in BekleyenTur.values)
      if (t.index >= BekleyenTur.antrenmanBaslat.index && t.index <= BekleyenTur.antrenmanSil.index) t,
  ];

  Future<void> _gunuOnbellekteGuncelle(AntrenmanGunu yeni) async {
    final gunler = await _onbellekten('spor.gunler', (j) => olcumListesi(j, AntrenmanGunu.fromJson)) ?? [];
    await _onbellek.yaz('spor.gunler', [for (final g in gunler) (g.id == yeni.id ? yeni : g).toJson()]);
    // What was prepared belongs to the old day; a start builds it from the new one until the server is read again.
    await _onbellek.sil('spor.hazirlik/${yeni.id}');
  }

  /// Deletes a workout; the server is only told when it has it or may have it.
  Future<void> sil(Antrenman a) => _sirayla(() async {
        await _kuyruk.islem(() async {
          await _silKuyrukla(a.id, sunucuda: a.sunucudan);
          await _belgeSil(a.id);
        });
        await _onbellek.sil('spor.antrenman/${a.id}');
        notifyListeners();
      });

  Future<void> _silKuyrukla(String id, {required bool sunucuda}) async {
    final kayitlar = await _kuyruk.kayitlar(_antrenmanTurleri, hedefId: id);
    final gitmis = sunucuda || kayitlar.any(OlcumKuyrugu.ulasmis);
    await _kuyruk.dus(kayitlar.where((b) => !b.gonderildi && OlcumKuyrugu.degistirilebilir(b)));
    if (gitmis) await _kuyruk.ekle(BekleyenTur.antrenmanSil, id, const {});
  }

  // ---- Days, exercises and charts ----
  // Managing them needs a connection, like the habit forms; reading them does not.

  Future<OlcumCevabi<List<AntrenmanGunu>>> gunler({bool arsiv = false}) => _onbellek.getir(
        _api,
        arsiv ? 'spor.gunler.arsiv' : 'spor.gunler',
        '$_yol/gunler',
        (j) => olcumListesi(j, AntrenmanGunu.fromJson),
        sorgu: arsiv ? {'arsiv': true} : null,
      );

  Future<OlcumCevabi<AntrenmanGunu>> gunOku(String id) => _onbellek.getir(
        _api,
        'spor.gun/$id',
        '$_yol/gunler/$id',
        (j) => AntrenmanGunu.fromJson(Map<String, dynamic>.from(j as Map)),
      );

  Future<OlcumCevabi<List<Hareket>>> hareketler({bool arsiv = false}) => _onbellek.getir(
        _api,
        arsiv ? 'spor.hareketler.arsiv' : 'spor.hareketler',
        '$_yol/hareketler',
        (j) => olcumListesi(j, Hareket.fromJson),
        sorgu: arsiv ? {'arsiv': true} : null,
      );

  Future<OlcumCevabi<Hareket>> hareketOku(String id) => _onbellek.getir(
        _api,
        'spor.hareket/$id',
        '$_yol/hareketler/$id',
        (j) => Hareket.fromJson(Map<String, dynamic>.from(j as Map)),
      );

  Future<OlcumCevabi<List<HareketGecmisi>>> hareketGecmisi(String id) => _onbellek.getir(
        _api,
        'spor.gecmis/$id',
        '$_yol/hareketler/$id/gecmis',
        (j) => olcumListesi(j, HareketGecmisi.fromJson),
      );

  /// The last chart of the range is kept, so it shows offline.
  Future<OlcumCevabi<SporGrafik>> grafik(String aralik, {String? hareketId}) => _onbellek.getir(
        _api,
        'spor.grafik/$aralik/${hareketId ?? ''}',
        '$_yol/grafik',
        (j) => SporGrafik.fromJson(Map<String, dynamic>.from(j as Map)),
        sorgu: {'aralik': aralik, 'hareket': ?hareketId},
      );

  /// Adds a day ([id] null) or writes the whole of an existing one; [govde] is the API's body.
  Future<AntrenmanGunu> gunKaydet(String? id, Map<String, dynamic> govde) async {
    final yanit = id == null
        ? await _api.olcumGonder('$_yol/gunler', {'id': _uuid.v7(), ...govde})
        : await _api.olcumGuncelle('$_yol/gunler/$id', govde);
    final gun = AntrenmanGunu.fromJson(Map<String, dynamic>.from(yanit as Map));
    await _onbellek.sil('spor.hazirlik/${gun.id}');
    notifyListeners();
    return gun;
  }

  Future<void> gunSil(String id) async {
    await _api.olcumSil('$_yol/gunler/$id');
    await _onbellek.sil('spor.gun/$id');
    await _onbellek.sil('spor.hazirlik/$id');
    notifyListeners();
  }

  Future<void> gunSirala(List<String> idler) async {
    await _api.olcumGuncelle('$_yol/gunler/sira', {'idler': idler});
    notifyListeners();
  }

  Future<void> hareketKaydet(String? id, HareketYaz yaz) async {
    if (id == null) {
      await _api.olcumGonder('$_yol/hareketler', {...yaz.toJson(), 'id': _uuid.v7()});
    } else {
      await _api.olcumGuncelle('$_yol/hareketler/$id', yaz.toJson()..remove('id'));
    }
    notifyListeners();
  }

  Future<void> hareketiSil(String id) async {
    await _api.olcumSil('$_yol/hareketler/$id');
    await _onbellek.sil('spor.hareket/$id');
    notifyListeners();
  }

  Future<void> ornekleriEkle() async {
    await _api.olcumGonder('$_yol/hareketler/ornekler', const {});
    notifyListeners();
  }

  /// "Gün olarak kaydet": the server has to have the workout first.
  Future<void> gunOlarakKaydet(String antrenmanId, String ad) async {
    await _esitleyici.gonderVeBekle();
    await _api.olcumGonder('$_yol/antrenmanlar/$antrenmanId/gun-olarak-kaydet', {'ad': ad});
    notifyListeners();
  }
}
