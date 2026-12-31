import 'package:wakelock_plus/wakelock_plus.dart';

/// Keeps the screen on while a workout is open (K-0048).
abstract class EkranTutucu {
  Future<void> tut(bool acik);
}

class WakelockTutucu implements EkranTutucu {
  const WakelockTutucu();

  @override
  Future<void> tut(bool acik) async {
    try {
      await WakelockPlus.toggle(enable: acik);
    } catch (_) {
      // A phone that refuses only loses the comfort.
    }
  }
}
