import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../data/repositories/bildirim_repository.dart';
import '../../data/repositories/esitleyici.dart';
import '../../data/repositories/eylem_repository.dart';

/// The number on the bell in the top bar of the tabs: notifications not read yet (`GET /api/bildirimler/sayi`) and, for
/// a user who may see them, the suggestions that wait (K-0044/m02).
///
/// Read when the shell opens, again when a queued write reached the server, when a read mark or a decision is made and on
/// [yukle]. Without an answer (offline, an older server) the last number stays and, before any, the bell has no badge.
class BildirimSayisiViewModel extends ChangeNotifier {
  BildirimSayisiViewModel({required this._repo, required this._esitleyici, this._eylemler, this._onerileriSay})
      : _gorulenGonderim = _esitleyici.gonderimSayisi {
    _esitleyici.addListener(_kuyrukDegisti);
    _repo.addListener(yukle);
    _eylemler?.addListener(yukle);
  }

  final BildirimRepository _repo;
  final Esitleyici _esitleyici;
  final EylemRepository? _eylemler;

  /// The `eylem.oku` permission.
  final bool Function()? _onerileriSay;
  int _gorulenGonderim;
  bool _kapandi = false;

  int _okunmamis = 0;
  int get okunmamis => _okunmamis;

  int _oneri = 0;
  int get oneri => _oneri;

  /// What the badge shows; zero means no badge.
  int get toplam => _okunmamis + _oneri;

  Future<void> yukle() async {
    final once = (_okunmamis, _oneri);
    try {
      _okunmamis = await _repo.okunmamisSayi();
    } on DioException {
      // Offline or not served yet: the bell keeps what it showed.
    }
    final eylemler = _eylemler;
    if (eylemler != null && (_onerileriSay?.call() ?? true)) {
      try {
        _oneri = await eylemler.bekleyenSayisi();
      } on DioException {
        // The same: the last number stays.
      }
    } else {
      _oneri = 0;
    }
    if (!_kapandi && (_okunmamis, _oneri) != once) notifyListeners();
  }

  void _kuyrukDegisti() {
    if (_esitleyici.gonderimSayisi == _gorulenGonderim) return;
    _gorulenGonderim = _esitleyici.gonderimSayisi;
    yukle();
  }

  @override
  void dispose() {
    _kapandi = true;
    _esitleyici.removeListener(_kuyrukDegisti);
    _repo.removeListener(yukle);
    _eylemler?.removeListener(yukle);
    super.dispose();
  }
}
