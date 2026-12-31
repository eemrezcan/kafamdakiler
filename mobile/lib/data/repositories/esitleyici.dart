import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../../utils/aliskanlik_gunu.dart';
import '../models/eylem.dart';
import '../models/gun_gorunum.dart';
import '../models/gun.dart';
import '../models/hatirlatici.dart';
import '../models/oturum.dart';
import '../models/yakalama.dart';
import '../services/api_service.dart';
import '../services/database/app_database.dart';
import 'gizli_projeler.dart';
import 'olcum_gonderimi.dart';

/// Offline write queue and its sender.
///
/// Entries are written to the phone first ([gunYazKuyrugaAl], [gunSilKuyrugaAl],
/// [oturumKuyrugaAl], [yakalamaKuyrugaAl], [yakalamaDegistir],
/// [yakalamaSilKuyrugaAl]) and sent by [gonder], in the order they were made.
/// [gonder] is called after every write, when connectivity returns and when
/// the app comes to the foreground. Listeners are told whenever the queue
/// changed on the phone or entries reached the server.
class Esitleyici extends ChangeNotifier {
  Esitleyici({required this._api, required this._db, DateTime Function()? simdi})
      : _simdi = simdi ?? DateTime.now;

  static const _uuid = Uuid();

  final ApiService _api;
  final AppDatabase _db;
  final DateTime Function() _simdi;
  bool _calisiyor = false;

  /// Completes when the running send ends.
  Completer<void>? _suren;
  bool _tekrarIstendi = false;

  /// The row id the last sent tick answered.
  String? _yaptimSonucu;

  /// The capture body the last send carried, to see whether the user edited it while it was on its way.
  YakalamaGovde? _yakalamaGiden;

  /// Writes the answer of the last send into the phone's copy, so a sent row does not disappear until the next read.
  Future<void> Function()? _onbellekIsi;

  /// Counts the sends that changed server state; screens reload when it moves.
  int _gonderimSayisi = 0;
  int get gonderimSayisi => _gonderimSayisi;

  /// Counts the calls of [tazele], for the screens that read more than what they send.
  int _tazelemeSayisi = 0;
  int get tazelemeSayisi => _tazelemeSayisi;

  /// The connection or the app is back: the open screens read the server again, so nobody has to pull down to be rid of
  /// "Çevrimdışısın" or of yesterday's list.
  void tazele() {
    _tazelemeSayisi++;
    _gonderimSayisi++;
    notifyListeners();
  }

  /// Queues "the total of [tarih] is [govde]" for a Sayac habit.
  Future<String> gunYazKuyrugaAl(String aliskanlikId, DateTime tarih, GunYaz govde) {
    return _kuyrugaAl(
      id: _uuid.v7(),
      tur: BekleyenTur.gunYaz,
      hedefId: aliskanlikId,
      tarih: tarihMetni(tarih),
      govde: govde.toJson(),
    );
  }

  /// Queues "delete the record of [tarih]" (the day goes back to zero).
  Future<String> gunSilKuyrugaAl(String aliskanlikId, DateTime tarih) {
    return _kuyrugaAl(
      id: _uuid.v7(),
      tur: BekleyenTur.gunSil,
      hedefId: aliskanlikId,
      tarih: tarihMetni(tarih),
      govde: const {},
    );
  }

  /// Queues a session for an item. The Guid v7 is created here, so the server
  /// can recognise a repeated send.
  Future<String> oturumKuyrugaAl(String ogeId, OturumEkle ekle) {
    final id = _uuid.v7();
    final govde = OturumEkle(
      id: id,
      bitisKonum: ekle.bitisKonum,
      dakika: ekle.dakika,
      baslangicKonum: ekle.baslangicKonum,
      baslangicAni: ekle.baslangicAni,
    );
    return _kuyrugaAl(id: id, tur: BekleyenTur.oturumEkle, hedefId: ogeId, govde: govde.toJson());
  }

  /// Queues a new capture. [govde]`.yaz.id` is its Guid v7; the queue id is the
  /// same, so the server can recognise a repeated send.
  Future<String> yakalamaKuyrugaAl(YakalamaGovde govde) {
    final id = govde.yaz.id!;
    return _kuyrugaAl(id: id, tur: BekleyenTur.yakalamaEkle, hedefId: id, govde: govde.toJson());
  }

  /// Queues "the capture [id] becomes [govde]". When the capture still has an
  /// unsent entry (new, or an earlier edit; a refused one too) that entry's
  /// body is replaced instead and its refusal cleared, so it is tried again.
  /// Returns the replaced body, or null when a new entry was queued.
  Future<YakalamaGovde?> yakalamaDegistir(String id, YakalamaGovde govde) async {
    final YakalamaGovde? onceki = await _db.transaction(() async {
      final eski = await _yakalamaKayitlari(id, [BekleyenTur.yakalamaEkle, BekleyenTur.yakalamaGuncelle]);
      if (eski.isEmpty) return null;
      // Several unsent entries cannot exist (an edit rewrites the first one);
      // the first in queue order is the one to rewrite.
      final satir = eski.first;
      final once = jsonDecode(satir.govde) as Map<String, dynamic>;
      final yeni = govde.toJson();
      // What the entry already knows survives the rewrite: that it may have reached the server, that an earlier edit
      // changed the content, the switch, and the id of a photo that was already uploaded.
      if (once['denendi'] == true) yeni['denendi'] = true;
      if (once['icerikDegisti'] == true) yeni['icerikDegisti'] = true;
      yeni['claudeBaksin'] ??= once['claudeBaksin'];
      if (yeni['fotografYolu'] != null && yeni['fotografYolu'] == once['fotografYolu']) yeni['fotografId'] ??= once['fotografId'];
      yeni.removeWhere((_, v) => v == null);
      await (_db.update(_db.bekleyenIslemler)..where((t) => t.id.equals(satir.id))).write(
        BekleyenIslemlerCompanion(govde: Value(jsonEncode(yeni)), hata: const Value(null)),
      );
      return YakalamaGovde.fromJson(once);
    });
    if (onceki == null) {
      await _kuyrugaAl(id: _uuid.v7(), tur: BekleyenTur.yakalamaGuncelle, hedefId: id, govde: govde.toJson());
      return null;
    }
    notifyListeners();
    return onceki;
  }

