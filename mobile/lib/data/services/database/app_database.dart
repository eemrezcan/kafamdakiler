import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

part 'app_database.g.dart';

/// Cache of `GET /api/aliskanliklar`: the DTO JSON, replaced as a whole.
class AliskanlikOnbellek extends Table {
  TextColumn get id => text()();
  IntColumn get sira => integer()();
  TextColumn get govde => text()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Cache of shelf items (`OgeDto` JSON).
class OgeOnbellek extends Table {
  TextColumn get id => text()();
  TextColumn get aliskanlikId => text()();
  TextColumn get govde => text()();

  @override
  Set<Column> get primaryKey => {id};
}

/// What a queued write does.
enum BekleyenTur {
  /// `PUT /api/aliskanliklar/{hedefId}/kayitlar/{tarih}` with a `GunYaz` body.
  gunYaz,

  /// `POST /api/ogeler/{hedefId}/oturumlar` with an `OturumEkle` body.
  oturumEkle,

  /// `DELETE /api/aliskanliklar/{hedefId}/kayitlar/{tarih}` (day back to zero).
  /// Appended last: the column stores the enum index.
  gunSil,

  /// `POST /api/yakalamalar` with a `YakalamaGovde` body; the queue id is the
  /// capture id, [hedefId] too. Appended last: the column stores the enum index.
  yakalamaEkle,

  /// `PUT /api/yakalamalar/{hedefId}` with a `YakalamaGovde` body.
  yakalamaGuncelle,

  /// `DELETE /api/yakalamalar/{hedefId}`.
  yakalamaSil,

  /// `POST /api/hatirlaticilar` with a `HatirlaticiYaz` body; the queue id is the reminder id, [hedefId] too.
  /// Appended last: the column stores the enum index.
  hatirlaticiEkle,

  /// `PUT /api/hatirlaticilar/{hedefId}` with a `HatirlaticiYaz` body.
  hatirlaticiGuncelle,

  /// `DELETE /api/hatirlaticilar/{hedefId}`.
  hatirlaticiSil,

  /// `POST /api/hatirlaticilar/{hedefId}/yaptim`.
  hatirlaticiYaptim,

  /// `POST /api/hatirlaticilar/{hedefId}/ertele` with `{"sure": "1s" | "yarin"}`.
  hatirlaticiErtele,

  /// `POST /api/eylemler/{hedefId}/uygula`; the body is `{}` or `{"yuk": {...}}` (a corrected payload).
  /// Appended last: the column stores the enum index.
  eylemUygula,

  /// `POST /api/eylemler/{hedefId}/reddet` with `{"birDahaOnerme": bool}`.
  eylemReddet,

  /// `POST /api/eylemler/{hedefId}/geri-al`.
  eylemGeriAl,

  // The brain's task writes (K2.3a, `/api/beyin/gorevler`). The queue id doubles as the `Idempotency-Key`, so a send repeated
  // after a lost answer is not applied twice. Each body is `{"istek": <the request body>, ...what the screen needs to show the
  // write before it is sent}`. The day plan writes of the brain (`/api/beyin/gunler`) are gone with the plan (K-0040/m05): their
  // slots stay so the stored indexes of the others keep their meaning; the upgrade to version 14 drops the entries of them.

  /// Retired: `POST /api/beyin/gunler/{tarih}/maddeler`.
  eskiMaddeEkle,

  /// Retired: `POST /api/beyin/gunler/{tarih}/isaretle`.
  eskiMaddeIsaretle,

  /// Retired: `POST /api/beyin/gunler/{tarih}/devret`.
  eskiMaddeDevret,

  /// Retired: `POST /api/beyin/gunler/{tarih}/not`.
  eskiMaddeNot,

  /// `POST /api/beyin/gorevler`; [hedefId] is the queue id.
  beyinGorevEkle,

  /// `POST /api/beyin/gorevler/{hedefId}/bitir`; [hedefId] is the task id.
  beyinGorevBitir,

  /// Retired: `POST /api/beyin/gorevler/{hedefId}/gunlere-bol`.
  eskiGunlereBol,

  // The inbox is gone (K-0042/m03): the slots stay, the upgrade to version 15 drops the entries of them.

  /// Retired: `POST /api/gelen/{kart}/isle`.
  gelenIsle,

  /// Retired: `DELETE /api/gelen/{kart}`.
  gelenSil,

  // The day view of the UI revision (K-0024, `/api/gun`). The queue id doubles as the `Idempotency-Key` where the server
  // takes one; [BekleyenIslemler.tarih] is the day of the route. Appended last.

