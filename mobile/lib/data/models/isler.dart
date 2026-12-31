import 'package:json_annotation/json_annotation.dart';

import 'tarih_donusturucu.dart';

part 'isler.g.dart';

// `GET /api/isler` and the hidden projects (K-0046). The server orders the projects and their tasks; the phone does not sort.

/// Whether a task is on today's list, by the rule of Bugün.
enum BugundeHali {
  /// Not there: "Bugüne al".
  yok,

  /// On it with an open to-do of today: "Bugünde", pressed again to take it off.
  yapilacak,

  /// There only because its day came: nothing to press.
  vakti,
}

@JsonSerializable()
@NullableTarihDonusturucu()
class IslerGorev {
  const IslerGorev({
    required this.kimlik,
    required this.baslik,
    this.durum = 'aktif',
    this.oncelik,
    this.bitis,
    this.gecikmeGun,
    this.sonrakiAdim,
    this.beklemeKosulu,
    this.bekledigi = const [],
    this.bugunde = BugundeHali.yok,
  });

  /// The prefix of a task added on the phone that has not been sent yet.
  static const yerelOnek = 'yerel:';

  final String kimlik;
  final String baslik;

  /// The brain's word: `gelen`, `aktif`, `bekliyor`, `engelli`, `bitti`.
  final String durum;

  /// `yuksek`, `normal`, `dusuk` or null.
  final String? oncelik;
  final DateTime? bitis;
  final int? gecikmeGun;
  final String? sonrakiAdim;
  final String? beklemeKosulu;

  /// The titles of the tasks that must end first.
  final List<String> bekledigi;
  final BugundeHali bugunde;

  bool get yerel => kimlik.startsWith(yerelOnek);

  IslerGorev bugundeOlarak(BugundeHali hal) => IslerGorev(
        kimlik: kimlik,
        baslik: baslik,
        durum: durum,
        oncelik: oncelik,
        bitis: bitis,
        gecikmeGun: gecikmeGun,
        sonrakiAdim: sonrakiAdim,
        beklemeKosulu: beklemeKosulu,
        bekledigi: bekledigi,
        bugunde: hal,
      );

  factory IslerGorev.fromJson(Map<String, dynamic> json) => _$IslerGorevFromJson(json);
  Map<String, dynamic> toJson() => _$IslerGorevToJson(this);
}

/// What "Görev ekle" collects for a new task.
class YeniGorev {
  const YeniGorev({required this.baslik, this.bitis, this.sonrakiAdim, this.bugunAl = false, this.yuksek = false});

  final String baslik;
  final DateTime? bitis;
  final String? sonrakiAdim;

  /// It also goes on today's list.
  final bool bugunAl;
  final bool yuksek;
}

@JsonSerializable(explicitToJson: true)
class IslerProje {
  const IslerProje({
    this.kimlik,
    required this.ad,
    this.acikSayisi = 0,
    this.gecikenSayisi = 0,
    this.acik = const [],
    this.bekleyen = const [],
    this.yapilan = const [],
  });

  /// Null for "Diğer" (tasks without a project): no new task and no hiding there.
  final String? kimlik;
  final String ad;

  /// Waiting tasks count too.
  final int acikSayisi;
  final int gecikenSayisi;
  final List<IslerGorev> acik;
  final List<IslerGorev> bekleyen;
  final List<IslerGorev> yapilan;

  /// The key of the project in the open state and in widget keys; no project id has an underscore.
  String get anahtar => kimlik ?? '_diger';

  Iterable<IslerGorev> get gorevler => [...acik, ...bekleyen, ...yapilan];

  factory IslerProje.fromJson(Map<String, dynamic> json) => _$IslerProjeFromJson(json);
  Map<String, dynamic> toJson() => _$IslerProjeToJson(this);
}

@JsonSerializable(explicitToJson: true)
@TarihDonusturucu()
class Isler {
  const Isler({required this.tarih, this.projeler = const []});

  /// The day `bugunde` and `gecikmeGun` were worked out for.
  final DateTime tarih;
  final List<IslerProje> projeler;

  factory Isler.fromJson(Map<String, dynamic> json) => _$IslerFromJson(json);
  Map<String, dynamic> toJson() => _$IslerToJson(this);
}

/// One row of `GET /api/isler/gizlenenler`.
@JsonSerializable()
class GizliProje {
  const GizliProje({required this.kimlik, required this.ad});

  final String kimlik;
  final String ad;

  factory GizliProje.fromJson(Map<String, dynamic> json) => _$GizliProjeFromJson(json);
  Map<String, dynamic> toJson() => _$GizliProjeToJson(this);
}
