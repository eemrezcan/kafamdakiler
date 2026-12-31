import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';

import '../../utils/aliskanlik_gunu.dart';
import '../models/eylem.dart';
import '../models/gun_gorunum.dart';
import '../models/hatirlatici.dart';
import '../models/isler.dart';
import '../services/api_service.dart';
import '../services/database/app_database.dart';
import 'bekleyen_uygula.dart';
import 'bildirim_repository.dart';
import 'esitleyici.dart';
import 'gizli_projeler.dart';
import 'gun_repository.dart';
import 'hatirlatici_repository.dart';

/// The last copy of İşler on the phone and whether it is fresh from the server.
typedef IslerOkuma = ({Isler isler, bool cevrimdisi});

/// A project cannot be hidden yet: writes about it still wait on the phone, and the server refuses them once it is hidden.
class BekleyenYazmaVar implements Exception {
  const BekleyenYazmaVar();
}

/// The tasks screen (K-0046): the projects and tasks of the brain with the last copy kept on the phone, the writes of the screen (all
/// queued, so they work offline) and hiding a project (needs the network; the phone's copies are cleaned at once).
class IslerRepository extends ChangeNotifier {
  IslerRepository({
    required this._api,
    required this._db,
    required this._esitleyici,
    required this._gun,
    required this._hatirlaticilar,
    required this._bildirimler,
    required this._sahip,
    required this._okuyabilir,
    required this._bildirimleriYenidenKur,
  });

  static const _kopyaAnahtari = 'isler.kopya';
  static const _acikAnahtari = 'isler.acik';

  final ApiService _api;
  final AppDatabase _db;
  final Esitleyici _esitleyici;
  final GunRepository _gun;
  final HatirlaticiRepository _hatirlaticilar;
  final BildirimRepository _bildirimler;

  /// Only the Sahip hides projects and may read the hidden list.
  final bool Function() _sahip;

  /// The `beyin.oku` permission.
  final bool Function() _okuyabilir;

  /// Takes down the shown notifications of these reminders and plans the rest again.
  final Future<void> Function(Iterable<String> hatirlaticiIdleri) _bildirimleriYenidenKur;

  // Reads.

  /// From the server, kept; offline the kept copy with `cevrimdisi` true. Writes still waiting are laid on both. Any other failure
  /// (403, 502...) is thrown; after a 403 the kept copy is gone too.
  Future<IslerOkuma> oku() async {
    try {
      final isler = await _api.isler();
      // The Asistan cannot ask for the hidden list: a project that is no longer answered is treated as hidden.
      if (!_sahip()) await _kaybolanlariTemizle(isler);
      await _ayarYaz(_kopyaAnahtari, jsonEncode(isler.toJson()));
      return (isler: await _uygula(isler), cevrimdisi: false);
    } on DioException catch (e) {
      if (e.response?.statusCode == 403) await _ayarSil(_kopyaAnahtari);
      if (e.response != null) rethrow;
      final kopya = await yerel();
      if (kopya == null) rethrow;
      return (isler: kopya, cevrimdisi: true);
    }
  }

  /// The kept copy with the waiting writes; null when it was never read.
  Future<Isler?> yerel() async {
    final kopya = await _kopya();
    return kopya == null ? null : _uygula(kopya);
  }

  Future<Isler?> _kopya() async {
    final metin = await _ayarOku(_kopyaAnahtari);
    return metin == null ? null : Isler.fromJson(jsonDecode(metin) as Map<String, dynamic>);
  }

  Future<Isler> _uygula(Isler isler) async => islereBekleyenleriUygula(
        isler,
        geriAlinanlariAyikla(await gizliAyikla(_db, await _esitleyici.bekleyenler())),
        aliskanlikGunu(_gun.simdi),
      );

  /// The keys of what is open on the screen (projects and their sections), kept over restarts.
  Future<Set<String>> acikOlanlar() async {
    final metin = await _ayarOku(_acikAnahtari);
    return metin == null ? {} : {for (final a in jsonDecode(metin) as List) a as String};
  }

  Future<void> acikOlanlariYaz(Set<String> anahtarlar) => _ayarYaz(_acikAnahtari, jsonEncode(anahtarlar.toList()));

