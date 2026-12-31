import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../data/models/gun_gorunum.dart';
import '../../data/models/ozet.dart';
import '../../data/repositories/esitleyici.dart';
import '../../data/repositories/gun_repository.dart';
import '../../data/repositories/ozet_repository.dart';
import '../../data/services/database/app_database.dart';
import '../../utils/aliskanlik_gunu.dart';
import '../core/hata_metni.dart';

/// The weekly summary screen: one week at a time.
class OzetViewModel extends ChangeNotifier {
  OzetViewModel({required this._repo, required this._gun, required this._esitleyici, this._hafta})
      : _gorulenGonderim = _esitleyici.gonderimSayisi {
    _esitleyici.addListener(_kuyrukDegisti);
  }

  final OzetRepository _repo;
  final GunRepository _gun;
  final Esitleyici _esitleyici;
  int _gorulenGonderim;

  /// The week asked for; null: the latest ready one.
  String? _hafta;
  var _tur = 0;
  var _atildi = false;

  HaftalikOzet? _ozet;
  HaftalikOzet? get ozet => _ozet;

  bool _cevrimdisi = false;
  bool get cevrimdisi => _cevrimdisi;

  DateTime? _okunma;
  DateTime? get okunma => _okunma;

  /// Why nothing can be shown.
  String? _hata;
  String? get hata => _hata;

  /// To-dos whose "Bugüne al" still waits to be sent.
  Set<String> _alinan = {};
  bool alindiMi(String id) => _alinan.contains(id);

  DateTime get bugun => aliskanlikGunu(_gun.simdi);

  Future<void> yukle() async {
    final mesaj = await _oku(_hafta);
    if (mesaj == null || _atildi) return;
    // A week already on the screen stays; only an empty screen shows the reason.
    if (_ozet == null) _hata = mesaj;
    notifyListeners();
  }

  /// The week selector. Returns why the week cannot be shown; the screen then stays on the one it has.
  Future<String?> git(String hafta) async {
    final mesaj = await _oku(hafta);
    if (mesaj == null) _hafta = hafta;
    return mesaj;
  }

  Future<String?> _oku(String? hafta) async {
    final tur = ++_tur;
    try {
      final cevap = await _repo.oku(hafta);
      if (tur != _tur || _atildi) return null;
      _ozet = cevap.veri;
      _cevrimdisi = cevap.cevrimdisi;
      _okunma = cevap.okunma;
      _hata = null;
      await _bekleyenleriOku();
      if (!_atildi) notifyListeners();
      await _repo.acildi(cevap.veri);
      return null;
    } on DioException catch (e) {
      return baglantiYok(e) ? 'Bu hafta telefonda kayıtlı değil; internet gelince açılır.' : hataMetni(e, islem: 'Özet okunamadı');
    }
  }

  static bool baglantiYok(DioException e) => e.response == null;

  Future<void> _bekleyenleriOku() async => _alinan = {
        for (final b in await _esitleyici.bekleyenler())
          if (b.tur == BekleyenTur.gunDundenAl) b.hedefId,
      };

  /// "Bugüne al": the to-do moves to today through the same queue as yesterday's leftovers. A second press does nothing.
  Future<void> bugunAl(HaftaIsi i) async {
    if (!_alinan.add(i.id)) return;
    notifyListeners();
    await _gun.bugunAl(bugun, DundenKalan(maddeId: i.id, baslik: i.baslik));
    unawaited(_esitleyici.gonder());
  }

  void _kuyrukDegisti() {
    if (_esitleyici.gonderimSayisi != _gorulenGonderim) {
      _gorulenGonderim = _esitleyici.gonderimSayisi;
      unawaited(yukle());
      return;
    }
    unawaited(_bekleyenleriOku().then((_) {
      if (!_atildi) notifyListeners();
    }));
  }

  @override
  void dispose() {
    _atildi = true;
    _esitleyici.removeListener(_kuyrukDegisti);
    super.dispose();
  }
}
