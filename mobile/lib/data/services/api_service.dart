import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../../utils/aliskanlik_gunu.dart';
import '../models/aliskanlik.dart';
import '../models/bildirim_ogesi.dart';
import '../models/ben.dart';
import '../models/beyin.dart';
import '../models/beyin_yazma.dart';
import '../models/enums.dart';
import '../models/eylem.dart';
import '../models/gun_gorunum.dart';
import '../models/giris.dart';
import '../models/hatirlatici.dart';
import '../models/isler.dart';
import '../models/gun.dart';
import '../models/oge.dart';
import '../models/oturum.dart';
import '../models/sunucu_bildirimi.dart';
import '../models/yonetim.dart';
import '../models/yakalama.dart';
import 'token_depo.dart';
import 'token_interceptor.dart';

/// Builds the [Dio] used for all API calls: base URL plus [TokenInterceptor].
Dio apiDioOlustur({
  required String apiUrl,
  required TokenDepo depo,
  required void Function() oturumKapandi,
}) {
  final dio = Dio(BaseOptions(
    baseUrl: apiUrl,
    connectTimeout: const Duration(seconds: 10),
    receiveTimeout: const Duration(seconds: 20),
  ));
  dio.interceptors.add(TokenInterceptor(dio: dio, depo: depo, oturumKapandi: oturumKapandi));
  return dio;
}

/// One method per endpoint of the API contract
/// (docs-yerel/planlar/aliskanlik-takibi.md).
class ApiService {
  ApiService(this._dio);

  final Dio _dio;

  // ---- Account (Identity API) ----

  Future<GirisYaniti> girisYap(GirisIstegi istek) async {
    final yanit = await _dio.post<Map<String, dynamic>>(
      TokenInterceptor.loginYolu,
      data: istek.toJson(),
      options: Options(extra: {TokenInterceptor.girissizAnahtari: true}),
    );
    return GirisYaniti.fromJson(yanit.data!);
  }

  /// Who is signed in and with which roles (drives the Sahip-only screens).
  Future<Ben> ben() async {
    final yanit = await _dio.get<Map<String, dynamic>>('/api/ben');
    return Ben.fromJson(yanit.data!);
  }

  /// Changes the signed-in user's own password (Identity's manage endpoint). A wrong current password or a
  /// password that breaks the rules is a 400 with Turkish messages. The server renews the security stamp, so the
  /// refresh token held before is refused afterwards: the caller signs in again with the new password.
  Future<void> sifreDegistir({required String mevcutSifre, required String yeniSifre}) async {
    await _dio.post<Map<String, dynamic>>(
      '/api/hesap/manage/info',
      data: {'oldPassword': mevcutSifre, 'newPassword': yeniSifre},
    );
  }

  /// Lowest app build number the API accepts (anonymous; no token, no refresh).
  Future<int> enAzMobilSurumKodu() async {
    final yanit = await _dio.get<Map<String, dynamic>>(
      '/api/surum',
      options: Options(extra: {TokenInterceptor.girissizAnahtari: true}),
    );
    return yanit.data!['enAzMobilSurumKodu'] as int;
  }

  // ---- Push (FCM) ----

  /// Registers this phone's FCM token for the signed-in user; the same token again only refreshes the row.
  Future<void> bildirimCihazKaydet({required String token, String? cihazAdi}) async {
    await _dio.post<void>('/api/bildirim/cihaz', data: {'token': token, 'cihazAdi': ?cihazAdi});
  }

  /// Removes the token (sign-out). A token the server no longer knows is not an error.
  Future<void> bildirimCihazSil(String token) async {
    await _dio.delete<void>('/api/bildirim/cihaz', data: {'token': token});
  }

  /// The text of the notification the server woke the phone for (404: not this user's, or gone).
  Future<SunucuBildirimi> sunucuBildirimiGetir(String id) async {
    final yanit = await _dio.get<Map<String, dynamic>>('/api/bildirimler/$id');
    return SunucuBildirimi.fromJson(yanit.data!);
  }

