import 'package:json_annotation/json_annotation.dart';

import 'tarih_donusturucu.dart';

part 'spor.g.dart';

/// The workout API (K-0048, `.devir/kd-spor-web.md`). Enums travel as camelCase text.
enum KasGrubu {
  gogus('Göğüs'),
  sirt('Sırt'),
  omuz('Omuz'),
  biceps('Biceps'),
  triceps('Triceps'),
  bacak('Bacak'),
  kalca('Kalça'),
  karin('Karın'),
  diger('Diğer');

  const KasGrubu(this.ad);

  final String ad;
}

/// What a set of the exercise holds: weight and reps; reps, with added weight if wanted; seconds, with weight if wanted.
enum HareketTuru {
  agirlik('Ağırlık + tekrar'),
  vucutAgirligi('Vücut ağırlığı'),
  sure('Süre');

  const HareketTuru(this.ad);

  final String ad;
}

@JsonSerializable()
class Hareket {
  const Hareket({
    required this.id,
    required this.ad,
    required this.kasGrubu,
    this.tur = HareketTuru.agirlik,
    this.tekDambil = false,
    this.artisAdimi = 2.5,
    this.not,
    this.arsivlendi = false,
  });

  final String id;
  final String ad;
  final KasGrubu kasGrubu;
  final HareketTuru tur;
  final bool tekDambil;
  final double artisAdimi;
  final String? not;
  final bool arsivlendi;

  factory Hareket.fromJson(Map<String, dynamic> json) => _$HareketFromJson(json);
  Map<String, dynamic> toJson() => _$HareketToJson(this);
}

/// Body of `POST` and `PUT /api/spor/hareketler`.
@JsonSerializable()
class HareketYaz {
  const HareketYaz({
    this.id,
    required this.ad,
    required this.kasGrubu,
    this.tur = HareketTuru.agirlik,
    this.tekDambil = false,
    this.artisAdimi = 2.5,
    this.not,
    this.arsivlendi = false,
  });

  final String? id;
  final String ad;
  final KasGrubu kasGrubu;
  final HareketTuru tur;
  final bool tekDambil;
  final double artisAdimi;
  final String? not;
  final bool arsivlendi;

  factory HareketYaz.fromJson(Map<String, dynamic> json) => _$HareketYazFromJson(json);
  Map<String, dynamic> toJson() => _$HareketYazToJson(this);
}

/// One exercise of a planned day. For a timed exercise the reps targets are seconds.
@JsonSerializable()
class GunHareketi {
  const GunHareketi({
    this.id,
    required this.hareketId,
    this.hareketAdi = '',
    this.tur = HareketTuru.agirlik,
    this.hareketArsivlendi = false,
    required this.setSayisi,
    required this.tekrarAlt,
    required this.tekrarUst,
    this.isinmaSayisi = 0,
  });

  final String? id;
  final String hareketId;
  final String hareketAdi;
  final HareketTuru tur;
  final bool hareketArsivlendi;
  final int setSayisi;
  final int tekrarAlt;
  final int tekrarUst;
  final int isinmaSayisi;

  factory GunHareketi.fromJson(Map<String, dynamic> json) => _$GunHareketiFromJson(json);
  Map<String, dynamic> toJson() => _$GunHareketiToJson(this);
}

/// A planned day ("Push 1"); the days take turns in `sira` order.
@JsonSerializable()
class AntrenmanGunu {
  const AntrenmanGunu({
    required this.id,
    required this.ad,
    this.sira = 0,
    this.arsivlendi = false,
    this.kullanildi = false,
    this.hareketler = const [],
  });

  final String id;
  final String ad;
  final int sira;
  final bool arsivlendi;
  final bool kullanildi;
  final List<GunHareketi> hareketler;

  factory AntrenmanGunu.fromJson(Map<String, dynamic> json) => _$AntrenmanGunuFromJson(json);
  Map<String, dynamic> toJson() => _$AntrenmanGunuToJson(this);
}

/// A set of "geçen sefer" or of the history.
@JsonSerializable()
class GecenSet {
  const GecenSet({this.isinma = false, this.kilo, this.tekrar, this.saniye});

  final bool isinma;
  final double? kilo;
  final int? tekrar;
  final int? saniye;

  factory GecenSet.fromJson(Map<String, dynamic> json) => _$GecenSetFromJson(json);
  Map<String, dynamic> toJson() => _$GecenSetToJson(this);
}

