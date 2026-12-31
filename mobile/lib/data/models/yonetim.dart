import 'package:json_annotation/json_annotation.dart';

part 'yonetim.g.dart';

// The Sahip's management screens (`/api/yonetim`, backend/Yonetim): the Asistan's
// permissions and the brain status.

/// `IzinDto`: one permission the Asistan can hold. [izin] is the key (`beyin.oku`).
@JsonSerializable()
class Izin {
  const Izin({required this.izin, required this.aciklama, required this.acik});

  final String izin;
  final String aciklama;
  final bool acik;

  factory Izin.fromJson(Map<String, dynamic> json) => _$IzinFromJson(json);
  Map<String, dynamic> toJson() => _$IzinToJson(this);
}

/// `BeyinDurumDto`: is the brain set up, and how many captures wait for it.
@JsonSerializable()
class YonetimBeyinDurumu {
  const YonetimBeyinDurumu({
    required this.bagli,
    this.vault,
    this.bekleyenYakalama = 0,
  });

  final bool bagli;
  final String? vault;
  final int bekleyenYakalama;

  factory YonetimBeyinDurumu.fromJson(Map<String, dynamic> json) => _$YonetimBeyinDurumuFromJson(json);
  Map<String, dynamic> toJson() => _$YonetimBeyinDurumuToJson(this);
}

/// The state of the Google link (`google`).
abstract final class GoogleDurumu {
  static const kapali = 'kapali';
  static const bagliDegil = 'bagliDegil';
  static const bagli = 'bagli';
  static const yenidenBaglan = 'yenidenBaglan';
}

/// `GoogleDurumDto` (`GET /api/google/durum`): is Google Calendar set up and connected, and when it was last synced.
/// Hand-written JSON (camelCase, like the API); [durum] is one of [GoogleDurumu].
class GoogleDurum {
  const GoogleDurum({
    required this.durum,
    this.sonEsitleme,
    this.etkinlikSayisi = 0,
  });

  final String durum;
  final DateTime? sonEsitleme;
  final int etkinlikSayisi;

  bool get bagli => durum == GoogleDurumu.bagli;

  factory GoogleDurum.fromJson(Map<String, dynamic> json) => GoogleDurum(
        durum: json['durum'] as String? ?? GoogleDurumu.kapali,
        sonEsitleme: json['sonEsitleme'] == null ? null : DateTime.parse(json['sonEsitleme'] as String),
        etkinlikSayisi: json['etkinlikSayisi'] as int? ?? 0,
      );
}

/// `EsitlemeOzeti` (`POST /api/google/esitle`): what one sync round did.
class GoogleEsitlemeOzeti {
  const GoogleEsitlemeOzeti({this.eklenen = 0, this.guncellenen = 0, this.silinen = 0, this.basarisiz = 0});

  final int eklenen;
  final int guncellenen;
  final int silinen;
  final int basarisiz;

  factory GoogleEsitlemeOzeti.fromJson(Map<String, dynamic> json) => GoogleEsitlemeOzeti(
        eklenen: json['eklenen'] as int? ?? 0,
        guncellenen: json['guncellenen'] as int? ?? 0,
        silinen: json['silinen'] as int? ?? 0,
        basarisiz: json['basarisiz'] as int? ?? 0,
      );
}

/// `GmailTaramaDto` (`/api/yonetim/gmail`): how often the mail is scanned and what the last round did. The phone keeps only
/// what the management screen shows.
class GmailTarama {
  const GmailTarama({
    required this.aralikDakika,
    this.secenekler = const [15, 30, 60, 180, 0],
    this.suruyor = false,
    this.sonTarama,
    this.gelen,
    this.onemli,
    this.uyari,
    this.okunanMail = 0,
    this.eksikler = const [],
    this.yenidenBaglanmali = false,
  });

  /// 0: the clock never starts a round.
  final int aralikDakika;
  final List<int> secenekler;
  final bool suruyor;

  /// Both are empty after a server restart, until the next round.
  final DateTime? sonTarama;
  final int? gelen;
  final int? onemli;
  final String? uyari;
  final int okunanMail;

  /// Sentences saying what must be set up before a round can read mail; empty when nothing is missing.
  final List<String> eksikler;
  final bool yenidenBaglanmali;

  factory GmailTarama.fromJson(Map<String, dynamic> json) {
    final sayilar = json['sonSayilar'] as Map<String, dynamic>?;
    return GmailTarama(
      aralikDakika: json['aralikDakika'] as int? ?? 0,
      secenekler: [for (final s in (json['secenekler'] as List?) ?? const []) s as int],
      suruyor: json['suruyor'] == true,
      sonTarama: json['sonTarama'] == null ? null : DateTime.parse(json['sonTarama'] as String),
      gelen: sayilar?['gelen'] as int?,
      onemli: sayilar?['onemli'] as int?,
      uyari: sayilar?['uyari'] as String?,
      okunanMail: json['okunanMail'] as int? ?? 0,
      eksikler: [for (final e in (json['eksikler'] as List?) ?? const []) e as String],
      yenidenBaglanmali: json['yenidenBaglanmali'] == true,
    );
  }
}