  // ---- Habits ----

  Future<List<Aliskanlik>> aliskanliklariGetir({bool arsiv = false}) async {
    // arsiv=true is assumed to return the archived ones (contract is silent).
    final yanit = await _dio.get<List<dynamic>>(
      '/api/aliskanliklar',
      queryParameters: {'arsiv': arsiv},
    );
    return _liste(yanit, Aliskanlik.fromJson);
  }

  Future<Aliskanlik> aliskanlikGetir(String id) async {
    final yanit = await _dio.get<Map<String, dynamic>>('/api/aliskanliklar/$id');
    return Aliskanlik.fromJson(yanit.data!);
  }

  /// 201, or 200 with the existing record when the same `id` was sent before.
  Future<Aliskanlik> aliskanlikOlustur(AliskanlikYaz yaz) async {
    final yanit = await _dio.post<Map<String, dynamic>>('/api/aliskanliklar', data: yaz.toJson());
    return Aliskanlik.fromJson(yanit.data!);
  }

  Future<Aliskanlik> aliskanlikGuncelle(String id, AliskanlikYaz yaz) async {
    final yanit = await _dio.put<Map<String, dynamic>>('/api/aliskanliklar/$id', data: yaz.toJson());
    return Aliskanlik.fromJson(yanit.data!);
  }

  Future<void> aliskanlikSil(String id) => _dio.delete<void>('/api/aliskanliklar/$id');

  /// The new order of every habit outside the archive.
  Future<void> aliskanlikSirala(List<String> idler) => _dio.put<void>('/api/aliskanliklar/sira', data: {'idler': idler});

  /// The latest sessions of a shelf habit, newest first, each with its item's name.
  Future<List<Oturum>> sonOturumlariGetir(String aliskanlikId, {int adet = 5}) async {
    final yanit = await _dio.get<List<dynamic>>('/api/aliskanliklar/$aliskanlikId/oturumlar', queryParameters: {'adet': adet});
    return _liste(yanit, Oturum.fromJson);
  }

  // ---- Daily records (Sayac) and days ----

  /// Writes the day's total (not an increment); idempotent.
  Future<Gun> gunYaz(String aliskanlikId, DateTime tarih, GunYaz yaz) async {
    final yanit = await _dio.put<Map<String, dynamic>>(
      '/api/aliskanliklar/$aliskanlikId/kayitlar/${tarihMetni(tarih)}',
      data: yaz.toJson(),
    );
    return Gun.fromJson(yanit.data!);
  }

  Future<void> gunSil(String aliskanlikId, DateTime tarih) =>
      _dio.delete<void>('/api/aliskanliklar/$aliskanlikId/kayitlar/${tarihMetni(tarih)}');

  Future<List<Gun>> gunleriGetir(String aliskanlikId, DateTime baslangic, DateTime bitis) async {
    final yanit = await _dio.get<List<dynamic>>(
      '/api/aliskanliklar/$aliskanlikId/gunler',
      queryParameters: {'baslangic': tarihMetni(baslangic), 'bitis': tarihMetni(bitis)},
    );
    return _liste(yanit, Gun.fromJson);
  }

  // ---- Shelf items ----

  Future<List<Oge>> ogeleriGetir(String aliskanlikId, {OgeDurumu? durum}) async {
    final yanit = await _dio.get<List<dynamic>>(
      '/api/aliskanliklar/$aliskanlikId/ogeler',
      queryParameters: {if (durum != null) 'durum': _enumMetni(durum)},
    );
    return _liste(yanit, Oge.fromJson);
  }

  /// 201, or 200 with the existing item when the same `id` was sent before.
  Future<Oge> ogeOlustur(String aliskanlikId, OgeYaz yaz) async {
    final yanit = await _dio.post<Map<String, dynamic>>(
      '/api/aliskanliklar/$aliskanlikId/ogeler',
      data: yaz.toJson(),
    );
    return Oge.fromJson(yanit.data!);
  }