  /// Queues "delete the capture [id]" and drops its other unsent entries. A capture that never reached the server is
  /// just taken out of the queue and nothing is sent; one that is being sent (or may have arrived without an answer)
  /// is deleted there too. Returns the local photo copies of the entries that were dropped, for the caller to delete.
  Future<List<String>> yakalamaSilKuyrugaAl(String id) async {
    final dosyalar = <String>[];
    final sunucuda = await _db.transaction(() async {
      final bekleyen = await _yakalamaKayitlari(id, BekleyenTur.values.where(_yakalamayaAit).toList());
      var yalnizTelefonda = false;
      for (final b in bekleyen.where((b) => _yakalamaTuru(b.tur) && b.tur != BekleyenTur.yakalamaSil)) {
        final govde = jsonDecode(b.govde) as Map<String, dynamic>;
        final yol = govde['fotografYolu'] as String?;
        if (yol != null) dosyalar.add(yol);
        if (b.tur == BekleyenTur.yakalamaEkle && govde['denendi'] != true) yalnizTelefonda = true;
      }
      await (_db.delete(_db.bekleyenIslemler)..where((t) => t.id.isIn([for (final b in bekleyen) b.id]))).go();
      return !yalnizTelefonda;
    });
    if (sunucuda) {
      await _kuyrugaAl(id: _uuid.v7(), tur: BekleyenTur.yakalamaSil, hedefId: id, govde: const {});
    } else {
      notifyListeners();
    }
    return dosyalar;
  }

  /// Queues "take the finished capture [id] back to the list".
  Future<String> yakalamaGeriKoyKuyrugaAl(String id) =>
      _kuyrugaAl(id: _uuid.v7(), tur: BekleyenTur.yakalamaGeriKoy, hedefId: id, govde: const {});

  /// Queues "read the capture [id] again".
  Future<String> yakalamaYenidenOkuKuyrugaAl(String id) =>
      _kuyrugaAl(id: _uuid.v7(), tur: BekleyenTur.yakalamaYenidenOku, hedefId: id, govde: const {});

  /// The entries whose body is a capture ([YakalamaGovde]), and the delete.
  static bool _yakalamaTuru(BekleyenTur t) =>
      t == BekleyenTur.yakalamaEkle || t == BekleyenTur.yakalamaGuncelle || t == BekleyenTur.yakalamaSil;

  /// Every entry of the capture screen.
  static bool _yakalamayaAit(BekleyenTur t) =>
      _yakalamaTuru(t) || t == BekleyenTur.yakalamaGeriKoy || t == BekleyenTur.yakalamaYenidenOku;

  static bool _eylemTuru(BekleyenTur t) =>
      t == BekleyenTur.eylemUygula || t == BekleyenTur.eylemReddet || t == BekleyenTur.eylemGeriAl;

  /// Unsent entries (refused ones included) of capture [id], in queue order.
  Future<List<BekleyenIslemlerData>> _yakalamaKayitlari(String id, List<BekleyenTur> turler) {
    return (_db.select(_db.bekleyenIslemler)
          ..where((t) => t.gonderildi.equals(false) & t.hedefId.equals(id) & t.tur.isInValues(turler))
          ..orderBy([(t) => OrderingTerm.asc(t.olusturulma), (t) => OrderingTerm.asc(t.id)]))
        .get();
  }

  Future<String> _kuyrugaAl({
    required String id,
    required BekleyenTur tur,
    required String hedefId,
    String? tarih,
    required Map<String, dynamic> govde,
  }) async {
    await _db.into(_db.bekleyenIslemler).insert(BekleyenIslemlerCompanion.insert(
          id: id,
          tur: tur,
          hedefId: hedefId,
          tarih: Value(tarih),
          govde: jsonEncode(govde),
          olusturulma: _simdi(),
        ));
    notifyListeners();
    return id;
  }

  /// Entries not sent yet (including refused ones when [reddedilenler] is true).
  Future<List<BekleyenIslemlerData>> bekleyenler({bool reddedilenler = false}) {
    final sorgu = _db.select(_db.bekleyenIslemler)
      ..where((t) => t.gonderildi.equals(false))
      ..orderBy([(t) => OrderingTerm.asc(t.olusturulma), (t) => OrderingTerm.asc(t.id)]);
    if (!reddedilenler) sorgu.where((t) => t.hata.isNull());
    return sorgu.get();
  }

  /// Entries the server refused for good (shown on the profile screen).
  Future<List<BekleyenIslemlerData>> reddedilenler() {
    return (_db.select(_db.bekleyenIslemler)
          ..where((t) => t.gonderildi.equals(false) & t.hata.isNotNull())
          ..orderBy([(t) => OrderingTerm.asc(t.olusturulma)]))
        .get();
  }

  /// The hidden projects the phone knows of.
  Future<Map<String, Set<String>>> gizliler() => gizlileriOku(_db);

  /// Removes one queue entry (the user dismissed a refused one).
  Future<void> sil(String id) async {
    await (_db.delete(_db.bekleyenIslemler)..where((t) => t.id.equals(id))).go();
    notifyListeners();
  }

  /// The workout and weight repositories write their own entries (K-0048, [OlcumKuyrugu]); this tells the listeners.
  void olcumDegisti() => notifyListeners();