  /// `POST /api/gun/{tarih}/yaptim` with `{"kimlik", "geri", "sureDk"?, "secim"?}`; [hedefId] is the row's typed id (`m:`, `g:`,
  /// `h:`). The body also keeps what only the phone needs (see [Esitleyici]).
  gunYaptim,

  /// `POST /api/gun/{tarih}/ogeler` with a `YeniOgeYaz` body; [hedefId] is the queue id (the new row has no id yet).
  gunOgeEkle,

  /// `POST` or `PUT /api/gun/{tarih}/ogeler/{hedefId}/hatirlatici` with a `HatirlaticiGovde` body (`guncelle` says which).
  ogeHatirlaticiYaz,

  /// `DELETE /api/gun/{tarih}/ogeler/{hedefId}/hatirlatici`.
  ogeHatirlaticiSil,

  /// `POST /api/gun/{tarih}/dunden/{hedefId}/birak`; [tarih] is today, [hedefId] the plan item id.
  dundenBirak,

  /// `PUT /api/ayarlar/gun` with a `GunAyari` body; [hedefId] is the queue id.
  ayarGunYaz,

  /// `POST /api/gun/{tarih}/devret` with `{"kimlik"}` (sözleşme E2: one carry-over for plan items, tasks and reminders);
  /// [hedefId] is the row's typed id. The body keeps what the next day's list needs to show the row before it is sent.
  gunDevret,

  // The old assistant is gone and so are its endpoints: the slots stay, so the stored indexes of the others keep their meaning.

  /// Retired: `POST /api/asistan/girdi`, body `{"girdi": {"id", "metin"?, "fotografId"?, ...}, "fotografYolu"?}`. What an
  /// earlier version left waiting is moved to a new capture, so nothing the person wrote is lost.
  eskiAsistanGirdi,

  /// Retired: `POST /api/asistan/sorular/{hedefId}/cevap` with `{"cevap"}`. The question is gone: refused, with the answer shown.
  eskiAsistanCevap,

  // The notification centre (M2). Appended last.

  /// `POST /api/bildirimler/{hedefId}/okundu`.
  bildirimOkundu,

  /// `POST /api/bildirimler/okundu` (all of them).
  bildirimHepsiOkundu,

  // The to-dos of the app (K-0040/m05). Appended last; [BekleyenIslemler.tarih] is the day of the route.

  /// `PUT /api/gun/{tarih}/ogeler/{hedefId}` with an `OgeDuzenle` body; [hedefId] is the to-do's typed id (`m:`).
  gunOgeDuzenle,

  /// `DELETE /api/gun/{tarih}/ogeler/{hedefId}`.
  gunOgeSil,

  /// `POST /api/gun/{tarih}/bugune-cek` with a `BugunCekYaz` body; [hedefId] is the queue id.
  gunBugunCek,

  /// `POST /api/gun/{tarih}/dunden/{hedefId}/al`; [tarih] is today, [hedefId] the to-do's Guid.
  gunDundenAl,

  /// `PUT /api/gun/{tarih}/sira` with `{"kimlikler": [...]}`; [hedefId] is the queue id.
  gunSira,

  // The tasks screen (K-0046). Appended last.

  /// `POST /api/gun/{tarih}/bugunden-cikar` with `{"gorevKimligi"}`; [hedefId] is the task id.
  gunBugundenCikar,

  // The capture screen (K-0047). Appended last.

  /// `POST /api/yakalamalar/{hedefId}/geri-koy`: back from "İşlenenler".
  yakalamaGeriKoy,

  /// `POST /api/yakalamalar/{hedefId}/yeniden-oku`: another try after "Okunamadı".
  yakalamaYenidenOku,

  // Workouts and weight (K-0048). Appended last. Of the workout kinds [hedefId] is the workout id and the queue id is the
  // entry's own; the ids of the sets and rows travel in the body. `{"ayna": true}` marks an entry that only mirrors the open
  // workout: the finishing request carries everything, so a refusal of such an entry is dropped without a word.

  /// `POST /api/spor/antrenmanlar` with `{"istek"}`: the open workout, its exercises without sets.
  antrenmanBaslat,

  /// A confirmed set: `PUT /api/spor/setler/{setId}`, or the POST under its exercise (added first when it is not there).
  antrenmanSet,

  /// `DELETE /api/spor/setler/{setId}`.
  antrenmanSetSil,

  /// `DELETE /api/spor/antrenmanlar/{hedefId}/hareketler/{satirId}`.
  antrenmanHareketSil,

  /// `PUT /api/spor/antrenmanlar/{hedefId}` with `{"istek"}`: day, times and note of a finished workout.
  antrenmanDuzenle,

  /// `POST /api/spor/antrenmanlar` with `{"istek"}`, `bitti: true`: a finished workout written whole in one request.
  antrenmanBitir,