  Future<Oge> ogeGetir(String id) async {
    final yanit = await _dio.get<Map<String, dynamic>>('/api/ogeler/$id');
    return Oge.fromJson(yanit.data!);
  }

  Future<Oge> ogeGuncelle(String id, OgeYaz yaz) async {
    final yanit = await _dio.put<Map<String, dynamic>>('/api/ogeler/$id', data: yaz.toJson());
    return Oge.fromJson(yanit.data!);
  }

  Future<void> ogeSil(String id) => _dio.delete<void>('/api/ogeler/$id');

  // ---- Sessions (Raf) ----

  /// Newest first.
  Future<List<Oturum>> oturumlariGetir(String ogeId) async {
    final yanit = await _dio.get<List<dynamic>>('/api/ogeler/$ogeId/oturumlar');
    return _liste(yanit, Oturum.fromJson);
  }

  /// 201, or 200 with the existing session when the same `id` was sent before.
  Future<Oturum> oturumEkle(String ogeId, OturumEkle ekle) async {
    final yanit = await _dio.post<Map<String, dynamic>>(
      '/api/ogeler/$ogeId/oturumlar',
      data: ekle.toJson(),
    );
    return Oturum.fromJson(yanit.data!);
  }

  /// 409 if the session is not the last one.
  Future<Oturum> oturumGuncelle(String id, OturumGuncelle guncelle) async {
    final yanit = await _dio.put<Map<String, dynamic>>('/api/oturumlar/$id', data: guncelle.toJson());
    return Oturum.fromJson(yanit.data!);
  }

  /// 409 if the session is not the last one.
  Future<void> oturumSil(String id) => _dio.delete<void>('/api/oturumlar/$id');

  // ---- Captures ----

  /// Newest first (by the phone's capture time).
  Future<List<Yakalama>> yakalamalariGetir() async {
    final yanit = await _dio.get<List<dynamic>>('/api/yakalamalar');
    return _liste(yanit, Yakalama.fromJson);
  }

  /// 201, or 200 with the existing capture when the same `id` was sent before ([zatenVardi]).
  Future<({Yakalama kayit, bool zatenVardi})> yakalamaOlustur(YakalamaYaz yaz) async {
    final yanit = await _dio.post<Map<String, dynamic>>('/api/yakalamalar', data: yaz.toJson());
    return (kayit: Yakalama.fromJson(yanit.data!), zatenVardi: yanit.statusCode == 200);
  }

  /// 409 once the capture left `bekliyor`.
  Future<Yakalama> yakalamaGuncelle(String id, YakalamaYaz yaz) async {
    final yanit = await _dio.put<Map<String, dynamic>>('/api/yakalamalar/$id', data: yaz.toJson());
    return Yakalama.fromJson(yanit.data!);
  }

  /// 409 once the capture left `bekliyor`; the server removes its photo too.
  Future<void> yakalamaSil(String id) => _dio.delete<void>('/api/yakalamalar/$id');

  /// Back from "İşlenenler" to the list; saying it again changes nothing.
  Future<Yakalama> yakalamaGeriKoy(String id) async {
    final yanit = await _dio.post<Map<String, dynamic>>('/api/yakalamalar/$id/geri-koy');
    return Yakalama.fromJson(yanit.data!);
  }

  /// Another try of the reading of one that could not be read.
  Future<Yakalama> yakalamaYenidenOku(String id) async {
    final yanit = await _dio.post<Map<String, dynamic>>('/api/yakalamalar/$id/yeniden-oku');
    return Yakalama.fromJson(yanit.data!);
  }

  // ---- Reminders ----

