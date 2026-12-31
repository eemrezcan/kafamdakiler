import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../../utils/aliskanlik_gunu.dart';
import '../../utils/olcum_metinleri.dart';
import '../../utils/spor_hesap.dart';
import '../models/kilo.dart';
import '../services/api_service.dart';
import '../services/database/app_database.dart';
import 'esitleyici.dart';
import 'olcum_gonderimi.dart';
import 'olcum_kuyrugu.dart';
import 'olcum_onbellek.dart';

/// What the weight screens show.
class KiloGorunumu {
  const KiloGorunumu({this.olcumler = const [], this.hedefKg, this.egilim, this.cevrimdisi = false, this.bilinmiyor = false});

  /// Newest first, with the writes that still wait laid over.
  final List<KiloOlcumu> olcumler;
  final double? hedefKg;
  final KiloEgilimi? egilim;
  final bool cevrimdisi;

  /// The phone never read the server's list, and has nothing of its own to show either.
  final bool bilinmiyor;

  KiloOlcumu? get son => olcumler.firstOrNull;
}

class KiloHatasi implements Exception {
  const KiloHatasi(this.mesaj);

  final String mesaj;

  @override
  String toString() => mesaj;
}

const enAzKg = 20.0;
const enCokKg = 400.0;

/// The measurement a number is compared with ("82 yerine 92 yazdın, doğru mu?"): the latest up to that day, another day's
/// first. Returns it when the number is more than 5% away from it.
double? sapanOnceki(List<KiloOlcumu> olcumler, DateTime tarih, double kg) {
  final gun = yalnizGun(tarih);
  final once = olcumler.where((o) => !o.gun.isAfter(gun)).toList()..sort((a, b) => b.gun.compareTo(a.gun));
  final onceki = (once.where((o) => o.gun != gun).firstOrNull ?? once.firstOrNull)?.kg;
  return onceki != null && (kg - onceki).abs() > onceki * 0.05 ? onceki : null;
}

/// Weight (K-0048): one measurement a day, entered and corrected without a connection too.
class KiloRepository extends ChangeNotifier {
  KiloRepository({required this._api, required this._db, required Esitleyici esitleyici, DateTime Function()? simdi})
      : _esitleyici = esitleyici,
        _saat = simdi ?? DateTime.now {
    _kuyruk = OlcumKuyrugu(_db, esitleyici, _saat);
    _onbellek = OlcumOnbellegi(_db, _saat);
  }

  static const _uuid = Uuid();
  static const _turler = [BekleyenTur.kiloYaz, BekleyenTur.kiloDuzenle, BekleyenTur.kiloSil];

  final ApiService _api;
  final AppDatabase _db;
  final Esitleyici _esitleyici;
  final DateTime Function() _saat;
  late final OlcumKuyrugu _kuyruk;
  late final OlcumOnbellegi _onbellek;

  DateTime get bugun => aliskanlikGunu(_saat());

  Future<KiloGorunumu> yenile() async {
    await _esitleyici.gonderVeBekle();
    try {
      await _onbellek.yaz(kiloListeAnahtari, await _api.olcumOku('/api/kilo'));
      await _onbellek.yaz('kilo.hedef', await _api.olcumOku('/api/kilo/hedef'));
      await _onbellek.yaz('kilo.egilim', await _api.olcumOku('/api/kilo/egilim'));
    } on DioException catch (e) {
      if (!baglantiYok(e)) rethrow;
      return yerel(cevrimdisi: true);
    }
    return yerel();
  }

  /// The cache with the waiting writes; no network.
  Future<KiloGorunumu> yerel({bool cevrimdisi = false}) async {
    final liste = await _onbellekListesi();
    for (final b in await _kuyruk.kayitlar(_turler)) {
      if (b.gonderildi || b.hata != null) continue;
      final kg = (OlcumKuyrugu.govde(b)['kg'] as num?)?.toDouble();
      final i = liste.indexWhere((o) => o.id == b.hedefId);
      switch (b.tur) {
        case BekleyenTur.kiloYaz:
          final gun = tarihCoz(b.tarih!);
          // A day the server already has keeps its id: an edit or a deletion goes to that record.
          final ayni = liste.indexWhere((o) => o.gun == gun);
          if (ayni >= 0) {
            liste[ayni] = KiloOlcumu(id: liste[ayni].id, gun: gun, kg: kg!);
          } else {
            liste.add(KiloOlcumu(id: b.hedefId, gun: gun, kg: kg!));
          }
        case BekleyenTur.kiloDuzenle:
          if (i >= 0) liste[i] = KiloOlcumu(id: b.hedefId, gun: tarihCoz(b.tarih!), kg: kg!);
        default:
          if (i >= 0) liste.removeAt(i);
      }
    }
    liste.sort((a, b) => b.gun.compareTo(a.gun));

    final hedef = await _onbellek.oku('kilo.hedef') as Map?;
    final egilim = await _onbellek.oku('kilo.egilim') as Map?;
    return KiloGorunumu(
      olcumler: liste,
      hedefKg: (hedef?['kg'] as num?)?.toDouble(),
      egilim: egilim == null ? null : KiloEgilimi.fromJson(Map<String, dynamic>.from(egilim)),
      cevrimdisi: cevrimdisi,
      bilinmiyor: liste.isEmpty && await _onbellek.oku(kiloListeAnahtari) == null,
    );
  }

