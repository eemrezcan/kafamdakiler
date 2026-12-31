import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kafamdakiler/data/models/bildirim_ogesi.dart';
import 'package:kafamdakiler/data/models/gun_gorunum.dart';
import 'package:kafamdakiler/data/models/hatirlatici.dart';
import 'package:kafamdakiler/data/models/isler.dart';
import 'package:kafamdakiler/data/repositories/esitleyici.dart';
import 'package:kafamdakiler/data/repositories/isler_repository.dart';
import 'package:kafamdakiler/data/services/database/app_database.dart';
import 'package:kafamdakiler/utils/aliskanlik_gunu.dart';

import '../test_destek.dart';
import 'kuyruk_destek.dart';

/// The data side of İşler and of the tick question (K-0046): what is queued and sent, taking a tick back, and what leaves the phone
/// when a project is hidden.
void main() {
  late TestOrtami ortam;

  setUp(() => ortam = TestOrtami());
  tearDown(() async => ortam.kapat());

  Future<List<BekleyenIslemlerData>> kuyruk() => ortam.db.select(ortam.db.bekleyenIslemler).get();

  List<Object?> gidenGovdeler() => [for (final y in ortam.api.gunYazimlari.where((y) => y.tur == 'yaptim')) y.govde];

  final gorevSatiri = ornekYapilacak(kimlik: 'g:uye-girisi', baslik: 'Üye girişi');

  group('the answer to the question', () {
    test('both answers written offline are sent with their answer after the app is closed and opened again', () async {
      final klasor = Directory.systemTemp.createTempSync('isler_kuyruk');
      addTearDown(() => klasor.deleteSync(recursive: true));
      final dosya = File('${klasor.path}/db.sqlite');
      var db = AppDatabase(NativeDatabase(dosya));
      final once = Esitleyici(api: ortam.api, db: db, simdi: () => sabitAn);
      ortam.api.cevrimdisi = true;
      await once.gunYaptimKuyrugaAl(sabitBugun, 'g:uye-girisi', secim: TikSecimi.bugunluk, gorev: 'uye-girisi');
      await once.gunYaptimKuyrugaAl(sabitBugun, 'm:aa11bb', secim: TikSecimi.tamamen, gorev: 'ozgecmis');
      await once.gonder();
      expect(ortam.api.gunYazimlari, isEmpty);
      await db.close();

      db = AppDatabase(NativeDatabase(dosya));
      addTearDown(db.close);
      ortam.api.cevrimdisi = false;
      await Esitleyici(api: ortam.api, db: db, simdi: () => sabitAn).gonder();

      expect(gidenGovdeler(), [
        {'geri': false, 'secim': 'bugunluk'},
        {'geri': false, 'secim': 'tamamen'},
      ]);
    });

    test('a tick an earlier version left without an answer goes as before', () async {
      await kuyrugaKoy(ortam.db, BekleyenTur.gunYaptim, 'm:aa11bb', {'geri': false});
      await (ortam.db.update(ortam.db.bekleyenIslemler)).write(const BekleyenIslemlerCompanion(tarih: Value('2026-10-31')));

      await ortam.esitleyici.gonder();

      expect(gidenGovdeler(), [
        {'geri': false},
      ]);
    });

    test('"tamamen" whose task the brain did not finish leaves a warning', () async {
      ortam.api.zincirHatasi = 'Bağlı görev bitirilemedi.';
      await ortam.esitleyici.gunYaptimKuyrugaAl(sabitBugun, 'm:aa11bb', secim: TikSecimi.tamamen, gorev: 'ozgecmis', baslik: 'Özgeçmiş');
      await ortam.esitleyici.gonder();

      expect((await ortam.esitleyici.uyarilar()).single.uyari, 'Bağlı görev bitirilemedi.');
    });

    test('a second tap on the same answer queues nothing more', () async {
      final ilk = await ortam.gun.yaptim(sabitBugun, gorevSatiri, secim: TikSecimi.bugunluk);
      final ikinci = await ortam.gun.yaptim(sabitBugun, gorevSatiri, secim: TikSecimi.bugunluk);

      expect(ikinci, ilk);
      expect(await kuyruk(), hasLength(1));
    });
  });

  group('taking "bugünlük" back', () {
    test('not sent yet: the entry goes and nothing is sent', () async {
      final kayit = await ortam.gun.yaptim(sabitBugun, gorevSatiri, secim: TikSecimi.bugunluk);

      await ortam.gun.yaptimGeriAl(kayit!);
      await ortam.esitleyici.gonder();

      expect(await kuyruk(), isEmpty);
      expect(ortam.api.gunYazimlari, isEmpty);
    });

    test('a try that never connected: the entry still goes without telling the server', () async {
      ortam.api.cevrimdisi = true;
      final kayit = await ortam.gun.yaptim(sabitBugun, gorevSatiri, secim: TikSecimi.bugunluk);
      await ortam.esitleyici.gonder();

      await ortam.gun.yaptimGeriAl(kayit!);
      ortam.api.cevrimdisi = false;
      await ortam.esitleyici.gonder();

      expect(ortam.api.gunYazimlari, isEmpty);
    });

    test('sent: the take back goes with the m: id the server answered', () async {
      final kayit = await ortam.gun.yaptim(sabitBugun, gorevSatiri, secim: TikSecimi.bugunluk);
      await ortam.esitleyici.gonder();

      await ortam.gun.yaptimGeriAl(kayit!);
      await ortam.gun.yaptimGeriAl(kayit);
      await ortam.esitleyici.gonder();

      final geri = ortam.api.gunYazimlari.where((y) => (y.govde as Map)['geri'] == true);
      expect(geri.map((y) => y.kimlik), ['m:cccccc']);
    });

    test('pressed while it is being sent: it follows with the id of the answer', () async {
      final kayit = await ortam.gun.yaptim(sabitBugun, gorevSatiri, secim: TikSecimi.bugunluk);
      var basildi = false;
      ortam.api.yaptimBekletici = () async {
        if (basildi) return;
        basildi = true;
        await ortam.gun.yaptimGeriAl(kayit!);
      };

      await ortam.esitleyici.gonder();
      await ortam.esitleyici.gonder();

      expect(ortam.api.gunYazimlari.map((y) => (y.kimlik, (y.govde as Map)['geri'])), [('g:uye-girisi', false), ('m:cccccc', true)]);
    });

    test('a refused tick takes its take back with it', () async {
      final kayit = await ortam.gun.yaptim(sabitBugun, gorevSatiri, secim: TikSecimi.bugunluk);
      // The take back is pressed while the tick is on its way, then the server refuses the tick.
      ortam.api.yaptimBekletici = () async {
        await ortam.gun.yaptimGeriAl(kayit!);
        final istek = RequestOptions(path: 'yaptim');
        throw DioException.badResponse(statusCode: 409, requestOptions: istek, response: Response(requestOptions: istek, statusCode: 409));
      };

      await ortam.esitleyici.gonder();

      final kalan = await kuyruk();
      expect(kalan.map((b) => b.id), [kayit]);
      expect(kalan.single.hata, isNotNull);
    });
  });

  group('today\'s list from İşler', () {
    const gorev = IslerGorev(kimlik: 'uye-girisi', baslik: 'Üye girişi');

    Future<BugundeHali> hal(String kimlik) async =>
        (await ortam.isler.yerel())!.projeler.expand((p) => p.gorevler).firstWhere((g) => g.kimlik == kimlik).bugunde;

    setUp(() => ortam.api.islerYaniti = ornekIsler());

    test('taken on and off offline: the copy shows it at once and a double tap queues one write', () async {
      await ortam.isler.oku();
      ortam.api.cevrimdisi = true;

      await ortam.isler.bugunAl(gorev);
      await ortam.isler.bugunAl(gorev);
      expect(await hal('uye-girisi'), BugundeHali.yapilacak);
      expect(await kuyruk(), hasLength(1));

      await ortam.isler.bugundenCikar(gorev);
      await ortam.isler.bugundenCikar(gorev);
      expect(await hal('uye-girisi'), BugundeHali.yok);
      expect(await kuyruk(), hasLength(2));

      ortam.api.cevrimdisi = false;
      await ortam.esitleyici.gonder();
      expect(ortam.api.gunYazimlari.map((y) => (y.tur, y.kimlik)), [('bugunCek', 'uye-girisi'), ('bugundenCikar', 'uye-girisi')]);
    });

    test('two presses before the first is written queue one write', () async {
      await ortam.isler.oku();
      ortam.api.cevrimdisi = true;

      await Future.wait([ortam.isler.bugunAl(gorev), ortam.isler.bugunAl(gorev)]);
      expect(await kuyruk(), hasLength(1));
      await Future.wait([ortam.isler.bugundenCikar(gorev), ortam.isler.bugundenCikar(gorev)]);
      expect(await kuyruk(), hasLength(2));
    });

    test('an older day\'s copy does not claim its to-dos are on today\'s list', () async {
      final ornek = ornekIsler();
      ortam.api.islerYaniti = Isler(tarih: DateTime.utc(2026, 10, 28), projeler: ornek.projeler);
      await ortam.isler.oku();
      ortam.api.cevrimdisi = true;

      expect(await hal('ozgecmis'), BugundeHali.yok, reason: 'its to-do was of that day');
      expect(await hal('bulusma-takvimi'), BugundeHali.vakti);
    });

    test('a task whose day came stays on today\'s list when its to-do is taken off', () async {
      await ortam.isler.oku();
      ortam.api.cevrimdisi = true;

      await ortam.isler.bugundenCikar(const IslerGorev(kimlik: 'bulusma-takvimi', baslik: 'Buluşma takvimi sayfası'));

      expect(await hal('bulusma-takvimi'), BugundeHali.vakti);
    });

    test('a finished task moves to the done ones; "bugünlük" keeps it open', () async {
      await ortam.isler.oku();
      ortam.api.cevrimdisi = true;

      await ortam.esitleyici.gunYaptimKuyrugaAl(sabitBugun, 'g:uye-girisi', secim: TikSecimi.bugunluk, gorev: 'uye-girisi');
      await ortam.esitleyici.gunYaptimKuyrugaAl(sabitBugun, 'm:aa11bb', secim: TikSecimi.tamamen, gorev: 'ozgecmis');
      final projeler = (await ortam.isler.yerel())!.projeler;

      expect(projeler[0].acik.map((g) => g.kimlik), contains('uye-girisi'));
      expect(projeler[1].acik, isEmpty);
      expect(projeler[1].acikSayisi, 0);
      expect(projeler[1].yapilan.map((g) => g.kimlik), ['ozgecmis']);
    });

    test('a new task shows at once under its project and is sent with its date', () async {
      await ortam.isler.oku();
      ortam.api.cevrimdisi = true;

      await ortam.isler.gorevEkle(proje: 'kitap-kulubu', gorev: YeniGorev(baslik: 'Afişi hazırla', bitis: DateTime.utc(2027, 1, 10)));
      final proje = (await ortam.isler.yerel())!.projeler.first;
      expect(proje.acik.last.baslik, 'Afişi hazırla');
      expect(proje.acik.last.yerel, isTrue);
      expect(proje.acikSayisi, 4);

      ortam.api.cevrimdisi = false;
      await ortam.esitleyici.gonder();
      expect(ortam.api.beyinYazimlari.single.yol, contains('gorevler'));
      expect(ortam.api.beyinYazimlari.single.govde, {'baslik': 'Afişi hazırla', 'proje': 'kitap-kulubu', 'bitis': '2027-01-10'});
    });

    test('its next step, priority and "today" show while it waits and go out in the same write', () async {
      await ortam.isler.oku();
      ortam.api.cevrimdisi = true;
      await ortam.isler.gorevEkle(
        proje: 'kitap-kulubu',
        gorev: const YeniGorev(baslik: 'Afiş', sonrakiAdim: 'Matbaayı ara', bugunAl: true, yuksek: true),
      );

      final gorev = (await ortam.isler.yerel())!.projeler.first.acik.last;
      expect((gorev.sonrakiAdim, gorev.oncelik, gorev.bugunde), ('Matbaayı ara', 'yuksek', BugundeHali.yapilacak));

      ortam.api.cevrimdisi = false;
      await ortam.esitleyici.gonder();
      expect(ortam.api.beyinYazimlari.single.govde, {
        'baslik': 'Afiş',
        'proje': 'kitap-kulubu',
        'sonrakiAdim': 'Matbaayı ara',
        'oncelik': 'yuksek',
        'bugunAl': tarihMetni(ortam.gun.bugun),
      });
    });
  });

  group('hiding a project takes it off the phone, also with the connection gone right after', () {
    const gizli = 'kitap-kulubu';
    const hatirlaticiId = 'h-kitap';

    /// Fills every kind of copy with rows of the project and one row that must stay.
    Future<void> doldur() async {
      ortam.api.islerYaniti = ornekIsler();
      await ortam.isler.oku();

      final satirlar = [
        ornekYapilacak(kimlik: 'm:aa11bb', baslik: 'Kitap sitesi notu', proje: gizli),
        ornekYapilacak(kimlik: 'g:uye-girisi', baslik: 'Üye girişi'),
        ornekYapilacak(kimlik: 'h:$hatirlaticiId', baslik: 'Buluşmayı duyur', proje: gizli),
        ornekYapilacak(kimlik: 'm:ee33ff', baslik: 'Kalan iş', proje: 'staj-hazirligi'),
      ];
      const dunden = [
        DundenKalan(maddeId: 'dddd', baslik: 'Dünden kalan site işi', proje: gizli),
        DundenKalan(maddeId: 'eeee', baslik: 'Dünden kalan staj işi', proje: 'staj-hazirligi'),
      ];
      ortam.api.gunGorunumleri['2026-10-31'] = ornekGun(ogeler: satirlar, dunden: dunden);
      ortam.api.gunGorunumleri['2026-11-02'] = ornekGun(tarih: DateTime.utc(2026, 11, 2), bugun: false, ogeler: satirlar);
      await ortam.gun.oku(sabitBugun);
      await ortam.gun.oku(DateTime.utc(2026, 11, 2));

      ortam.api.takvimYaniti = TakvimAraligi(yaklasan: satirlar);
      await ortam.gun.takvim(sabitBugun, DateTime.utc(2026, 11, 6));

      ortam.api.hatirlaticilar = [ornekHatirlatici(id: hatirlaticiId, baslik: 'Buluşmayı duyur'), ornekHatirlatici(id: 'h-kalan')];
      await ortam.hatirlaticilar.listele();

      ortam.api.bildirimler = [BildirimOgesi(id: 'b1', baslik: 'Kitap Kulübü Sitesi: hatırlatma', metin: '')];
      await ortam.bildirimMerkezi.ilkSayfa();

      // A write still waiting to be sent.
      await ortam.esitleyici.gunBugunCekKuyrugaAl(sabitBugun, const BugunCekYaz(gorevKimligi: 'uye-girisi', baslik: 'Üye girişi'));
    }

    /// Hides on the server and cuts the connection for everything after it.
    Future<void> gizle() async {
      await doldur();
      ortam.api.projeGizlendi = () => ortam.api.cevrimdisi = true;
      await ortam.isler.gizle(gizli);
    }

    test('İşler', () async {
      await gizle();
      expect((await ortam.isler.yerel())!.projeler.map((p) => p.ad), ['Staj Hazırlığı', 'Diğer']);
    });

    test('every kept day, with its load and what was left from yesterday', () async {
      await gizle();
      for (final tarih in [sabitBugun, DateTime.utc(2026, 11, 2)]) {
        final gun = (await ortam.gun.yerel(tarih))!;
        expect(gun.ogeler.map((o) => o.kimlik), ['m:ee33ff'], reason: '$tarih');
        expect(gun.dundenKalanlar.map((d) => d.maddeId), everyElement('eeee'), reason: '$tarih');
      }
    });

    test('the calendar ranges', () async {
      await gizle();
      final aralik = await ortam.gun.takvim(sabitBugun, DateTime.utc(2026, 11, 6));
      expect(aralik.cevrimdisi, isTrue);
      expect(aralik.aralik.yaklasan.map((o) => o.kimlik), ['m:ee33ff']);
    });

    test('the reminders, and their notifications are planned again', () async {
      await gizle();
      expect((await ortam.hatirlaticilar.yerelListe()).map((h) => h.id), ['h-kalan']);
      expect(ortam.yenidenKurulanlar.single, contains(hatirlaticiId));
    });

    test('the suggestions kept on the phone go: the server cannot be asked which were of the project', () async {
      ortam.api.eylemler = [ornekEylem(id: 'o1')];
      await ortam.eylemler.listele();

      await gizle();

      expect(await ortam.eylemler.yerelListe(), isEmpty);
    });

    test('with the connection, only the suggestions the server no longer answers go', () async {
      await doldur();
      ortam.api.eylemler = [ornekEylem(id: 'gizlide'), ornekEylem(id: 'kalan')];
      await ortam.eylemler.listele();
      ortam.api.projeGizlendi = () => ortam.api.eylemler = [ornekEylem(id: 'kalan')];

      await ortam.isler.gizle(gizli);
      ortam.api.cevrimdisi = true;

      expect((await ortam.eylemler.yerelListe()).map((e) => e.id), ['kalan']);
    });

    test('the notification page goes', () async {
      await gizle();
      await expectLater(ortam.bildirimMerkezi.ilkSayfa(), throwsA(isA<DioException>()));
    });

    test('what still waits is sent before the project is hidden: the server refuses writes of a hidden one', () async {
      await doldur();
      await ortam.isler.gizle(gizli);

      final cagrilar = ortam.api.cagrilar;
      expect(cagrilar.indexOf('gun:bugunCek'), greaterThanOrEqualTo(0));
      expect(cagrilar.indexOf('gun:bugunCek'), lessThan(cagrilar.indexOf('projeGizle:$gizli')));
    });

    test('a send already running is waited for, so a task added just before is not refused', () async {
      await doldur();
      await ortam.esitleyici.gunYaptimKuyrugaAl(sabitBugun, 'g:uye-girisi', secim: TikSecimi.bugunluk, gorev: 'uye-girisi');
      final basladi = Completer<void>();
      final birak = Completer<void>();
      ortam.api.yaptimBekletici = () {
        basladi.complete();
        return birak.future;
      };
      final gonderim = ortam.esitleyici.gonder();
      await basladi.future;
      await ortam.isler.gorevEkle(proje: gizli, gorev: const YeniGorev(baslik: 'Afiş'));

      final gizleme = ortam.isler.gizle(gizli);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(ortam.api.gizliProjeler, isEmpty);
      birak.complete();
      await gizleme;
      await gonderim;

      expect(ortam.api.beyinYazimlari, hasLength(1));
      expect(ortam.api.gizliProjeler.keys, [gizli]);
    });

    test('a write about it that cannot be sent: the project is not hidden', () async {
      await doldur();
      ortam.api.yazmalarKopuk = true;
      await expectLater(ortam.isler.gizle(gizli), throwsA(isA<BekleyenYazmaVar>()));
      expect(ortam.api.gizliProjeler, isEmpty);
      expect(await kuyruk(), hasLength(1));
    });

    test('a write that could not be sent is kept and goes later, but is not shown', () async {
      // Hidden on the web while the phone still had a write.
      ortam.api.yazmalarKopuk = true;
      await doldur();
      ortam.api.gizliProjeler[gizli] = 'Kitap Kulübü Sitesi';
      await ortam.isler.esitle();
      expect(await kuyruk(), hasLength(1));
      final gun = (await ortam.gun.yerel(sabitBugun))!;
      expect(gun.ogeler.map((o) => o.baslik), isNot(contains('Üye girişi')));

      ortam.api.cevrimdisi = false;
      ortam.api.yazmalarKopuk = false;
      await ortam.esitleyici.gonder();
      expect(ortam.api.gunYazimlari.single.tur, 'bugunCek');
    });

    test('hidden on the web: the next sync does the same', () async {
      await doldur();
      ortam.api.gizliProjeler[gizli] = 'Kitap Kulübü Sitesi';
      ortam.api.hatirlaticilar = [ornekHatirlatici(id: 'h-kalan')];

      await ortam.isler.esitle();

      expect((await ortam.isler.yerel())!.projeler.map((p) => p.ad), isNot(contains('Kitap Kulübü Sitesi')));
      expect((await ortam.hatirlaticilar.yerelListe()).map((h) => h.id), ['h-kalan']);
      expect((await ortam.gun.yerel(sabitBugun))!.ogeler.map((o) => o.kimlik), ['m:ee33ff']);
    });

    test('for the Asistan, who cannot read the hidden list, a project that is no longer answered goes', () async {
      await doldur();
      ortam.sahip = false;
      ortam.api.gizliProjeler[gizli] = 'Kitap Kulübü Sitesi';

      await ortam.isler.esitle();

      expect(ortam.api.cagrilar, isNot(contains('gizlenenler')));
      expect((await ortam.gun.yerel(sabitBugun))!.ogeler.map((o) => o.kimlik), ['m:ee33ff']);
    });

    test('brought back: the project is shown again', () async {
      await gizle();
      ortam.api.cevrimdisi = false;

      await ortam.isler.geriAc(gizli);
      final okuma = await ortam.isler.oku();

      expect(okuma.isler.projeler.map((p) => p.ad), contains('Kitap Kulübü Sitesi'));
    });
  });

  test('a 403 throws and drops the kept copy', () async {
    ortam.api.islerYaniti = ornekIsler();
    await ortam.isler.oku();
    ortam.api.islerHatasi = 403;

    await expectLater(ortam.isler.oku(), throwsA(isA<DioException>()));
    expect(await ortam.isler.yerel(), isNull);
  });

  test('what was open is kept', () async {
    await ortam.isler.acikOlanlariYaz({'kitap-kulubu', 'kitap-kulubu/bekleyen'});
    expect(await ortam.isler.acikOlanlar(), {'kitap-kulubu', 'kitap-kulubu/bekleyen'});
  });

  test('the recurring reminder of a task is quiet for today on a waiting "bugünlük"', () async {
    final tekrarli = ornekHatirlatici(id: 'h1', gun: sabitBugun, sonrakiAn: sabitAn, tekrar: Tekrar.gunluk);
    ortam.api.hatirlaticilar = [Hatirlatici.fromJson({...tekrarli.toJson(), 'gorevKimligi': 'uye-girisi'})];
    await ortam.hatirlaticilar.listele();
    ortam.api.cevrimdisi = true;

    await ortam.esitleyici.gunYaptimKuyrugaAl(sabitBugun, 'g:uye-girisi', secim: TikSecimi.bugunluk, gorev: 'uye-girisi');

    final h = (await ortam.hatirlaticilar.yerelListe()).single;
    expect(h.durum, HatirlaticiDurumu.acik);
    expect(h.etkinAn.isAfter(sabitAn), isTrue);
  });
}