  /// `GET /api/hatirlaticilar` (all statuses, sorted by the effective moment).
  Future<List<Hatirlatici>> hatirlaticilariGetir() async {
    final yanit = await _dio.get<List<dynamic>>('/api/hatirlaticilar');
    return _liste(yanit, Hatirlatici.fromJson);
  }

  /// `POST /api/hatirlaticilar`; the same client id twice returns the existing record (200).
  Future<Hatirlatici> hatirlaticiOlustur(HatirlaticiYaz yaz) async {
    final yanit = await _dio.post<Map<String, dynamic>>('/api/hatirlaticilar', data: yaz.toJson());
    return Hatirlatici.fromJson(yanit.data!);
  }

  Future<Hatirlatici> hatirlaticiGuncelle(String id, HatirlaticiYaz yaz) async {
    final yanit = await _dio.put<Map<String, dynamic>>('/api/hatirlaticilar/$id', data: yaz.toJson());
    return Hatirlatici.fromJson(yanit.data!);
  }

  Future<void> hatirlaticiSil(String id) => _dio.delete<void>('/api/hatirlaticilar/$id');

  Future<Hatirlatici> hatirlaticiYaptim(String id) async {
    final yanit = await _dio.post<Map<String, dynamic>>('/api/hatirlaticilar/$id/yaptim');
    return Hatirlatici.fromJson(yanit.data!);
  }

  /// [sure] is `1s` or `yarin` ([ErteleSuresi]).
  Future<Hatirlatici> hatirlaticiErtele(String id, String sure) async {
    final yanit = await _dio.post<Map<String, dynamic>>('/api/hatirlaticilar/$id/ertele', data: {'sure': sure});
    return Hatirlatici.fromJson(yanit.data!);
  }

  // ---- Approval queue (/api/eylemler, K2.6) ----

  /// `GET /api/eylemler?durum=` (newest decision first). 403 without the `eylem.oku` permission.
  Future<List<Eylem>> eylemleriGetir(EylemDurumu durum) async {
    final yanit = await _dio.get<List<dynamic>>('/api/eylemler', queryParameters: {'durum': _enumMetni(durum)});
    return _liste(yanit, Eylem.fromJson);
  }

  /// Approves an action; with [yuk] the corrected payload is applied (the server checks it again: 400).
  /// 409 when it is not waiting any more.
  Future<Eylem> eylemUygula(String id, {Map<String, dynamic>? yuk}) async {
    final yanit = await _dio.post<Map<String, dynamic>>('/api/eylemler/$id/uygula', data: {'yuk': ?yuk});
    return Eylem.fromJson(yanit.data!);
  }

  /// Rejects an action; [birDahaOnerme] also makes its kind `yasak` for good. 409 when it is not waiting any more.
  Future<Eylem> eylemReddet(String id, {bool birDahaOnerme = false}) async {
    final yanit = await _dio.post<Map<String, dynamic>>('/api/eylemler/$id/reddet', data: {'birDahaOnerme': birDahaOnerme});
    return Eylem.fromJson(yanit.data!);
  }

  /// 409 unless the action was applied.
  Future<Eylem> eylemGeriAl(String id) async {
    final yanit = await _dio.post<Map<String, dynamic>>('/api/eylemler/$id/geri-al');
    return Eylem.fromJson(yanit.data!);
  }

  // ---- Timeline (K2.3c) ----
  // Needs the `takvim.oku` permission (403 without).

  // ---- Second brain (/api/beyin, /api/gorevler) ----
  // 503: the brain is not set up on the server; 403: the permission is missing.

  /// A plan or task write (`POST /api/beyin/...`, K2.3a). [anahtar] is the `Idempotency-Key`: the same key sent twice is
  /// applied once, the second send gets the first answer. 200 written, 202 the brain's answer was unclear (the write may
  /// have happened), 207 a split stopped half way: all three are accepted answers, told apart in the result. 4xx/5xx are
  /// thrown as [DioException] (nothing was written for those).
  Future<BeyinYazmaSonucu> beyinYaz(String yol, Map<String, dynamic> govde, {required String anahtar}) async {
    final yanit = await _dio.post<Object>(
      yol,
      data: govde,
      options: Options(headers: {'Idempotency-Key': anahtar}),
    );
    return BeyinYazmaSonucu.durumKodundan(yanit.statusCode, yanit.data);
  }

