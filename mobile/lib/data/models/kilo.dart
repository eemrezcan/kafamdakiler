import 'package:json_annotation/json_annotation.dart';

import 'tarih_donusturucu.dart';

part 'kilo.g.dart';

/// The weight API (K-0048). One measurement a day.
@JsonSerializable()
class KiloOlcumu {
  const KiloOlcumu({required this.id, required this.gun, required this.kg});

  final String id;
  @TarihDonusturucu()
  final DateTime gun;
  final double kg;

  factory KiloOlcumu.fromJson(Map<String, dynamic> json) => _$KiloOlcumuFromJson(json);
  Map<String, dynamic> toJson() => _$KiloOlcumuToJson(this);
}

@JsonSerializable()
class KiloHaftasi {
  const KiloHaftasi({required this.baslangic, required this.bitis, this.olcumSayisi = 0, this.ortalama});

  @TarihDonusturucu()
  final DateTime baslangic;
  @TarihDonusturucu()
  final DateTime bitis;
  final int olcumSayisi;
  final double? ortalama;

  factory KiloHaftasi.fromJson(Map<String, dynamic> json) => _$KiloHaftasiFromJson(json);
  Map<String, dynamic> toJson() => _$KiloHaftasiToJson(this);
}

/// `GET /api/kilo/egilim`: the last four weeks and the seven-day average.
@JsonSerializable()
class KiloEgilimi {
  const KiloEgilimi({this.yeterli = false, this.ortalama, this.fark, this.guncelOrtalama, this.haftalikHiz, this.haftalar = const []});

  final bool yeterli;
  final double? ortalama;
  final double? fark;
  final double? guncelOrtalama;
  final double? haftalikHiz;
  final List<KiloHaftasi> haftalar;

  factory KiloEgilimi.fromJson(Map<String, dynamic> json) => _$KiloEgilimiFromJson(json);
  Map<String, dynamic> toJson() => _$KiloEgilimiToJson(this);
}

/// One point of the weight chart: `ortalama` is the line, `kg` the single weighing behind it. Both empty: a gap.
@JsonSerializable()
class KiloNoktasi {
  const KiloNoktasi({required this.tarih, required this.bitis, this.kg, this.ortalama, this.olcumSayisi = 0});

  @TarihDonusturucu()
  final DateTime tarih;
  @TarihDonusturucu()
  final DateTime bitis;
  final double? kg;
  final double? ortalama;
  final int olcumSayisi;

  factory KiloNoktasi.fromJson(Map<String, dynamic> json) => _$KiloNoktasiFromJson(json);
  Map<String, dynamic> toJson() => _$KiloNoktasiToJson(this);
}

/// `GET /api/kilo/grafik`.
@JsonSerializable()
class KiloGrafik {
  const KiloGrafik({
    required this.aralik,
    required this.baslangic,
    required this.bitis,
    this.adim = 'olcum',
    this.olcumSayisi = 0,
    this.ilk,
    this.son,
    this.fark,
    this.enDusuk,
    this.enYuksek,
    this.hedefKg,
    this.noktalar = const [],
  });

  final String aralik;
  @TarihDonusturucu()
  final DateTime baslangic;
  @TarihDonusturucu()
  final DateTime bitis;
  final String adim;
  final int olcumSayisi;
  final double? ilk;
  final double? son;
  final double? fark;
  final double? enDusuk;
  final double? enYuksek;
  final double? hedefKg;
  final List<KiloNoktasi> noktalar;

  factory KiloGrafik.fromJson(Map<String, dynamic> json) => _$KiloGrafikFromJson(json);
  Map<String, dynamic> toJson() => _$KiloGrafikToJson(this);
}
