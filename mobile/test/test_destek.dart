import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';
import 'package:drift/native.dart';
import 'package:kafamdakiler/data/models/aliskanlik.dart';
import 'package:kafamdakiler/data/models/asistan.dart';
import 'package:kafamdakiler/data/models/bildirim_ogesi.dart';
import 'package:kafamdakiler/data/models/ben.dart';
import 'package:kafamdakiler/data/models/beyin.dart';
import 'package:kafamdakiler/data/models/beyin_yazma.dart';
import 'package:kafamdakiler/data/models/brifing.dart';
import 'package:kafamdakiler/data/models/enums.dart';
import 'package:kafamdakiler/data/models/eylem.dart';
import 'package:kafamdakiler/data/models/gelen.dart';
import 'package:kafamdakiler/data/models/gun.dart';
import 'package:kafamdakiler/data/models/gun_gorunum.dart';
import 'package:kafamdakiler/data/models/hatirlatici.dart';
import 'package:kafamdakiler/data/models/is_karti.dart';
import 'package:kafamdakiler/data/repositories/is_repository.dart';
import 'package:kafamdakiler/data/models/oge.dart';
import 'package:kafamdakiler/data/models/giris.dart';
import 'package:kafamdakiler/data/models/oturum.dart';
import 'package:kafamdakiler/data/models/proje_repo.dart';
import 'package:kafamdakiler/data/models/ses.dart';
import 'package:kafamdakiler/data/models/yakalama.dart';
import 'package:kafamdakiler/data/models/yonetim.dart';
import 'package:kafamdakiler/data/repositories/aliskanlik_repository.dart';
import 'package:kafamdakiler/data/repositories/asistan_repository.dart';
import 'package:kafamdakiler/data/repositories/beyin_repository.dart';
import 'package:kafamdakiler/data/repositories/bildirim_izni.dart';
import 'package:kafamdakiler/data/repositories/bildirim_repository.dart';
import 'package:kafamdakiler/data/repositories/brifing_repository.dart';
import 'package:kafamdakiler/data/repositories/hatirlatici_bildirim_yoneticisi.dart';
import 'package:kafamdakiler/data/repositories/kullanici_repository.dart';
import 'package:kafamdakiler/data/repositories/esitleyici.dart';
import 'package:kafamdakiler/data/repositories/gun_plani_repository.dart';
import 'package:kafamdakiler/data/repositories/gun_repository.dart';
import 'package:kafamdakiler/data/repositories/eylem_repository.dart';
import 'package:kafamdakiler/data/repositories/gelen_repository.dart';
import 'package:kafamdakiler/data/repositories/hatirlatici_repository.dart';
import 'package:kafamdakiler/data/repositories/yakalama_repository.dart';
import 'package:kafamdakiler/data/services/api_service.dart';
import 'package:kafamdakiler/data/services/bildirim_servisi.dart';
import 'package:kafamdakiler/data/services/database/app_database.dart';
import 'package:kafamdakiler/data/services/fotograf_deposu.dart';
import 'package:kafamdakiler/utils/aliskanlik_gunu.dart';
import 'package:kafamdakiler/utils/bildirim_plani.dart';

/// An [ApiService] that answers from memory. With [cevrimdisi] every call
/// fails like a lost connection.
class SahteApi extends ApiService {
  SahteApi({this.aliskanliklar = const [], this.ogeler = const [], this.ben_, this.gunler = const {}}) : super(Dio());

  List<Aliskanlik> aliskanliklar;

  /// Days per habit id for `/gunler`; a habit not in the map gets none.
  Map<String, List<Gun>> gunler;
  List<Oge> ogeler;
  Ben? ben_;

  /// Server captures for `/api/yakalamalar`.
  List<Yakalama> yakalamalar = [];
  bool cevrimdisi = false;

  /// When set, every call fails with this HTTP status.
  int? sunucuHatasi;

  final List<String> cagrilar = [];

  /// What `GET /api/asistan/durum` answers; on by default so the Claude buttons show.
  bool asistanBagli = true;

  @override
  Future<bool> asistanBagliMi() async => asistanBagli;

  void _kontrol(String ad) {
    cagrilar.add(ad);
    if (sunucuHatasi != null) {
      final istek = RequestOptions(path: ad);
      throw DioException.badResponse(
        statusCode: sunucuHatasi!,
        requestOptions: istek,
        response: Response(requestOptions: istek, statusCode: sunucuHatasi),
      );
    }
    if (cevrimdisi) {
      throw DioException.connectionError(requestOptions: RequestOptions(path: ad), reason: 'offline');
    }
  }

  @override
  Future<Ben> ben() async {
    _kontrol('ben');
    return ben_!;
  }

  // Only recorded, never failed: the sign-in after a password change must not depend on the other switches.
  @override
  Future<GirisYaniti> girisYap(GirisIstegi istek) async {
    cagrilar.add('girisYap:${istek.email}:${istek.password}');
    return const GirisYaniti(tokenType: 'Bearer', accessToken: 'yeni-a', expiresIn: 3600, refreshToken: 'yeni-r');
  }

  @override
  Future<List<Aliskanlik>> aliskanliklariGetir({bool arsiv = false}) async {
    _kontrol('aliskanliklariGetir');
    return aliskanliklar;
  }

  // Not recorded in [cagrilar]: the Today tab fetches days in the background
  // after the list, and the call-order tests are about the list itself.
  @override
  Future<List<Gun>> gunleriGetir(String aliskanlikId, DateTime baslangic, DateTime bitis) async {
    if (cevrimdisi || sunucuHatasi != null) {
      throw DioException.connectionError(requestOptions: RequestOptions(path: 'gunler'), reason: 'offline');
    }
    return gunler[aliskanlikId] ?? const [];
  }

  @override
  Future<Aliskanlik> aliskanlikGetir(String id) async {
    _kontrol('aliskanlikGetir');
    return aliskanliklar.firstWhere((a) => a.id == id);
  }

  /// The habit writes the fake server was sent, as `guncelle:ID:ARSIVLENDI` and `sil:ID`.
  final List<String> aliskanlikYazimlari = [];

  @override
  Future<Aliskanlik> aliskanlikGuncelle(String id, AliskanlikYaz yaz) async {
    _kontrol('aliskanlikGuncelle');
    aliskanlikYazimlari.add('guncelle:$id:${yaz.arsivlendi}');
    return aliskanliklar.firstWhere((a) => a.id == id);
  }

  /// Every new order sent to the server; [siraHatasi] refuses it with that status (400: the list changed).
  final List<List<String>> siralar = [];
  int? siraHatasi;

  @override
  Future<void> aliskanlikSirala(List<String> idler) async {
    _kontrol('aliskanlikSirala');
    siralar.add(idler);
    if (siraHatasi != null) {
      final istek = RequestOptions(path: 'sira');
      throw DioException.badResponse(statusCode: siraHatasi!, requestOptions: istek, response: Response(requestOptions: istek, statusCode: siraHatasi));
    }
  }

  /// What `GET /api/aliskanliklar/{id}/oturumlar` answers, newest first.
  List<Oturum> sonOturumlar = [];

  @override
  Future<List<Oturum>> sonOturumlariGetir(String aliskanlikId, {int adet = 5}) async {
    _kontrol('sonOturumlariGetir');
    return sonOturumlar;
  }

  @override
  Future<void> aliskanlikSil(String id) async {
    _kontrol('aliskanlikSil');
    aliskanlikYazimlari.add('sil:$id');
  }

