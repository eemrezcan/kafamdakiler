import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../utils/aliskanlik_gunu.dart';
import '../models/ozet.dart';
import '../services/api_service.dart';
import '../services/database/app_database.dart';
import 'olcum_onbellek.dart';

/// The weekly summary on the phone (K-0049, the Sahip's). The weeks that were opened are kept and read back without a
/// connection. Listeners are told when a summary was opened, so Bugün's "Hafta bitti" card goes.
class OzetRepository extends ChangeNotifier {
  OzetRepository({required this._api, required this._db, DateTime Function()? simdi}) : _simdi = simdi ?? DateTime.now;

  final ApiService _api;
  final AppDatabase _db;
  final DateTime Function() _simdi;

  late final OlcumOnbellegi _onbellek = OlcumOnbellegi(_db, _simdi);

  static const _kartAnahtari = 'ozet/kart';
  static const _acilanAnahtari = 'ozet.acilan';

  /// The week [hafta] ("2026-W45"), or with null the latest one that is ready. Without a connection the kept copy; rethrows
  /// when there is none, and on a refusal.
  Future<OlcumCevabi<HaftalikOzet>> oku(String? hafta) async {
    final anahtar = 'ozet/${hafta ?? 'son'}';
    final cevap = await _onbellek.getir(
      _api,
      anahtar,
      hafta == null ? '/api/ozet' : '/api/ozet/$hafta',
      (json) => HaftalikOzet.fromJson(Map<String, dynamic>.from(json! as Map)),
    );
    // The latest week is kept under its own name too: the week selector asks for it by that.
    if (hafta == null && !cevap.cevrimdisi) await _onbellek.yaz('ozet/${cevap.veri.hafta}', await _onbellek.oku(anahtar));
    return cevap;
  }

  Future<String?> _acilan() async =>
      (await (_db.select(_db.ayarKayitlari)..where((t) => t.anahtar.equals(_acilanAnahtari))).getSingleOrNull())?.deger;

  /// The person looked at [ozet]. A week still running says nothing about its card. Kept on the phone too, so the card
  /// stays away when this happens without a connection; the server hears it on the next look at the card.
  Future<void> acildi(HaftalikOzet ozet) async {
    if (!ozet.hazir) return;
    final once = await _acilan();
    if (once == null || once.compareTo(ozet.hafta) < 0) {
      await _db
          .into(_db.ayarKayitlari)
          .insertOnConflictUpdate(AyarKayitlariCompanion.insert(anahtar: _acilanAnahtari, deger: ozet.hafta));
    }
    await _bildirAcildi(ozet.hafta);
    notifyListeners();
  }

  Future<void> _bildirAcildi(String hafta) async {
    try {
      await _api.olcumGonder('/api/ozet/$hafta/acildi', const {});
    } on DioException {
      // Offline: said again when the card is asked for.
    }
  }

  /// The "Hafta bitti" card, or null. Without a connection the kept one, until the Monday after its week ends.
  Future<HaftaKarti?> kart() async {
    Object? json;
    var cevrimdisi = false;
    try {
      json = await _api.olcumOku('/api/ozet/kart');
      // 204: there is no card.
      if (json is Map) {
        await _onbellek.yaz(_kartAnahtari, json);
      } else {
        await _onbellek.sil(_kartAnahtari);
      }
    } on DioException catch (e) {
      if (!baglantiYok(e)) return null;
      cevrimdisi = true;
      json = await _onbellek.oku(_kartAnahtari);
    }
    if (json is! Map) return null;
    final kart = HaftaKarti.fromJson(Map<String, dynamic>.from(json));
    // The server decides when the card goes; only the kept one needs the phone's clock.
    if (cevrimdisi && aliskanlikGunu(_simdi()).isAfter(kart.bitis.add(const Duration(days: 1)))) return null;
    if (await _acilan() == kart.hafta) {
      await _bildirAcildi(kart.hafta);
      return null;
    }
    return kart;
  }

  /// Whether the Sunday notification is on (server). Throws without a connection.
  Future<bool> bildirim() async => (await _api.olcumOku('/api/ayarlar/haftalik-ozet') as Map)['bildirim'] == true;

  Future<void> bildirimYaz(bool acik) async => _api.olcumGuncelle('/api/ayarlar/haftalik-ozet', {'bildirim': acik});
}