@JsonSerializable()
class GecenSefer {
  const GecenSefer({required this.antrenmanId, required this.gun, this.setler = const []});

  final String antrenmanId;
  @TarihDonusturucu()
  final DateTime gun;
  final List<GecenSet> setler;

  factory GecenSefer.fromJson(Map<String, dynamic> json) => _$GecenSeferFromJson(json);
  Map<String, dynamic> toJson() => _$GecenSeferToJson(this);
}

/// "62,5 kg dene": a weight to try, above (`artir`) or below the last one.
@JsonSerializable()
class Oneri {
  const Oneri({required this.kilo, required this.artir});

  final double kilo;
  final bool artir;

  factory Oneri.fromJson(Map<String, dynamic> json) => _$OneriFromJson(json);
  Map<String, dynamic> toJson() => _$OneriToJson(this);
}

/// One set of a workout on the phone. It was done only when it is confirmed: a prefilled set counts nowhere and is not sent.
@JsonSerializable()
class AntrenmanSeti {
  AntrenmanSeti({
    required this.id,
    this.sira = 0,
    this.isinma = false,
    this.kilo,
    this.tekrar,
    this.saniye,
    this.onaylandi = false,
    this.onayAni,
    this.sunucuda = false,
  });

  final String id;
  int sira;
  bool isinma;
  double? kilo;
  int? tekrar;
  int? saniye;
  bool onaylandi;
  DateTime? onayAni;

  /// The set came from the server, so a deletion has to reach it. The API does not send this.
  bool sunucuda;

  factory AntrenmanSeti.fromJson(Map<String, dynamic> json) => _$AntrenmanSetiFromJson(json);
  Map<String, dynamic> toJson() => _$AntrenmanSetiToJson(this);
}

@JsonSerializable()
class AntrenmanHareketi {
  AntrenmanHareketi({
    required this.id,
    required this.hareketId,
    required this.ad,
    this.kasGrubu = KasGrubu.diger,
    this.tur = HareketTuru.agirlik,
    this.tekDambil = false,
    this.artisAdimi = 2.5,
    this.not,
    this.sira = 0,
    this.hedefSet,
    this.tekrarAlt,
    this.tekrarUst,
    this.atlandi = false,
    this.gecenSefer,
    this.oneri,
    List<AntrenmanSeti>? setler,
  }) : setler = setler ?? [];

  final String id;
  String hareketId;
  String ad;
  KasGrubu kasGrubu;
  HareketTuru tur;
  bool tekDambil;
  double artisAdimi;
  String? not;
  int sira;
  int? hedefSet;
  int? tekrarAlt;
  int? tekrarUst;
  bool atlandi;
  GecenSefer? gecenSefer;
  Oneri? oneri;
  List<AntrenmanSeti> setler;

  factory AntrenmanHareketi.fromJson(Map<String, dynamic> json) => _$AntrenmanHareketiFromJson(json);
  Map<String, dynamic> toJson() => _$AntrenmanHareketiToJson(this);
}

/// `AntrenmanDto`, and the document the phone edits: the same shape plus what only the phone needs.
@JsonSerializable()
class Antrenman {
  Antrenman({
    required this.id,
    required this.gun,
    this.gunId,
    this.gunAdi,
    this.baslangic,
    this.bitis,
    this.bitti = false,
    this.not,
    List<AntrenmanHareketi>? hareketler,
    this.ayna = false,
    this.sunucudan = false,
    this.degisti = false,
    this.gunuGuncelle = false,
    this.bitirildi = false,
  }) : hareketler = hareketler ?? [];

  final String id;
  @TarihDonusturucu()
  DateTime gun;
  String? gunId;
  String? gunAdi;
  DateTime? baslangic;
  DateTime? bitis;
  bool bitti;
  String? not;
  List<AntrenmanHareketi> hareketler;

  /// The open workout is mirrored to the server set by set (a workout of today; a past one is only sent when finished).
  bool ayna;

  /// The document was taken from the server (opened on the web, or an old workout).
  bool sunucudan;

  /// Changed on this phone: the phone's copy wins over the server's.
  bool degisti;

  /// Finished with "Günü de güncelle"; kept to write the finishing request again after a correction.
  bool gunuGuncelle;

