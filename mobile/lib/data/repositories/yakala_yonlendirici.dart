import 'package:flutter/foundation.dart';

import '../models/yakala_girdisi.dart';

/// Holds the one incoming share (or shortcut request) that waits for the app to
/// be ready. A newer one replaces the older.
class BekleyenYakala extends ChangeNotifier {
  YakalaGirdisi? _bekleyen;
  YakalaGirdisi? get bekleyen => _bekleyen;

  void bekle(YakalaGirdisi girdi) {
    _bekleyen = girdi;
    notifyListeners();
  }

  /// Takes the waiting item (it is gone afterwards).
  YakalaGirdisi? tuket() {
    final girdi = _bekleyen;
    _bekleyen = null;
    return girdi;
  }
}

/// Opens the Yakala tab for the waiting request once that is possible: while signed out, or with the router still on the
/// login screen, it keeps waiting.
class YakalaYonlendirici {
  YakalaYonlendirici({
    required this.bekleyen,
    required this._degisim,
    required this.girisYapildi,
    required this.hazir,
    required this.ac,
  }) {
    _degisim.addListener(degerlendir);
  }

  final BekleyenYakala bekleyen;
  final Listenable _degisim;
  final bool Function() girisYapildi;

  /// False while the router is still on the login screen.
  final bool Function() hazir;
  final void Function(YakalaGirdisi girdi) ac;

  void degerlendir() {
    if (bekleyen.bekleyen == null) return;
    if (!girisYapildi() || !hazir()) return;
    ac(bekleyen.tuket()!);
  }

  void durdur() => _degisim.removeListener(degerlendir);
}