  // Writes: queued on the phone, then sent.

  Future<void> bugunAl(IslerGorev gorev) => _bugunYaz(
        gorev.kimlik,
        BekleyenTur.gunBugunCek,
        () => _esitleyici.gunBugunCekKuyrugaAl(_gun.bugun, BugunCekYaz(gorevKimligi: gorev.kimlik, baslik: gorev.baslik, oncelik: gorev.oncelik)),
      );

  Future<void> bugundenCikar(IslerGorev gorev) => _bugunYaz(
        gorev.kimlik,
        BekleyenTur.gunBugundenCikar,
        () => _esitleyici.gunBugundenCikarKuyrugaAl(_gun.bugun, gorev.kimlik, baslik: gorev.baslik),
      );

  /// The tasks whose write is being queued right now: a second press finds nothing in the queue yet.
  final _yazilanlar = <String>{};

  Future<void> _bugunYaz(String gorev, BekleyenTur tur, Future<void> Function() yaz) async {
    if (!_yazilanlar.add(gorev)) return;
    try {
      if (await _sonBugun(gorev) == tur) return;
      await yaz();
      _gun.kopyaDegisti();
    } finally {
      _yazilanlar.remove(gorev);
    }
  }

  /// What was last queued for the task's place on today's list, so a double tap queues one write.
  Future<BekleyenTur?> _sonBugun(String gorev) async {
    final tarih = tarihMetni(_gun.bugun);
    return (await _esitleyici.bekleyenler())
        .where((b) =>
            b.tarih == tarih &&
            ((b.tur == BekleyenTur.gunBugundenCikar && b.hedefId == gorev) ||
                (b.tur == BekleyenTur.gunBugunCek && (jsonDecode(b.govde) as Map<String, dynamic>)['gorevKimligi'] == gorev)))
        .lastOrNull
        ?.tur;
  }

  Future<void> gorevEkle({required String proje, required YeniGorev gorev}) => _esitleyici.gorevEkleKuyrugaAl(
        baslik: gorev.baslik,
        proje: proje,
        bitis: gorev.bitis == null ? null : tarihMetni(gorev.bitis!),
        sonrakiAdim: gorev.sonrakiAdim,
        oncelik: gorev.yuksek ? 'yuksek' : null,
        bugunAl: gorev.bugunAl ? tarihMetni(_gun.bugun) : null,
      );

  // Hiding (online only).

  /// The hidden projects from the server; what changed since the last look (hidden or brought back on the web too) is applied to the
  /// phone's copies.
  Future<List<GizliProje>> gizlenenler() async {
    final liste = await _api.gizlenenler();
    final bilinen = await gizlileriOku(_db);
    final simdiki = {for (final p in liste) p.kimlik};
    final acilan = bilinen.keys.where((k) => !simdiki.contains(k)).toList();
    final yeni = simdiki.difference(bilinen.keys.toSet());
    if (acilan.isNotEmpty) {
      await gizlileriYaz(_db, bilinen..removeWhere((k, _) => acilan.contains(k)));
      _gun.sunucuDegisti();
      unawaited(_bildirimleriYenidenKur(const []));
    }
    if (yeni.isNotEmpty) await _temizle(yeni);
    return liste;
  }

  /// Throws [BekleyenYazmaVar] when a write about the project could not be sent.
  Future<void> gizle(String kimlik) async {
    // What still waits goes first: the server refuses writes about a hidden project.
    await _esitleyici.gonderVeBekle();
    final projeler = (await _kopya())?.projeler ?? const <IslerProje>[];
    final proje = {
      kimlik: {for (final p in projeler) if (p.kimlik == kimlik) for (final g in p.gorevler) g.kimlik},
    };
    if ((await _esitleyici.bekleyenler()).any((b) => gizliKayit(b, proje))) throw const BekleyenYazmaVar();
    await _api.projeGizle(kimlik);
    await _temizle({kimlik});
  }

  Future<void> geriAc(String kimlik) async {
    await _api.projeGeriAc(kimlik);
    await gizlileriYaz(_db, (await gizlileriOku(_db))..remove(kimlik));
    _gun.sunucuDegisti();
    await _bildirimleriYenidenKur(const []);
  }

