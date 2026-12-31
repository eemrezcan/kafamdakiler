import 'dart:math';

import 'package:dio/dio.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:kafamdakiler/data/models/spor.dart';
import 'package:kafamdakiler/data/repositories/esitleyici.dart';
import 'package:kafamdakiler/data/repositories/kilo_repository.dart';
import 'package:kafamdakiler/data/repositories/spor_repository.dart';
import 'package:kafamdakiler/data/services/api_service.dart';
import 'package:kafamdakiler/data/services/database/app_database.dart';

import 'sahte_olcum.dart';

/// Random taps over a connection that comes and goes and loses answers: whatever happened, once the connection is back the
/// server holds what the phone shows.
void main() {
  setUpAll(() async {
    await initializeDateFormatting('tr');
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  (AppDatabase, SahteOlcum, Esitleyici, ApiService, DateTime Function()) kur() {
    var an = DateTime.utc(2026, 12, 31, 8);
    DateTime simdi() => an = an.add(const Duration(seconds: 1));
    final db = AppDatabase(NativeDatabase.memory());
    final sunucu = SahteOlcum();
    final api = ApiService(Dio(BaseOptions(baseUrl: 'http://test'))..httpClientAdapter = sunucu.adapter);
    return (db, sunucu, Esitleyici(api: api, db: db, simdi: simdi), api, simdi);
  }

  void baglantiyiOyna(Random r, SahteOlcum sunucu) {
    final secim = r.nextInt(10);
    if (secim == 0) sunucu.cevrimdisi = true;
    if (secim == 1) sunucu.cevrimdisi = false;
  }

  Future<void> hepsiniGonder(SahteOlcum sunucu, Esitleyici e) async {
    sunucu
      ..cevrimdisi = false
      ..cevapKayip = null;
    await e.gonderVeBekle();
    await e.gonderVeBekle();
  }

  test('a workout ends up on the server as it is on the phone', () async {
    for (var tohum = 0; tohum < 600; tohum++) {
      final r = Random(tohum);
      final (db, sunucu, esitleyici, api, simdi) = kur();
      final depo = SporRepository(api: api, db: db, esitleyici: esitleyici, simdi: simdi);
      await depo.yenile();
      sunucu
        ..cevrimdisi = r.nextBool()
        ..cevapKayip = () => r.nextInt(8) == 0;

      var a = await depo.basla('g1');
      var silindi = false;
      final silinen = <(AntrenmanHareketi, AntrenmanSeti, int)>[];
      final izler = <String>[];
      final adim = 4 + r.nextInt(25);
      for (var i = 0; i < adim; i++) {
        baglantiyiOyna(r, sunucu);
        if (a.hareketler.isEmpty) break;
        final h = a.hareketler[r.nextInt(a.hareketler.length)];
        final s = h.setler.isEmpty ? null : h.setler[r.nextInt(h.setler.length)];
        switch (r.nextInt(12)) {
          case 0 || 1 || 2 when s != null:
            izler.add('onayla ${s.id.substring(30)}');
            s
              ..kilo = 60 + r.nextInt(8) * 2.5
              ..tekrar = 6 + r.nextInt(6)
              ..onaylandi = true
              ..onayAni = simdi();
            await depo.setKaydet(a, h, s);
          case 3 when s != null && s.onaylandi && !a.bitti:
            izler.add('onay kaldır ${s.id.substring(30)}');
            s
              ..onaylandi = false
              ..onayAni = null;
            await depo.setKaydet(a, h, s, onayKalkti: true);
          case 4 when s != null:
            izler.add('sil ${s.id.substring(30)}');
            silinen.add((h, s, h.setler.indexOf(s)));
            await depo.setSil(a, h, s);
          case 5 when silinen.isNotEmpty:
            final (eh, es, yer) = silinen.removeLast();
            if (a.hareketler.contains(eh)) {
              izler.add('geri al ${es.id.substring(30)}');
              await depo.setGeriAl(a, eh, es, yer);
            }
          case 6:
            if (h.setler.length < 6) {
              izler.add('set ekle');
              await depo.setEkle(a, h);
            }
          case 7:
            izler.add('gönder');
            await esitleyici.gonderVeBekle();
          case 8 when i > 2 && !a.bitti:
            izler.add('bitir');
            final sonuc = await depo.bitir(a);
            if (!sonuc.kaydedildi) i = adim;
          case 9:
            izler.add('yenile');
            await depo.yenile();
            try {
              a = (await depo.antrenman(a.id)).veri;
            } on DioException catch (e) {
              // A finished workout whose last set was deleted is not one: the read drops it.
              if (e.response?.statusCode != 404 || a.hareketler.any((h) => h.setler.any((s) => s.onaylandi))) {
                fail('seed $tohum: ${izler.join(', ')}\n${sunucu.yazmalar.join('\n')}');
              }
              silindi = true;
              i = adim;
            }
            silinen.clear();
          case 10 when r.nextInt(4) == 0:
            izler.add('antrenmanı sil');
            await depo.sil(a);
            silindi = true;
            i = adim;
          case 11:
            izler.add('not');
            await depo.bilgiKaydet(a, gun: a.gun, baslangic: a.baslangic, bitis: a.bitis, not: 'n$i');
          default:
            break;
        }
      }
      await depo.yazilanlariBekle();
      await hepsiniGonder(sunucu, esitleyici);

      final telefonda = silindi
          ? <String>[]
          : [
              for (final h in a.hareketler)
                for (final s in h.setler)
                  if (s.onaylandi) '${s.kilo}×${s.tekrar}',
            ];
      expect(
        sunucu.setler(a.id)..sort(),
        telefonda..sort(),
        reason: 'seed $tohum: ${izler.join(', ')}\n${sunucu.yazmalar.join('\n')}',
      );
      expect(await esitleyici.reddedilenler(), isEmpty, reason: 'seed $tohum: ${izler.join(', ')}');
      await db.close();
    }
  }, timeout: const Timeout(Duration(minutes: 5)));

  test('the weighings end up on the server as they are on the phone', () async {
    for (var tohum = 0; tohum < 400; tohum++) {
      final r = Random(tohum);
      final (db, sunucu, esitleyici, api, simdi) = kur();
      sunucu.kilolar.add({'id': 'k1', 'gun': '2026-12-29', 'kg': 80.0});
      final depo = KiloRepository(api: api, db: db, esitleyici: esitleyici, simdi: simdi);
      await depo.yenile();
      sunucu
        ..cevrimdisi = r.nextBool()
        ..cevapKayip = () => r.nextInt(8) == 0;

      final izler = <String>[];
      for (var i = 0; i < 4 + r.nextInt(14); i++) {
        baglantiyiOyna(r, sunucu);
        final liste = (await depo.yerel()).olcumler;
        final gun = DateTime.utc(2026, 12, 28 + r.nextInt(4));
        final kg = 78.0 + r.nextInt(10) * 0.5;
        final secilen = liste.isEmpty ? null : liste[r.nextInt(liste.length)];
        switch (r.nextInt(5)) {
          case 0 || 1:
            izler.add('yaz ${gun.day} $kg');
            await depo.kaydet(gun, kg);
          case 2 when secilen != null && !liste.any((o) => o.gun == gun && o.id != secilen.id):
            izler.add('düzenle ${secilen.gun.day}→${gun.day} $kg');
            await depo.duzenle(secilen, gun: gun, kg: kg);
          case 3 when secilen != null:
            izler.add('sil ${secilen.gun.day}');
            await depo.sil(secilen);
          case 4:
            izler.add('gönder');
            await esitleyici.gonderVeBekle();
          default:
            break;
        }
      }
      final beklenen = [for (final o in (await depo.yerel()).olcumler) '${o.gun.day}:${o.kg}']..sort();
      await hepsiniGonder(sunucu, esitleyici);

      expect(
        [for (final k in sunucu.kilolar) '${int.parse((k['gun'] as String).substring(8))}:${(k['kg'] as num).toDouble()}']..sort(),
        beklenen,
        reason: 'seed $tohum: ${izler.join(', ')}\n${sunucu.yazmalar.join('\n')}',
      );
      await db.close();
    }
  }, timeout: const Timeout(Duration(minutes: 5)));
}
