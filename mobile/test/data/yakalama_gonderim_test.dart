// What can happen to a capture while it is on its way, and what an older app left in the queue.
import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:kafamdakiler/data/models/eylem.dart';
import 'package:kafamdakiler/data/models/giris.dart';
import 'package:kafamdakiler/data/models/yakalama.dart';
import 'package:kafamdakiler/data/services/database/app_database.dart';

import '../test_destek.dart';
import 'kuyruk_destek.dart';

/// A fake server whose answers can be held back, to act while a request is on its way.
class _BekletenApi extends SahteApi {
  Completer<void>? kapi;
  final Completer<void> geldi = Completer<void>();
  String? bekletilen;

  Future<void> _bekle(String cagri) async {
    if (bekletilen != cagri) return;
    bekletilen = null;
    geldi.complete();
    await kapi!.future;
  }

  void beklet(String cagri) {
    bekletilen = cagri;
    kapi = Completer<void>();
  }

  @override
  Future<({Yakalama kayit, bool zatenVardi})> yakalamaOlustur(YakalamaYaz yaz) async {
    final sonuc = await super.yakalamaOlustur(yaz);
    await _bekle('yakalamaOlustur');
    return sonuc;
  }

  @override
  Future<DosyaYaniti> dosyaYukle(String yol, {String? dosyaAdi}) async {
    final sonuc = await super.dosyaYukle(yol, dosyaAdi: dosyaAdi);
    await _bekle('dosyaYukle');
    return sonuc;
  }
}

DioException _hata(int kod, [Object? veri]) {
  final istek = RequestOptions(path: 'x');
  return DioException.badResponse(
    statusCode: kod,
    requestOptions: istek,
    response: Response(requestOptions: istek, statusCode: kod, data: veri),
  );
}

/// The approval API as it answers when running an action failed.
class _BozukEylemApi extends SahteApi {
  int kod = 500;
  String baslik = 'Eylem işlenemedi';

  @override
  Future<Eylem> eylemUygula(String id, {Map<String, dynamic>? yuk}) async {
    cagrilar.add('eylemUygula:$id');
    throw _hata(kod, {'title': baslik, 'detail': 'Takvime yazılamadı.'});
  }

  @override
  Future<Eylem> eylemGeriAl(String id) async {
    cagrilar.add('eylemGeriAl:$id');
    throw _hata(kod, {'title': baslik, 'detail': 'Geri alınamadı.'});
  }
}