  /// Finished on this phone: until the server has it, a correction writes the finishing request again.
  bool bitirildi;

  factory Antrenman.fromJson(Map<String, dynamic> json) => _$AntrenmanFromJson(json);
  Map<String, dynamic> toJson() => _$AntrenmanToJson(this);
}

/// A workout in a list.
@JsonSerializable()
class AntrenmanOzeti {
  const AntrenmanOzeti({
    required this.id,
    required this.gun,
    this.gunAdi,
    this.baslangic,
    this.bitis,
    this.bitti = true,
    this.hareketSayisi = 0,
    this.setSayisi = 0,
    this.hacim = 0,
  });

  final String id;
  @TarihDonusturucu()
  final DateTime gun;
  final String? gunAdi;
  final DateTime? baslangic;
  final DateTime? bitis;
  final bool bitti;
  final int hareketSayisi;
  final int setSayisi;
  final double hacim;

  factory AntrenmanOzeti.fromJson(Map<String, dynamic> json) => _$AntrenmanOzetiFromJson(json);
  Map<String, dynamic> toJson() => _$AntrenmanOzetiToJson(this);
}

/// `GET /api/spor/durum`.
@JsonSerializable()
class SporDurumu {
  const SporDurumu({this.acik, this.siradakiGunId, this.son, this.buHafta = 0});

  final AntrenmanOzeti? acik;
  final String? siradakiGunId;
  final AntrenmanOzeti? son;
  final int buHafta;

  factory SporDurumu.fromJson(Map<String, dynamic> json) => _$SporDurumuFromJson(json);
  Map<String, dynamic> toJson() => _$SporDurumuToJson(this);
}

@JsonSerializable()
class HareketGecmisi {
  const HareketGecmisi({required this.antrenmanId, required this.gun, this.gunAdi, this.setler = const []});

  final String antrenmanId;
  @TarihDonusturucu()
  final DateTime gun;
  final String? gunAdi;
  final List<GecenSet> setler;

  factory HareketGecmisi.fromJson(Map<String, dynamic> json) => _$HareketGecmisiFromJson(json);
  Map<String, dynamic> toJson() => _$HareketGecmisiToJson(this);
}

/// One bar of the workout chart: a week or a month.
@JsonSerializable()
class SporDilimi {
  const SporDilimi({required this.baslangic, required this.bitis, this.antrenmanSayisi = 0, this.setSayisi = 0, this.hacim = 0, this.enAgir});

  @TarihDonusturucu()
  final DateTime baslangic;
  @TarihDonusturucu()
  final DateTime bitis;
  final int antrenmanSayisi;
  final int setSayisi;
  final double hacim;
  final double? enAgir;

  factory SporDilimi.fromJson(Map<String, dynamic> json) => _$SporDilimiFromJson(json);
  Map<String, dynamic> toJson() => _$SporDilimiToJson(this);
}

@JsonSerializable()
class KasGrubuSetleri {
  const KasGrubuSetleri({required this.kasGrubu, this.haftalikOrtalama = 0, this.buHafta = 0});

  final KasGrubu kasGrubu;
  final double haftalikOrtalama;
  final int buHafta;

  factory KasGrubuSetleri.fromJson(Map<String, dynamic> json) => _$KasGrubuSetleriFromJson(json);
  Map<String, dynamic> toJson() => _$KasGrubuSetleriToJson(this);
}

/// `GET /api/spor/grafik`.
@JsonSerializable()
class SporGrafik {
  const SporGrafik({
    required this.aralik,
    required this.baslangic,
    required this.bitis,
    this.adim = 'hafta',
    this.antrenmanSayisi = 0,
    this.setSayisi = 0,
    this.hacim = 0,
    this.enAgir,
    this.noktalar = const [],
    this.kasGruplari = const [],
  });

  final String aralik;
  @TarihDonusturucu()
  final DateTime baslangic;
  @TarihDonusturucu()
  final DateTime bitis;
  final String adim;
  final int antrenmanSayisi;
  final int setSayisi;
  final double hacim;
  final double? enAgir;
  final List<SporDilimi> noktalar;
  final List<KasGrubuSetleri> kasGruplari;

  factory SporGrafik.fromJson(Map<String, dynamic> json) => _$SporGrafikFromJson(json);
  Map<String, dynamic> toJson() => _$SporGrafikToJson(this);
}
