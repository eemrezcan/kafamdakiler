import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kafamdakiler/data/repositories/esitleyici.dart';
import 'package:kafamdakiler/data/services/api_service.dart';
import 'package:kafamdakiler/data/services/database/app_database.dart';

import '../test_destek.dart';
import 'fake_adapter.dart';
import 'kuyruk_destek.dart';

// The writes on the brain's tasks (K2.3a) that an earlier version queued: nothing makes new ones, the ones that wait are still
// sent. The entry id is the `Idempotency-Key` of its send, a refusal is kept on the entry with its reason, and an unclear answer
// (202) is never sent again but told (`Esitleyici.uyarilar`, shown in the profile sheet's queue).

void main() {
  group('with the in-memory fake API', () {
    late TestOrtami ortam;

    setUp(() => ortam = TestOrtami());
    tearDown(() async => ortam.kapat());

    test('added and finished offline: queued in order and sent later, each with its entry id as the Idempotency-Key', () async {
      ortam.api.cevrimdisi = true;

      await gorevEkleKoy(ortam.db, baslik: 'Yeni görev', proje: 'kitap-kulubu', bitis: '2026-12-01');
      await gorevBitirKoy(ortam.db, 'uye-girisi');
      final kuyruk = await ortam.esitleyici.bekleyenler();
      expect(kuyruk.map((b) => b.tur), [BekleyenTur.beyinGorevEkle, BekleyenTur.beyinGorevBitir]);

      ortam.api.cevrimdisi = false;
      expect(await ortam.esitleyici.gonder(), 2);

      expect(ortam.api.beyinYazimlari.map((y) => y.yol), [
        '/api/beyin/gorevler',
        '/api/beyin/gorevler/uye-girisi/bitir',
      ]);
      expect(ortam.api.beyinYazimlari[0].govde, {'baslik': 'Yeni görev', 'proje': 'kitap-kulubu', 'bitis': '2026-12-01'});
      expect(ortam.api.beyinYazimlari.map((y) => y.anahtar), kuyruk.map((b) => b.id));
    });

    test('a refusal (404, 409) is kept on the entry with the server\'s sentence and does not block the next one', () async {
      await gorevBitirKoy(ortam.db, 'yok-boyle-gorev');
      await gorevEkleKoy(ortam.db, baslik: 'İkinci', proje: 'kitap-kulubu');
      ortam.api.beyinYazmaKodlari = [404, 200];
      ortam.api.beyinYazmaProblemi = {'title': 'Bulunamadı', 'detail': 'İstenen görev bulunamadı. Hiçbir şey yazılmadı.'};

      expect(await ortam.esitleyici.gonder(), 1);

      expect(await ortam.esitleyici.bekleyenler(), isEmpty);
      final reddedilen = (await ortam.esitleyici.reddedilenler()).single;
      expect(reddedilen.hedefId, 'yok-boyle-gorev');
      expect(reddedilen.hata, 'İstenen görev bulunamadı. Hiçbir şey yazılmadı.');
      expect(ortam.esitleyici.gonderimSayisi, 1);
    });

    test('202: sent once, never again; the entry is kept as a note that the write may have happened', () async {
      await gorevEkleKoy(ortam.db, baslik: 'Belirsiz görev', proje: 'kitap-kulubu');
      ortam.api.beyinYazmaKodlari = [202];
      ortam.api.beyinYazmaGovdesi = {'belirsiz': true, 'yazilmisOlabilir': true, 'ayrinti': 'Beyin zamanında cevap vermedi; yazılmış olabilir.'};

      expect(await ortam.esitleyici.gonder(), 1);
      expect(await ortam.esitleyici.gonder(), 0);

      expect(ortam.api.beyinYazimlari, hasLength(1));
      final uyari = (await ortam.esitleyici.uyarilar()).single;
      expect(uyari.uyari, contains('yazılmış olabilir'));
      expect(uyari.hedefId, isNotEmpty);
    });

    test('a 5xx keeps the entry queued, and a note can be dismissed', () async {
      await gorevBitirKoy(ortam.db, 'uye-girisi');
      ortam.api.beyinYazmaKodlari = [503];

      expect(await ortam.esitleyici.gonder(), 0);
      expect(await ortam.esitleyici.bekleyenler(), hasLength(1));
      expect(await ortam.esitleyici.uyarilar(), isEmpty);

      ortam.api.beyinYazmaKodlari = [202];
      ortam.api.beyinYazmaGovdesi = {'belirsiz': true, 'ayrinti': 'Yazılmış olabilir.'};
      await ortam.esitleyici.gonder();
      final uyari = (await ortam.esitleyici.uyarilar()).single;
      await ortam.esitleyici.sil(uyari.id);
      expect(await ortam.esitleyici.uyarilar(), isEmpty);
    });

    test('signing out drops the queued task writes', () async {
      await gorevBitirKoy(ortam.db, 'uye-girisi');

      await ortam.db.hepsiniTemizle();

      expect(await ortam.esitleyici.bekleyenler(reddedilenler: true), isEmpty);
    });
  });

  group('with a fake HTTP server', () {
    late AppDatabase db;
    late FakeAdapter adapter;
    late Esitleyici esitleyici;
    var an = DateTime.utc(2026, 10, 31, 9);

    void kur(ResponseBody Function(RequestOptions) yanitla) {
      adapter = FakeAdapter(yanitla);
      final api = ApiService(Dio(BaseOptions(baseUrl: 'http://test'))..httpClientAdapter = adapter);
      esitleyici = Esitleyici(api: api, db: db, simdi: () => an = an.add(const Duration(seconds: 1)));
    }

    setUp(() => db = AppDatabase(NativeDatabase.memory()));
    tearDown(() async => db.close());

    test('every kind goes to its path with the Idempotency-Key header and the body of the API', () async {
      kur((istek) => jsonYanit(200, {'kimlik': 'x'}));
      await gorevEkleKoy(db, baslik: 'G', proje: 'p');
      await gorevBitirKoy(db, 'g 1');
      final idler = [for (final b in await esitleyici.bekleyenler()) b.id];

      expect(await esitleyici.gonder(), 2);

      expect(adapter.istekler.map((i) => '${i.method} ${i.path}'), [
        'POST /api/beyin/gorevler',
        'POST /api/beyin/gorevler/g%201/bitir',
      ]);
      expect(adapter.istekler.map((i) => i.headers['Idempotency-Key']), idler);
      expect((adapter.istekler[1].data as Map), isEmpty, reason: 'no proof travels from the phone: the server adds the app\'s own');
    });

    test('a failed send is repeated with the same key; "being processed" (409) waits instead of being refused', () async {
      var kac = 0;
      kur((istek) {
        kac++;
        if (kac == 1) return jsonYanit(503, {'title': 'Beyin bağlı değil'});
        if (kac == 2) return jsonYanit(409, {'title': 'İstek işleniyor', 'detail': 'Aynı anahtarla gelen ilk istek hâlâ sürüyor; biraz sonra tekrar dene.'});
        return jsonYanit(200, {'kimlik': 'x'});
      });
      await gorevEkleKoy(db, baslik: 'Yeni', proje: 'p');
      final id = (await esitleyici.bekleyenler()).single.id;

      expect(await esitleyici.gonder(), 0, reason: '503: stay queued');
      expect(await esitleyici.gonder(), 0, reason: '409 "İstek işleniyor": the first send is still running, try again later');
      expect(await esitleyici.reddedilenler(), isEmpty);
      expect(await esitleyici.gonder(), 1);

      expect(adapter.istekler, hasLength(3));
      expect(adapter.istekler.map((i) => i.headers['Idempotency-Key']), [id, id, id], reason: 'the same key every time');
    });

    test('202 is read from the status; a plain 200 has no note', () async {
      final yanitlar = [
        (200, {'kimlik': 'x'}),
        (202, {'belirsiz': true, 'ayrinti': 'Yazılmış olabilir.'}),
      ];
      var i = 0;
      kur((istek) {
        final (kod, govde) = yanitlar[i++];
        return jsonYanit(kod, govde);
      });
      await gorevEkleKoy(db, baslik: 'Bir', proje: 'p');
      await gorevEkleKoy(db, baslik: 'İki', proje: 'p');

      expect(await esitleyici.gonder(), 2);

      final uyarilar = await esitleyici.uyarilar();
      expect(uyarilar.single.uyari, 'Yazılmış olabilir.');
    });
  });
}