  /// Sends the queue in order and returns how many entries were marked sent.
  ///
  /// - 2xx (including 200 for "this id already exists"): marked sent.
  /// - No answer (offline, timeout), 401, 408, 429, 5xx, and the 409 "being sent
  ///   to the brain right now": stop and keep the rest queued for the next call.
  /// - Any other 4xx: the server refused it for good; the reason is stored in
  ///   `hata` and the entry is skipped from now on.
  ///
  /// A call made while a send is running makes it run once more afterwards, so
  /// entries queued meanwhile are not left waiting.
  Future<int> gonder() async {
    if (_calisiyor) {
      _tekrarIstendi = true;
      return 0;
    }
    _calisiyor = true;
    final suren = _suren = Completer<void>();
    var gonderilen = 0;
    var degisti = false;
    try {
      do {
        _tekrarIstendi = false;
        for (final siradaki in await bekleyenler()) {
          // A capture entry can be edited or dropped by the user while the
          // queue is being sent (a photo upload takes a while), and a tick
          // can be taken back: read it again. A tick, a new capture and a workout or weighing are
          // also marked as on their way.
          final yolaCikan =
              siradaki.tur == BekleyenTur.gunYaptim || siradaki.tur == BekleyenTur.yakalamaEkle || olcumTuru(siradaki.tur);
          // An earlier try may have arrived without an answer; its mark stays then.
          final oncedenDenendi = yolaCikan && (jsonDecode(siradaki.govde) as Map<String, dynamic>)['denendi'] == true;
          final islem = yolaCikan
              ? await _yolaCikar(siradaki.id)
              : (_yakalamayaAit(siradaki.tur) ? await _satir(siradaki.id) : siradaki);
          if (islem == null || islem.gonderildi || islem.hata != null) continue;
          _yakalamaGiden = null;
          _onbellekIsi = null;
          String? uyari;
          try {
            uyari = await _gonderTek(islem);
          } on _KaliciHata catch (e) {
            await (_db.update(_db.bekleyenIslemler)..where((t) => t.id.equals(islem.id)))
                .write(BekleyenIslemlerCompanion(hata: Value(e.mesaj)));
            if (islem.tur == BekleyenTur.yakalamaEkle && !oncedenDenendi) await _govdeyeYaz(islem.id, {'denendi': null});
            degisti = true;
            continue;
          } on DioException catch (e) {
            final kod = e.response?.statusCode;
            final kalici = kod != null && kod >= 400 && kod < 500 && kod != 401 && kod != 408 && kod != 429;
            if (!kalici || _gonderiliyor(e)) {
              // No connection was made: the entry can still be dropped or rewritten without telling the server. A capture,
              // workout or weighing that may have arrived on an earlier try stays marked: the server may have it.
              if (yolaCikan &&
                  (islem.tur == BekleyenTur.gunYaptim || !oncedenDenendi) &&
                  (e.type == DioExceptionType.connectionError || e.type == DioExceptionType.connectionTimeout)) {
                await _govdeyeYaz(islem.id, {'denendi': null});
              }
              break;
            }
            await (_db.update(_db.bekleyenIslemler)..where((t) => t.id.equals(islem.id)))
                .write(BekleyenIslemlerCompanion(
                    hata: Value(_beyinTuru(islem.tur) ||
                            _gunTuru(islem.tur) ||
                            _yakalamayaAit(islem.tur) ||
                            _eylemTuru(islem.tur) ||
                            olcumTuru(islem.tur)
                        ? _ayrinti(e)
                        : '$kod: ${e.response?.data}')));
            // Refused outright: the capture is not on the server, deleting it later needs no request.
            if (islem.tur == BekleyenTur.yakalamaEkle && !oncedenDenendi) await _govdeyeYaz(islem.id, {'denendi': null});
            // A take back of a refused tick has nothing left to take back.
            if (islem.tur == BekleyenTur.gunYaptim) await _geriAlmalari(islem.id, null);
            degisti = true;
            continue;
          }
          final degismis = await _db.transaction(() async {
            await _onbellekIsi?.call();
            if (await _yoldaDuzenlendi(islem)) return true;
            await (_db.update(_db.bekleyenIslemler)..where((t) => t.id.equals(islem.id)))
                .write(BekleyenIslemlerCompanion(gonderildi: const Value(true), uyari: Value(uyari)));
            final govde = jsonDecode(islem.govde) as Map<String, dynamic>;
            if (islem.tur == BekleyenTur.gunYaptim && govde['secim'] != null) {
              final sonuc = _yaptimSonucu;
              await _govdeyeYaz(islem.id, {'sonuc': sonuc});
              await _geriAlmalari(islem.id, sonuc);
            }
            return false;
          });
          if (degismis) {
            // The newer content waits under the same entry and goes in the next pass.
            _tekrarIstendi = true;
            degisti = true;
            continue;
          }
          // The server has the photo now.
          yerelDosyaSil(_yakalamaGiden?.fotografYolu);
          if (_hatirlaticiyiEtkiler(islem)) _hatirlaticiGonderimi++;
          gonderilen++;
          degisti = true;
        }
      } while (_tekrarIstendi);
    } finally {
      _calisiyor = false;
      suren.complete();
    }
    if (gonderilen > 0) _gonderimSayisi++;
    if (degisti) notifyListeners();
    return gonderilen;
  }

  /// [gonder], and when a send was already running also its end: afterwards everything queued before the call was tried.
  Future<void> gonderVeBekle() async {
    await gonder();
    if (_calisiyor) await _suren?.future;
  }

  /// Marks the entry [id] (a tick, a new capture) as on its way and returns it; null when it was taken back meanwhile.
  Future<BekleyenIslemlerData?> _yolaCikar(String id) => _db.transaction(() async {
        if (await _satir(id) == null) return null;
        await _govdeyeYaz(id, {'denendi': true});
        return _satir(id);
      });

  /// Whether the capture entry [islem] was rewritten while its old content was on its way. If so it stays queued: a
  /// new capture the server now has becomes an edit.
  Future<bool> _yoldaDuzenlendi(BekleyenIslemlerData islem) async {
    final giden = _yakalamaGiden;
    if (giden == null) return false;
    final satir = await _satir(islem.id);
    if (satir == null) return false; // deleted meanwhile; its delete waits behind
    final govde = jsonDecode(satir.govde) as Map<String, dynamic>;
    final simdiki = YakalamaGovde.fromJson(govde);
    if (jsonEncode(simdiki.yaz.toJson()) == jsonEncode(giden.yaz.toJson()) && simdiki.fotografYolu == giden.fotografYolu) {
      return false;
    }
    govde.remove('denendi');
    await (_db.update(_db.bekleyenIslemler)..where((t) => t.id.equals(islem.id))).write(
      BekleyenIslemlerCompanion(tur: const Value(BekleyenTur.yakalamaGuncelle), govde: Value(jsonEncode(govde))),
    );
    return true;
  }

  Future<void> _yakalamaOnbellege(Yakalama y) async {
    final tablo = _db.yakalamaOnbellek;
    final eski = await (_db.select(tablo)..where((t) => t.id.equals(y.id))).getSingleOrNull();
    final ilk = await (_db.select(tablo)
          ..orderBy([(t) => OrderingTerm.asc(t.sira)])
          ..limit(1))
        .getSingleOrNull();
    await _db.into(tablo).insertOnConflictUpdate(YakalamaOnbellekCompanion.insert(
          id: y.id,
          sira: eski?.sira ?? (ilk?.sira ?? 0) - 1,
          govde: jsonEncode(y.toJson()),
        ));
  }

  Future<void> _eylemOnbellege(Eylem e) async {
    await (_db.update(_db.eylemOnbellek)..where((t) => t.id.equals(e.id)))
        .write(EylemOnbellekCompanion(govde: Value(jsonEncode(e.toJson()))));
  }

  /// The server withdrew the suggestions of a capture that was deleted or rewritten: they leave the phone's copy too.
  Future<void> _onerileriBirak(String yakalamaId) async {
    for (final s in await _db.select(_db.eylemOnbellek).get()) {
      final e = Eylem.fromJson(jsonDecode(s.govde) as Map<String, dynamic>);
      if (e.yakalamaId != yakalamaId || (e.durum != EylemDurumu.bekliyor && e.durum != EylemDurumu.hatali)) continue;
      await (_db.delete(_db.eylemOnbellek)..where((t) => t.id.equals(s.id))).go();
    }
  }

  /// Writes [ek] into the body of the entry [id]; a null value removes its key.
  Future<void> _govdeyeYaz(String id, Map<String, dynamic> ek) async {
    final satir = await _satir(id);
    if (satir == null) return;
    final govde = {...jsonDecode(satir.govde) as Map<String, dynamic>, ...ek}..removeWhere((_, v) => v == null);
    await (_db.update(_db.bekleyenIslemler)..where((t) => t.id.equals(id))).write(BekleyenIslemlerCompanion(govde: Value(jsonEncode(govde))));
  }

