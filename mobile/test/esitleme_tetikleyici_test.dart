import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kafamdakiler/data/services/esitleme_tetikleyici.dart';

void main() {
  late StreamController<List<ConnectivityResult>> baglanti;
  late EsitlemeTetikleyici tetikleyici;
  final olanlar = <String>[];

  setUp(() {
    olanlar.clear();
    baglanti = StreamController();
    tetikleyici = EsitlemeTetikleyici(
      gonder: () async => olanlar.add('gonder'),
      donus: () => olanlar.add('donus'),
      baglanti: baglanti.stream,
    );
  });

  tearDown(() => baglanti.close());

  testWidgets('screens are told to read again after a lost connection returns, not at the start', (tester) async {
    tetikleyici.baslat();
    baglanti.add([ConnectivityResult.wifi]);
    await tester.pump();
    expect(olanlar, ['gonder', 'gonder']);

    olanlar.clear();
    baglanti.add([ConnectivityResult.none]);
    await tester.pump();
    expect(olanlar, isEmpty);
    baglanti.add([ConnectivityResult.mobile]);
    await tester.pump();
    expect(olanlar, ['gonder', 'donus']);
    tetikleyici.durdur();
  });

  testWidgets('and when the app comes back to the front', (tester) async {
    tetikleyici.baslat();
    olanlar.clear();
    tetikleyici.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await tester.pump();
    expect(olanlar, ['gonder', 'donus']);
    tetikleyici.durdur();
  });
}
