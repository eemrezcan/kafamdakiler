// The morning briefing (K2.7): only its notification is left on the phone.

/// The phone's own briefing setting: whether the notification is on and at what hour (Istanbul time).
class BrifingAyari {
  const BrifingAyari({this.acik = true, this.saat = 6, this.dakika = 30});

  static const varsayilan = BrifingAyari();

  final bool acik;
  final int saat;
  final int dakika;

  /// "06:30".
  String get saatMetni => '${saat.toString().padLeft(2, '0')}:${dakika.toString().padLeft(2, '0')}';

  /// How it is stored: "06:30", or "kapali".
  String get depolama => acik ? saatMetni : kapali;

  static const kapali = 'kapali';

  /// Reads the stored text; a missing or unusable value is the default (06:30, on).
  static BrifingAyari oku(String? metin) {
    if (metin == null) return varsayilan;
    if (metin == kapali) return const BrifingAyari(acik: false);
    final parcalar = metin.split(':');
    final s = parcalar.length == 2 ? int.tryParse(parcalar[0]) : null;
    final d = parcalar.length == 2 ? int.tryParse(parcalar[1]) : null;
    if (s == null || d == null || s < 0 || s > 23 || d < 0 || d > 59) return varsayilan;
    return BrifingAyari(saat: s, dakika: d);
  }
}