  /// `GET /api/gorevler/acik`: the open tasks of the brain a new to-do can be tied to.
  Future<List<AcikGorev>> acikGorevler() async {
    final yanit = await _dio.get<List<dynamic>>('/api/gorevler/acik');
    return _liste(yanit, AcikGorev.fromJson);
  }

  // ---- Tasks screen (/api/isler, K-0046) ----

  /// `GET /api/isler`: the projects with their tasks. 403 without `beyin.oku`, 503 brain not set up, 502/504 not readable.
  Future<Isler> isler() async {
    final yanit = await _dio.get<Map<String, dynamic>>('/api/isler');
    return Isler.fromJson(yanit.data!);
  }

  /// The hidden projects (Sahip only, as are the two writes).
  Future<List<GizliProje>> gizlenenler() async {
    final yanit = await _dio.get<List<dynamic>>('/api/isler/gizlenenler');
    return _liste(yanit, GizliProje.fromJson);
  }

  Future<void> projeGizle(String kimlik) => _dio.put<void>('/api/isler/gizlenenler/${Uri.encodeComponent(kimlik)}');

  Future<void> projeGeriAc(String kimlik) => _dio.delete<void>('/api/isler/gizlenenler/${Uri.encodeComponent(kimlik)}');

  // ---- Management (Sahip only, /api/yonetim) ----

  Future<List<Izin>> izinleriGetir() async {
    final yanit = await _dio.get<List<dynamic>>('/api/yonetim/izinler');
    return _liste(yanit, Izin.fromJson);
  }

  /// Opens or closes one permission of the Asistan; takes effect on its next request.
  Future<Izin> izinAyarla(String izin, {required bool acik}) async {
    final yanit = await _dio.put<Map<String, dynamic>>('/api/yonetim/izinler/$izin', data: {'acik': acik});
    return Izin.fromJson(yanit.data!);
  }

  /// Sets a new password for the Asistan without the old one (204). 400 with Turkish messages when it breaks
  /// the rules. The Asistan's sessions are closed on the server.
  Future<void> asistaninSifresiniYenile(String yeniSifre) =>
      _dio.put<void>('/api/yonetim/asistan/sifre', data: {'yeniSifre': yeniSifre});

  /// The mode of every kind of action the Asistan may suggest.
  Future<List<EylemKipDurumu>> eylemKipleriniGetir() async {
    final yanit = await _dio.get<List<dynamic>>('/api/yonetim/eylem-izinleri');
    return _liste(yanit, EylemKipDurumu.fromJson);
  }

  Future<EylemKipDurumu> eylemKipiAyarla(String tur, EylemKipi kip) async {
    final yanit = await _dio.put<Map<String, dynamic>>('/api/yonetim/eylem-izinleri/$tur', data: {'kip': _enumMetni(kip)});
    return EylemKipDurumu.fromJson(yanit.data!);
  }

  Future<YonetimBeyinDurumu> yonetimBeyinDurumu() async {
    final yanit = await _dio.get<Map<String, dynamic>>('/api/yonetim/beyin');
    return YonetimBeyinDurumu.fromJson(yanit.data!);
  }

  // ---- Workouts and weight (/api/spor, /api/kilo, K-0048) ----
  // Reads answer with the decoded JSON as it came, so it can be kept for offline and read back the same way.

  /// Any read of these two areas; [sorgu] leaves out the empty values.
  Future<Object?> olcumOku(String yol, {Map<String, dynamic>? sorgu}) async {
    final yanit = await _dio.get<Object>(yol, queryParameters: sorgu);
    return yanit.data;
  }

