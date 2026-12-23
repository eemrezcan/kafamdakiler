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
    this.gmail = 'kapali',
    this.gmailSonTarama,
    this.gmailIslenen = 0,
  });

  final String durum;
  final DateTime? sonEsitleme;
  final int etkinlikSayisi;

  /// `kapali` (off on the server, or not connected), `izinYok` (connect again with the Gmail permission) or `acik`.
  final String gmail;
  final DateTime? gmailSonTarama;
  final int gmailIslenen;

  bool get bagli => durum == GoogleDurumu.bagli;

  factory GoogleDurum.fromJson(Map<String, dynamic> json) => GoogleDurum(
        durum: json['durum'] as String? ?? GoogleDurumu.kapali,
        sonEsitleme: json['sonEsitleme'] == null ? null : DateTime.parse(json['sonEsitleme'] as String),
        etkinlikSayisi: json['etkinlikSayisi'] as int? ?? 0,
        gmail: json['gmail'] as String? ?? 'kapali',
        gmailSonTarama: json['gmailSonTarama'] == null ? null : DateTime.parse(json['gmailSonTarama'] as String),
        gmailIslenen: json['gmailIslenen'] as int? ?? 0,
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
