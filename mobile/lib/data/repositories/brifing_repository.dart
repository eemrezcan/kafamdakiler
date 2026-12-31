import 'package:dio/dio.dart';

import '../../utils/aliskanlik_gunu.dart';
import '../models/brifing.dart';
import '../services/api_service.dart';
import '../services/database/app_database.dart';
import 'olcum_onbellek.dart';

/// The morning briefing on the phone: today's card (read from the server, kept for offline) and the settings. The hour and
/// the on/off switch are the server's (shared with the web); only the notification switch is the phone's own.
class BrifingRepository {
  BrifingRepository({required this._api, required this._db, DateTime Function()? simdi}) : _simdi = simdi ?? DateTime.now;

  final ApiService _api;
  final AppDatabase _db;
  final DateTime Function() _simdi;

  late final OlcumOnbellegi _onbellek = OlcumOnbellegi(_db, _simdi);

  static const _bugunAnahtari = 'brifing/bugun';
  static const _sunucuAnahtari = 'brifing.sunucu';
  static const _bildirimAnahtari = 'brifing.bildirim';

  /// Written by earlier versions: the phone's own hour, or "kapali" for no notification.
  static const _eskiAnahtar = 'brifing.saat';

  // ---- Today's card ----

  /// Today's briefing; null when there is none to show (not made yet, turned off, no permission, nothing kept offline).
  /// `cevrimdisi` says it came from the phone.
  Future<({Brifing brifing, bool cevrimdisi})?> bugunku() async {
    try {
      final cevap = await _onbellek.getir(_api, _bugunAnahtari, '/api/brifing/bugun', _coz);
      // An older day's card says nothing about today.
      if (cevap.cevrimdisi && cevap.veri.gun != tarihMetni(aliskanlikGunu(_simdi()))) return null;
      return (brifing: cevap.veri, cevrimdisi: cevap.cevrimdisi);
    } on DioException catch (e) {
      if (e.response?.statusCode == 404) await _onbellek.sil(_bugunAnahtari);
      return null;
    }
  }

  static Brifing _coz(Object? json) => Brifing.fromJson(Map<String, dynamic>.from(json! as Map));

  /// "Bugünlük kapat" (Sahip). Throws without a connection.
  Future<Brifing> kapat() => _yaz('/api/brifing/bugun/kapat');

  /// "Yenile" (Sahip): at most three times a day. Throws without a connection.
  Future<Brifing> yenile() => _yaz('/api/brifing/bugun/yenile');

  Future<Brifing> _yaz(String yol) async {
    final json = await _api.olcumGonder(yol, const {});
    await _onbellek.yaz(_bugunAnahtari, json);
    return _coz(json);
  }

  // ---- Settings ----

  Future<String?> _oku(String anahtar) async =>
      (await (_db.select(_db.ayarKayitlari)..where((t) => t.anahtar.equals(anahtar))).getSingleOrNull())?.deger;

  Future<void> _ayarYaz(String anahtar, String deger) =>
      _db.into(_db.ayarKayitlari).insertOnConflictUpdate(AyarKayitlariCompanion.insert(anahtar: anahtar, deger: deger));

  /// What the phone knows, without the network. Before the server was ever asked, the hour of an earlier version stands.
  Future<BrifingAyari> ayar() async {
    final eski = await _oku(_eskiAnahtar);
    final bildirim = await _oku(_bildirimAnahtari);
    final sunucu = await _oku(_sunucuAnahtari) ?? (eski == BrifingAyari.kapali ? null : eski);
    return BrifingAyari.oku(sunucu, bildirim: bildirim == null ? eski != BrifingAyari.kapali : bildirim != BrifingAyari.kapali);
  }

  Future<void> bildirimYaz(bool acik) => _ayarYaz(_bildirimAnahtari, acik ? 'acik' : BrifingAyari.kapali);

  /// Reads the server's setting and keeps it (Sahip). Throws when it cannot be read.
  Future<BrifingAyari> sunucudanOku() async => _sunucuyuSakla(await _api.olcumOku('/api/ayarlar/brifing'));

  /// Saves the server's setting (Sahip). Throws without a connection or when the hour is refused.
  Future<BrifingAyari> sunucuyaYaz({required bool acik, required String saat}) async =>
      _sunucuyuSakla(await _api.olcumGuncelle('/api/ayarlar/brifing', {'acik': acik, 'saat': saat}));

  Future<BrifingAyari> _sunucuyuSakla(Object? json) async {
    final veri = json! as Map;
    final okunan = BrifingAyari.oku(veri['saat'] as String?);
    final yeni = BrifingAyari(acik: veri['acik'] == true, saat: okunan.saat, dakika: okunan.dakika);
    await _ayarYaz(_sunucuAnahtari, yeni.depolama);
    return ayar();
  }

  /// The quiet refresh of the sync: offline, or an account that may not read the setting, keeps what is there.
  Future<void> esitle() async {
    try {
      await sunucudanOku();
    } on DioException {
      // keep what we know
    }
  }
}