  /// The take backs waiting behind the tick [asilId]: they get the id the server answered ([sonuc]), or go when the tick was refused.
  Future<void> _geriAlmalari(String asilId, String? sonuc) async {
    final sirada = await (_db.select(_db.bekleyenIslemler)..where((t) => t.gonderildi.equals(false) & t.tur.equals(BekleyenTur.gunYaptim.index))).get();
    for (final b in sirada) {
      if ((jsonDecode(b.govde) as Map<String, dynamic>)['asil'] != asilId) continue;
      final satir = _db.update(_db.bekleyenIslemler)..where((t) => t.id.equals(b.id));
      if (sonuc == null) {
        await (_db.delete(_db.bekleyenIslemler)..where((t) => t.id.equals(b.id))).go();
      } else {
        await satir.write(BekleyenIslemlerCompanion(hedefId: Value(sonuc)));
      }
    }
  }

  /// Counts the answered ticks made or taken back on the phone.
  int _tikDegisimi = 0;
  int get tikDegisimi => _tikDegisimi;

  /// Counts the sent writes that move reminders on the server (a tick with an answer to the question, a task taken off the day), so
  /// the phone's notifications are planned again from fresh reminders.
  int _hatirlaticiGonderimi = 0;
  int get hatirlaticiGonderimi => _hatirlaticiGonderimi;

  static bool _hatirlaticiyiEtkiler(BekleyenIslemlerData b) {
    if (b.tur == BekleyenTur.gunBugundenCikar) return true;
    if (b.tur != BekleyenTur.gunYaptim) return false;
    final govde = jsonDecode(b.govde) as Map<String, dynamic>;
    return govde['secim'] != null || govde['asil'] != null;
  }

  // Reminders. Every write is queued as its own entry and sent in order (the server knows the client id, so a
  // repeated send is harmless); no entry is merged or dropped.

  /// Queues a new reminder; [yaz]`.id` is its Guid v7 and the queue id.
  Future<String> hatirlaticiEkleKuyrugaAl(HatirlaticiYaz yaz) =>
      _kuyrugaAl(id: yaz.id!, tur: BekleyenTur.hatirlaticiEkle, hedefId: yaz.id!, govde: yaz.toJson());

  Future<String> hatirlaticiGuncelleKuyrugaAl(String id, HatirlaticiYaz yaz) =>
      _kuyrugaAl(id: _uuid.v7(), tur: BekleyenTur.hatirlaticiGuncelle, hedefId: id, govde: yaz.toJson());

  Future<String> hatirlaticiSilKuyrugaAl(String id) =>
      _kuyrugaAl(id: _uuid.v7(), tur: BekleyenTur.hatirlaticiSil, hedefId: id, govde: const {});

  Future<String> hatirlaticiYaptimKuyrugaAl(String id) =>
      _kuyrugaAl(id: _uuid.v7(), tur: BekleyenTur.hatirlaticiYaptim, hedefId: id, govde: const {});

  /// [sure] is `1s` or `yarin` ([ErteleSuresi]).
  Future<String> hatirlaticiErteleKuyrugaAl(String id, String sure) =>
      _kuyrugaAl(id: _uuid.v7(), tur: BekleyenTur.hatirlaticiErtele, hedefId: id, govde: {'sure': sure});

  // Approval queue decisions (K2.6). Each is its own entry, sent in order; a decision made twice is harmless
  // (the server answers 409, which is treated as "nothing left to do").

  /// Queues "approve action [id]"; [yuk] is the corrected payload, or null to apply the suggested one.
  Future<String> eylemUygulaKuyrugaAl(String id, {Map<String, dynamic>? yuk}) =>
      _kuyrugaAl(id: _uuid.v7(), tur: BekleyenTur.eylemUygula, hedefId: id, govde: {'yuk': ?yuk});

  /// Queues "reject action [id]"; [birDahaOnerme] also makes its kind forbidden on the server.
  Future<String> eylemReddetKuyrugaAl(String id, {bool birDahaOnerme = false}) =>
      _kuyrugaAl(id: _uuid.v7(), tur: BekleyenTur.eylemReddet, hedefId: id, govde: {'birDahaOnerme': birDahaOnerme});

  Future<String> eylemGeriAlKuyrugaAl(String id) =>
      _kuyrugaAl(id: _uuid.v7(), tur: BekleyenTur.eylemGeriAl, hedefId: id, govde: const {});

  // The day view of the UI revision (`/api/gun`, `/api/ayarlar/gun`). Each write is its own entry; the entry id is the
  // `Idempotency-Key` where the server takes one. [govde]`['istek']` is the request body, the other keys are what the
  // screens need to show the write before it is sent ([gunGorunumuneBekleyenleriUygula]).

  /// Queues "done" (or, with [geri], "not done") for the row [kimlik] of [tarih].
  /// [sureDk] is the real time entered with it and [secim] the answer to "Tamamen mi, bugünlük mü?": it is kept with the entry, so a
  /// send after the app was closed does not finish the task by mistake. [gorev] and [baslik] are only for the phone's own screens.
  /// The same tick again while the first still waits queues nothing and returns the first one's id.
  Future<String> gunYaptimKuyrugaAl(DateTime tarih, String kimlik, {bool geri = false, int? sureDk, TikSecimi? secim, String? gorev, String? baslik}) async {
    final son = await sonGunYaptim(tarih, kimlik);
    if (son != null && secim != null && !geri) {
      final eski = jsonDecode(son.govde) as Map<String, dynamic>;
      if (eski['geri'] != true && eski['secim'] == secim.name) return son.id;
    }
    if (secim != null) _tikDegisimi++;
    return _kuyrugaAl(
      id: _uuid.v7(),
      tur: BekleyenTur.gunYaptim,
      hedefId: kimlik,
      tarih: tarihMetni(tarih),
      govde: {'geri': geri, 'sureDk': ?sureDk, 'secim': ?secim?.name, 'gorev': ?gorev, 'baslik': ?baslik},
    );
  }

  /// The last tick of the row [kimlik] of [tarih] that still waits to be sent (refused ones left out).
  Future<BekleyenIslemlerData?> sonGunYaptim(DateTime tarih, String kimlik) async => (await bekleyenler())
      .where((b) => b.tur == BekleyenTur.gunYaptim && b.hedefId == kimlik && b.tarih == tarihMetni(tarih))
      .lastOrNull;

