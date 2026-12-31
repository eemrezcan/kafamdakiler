import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kafamdakiler/data/models/spor.dart';
import 'package:kafamdakiler/data/repositories/esitleyici.dart';
import 'package:kafamdakiler/data/repositories/olcum_onbellek.dart';
import 'package:kafamdakiler/data/repositories/spor_repository.dart';
import 'package:kafamdakiler/data/services/api_service.dart';
import 'package:kafamdakiler/data/services/database/app_database.dart';

import 'sahte_olcum.dart';

void main() {
  late AppDatabase db;
  late SahteOlcum sunucu;
  late Esitleyici esitleyici;
  late SporRepository depo;
  // Thursday 31 December 2026, 18:00 in Istanbul.
  var an = DateTime.utc(2026, 12, 31, 15);

  (Esitleyici, SporRepository) kur() {
    final api = ApiService(Dio(BaseOptions(baseUrl: 'http://test'))..httpClientAdapter = sunucu.adapter);
    DateTime simdi() => an = an.add(const Duration(seconds: 1));
    final e = Esitleyici(api: api, db: db, simdi: simdi);
    return (e, SporRepository(api: api, db: db, esitleyici: e, simdi: simdi));
  }

  setUp(() async {
    an = DateTime.utc(2026, 12, 31, 15);
    db = AppDatabase(NativeDatabase.memory());
    sunucu = SahteOlcum();
    (esitleyici, depo) = kur();
    await depo.yenile(); // the days and their prepared workouts are now on the phone
  });
  /// Waits for the writes and for the sends they started, as the minutes between two taps would.
  Future<void> gonder() async {
    await depo.yazilanlariBekle();
    await esitleyici.gonderVeBekle();
  }

  tearDown(() async {
    await gonder();
    await db.close();
  });

  Future<List<BekleyenTur>> kuyruk() async => [for (final b in await esitleyici.bekleyenler(reddedilenler: true)) b.tur];

  Future<void> onayla(Antrenman a, int set, {double? kilo, int? tekrar}) async {
    final h = a.hareketler.first;
    final s = h.setler[set];
    s
      ..kilo = kilo ?? s.kilo
      ..tekrar = tekrar ?? s.tekrar
      ..onaylandi = true
      ..onayAni = an;
    await depo.setKaydet(a, h, s);
  }

  test('a workout done without a connection is sent once, whole, with its confirmed sets only', () async {
    sunucu.cevrimdisi = true;
    final a = await depo.basla('g1');
    await gonder();
    await onayla(a, 0);
    await onayla(a, 1, kilo: 62.5, tekrar: 8);
    await gonder();
    final sonuc = await depo.bitir(a);
    await gonder();

    expect(sonuc.kaydedildi, isTrue);
    expect(sonuc.atilanSet, 1);
    expect(await kuyruk(), [BekleyenTur.antrenmanBitir], reason: 'the finishing request carries everything');
    expect((await depo.yerel()).gecmis.first.setSayisi, 2, reason: 'the history shows it before it is sent');

    sunucu.cevrimdisi = false;
    await gonder();
    await gonder();

    expect(sunucu.yazmalar, ['POST /api/spor/antrenmanlar']);
    final govde = sunucu.govde('POST /api/spor/antrenmanlar') as Map;
    expect(govde['bitti'], isTrue);
    expect(govde['gunId'], 'g1');
    expect(govde['bitis'], isNotNull);
    expect(sunucu.setler(a.id), ['60.0×10', '62.5×8']);
    expect(await kuyruk(), isEmpty);
  });

  test('the workout reaches the server before its sets, and an unconfirmed set never does', () async {
    sunucu.cevrimdisi = true;
    final a = await depo.basla('g1');
    final h = a.hareketler.first;
    h.setler[2].kilo = 70; // typed, not confirmed
    await depo.setKaydet(a, h, h.setler[2]);
    await onayla(a, 0);
    await gonder();
    expect(sunucu.yazmalar, isEmpty);

    sunucu.cevrimdisi = false;
    await gonder();

    final satir = a.hareketler.first.id;
    expect(sunucu.yazmalar, [
      'POST /api/spor/antrenmanlar',
      'PUT /api/spor/setler/${h.setler[0].id}',
      'POST /api/spor/antrenmanlar/${a.id}/hareketler/$satir/setler',
    ]);
    final baslat = sunucu.govde('POST /api/spor/antrenmanlar') as Map;
    expect((baslat['hareketler'] as List).single['setler'], isEmpty);
    expect(sunucu.setler(a.id), ['60.0×10']);
  });

  test('a value changed before it was sent goes once, with its last value', () async {
    sunucu.cevrimdisi = true;
    final a = await depo.basla('g1');
    await onayla(a, 0);
    await onayla(a, 0, kilo: 65);
    sunucu.cevrimdisi = false;
    await gonder();

    expect(sunucu.yazmalar.where((y) => y.endsWith('/setler')), hasLength(1));
    expect(sunucu.setler(a.id), ['65.0×10']);
  });

  test('an unfinished workout is still there after the app is closed', () async {
    sunucu.cevrimdisi = true;
    final a = await depo.basla('g1');
    await onayla(a, 0, kilo: 65);
    await depo.yazilanlariBekle();

    final (_, yeni) = kur();
    final acik = (await yeni.yerel()).acik!;

    expect(acik.id, a.id);
    expect(acik.hareketler.first.setler.first.onaylandi, isTrue);
    expect(acik.hareketler.first.setler.first.kilo, 65);
    expect((await yeni.basla('g2')).id, a.id, reason: 'one open workout at a time');
  });

  test('"geçen sefer" shows offline and follows what was just done on the phone', () async {
    sunucu.cevrimdisi = true;
    final ilk = await depo.basla('g1');
    expect(ilk.hareketler.first.gecenSefer!.setler.first.kilo, 60);
    expect(ilk.hareketler.first.setler.first.kilo, 60, reason: 'the set comes filled');
    for (var i = 0; i < 3; i++) {
      await onayla(ilk, i, kilo: 62.5, tekrar: 10);
    }
    await depo.bitir(ilk);

    final sonraki = await depo.basla('g1');

    final h = sonraki.hareketler.first;
    expect(h.gecenSefer!.antrenmanId, ilk.id);
    expect(h.gecenSefer!.setler.map((s) => s.kilo), [62.5, 62.5, 62.5]);
    expect(h.setler.map((s) => (s.kilo, s.tekrar, s.onaylandi)).toSet(), {(62.5, 10, false)});
    expect(h.oneri!.kilo, 65, reason: 'every set reached the upper target');
    expect(h.id, isNot(ilk.hareketler.first.id));
  });

  test('the turn moves on after a workout the server does not know yet', () async {
    sunucu.cevrimdisi = true;
    expect((await depo.yerel()).siradaki!.ad, 'İtiş');
    final a = await depo.basla('g1');
    await onayla(a, 0);
    await depo.bitir(a);

    final gorunum = await depo.yerel();
    expect(gorunum.siradaki!.ad, 'Çekiş');
    expect(gorunum.buHafta, 2, reason: 'the cached one of Monday and this one');
  });

  test('deleting what never left the phone does not go to the server', () async {
    sunucu.cevrimdisi = true;
    final a = await depo.basla('g1');
    await gonder();
    await onayla(a, 0);
    await gonder();
    await depo.setSil(a, a.hareketler.first, a.hareketler.first.setler.first);
    await depo.sil(a);
    sunucu.cevrimdisi = false;
    await gonder();

    expect(sunucu.yazmalar, isEmpty);
    expect((await depo.yerel()).acik, isNull);
  });

  test('a set the server has is deleted there too, and "Geri al" brings it back', () async {
    final a = await depo.basla('g1');
    await onayla(a, 0);
    await gonder();
    final h = a.hareketler.first;
    final s = h.setler.first;

    await depo.setSil(a, h, s);
    await gonder();
    expect(sunucu.setler(a.id), isEmpty);

    await depo.setGeriAl(a, h, s, 0);
    await gonder();
    expect(sunucu.setler(a.id), ['60.0×10']);
  });

  test('finishing without a confirmed set keeps nothing', () async {
    sunucu.cevrimdisi = true;
    final a = await depo.basla('g1');
    await gonder();
    final sonuc = await depo.bitir(a);
    sunucu.cevrimdisi = false;
    await gonder();

    expect(sonuc.kaydedildi, isFalse);
    expect(sunucu.yazmalar, isEmpty);
    expect((await depo.yerel()).acik, isNull);
  });

  test('a correction before the send rewrites the one request', () async {
    sunucu.cevrimdisi = true;
    final a = await depo.basla('g1');
    await gonder();
    await onayla(a, 0);
    await depo.bitir(a);
    await gonder();
    await onayla(a, 0, kilo: 61);
    sunucu.cevrimdisi = false;
    await gonder();

    expect(sunucu.yazmalar, ['POST /api/spor/antrenmanlar']);
    expect(sunucu.setler(a.id), ['61.0×10']);
  });

  test('another open workout on the server does not stop this one', () async {
    sunucu.baskaAcik = true;
    final a = await depo.basla('g1');
    await onayla(a, 0);
    await gonder();
    expect(await esitleyici.reddedilenler(), isEmpty, reason: 'a refused mirror is not the user\'s problem');

    await depo.bitir(a);
    await gonder();

    expect(sunucu.setler(a.id), ['60.0×10']);
    expect(await kuyruk(), isEmpty);
  });

  test('a past workout is sent only when finished, without times', () async {
    final a = await depo.gecmisEkle(DateTime(2026, 12, 29), 'g2');
    await onayla(a, 0);
    await gonder();
    expect(sunucu.yazmalar, isEmpty);

    await depo.bitir(a);
    await gonder();

    final govde = sunucu.govde('POST /api/spor/antrenmanlar') as Map;
    expect(govde['gun'], '2026-12-29');
    expect(govde.containsKey('baslangic'), isFalse);
    expect(govde.containsKey('bitis'), isFalse);
  });

  test('"Günü de güncelle" sends today\'s whole plan and changes the day on the phone', () async {
    sunucu.cevrimdisi = true;
    final a = await depo.basla('g1');
    await onayla(a, 0);
    await depo.setEkle(a, a.hareketler.first);
    await depo.bitir(a, gunuGuncelle: true);

    final gun = (await depo.yerel()).gunler.first;
    expect(gun.hareketler.single.setSayisi, 4);
    sunucu.cevrimdisi = false;
    await gonder();

    final govde = sunucu.govde('POST /api/spor/antrenmanlar') as Map;
    expect(govde['gunuGuncelle'], isTrue);
    expect((govde['hareketler'] as List).single['setler'], hasLength(4));
  });

  test('a finished workout the server has is dropped from the phone at the next read', () async {
    final a = await depo.basla('g1');
    await onayla(a, 0);
    await depo.bitir(a);
    await gonder();
    await depo.yenile();

    expect(await db.select(db.antrenmanKayitlari).get(), isEmpty);
  });

  /// A day with the same exercise twice: five heavy, then twelve light (K-0048/m16).
  Future<void> ikiSatirliGun() async {
    final satir = (sunucu.gunler.first['hareketler'] as List).single as Map<String, dynamic>;
    sunucu.gunler.first['hareketler'] = [
      {...satir, 'id': 's1', 'setSayisi': 1, 'tekrarAlt': 3, 'tekrarUst': 5},
      {...satir, 'id': 's2', 'setSayisi': 1, 'tekrarAlt': 10, 'tekrarUst': 12},
    ];
  }

  test('each row of an exercise done twice reads its own row of the last time, offline too', () async {
    await ikiSatirliGun();
    sunucu.cevrimdisi = true;
    // No prepared answer of this day yet: built from the day itself.
    await db.delete(db.olcumOnbellek).go();
    sunucu.cevrimdisi = false;
    await depo.yenile();
    await db.delete(db.olcumOnbellek).go();
    await OlcumOnbellegi(db, () => an).yaz('spor.gunler', sunucu.gunler);
    await OlcumOnbellegi(db, () => an).yaz('spor.hareketler', sunucu.hareketler);
    sunucu.cevrimdisi = true;

    final ilk = await depo.basla('g1');
    await gonder();
    for (final (i, (kilo, tekrar)) in [(100.0, 5), (70.0, 12)].indexed) {
      final h = ilk.hareketler[i];
      final s = h.setler.single
        ..kilo = kilo
        ..tekrar = tekrar
        ..onaylandi = true
        ..onayAni = an;
      await depo.setKaydet(ilk, h, s);
    }
    await depo.bitir(ilk);

    final sonraki = await depo.basla('g1');

    expect([for (final h in sonraki.hareketler) (h.setler.single.kilo, h.setler.single.tekrar)], [(100.0, 5), (70.0, 12)]);
    expect([for (final h in sonraki.hareketler) h.gecenSefer!.setler.single.kilo], [100.0, 70.0]);
    expect([for (final h in sonraki.hareketler) h.oneri!.kilo], [102.5, 72.5]);
  });

  test('a second row added by hand reads the second row of the server\'s history, not the two mixed', () async {
    Map<String, dynamic> satir(String id, int sira, double kilo, int tekrar) => {
          'id': id, 'hareketId': 'h2', 'ad': 'Barbell row', 'sira': sira,
          'setler': [{'id': '$id-s', 'sira': 1, 'isinma': false, 'kilo': kilo, 'tekrar': tekrar, 'onaylandi': true}],
        };
    sunucu.antrenmanlar['eski'] = {
      'id': 'eski', 'gun': '2026-12-28', 'bitti': true, 'hareketler': [satir('x1', 1, 100, 5), satir('x2', 2, 70, 12)],
    };
    sunucu.gecmisler['h2'] = [
      {'antrenmanId': 'eski', 'gun': '2026-12-28', 'setler': [{'kilo': 100, 'tekrar': 5}, {'kilo': 70, 'tekrar': 12}]},
    ];
    final a = await depo.basla();
    const row = Hareket(id: 'h2', ad: 'Barbell row', kasGrubu: KasGrubu.sirt);

    await depo.hareketEkle(a, row);
    await depo.hareketEkle(a, row);

    expect([for (final h in a.hareketler) [for (final s in h.setler) s.kilo]], [[100.0], [70.0]]);
  });

  test('an exercise added to a finished workout reaches the server together with its set', () async {
    final a = await depo.basla('g1');
    await onayla(a, 0);
    await depo.bitir(a);
    await gonder();
    await depo.hareketEkle(a, const Hareket(id: 'h2', ad: 'Barbell row', kasGrubu: KasGrubu.sirt));
    final yeni = a.hareketler.last;
    await depo.setEkle(a, yeni);
    yeni.setler.single
      ..kilo = 50
      ..tekrar = 10
      ..onaylandi = true
      ..onayAni = an;
    await depo.setKaydet(a, yeni, yeni.setler.single);
    await gonder();

    final eklenen = sunucu.govde('POST /api/spor/antrenmanlar/${a.id}/hareketler') as Map;
    expect((eklenen['setler'] as List).single['kilo'], 50);
    expect(sunucu.setler(a.id), ['60.0×10', '50.0×10']);
  });
}
