// The morning briefing (K2.7, K-0049): the card on top of Bugün and the phone's notification about it.

/// Whether the briefing is made and when (the server's setting, shared with the web), and whether this phone announces it.
class BrifingAyari {
  const BrifingAyari({this.acik = true, this.saat = 6, this.dakika = 30, this.bildirim = true});

  static const varsayilan = BrifingAyari();

  /// The briefing is prepared (server).
  final bool acik;

  /// Its hour, Istanbul time (server).
  final int saat;
  final int dakika;

  /// This phone shows a morning notification.
  final bool bildirim;

  /// "06:30".
  String get saatMetni => '${saat.toString().padLeft(2, '0')}:${dakika.toString().padLeft(2, '0')}';

  /// How the server's part is kept on the phone: "06:30", or "kapali 06:30".
  String get depolama => acik ? saatMetni : '$kapali $saatMetni';

  static const kapali = 'kapali';

  /// Reads the kept text; a missing or unusable value is the default (06:30, on).
  static BrifingAyari oku(String? metin, {bool bildirim = true}) {
    final acik = !(metin ?? '').startsWith(kapali);
    final parcalar = (metin ?? '').split(' ').last.split(':');
    final s = parcalar.length == 2 ? int.tryParse(parcalar[0]) : null;
    final d = parcalar.length == 2 ? int.tryParse(parcalar[1]) : null;
    if (s == null || d == null || s < 0 || s > 23 || d < 0 || d > 59) return BrifingAyari(acik: acik, bildirim: bildirim);
    return BrifingAyari(acik: acik, saat: s, dakika: d, bildirim: bildirim);
  }
}

/// One card of the briefing (`BrifingKartDto`); a row of the card on Bugün.
class BrifingSatiri {
  const BrifingSatiri({required this.tur, required this.baslik, required this.metin, this.bagliKimlikler = const []});

  /// `plan`, `kalan`, `hatirlatici`, `onay`, `takvim`, `kapasite` or `bos`; a kind this version does not know gets no action.
  final String tur;
  final String baslik;
  final String metin;
  final List<String> bagliKimlikler;

  factory BrifingSatiri.fromJson(Map<String, dynamic> json) => BrifingSatiri(
        tur: json['tur'] as String? ?? '',
        baslik: json['baslik'] as String? ?? '',
        metin: json['metin'] as String? ?? '',
        bagliKimlikler: [for (final k in (json['bagliKimlikler'] as List?) ?? const []) k as String],
      );
}

/// `BrifingDto`: today's briefing.
class Brifing {
  const Brifing({required this.gun, required this.uretimAni, this.kartlar = const [], this.kalanYenileme = 0, this.cumle, this.kapali = false});

  /// "2026-11-10".
  final String gun;
  final DateTime uretimAni;
  final List<BrifingSatiri> kartlar;
  final int kalanYenileme;

  /// The sentence of the closed card; null: there is nothing to say.
  final String? cumle;

  /// Closed for today (on the web or on a phone).
  final bool kapali;

  bool get gorunur => !kapali && cumle != null;

  /// The rows of the open card: everything but the "empty day" card.
  List<BrifingSatiri> get satirlar => [for (final k in kartlar) if (k.tur != 'bos') k];

  factory Brifing.fromJson(Map<String, dynamic> json) => Brifing(
        gun: json['gun'] as String,
        uretimAni: DateTime.parse(json['uretimAni'] as String),
        kartlar: [for (final k in (json['kartlar'] as List?) ?? const []) BrifingSatiri.fromJson(k as Map<String, dynamic>)],
        kalanYenileme: json['kalanYenileme'] as int? ?? 0,
        cumle: json['cumle'] as String?,
        kapali: json['kapali'] == true,
      );
}