  Future<Object?> olcumGonder(String yol, Map<String, dynamic> govde) async {
    final yanit = await _dio.post<Object>(yol, data: govde);
    return yanit.data;
  }

  Future<Object?> olcumGuncelle(String yol, Map<String, dynamic> govde) async {
    final yanit = await _dio.put<Object>(yol, data: govde);
    return yanit.data;
  }

  Future<void> olcumSil(String yol) => _dio.delete<void>(yol);

  // ---- Files ----

  Future<DosyaYaniti> dosyaYukle(String yol, {String? dosyaAdi}) async {
    final form = FormData.fromMap({
      'dosya': await MultipartFile.fromFile(yol, filename: dosyaAdi),
    });
    final yanit = await _dio.post<Map<String, dynamic>>('/api/dosyalar', data: form);
    return DosyaYaniti.fromJson(yanit.data!);
  }

  /// Image bytes; the bearer token is added by the interceptor.
  Future<Uint8List> dosyaGetir(String id) async {
    final yanit = await _dio.get<List<int>>(
      '/api/dosyalar/$id',
      options: Options(responseType: ResponseType.bytes),
    );
    return Uint8List.fromList(yanit.data!);
  }

  // ---- Google Calendar (Sahip only, /api/google) ----

  Future<GoogleDurum> googleDurumu() async {
    final yanit = await _dio.get<Map<String, dynamic>>('/api/google/durum');
    return GoogleDurum.fromJson(yanit.data!);
  }

  /// `POST /api/google/baglan` (Sahip): the address of Google's consent screen, to open in the browser. 503 when Google is not set up.
  Future<String> googleBaglanAdresi() async {
    final yanit = await _dio.post<Map<String, dynamic>>('/api/google/baglan');
    return yanit.data!['adres'] as String;
  }

  /// A sync round now. 503 when the Google settings are missing, 409 when Google refuses the access.
  Future<GoogleEsitlemeOzeti> googleEsitle() async {
    final yanit = await _dio.post<Map<String, dynamic>>('/api/google/esitle');
    return GoogleEsitlemeOzeti.fromJson(yanit.data!);
  }

  // ---- Mail scan (Sahip only, /api/yonetim/gmail) ----

  Future<GmailTarama> gmailDurumu() async {
    final yanit = await _dio.get<Map<String, dynamic>>('/api/yonetim/gmail');
    return GmailTarama.fromJson(yanit.data!);
  }

  Future<GmailTarama> gmailAraligiAyarla(int dakika) async {
    final yanit = await _dio.put<Map<String, dynamic>>('/api/yonetim/gmail', data: {'aralikDakika': dakika});
    return GmailTarama.fromJson(yanit.data!);
  }

  /// Starts a round (202), or answers that one already runs (200). 409 when something is missing (`detail`).
  Future<GmailTarama> gmailTara() async {
    final yanit = await _dio.post<Map<String, dynamic>>('/api/yonetim/gmail/tara');
    return GmailTarama.fromJson(yanit.data!);
  }

  // ---- Day view, calendar and settings of the UI revision (K-0024, docs-yerel/planlar/ui-revizyon/sozlesme.md) ----

  /// `GET /api/gun/{tarih}`: [tarih] is `yyyy-MM-dd` or `bugun`.
  Future<GunGorunum> gunGorunumu(String tarih) async {
    final yanit = await _dio.get<Map<String, dynamic>>('/api/gun/$tarih');
    return GunGorunum.fromJson(yanit.data!);
  }

  /// `POST /api/gun/{tarih}/yaptim`: the one "done" for any kind of row. [anahtar] is the `Idempotency-Key`.
  /// [sureDk] is the real time of a to-do ticked now.
  Future<YaptimYaniti> gunYaptim(String tarih, String kimlik, {bool geri = false, int? sureDk, TikSecimi? secim, required String anahtar}) async {
    final yanit = await _dio.post<Map<String, dynamic>>(
      '/api/gun/$tarih/yaptim',
      data: {'kimlik': kimlik, 'geri': geri, 'sureDk': ?sureDk, 'secim': ?secim?.name},
      options: Options(headers: {'Idempotency-Key': anahtar}),
    );
    return YaptimYaniti.fromJson(yanit.data!);
  }