  @override
  Future<List<Oge>> ogeleriGetir(String aliskanlikId, {OgeDurumu? durum}) async {
    _kontrol('ogeleriGetir');
    return [for (final o in ogeler) if (o.aliskanlikId == aliskanlikId) o];
  }

  /// The item writes the fake server was sent: the item id and the body.
  final List<(String, OgeYaz)> ogeGuncellemeleri = [];

  @override
  Future<Oge> ogeGuncelle(String id, OgeYaz yaz) async {
    _kontrol('ogeGuncelle');
    ogeGuncellemeleri.add((id, yaz));
    return ogeler.firstWhere((o) => o.id == id).copyWith(durum: yaz.durum);
  }

  @override
  Future<Oge> ogeGetir(String id) async {
    _kontrol('ogeGetir');
    return ogeler.firstWhere((o) => o.id == id);
  }

  @override
  Future<Gun> gunYaz(String aliskanlikId, DateTime tarih, GunYaz yaz) async {
    _kontrol('gunYaz');
    return Gun(tarih: tarih, miktar: yaz.miktar, deger: 1, planli: true, guc: 0);
  }

  @override
  Future<void> gunSil(String aliskanlikId, DateTime tarih) async => _kontrol('gunSil');

  @override
  Future<Oturum> oturumEkle(String ogeId, OturumEkle ekle) async {
    _kontrol('oturumEkle');
    return Oturum(
      id: ekle.id ?? 'x',
      ogeId: ogeId,
      tarih: DateTime.utc(2026, 10, 31),
      baslangicKonum: ekle.baslangicKonum ?? 0,
      bitisKonum: ekle.bitisKonum,
      miktar: ekle.bitisKonum - (ekle.baslangicKonum ?? 0),
      olusturulma: DateTime.utc(2026, 10, 31),
      son: true,
    );
  }

  @override
  Future<List<Yakalama>> yakalamalariGetir() async {
    _kontrol('yakalamalariGetir');
    return yakalamalar;
  }

  /// Server reminders for `/api/hatirlaticilar`.
  List<Hatirlatici> hatirlaticilar = [];

  @override
  Future<List<Hatirlatici>> hatirlaticilariGetir() async {
    _kontrol('hatirlaticilariGetir');
    return hatirlaticilar;
  }

  @override
  Future<Hatirlatici> hatirlaticiOlustur(HatirlaticiYaz yaz) async {
    _kontrol('hatirlaticiOlustur');
    return ornekHatirlatici(id: yaz.id!, baslik: yaz.baslik);
  }

  @override
  Future<Hatirlatici> hatirlaticiGuncelle(String id, HatirlaticiYaz yaz) async {
    _kontrol('hatirlaticiGuncelle');
    return ornekHatirlatici(id: id, baslik: yaz.baslik);
  }

  @override
  Future<void> hatirlaticiSil(String id) async => _kontrol('hatirlaticiSil');

  @override
  Future<Hatirlatici> hatirlaticiYaptim(String id) async {
    _kontrol('hatirlaticiYaptim');
    return ornekHatirlatici(id: id);
  }

  @override
  Future<Hatirlatici> hatirlaticiErtele(String id, String sure) async {
    _kontrol('hatirlaticiErtele:$sure');
    return ornekHatirlatici(id: id);
  }

  // ---- Approval queue ----

  /// Server actions for `/api/eylemler?durum=`; a decision changes the stored copy like the server would.
  List<Eylem> eylemler = [];

  /// Modes for `/api/yonetim/eylem-izinleri`.
  List<EylemKipDurumu> eylemKipleri = [];

  /// When set, `eylemUygula`, `eylemReddet` and `eylemGeriAl` fail with this HTTP status (409: already decided).
  int? eylemKararHatasi;

  @override
  Future<List<Eylem>> eylemleriGetir(EylemDurumu durum) async {
    _kontrol('eylemleriGetir:${durum.name}');
    return [for (final e in eylemler) if (e.durum == durum) e];
  }

  Eylem _eylemKarari(String ad, String id, EylemDurumu yeni, {Map<String, dynamic>? yuk}) {
    _kontrol(ad);
    if (eylemKararHatasi != null) {
      final istek = RequestOptions(path: ad);
      throw DioException.badResponse(
        statusCode: eylemKararHatasi!,
        requestOptions: istek,
        response: Response(requestOptions: istek, statusCode: eylemKararHatasi),
      );
    }
    final yeniEylem = eylemler.firstWhere((e) => e.id == id).copyWith(durum: yeni, yuk: yuk);
    eylemler = [for (final e in eylemler) e.id == id ? yeniEylem : e];
    return yeniEylem;
  }

  @override
  Future<Eylem> eylemUygula(String id, {Map<String, dynamic>? yuk}) async =>
      _eylemKarari('eylemUygula:$id${yuk == null ? '' : ':yuk=${jsonEncode(yuk)}'}', id, EylemDurumu.uygulandi, yuk: yuk);

  @override
  Future<Eylem> eylemReddet(String id, {bool birDahaOnerme = false}) async =>
      _eylemKarari('eylemReddet:$id:$birDahaOnerme', id, EylemDurumu.reddedildi);

  @override
  Future<Eylem> eylemGeriAl(String id) async => _eylemKarari('eylemGeriAl:$id', id, EylemDurumu.geriAlindi);

  @override
  Future<List<EylemKipDurumu>> eylemKipleriniGetir() async {
    _kontrol('eylemKipleriniGetir');
    return eylemKipleri;
  }

  @override
  Future<EylemKipDurumu> eylemKipiAyarla(String tur, EylemKipi kip) async {
    _kontrol('eylemKipiAyarla:$tur:${kip.name}');
    final eski = eylemKipleri.firstWhere((k) => k.tur == tur);
    final yeni = EylemKipDurumu(tur: tur, turAdi: eski.turAdi, kip: kip);
    eylemKipleri = [for (final k in eylemKipleri) k.tur == tur ? yeni : k];
    return yeni;
  }

  // ---- Inbox ----

  /// Server cards for `/api/gelen`; a placement or a deletion removes the card like the server would.
  List<GelenKarti> gelenKartlari = [];

  /// When set, `gelenIsle` and `gelenSil` fail with this HTTP status (400: the placement broke a rule).
  int? gelenYazmaHatasi;

  /// What `gelenOner` answers.
  GelenOneriYaniti gelenOneriYaniti = const GelenOneriYaniti(durum: 'olustu');

  /// When set, `gelenOner` fails with this HTTP status (409, 422, 429, 503).
  int? gelenOneriHatasi;

  @override
  Future<List<GelenKarti>> gelenGetir() async {
    _kontrol('gelenGetir');
    return gelenKartlari;
  }

  void _gelenYazmaKontrol(String ad) {
    _kontrol(ad);
    if (gelenYazmaHatasi == null) return;
    final istek = RequestOptions(path: ad);
    throw DioException.badResponse(
      statusCode: gelenYazmaHatasi!,
      requestOptions: istek,
      response: Response(requestOptions: istek, statusCode: gelenYazmaHatasi, data: {
        'errors': {
          'yol': ['Yol vault\'a göreli olmalı.'],
        },
      }),
    );
  }

  /// Dictionary tags and folders for the placement pick lists; with [gelenSecenekHatasi] set they fail instead.
  List<GelenEtiket> gelenEtiketleri_ = [];
  List<GelenKlasoru> gelenKlasorleri_ = [];
  int? gelenSecenekHatasi;