  /// Takes back the "bugünlük" tick queued as [kayitId] (K-0046/m03).
  ///
  /// - It never reached the server: the entry is removed and nothing is sent.
  /// - It was sent: the take back is queued with the `m:` id the server answered.
  /// - It is being sent (or may have reached the server without an answer): the take back is queued behind it and gets that id when
  ///   the answer arrives.
  Future<void> gunYaptimGeriAl(String kayitId) async {
    _tikDegisimi++;
    await _db.transaction(() async {
      final asil = await _satir(kayitId);
      if (asil == null || asil.hata != null) return;
      final govde = jsonDecode(asil.govde) as Map<String, dynamic>;
      if (govde['geri'] == true || govde['secim'] != TikSecimi.bugunluk.name) return;
      if (!asil.gonderildi && govde['denendi'] != true) {
        await (_db.delete(_db.bekleyenIslemler)..where((t) => t.id.equals(kayitId))).go();
        return;
      }
      final sirada = await (_db.select(_db.bekleyenIslemler)..where((t) => t.gonderildi.equals(false) & t.tur.equals(BekleyenTur.gunYaptim.index))).get();
      if (sirada.any((b) => (jsonDecode(b.govde) as Map<String, dynamic>)['asil'] == kayitId)) return;
      await _db.into(_db.bekleyenIslemler).insert(BekleyenIslemlerCompanion.insert(
            id: _uuid.v7(),
            tur: BekleyenTur.gunYaptim,
            hedefId: govde['sonuc'] as String? ?? asil.hedefId,
            tarih: Value(asil.tarih),
            govde: jsonEncode({'geri': true, 'asil': kayitId, 'gorev': ?govde['gorev'], 'baslik': ?govde['baslik']}),
            olusturulma: _simdi(),
          ));
    });
    notifyListeners();
  }

  /// Queues "take the task [gorevKimligi] off [tarih]'s list" ("Bugünde" pressed again).
  Future<String> gunBugundenCikarKuyrugaAl(DateTime tarih, String gorevKimligi, {String? baslik}) => _kuyrugaAl(
        id: _uuid.v7(),
        tur: BekleyenTur.gunBugundenCikar,
        hedefId: gorevKimligi,
        tarih: tarihMetni(tarih),
        govde: {'baslik': ?baslik},
      );

  /// Queues a new task of the project [proje] in the brain; [bitis] is "2027-01-10". [bugunAl] is the day it also goes on: the day it
  /// was written, also when it is sent later.
  Future<String> gorevEkleKuyrugaAl({
    required String baslik,
    required String proje,
    String? bitis,
    String? sonrakiAdim,
    String? oncelik,
    String? bugunAl,
  }) {
    final id = _uuid.v7();
    return _kuyrugaAl(id: id, tur: BekleyenTur.beyinGorevEkle, hedefId: id, govde: {
      'istek': {
        'baslik': baslik,
        'proje': proje,
        'bitis': ?bitis,
        'sonrakiAdim': ?sonrakiAdim,
        'oncelik': ?oncelik,
        'bugunAl': ?bugunAl,
      },
    });
  }

  /// Queues "change the to-do [kimlik] of [tarih] to [duzenle]".
  Future<String> gunOgeDuzenleKuyrugaAl(DateTime tarih, String kimlik, OgeDuzenle duzenle) =>
      _kuyrugaAl(id: _uuid.v7(), tur: BekleyenTur.gunOgeDuzenle, hedefId: kimlik, tarih: tarihMetni(tarih), govde: duzenle.toJson());

  /// Queues "delete the to-do [kimlik] of [tarih]".
  Future<String> gunOgeSilKuyrugaAl(DateTime tarih, String kimlik) =>
      _kuyrugaAl(id: _uuid.v7(), tur: BekleyenTur.gunOgeSil, hedefId: kimlik, tarih: tarihMetni(tarih), govde: const {});

  /// Queues "make a to-do of [tarih] out of the task [yaz]`.gorevKimligi`".
  Future<String> gunBugunCekKuyrugaAl(DateTime tarih, BugunCekYaz yaz) {
    final id = _uuid.v7();
    return _kuyrugaAl(id: id, tur: BekleyenTur.gunBugunCek, hedefId: id, tarih: tarihMetni(tarih), govde: yaz.toJson());
  }

  /// Queues "yesterday's to-do [maddeId] comes to [tarih]" (today). [baslik] and [tahminDk] keep the row for the list until it is sent.
  Future<String> gunDundenAlKuyrugaAl(DateTime tarih, String maddeId, {required String baslik, int? tahminDk, String? proje, String? projeAdi}) => _kuyrugaAl(
        id: _uuid.v7(),
        tur: BekleyenTur.gunDundenAl,
        hedefId: maddeId,
        tarih: tarihMetni(tarih),
        govde: {'baslik': baslik, 'tahminDk': ?tahminDk, 'proje': ?proje, 'projeAdi': ?projeAdi},
      );

  /// Queues the order of the to-dos of [tarih] that have no hour, first to last (`m:<guid>`). A queued order of the same day that
  /// has not been sent is replaced, so one drag after another sends one write.
  Future<String> gunSiraKuyrugaAl(DateTime tarih, List<String> kimlikler) async {
    final gun = tarihMetni(tarih);
    await (_db.delete(_db.bekleyenIslemler)
          ..where((t) => t.tur.equals(BekleyenTur.gunSira.index) & t.tarih.equals(gun) & t.gonderildi.equals(false) & t.hata.isNull()))
        .go();
    final id = _uuid.v7();
    return _kuyrugaAl(id: id, tur: BekleyenTur.gunSira, hedefId: id, tarih: gun, govde: {'kimlikler': kimlikler});
  }

  /// Queues a new "yapılacak" on [tarih].
  Future<String> gunOgeEkleKuyrugaAl(DateTime tarih, YeniOgeYaz yaz) {
    final id = _uuid.v7();
    return _kuyrugaAl(id: id, tur: BekleyenTur.gunOgeEkle, hedefId: id, tarih: tarihMetni(tarih), govde: yaz.toJson());
  }

  /// Queues the reminder of the row [kimlik]: set up, or with [guncelle] changed.
  Future<String> ogeHatirlaticiYazKuyrugaAl(DateTime tarih, String kimlik, HatirlaticiGovde govde, {required bool guncelle}) => _kuyrugaAl(
        id: _uuid.v7(),
        tur: BekleyenTur.ogeHatirlaticiYaz,
        hedefId: kimlik,
        tarih: tarihMetni(tarih),
        govde: {'guncelle': guncelle, 'istek': govde.toJson()},
      );

  Future<String> ogeHatirlaticiSilKuyrugaAl(DateTime tarih, String kimlik) =>
      _kuyrugaAl(id: _uuid.v7(), tur: BekleyenTur.ogeHatirlaticiSil, hedefId: kimlik, tarih: tarihMetni(tarih), govde: const {});

  /// Queues "let go of [maddeId], left open on yesterday's plan"; [tarih] is today.
  Future<String> dundenBirakKuyrugaAl(DateTime tarih, String maddeId) =>
      _kuyrugaAl(id: _uuid.v7(), tur: BekleyenTur.dundenBirak, hedefId: maddeId, tarih: tarihMetni(tarih), govde: const {});

  /// Queues the new day capacity.
  Future<String> ayarGunYazKuyrugaAl(GunAyari ayar) {
    final id = _uuid.v7();
    return _kuyrugaAl(id: id, tur: BekleyenTur.ayarGunYaz, hedefId: id, govde: ayar.toJson());
  }