void main() {
  group('a capture on its way', () {
    late _BekletenApi api;
    late TestOrtami ortam;

    setUp(() {
      api = _BekletenApi();
      ortam = TestOrtami(api: api);
    });
    tearDown(() => ortam.kapat());

    File fotograf() => File('${ortam.fotografKlasoru.path}/secilen.jpg')..writeAsBytesSync([1, 2, 3]);

    test('edited meanwhile: the newer words still reach the server', () async {
      await ortam.yakalamalar.yakala(metin: 'ilk');
      final satir = (await ortam.yakalamalar.yerelListe()).single;
      api.beklet('yakalamaOlustur');
      final gonderim = ortam.esitleyici.gonder();
      await api.geldi.future;

      await ortam.yakalamalar.guncelle(satir, metin: 'ikinci');
      api.kapi!.complete();
      await gonderim;

      expect(api.yazilanYakalamalar.map((y) => y.metin), ['ilk', 'ikinci']);
      expect(api.yakalamalar.single.metin, 'ikinci');
      expect(await ortam.esitleyici.bekleyenler(reddedilenler: true), isEmpty);
      expect((await ortam.yakalamalar.yerelListe()).single.metin, 'ikinci');
    });

    test('deleted meanwhile: it does not come back', () async {
      await ortam.yakalamalar.yakala(metin: 'vazgeçtim');
      final satir = (await ortam.yakalamalar.yerelListe()).single;
      api.beklet('yakalamaOlustur');
      final gonderim = ortam.esitleyici.gonder();
      await api.geldi.future;

      await ortam.yakalamalar.sil(satir.id);
      unawaited(ortam.esitleyici.gonder());
      api.kapi!.complete();
      await gonderim;

      expect(api.silinenYakalamalar, [satir.id]);
      expect(api.yakalamalar, isEmpty);
      expect(await ortam.yakalamalar.yerelListe(), isEmpty);
    });

    test('text edited while the photo goes up: one upload, the new words with it', () async {
      await ortam.yakalamalar.yakala(metin: 'ilk', fotografKaynagi: fotograf().path);
      final satir = (await ortam.yakalamalar.yerelListe()).single;
      api.beklet('dosyaYukle');
      final gonderim = ortam.esitleyici.gonder();
      await api.geldi.future;

      await ortam.yakalamalar.guncelle(satir, metin: 'ikinci');
      api.kapi!.complete();
      await gonderim;

      expect(api.yuklenenDosyalar, hasLength(1));
      final giden = api.yazilanYakalamalar.single;
      expect((giden.metin, giden.fotografId), ('ikinci', 'f1'));
    });

    test('a send whose answer never came: the delete goes to the server, not only the phone', () async {
      await ortam.yakalamalar.yakala(metin: 'belki vardı');
      final satir = (await ortam.yakalamalar.yerelListe()).single;
      api.sunucuHatasi = 503;
      await ortam.esitleyici.gonder();
      api.sunucuHatasi = null;

      await ortam.yakalamalar.sil(satir.id);
      await ortam.esitleyici.gonder();

      expect(api.silinenYakalamalar, [satir.id]);
    });

    test('never left the phone (no connection): deleting it says nothing to the server', () async {
      api.cevrimdisi = true;
      await ortam.yakalamalar.yakala(metin: 'x');
      final satir = (await ortam.yakalamalar.yerelListe()).single;
      await ortam.esitleyici.gonder();
      api.cevrimdisi = false;
      api.cagrilar.clear();

      await ortam.yakalamalar.sil(satir.id);
      await ortam.esitleyici.gonder();

      expect(api.cagrilar, isEmpty);
    });

    test('the server already had it under this id: a later edit is written over it', () async {
      await ortam.yakalamalar.yakala(metin: 'ilk');
      final satir = (await ortam.yakalamalar.yerelListe()).single;
      await ortam.esitleyici.gonder();
      // The answer was lost: the entry is still unsent, and was edited since.
      await ortam.db.update(ortam.db.bekleyenIslemler).write(const BekleyenIslemlerCompanion(gonderildi: Value(false)));
      await ortam.yakalamalar.guncelle(satir, metin: 'sonradan');
      api.cagrilar.clear();

      await ortam.esitleyici.gonder();

      expect(api.cagrilar, ['yakalamaOlustur', 'yakalamaGuncelle']);
      expect(api.yakalamalar.single.metin, 'sonradan');
    });
  });

  group('the switch "Claude baksın"', () {
    late SahteApi api;
    late TestOrtami ortam;

    setUp(() {
      api = SahteApi();
      ortam = TestOrtami(api: api);
    });
    tearDown(() => ortam.kapat());

    test('is queued with the capture and sent with it, on and off', () async {
      api.cevrimdisi = true;
      await ortam.yakalamalar.yakala(metin: 'açık');
      await ortam.yakalamalar.yakala(metin: 'kapalı', claudeBaksin: false);
      expect((await ortam.yakalamalar.yerelListe()).map((s) => (s.metin, s.claudeBaksin)),
          unorderedEquals([('açık', true), ('kapalı', false)]));

      api.cevrimdisi = false;
      await ortam.esitleyici.gonder();

      expect(api.yazilanYakalamalar.map((y) => (y.metin, y.claudeBaksin)), [('açık', true), ('kapalı', false)]);
    });

    test('a capture an older app left in the queue is read, and nothing of it goes to Claude', () async {
      const kimlik = '01900000-0000-7000-8000-000000000001';
      await kuyrugaKoy(ortam.db, BekleyenTur.yakalamaEkle, kimlik,
          {'id': kimlik, 'metin': 'eski uygulamadan', 'yakalandiAt': '2026-10-01T09:00:00.000Z'}, id: kimlik);
      final satir = (await ortam.yakalamalar.yerelListe()).single;
      expect((satir.metin, satir.konum), ('eski uygulamadan', YakalamaKonumu.telefonda));

      await ortam.esitleyici.gonder();

      expect(api.yazilanYakalamalar.single.claudeBaksin, isFalse);
      expect(await ortam.esitleyici.bekleyenler(reddedilenler: true), isEmpty);
    });

    test('an older app\'s queued edit leaves the switch as the server has it', () async {
      api.yakalamalar = [
        Yakalama(id: 'y1', metin: 'eski', durum: YakalamaDurumu.bekliyor, yakalandiAt: sabitAn, olusturulma: sabitAn),
      ];
      await kuyrugaKoy(ortam.db, BekleyenTur.yakalamaGuncelle, 'y1',
          {'id': 'y1', 'metin': 'düzeltme', 'yakalandiAt': '2026-10-01T09:00:00.000Z'});

      await ortam.esitleyici.gonder();

      expect(api.yazilanYakalamalar.single.claudeBaksin, isNull);
    });

    test('a row cached by an older app (no switch, no reading) is listed', () async {
      await ortam.db.into(ortam.db.yakalamaOnbellek).insert(YakalamaOnbellekCompanion.insert(
          id: 'y1',
          sira: 0,
          govde: '{"id":"y1","metin":"eski","durum":"bekliyor","yakalandiAt":"2026-10-01T09:00:00Z",'
              '"olusturulma":"2026-10-01T09:00:00Z"}'));

      final satir = (await ortam.yakalamalar.yerelListe()).single;

      expect((satir.metin, satir.claudeBaksin, satir.okuma, satir.okunuyor), ('eski', null, null, false));
    });
  });

  group('take back and read again', () {
    late SahteApi api;
    late TestOrtami ortam;
    setUp(() async {
      api = SahteApi()
        ..yakalamalar = [
          for (final (id, durum, okuma) in [
            ('bitti', YakalamaDurumu.islendi, YakalamaOkumasi.okundu),
            ('okunmadi', YakalamaDurumu.bekliyor, YakalamaOkumasi.okunamadi),
          ])
            Yakalama(
                id: id,
                metin: id,
                durum: durum,
                okuma: okuma,
                claudeBaksin: true,
                yakalandiAt: sabitAn,
                olusturulma: sabitAn),
        ];
      ortam = TestOrtami(api: api);
      await ortam.yakalamalar.listele();
      api.cevrimdisi = true;
    });
    tearDown(() => ortam.kapat());

    test('work offline, show at once and are sent in order', () async {
      await ortam.yakalamalar.geriKoy('bitti');
      await ortam.yakalamalar.yenidenOku('okunmadi');
      final liste = {for (final s in await ortam.yakalamalar.yerelListe()) s.id: s};
      expect((liste['bitti']!.islendi, liste['bitti']!.gonderilecek), (false, true));
      expect((liste['okunmadi']!.okuma, liste['okunmadi']!.gonderilecek), (null, true));

      api.cevrimdisi = false;
      api.cagrilar.clear();
      await ortam.esitleyici.gonder();

      expect(api.cagrilar, ['yakalamaGeriKoy:bitti', 'yakalamaYenidenOku:okunmadi']);
      expect((await ortam.yakalamalar.yerelListe()).every((s) => s.konum == YakalamaKonumu.sunucuda), isTrue);
    });

    test('a finished one can be deleted, and its queued take back goes with it', () async {
      await ortam.yakalamalar.geriKoy('bitti');
      await ortam.yakalamalar.sil('bitti');

      expect((await ortam.yakalamalar.yerelListe()).map((s) => s.id), ['okunmadi']);
      expect((await ortam.esitleyici.bekleyenler()).map((b) => b.tur), [BekleyenTur.yakalamaSil]);
    });
  });

  group('a suggestion that cannot be run', () {
    late _BozukEylemApi api;
    late TestOrtami ortam;

    setUp(() async {
      api = _BozukEylemApi()
        ..eylemler = [ornekEylem(id: 'a'), ornekEylem(id: 'b'), ornekEylem(id: 'u', durum: EylemDurumu.uygulandi)];
      ortam = TestOrtami(api: api);
      await ortam.eylemler.listele();
    });
    tearDown(() => ortam.kapat());

    test('does not hold up the queue: it is marked failed and the rest goes', () async {
      await ortam.eylemler.uygula('a');
      await ortam.eylemler.reddet('b');

      await ortam.esitleyici.gonder();

      expect(api.cagrilar.where((c) => c.startsWith('eylemReddet')), isNotEmpty);
      expect(await ortam.esitleyici.bekleyenler(reddedilenler: true), isEmpty);
      final a = (await ortam.eylemler.getir('a'))!;
      expect((a.durum, a.hataMesaji), (EylemDurumu.hatali, 'Takvime yazılamadı.'));
    });

    test('a failed undo is kept as a refusal with the reason', () async {
      await ortam.eylemler.geriAl('u');

      await ortam.esitleyici.gonder();

      expect((await ortam.esitleyici.reddedilenler()).single.hata, 'Geri alınamadı.');
    });

    test('any other 500 is a server that is down: it stays queued', () async {
      api.baslik = 'Başka bir şey';
      await ortam.eylemler.uygula('a');

      await ortam.esitleyici.gonder();

      expect(await ortam.esitleyici.bekleyenler(), hasLength(1));
    });

    test('approving one that is gone is a refusal that says so', () async {
      api.kod = 404;
      await ortam.eylemler.uygula('a');

      await ortam.esitleyici.gonder();

      expect((await ortam.esitleyici.reddedilenler()).single.hata, 'Bu öneri artık yok.');
    });

    test('the words match the approval API', () {
      expect(File('../backend/Eylemler/EylemEndpoints.cs').readAsStringSync(), contains('"Eylem işlenemedi"'));
    });
  });
}
