import 'package:json_annotation/json_annotation.dart';

part 'yakalama.g.dart';

/// Server-side state of a capture (`YakalamaDurumu`, camelCase on the wire).
enum YakalamaDurumu {
  @JsonValue('bekliyor')
  bekliyor,
  @JsonValue('beyneGitti')
  beyneGitti,
  @JsonValue('islendi')
  islendi,
}

/// Where Claude's reading of a capture stands (`YakalamaOkumasi`, K-0047).
enum YakalamaOkumasi {
  @JsonValue('bekliyor')
  bekliyor,
  @JsonValue('okundu')
  okundu,

  /// "Claude baksın" was switched off: nothing of it goes to Claude.
  @JsonValue('kapali')
  kapali,
  @JsonValue('okunamadi')
  okunamadi,
}

/// `YakalamaDto`: a capture as the server stores it.
@JsonSerializable()
class Yakalama {
  const Yakalama({
    required this.id,
    this.metin,
    this.fotografId,
    this.fotografUrl,
    this.hedef,
    required this.durum,
    required this.yakalandiAt,
    required this.olusturulma,
    this.claudeBaksin,
    this.okuma,
    this.islendiAt,
  });

  final String id;
  final String? metin;
  final String? fotografId;
  final String? fotografUrl;
  final String? hedef;
  final YakalamaDurumu durum;
  final DateTime yakalandiAt;
  final DateTime olusturulma;

  /// "Claude baksın" (K-0047/m03). Null in a copy cached by an older version: the phone then does not know.
  final bool? claudeBaksin;

  /// Null in a copy cached by an older version (no status word is shown for it).
  @JsonKey(unknownEnumValue: JsonKey.nullForUndefinedEnumValue)
  final YakalamaOkumasi? okuma;

  /// When it moved to "İşlenenler".
  final DateTime? islendiAt;

  factory Yakalama.fromJson(Map<String, dynamic> json) => _$YakalamaFromJson(json);
  Map<String, dynamic> toJson() => _$YakalamaToJson(this);
}

/// `YakalamaYazDto`: body of `POST /api/yakalamalar` and `PUT /api/yakalamalar/{id}`.
/// [id] is the client Guid v7; [yakalandiAt] is the phone's clock.
@JsonSerializable(includeIfNull: false)
class YakalamaYaz {
  const YakalamaYaz({this.id, this.metin, this.fotografId, this.hedef, this.claudeBaksin, required this.yakalandiAt});

  final String? id;
  final String? metin;
  final String? fotografId;
  final String? hedef;

  /// "Claude baksın". Left out, the server takes it as on for a new capture and unchanged for an edit.
  final bool? claudeBaksin;
  @JsonKey(toJson: _anYaz)
  final DateTime yakalandiAt;

  factory YakalamaYaz.fromJson(Map<String, dynamic> json) => _$YakalamaYazFromJson(json);
  Map<String, dynamic> toJson() => _$YakalamaYazToJson(this);
}

String _anYaz(DateTime an) => an.toUtc().toIso8601String();

extension YakalamaYazKopya on YakalamaYaz {
  YakalamaYaz kopya({String? fotografId, bool? claudeBaksin}) => YakalamaYaz(
        id: id,
        metin: metin,
        fotografId: fotografId ?? this.fotografId,
        hedef: hedef,
        claudeBaksin: claudeBaksin ?? this.claudeBaksin,
        yakalandiAt: yakalandiAt,
      );
}

/// A queued capture write: the [yaz] body plus the photo copy kept in the
/// app's own folder. [yaz] gets its `fotografId` once the photo is uploaded,
/// so a retry sends the capture without uploading the photo again.
class YakalamaGovde {
  const YakalamaGovde({required this.yaz, this.fotografYolu, this.icerikDegisti = false});

  final YakalamaYaz yaz;

  /// Local copy of the photo; null when there is none, or when the photo is
  /// already on the server (an edit that kept it).
  final String? fotografYolu;

  /// Only the phone's: this edit changes what Claude read (text, photo or switch), so the server will withdraw the
  /// suggestions that wait; the screens stop offering them at once.
  final bool icerikDegisti;