  @override
  Future<List<GelenEtiket>> gelenEtiketleri() async {
    _gelenSecenekKontrol('gelenEtiketleri');
    return gelenEtiketleri_;
  }

  @override
  Future<List<GelenKlasoru>> gelenKlasorleri() async {
    _gelenSecenekKontrol('gelenKlasorleri');
    return gelenKlasorleri_;
  }

  void _gelenSecenekKontrol(String ad) {
    _kontrol(ad);
    if (gelenSecenekHatasi == null) return;
    final istek = RequestOptions(path: ad);
    throw DioException.badResponse(
      statusCode: gelenSecenekHatasi!,
      requestOptions: istek,
      response: Response(requestOptions: istek, statusCode: gelenSecenekHatasi),
    );
  }

  @override
  Future<void> gelenIsle(String kart, GelenIsleGirdi girdi) async {
    _gelenYazmaKontrol('gelenIsle:$kart:${girdi.yol}:${girdi.baslik}:${girdi.etiketler.join(',')}');
    gelenKartlari = [for (final k in gelenKartlari) if (k.kimlik != kart) k];
  }

  @override
  Future<void> gelenSil(String kart) async {
    _gelenYazmaKontrol('gelenSil:$kart');
    gelenKartlari = [for (final k in gelenKartlari) if (k.kimlik != kart) k];
  }

  @override
  Future<GelenOneriYaniti> gelenOner(String kart) async {
    _kontrol('gelenOner:$kart');
    if (gelenOneriHatasi != null) {
      final istek = RequestOptions(path: 'oneri');
      throw DioException.badResponse(
        statusCode: gelenOneriHatasi!,
        requestOptions: istek,
        response: Response(requestOptions: istek, statusCode: gelenOneriHatasi, data: {'detail': 'Kart elle yerleştirilir.'}),
      );
    }
    return gelenOneriYaniti;
  }

  // ---- Morning briefing ----

  /// What `brifingBugun` answers; null means 404 (not ready yet).
  Brifing? brifingYaniti;

  /// `(gun, sira, oy)` of every vote sent.
  final List<(String, int, int)> brifingOylari = [];
  int brifingYenilemeleri = 0;

  void _brifingKontrol(String ad) {
    _kontrol(ad);
    if (brifingHatasi == null) return;
    final istek = RequestOptions(path: ad);
    throw DioException.badResponse(
      statusCode: brifingHatasi!,
      requestOptions: istek,
      response: Response(requestOptions: istek, statusCode: brifingHatasi),
    );
  }

  /// When set, the briefing calls fail with this HTTP status (403, 429, 503).
  int? brifingHatasi;

  @override
  Future<Brifing> brifingBugun() async {
    _brifingKontrol('brifingBugun');
    final b = brifingYaniti;
    if (b == null) {
      final istek = RequestOptions(path: 'brifingBugun');
      throw DioException.badResponse(statusCode: 404, requestOptions: istek, response: Response(requestOptions: istek, statusCode: 404));
    }
    return b;
  }

  @override
  Future<Brifing> brifingOyVer(String gun, int sira, int oy) async {
    _brifingKontrol('brifingOyVer');
    brifingOylari.add((gun, sira, oy));
    return brifingYaniti = brifingYaniti!.oyla(sira, oy);
  }

  @override
  Future<Brifing> brifingYenile() async {
    _brifingKontrol('brifingYenile');
    brifingYenilemeleri++;
    return brifingYaniti!;
  }

  // ---- Day view of the UI revision (K-0024) ----

  /// What `GET /api/gun/{tarih}` answers per day ("2026-11-10"); a day not in the map is an empty day.
  final Map<String, GunGorunum> gunGorunumleri = {};

  /// What `GET /api/takvim` answers (any range).
  TakvimAraligi takvimYaniti = const TakvimAraligi();

  /// The ranges asked for, as "baslangic/bitis".
  final List<String> takvimIstekleri = [];

  GunAyari gunAyariYaniti = const GunAyari();
  int okunmamisBildirim = 0;

  /// Every write of the day view the fake server was sent, in order.
  final List<({String tur, String tarih, String kimlik, Object? govde, String? anahtar})> gunYazimlari = [];

  /// When set, the day view's writes are refused with this status (a ProblemDetails body), like a 409 or a 400.
  int? gunYazmaHatasi;

  void _gunYazma(String tur, String tarih, String kimlik, Object? govde, [String? anahtar]) {
    _kontrol('gun:$tur');
    gunYazimlari.add((tur: tur, tarih: tarih, kimlik: kimlik, govde: govde, anahtar: anahtar));
    if (gunYazmaHatasi != null) {
      final istek = RequestOptions(path: tur);
      throw DioException.badResponse(
        statusCode: gunYazmaHatasi!,
        requestOptions: istek,
        response: Response(requestOptions: istek, statusCode: gunYazmaHatasi, data: {'title': 'Reddedildi', 'detail': 'Sunucu bu işi kabul etmedi.'}),
      );
    }
  }

  /// What `GET /api/gorevler/acik` answers; [acikGorevHatasi] makes only that call fail with the status (404: an older server).
  List<AcikGorev> acikGorevListesi = [];
  int? acikGorevHatasi;
  bool acikGorevCevrimdisi = false;

  @override
  Future<List<AcikGorev>> acikGorevler() async {
    _kontrol('acikGorevler');
    if (acikGorevCevrimdisi) throw DioException.connectionError(requestOptions: RequestOptions(path: 'acikGorevler'), reason: 'offline');
    if (acikGorevHatasi != null) {
      final istek = RequestOptions(path: 'acikGorevler');
      throw DioException.badResponse(statusCode: acikGorevHatasi!, requestOptions: istek, response: Response(requestOptions: istek, statusCode: acikGorevHatasi));
    }
    return acikGorevListesi;
  }

  @override
  Future<GunGorunum> gunGorunumu(String tarih) async {
    _kontrol('gunGorunumu:$tarih');
    return gunGorunumleri[tarih] ?? GunGorunum(tarih: tarihCoz(tarih));
  }

  @override
  Future<YaptimYaniti> gunYaptim(String tarih, String kimlik, {bool geri = false, int? sureDk, required String anahtar}) async {
    _gunYazma('yaptim', tarih, kimlik, {'geri': geri, 'sureDk': ?sureDk}, anahtar);
    final oge = gunGorunumleri[tarih]?.ogeler.where((o) => o.kimlik == kimlik).firstOrNull;
    return YaptimYaniti(oge: (oge ?? Yapilacak(kimlik: kimlik, tur: YapilacakTuru.plan, baslik: kimlik)).copyWith(durum: geri ? 'acik' : 'yapildi'));
  }

  @override
  Future<void> dundenBirak(String tarih, String maddeId) async => _gunYazma('dundenBirak', tarih, maddeId, null);

  @override
  Future<Yapilacak> gunOgeEkle(String tarih, YeniOgeYaz yaz, {required String anahtar}) async {
    _gunYazma('ogeEkle', tarih, '', yaz.toJson(), anahtar);
    return Yapilacak(kimlik: 'm:aaaaaa', tur: YapilacakTuru.plan, baslik: yaz.baslik);
  }

  @override
  Future<void> ogeHatirlaticiYaz(String tarih, String kimlik, HatirlaticiGovde govde, {required bool guncelle}) async =>
      _gunYazma(guncelle ? 'hatirlaticiGuncelle' : 'hatirlaticiKur', tarih, kimlik, govde.toJson());

