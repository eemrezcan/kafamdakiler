import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../data/models/brifing.dart';
import '../../data/models/ozet.dart';
import '../../data/repositories/brifing_repository.dart';
import '../../data/repositories/esitleyici.dart';
import '../../data/repositories/ozet_repository.dart';
import '../core/hata_metni.dart';

/// The cards above Bugün's summary (K-0049): the morning briefing, closed or open, and "Hafta bitti".
class BugunKartlariViewModel extends ChangeNotifier {
  BugunKartlariViewModel({
    required this._brifingRepo,
    required this._okuyabilir,
    required this._sahip,
    this._ozetRepo,
    this._esitleyici,
    bool donusteYenile = true,
  }) : _gorulenTazeleme = _esitleyici?.tazelemeSayisi ?? 0 {
    _ozetRepo?.addListener(_haftayiOku);
    _esitleyici?.addListener(_kuyrukDegisti);
    // The app can stay in memory past midnight: the cards are read again when it comes back.
    if (donusteYenile) _donus = AppLifecycleListener(onResume: yukle);
  }

  final BrifingRepository _brifingRepo;

  /// Without it there is no "Hafta bitti" card.
  final OzetRepository? _ozetRepo;
  final Esitleyici? _esitleyici;
  int _gorulenTazeleme;

  void _kuyrukDegisti() {
    final sayi = _esitleyici!.tazelemeSayisi;
    if (sayi == _gorulenTazeleme) return;
    _gorulenTazeleme = sayi;
    yukle();
  }

  HaftaKarti? _hafta;
  HaftaKarti? get hafta => _hafta;
  final bool Function() _okuyabilir;
  final bool Function() _sahip;
  AppLifecycleListener? _donus;
  var _atildi = false;

  Brifing? _brifing;

  /// Today's briefing when there is a card to show.
  Brifing? get brifing => (_brifing?.gorunur ?? false) ? _brifing : null;

  bool _cevrimdisi = false;
  bool get cevrimdisi => _cevrimdisi;

  bool _acik = false;
  bool get acik => _acik;

  bool _mesgul = false;
  bool get mesgul => _mesgul;

  /// "Yenile" and "Bugünlük kapat" are the Sahip's.
  bool get yonetebilir => _sahip();

  String? _acmaIstegi;

  Future<void> yukle() async {
    final sonuc = _okuyabilir() ? await _brifingRepo.bugunku() : null;
    if (_atildi) return;
    _brifing = sonuc?.brifing;
    _cevrimdisi = sonuc?.cevrimdisi ?? false;
    notifyListeners();
    await _haftayiOku();
  }

  // The weekly summary is the Sahip's.
  Future<void> _haftayiOku() async {
    final kart = _sahip() ? await _ozetRepo?.kart() : null;
    if (_atildi) return;
    _hafta = kart;
    notifyListeners();
  }

  /// A tap on the morning notification: the card comes open. [istek] differs for every tap.
  void acmaIste(String? istek) {
    if (istek == null || istek == _acmaIstegi) return;
    _acmaIstegi = istek;
    _acik = true;
    notifyListeners();
    unawaited(yukle());
  }

  void acKapat() {
    _acik = !_acik;
    notifyListeners();
  }

  /// Returns a message for the person when it failed, null when it worked.
  Future<String?> bugunlukKapat() => _yaz(_brifingRepo.kapat, 'Brifing kapatılamadı');

  Future<String?> yenile() => _yaz(_brifingRepo.yenile, 'Brifing yenilenemedi');

  Future<String?> _yaz(Future<Brifing> Function() istek, String islem) async {
    if (_mesgul) return null;
    _mesgul = true;
    notifyListeners();
    try {
      _brifing = await istek();
      _cevrimdisi = false;
      return null;
    } on Object catch (e) {
      return sunucuHataMetni(e, islem: islem);
    } finally {
      _mesgul = false;
      if (!_atildi) notifyListeners();
    }
  }

  @override
  void dispose() {
    _atildi = true;
    _esitleyici?.removeListener(_kuyrukDegisti);
    _ozetRepo?.removeListener(_haftayiOku);
    _donus?.dispose();
    super.dispose();
  }
}
