import 'dart:io';

import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kafamdakiler/data/models/giris.dart';
import 'package:kafamdakiler/data/models/gun_gorunum.dart';
import 'package:kafamdakiler/data/repositories/esitleyici.dart';
import 'package:kafamdakiler/data/repositories/gun_repository.dart';
import 'package:kafamdakiler/data/services/api_service.dart';
import 'package:kafamdakiler/data/services/database/app_database.dart';

/// End to end against a backend running on this machine, through the phone's own repository, queue and sender: add, order, change
/// the hour and the estimate, read the day back. Skipped unless `KD_E2E_URL`, `KD_E2E_EPOSTA` and `KD_E2E_PAROLA` are set (a throwaway
/// database: it writes to-dos of today and leaves them).
///
///     KD_E2E_URL=http://127.0.0.1:5062 KD_E2E_EPOSTA=... KD_E2E_PAROLA=... flutter test test/data/uctan_uca_test.dart
void main() {
  final env = Platform.environment;
  final url = env['KD_E2E_URL'];
  final atla = url == null || env['KD_E2E_EPOSTA'] == null || env['KD_E2E_PAROLA'] == null ? 'KD_E2E_* is not set' : null;

  test('add, order, change the hour and the estimate: what the API reads back', () async {
    final dio = Dio(BaseOptions(baseUrl: url!));
    final api = ApiService(dio);
    final giris = await api.girisYap(GirisIstegi(email: env['KD_E2E_EPOSTA']!, password: env['KD_E2E_PAROLA']!));
    dio.options.headers['Authorization'] = 'Bearer ${giris.accessToken}';
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final esitleyici = Esitleyici(api: api, db: db);
    final repo = GunRepository(api: api, db: db, esitleyici: esitleyici);
    final bugun = repo.bugun;

    Future<List<Yapilacak>> oku() async {
      final gun = await api.gunGorunumu('bugun');
      return [for (final o in gun.ogeler) if (o.tur == YapilacakTuru.plan) o];
    }

    // 1. Add three to-dos (one high priority) through the queue.
    await repo.ogeEkle(bugun, const YeniOgeYaz(baslik: 'E2E birinci', tahminDk: 30));
    await repo.ogeEkle(bugun, const YeniOgeYaz(baslik: 'E2E ikinci', tahminDk: 45));
    await repo.ogeEkle(bugun, const YeniOgeYaz(baslik: 'E2E acil', oncelik: 'yuksek'));
    expect(await esitleyici.gonder(), 3);
    var liste = (await oku()).where((o) => o.baslik.startsWith('E2E')).toList();
    // ignore: avoid_print
    print('ADD    : ${[for (final o in liste) '${o.baslik}(${o.oncelik},${o.tahminDk})']}');
    expect(liste.map((o) => o.baslik), ['E2E acil', 'E2E birinci', 'E2E ikinci'], reason: 'the high priority is first');

    // 2. Order: put the second before the first (same priority).
    final ikinci = liste.firstWhere((o) => o.baslik == 'E2E ikinci');
    final birinci = liste.firstWhere((o) => o.baslik == 'E2E birinci');
    await repo.sirala(bugun, [ikinci.kimlik, birinci.kimlik]);
    expect(await esitleyici.gonder(), 1);
    liste = (await oku()).where((o) => o.baslik.startsWith('E2E')).toList();
    // ignore: avoid_print
    print('ORDER  : ${liste.map((o) => o.baslik).toList()}');
    expect(liste.map((o) => o.baslik), ['E2E acil', 'E2E ikinci', 'E2E birinci']);

    // 3. Change the hour and the estimate of the first one (what dragging and stretching a block do).
    await repo.ogeDuzenle(bugun, birinci, OgeDuzenle(baslik: birinci.baslik, saat: '14:30', tahminDk: 90, oncelik: birinci.oncelik));
    expect(await esitleyici.gonder(), 1);
    final gun = await api.gunGorunumu('bugun');
    final satir = gun.ogeler.firstWhere((o) => o.baslik == 'E2E birinci');
    // ignore: avoid_print
    print('EDIT   : ${satir.baslik} saat=${satir.saat} tahmin=${satir.tahminDk} kimden=${satir.tahminKimden}; yuk acik=${gun.yuk.acikTahminDk} dk, tahminsiz=${gun.yuk.tahminsizSayi}');
    // ignore: avoid_print
    print('ORDER2 : ${[for (final o in gun.ogeler.where((o) => o.baslik.startsWith('E2E'))) '${o.saat ?? '--'} ${o.baslik}']}');
    expect(satir.saat, '14:30');
    expect(satir.tahminDk, 90);
    expect(satir.tahminKimden, 'kisi');
    expect(gun.ogeler.where((o) => o.baslik.startsWith('E2E')).first.baslik, 'E2E birinci', reason: 'a to-do with an hour comes before the ones without');

    // 4. Done with a real time, then delete the rest.
    await repo.yaptim(bugun, satir, sureDk: 80);
    expect(await esitleyici.gonder(), 1);
    final bitti = (await api.gunGorunumu('bugun')).ogeler.firstWhere((o) => o.baslik == 'E2E birinci');
    // ignore: avoid_print
    print('DONE   : durum=${bitti.durum} sureDk=${bitti.sureDk}');
    expect(bitti.yapildi, isTrue);
    expect(bitti.sureDk, 80);
    for (final o in (await oku()).where((o) => o.baslik.startsWith('E2E'))) {
      await repo.ogeSil(bugun, o);
    }
    expect(await esitleyici.gonder(), 3);
    expect((await oku()).where((o) => o.baslik.startsWith('E2E')), isEmpty);
  }, skip: atla);
}