  @override
  Future<void> ogeHatirlaticiSil(String tarih, String kimlik) async => _gunYazma('hatirlaticiSil', tarih, kimlik, null);

  @override
  Future<TakvimAraligi> takvimAraligi(DateTime baslangic, DateTime bitis) async {
    final anahtar = '${tarihMetni(baslangic)}/${tarihMetni(bitis)}';
    _kontrol('takvimAraligi:$anahtar');
    takvimIstekleri.add(anahtar);
    return takvimYaniti;
  }

  @override
  Future<GunAyari> gunAyari() async {
    _kontrol('gunAyari');
    return gunAyariYaniti;
  }

  @override
  Future<void> gunAyariYaz(GunAyari ayar) async {
    _gunYazma('ayarYaz', '', '', ayar.toJson());
    gunAyariYaniti = ayar;
  }

  @override
  Future<int> bildirimSayisi() async {
    _kontrol('bildirimSayisi');
    return okunmamisBildirim;
  }

  @override
  Future<Yapilacak> gunDevret(String tarih, String kimlik, {DateTime? gun, required String anahtar}) async {
    _gunYazma('devret', tarih, kimlik, gun == null ? null : {'gun': tarihMetni(gun)}, anahtar);
    return Yapilacak(kimlik: kimlik, tur: YapilacakTuru.plan, baslik: kimlik);
  }

  @override
  Future<void> gunDundenAl(String tarih, String maddeId) async => _gunYazma('dundenAl', tarih, maddeId, null);

  @override
  Future<Yapilacak> gunOgeDuzenle(String tarih, String kimlik, OgeDuzenle duzenle) async {
    _gunYazma('ogeDuzenle', tarih, kimlik, duzenle.toJson());
    return Yapilacak(kimlik: kimlik, tur: YapilacakTuru.plan, baslik: duzenle.baslik);
  }

  @override
  Future<void> gunOgeSil(String tarih, String kimlik) async => _gunYazma('ogeSil', tarih, kimlik, null);

  @override
  Future<Yapilacak> gunBugunCek(String tarih, BugunCekYaz yaz, {required String anahtar}) async {
    _gunYazma('bugunCek', tarih, yaz.gorevKimligi, yaz.govde(), anahtar);
    return Yapilacak(kimlik: 'm:bbbbbb', tur: YapilacakTuru.plan, baslik: yaz.baslik ?? yaz.gorevKimligi, gorevKimligi: yaz.gorevKimligi);
  }

  @override
  Future<void> gunSira(String tarih, List<String> kimlikler) async => _gunYazma('sira', tarih, '', {'kimlikler': kimlikler});

  /// What `POST /api/google/baglan` answers; null means 403.
  String? googleAdresi = 'https://accounts.google.com/o/oauth2/v2/auth?x=1';

  @override
  Future<String> googleBaglanAdresi() async {
    _kontrol('googleBaglanAdresi');
    if (googleAdresi == null) {
      final istek = RequestOptions(path: 'googleBaglan');
      throw DioException.badResponse(statusCode: 403, requestOptions: istek, response: Response(requestOptions: istek, statusCode: 403));
    }
    return googleAdresi!;
  }

  // ---- Notification centre (sözleşme §6) ----

  /// What `GET /api/bildirimler` holds, newest first.
  List<BildirimOgesi> bildirimler = [];

  /// The `once` values asked for, in order (null for the first page).
  final List<DateTime?> bildirimIstekleri = [];

  /// Ids marked read on the fake server; "hepsi" for the call that marks them all.
  final List<String> okunduIstekleri = [];

  @override
  Future<List<BildirimOgesi>> bildirimleriGetir({DateTime? once, int limit = 30}) async {
    _kontrol('bildirimleriGetir');
    bildirimIstekleri.add(once);
    return [
      for (final b in bildirimler)
        if (once == null || (b.zaman != null && b.zaman!.isBefore(once))) b,
    ].take(limit).toList();
  }

  @override
  Future<void> bildirimOkundu(String id) async {
    _gunYazma('bildirimOkundu', '', id, null);
    okunduIstekleri.add(id);
  }

  @override
  Future<void> bildirimlerinHepsiOkundu() async {
    _gunYazma('bildirimHepsiOkundu', '', 'hepsi', null);
    okunduIstekleri.add('hepsi');
  }

  // ---- Assistant (sözleşme §7) ----

  /// What `GET /api/asistan/akis` holds, newest first.
  List<AkisOgesi> akisOgeleri = [];

  /// Every feed read, as "suzgec|once".
  final List<String> akisIstekleri = [];
  int asistanBekleyenSayisi = 0;

  /// The inputs the fake server was sent, and the answers to questions as (question id, answer).
  final List<AsistanGirdisi> asistanGirdileri = [];
  final List<(String, String)> asistanCevaplari = [];

  /// The photo files uploaded, in order.
  final List<String> yuklenenDosyalar = [];

  @override
  Future<List<AkisOgesi>> asistanAkis({DateTime? once, int limit = 40, String suzgec = AkisSuzgeci.hepsi}) async {
    _kontrol('asistanAkis');
    akisIstekleri.add('$suzgec|${once == null ? '' : tarihMetni(once)}');
    bool uygun(AkisOgesi o) => switch (suzgec) {
          AkisSuzgeci.bekleyen => o.bekleyenMi,
          AkisSuzgeci.isler => o.tur == AkisTuru.isKarti,
          AkisSuzgeci.notlar => o.tur == AkisTuru.not,
          _ => true,
        };
    return [
      for (final o in akisOgeleri)
        if (uygun(o) && (once == null || o.zaman.isBefore(once))) o,
    ].take(limit).toList();
  }

  @override
  Future<int> asistanSayi() async {
    _kontrol('asistanSayi');
    return asistanBekleyenSayisi;
  }

  @override
  Future<AsistanYaniti> asistanGirdi(AsistanGirdisi girdi) async {
    _gunYazma('asistanGirdi', '', girdi.id, girdi.toJson());
    asistanGirdileri.add(girdi);
    return AsistanYaniti(girdiId: girdi.id, mesajId: 'm-${girdi.id}');
  }

  @override
  Future<AsistanYaniti> asistanSoruCevap(String soruId, String cevap) async {
    _gunYazma('asistanCevap', '', soruId, {'cevap': cevap});
    asistanCevaplari.add((soruId, cevap));
    return AsistanYaniti(girdiId: soruId, mesajId: 'c-$soruId');
  }

  // ---- Voice and text ----

  /// What `isCikar` answers (the preview).
  IsCikarYaniti isCikarYaniti = const IsCikarYaniti(bugun: '2026-11-07', haftaninGunu: 'Cumartesi', oneriler: [], atlananlar: []);

  /// What `isCikarUygula` answers; null means "all applied", built from the request.
  IsCikarUygulaYaniti? uygulaYaniti;

  /// The texts `isCikar` and `metniYenidenYaz` were sent, and the suggestions `isCikarUygula` was sent, per call.
  final List<String> isCikarMetinleri = [];
  final List<List<IsOnerisi>> uygulananIstekler = [];
  final List<(String, YenidenYazKipi)> yenidenYazIstekleri = [];

  /// What `metniYenidenYaz` answers.
  String yenidenYazSonucu = 'Kısa özet.';

  /// When set, the voice calls fail with this HTTP status (503, 429, 502, 403).
  int? sesHatasi;

