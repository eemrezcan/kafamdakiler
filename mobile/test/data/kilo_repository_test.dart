import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:kafamdakiler/data/models/kilo.dart';
import 'package:kafamdakiler/data/repositories/esitleyici.dart';
import 'package:kafamdakiler/data/repositories/kilo_repository.dart';
import 'package:kafamdakiler/data/services/api_service.dart';
import 'package:kafamdakiler/data/services/database/app_database.dart';

import 'sahte_olcum.dart';

void main() {
  late AppDatabase db;
  late SahteOlcum sunucu;
  late Esitleyici esitleyici;
  late KiloRepository depo;
  var an = DateTime.utc(2026, 12, 31, 8);
  final bugun = DateTime.utc(2026, 12, 31);
  final dun = DateTime.utc(2026, 12, 30);

  setUpAll(() => initializeDateFormatting('tr'));

  setUp(() async {
    an = DateTime.utc(2026, 12, 31, 8);
    db = AppDatabase(NativeDatabase.memory());
    sunucu = SahteOlcum()..kilolar.add({'id': 'k1', 'gun': '2026-12-30', 'kg': 80.0});
    final api = ApiService(Dio(BaseOptions(baseUrl: 'http://test'))..httpClientAdapter = sunucu.adapter);
    DateTime simdi() => an = an.add(const Duration(seconds: 1));
    esitleyici = Esitleyici(api: api, db: db, simdi: simdi);
    depo = KiloRepository(api: api, db: db, esitleyici: esitleyici, simdi: simdi);
    await depo.yenile();
  });
  tearDown(() async {
    await esitleyici.gonderVeBekle();
    await db.close();
  });

  Future<void> gonder() => esitleyici.gonderVeBekle();
  Future<List<KiloOlcumu>> liste() async => (await depo.yerel()).olcumler;

  test('a weighing entered without a connection shows at once and is sent once', () async {
    sunucu.cevrimdisi = true;
    expect(await depo.kaydet(bugun, 80.4), 'Kilo kaydedildi');
    await gonder();
    expect((await liste()).map((o) => o.kg), [80.4, 80.0]);
    expect((await depo.yenile()).cevrimdisi, isTrue);

    sunucu.cevrimdisi = false;
    await gonder();
    await gonder();

    expect(sunucu.yazmalar, ['POST /api/kilo']);
    expect((sunucu.govde('POST /api/kilo') as Map)['gun'], '2026-12-31');
    expect((await liste()).map((o) => o.kg), [80.4, 80.0]);
  });

  test('the same day written again stays one measurement', () async {
    sunucu.cevrimdisi = true;
    await depo.kaydet(bugun, 80.4);
    await gonder();
    expect(await depo.kaydet(bugun, 80.6), 'Bugünün ölçümü güncellendi: 80,4 → 80,6 kg');
    await gonder();
    sunucu.cevrimdisi = false;
    await gonder();

    expect(sunucu.yazmalar, ['POST /api/kilo']);
    expect(sunucu.kilolar.map((k) => k['kg']), [80.6, 80.0]);
  });

  test('deleting what never left the phone does not go to the server', () async {
    sunucu.cevrimdisi = true;
    await depo.kaydet(bugun, 80.4);
    await gonder();
    await depo.sil((await liste()).first);
    sunucu.cevrimdisi = false;
    await gonder();

    expect(sunucu.yazmalar, isEmpty);
    expect((await liste()).map((o) => o.kg), [80.0]);
  });

  test('a measurement the server has is edited and deleted there', () async {
    sunucu.cevrimdisi = true;
    final k1 = (await liste()).single;
    await depo.duzenle(k1, gun: dun, kg: 79.5);
    await gonder();
    expect((await liste()).single.kg, 79.5);
    sunucu.cevrimdisi = false;
    await gonder();
    expect(sunucu.kilolar.single['kg'], 79.5);

    await depo.sil((await liste()).single);
    await gonder();
    expect(sunucu.yazmalar, ['PUT /api/kilo/k1', 'DELETE /api/kilo/k1']);
    expect(await liste(), isEmpty);
  });

  test('a day the server already has keeps its record: a correction queued behind goes to it', () async {
    sunucu.cevrimdisi = true;
    await depo.kaydet(dun, 79);
    await gonder();
    expect((await liste()).single.id, 'k1');
    await depo.sil((await liste()).single);
    sunucu.cevrimdisi = false;
    await gonder();

    expect(sunucu.yazmalar, ['DELETE /api/kilo/k1']);
    expect(sunucu.kilolar, isEmpty);
  });

  test('the rules of a measurement are told before anything is queued', () async {
    expect(() => depo.kaydet(bugun, 19), throwsA(isA<KiloHatasi>()));
    expect(() => depo.kaydet(bugun, 80.123), throwsA(isA<KiloHatasi>()));
    expect(() => depo.kaydet(DateTime(2027, 1, 1), 80), throwsA(isA<KiloHatasi>()));
    await depo.kaydet(bugun, 80.4);
    await gonder();
    final k = (await liste()).first;
    await expectLater(depo.duzenle(k, gun: dun, kg: 80), throwsA(predicate((e) => '$e'.startsWith('O günde başka bir ölçüm var'))));
  });

  test('a number more than 5% away from the one before asks first', () {
    final olcumler = [KiloOlcumu(id: 'a', gun: dun, kg: 80)];
    expect(sapanOnceki(olcumler, bugun, 84.1), 80);
    expect(sapanOnceki(olcumler, bugun, 84), isNull);
    expect(sapanOnceki(olcumler, dun, 90), 80, reason: 'the day\'s own value when there is no other');
    expect(sapanOnceki(const [], bugun, 90), isNull);
  });
}