  /// `POST /api/gun/{tarih}/dunden/{maddeId}/birak`: yesterday's open item is let go (nothing is written to the brain).
  Future<void> dundenBirak(String tarih, String maddeId) =>
      _dio.post<void>('/api/gun/$tarih/dunden/${Uri.encodeComponent(maddeId)}/birak');

  /// `POST /api/gun/{tarih}/dunden/{maddeId}/al`: yesterday's open to-do moves to [tarih] (today).
  Future<void> gunDundenAl(String tarih, String maddeId) =>
      _dio.post<void>('/api/gun/$tarih/dunden/${Uri.encodeComponent(maddeId)}/al');

  /// `PUT /api/gun/{tarih}/ogeler/{kimlik}`: the to-do's own fields are replaced as given.
  Future<Yapilacak> gunOgeDuzenle(String tarih, String kimlik, OgeDuzenle duzenle) async {
    final yanit = await _dio.put<Map<String, dynamic>>('/api/gun/$tarih/ogeler/${Uri.encodeComponent(kimlik)}', data: duzenle.toJson());
    return Yapilacak.fromJson((yanit.data!['oge'] ?? yanit.data!) as Map<String, dynamic>);
  }

  /// `DELETE /api/gun/{tarih}/ogeler/{kimlik}`: the to-do and the reminders tied to it go.
  Future<void> gunOgeSil(String tarih, String kimlik) =>
      _dio.delete<void>('/api/gun/$tarih/ogeler/${Uri.encodeComponent(kimlik)}');

  /// `POST /api/gun/{tarih}/bugune-cek`: a task of the brain becomes a to-do of [tarih], tied to the task.
  Future<Yapilacak> gunBugunCek(String tarih, BugunCekYaz yaz, {required String anahtar}) async {
    final yanit = await _dio.post<Map<String, dynamic>>(
      '/api/gun/$tarih/bugune-cek',
      data: yaz.govde(),
      options: Options(headers: {'Idempotency-Key': anahtar}),
    );
    return Yapilacak.fromJson((yanit.data!['oge'] ?? yanit.data!) as Map<String, dynamic>);
  }

  /// `POST /api/gun/{tarih}/bugunden-cikar`: the day's open to-dos of the task go; the task stays in the brain.
  Future<void> gunBugundenCikar(String tarih, String gorevKimligi, {required String anahtar}) => _dio.post<void>(
        '/api/gun/$tarih/bugunden-cikar',
        data: {'gorevKimligi': gorevKimligi},
        options: Options(headers: {'Idempotency-Key': anahtar}),
      );

  /// `PUT /api/gun/{tarih}/sira`: the day's to-dos without an hour, first to last (`m:<guid>`).
  Future<void> gunSira(String tarih, List<String> kimlikler) => _dio.put<void>('/api/gun/$tarih/sira', data: {'kimlikler': kimlikler});

  /// `POST /api/gun/{tarih}/ogeler`: a new "yapılacak", with a reminder when the body carries one.
  Future<Yapilacak> gunOgeEkle(String tarih, YeniOgeYaz yaz, {required String anahtar}) async {
    final yanit = await _dio.post<Map<String, dynamic>>(
      '/api/gun/$tarih/ogeler',
      data: yaz.govde(),
      options: Options(headers: {'Idempotency-Key': anahtar}),
    );
    return Yapilacak.fromJson(yanit.data!);
  }