  void _sesKontrol(String ad) {
    _kontrol(ad);
    if (sesHatasi == null) return;
    final istek = RequestOptions(path: ad);
    throw DioException.badResponse(
      statusCode: sesHatasi!,
      requestOptions: istek,
      response: Response(requestOptions: istek, statusCode: sesHatasi),
    );
  }

  @override
  Future<IsCikarYaniti> isCikar(String metin) async {
    _sesKontrol('isCikar');
    isCikarMetinleri.add(metin);
    return isCikarYaniti;
  }

  @override
  Future<IsCikarUygulaYaniti> isCikarUygula(List<IsOnerisi> secilenler) async {
    _sesKontrol('isCikarUygula');
    uygulananIstekler.add(secilenler);
    return uygulaYaniti ??
        IsCikarUygulaYaniti(
          uygulanan: secilenler.length,
          basarisiz: 0,
          sonuclar: [for (var i = 0; i < secilenler.length; i++) IsUygulaSonucu(sira: i, durum: 'uygulandi')],
        );
  }

  @override
  Future<String> metniYenidenYaz(String metin, YenidenYazKipi kip) async {
    _sesKontrol('metniYenidenYaz');
    yenidenYazIstekleri.add((metin, kip));
    return yenidenYazSonucu;
  }

  // ---- Second brain ----

  List<ProjeOzet> projeler = [];
  Map<String, ProjeDetay> projeDetaylari = {};

  List<AramaSonucu> aramaSonuclari = [];
  Map<String, BeyinNotu> notlar = {};

  /// When set, every `/api/beyin` call fails with this HTTP status (503: brain not set up, 403: no permission).
  int? beyinHatasi;

  /// When true, only the `/api/beyin` calls fail like a lost connection.
  bool beyinCevrimdisi = false;

  /// Every plan or task write the fake server was sent: the path, the body and the Idempotency-Key.
  final List<({String yol, Map<String, dynamic> govde, String anahtar})> beyinYazimlari = [];

  /// What the next plan or task writes answer, by order of arrival (a list consumed from the front; the last one repeats).
  /// An entry is a status: 200/202/207 with `beyinYazmaGovdesi`, or a 4xx/5xx that is thrown like the server's refusal.
  List<int> beyinYazmaKodlari = [];

  /// The JSON body that goes with 202 and 207.
  Map<String, dynamic> beyinYazmaGovdesi = {};

  /// A ProblemDetails body for a refusal.
  Map<String, dynamic> beyinYazmaProblemi = {'title': 'İşlem uygulanamadı', 'detail': 'Beyin işlemi uygulamadı.'};

  @override
  Future<BeyinYazmaSonucu> beyinYaz(String yol, Map<String, dynamic> govde, {required String anahtar}) async {
    _beyinKontrol('beyinYaz:$yol');
    beyinYazimlari.add((yol: yol, govde: govde, anahtar: anahtar));
    final kod = beyinYazmaKodlari.length > 1 ? beyinYazmaKodlari.removeAt(0) : (beyinYazmaKodlari.firstOrNull ?? 200);
    if (kod >= 400) {
      final istek = RequestOptions(path: yol);
      throw DioException.badResponse(
        statusCode: kod,
        requestOptions: istek,
        response: Response(requestOptions: istek, statusCode: kod, data: beyinYazmaProblemi),
      );
    }
    return BeyinYazmaSonucu.durumKodundan(kod, beyinYazmaGovdesi);
  }

  void _beyinKontrol(String ad) {
    cagrilar.add(ad);
    final istek = RequestOptions(path: ad);
    if (beyinHatasi != null) {
      throw DioException.badResponse(
        statusCode: beyinHatasi!,
        requestOptions: istek,
        response: Response(requestOptions: istek, statusCode: beyinHatasi),
      );
    }
    if (beyinCevrimdisi || cevrimdisi) {
      throw DioException.connectionError(requestOptions: istek, reason: 'offline');
    }
  }

  @override
  Future<List<ProjeOzet>> beyinProjeleri() async {
    _beyinKontrol('beyinProjeleri');
    return projeler;
  }

  // ---- Work cards (/api/isler; the writes go through [beyinYaz]) ----

  /// The board the fake server answers (open and finished this week).
  List<IsKarti> isKartlari = [];
  Map<String, IsAyrinti> isAyrintilari = {};

  @override
  Future<List<IsKarti>> islerGetir({bool kapali = false}) async {
    _beyinKontrol('islerGetir');
    return isKartlari;
  }

  @override
  Future<IsAyrinti> isGetir(String kimlik) async {
    _beyinKontrol('isGetir');
    return isAyrintilari[kimlik] ?? (throw _yok('isGetir'));
  }

  @override
  Future<ProjeDetay> beyinProje(String kimlik) async {
    _beyinKontrol('beyinProje');
    return projeDetaylari[kimlik] ?? (throw _yok('beyinProje'));
  }

  /// Repository cards by project id; a project without one answers null (the server's 404).
  Map<String, ProjeRepoOzeti> projeRepolari = {};

  /// When set, only the repository card's call fails with this HTTP status.
  int? projeRepoHatasi;

  @override
  Future<ProjeRepoOzeti?> beyinProjeRepo(String kimlik) async {
    _beyinKontrol('beyinProjeRepo:$kimlik');
    if (projeRepoHatasi != null) {
      final istek = RequestOptions(path: 'beyinProjeRepo');
      throw DioException.badResponse(statusCode: projeRepoHatasi!, requestOptions: istek, response: Response(requestOptions: istek, statusCode: projeRepoHatasi));
    }
    return projeRepolari[kimlik];
  }

  @override
  Future<List<AramaSonucu>> beyinAra(String q, {String? proje, int? limit}) async {
    _beyinKontrol('beyinAra:$q');
    return aramaSonuclari;
  }

  @override
  Future<BeyinNotu> beyinNot(String yol) async {
    _beyinKontrol('beyinNot');
    return notlar[yol] ?? (throw _yok('beyinNot'));
  }

  DioException _yok(String ad) {
    final istek = RequestOptions(path: ad);
    return DioException.badResponse(
      statusCode: 404,
      requestOptions: istek,
      response: Response(requestOptions: istek, statusCode: 404),
    );
  }

  @override
  Future<DosyaYaniti> dosyaYukle(String yol, {String? dosyaAdi}) async {
    _kontrol('dosyaYukle');
    yuklenenDosyalar.add(yol);
    return const DosyaYaniti(id: 'f1', url: '/api/dosyalar/f1');
  }

  /// The captures deleted on the fake server.
  final List<String> silinenYakalamalar = [];

  @override
  Future<void> yakalamaSil(String id) async {
    _kontrol('yakalamaSil');
    silinenYakalamalar.add(id);
  }

  @override
  Future<Yakalama> yakalamaOlustur(YakalamaYaz yaz) async {
    _kontrol('yakalamaOlustur');
    return Yakalama(
      id: yaz.id!,
      metin: yaz.metin,
      fotografId: yaz.fotografId,
      durum: YakalamaDurumu.bekliyor,
      yakalandiAt: yaz.yakalandiAt,
      olusturulma: yaz.yakalandiAt,
    );
  }

  @override
  Future<Yakalama> yakalamaGuncelle(String id, YakalamaYaz yaz) async {
    _kontrol('yakalamaGuncelle');
    return Yakalama(
      id: id,
      metin: yaz.metin,
      fotografId: yaz.fotografId,
      hedef: yaz.hedef,
      durum: YakalamaDurumu.bekliyor,
      yakalandiAt: yaz.yakalandiAt,
      olusturulma: yaz.yakalandiAt,
    );
  }