  /// Queues "carry [kimlik] of [tarih] to the next day" (sözleşme E2); [gun] names another day.
  Future<String> gunDevretKuyrugaAl(DateTime tarih, String kimlik, {DateTime? gun}) => _kuyrugaAl(
        id: _uuid.v7(),
        tur: BekleyenTur.gunDevret,
        hedefId: kimlik,
        tarih: tarihMetni(tarih),
        govde: {'gun': ?(gun == null ? null : tarihMetni(gun))},
      );

  // The notification marks (M2).

  Future<String> bildirimOkunduKuyrugaAl(String id) =>
      _kuyrugaAl(id: _uuid.v7(), tur: BekleyenTur.bildirimOkundu, hedefId: id, govde: const {});

  Future<String> bildirimHepsiOkunduKuyrugaAl() =>
      _kuyrugaAl(id: _uuid.v7(), tur: BekleyenTur.bildirimHepsiOkundu, hedefId: 'hepsi', govde: const {});

  /// Sent entries the user should still look at (an unclear answer, a split that stopped half way), oldest first.
  Future<List<BekleyenIslemlerData>> uyarilar() {
    return (_db.select(_db.bekleyenIslemler)
          ..where((t) => t.gonderildi.equals(true) & t.uyari.isNotNull())
          ..orderBy([(t) => OrderingTerm.asc(t.olusturulma)]))
        .get();
  }

  static bool _beyinTuru(BekleyenTur t) => switch (t) {
        BekleyenTur.beyinGorevEkle || BekleyenTur.beyinGorevBitir => true,
        _ => false,
      };

  /// The writes of the day view: their refusals are ProblemDetails of the new API too.
  static bool _gunTuru(BekleyenTur t) => switch (t) {
        BekleyenTur.gunYaptim ||
        BekleyenTur.gunOgeEkle ||
        BekleyenTur.ogeHatirlaticiYaz ||
        BekleyenTur.ogeHatirlaticiSil ||
        BekleyenTur.dundenBirak ||
        BekleyenTur.ayarGunYaz ||
        BekleyenTur.gunDevret ||
        BekleyenTur.gunOgeDuzenle ||
        BekleyenTur.gunOgeSil ||
        BekleyenTur.gunBugunCek ||
        BekleyenTur.gunDundenAl ||
        BekleyenTur.gunSira ||
        BekleyenTur.gunBugundenCikar ||
        BekleyenTur.bildirimOkundu ||
        BekleyenTur.bildirimHepsiOkundu =>
          true,
        _ => false,
      };

  /// The reason in a refusal of the brain API (a ProblemDetails): its `detail`, else its `title`, else the status.
  static String _ayrinti(DioException e) {
    final veri = e.response?.data;
    if (veri is Map) {
      final detay = veri['detail'] ?? veri['title'];
      final alanlar = veri['errors'];
      if (alanlar is Map && alanlar.isNotEmpty) {
        return alanlar.values.expand((m) => m is List ? m : [m]).join(' ');
      }
      if (detay is String && detay.isNotEmpty) return detay;
    }
    return 'Sunucu reddetti (${e.response?.statusCode}).';
  }

  Future<BekleyenIslemlerData?> _satir(String id) =>
      (_db.select(_db.bekleyenIslemler)..where((t) => t.id.equals(id))).getSingleOrNull();