  /// Moves after each [esitle]: an open İşler tab reads the list again (the tab is kept alive, so it would stay on yesterday).
  int _esitlemeSayisi = 0;
  int get esitlemeSayisi => _esitlemeSayisi;

  /// After a sync: a project hidden elsewhere leaves the phone. A failed read changes nothing.
  Future<void> esitle() async {
    try {
      if (_sahip()) {
        await gizlenenler();
      } else if (_okuyabilir()) {
        await oku();
      }
    } on DioException {
      // Offline or the server refused: the next sync tries again.
    }
    _esitlemeSayisi++;
    notifyListeners();
  }

  /// For the Asistan: the projects of the kept copy that the server no longer answers leave the phone, the ones that are back are
  /// shown again.
  Future<void> _kaybolanlariTemizle(Isler yeni) async {
    final gelen = {for (final p in yeni.projeler) ?p.kimlik};
    final bilinen = await gizlileriOku(_db);
    if (bilinen.keys.any(gelen.contains)) {
      await gizlileriYaz(_db, bilinen..removeWhere((k, _) => gelen.contains(k)));
      _gun.sunucuDegisti();
    }
    final eski = await _kopya();
    final kaybolan = {for (final p in eski?.projeler ?? const <IslerProje>[]) if (p.kimlik != null && !gelen.contains(p.kimlik)) p.kimlik!};
    if (kaybolan.isNotEmpty) await _temizle(kaybolan);
  }