  // ---- Management (Sahip only) ----

  List<Izin> izinler = [];
  YonetimBeyinDurumu yonetimBeyni = const YonetimBeyinDurumu(bagli: true, vault: '.ornek-beyin-calisma');
  List<Gonderim> gonderimler = [];

  /// When set, `gonderimiYenidenDene` fails with this HTTP status (409: being sent right now).
  int? yenidenDeneHatasi;

  @override
  Future<List<Izin>> izinleriGetir() async {
    _kontrol('izinleriGetir');
    return izinler;
  }

  @override
  Future<Izin> izinAyarla(String izin, {required bool acik}) async {
    _kontrol('izinAyarla:$izin:$acik');
    final yeni = Izin(izin: izin, aciklama: izinler.firstWhere((i) => i.izin == izin).aciklama, acik: acik);
    izinler = [for (final i in izinler) i.izin == izin ? yeni : i];
    return yeni;
  }

  GoogleDurum googleDurum = const GoogleDurum(durum: GoogleDurumu.bagliDegil);

  /// When set, `googleEsitle` fails with this HTTP status (503: not set up, 409: Google refuses the access).
  int? esitleHatasi;

  /// When true, only the Google status call fails (the rest of the screen must still load).
  bool googleDurumuHatali = false;

  @override
  Future<GoogleDurum> googleDurumu() async {
    cagrilar.add('googleDurumu');
    if (googleDurumuHatali) throw DioException.connectionError(requestOptions: RequestOptions(path: 'google'), reason: 'offline');
    return googleDurum;
  }

  @override
  Future<GoogleEsitlemeOzeti> googleEsitle() async {
    _kontrol('googleEsitle');
    if (esitleHatasi != null) {
      final istek = RequestOptions(path: 'esitle');
      throw DioException.badResponse(
        statusCode: esitleHatasi!,
        requestOptions: istek,
        response: Response(requestOptions: istek, statusCode: esitleHatasi),
      );
    }
    googleDurum = GoogleDurum(durum: GoogleDurumu.bagli, sonEsitleme: DateTime.utc(2026, 11, 8, 12, 30));
    return const GoogleEsitlemeOzeti(eklenen: 2, silinen: 1);
  }

  /// When set, the password calls fail with this HTTP status (400: the server refused the password).
  int? sifreHatasi;

  @override
  Future<void> sifreDegistir({required String mevcutSifre, required String yeniSifre}) async {
    _kontrol('sifreDegistir:$mevcutSifre:$yeniSifre');
    _sifreHatasiniFirlat();
  }

  @override
  Future<void> asistaninSifresiniYenile(String yeniSifre) async {
    _kontrol('asistaninSifresiniYenile:$yeniSifre');
    _sifreHatasiniFirlat();
  }

  void _sifreHatasiniFirlat() {
    if (sifreHatasi == null) return;
    final istek = RequestOptions(path: 'sifre');
    throw DioException.badResponse(
      statusCode: sifreHatasi!,
      requestOptions: istek,
      response: Response(
        requestOptions: istek,
        statusCode: sifreHatasi,
        data: {
          'errors': {
            'PasswordMismatch': ['Mevcut şifre yanlış.'],
          },
        },
      ),
    );
  }

  @override
  Future<YonetimBeyinDurumu> yonetimBeyinDurumu() async {
    _kontrol('yonetimBeyinDurumu');
    return yonetimBeyni;
  }

  @override
  Future<List<Gonderim>> gonderimKuyrugu() async {
    _kontrol('gonderimKuyrugu');
    return gonderimler;
  }

  @override
  Future<Gonderim> gonderimiYenidenDene(String id) async {
    _kontrol('gonderimiYenidenDene:$id');
    if (yenidenDeneHatasi != null) {
      final istek = RequestOptions(path: 'yeniden-dene');
      throw DioException.badResponse(
        statusCode: yenidenDeneHatasi!,
        requestOptions: istek,
        response: Response(requestOptions: istek, statusCode: yenidenDeneHatasi),
      );
    }
    final eski = gonderimler.firstWhere((g) => g.id == id);
    final yeni = Gonderim(
      id: id,
      metin: eski.metin,
      durum: eski.durum,
      gonderim: GonderimDurumu.bekliyor,
      yakalandiAt: eski.yakalandiAt,
    );
    gonderimler = [for (final g in gonderimler) g.id == id ? yeni : g];
    return yeni;
  }

  /// The sessions `GET /api/ogeler/{id}/oturumlar` answers, by item id.
  Map<String, List<Oturum>> oturumlar = {};

  @override
  Future<List<Oturum>> oturumlariGetir(String ogeId) async {
    _kontrol('oturumlariGetir');
    return oturumlar[ogeId] ?? const [];
  }
}

Gonderim ornekGonderim({
  String id = 'g1',
  String metin = 'Ali\'ye kitabı ver',
  GonderimDurumu gonderim = GonderimDurumu.hatali,
  YakalamaDurumu durum = YakalamaDurumu.bekliyor,
  int deneme = 2,
  String? sonHata = 'beyin.py zaman aşımı',
}) {
  return Gonderim(
    id: id,
    metin: metin,
    durum: durum,
    gonderim: gonderim,
    yakalandiAt: DateTime.utc(2026, 11, 4, 10),
    denemeSayisi: deneme,
    sonHata: sonHata,
  );
}

/// A suggested "create a reminder" action, waiting for a decision.
Eylem ornekEylem({
  String id = 'e1',
  String ozet = 'Ali\'yi ara',
  EylemDurumu durum = EylemDurumu.bekliyor,
  bool disKaynak = false,
  double? guven,
  String? gerekce = 'Mailde yazıyor',
  Map<String, dynamic>? yuk,
  DateTime? createdAt,
  String? kararVerenId,
  bool geriAlinabilir = true,
}) {
  return Eylem(
    id: id,
    tur: 'hatirlatici-kur',
    turAdi: 'Hatırlatıcı kur',
    yuk: yuk ?? {'baslik': ozet, 'gun': '2030-01-01'},
    ozet: ozet,
    kaynak: 'gelen',
    disKaynak: disKaynak,
    gerekce: gerekce,
    guven: guven,
    durum: durum,
    createdAt: createdAt ?? DateTime.utc(2026, 11, 1, 8),
    kararVerenId: kararVerenId,
    geriAlinabilir: geriAlinabilir,
  );
}

/// An inbox card; with [eylemId] it has a placement suggestion waiting in the approval queue.
GelenKarti ornekGelenKarti({
  String kimlik = '2026-11-03-1840-kitap-onerisi',
  String ozet = 'Kitap önerisi: Simyacı',
  String? eylemId,
  bool disKaynak = false,
  double? guven = 0.9,
  bool laptoptaIslenecek = false,
  bool gorselVar = false,
  String? hedef,
  GelenYeniEtiket? yeniEtiket,
}) {
  return GelenKarti(
    kimlik: kimlik,
    ozet: ozet,
    hedef: hedef,
    gorselVar: gorselVar,
    yakalandi: '2026-11-03T18:40',
    laptoptaIslenecek: laptoptaIslenecek,
    laptopNotu: laptoptaIslenecek ? 'Sözlükte \'mimari-karar\' yok.' : null,
    oneri: eylemId == null
        ? null
        : GelenOneri(
            eylemId: eylemId,
            yol: 'projects/kitap-kulubu/notlar/simyaci.md',
            baslik: 'Simyacı önerisi',
            etiketler: ['kaynak', 'okul', ?yeniEtiket?.ad],
            gerekce: 'Kitap önerisi.',
            guven: guven,
            disKaynak: disKaynak,
            yeniEtiket: yeniEtiket,
          ),
  );
}