  /// `POST` (set up) or `PUT` (change) `/api/gun/{tarih}/ogeler/{kimlik}/hatirlatici`: the reminder tied to a row.
  Future<void> ogeHatirlaticiYaz(String tarih, String kimlik, HatirlaticiGovde govde, {required bool guncelle}) {
    final yol = '/api/gun/$tarih/ogeler/${Uri.encodeComponent(kimlik)}/hatirlatici';
    return guncelle ? _dio.put<void>(yol, data: govde.toJson()) : _dio.post<void>(yol, data: govde.toJson());
  }

  /// `DELETE /api/gun/{tarih}/ogeler/{kimlik}/hatirlatici`.
  Future<void> ogeHatirlaticiSil(String tarih, String kimlik) =>
      _dio.delete<void>('/api/gun/$tarih/ogeler/${Uri.encodeComponent(kimlik)}/hatirlatici');

  /// `GET /api/takvim?baslangic=&bitis=` (at most 42 days).
  Future<TakvimAraligi> takvimAraligi(DateTime baslangic, DateTime bitis) async {
    final yanit = await _dio.get<Map<String, dynamic>>(
      '/api/takvim',
      queryParameters: {'baslangic': tarihMetni(baslangic), 'bitis': tarihMetni(bitis)},
    );
    return TakvimAraligi.fromJson(yanit.data!);
  }

  /// `GET /api/ayarlar/gun`.
  Future<GunAyari> gunAyari() async {
    final yanit = await _dio.get<Map<String, dynamic>>('/api/ayarlar/gun');
    return GunAyari.fromJson(yanit.data!);
  }

  /// `PUT /api/ayarlar/gun` (Sahip).
  Future<void> gunAyariYaz(GunAyari ayar) => _dio.put<void>('/api/ayarlar/gun', data: ayar.toJson());

  /// `GET /api/bildirimler/sayi`: how many notifications are unread (the badge on the bell).
  Future<int> bildirimSayisi() async {
    final yanit = await _dio.get<Map<String, dynamic>>('/api/bildirimler/sayi');
    return (yanit.data?['okunmamis'] as num?)?.toInt() ?? 0;
  }

  /// `POST /api/gun/{tarih}/devret` (sözleşme E2): the row [kimlik] goes to the next day. Answers the row of the new day.
  Future<Yapilacak> gunDevret(String tarih, String kimlik, {DateTime? gun, required String anahtar}) async {
    final yanit = await _dio.post<Map<String, dynamic>>(
      '/api/gun/$tarih/devret',
      data: {'kimlik': kimlik, 'gun': ?(gun == null ? null : tarihMetni(gun))},
      options: Options(headers: {'Idempotency-Key': anahtar}),
    );
    return Yapilacak.fromJson((yanit.data!['oge'] ?? yanit.data!) as Map<String, dynamic>);
  }

  // ---- Notification centre (sözleşme §6) ----

  /// `GET /api/bildirimler?once=&limit=`: newest first, only this person's.
  Future<List<BildirimOgesi>> bildirimleriGetir({DateTime? once, int limit = 30}) async {
    final yanit = await _dio.get<List<dynamic>>(
      '/api/bildirimler',
      queryParameters: {'limit': limit, if (once != null) 'once': once.toUtc().toIso8601String()},
    );
    return _liste(yanit, BildirimOgesi.fromJson);
  }

  /// `POST /api/bildirimler/{id}/okundu`.
  Future<void> bildirimOkundu(String id) => _dio.post<void>('/api/bildirimler/${Uri.encodeComponent(id)}/okundu');

  /// `POST /api/bildirimler/okundu`: all of them.
  Future<void> bildirimlerinHepsiOkundu() => _dio.post<void>('/api/bildirimler/okundu');

  // ---- Helpers ----

  List<T> _liste<T>(Response<List<dynamic>> yanit, T Function(Map<String, dynamic>) coz) =>
      [for (final e in yanit.data!) coz(e as Map<String, dynamic>)];

  /// Wire value of an enum (the enum names equal the contract's strings).
  String _enumMetni(Enum e) => e.name;
}
