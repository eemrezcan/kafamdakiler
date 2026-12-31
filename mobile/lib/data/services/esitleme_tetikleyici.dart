import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/widgets.dart';

/// Runs [gonder] when connectivity comes back and when the app returns to the
/// foreground (and once at start). After the last two [donus] is called: what the
/// screens show may be old by then.
class EsitlemeTetikleyici with WidgetsBindingObserver {
  EsitlemeTetikleyici({required this.gonder, this.donus, Stream<List<ConnectivityResult>>? baglanti})
      : _baglanti = baglanti ?? Connectivity().onConnectivityChanged;

  final Future<void> Function() gonder;
  final void Function()? donus;
  bool _koptu = false;
  bool _durdu = false;
  final Stream<List<ConnectivityResult>> _baglanti;
  StreamSubscription<List<ConnectivityResult>>? _abonelik;

  void baslat() {
    WidgetsBinding.instance.addObserver(this);
    _abonelik = _baglanti.listen((sonuclar) {
      if (sonuclar.every((s) => s == ConnectivityResult.none)) {
        _koptu = true;
      } else if (_koptu) {
        _koptu = false;
        _gonderVeDon();
      } else {
        gonder();
      }
    });
    gonder();
  }

  Future<void> _gonderVeDon() async {
    try {
      await gonder();
    } finally {
      if (!_durdu) donus?.call();
    }
  }

  void durdur() {
    _durdu = true;
    WidgetsBinding.instance.removeObserver(this);
    _abonelik?.cancel();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _gonderVeDon();
  }
}