/// One item of the assistant feed; the field that goes with [tur] is given.
AkisOgesi ornekAkis(
  String id,
  String tur, {
  DateTime? zaman,
  String? metin,
  List<AsistanSonucu> sonuclar = const [],
  AsistanSorusu? soru,
  Eylem? eylem,
  IsKarti? isKarti,
  Brifing? brifing,
  Yakalama? yakalama,
}) =>
    AkisOgesi(
      id: id,
      zaman: zaman ?? DateTime.utc(2026, 10, 31, 8),
      tur: tur,
      metin: metin,
      sonuclar: sonuclar,
      soru: soru,
      eylem: eylem,
      isKarti: isKarti,
      brifing: brifing,
      yakalama: yakalama,
    );

/// One result of the assistant: an applied reminder that can be undone, unless said otherwise.
AsistanSonucu ornekSonuc({
  String tur = 'hatirlatici-kur',
  String baslik = 'E-kampüsü kontrol et',
  String ozet = 'yarın 09:00 · 🔔',
  String durum = SonucDurumu.uygulandi,
  String? eylemId = 'e1',
  String? hedefKimlik,
  String? hedefRota,
  bool geriAlinabilir = true,
  String? mesaj,
}) =>
    AsistanSonucu(
      tur: tur,
      baslik: baslik,
      ozet: ozet,
      durum: durum,
      eylemId: eylemId,
      hedefKimlik: hedefKimlik,
      hedefRota: hedefRota,
      geriAlinabilir: geriAlinabilir,
      mesaj: mesaj,
    );

/// One row of the day view; [kimlik] carries the type prefix (`m:`, `g:`, `h:`, `e:`) and the ids follow from it.
Yapilacak ornekYapilacak({
  String kimlik = 'm:a1b2c3',
  String baslik = 'Vize slaytlarını oku',
  YapilacakTuru? tur,
  String? saat,
  int? tahminDk,
  String durum = 'acik',
  String? proje,
  HatirlaticiOzet? hatirlatici,
  String? oncelik,
  String? tahminKimden,
  bool tumGun = false,
  String? bitisSaati,
  int? sureDk,
  int? gecikmeGun,
  DateTime? tarih,
}) {
  final onek = kimlik.substring(0, 2);
  final id = kimlik.substring(2);
  return Yapilacak(
    kimlik: kimlik,
    tur: tur ??
        switch (onek) {
          'g:' => YapilacakTuru.gorev,
          'h:' => YapilacakTuru.hatirlatici,
          'e:' => YapilacakTuru.etkinlik,
          _ => YapilacakTuru.plan,
        },
    baslik: baslik,
    saat: saat,
    tahminDk: tahminDk,
    durum: durum,
    proje: proje,
    hatirlatici: hatirlatici,
    oncelik: oncelik ?? (onek == 'm:' ? 'normal' : null),
    tahminKimden: tahminKimden,
    tumGun: tumGun,
    bitisSaati: bitisSaati,
    sureDk: sureDk,
    tarih: tarih,
    gecikmeGun: gecikmeGun,
    maddeId: onek == 'm:' ? id : null,
    gorevKimligi: onek == 'g:' ? id : null,
    hatirlaticiId: onek == 'h:' ? id : null,
    etkinlikId: onek == 'e:' ? id : null,
  );
}

/// The day view of [tarih] (default: the fixed "today", 2026-10-31) with the load worked out from the rows, as the server does.
GunGorunum ornekGun({
  DateTime? tarih,
  String? ozet,
  List<Yapilacak> ogeler = const [],
  List<DundenKalan> dunden = const [],
  int kapasiteDk = 360,
  int etkinlikDk = 0,
  bool bugun = true,
}) {
  final yukluler = ogeler.where((o) => o.yuke);
  final acik = yukluler.fold<int>(0, (t, o) => t + (o.tahminDk ?? 0));
  final toplam = acik + etkinlikDk;
  return GunGorunum(
    tarih: tarih ?? sabitBugun,
    bugun: bugun,
    ozet: ozet,
    yuk: GunYuku(
      acikTahminDk: acik,
      etkinlikDk: etkinlikDk,
      kapasiteDk: kapasiteDk,
      asimDk: toplam > kapasiteDk ? toplam - kapasiteDk : 0,
      bosDk: kapasiteDk > toplam ? kapasiteDk - toplam : 0,
      tahminsizSayi: yukluler.where((o) => o.tahminDk == null).length,
    ),
    dundenKalanlar: dunden,
    ogeler: ogeler,
  );
}

/// A reminder on 2026-11-02 09:00 Istanbul time (06:00Z), the day after [sabitAn]'s habit day plus one.
Hatirlatici ornekHatirlatici({
  String id = 'h1',
  String baslik = 'Faturayı öde',
  HatirlaticiTuru tur = HatirlaticiTuru.gorev,
  String? kime,
  DateTime? gun,
  Saat? saat,
  Tekrar tekrar = Tekrar.yok,
  int onceGun = 0,
  HatirlaticiDurumu durum = HatirlaticiDurumu.acik,
  DateTime? sonrakiAn,
  DateTime? erteleAn,
  bool israrli = false,
  int israrAraligiDakika = varsayilanIsrarAraligi,
  int israrEnCok = varsayilanIsrarEnCok,
  bool acil = false,
}) {
  return Hatirlatici(
    id: id,
    baslik: baslik,
    tur: tur,
    kime: kime,
    gun: gun ?? DateTime.utc(2026, 11, 2),
    saat: saat,
    tekrar: tekrar,
    onceGun: onceGun,
    durum: durum,
    sonrakiAn: sonrakiAn ?? DateTime.utc(2026, 11, 2, 6),
    erteleAn: erteleAn,
    createdAt: DateTime.utc(2026, 10, 1),
    israrli: israrli,
    israrAraligiDakika: israrAraligiDakika,
    israrEnCok: israrEnCok,
    acil: acil,
  );
}

/// 2026-10-31 12:00 Istanbul time (habit day 2026-10-31).
final sabitAn = DateTime.utc(2026, 10, 31, 9);
final sabitBugun = DateTime.utc(2026, 10, 31);

Aliskanlik ornekAliskanlik({
  String id = 'a1',
  String ad = 'Su iç',
  AliskanlikTuru tur = AliskanlikTuru.sayac,
  Olcu olcu = Olcu.sayili,
  HedefYonu yon = HedefYonu.enAz,
  double? hedef = 8,
  String? birim = 'bardak',
  bool planli = true,
  double miktar = 0,
  int sira = 0,
  List<OgeOzet> devamEdenler = const [],
}) {
  return Aliskanlik(
    id: id,
    ad: ad,
    tur: tur,
    ikon: 'droplet',
    renk: 'violet',
    olcu: olcu,
    hedefYonu: yon,
    gunlukHedef: olcu == Olcu.evetHayir ? null : hedef,
    birim: olcu == Olcu.evetHayir ? null : birim,
    ogeEtiketi: tur == AliskanlikTuru.raf ? 'Kitap' : null,
    siklik: Siklik.herGun,
    sira: sira,
    arsivlendi: false,
    olusturulma: DateTime.utc(2026, 10, 1),
    bugun: BugunDurumu(tarih: sabitBugun, miktar: miktar, deger: 0, planli: planli),
    guc: 0.5,
    seri: 3,
    enUzunSeri: 5,
    devamEdenler: devamEdenler,
  );
}