  /// Sends one entry. Returns a note for the user when the server accepted it without a clear "done" (see
  /// [BeyinYazmaSonucu.uyari]), else null.
  Future<String?> _gonderTek(BekleyenIslemlerData islem) async {
    final govde = jsonDecode(islem.govde) as Map<String, dynamic>;
    if (_beyinTuru(islem.tur)) return _beyinGonder(islem, govde);
    if (olcumTuru(islem.tur)) return olcumGonder(_api, _db, islem);
    switch (islem.tur) {
      case BekleyenTur.gunYaz:
        await _api.gunYaz(islem.hedefId, tarihCoz(islem.tarih!), GunYaz.fromJson(govde));
      case BekleyenTur.gunSil:
        try {
          await _api.gunSil(islem.hedefId, tarihCoz(islem.tarih!));
        } on DioException catch (e) {
          if (e.response?.statusCode != 404) rethrow; // already gone
        }
      case BekleyenTur.oturumEkle:
        await _api.oturumEkle(islem.hedefId, OturumEkle.fromJson(govde));
      case BekleyenTur.yakalamaEkle || BekleyenTur.yakalamaGuncelle:
        await _yakalamaGonder(islem, YakalamaGovde.fromJson(govde));
      case BekleyenTur.yakalamaSil:
        try {
          await _api.yakalamaSil(islem.hedefId);
        } on DioException catch (e) {
          if (e.response?.statusCode != 404) rethrow; // already gone
        }
        _onbellekIsi = () async {
          await (_db.delete(_db.yakalamaOnbellek)..where((t) => t.id.equals(islem.hedefId))).go();
          await _onerileriBirak(islem.hedefId);
        };
      case BekleyenTur.yakalamaGeriKoy || BekleyenTur.yakalamaYenidenOku:
        try {
          final y = islem.tur == BekleyenTur.yakalamaGeriKoy
              ? await _api.yakalamaGeriKoy(islem.hedefId)
              : await _api.yakalamaYenidenOku(islem.hedefId);
          _onbellekIsi = () => _yakalamaOnbellege(y);
        } on DioException catch (e) {
          // 404: deleted meanwhile. 409: not in that state any more. Both leave nothing to do.
          final kod = e.response?.statusCode;
          if ((kod != 404 && kod != 409) || _gonderiliyor(e)) rethrow;
        }
      case BekleyenTur.hatirlaticiEkle:
        await _api.hatirlaticiOlustur(HatirlaticiYaz.fromJson(govde));
      case BekleyenTur.hatirlaticiGuncelle:
        await _api.hatirlaticiGuncelle(islem.hedefId, HatirlaticiYaz.fromJson(govde));
      case BekleyenTur.hatirlaticiSil:
        try {
          await _api.hatirlaticiSil(islem.hedefId);
        } on DioException catch (e) {
          if (e.response?.statusCode != 404) rethrow; // already gone
        }
      case BekleyenTur.hatirlaticiYaptim:
      case BekleyenTur.hatirlaticiErtele:
        try {
          if (islem.tur == BekleyenTur.hatirlaticiYaptim) {
            await _api.hatirlaticiYaptim(islem.hedefId);
          } else {
            await _api.hatirlaticiErtele(islem.hedefId, govde['sure'] as String);
          }
        } on DioException catch (e) {
          // 404: deleted meanwhile. 409: not open any more (done on another device, or a double tap on a one-off).
          // Both leave nothing to do, so they are not shown as refused entries.
          final kod = e.response?.statusCode;
          if (kod != 404 && kod != 409) rethrow;
        }
      case BekleyenTur.eylemUygula || BekleyenTur.eylemReddet || BekleyenTur.eylemGeriAl:
        await _eylemGonder(islem, govde);
      case BekleyenTur.gunYaptim:
        final yanit = await _api.gunYaptim(
          islem.tarih!,
          islem.hedefId,
          geri: govde['geri'] == true,
          sureDk: govde['sureDk'] as int?,
          secim: TikSecimi.values.asNameMap()[govde['secim']],
          anahtar: islem.id,
        );
        _yaptimSonucu = yanit.oge.kimlik;
        // The tick stands, but the task it should have finished is still open: Profil says so.
        return yanit.zincirHatasi;
      case BekleyenTur.gunBugundenCikar:
        await _api.gunBugundenCikar(islem.tarih!, islem.hedefId, anahtar: islem.id);
      case BekleyenTur.gunOgeEkle:
        await _api.gunOgeEkle(islem.tarih!, YeniOgeYaz.fromJson(govde), anahtar: islem.id);
      case BekleyenTur.ogeHatirlaticiYaz:
        await _api.ogeHatirlaticiYaz(
          islem.tarih!,
          islem.hedefId,
          HatirlaticiGovde.fromJson(Map<String, dynamic>.from(govde['istek'] as Map)),
          guncelle: govde['guncelle'] == true,
        );
      case BekleyenTur.ogeHatirlaticiSil:
        try {
          await _api.ogeHatirlaticiSil(islem.tarih!, islem.hedefId);
        } on DioException catch (e) {
          if (e.response?.statusCode != 404) rethrow; // already gone
        }
      case BekleyenTur.dundenBirak:
        try {
          await _api.dundenBirak(islem.tarih!, islem.hedefId);
        } on DioException catch (e) {
          if (e.response?.statusCode != 404) rethrow; // the item is gone from yesterday's list already
        }
      case BekleyenTur.ayarGunYaz:
        await _api.gunAyariYaz(GunAyari.fromJson(govde));
      case BekleyenTur.gunDevret:
        await _api.gunDevret(
          islem.tarih!,
          islem.hedefId,
          gun: govde['gun'] == null ? null : tarihCoz(govde['gun'] as String),
          anahtar: islem.id,
        );
      case BekleyenTur.gunOgeDuzenle:
        try {
          await _api.gunOgeDuzenle(islem.tarih!, islem.hedefId, OgeDuzenle.fromJson(govde));
        } on DioException catch (e) {
          if (e.response?.statusCode != 404) rethrow; // deleted elsewhere meanwhile
        }
      case BekleyenTur.gunOgeSil:
        try {
          await _api.gunOgeSil(islem.tarih!, islem.hedefId);
        } on DioException catch (e) {
          if (e.response?.statusCode != 404) rethrow; // already gone
        }
      case BekleyenTur.gunBugunCek:
        await _api.gunBugunCek(islem.tarih!, BugunCekYaz.fromJson(govde), anahtar: islem.id);
      case BekleyenTur.gunDundenAl:
        try {
          await _api.gunDundenAl(islem.tarih!, islem.hedefId);
        } on DioException catch (e) {
          if (e.response?.statusCode != 404) rethrow; // the to-do is gone from yesterday's list already
        }
      case BekleyenTur.gunSira:
        try {
          await _api.gunSira(islem.tarih!, [for (final k in govde['kimlikler'] as List) k as String]);
        } on DioException catch (e) {
          if (e.response?.statusCode != 404) rethrow; // a name of the list was deleted meanwhile
        }
      case BekleyenTur.eskiAsistanGirdi:
        return _eskiAsistanNotunuTasi(govde);
      case BekleyenTur.eskiAsistanCevap:
        throw _KaliciHata('Eski asistan kalktı; "${govde['cevap']}" cevabı gönderilemedi.');
      case BekleyenTur.bildirimOkundu:
        try {
          await _api.bildirimOkundu(islem.hedefId);
        } on DioException catch (e) {
          if (e.response?.statusCode != 404) rethrow; // gone already
        }
      case BekleyenTur.bildirimHepsiOkundu:
        await _api.bildirimlerinHepsiOkundu();
      case BekleyenTur.beyinGorevEkle || BekleyenTur.beyinGorevBitir:
        break; // handled above
      case BekleyenTur.gelenIsle || BekleyenTur.gelenSil || BekleyenTur.eskiMaddeEkle ||
            BekleyenTur.eskiMaddeIsaretle ||
            BekleyenTur.eskiMaddeDevret ||
            BekleyenTur.eskiMaddeNot ||
            BekleyenTur.eskiGunlereBol:
        break; // the inbox and the brain's day plan are gone; the upgrades drop these entries, one that slipped through is skipped
      case BekleyenTur.antrenmanBaslat || BekleyenTur.antrenmanSet || BekleyenTur.antrenmanSetSil || BekleyenTur.antrenmanHareketSil ||
            BekleyenTur.antrenmanDuzenle ||
            BekleyenTur.antrenmanBitir ||
            BekleyenTur.antrenmanSil ||
            BekleyenTur.kiloYaz ||
            BekleyenTur.kiloDuzenle ||
            BekleyenTur.kiloSil:
        break; // handled above
    }
    return null;
  }

  /// A decision about a suggestion (K-0044).
  ///
  /// - 409: already decided (on the web, or this entry was sent once before). Nothing left to do.
  /// - "Eylem işlenemedi" (a 500 of the approval API): the server ran it and marked the action failed. Sending it again
  ///   would only hold up the whole queue; the row shows as "Kurulamadı". A failed undo is kept as a refusal.
  /// - 404: the suggestion is gone; rejecting it is done, anything else is refused.
  /// - Other 4xx (a corrected payload that broke the rules, 403): refused, shown with its reason.
  Future<void> _eylemGonder(BekleyenIslemlerData islem, Map<String, dynamic> govde) async {
    try {
      final sonuc = switch (islem.tur) {
        BekleyenTur.eylemUygula => await _api.eylemUygula(islem.hedefId, yuk: govde['yuk'] as Map<String, dynamic>?),
        BekleyenTur.eylemReddet =>
          await _api.eylemReddet(islem.hedefId, birDahaOnerme: govde['birDahaOnerme'] as bool? ?? false),
        _ => await _api.eylemGeriAl(islem.hedefId),
      };
      _onbellekIsi = () => _eylemOnbellege(sonuc);
    } on DioException catch (e) {
      final kod = e.response?.statusCode;
      final veri = e.response?.data;
      if (kod == 500 && veri is Map && veri['title'] == _eylemIslenemedi) {
        if (islem.tur != BekleyenTur.eylemUygula) throw _KaliciHata(_ayrinti(e));
        _onbellekIsi = () => _eylemBasarisiz(islem.hedefId, veri['detail'] as String?);
      } else if (kod == 404) {
        if (islem.tur != BekleyenTur.eylemReddet) throw const _KaliciHata('Bu öneri artık yok.');
        _onbellekIsi = () async {
          await (_db.delete(_db.eylemOnbellek)..where((t) => t.id.equals(islem.hedefId))).go();
        };
      } else if (kod != 409) {
        rethrow;
      }
    }
  }

