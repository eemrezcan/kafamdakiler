import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../data/models/oturum.dart';
import '../../data/repositories/aliskanlik_repository.dart';
import '../../data/repositories/esitleyici.dart';
import '../../data/repositories/gizli_projeler.dart';
import '../../data/services/database/app_database.dart';
import '../../utils/dogrulama.dart';

/// A queued write the server refused for good.
class GonderilemeyenKayit {
  const GonderilemeyenKayit({required this.id, required this.baslik, required this.hata});

  final String id;
  final String baslik;
  final String hata;
}

/// a sent write the server accepted without a clear "done" (202): the note to read.
class UyariKaydi {
  const UyariKaydi({required this.id, required this.baslik, required this.metin});

  final String id;
  final String baslik;
  final String metin;
}

/// Offline queue state for the profile sheet.
class ProfilViewModel extends ChangeNotifier {
  ProfilViewModel({required this._repo, required this._esitleyici}) {
    _esitleyici.addListener(yukle);
  }

  final AliskanlikRepository _repo;
  final Esitleyici _esitleyici;

  /// Entries still waiting for a connection (not refused).
  int _bekleyen = 0;
  int get bekleyen => _bekleyen;

  List<GonderilemeyenKayit> _gonderilemeyenler = const [];
  List<GonderilemeyenKayit> get gonderilemeyenler => _gonderilemeyenler;

  /// Writes the server took without a clear answer; each stays until it is read and dismissed.
  List<UyariKaydi> _uyarilar = const [];
  List<UyariKaydi> get uyarilar => _uyarilar;

  Future<void> yukle() async {
    final adlar = {for (final a in await _repo.yerelListe()) a.id: a.ad};
    _bekleyen = (await _esitleyici.bekleyenler()).length;
    final gizliler = await _esitleyici.gizliler();
    String ad(BekleyenIslemlerData b) => gizliKayit(b, gizliler) ? 'Gizlenen projenin kaydı' : _baslik(b, adlar);
    _gonderilemeyenler = [
      for (final b in await _esitleyici.reddedilenler())
        GonderilemeyenKayit(id: b.id, baslik: ad(b), hata: b.hata ?? ''),
    ];
    _uyarilar = [
      for (final b in await _esitleyici.uyarilar()) UyariKaydi(id: b.id, baslik: ad(b), metin: b.uyari ?? ''),
    ];
    notifyListeners();
  }