Oge ornekOge({String id = 'o1', String aliskanlikId = 'r1', double konum = 12, double? toplam = 160}) {
  return Oge(
    id: id,
    aliskanlikId: aliskanlikId,
    ad: 'Kürk Mantolu Madonna',
    toplam: toplam,
    baslangicKonumu: 0,
    guncelKonum: konum,
    ilerleme: toplam == null ? null : konum / toplam,
    durum: OgeDurumu.devam,
    olusturulma: DateTime.utc(2026, 10, 1),
  );
}

/// In-memory database plus the repositories wired to a [SahteApi].
class TestOrtami {
  TestOrtami({SahteApi? api}) : api = api ?? SahteApi() {
    db = AppDatabase(NativeDatabase.memory());
    esitleyici = Esitleyici(api: this.api, db: db, simdi: _artanSaat);
    repo = AliskanlikRepository(api: this.api, db: db, esitleyici: esitleyici, simdi: () => sabitAn);
    yakalamalar = YakalamaRepository(
      api: this.api,
      db: db,
      esitleyici: esitleyici,
      fotograflar: FotografDeposu(klasor: () async => fotografKlasoru),
      simdi: () => sabitAn,
    );
    beyin = BeyinRepository(api: this.api, db: db);
    isler = IsRepository(api: this.api, db: db);
    gunPlani = GunPlaniRepository(beyin: beyin, esitleyici: esitleyici, simdi: () => sabitAn);
    hatirlaticilar = HatirlaticiRepository(api: this.api, db: db, esitleyici: esitleyici);
    eylemler = EylemRepository(api: this.api, db: db, esitleyici: esitleyici);
    gelen = GelenRepository(api: this.api, db: db, esitleyici: esitleyici);
    brifing = BrifingRepository(api: this.api, db: db, simdi: () => sabitAn);
    gun = GunRepository(api: this.api, db: db, esitleyici: esitleyici, simdi: () => sabitAn);
    bildirimMerkezi = BildirimRepository(api: this.api, db: db, esitleyici: esitleyici);
    asistan = AsistanRepository(
      api: this.api,
      db: db,
      esitleyici: esitleyici,
      fotograflar: FotografDeposu(klasor: () async => fotografKlasoru),
      simdi: () => sabitAn,
    );
  }

  final SahteApi api;
  late final AppDatabase db;
  late final Esitleyici esitleyici;
  late final AliskanlikRepository repo;
  late final YakalamaRepository yakalamalar;
  late final BeyinRepository beyin;
  late final IsRepository isler;
  late final GunPlaniRepository gunPlani;
  late final HatirlaticiRepository hatirlaticilar;
  late final EylemRepository eylemler;
  late final GelenRepository gelen;
  late final BrifingRepository brifing;
  late final GunRepository gun;
  late final BildirimRepository bildirimMerkezi;
  late final AsistanRepository asistan;

  /// Where the photo copies of the captures go in tests.
  final Directory fotografKlasoru = Directory.systemTemp.createTempSync('yakalama_test');

  var _saat = sabitAn;

  /// Strictly increasing, so queue order is deterministic.
  DateTime _artanSaat() => _saat = _saat.add(const Duration(seconds: 1));

  Future<void> kapat() async {
    await db.close();
    if (fotografKlasoru.existsSync()) fotografKlasoru.deleteSync(recursive: true);
  }
}

/// A [BildirimServisi] that remembers what it was asked to set up, so tests need no platform plugin.
class SahteBildirimServisi implements BildirimServisi {
  /// Every plan handed to [kur], oldest first.
  final List<List<PlanliBildirim>> planlar = [];
  int izinIstekleri = 0;

  /// What the system says about the permission before and after a question: [izinli] now, [izinVerilir] once asked.
  bool izinli = true;
  bool izinVerilir = true;
  int ayarAcilislari = 0;
  BildirimYaniti? acilis;
  void Function(BildirimYaniti)? yanitla;
  bool baslatildi = false;

  List<PlanliBildirim> get son => planlar.last;

  @override
  Future<void> baslat({required void Function(BildirimYaniti) yanit}) async {
    baslatildi = true;
    yanitla = yanit;
  }

  @override
  Future<BildirimYaniti?> acilisYaniti() async => acilis;

  @override
  Future<bool> izinIste() async {
    izinIstekleri++;
    izinli = izinVerilir;
    return izinVerilir;
  }

  @override
  Future<bool> izinVarMi() async => izinli;

  @override
  Future<void> ayarlariAc() async => ayarAcilislari++;

  @override
  Future<void> kur(List<PlanliBildirim> plan) async => planlar.add(plan);

  /// Every approval queue notification shown, oldest first.
  final List<EylemBildirimi> eylemBildirimleri = [];

  /// Ids of the notifications taken down.
  final List<int> kapatilanlar = [];

  @override
  Future<void> eylemBildir(EylemBildirimi bildirim) async => eylemBildirimleri.add(bildirim);

  @override
  Future<void> bildirimiKapat(int id) async => kapatilanlar.add(id);

  /// Work card notices that said a button did not work: (notification id, card id).
  final List<(int, String)> isHatalari = [];

  @override
  Future<void> isHatasiBildir({required int id, required String baslik, required String kimlik}) async => isHatalari.add((id, kimlik));
}

/// A signed-in user of [rol] ("Sahip" or "Asistan"), read through the fake API into [ortam]'s database. Call it inside
/// `tester.runAsync` (drift needs real time).
Future<KullaniciRepository> testKullanicisi(TestOrtami ortam, {String rol = 'Sahip'}) async {
  ortam.api.ben_ = Ben(id: 'u', email: 'emre@example.com', roller: [rol]);
  final kullanici = KullaniciRepository(api: ortam.api, db: ortam.db);
  await kullanici.yukle();
  return kullanici;
}

/// The providers the tabs' top bar, the profile sheet and the row sheets read, around [child].
Widget testSarmalayici(TestOrtami ortam, KullaniciRepository kullanici, Widget child) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<KullaniciRepository>.value(value: kullanici),
      Provider<ApiService>.value(value: ortam.api),
      ChangeNotifierProvider<Esitleyici>.value(value: ortam.esitleyici),
      ChangeNotifierProvider<AliskanlikRepository>.value(value: ortam.repo),
      ChangeNotifierProvider<GunRepository>.value(value: ortam.gun),
      ChangeNotifierProvider<BildirimRepository>.value(value: ortam.bildirimMerkezi),
      ChangeNotifierProvider<AsistanRepository>.value(value: ortam.asistan),
      Provider<BeyinRepository>.value(value: ortam.beyin),
      Provider<BrifingRepository>.value(value: ortam.brifing),
      ChangeNotifierProvider<BildirimIzni>.value(value: BildirimIzni(servis: SahteBildirimServisi())),
      Provider<HatirlaticiBildirimYoneticisi>.value(
        value: HatirlaticiBildirimYoneticisi(
          repo: ortam.hatirlaticilar,
          esitleyici: ortam.esitleyici,
          servis: SahteBildirimServisi(),
          yazabilir: () => true,
        ),
      ),
    ],
    child: child,
  );
}

/// A project of the phone's list (the form's picker).
abstract final class ProjeOzetOrnegi {
  static const okul = ProjeOzet(kimlik: 'okul', baslik: 'Okul');
}