  /// Takes the projects [kimlikler] out of every copy on the phone, without needing the network. The queue is left as it is.
  Future<void> _temizle(Set<String> kimlikler) async {
    final kopya = await _kopya();
    final gizliler = await gizlileriOku(_db);
    for (final k in kimlikler) {
      gizliler[k] = {
        ...?gizliler[k],
        for (final p in kopya?.projeler ?? const <IslerProje>[])
          if (p.kimlik == k)
            for (final g in p.gorevler) g.kimlik,
      };
    }
    final gorevler = {for (final k in kimlikler) ...gizliler[k]!};

    // The server no longer answers the hidden reminders; when it can be asked that tells which rows of the copies were theirs.
    Set<String>? sunucudaki;
    try {
      sunucudaki = {for (final h in await _api.hatirlaticilariGetir()) h.id};
    } on DioException {
      sunucudaki = null;
    }

    // Nor the hidden suggestions (the phone's copy does not know their project).
    Set<String>? sunucudakiOneriler;
    try {
      sunucudakiOneriler = {
        for (final durum in const [EylemDurumu.bekliyor, EylemDurumu.uygulandi, EylemDurumu.hatali])
          for (final e in await _api.eylemleriGetir(durum)) e.id,
      };
    } on DioException {
      sunucudakiOneriler = null;
    }

    final gunler = await _db.select(_db.gunGorunumOnbellek).get();
    final araliklar = await _db.select(_db.takvimOnbellek).get();
    final cozulenGunler = [for (final s in gunler) (s, GunGorunum.fromJson(jsonDecode(s.govde) as Map<String, dynamic>))];
    final cozulenAraliklar = [for (final s in araliklar) (s, TakvimAraligi.fromJson(jsonDecode(s.govde) as Map<String, dynamic>))];

    bool projede(Yapilacak o) => kimlikler.contains(o.proje) || gorevler.contains(o.gorevKimligi);

    // First the to-dos and reminders that belong to the project, so the rows tied to them are found in every copy.
    final maddeler = <String>{};
    final hatirlaticiIdleri = <String>{};
    for (final o in [for (final (_, g) in cozulenGunler) ...g.ogeler, for (final (_, a) in cozulenAraliklar) ...a.yaklasan]) {
      if (!projede(o)) continue;
      if (o.maddeId != null) maddeler.add(o.maddeId!);
      if (o.hatirlaticiId != null) hatirlaticiIdleri.add(o.hatirlaticiId!);
      if (o.hatirlatici != null) hatirlaticiIdleri.add(o.hatirlatici!.id);
    }

    bool gizliHatirlatici(String id, String? madde, String? gorev) =>
        gorevler.contains(gorev) || maddeler.contains(madde) || hatirlaticiIdleri.contains(id) || (sunucudaki != null && !sunucudaki.contains(id));

    bool kalir(Yapilacak o) => !projede(o) && !(o.tur == YapilacakTuru.hatirlatici && gizliHatirlatici(o.hatirlaticiId ?? '', o.maddeId, o.gorevKimligi));

    final silinen = <String>{...hatirlaticiIdleri};
    await _db.transaction(() async {
      await gizlileriYaz(_db, gizliler);
      for (final s in await _db.select(_db.hatirlaticiOnbellek).get()) {
        final h = Hatirlatici.fromJson(jsonDecode(s.govde) as Map<String, dynamic>);
        if (!gizliHatirlatici(h.id, h.maddeId, h.gorevKimligi)) continue;
        silinen.add(h.id);
        await (_db.delete(_db.hatirlaticiOnbellek)..where((t) => t.id.equals(h.id))).go();
      }
      for (final (s, gun) in cozulenGunler) {
        final ogeler = gun.ogeler.where(kalir).toList();
        final yuk = ogeler.where((o) => o.yuke);
        final temiz = GunGorunum(
          tarih: gun.tarih,
          bugun: gun.bugun,
          kapandi: gun.kapandi,
          // No `ozet`: the assistant's sentence may name the project.
          yuk: gun.yuk.yenidenHesapla(
            acikTahminDk: yuk.fold<int>(0, (t, o) => t + (o.tahminDk ?? 0)),
            tahminsizSayi: yuk.where((o) => o.tahminDk == null).length,
          ),
          dundenKalanlar: [for (final d in gun.dundenKalanlar) if (!kimlikler.contains(d.proje) && !maddeler.contains(d.maddeId)) d],
          ogeler: ogeler,
          kaynaklar: gun.kaynaklar,
        );
        await (_db.update(_db.gunGorunumOnbellek)..where((t) => t.tarih.equals(s.tarih)))
            .write(GunGorunumOnbellekCompanion(govde: Value(jsonEncode(temiz.toJson()))));
      }
      for (final (s, aralik) in cozulenAraliklar) {
        final temiz = TakvimAraligi(gunler: aralik.gunler, yaklasan: aralik.yaklasan.where(kalir).toList());
        await (_db.update(_db.takvimOnbellek)..where((t) => t.aralik.equals(s.aralik)))
            .write(TakvimOnbellekCompanion(govde: Value(jsonEncode(temiz.toJson()))));
      }
      // When the server cannot say which suggestions are still shown, the copy goes as a whole.
      final oneriler = _db.delete(_db.eylemOnbellek);
      final kalanlar = sunucudakiOneriler;
      if (kalanlar != null) oneriler.where((t) => t.id.isNotIn(kalanlar));
      await oneriler.go();
      // A notification's text is the server's and can name the project anywhere: the kept page goes as a whole.
      await _bildirimler.kopyayiSil();
      if (kopya != null) {
        final temiz = Isler(tarih: kopya.tarih, projeler: [for (final p in kopya.projeler) if (!kimlikler.contains(p.kimlik)) p]);
        await _ayarYaz(_kopyaAnahtari, jsonEncode(temiz.toJson()));
      }
    });

    _gun.sunucuDegisti();
    _hatirlaticilar.kopyaDegisti();
    _bildirimler.kopyaDegisti();
    notifyListeners();
    await _bildirimleriYenidenKur(silinen);
  }

  Future<String?> _ayarOku(String anahtar) async =>
      (await (_db.select(_db.ayarKayitlari)..where((t) => t.anahtar.equals(anahtar))).getSingleOrNull())?.deger;

  Future<void> _ayarYaz(String anahtar, String deger) =>
      _db.into(_db.ayarKayitlari).insertOnConflictUpdate(AyarKayitlariCompanion.insert(anahtar: anahtar, deger: deger));

  Future<void> _ayarSil(String anahtar) => (_db.delete(_db.ayarKayitlari)..where((t) => t.anahtar.equals(anahtar))).go();
}