  factory YakalamaGovde.fromJson(Map<String, dynamic> json) => YakalamaGovde(
        yaz: YakalamaYaz.fromJson(json),
        fotografYolu: json['fotografYolu'] as String?,
        icerikDegisti: json['icerikDegisti'] == true,
      );

  Map<String, dynamic> toJson() => {
        ...yaz.toJson(),
        if (fotografYolu != null) 'fotografYolu': fotografYolu,
        if (icerikDegisti) 'icerikDegisti': true,
      };

  /// The photo still has to be uploaded.
  bool get yuklenecekFotografVar => fotografYolu != null && yaz.fotografId == null;
}

/// Where a capture is now, shown as a mark on the list.
enum YakalamaKonumu {
  /// Queued on the phone, not on the server yet.
  telefonda,

  /// On the server, waiting (`bekliyor`).
  sunucuda,

  /// Went to the brain (`beyneGitti`, `islendi`).
  beyinde,
}

/// One row of the captures list: server data with the queued writes laid on top.
class YakalamaSatiri {
  const YakalamaSatiri({
    required this.id,
    this.metin,
    this.fotografId,
    this.fotografYolu,
    this.hedef,
    required this.konum,
    required this.islendi,
    required this.yakalandiAt,
    this.claudeBaksin,
    this.okuma,
    this.islendiAt,
    this.icerikDegisti = false,
    this.hata,
  });

  final String id;
  final String? metin;

  /// Photo on the server.
  final String? fotografId;

  /// Photo copy on the phone (kept until the capture is sent).
  final String? fotografYolu;
  final String? hedef;
  final YakalamaKonumu konum;

  /// In "İşlenenler" (`islendi`); such a row is [YakalamaKonumu.beyinde], or waits in the queue.
  final bool islendi;
  final DateTime yakalandiAt;

  /// "Claude baksın"; null when the phone does not know it.
  final bool? claudeBaksin;

  /// Claude's reading; null for a row that still waits on the phone.
  final YakalamaOkumasi? okuma;
  final DateTime? islendiAt;

  /// A queued edit changes what Claude read: the suggestions of the old content are not offered any more.
  final bool icerikDegisti;

  /// Why the server refused a queued write of this capture (4xx).
  final String? hata;

  /// Only a capture that waits is changed (a queued one waits too).
  bool get degistirilebilir => konum != YakalamaKonumu.beyinde;

  /// A finished one ("İşlenenler") can still be deleted, one that went to the brain cannot.
  bool get silinebilir => konum != YakalamaKonumu.beyinde || islendi;

  bool get beyneGitti => konum == YakalamaKonumu.beyinde && !islendi;

  /// Still on the phone: the row says "gönderilecek".
  bool get gonderilecek => konum == YakalamaKonumu.telefonda && hata == null;

  /// Claude has not read it yet ("Claude okuyor").
  bool get okunuyor =>
      konum == YakalamaKonumu.sunucuda && okuma == YakalamaOkumasi.bekliyor && (claudeBaksin ?? true);

  YakalamaSatiri copyWith({
    String? metin,
    bool metinSil = false,
    String? fotografId,
    String? fotografYolu,
    bool fotografSil = false,
    YakalamaKonumu? konum,
    bool? islendi,
    bool? claudeBaksin,
    bool okumaSil = false,
    bool? icerikDegisti,
    String? hata,
  }) =>
      YakalamaSatiri(
        id: id,
        metin: metinSil ? null : (metin ?? this.metin),
        fotografId: fotografSil ? null : (fotografId ?? this.fotografId),
        fotografYolu: fotografSil ? null : (fotografYolu ?? this.fotografYolu),
        hedef: hedef,
        konum: konum ?? this.konum,
        islendi: islendi ?? this.islendi,
        yakalandiAt: yakalandiAt,
        claudeBaksin: claudeBaksin ?? this.claudeBaksin,
        okuma: okumaSil ? null : okuma,
        islendiAt: islendiAt,
        icerikDegisti: icerikDegisti ?? this.icerikDegisti,
        hata: hata ?? this.hata,
      );
}