  Future<void> _eylemBasarisiz(String id, String? mesaj) async {
    final s = await (_db.select(_db.eylemOnbellek)..where((t) => t.id.equals(id))).getSingleOrNull();
    if (s == null) return;
    final e = Eylem.fromJson(jsonDecode(s.govde) as Map<String, dynamic>);
    await _eylemOnbellege(e.copyWith(durum: EylemDurumu.hatali, hataMesaji: mesaj));
  }

  /// The title of the approval API's answer when running an action (or undoing it) failed
  /// (backend/Eylemler/EylemEndpoints.cs). A test on the mobile side keeps the words.
  static const _eylemIslenemedi = 'Eylem işlenemedi';

  /// The brain writes. 200 is done; 202 is accepted with a note for the user and are never sent again (the
  /// write may have happened). A 4xx the server means (the item is gone, the day is closed, no permission) is a refusal
  /// kept on the entry; 5xx and "being processed right now" stay queued and are tried again with the same key.
  Future<String?> _beyinGonder(BekleyenIslemlerData islem, Map<String, dynamic> govde) async {
    final yol = islem.tur == BekleyenTur.beyinGorevEkle
        ? '/api/beyin/gorevler'
        : '/api/beyin/gorevler/${Uri.encodeComponent(islem.hedefId)}/bitir';
    final sonuc = await _api.beyinYaz(yol, Map<String, dynamic>.from(govde['istek'] as Map), anahtar: islem.id);
    return sonuc.uyari;
  }

  /// 409 "the capture is being sent to the brain right now": temporary, the same
  /// entry works a moment later. The other 409s (the capture already left
  /// `bekliyor`) stay permanent. The server's message carries the word "gönderiliyor"
  /// (YakalamaIslemleri.GonderiliyorMesaji); a test on both sides keeps them in step.
  static bool _gonderiliyor(DioException e) =>
      e.response?.statusCode == 409 &&
      ('${e.response?.data}'.contains('gönderiliyor') || '${e.response?.data}'.contains(_isleniyor));

  /// The title of the brain API's 409 for "the first request under this Idempotency-Key is still running"
  /// (backend/Beyin/TekrarGuvenligi.cs): the entry works a moment later. A test on the mobile side keeps the words.
  static const _isleniyor = 'İstek işleniyor';

  /// What an earlier version typed to the old assistant (its endpoint is gone) becomes a capture that waits for the person:
  /// "Claude baksın" is off, so nothing of it is read unasked. The new entry is written in the transaction that marks the old
  /// one sent, and the returned note says where the text went.
  String _eskiAsistanNotunuTasi(Map<String, dynamic> govde) {
    final girdi = Map<String, dynamic>.from(govde['girdi'] as Map);
    final metin = girdi['metin'] as String?;
    final kimlik = _uuid.v7();
    final yeni = YakalamaGovde(
      yaz: YakalamaYaz(
        id: kimlik,
        metin: metin,
        fotografId: girdi['fotografId'] as String?,
        claudeBaksin: false,
        yakalandiAt: _simdi(),
      ),
      fotografYolu: govde['fotografYolu'] as String?,
    );
    _onbellekIsi = () async {
      await _kuyrugaAl(id: kimlik, tur: BekleyenTur.yakalamaEkle, hedefId: kimlik, govde: yeni.toJson());
      _tekrarIstendi = true;
    };
    return 'Eski asistan kalktı; bu not Yakala\'ya kaydedildi${metin == null ? '.' : ': $metin'}';
  }

  /// Uploads the photo first (once), writes the returned id into the queued
  /// body, then sends the capture. A retry after a failed send finds the id in
  /// the body and does not upload the photo again. The body can be rewritten by
  /// the user while the photo goes up, so it is read again before sending.
  Future<void> _yakalamaGonder(BekleyenIslemlerData islem, YakalamaGovde govde) async {
    while (govde.yuklenecekFotografVar) {
      final yol = govde.fotografYolu!;
      if (!File(yol).existsSync()) {
        // Replaced meanwhile: the old copy is gone and the entry names another one.
        final guncel = await _govdeOku(islem.id);
        if (guncel == null) return;
        if (guncel.fotografYolu == yol) throw const _KaliciHata('Fotoğraf dosyası telefonda bulunamadı.');
        govde = guncel;
        continue;
      }
      final yuklenen = await _api.dosyaYukle(yol);
      final guncel = await _govdeOku(islem.id);
      if (guncel == null) return; // deleted meanwhile
      if (guncel.fotografYolu != yol) {
        govde = guncel;
        continue;
      }
      await _govdeyeYaz(islem.id, {'fotografId': yuklenen.id});
      govde = YakalamaGovde(yaz: guncel.yaz.kopya(fotografId: yuklenen.id), fotografYolu: yol);
    }

    // A capture queued by an older app has no switch: its writer never saw it, so nothing of it goes to Claude.
    if (islem.tur == BekleyenTur.yakalamaEkle && govde.yaz.claudeBaksin == null) {
      await _govdeyeYaz(islem.id, {'claudeBaksin': false});
      govde = YakalamaGovde(yaz: govde.yaz.kopya(claudeBaksin: false), fotografYolu: govde.fotografYolu);
    }

    final Yakalama sonuc;
    final y = govde.yaz;
    if (islem.tur == BekleyenTur.yakalamaEkle) {
      // "This id already exists" answers with what the server has: an earlier send arrived without its answer and the
      // capture was edited since, so the edit still has to go.
      final ilk = await _api.yakalamaOlustur(y);
      final eskimis = ilk.zatenVardi &&
          (ilk.kayit.metin != y.metin ||
              ilk.kayit.fotografId != y.fotografId ||
              (ilk.kayit.claudeBaksin ?? y.claudeBaksin) != y.claudeBaksin);
      sonuc = eskimis ? await _api.yakalamaGuncelle(islem.hedefId, y) : ilk.kayit;
    } else {
      sonuc = await _api.yakalamaGuncelle(islem.hedefId, y);
    }
    _yakalamaGiden = govde;
    final duzenleme = islem.tur == BekleyenTur.yakalamaGuncelle &&
        (jsonDecode(islem.govde) as Map<String, dynamic>)['icerikDegisti'] == true;
    _onbellekIsi = () async {
      await _yakalamaOnbellege(sonuc);
      if (duzenleme) await _onerileriBirak(sonuc.id);
    };
  }

  Future<YakalamaGovde?> _govdeOku(String id) async {
    final satir = await _satir(id);
    return satir == null ? null : YakalamaGovde.fromJson(jsonDecode(satir.govde) as Map<String, dynamic>);
  }
}

/// A queued entry that can never be sent, for a reason other than a server answer.
class _KaliciHata implements Exception {
  const _KaliciHata(this.mesaj);

  final String mesaj;
}

/// Removes a photo copy kept in the app's folder; a missing file is fine.
void yerelDosyaSil(String? yol) {
  if (yol == null) return;
  try {
    File(yol).deleteSync();
  } on FileSystemException {
    // Already gone: nothing to clean up.
  }
}