  String _baslik(BekleyenIslemlerData b, Map<String, String> adlar) {
    return switch (b.tur) {
      BekleyenTur.gunYaz => '${adlar[b.hedefId] ?? 'Alışkanlık'}: ${b.tarih} günü kaydı',
      BekleyenTur.gunSil => '${adlar[b.hedefId] ?? 'Alışkanlık'}: ${b.tarih} günü silme',
      BekleyenTur.oturumEkle =>
        'Oturum: ${sayiMetni(OturumEkle.fromJson(jsonDecode(b.govde) as Map<String, dynamic>).bitisKonum)} konumuna kadar',
      BekleyenTur.yakalamaEkle => 'Yakalama: yeni kayıt',
      BekleyenTur.yakalamaGuncelle => 'Yakalama: değişiklik',
      BekleyenTur.yakalamaSil => 'Yakalama: silme',
      BekleyenTur.yakalamaGeriKoy => 'Yakalama: geri koyma',
      BekleyenTur.yakalamaYenidenOku => 'Yakalama: yeniden okutma',
      BekleyenTur.hatirlaticiEkle => 'Hatırlatıcı: yeni kayıt',
      BekleyenTur.hatirlaticiGuncelle => 'Hatırlatıcı: değişiklik',
      BekleyenTur.hatirlaticiSil => 'Hatırlatıcı: silme',
      BekleyenTur.hatirlaticiYaptim => 'Hatırlatıcı: yaptım',
      BekleyenTur.hatirlaticiErtele => 'Hatırlatıcı: erteleme',
      BekleyenTur.eylemUygula => 'Öneri: kurma',
      BekleyenTur.eylemReddet => 'Öneri: yoksayma',
      BekleyenTur.eylemGeriAl => 'Öneri: geri alma',
      BekleyenTur.eskiMaddeEkle ||
      BekleyenTur.eskiMaddeIsaretle ||
      BekleyenTur.eskiMaddeDevret ||
      BekleyenTur.eskiMaddeNot ||
      BekleyenTur.eskiGunlereBol => 'Eski gün planı yazısı',
      BekleyenTur.beyinGorevEkle => 'Görev ekleme${_ad((_govde(b)['istek'] as Map?)?['baslik'])}',
      BekleyenTur.beyinGorevBitir => 'Görev: bitirme',
      BekleyenTur.gelenIsle => 'Gelen kutusu: yerleştirme',
      BekleyenTur.gelenSil => 'Gelen kutusu: silme',
      BekleyenTur.gunYaptim => switch (_govde(b)) {
        {'geri': true} => 'Geri alma${_ad(_govde(b)['baslik'])} (${b.tarih})',
        {'secim': 'bugunluk'} => 'Bugünlük kapatma${_ad(_govde(b)['baslik'])} (${b.tarih})',
        {'secim': 'tamamen'} => 'Görevi bitirme${_ad(_govde(b)['baslik'])} (${b.tarih})',
        _ => 'Yapılacak: yaptım (${b.tarih})',
      },
      BekleyenTur.gunOgeEkle => 'Yapılacak: yeni kayıt (${b.tarih})',
      BekleyenTur.ogeHatirlaticiYaz => 'Yapılacak: hatırlatıcı (${b.tarih})',
      BekleyenTur.ogeHatirlaticiSil => 'Yapılacak: hatırlatıcıyı kaldırma (${b.tarih})',
      BekleyenTur.dundenBirak => 'Dünden kalan: bırakma',
      BekleyenTur.ayarGunYaz => 'Gün kapasitesi ayarı',
      BekleyenTur.gunDevret => 'Yapılacak: devretme (${b.tarih})',
      BekleyenTur.gunOgeDuzenle => 'Yapılacak: düzenleme (${b.tarih})',
      BekleyenTur.gunOgeSil => 'Yapılacak: silme (${b.tarih})',
      BekleyenTur.gunBugunCek => 'Bugüne alma${_ad(_govde(b)['baslik'])} (${b.tarih})',
      BekleyenTur.gunBugundenCikar => 'Bugün\'den çıkarma${_ad(_govde(b)['baslik'])} (${b.tarih})',
      BekleyenTur.gunDundenAl => 'Dünden kalan: bugüne alma',
      BekleyenTur.gunSira => 'Yapılacak: sıra (${b.tarih})',
      // One the server had already refused is not moved: its words are shown here, the only place they are left.
      BekleyenTur.eskiAsistanGirdi => 'Eski asistana yazdığın not${b.hata == null ? '' : _ad((_govde(b)['girdi'] as Map?)?['metin'])}',
      BekleyenTur.eskiAsistanCevap => 'Eski asistana verdiğin cevap',
      BekleyenTur.bildirimOkundu => 'Bildirim: okundu işareti',
      BekleyenTur.bildirimHepsiOkundu => 'Bildirimler: hepsi okundu işareti',
      BekleyenTur.antrenmanBaslat => 'Antrenman: başlatma',
      BekleyenTur.antrenmanSet => 'Antrenman: set',
      BekleyenTur.antrenmanSetSil => 'Antrenman: set silme',
      BekleyenTur.antrenmanHareketSil => 'Antrenman: hareket çıkarma',
      BekleyenTur.antrenmanDuzenle => 'Antrenman: gün, saat ve not',
      BekleyenTur.antrenmanBitir => 'Antrenman: bitirme',
      BekleyenTur.antrenmanSil => 'Antrenman: silme',
      BekleyenTur.kiloYaz => 'Kilo: ölçüm (${b.tarih})',
      BekleyenTur.kiloDuzenle => 'Kilo: düzeltme (${b.tarih})',
      BekleyenTur.kiloSil => 'Kilo: silme',
    };
  }

  static Map<String, dynamic> _govde(BekleyenIslemlerData b) => jsonDecode(b.govde) as Map<String, dynamic>;

  /// ": <title>" when the entry kept one.
  static String _ad(Object? baslik) => baslik == null ? '' : ': $baslik';

  Future<void> kaydiSil(String id) => _esitleyici.sil(id);

  Future<void> simdiGonder() => _esitleyici.gonder();

  /// Entries that would be lost on sign-out: everything not sent yet,
  /// refused ones included.
  Future<int> cikistaKaybolacak() async => (await _esitleyici.bekleyenler(reddedilenler: true)).length;

  @override
  void dispose() {
    _esitleyici.removeListener(yukle);
    super.dispose();
  }
}
