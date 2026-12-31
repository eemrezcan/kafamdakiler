import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kafamdakiler/data/services/database/app_database.dart';

void main() {
  test('schema 3 -> 17: the reminder, action and day view cache tables are added; the capture cache and the queue survive', () async {
    final klasor = Directory.systemTemp.createTempSync('yukseltme3');
    addTearDown(() => klasor.deleteSync(recursive: true));
    final dosya = File('${klasor.path}/eski3.sqlite');

    // A database as version 3 left it: a queued capture, a cached capture, user_version 3.
    final db = AppDatabase(NativeDatabase(dosya, setup: (raw) {
      if (raw.select('PRAGMA user_version').first.values.first != 0) return;
      raw.execute('''
        CREATE TABLE bekleyen_islemler (
          id TEXT NOT NULL PRIMARY KEY,
          tur INTEGER NOT NULL,
          hedef_id TEXT NOT NULL,
          tarih TEXT NULL,
          govde TEXT NOT NULL,
          olusturulma INTEGER NOT NULL,
          gonderildi INTEGER NOT NULL DEFAULT 0 CHECK (gonderildi IN (0, 1)),
          hata TEXT NULL
        )
      ''');
      raw.execute('CREATE TABLE yakalama_onbellek (id TEXT NOT NULL PRIMARY KEY, sira INTEGER NOT NULL, govde TEXT NOT NULL)');
      raw.execute("INSERT INTO bekleyen_islemler VALUES ('y1', 3, 'y1', NULL, '{\"metin\":\"x\"}', 1793000000, 0, NULL)");
      raw.execute("INSERT INTO yakalama_onbellek VALUES ('y2', 0, '{}')");
      raw.execute('PRAGMA user_version = 3');
    }));
    addTearDown(db.close);

    expect(await db.select(db.hatirlaticiOnbellek).get(), isEmpty, reason: 'the reminder table exists');
    expect(await tablolar(db, ['proje_onbellek', 'gelen_onbellek', 'brifing_onbellek']), isEmpty, reason: 'removed tables are not made');
    expect((await db.select(db.bekleyenIslemler).get()).single.id, 'y1');
    expect((await db.select(db.yakalamaOnbellek).get()).single.id, 'y2');
    final surum = await db.customSelect('PRAGMA user_version').getSingle();
    expect(surum.data.values.first, 17);
  });

  test('schema 2 -> 17: all the new cache tables are added and the queue survives', () async {
    final klasor = Directory.systemTemp.createTempSync('yukseltme');
    addTearDown(() => klasor.deleteSync(recursive: true));
    final dosya = File('${klasor.path}/eski.sqlite');

    // A database exactly as version 2 of the app left it: a queue row and
    // user_version 2. `setup` runs before drift looks at the version.
    final db = AppDatabase(NativeDatabase(dosya, setup: (raw) {
      if (raw.select('PRAGMA user_version').first.values.first != 0) return;
      raw.execute('''
        CREATE TABLE bekleyen_islemler (
          id TEXT NOT NULL PRIMARY KEY,
          tur INTEGER NOT NULL,
          hedef_id TEXT NOT NULL,
          tarih TEXT NULL,
          govde TEXT NOT NULL,
          olusturulma INTEGER NOT NULL,
          gonderildi INTEGER NOT NULL DEFAULT 0 CHECK (gonderildi IN (0, 1)),
          hata TEXT NULL
        )
      ''');
      raw.execute("INSERT INTO bekleyen_islemler VALUES ('b1', 0, 'a1', '2026-10-31', '{\"miktar\":6}', 1793000000, 0, NULL)");
      raw.execute('PRAGMA user_version = 2');
    }));
    addTearDown(db.close);

    expect(await db.select(db.yakalamaOnbellek).get(), isEmpty, reason: 'the new table exists');
    final kuyruk = await db.select(db.bekleyenIslemler).get();
    expect(kuyruk.single.id, 'b1');
    expect(kuyruk.single.tur, BekleyenTur.gunYaz);
    final surum = await db.customSelect('PRAGMA user_version').getSingle();
    expect(surum.data.values.first, 17);
  });

  test('schema 4 -> 17:the reminder and action cache tables are added and can be written; the queue survives', () async {
    final klasor = Directory.systemTemp.createTempSync('yukseltme4');
    addTearDown(() => klasor.deleteSync(recursive: true));
    final dosya = File('${klasor.path}/eski4.sqlite');

    // A database as version 4 left it: a queued capture and a cached project, user_version 4.
    final db = AppDatabase(NativeDatabase(dosya, setup: (raw) {
      if (raw.select('PRAGMA user_version').first.values.first != 0) return;
      raw.execute('''
        CREATE TABLE bekleyen_islemler (
          id TEXT NOT NULL PRIMARY KEY,
          tur INTEGER NOT NULL,
          hedef_id TEXT NOT NULL,
          tarih TEXT NULL,
          govde TEXT NOT NULL,
          olusturulma INTEGER NOT NULL,
          gonderildi INTEGER NOT NULL DEFAULT 0 CHECK (gonderildi IN (0, 1)),
          hata TEXT NULL
        )
      ''');
      raw.execute('CREATE TABLE proje_onbellek (id TEXT NOT NULL PRIMARY KEY, sira INTEGER NOT NULL, govde TEXT NOT NULL)');
      raw.execute("INSERT INTO bekleyen_islemler VALUES ('y1', 3, 'y1', NULL, '{\"metin\":\"x\"}', 1793000000, 0, NULL)");
      raw.execute("INSERT INTO proje_onbellek VALUES ('kitap-kulubu', 0, '{}')");
      raw.execute('PRAGMA user_version = 4');
    }));
    addTearDown(db.close);

    expect(await db.select(db.hatirlaticiOnbellek).get(), isEmpty, reason: 'the new table exists');
    await db.into(db.hatirlaticiOnbellek).insert(HatirlaticiOnbellekCompanion.insert(id: 'h1', sira: 0, govde: '{}'));
    expect(await db.select(db.hatirlaticiOnbellek).get(), hasLength(1), reason: 'and can be written');
    expect((await db.select(db.bekleyenIslemler).get()).single.id, 'y1');
    expect(await tablolar(db, ['proje_onbellek']), isEmpty, reason: 'the project pages are gone');
    final surum = await db.customSelect('PRAGMA user_version').getSingle();
    expect(surum.data.values.first, 17);
  });

  test('schema 5 -> 17:the action cache table is added with its "announced" flag; the reminder cache and the queue survive', () async {
    final klasor = Directory.systemTemp.createTempSync('yukseltme5');
    addTearDown(() => klasor.deleteSync(recursive: true));
    final dosya = File('${klasor.path}/eski5.sqlite');

    // A database as version 5 left it: a queued reminder write and a cached reminder, user_version 5.
    final db = AppDatabase(NativeDatabase(dosya, setup: (raw) {
      if (raw.select('PRAGMA user_version').first.values.first != 0) return;
      raw.execute('''
        CREATE TABLE bekleyen_islemler (
          id TEXT NOT NULL PRIMARY KEY,
          tur INTEGER NOT NULL,
          hedef_id TEXT NOT NULL,
          tarih TEXT NULL,
          govde TEXT NOT NULL,
          olusturulma INTEGER NOT NULL,
          gonderildi INTEGER NOT NULL DEFAULT 0 CHECK (gonderildi IN (0, 1)),
          hata TEXT NULL
        )
      ''');
      raw.execute('CREATE TABLE hatirlatici_onbellek (id TEXT NOT NULL PRIMARY KEY, sira INTEGER NOT NULL, govde TEXT NOT NULL)');
      raw.execute("INSERT INTO bekleyen_islemler VALUES ('h1', 9, 'h1', NULL, '{}', 1793000000, 0, NULL)");
      raw.execute("INSERT INTO hatirlatici_onbellek VALUES ('h2', 0, '{}')");
      raw.execute('PRAGMA user_version = 5');
    }));
    addTearDown(db.close);

    expect(await db.select(db.eylemOnbellek).get(), isEmpty, reason: 'the new table exists');
    await db.into(db.eylemOnbellek).insert(EylemOnbellekCompanion.insert(id: 'e1', sira: 0, govde: '{}'));
    final satir = (await db.select(db.eylemOnbellek).get()).single;
    expect(satir.bildirildi, isFalse, reason: 'not announced until a notification was shown');
    expect((await db.select(db.bekleyenIslemler).get()).single.tur, BekleyenTur.hatirlaticiYaptim);
    expect((await db.select(db.hatirlaticiOnbellek).get()).single.id, 'h2');
    final surum = await db.customSelect('PRAGMA user_version').getSingle();
    expect(surum.data.values.first, 17);
  });

  test('the new queue kinds are appended after the old ones (the column stores the index)', () {
    expect(BekleyenTur.gunYaz.index, 0);
    expect(BekleyenTur.oturumEkle.index, 1);
    expect(BekleyenTur.gunSil.index, 2);
    expect(BekleyenTur.yakalamaEkle.index, 3);
    expect(BekleyenTur.yakalamaGuncelle.index, 4);
    expect(BekleyenTur.yakalamaSil.index, 5);
    expect(BekleyenTur.hatirlaticiEkle.index, 6);
    expect(BekleyenTur.hatirlaticiGuncelle.index, 7);
    expect(BekleyenTur.hatirlaticiSil.index, 8);
    expect(BekleyenTur.hatirlaticiYaptim.index, 9);
    expect(BekleyenTur.hatirlaticiErtele.index, 10);
    expect(BekleyenTur.eylemUygula.index, 11);
    expect(BekleyenTur.eylemReddet.index, 12);
    expect(BekleyenTur.eylemGeriAl.index, 13);
    expect(BekleyenTur.eskiMaddeEkle.index, 14);
    expect(BekleyenTur.eskiMaddeIsaretle.index, 15);
    expect(BekleyenTur.eskiMaddeDevret.index, 16);
    expect(BekleyenTur.eskiMaddeNot.index, 17);
    expect(BekleyenTur.beyinGorevEkle.index, 18);
    expect(BekleyenTur.beyinGorevBitir.index, 19);
    expect(BekleyenTur.eskiGunlereBol.index, 20);
    expect(BekleyenTur.gelenIsle.index, 21);
    expect(BekleyenTur.gelenSil.index, 22);
    expect(BekleyenTur.gunYaptim.index, 23);
    expect(BekleyenTur.gunOgeEkle.index, 24);
    expect(BekleyenTur.ogeHatirlaticiYaz.index, 25);
    expect(BekleyenTur.ogeHatirlaticiSil.index, 26);
    expect(BekleyenTur.dundenBirak.index, 27);
    expect(BekleyenTur.ayarGunYaz.index, 28);
    expect(BekleyenTur.gunDevret.index, 29);
    expect(BekleyenTur.eskiAsistanGirdi.index, 30);
    expect(BekleyenTur.eskiAsistanCevap.index, 31);
    expect(BekleyenTur.bildirimOkundu.index, 32);
    expect(BekleyenTur.bildirimHepsiOkundu.index, 33);
    expect(BekleyenTur.gunOgeDuzenle.index, 34);
    expect(BekleyenTur.gunOgeSil.index, 35);
    expect(BekleyenTur.gunBugunCek.index, 36);
    expect(BekleyenTur.gunDundenAl.index, 37);
    expect(BekleyenTur.gunSira.index, 38);
    expect(BekleyenTur.gunBugundenCikar.index, 39);
    expect(BekleyenTur.yakalamaGeriKoy.index, 40);
    expect(BekleyenTur.yakalamaYenidenOku.index, 41);
    expect(BekleyenTur.antrenmanBaslat.index, 42);
    expect(BekleyenTur.antrenmanSet.index, 43);
    expect(BekleyenTur.antrenmanSetSil.index, 44);
    expect(BekleyenTur.antrenmanHareketSil.index, 45);
    expect(BekleyenTur.antrenmanDuzenle.index, 46);
    expect(BekleyenTur.antrenmanBitir.index, 47);
    expect(BekleyenTur.antrenmanSil.index, 48);
    expect(BekleyenTur.kiloYaz.index, 49);
    expect(BekleyenTur.kiloDuzenle.index, 50);
    expect(BekleyenTur.kiloSil.index, 51);
    expect(BekleyenTur.values, hasLength(52));
  });

  test('schema 15 -> 17: the workout and weight tables are added and can be written; the queue survives', () async {
    final klasor = Directory.systemTemp.createTempSync('yukseltme15');
    addTearDown(() => klasor.deleteSync(recursive: true));
    final dosya = File('${klasor.path}/eski15.sqlite');

    // A database as version 15 left it: a queued to-do write and a cached notification page, user_version 15.
    final db = AppDatabase(NativeDatabase(dosya, setup: (raw) {
      if (raw.select('PRAGMA user_version').first.values.first != 0) return;
      raw.execute('''
        CREATE TABLE bekleyen_islemler (
          id TEXT NOT NULL PRIMARY KEY,
          tur INTEGER NOT NULL,
          hedef_id TEXT NOT NULL,
          tarih TEXT NULL,
          govde TEXT NOT NULL,
          olusturulma INTEGER NOT NULL,
          gonderildi INTEGER NOT NULL DEFAULT 0 CHECK (gonderildi IN (0, 1)),
          hata TEXT NULL,
          uyari TEXT NULL
        )
      ''');
      raw.execute('CREATE TABLE bildirim_onbellek (id TEXT NOT NULL PRIMARY KEY, sira INTEGER NOT NULL, govde TEXT NOT NULL)');
      raw.execute("INSERT INTO bekleyen_islemler VALUES ('b1', 39, 'g1', '2026-12-30', '{}', 1793000000, 0, NULL, NULL)");
      raw.execute("INSERT INTO bildirim_onbellek VALUES ('n1', 0, '{}')");
      raw.execute('PRAGMA user_version = 15');
    }));
    addTearDown(db.close);

    expect((await db.select(db.bekleyenIslemler).get()).single.tur, BekleyenTur.gunBugundenCikar);
    expect((await db.select(db.bildirimOnbellek).get()).single.id, 'n1');
    expect(await db.select(db.antrenmanKayitlari).get(), isEmpty, reason: 'the new tables exist');
    expect(await db.select(db.olcumOnbellek).get(), isEmpty);
    await db.into(db.antrenmanKayitlari).insert(AntrenmanKayitlariCompanion.insert(id: 'a1', govde: '{}'));
    await db.into(db.olcumOnbellek).insert(OlcumOnbellekCompanion.insert(anahtar: 'kilo.liste', govde: '[]', okunma: DateTime.utc(2026, 12, 31)));
    expect(await db.select(db.antrenmanKayitlari).get(), hasLength(1));
    expect(await db.select(db.olcumOnbellek).get(), hasLength(1));
    final surum = await db.customSelect('PRAGMA user_version').getSingle();
    expect(surum.data.values.first, 17);
  });

  test('schema 7 -> 17: the queued day plan write and the day plan cache are dropped', () async {
    final klasor = Directory.systemTemp.createTempSync('yukseltme7');
    addTearDown(() => klasor.deleteSync(recursive: true));
    final dosya = File('${klasor.path}/eski7.sqlite');

    // A database as version 7 left it: a queued day plan write (with its "uyari" column), a cached day, user_version 7.
    final db = AppDatabase(NativeDatabase(dosya, setup: (raw) {
      if (raw.select('PRAGMA user_version').first.values.first != 0) return;
      raw.execute('''
        CREATE TABLE bekleyen_islemler (
          id TEXT NOT NULL PRIMARY KEY,
          tur INTEGER NOT NULL,
          hedef_id TEXT NOT NULL,
          tarih TEXT NULL,
          govde TEXT NOT NULL,
          olusturulma INTEGER NOT NULL,
          gonderildi INTEGER NOT NULL DEFAULT 0 CHECK (gonderildi IN (0, 1)),
          hata TEXT NULL,
          uyari TEXT NULL
        )
      ''');
      raw.execute('CREATE TABLE gun_plani_onbellek (tarih TEXT NOT NULL PRIMARY KEY, govde TEXT NOT NULL, okunma INTEGER NOT NULL)');
      raw.execute("INSERT INTO bekleyen_islemler VALUES ('m1', 14, 'm1', '2026-11-07', '{}', 1793000000, 0, NULL, NULL)");
      raw.execute("INSERT INTO gun_plani_onbellek VALUES ('2026-11-07', '{}', 1793000000)");
      raw.execute('PRAGMA user_version = 7');
    }));
    addTearDown(db.close);

    expect(await db.select(db.bekleyenIslemler).get(), isEmpty, reason: 'a queued write for the brain\'s day plan is dropped: the plan is gone');
    final eskiTablo = await db.customSelect("SELECT name FROM sqlite_master WHERE name IN ('gun_plani_onbellek', 'sabah_birakilanlar')").get();
    expect(eskiTablo, isEmpty, reason: 'the day plan cache of the old plan card is gone: the day view replaced it');
    final surum = await db.customSelect('PRAGMA user_version').getSingle();
    expect(surum.data.values.first, 17);
  });

  test('schema 8 -> 17: the settings table is added; the inbox cache and the queued inbox write are dropped', () async {
    final klasor = Directory.systemTemp.createTempSync('yukseltme8');
    addTearDown(() => klasor.deleteSync(recursive: true));
    final dosya = File('${klasor.path}/eski8.sqlite');

    // A database as version 8 left it: a queued inbox write, a cached inbox card, user_version 8.
    final db = AppDatabase(NativeDatabase(dosya, setup: (raw) {
      if (raw.select('PRAGMA user_version').first.values.first != 0) return;
      raw.execute('''
        CREATE TABLE bekleyen_islemler (
          id TEXT NOT NULL PRIMARY KEY,
          tur INTEGER NOT NULL,
          hedef_id TEXT NOT NULL,
          tarih TEXT NULL,
          govde TEXT NOT NULL,
          olusturulma INTEGER NOT NULL,
          gonderildi INTEGER NOT NULL DEFAULT 0 CHECK (gonderildi IN (0, 1)),
          hata TEXT NULL,
          uyari TEXT NULL
        )
      ''');
      raw.execute('CREATE TABLE gelen_onbellek (id TEXT NOT NULL PRIMARY KEY, sira INTEGER NOT NULL, govde TEXT NOT NULL)');
      raw.execute("INSERT INTO bekleyen_islemler VALUES ('g1', 21, 'kart', NULL, '{}', 1793000000, 0, NULL, NULL)");
      raw.execute("INSERT INTO gelen_onbellek VALUES ('kart', 0, '{}')");
      raw.execute('PRAGMA user_version = 8');
    }));
    addTearDown(db.close);

    expect(await db.select(db.ayarKayitlari).get(), isEmpty, reason: 'the new table exists');
    await db.into(db.ayarKayitlari).insert(AyarKayitlariCompanion.insert(anahtar: 'brifing.saat', deger: '07:00'));
    expect((await db.select(db.ayarKayitlari).get()).single.deger, '07:00');
    expect(await db.select(db.bekleyenIslemler).get(), isEmpty, reason: 'there is nowhere to send an inbox decision');
    expect(await tablolar(db, ['gelen_onbellek', 'brifing_onbellek']), isEmpty);
    final surum = await db.customSelect('PRAGMA user_version').getSingle();
    expect(surum.data.values.first, 17);
  });

  test('schema 6 -> 17: the "uyari" column is added; queued writes and the action cache survive', () async {
    final klasor = Directory.systemTemp.createTempSync('yukseltme6');
    addTearDown(() => klasor.deleteSync(recursive: true));
    final dosya = File('${klasor.path}/eski6.sqlite');

    // A database as version 6 left it: a queued approval decision (no "uyari" column yet), a cached action, user_version 6.
    final db = AppDatabase(NativeDatabase(dosya, setup: (raw) {
      if (raw.select('PRAGMA user_version').first.values.first != 0) return;
      raw.execute('''
        CREATE TABLE bekleyen_islemler (
          id TEXT NOT NULL PRIMARY KEY,
          tur INTEGER NOT NULL,
          hedef_id TEXT NOT NULL,
          tarih TEXT NULL,
          govde TEXT NOT NULL,
          olusturulma INTEGER NOT NULL,
          gonderildi INTEGER NOT NULL DEFAULT 0 CHECK (gonderildi IN (0, 1)),
          hata TEXT NULL
        )
      ''');
      raw.execute('CREATE TABLE eylem_onbellek (id TEXT NOT NULL PRIMARY KEY, sira INTEGER NOT NULL, govde TEXT NOT NULL, bildirildi INTEGER NOT NULL DEFAULT 0 CHECK (bildirildi IN (0, 1)))');
      raw.execute("INSERT INTO bekleyen_islemler VALUES ('e1', 11, 'e1', NULL, '{}', 1793000000, 0, NULL)");
      raw.execute("INSERT INTO eylem_onbellek VALUES ('e2', 0, '{}', 1)");
      raw.execute('PRAGMA user_version = 6');
    }));
    addTearDown(db.close);

    // The old queue row is read with the new column empty.
    final eski = (await db.select(db.bekleyenIslemler).get()).single;
    expect(eski.tur, BekleyenTur.eylemUygula);
    expect(eski.uyari, isNull);
    expect((await db.select(db.eylemOnbellek).get()).single.bildirildi, isTrue);

    // The new column can be set; the day plan tables of version 7 are not made for a database that never had them.
    expect(await db.customSelect("SELECT name FROM sqlite_master WHERE name IN ('gun_plani_onbellek', 'sabah_birakilanlar')").get(), isEmpty);
    await (db.update(db.bekleyenIslemler)..where((t) => t.id.equals('e1'))).write(const BekleyenIslemlerCompanion(uyari: Value('not')));
    expect((await db.select(db.bekleyenIslemler).get()).single.uyari, 'not');
    final surum = await db.customSelect('PRAGMA user_version').getSingle();
    expect(surum.data.values.first, 17);
  });

  test('schema 10 -> 17: the day view, calendar and notification caches are added and can be written; the timeline cache is dropped; the queue survives', () async {
    final klasor = Directory.systemTemp.createTempSync('yukseltme10');
    addTearDown(() => klasor.deleteSync(recursive: true));
    final dosya = File('${klasor.path}/eski10.sqlite');

    // A database as version 10 left it: a queued tick of a plan item, a cached timeline, user_version 10.
    final db = AppDatabase(NativeDatabase(dosya, setup: (raw) {
      if (raw.select('PRAGMA user_version').first.values.first != 0) return;
      raw.execute('''
        CREATE TABLE bekleyen_islemler (
          id TEXT NOT NULL PRIMARY KEY,
          tur INTEGER NOT NULL,
          hedef_id TEXT NOT NULL,
          tarih TEXT NULL,
          govde TEXT NOT NULL,
          olusturulma INTEGER NOT NULL,
          gonderildi INTEGER NOT NULL DEFAULT 0 CHECK (gonderildi IN (0, 1)),
          hata TEXT NULL,
          uyari TEXT NULL
        )
      ''');
      raw.execute('CREATE TABLE zaman_cizelgesi_onbellek (gun TEXT NOT NULL PRIMARY KEY, govde TEXT NOT NULL, okunma INTEGER NOT NULL)');
      raw.execute("INSERT INTO bekleyen_islemler VALUES ('b1', 15, 'a1b2c3', '2026-11-10', '{}', 1793000000, 0, NULL, NULL)");
      raw.execute("INSERT INTO zaman_cizelgesi_onbellek VALUES ('2026-11-09', '{}', 1793000000)");
      raw.execute('PRAGMA user_version = 10');
    }));
    addTearDown(db.close);

    expect(await db.select(db.bekleyenIslemler).get(), isEmpty, reason: 'a queued write for the brain\'s day plan is dropped: the plan is gone');
    // The old timeline cache is gone: the day view replaced it.
    final eskiTablo = await db.customSelect("SELECT name FROM sqlite_master WHERE name = 'zaman_cizelgesi_onbellek'").get();
    expect(eskiTablo, isEmpty);

    expect(await db.select(db.gunGorunumOnbellek).get(), isEmpty, reason: 'the new tables exist');
    expect(await db.select(db.takvimOnbellek).get(), isEmpty);
    expect(await db.select(db.bildirimOnbellek).get(), isEmpty);
    await db.into(db.bildirimOnbellek).insert(BildirimOnbellekCompanion.insert(id: 'n1', sira: 0, govde: '{}'));
    expect(await db.select(db.bildirimOnbellek).get(), hasLength(1));
    await db.into(db.gunGorunumOnbellek).insert(GunGorunumOnbellekCompanion.insert(tarih: '2026-11-10', govde: '{}', okunma: DateTime.utc(2026, 11, 10)));
    await db.into(db.takvimOnbellek).insert(TakvimOnbellekCompanion.insert(aralik: '2026-11-09/2026-11-15', govde: '{}', okunma: DateTime.utc(2026, 11, 10)));
    expect(await db.select(db.gunGorunumOnbellek).get(), hasLength(1));
    expect(await db.select(db.takvimOnbellek).get(), hasLength(1));

    // The new kinds can be queued on the upgraded database.
    await db.into(db.bekleyenIslemler).insert(BekleyenIslemlerCompanion.insert(
          id: 'b2',
          tur: BekleyenTur.gunYaptim,
          hedefId: 'm:a1b2c3',
          govde: '{"geri":false}',
          olusturulma: DateTime.utc(2026, 11, 10),
        ));
    expect((await db.select(db.bekleyenIslemler).get()).map((b) => b.tur), [BekleyenTur.gunYaptim]);
    final surum = await db.customSelect('PRAGMA user_version').getSingle();
    expect(surum.data.values.first, 17);
  });

  test('schema 12 -> 17: the day plan cache and the let-go list of the old plan card are dropped; everything else survives', () async {
    final klasor = Directory.systemTemp.createTempSync('yukseltme12');
    addTearDown(() => klasor.deleteSync(recursive: true));
    final dosya = File('${klasor.path}/eski12.sqlite');

    // A database as version 12 left it: the two old tables with a row each, a queued reminder, a cached notification page.
    final db = AppDatabase(NativeDatabase(dosya, setup: (raw) {
      if (raw.select('PRAGMA user_version').first.values.first != 0) return;
      raw.execute('''
        CREATE TABLE bekleyen_islemler (
          id TEXT NOT NULL PRIMARY KEY,
          tur INTEGER NOT NULL,
          hedef_id TEXT NOT NULL,
          tarih TEXT NULL,
          govde TEXT NOT NULL,
          olusturulma INTEGER NOT NULL,
          gonderildi INTEGER NOT NULL DEFAULT 0 CHECK (gonderildi IN (0, 1)),
          hata TEXT NULL,
          uyari TEXT NULL
        )
      ''');
      raw.execute('CREATE TABLE gun_plani_onbellek (tarih TEXT NOT NULL PRIMARY KEY, govde TEXT NOT NULL, okunma INTEGER NOT NULL)');
      raw.execute('CREATE TABLE sabah_birakilanlar (id TEXT NOT NULL, tarih TEXT NOT NULL, PRIMARY KEY (id, tarih))');
      raw.execute('CREATE TABLE bildirim_onbellek (id TEXT NOT NULL PRIMARY KEY, sira INTEGER NOT NULL, govde TEXT NOT NULL)');
      raw.execute("INSERT INTO bekleyen_islemler VALUES ('b1', 25, 'm:aa11bb', '2026-11-10', '{}', 1793000000, 0, NULL, NULL)");
      raw.execute("INSERT INTO gun_plani_onbellek VALUES ('2026-11-09', '{}', 1793000000)");
      raw.execute("INSERT INTO sabah_birakilanlar VALUES ('a3f09c', '2026-11-09')");
      raw.execute("INSERT INTO bildirim_onbellek VALUES ('n1', 0, '{}')");
      raw.execute('PRAGMA user_version = 12');
    }));
    addTearDown(db.close);

    expect((await db.select(db.bekleyenIslemler).get()).single.tur, BekleyenTur.ogeHatirlaticiYaz);
    expect((await db.select(db.bildirimOnbellek).get()).single.id, 'n1');
    expect(await db.customSelect("SELECT name FROM sqlite_master WHERE name IN ('gun_plani_onbellek', 'sabah_birakilanlar')").get(), isEmpty);
    final surum = await db.customSelect('PRAGMA user_version').getSingle();
    expect(surum.data.values.first, 17);
  });

  test('schema 14 -> 17: the caches of the removed screens and the queued inbox decisions are dropped; the rest survives', () async {
    final klasor = Directory.systemTemp.createTempSync('yukseltme14');
    addTearDown(() => klasor.deleteSync(recursive: true));
    final dosya = File('${klasor.path}/eski14.sqlite');
    const eskiTablolar = ['gelen_onbellek', 'proje_onbellek', 'asistan_akis_onbellek', 'brifing_onbellek'];

    final db = AppDatabase(NativeDatabase(dosya, setup: (raw) {
      if (raw.select('PRAGMA user_version').first.values.first != 0) return;
      raw.execute('''
        CREATE TABLE bekleyen_islemler (
          id TEXT NOT NULL PRIMARY KEY,
          tur INTEGER NOT NULL,
          hedef_id TEXT NOT NULL,
          tarih TEXT NULL,
          govde TEXT NOT NULL,
          olusturulma INTEGER NOT NULL,
          gonderildi INTEGER NOT NULL DEFAULT 0 CHECK (gonderildi IN (0, 1)),
          hata TEXT NULL,
          uyari TEXT NULL
        )
      ''');
      for (final tablo in eskiTablolar) {
        raw.execute('CREATE TABLE $tablo (id TEXT NOT NULL PRIMARY KEY, govde TEXT NOT NULL)');
        raw.execute("INSERT INTO $tablo VALUES ('x', '{}')");
      }
      // A queued inbox placement (21) and deletion (22), a capture (3) and an assistant input (30).
      for (final (id, tur) in [('g1', 21), ('g2', 22), ('y1', 3), ('a1', 30)]) {
        raw.execute("INSERT INTO bekleyen_islemler VALUES ('$id', $tur, '$id', NULL, '{}', 1793000000, 0, NULL, NULL)");
      }
      raw.execute('PRAGMA user_version = 14');
    }));
    addTearDown(db.close);

    expect((await db.select(db.bekleyenIslemler).get()).map((b) => b.id), unorderedEquals(['y1', 'a1']));
    expect(await tablolar(db, eskiTablolar), isEmpty);
    final surum = await db.customSelect('PRAGMA user_version').getSingle();
    expect(surum.data.values.first, 17);
  });
}

/// The ones of [adlar] that are still tables of [db].
Future<List<String>> tablolar(AppDatabase db, List<String> adlar) async {
  final satirlar = await db.customSelect("SELECT name FROM sqlite_master WHERE type = 'table'").get();
  return [for (final s in satirlar) if (adlar.contains(s.data['name'])) s.data['name'] as String];
}