  Future<List<KiloOlcumu>> _onbellekListesi() async => olcumListesi(await _onbellek.oku(kiloListeAnahtari), KiloOlcumu.fromJson);

  void _denetle(DateTime gun, double kg) {
    if (kg < enAzKg || kg > enCokKg) throw const KiloHatasi('Kilo 20 ile 400 arasında olmalı.');
    if (!enCokIkiHane(kg)) throw const KiloHatasi('Kilo en çok iki ondalıklı olabilir.');
    if (gun.isAfter(bugun)) throw const KiloHatasi('Gelecek bir güne ölçüm yazılamaz.');
  }

  /// Queued writes of the day that never left the phone: a new value or a deletion replaces them.
  Future<List<BekleyenIslemlerData>> _gununBekleyenleri(DateTime gun) async => [
        for (final b in await _kuyruk.kayitlar([BekleyenTur.kiloYaz], tarih: tarihMetni(gun)))
          if (!b.gonderildi && OlcumKuyrugu.degistirilebilir(b)) b,
      ];

  /// Writes the weight of [gun]; a day that has one is overwritten. Returns the sentence for the user.
  Future<String> kaydet(DateTime tarih, double kg) async {
    final gun = yalnizGun(tarih);
    _denetle(gun, kg);
    final eski = (await yerel()).olcumler.where((o) => o.gun == gun).firstOrNull;
    await _kuyruk.islem(() async {
      final bekleyen = (await _gununBekleyenleri(gun)).lastOrNull;
      if (bekleyen == null) {
        await _kuyruk.ekle(BekleyenTur.kiloYaz, _uuid.v7(), {'kg': kg}, tarih: tarihMetni(gun));
      } else {
        await _kuyruk.degistir(bekleyen, {'kg': kg});
      }
    });
    notifyListeners();
    if (eski == null) return 'Kilo kaydedildi';
    final hangi = gun == bugun ? 'Bugünün' : '${tarihAdi(gun, bugun)} gününün';
    return '$hangi ölçümü güncellendi: ${ondalik(eski.kg)} → ${kgMetni(kg)}';
  }

  Future<void> duzenle(KiloOlcumu eski, {required DateTime gun, required double kg}) async {
    gun = yalnizGun(gun);
    _denetle(gun, kg);
    if ((await yerel()).olcumler.any((o) => o.gun == gun && o.id != eski.id)) {
      throw const KiloHatasi('O günde başka bir ölçüm var; onu düzenle ya da sil.');
    }
    final sunucuda = await _sunucuda(eski.id);
    await _kuyruk.islem(() async {
      await _kuyruk.dus([
        ...await _gununBekleyenleri(eski.gun),
        for (final b in await _kuyruk.kayitlar([BekleyenTur.kiloDuzenle], hedefId: eski.id))
          if (!b.gonderildi && OlcumKuyrugu.degistirilebilir(b)) b,
      ]);
      await _kuyruk.ekle(
        sunucuda ? BekleyenTur.kiloDuzenle : BekleyenTur.kiloYaz,
        eski.id,
        {'kg': kg},
        tarih: tarihMetni(gun),
      );
    });
    notifyListeners();
  }

  Future<void> sil(KiloOlcumu olcum) async {
    final sunucuda = await _sunucuda(olcum.id);
    await _kuyruk.islem(() async {
      await _kuyruk.dus([
        ...await _gununBekleyenleri(olcum.gun),
        for (final b in await _kuyruk.kayitlar(_turler, hedefId: olcum.id))
          if (!b.gonderildi && OlcumKuyrugu.degistirilebilir(b)) b,
      ]);
      if (sunucuda) await _kuyruk.ekle(BekleyenTur.kiloSil, olcum.id, const {});
    });
    notifyListeners();
  }

  /// Whether the server has the record, or may have it.
  Future<bool> _sunucuda(String id) async =>
      (await _onbellekListesi()).any((o) => o.id == id) ||
      (await _kuyruk.kayitlar([BekleyenTur.kiloYaz], hedefId: id)).any(OlcumKuyrugu.ulasmis);

  /// The target weight needs a connection; null takes it away.
  Future<void> hedefKaydet(double? kg) async {
    if (kg != null && (kg < enAzKg || kg > enCokKg)) throw const KiloHatasi('Hedef 20 ile 400 arasında olmalı.');
    await _onbellek.yaz('kilo.hedef', await _api.olcumGuncelle('/api/kilo/hedef', {'kg': kg}));
    notifyListeners();
  }

  /// The last chart of the range is kept, so it shows offline.
  Future<OlcumCevabi<KiloGrafik>> grafik(String aralik) => _onbellek.getir(
        _api,
        'kilo.grafik/$aralik',
        '/api/kilo/grafik',
        (j) => KiloGrafik.fromJson(Map<String, dynamic>.from(j as Map)),
        sorgu: {'aralik': aralik},
      );
}