  /// `DELETE /api/spor/antrenmanlar/{hedefId}`.
  antrenmanSil,

  /// `POST /api/kilo` with `{"kg"}`; [tarih] is the day, [hedefId] the id the phone made.
  kiloYaz,

  /// `PUT /api/kilo/{hedefId}` with `{"kg"}`; [tarih] is the day.
  kiloDuzenle,

  /// `DELETE /api/kilo/{hedefId}`.
  kiloSil,
}

/// Cache of `GET /api/yakalamalar` (`YakalamaDto` JSON, newest first), replaced as a whole.
class YakalamaOnbellek extends Table {
  TextColumn get id => text()();
  IntColumn get sira => integer()();
  TextColumn get govde => text()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Cache of `GET /api/hatirlaticilar` (`HatirlaticiDto` JSON in the server's order), replaced as a whole.
/// The reminders list and the notification plan read it offline, with the queued writes laid on top.
class HatirlaticiOnbellek extends Table {
  TextColumn get id => text()();
  IntColumn get sira => integer()();
  TextColumn get govde => text()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Cache of the approval queue (`EylemDto` JSON: the waiting, the applied and the failed ones), replaced as a whole.
/// The queue screen reads it offline, with the queued decisions laid on top. [bildirildi] remembers which waiting
/// actions already got a notification, so a sync does not announce the same one twice.
class EylemOnbellek extends Table {
  TextColumn get id => text()();
  IntColumn get sira => integer()();
  TextColumn get govde => text()();
  BoolColumn get bildirildi => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};
}

/// The last `GET /api/gun/{tarih}` answer per day (`GunGorunumDto` JSON), so Bugün and the calendar's day list show offline.
/// Only the days read lately are kept.
class GunGorunumOnbellek extends Table {
  /// "2026-11-10".
  TextColumn get tarih => text()();
  TextColumn get govde => text()();
  DateTimeColumn get okunma => dateTime()();

  @override
  Set<Column> get primaryKey => {tarih};
}

/// The last `GET /api/takvim` answer per range (`TakvimAraligiDto` JSON), keyed "2026-11-09/2026-11-15".
class TakvimOnbellek extends Table {
  TextColumn get aralik => text()();
  TextColumn get govde => text()();
  DateTimeColumn get okunma => dateTime()();

  @override
  Set<Column> get primaryKey => {aralik};
}

/// The newest page of `GET /api/bildirimler` (`BildirimOgesi` JSON, newest first), replaced as a whole.
class BildirimOnbellek extends Table {
  TextColumn get id => text()();
  IntColumn get sira => integer()();
  TextColumn get govde => text()();

  @override
  Set<Column> get primaryKey => {id};
}

/// The phone's own settings, one text value per key (the briefing hour, K2.7). Not synced.
class AyarKayitlari extends Table {
  TextColumn get anahtar => text()();
  TextColumn get deger => text()();

  @override
  Set<Column> get primaryKey => {anahtar};
}

/// The last `GET /api/ben` answer, so the role is known when offline.
class KullaniciOnbellek extends Table {
  IntColumn get id => integer()();
  TextColumn get govde => text()();

  @override
  Set<Column> get primaryKey => {id};
}

/// A running stopwatch: only the start instant is stored, so the elapsed time
/// is right after the app was in the background or was killed.
class KronometreKayitlari extends Table {
  /// Item id (Raf) or habit id (minute-based Sayac).
  TextColumn get hedefId => text()();
  DateTimeColumn get baslangic => dateTime()();

  @override
  Set<Column> get primaryKey => {hedefId};
}

/// What the workout and weight screens read, one JSON answer per key ("spor.gunler", "kilo.grafik/1a"), so they show offline.
class OlcumOnbellek extends Table {
  TextColumn get anahtar => text()();
  TextColumn get govde => text()();
  DateTimeColumn get okunma => dateTime()();

  @override
  Set<Column> get primaryKey => {anahtar};
}

/// The workouts the phone works on (`Antrenman` JSON): the open one, and finished or corrected ones until the server has
/// them. Unlike a cache this is the only copy of what is not sent yet.
class AntrenmanKayitlari extends Table {
  TextColumn get id => text()();
  TextColumn get govde => text()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Offline write queue. [id] is a client Guid v7 (K-0013); for
/// [BekleyenTur.oturumEkle] it is also the session id sent to the server.
class BekleyenIslemler extends Table {
  TextColumn get id => text()();
  IntColumn get tur => intEnum<BekleyenTur>()();

  /// Habit id for [BekleyenTur.gunYaz], item id for [BekleyenTur.oturumEkle].
  TextColumn get hedefId => text()();

  /// Habit day ("2026-10-31"); only for [BekleyenTur.gunYaz].
  TextColumn get tarih => text().nullable()();
  TextColumn get govde => text()();
  DateTimeColumn get olusturulma => dateTime()();
  BoolColumn get gonderildi => boolean().withDefault(const Constant(false))();

  /// Set when the server refused the entry for good (4xx); it is skipped later.
  TextColumn get hata => text().nullable()();

  /// A sent entry the user should still look at: the server said the write may have happened without a clear answer
  /// (202). Cleared by dismissing it.
  TextColumn get uyari => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

@DriftDatabase(
  tables: [
    AliskanlikOnbellek,
    OgeOnbellek,
    BekleyenIslemler,
    KullaniciOnbellek,
    KronometreKayitlari,
    YakalamaOnbellek,
    HatirlaticiOnbellek,
    EylemOnbellek,
    AyarKayitlari,
    GunGorunumOnbellek,
    TakvimOnbellek,
    BildirimOnbellek,
    OlcumOnbellek,
    AntrenmanKayitlari,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor]) : super(executor ?? driftDatabase(name: 'kafamdakiler'));

  @override
  int get schemaVersion => 17;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) => m.createAll(),
        onUpgrade: (m, from, to) async {
          if (from < 2) {
            await m.createTable(kullaniciOnbellek);
            await m.createTable(kronometreKayitlari);
          }
          if (from < 3) {
            await m.createTable(yakalamaOnbellek);
          }
          if (from < 5) {
            await m.createTable(hatirlaticiOnbellek);
          }
          if (from < 6) {
            await m.createTable(eylemOnbellek);
          }
          if (from < 7) {
            await m.addColumn(bekleyenIslemler, bekleyenIslemler.uyari);
          }
          if (from < 9) {
            await m.createTable(ayarKayitlari);
          }
          if (from >= 10 && from < 12) {
            // The timeline cache of the old Bugün; the day view replaced it.
            await m.database.customStatement('DROP TABLE IF EXISTS zaman_cizelgesi_onbellek');
          }
          if (from < 11) {
            await m.createTable(gunGorunumOnbellek);
            await m.createTable(takvimOnbellek);
          }
          if (from < 12) {
            await m.createTable(bildirimOnbellek);
          }
          if (from >= 7 && from < 13) {
            // The day plan cache and the "let go" list of the old plan card: the day view replaced them.
            await m.database.customStatement('DROP TABLE IF EXISTS gun_plani_onbellek');
            await m.database.customStatement('DROP TABLE IF EXISTS sabah_birakilanlar');
          }
          if (from < 14) {
            // The brain's day plan is gone: writes queued for it would only be refused.
            final eski = [
              BekleyenTur.eskiMaddeEkle,
              BekleyenTur.eskiMaddeIsaretle,
              BekleyenTur.eskiMaddeDevret,
              BekleyenTur.eskiMaddeNot,
              BekleyenTur.eskiGunlereBol,
            ].map((t) => t.index).join(', ');
            await m.database.customStatement('DELETE FROM bekleyen_islemler WHERE tur IN ($eski)');
          }
          if (from < 15) {
            // The inbox, the assistant screen and the project pages are gone (K-0042): their caches go, and so do the queued
            // inbox decisions, which have nowhere to be sent.
            final gelen = [BekleyenTur.gelenIsle, BekleyenTur.gelenSil].map((t) => t.index).join(', ');
            await m.database.customStatement('DELETE FROM bekleyen_islemler WHERE tur IN ($gelen)');
            for (final tablo in ['gelen_onbellek', 'proje_onbellek', 'asistan_akis_onbellek', 'brifing_onbellek']) {
              await m.database.customStatement('DROP TABLE IF EXISTS $tablo');
            }
          }
          // Version 16 is left to the capture screen's branch, written at the same time.
          if (from < 17) {
            await m.createTable(olcumOnbellek);
            await m.createTable(antrenmanKayitlari);
          }
        },
      );

  /// Sign-out: drops the cache and the offline queue (the user confirmed).
  Future<void> hepsiniTemizle() => transaction(() async {
        await delete(aliskanlikOnbellek).go();
        await delete(ogeOnbellek).go();
        await delete(bekleyenIslemler).go();
        await delete(kullaniciOnbellek).go();
        await delete(kronometreKayitlari).go();
        await delete(yakalamaOnbellek).go();
        await delete(hatirlaticiOnbellek).go();
        await delete(eylemOnbellek).go();
        await delete(ayarKayitlari).go();
        await delete(gunGorunumOnbellek).go();
        await delete(takvimOnbellek).go();
        await delete(bildirimOnbellek).go();
        await delete(olcumOnbellek).go();
        await delete(antrenmanKayitlari).go();
      });
}
