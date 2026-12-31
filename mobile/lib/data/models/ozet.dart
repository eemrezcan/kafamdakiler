// The weekly summary (K-0049, `/api/ozet`): what was left first, then what was done. Every number comes from the server.

import '../../utils/aliskanlik_gunu.dart';

/// A to-do of the week; [ertelemeSayisi] is how many times it was carried to a later day.
class HaftaIsi {
  const HaftaIsi({required this.id, required this.baslik, required this.gun, this.ertelemeSayisi = 0});

  final String id;
  final String baslik;
  final DateTime gun;
  final int ertelemeSayisi;

  factory HaftaIsi.fromJson(Map<String, dynamic> j) => HaftaIsi(
        id: j['id'] as String,
        baslik: j['baslik'] as String,
        gun: tarihCoz(j['gun'] as String),
        ertelemeSayisi: j['ertelemeSayisi'] as int? ?? 0,
      );
}

class AliskanlikHaftasi {
  const AliskanlikHaftasi({required this.id, required this.ad, this.birim, required this.yapilan, required this.hedef, this.toplam});

  final String id;
  final String ad;
  final String? birim;
  final int yapilan;
  final int hedef;
  final double? toplam;

  factory AliskanlikHaftasi.fromJson(Map<String, dynamic> j) => AliskanlikHaftasi(
        id: j['id'] as String,
        ad: j['ad'] as String,
        birim: j['birim'] as String?,
        yapilan: j['yapilan'] as int,
        hedef: j['hedef'] as int,
        toplam: (j['toplam'] as num?)?.toDouble(),
      );
}

class KitapHaftasi {
  const KitapHaftasi({required this.id, required this.ad, required this.birim, required this.okunan, this.bitenler = const []});

  /// The habit's id.
  final String id;
  final String ad;
  final String birim;
  final double okunan;
  final List<String> bitenler;

  factory KitapHaftasi.fromJson(Map<String, dynamic> j) => KitapHaftasi(
        id: j['id'] as String,
        ad: j['ad'] as String,
        birim: j['birim'] as String? ?? '',
        okunan: (j['okunan'] as num).toDouble(),
        bitenler: [for (final b in (j['bitenler'] as List?) ?? const []) b as String],
      );
}

/// The weighings of the week: of the weight screen ([aliskanlikId] null) or of a counting habit in kg.
class TartiHaftasi {
  const TartiHaftasi({this.aliskanlikId, required this.ad, required this.birim, required this.adet, required this.ilk, required this.son, required this.fark});

  final String? aliskanlikId;
  final String ad;
  final String birim;
  final int adet;
  final double ilk;
  final double son;
  final double fark;

  factory TartiHaftasi.fromJson(Map<String, dynamic> j) => TartiHaftasi(
        aliskanlikId: j['aliskanlikId'] as String?,
        ad: j['ad'] as String,
        birim: j['birim'] as String? ?? '',
        adet: j['adet'] as int,
        ilk: (j['ilk'] as num).toDouble(),
        son: (j['son'] as num).toDouble(),
        fark: (j['fark'] as num?)?.toDouble() ?? 0,
      );
}

class KacanHatirlatici {
  const KacanHatirlatici({required this.id, required this.baslik, required this.an});

  final String id;
  final String baslik;
  final DateTime an;

  factory KacanHatirlatici.fromJson(Map<String, dynamic> j) =>
      KacanHatirlatici(id: j['id'] as String, baslik: j['baslik'] as String, an: DateTime.parse(j['an'] as String));
}

/// `HaftalikOzetDto`. A number that is null has no record behind it and is not shown.
class HaftalikOzet {
  const HaftalikOzet({
    required this.hafta,
    required this.baslangic,
    required this.bitis,
    required this.hazir,
    required this.bos,
    required this.oncekiHafta,
    this.sonrakiHafta,
    this.bitenIs,
    this.toplamIs,
    this.kitapGunu,
    this.antrenman,
    this.kiloDegisimi,
    this.kalanIsler = const [],
    this.tutmayanlar = const [],
    this.kacanlar = const [],
    this.aliskanliklar = const [],
    this.kitaplar = const [],
    this.spor,
    this.tartilar = const [],
    this.hatirlaticilar,
    this.bitenIsler = const [],
  });

  /// "2026-W45".
  final String hafta;
  final DateTime baslangic;
  final DateTime bitis;

  /// Its Sunday 21:00 has passed.
  final bool hazir;
  final bool bos;
  final String oncekiHafta;

  /// Null on the running week: there is no looking ahead.
  final String? sonrakiHafta;

  final int? bitenIs;
  final int? toplamIs;
  final int? kitapGunu;
  final int? antrenman;
  final double? kiloDegisimi;

  // Not done.
  final List<HaftaIsi> kalanIsler;
  final List<AliskanlikHaftasi> tutmayanlar;
  final List<KacanHatirlatici> kacanlar;

  // Done.
  final List<AliskanlikHaftasi> aliskanliklar;
  final List<KitapHaftasi> kitaplar;
  final ({int antrenman, int set, double hacim})? spor;
  final List<TartiHaftasi> tartilar;
  final ({int zamaninda, int gec, int ertelenen})? hatirlaticilar;
  final List<HaftaIsi> bitenIsler;

  /// "45. hafta".
  String get haftaAdi => '${int.parse(hafta.split('W').last)}. hafta';

  bool get sayiVar => toplamIs != null || kitapGunu != null || antrenman != null || kiloDegisimi != null;

  bool get yapilmayanYok => kalanIsler.isEmpty && tutmayanlar.isEmpty && kacanlar.isEmpty;

  bool get yapilanYok =>
      aliskanliklar.isEmpty && kitaplar.isEmpty && spor == null && tartilar.isEmpty && hatirlaticilar == null && bitenIsler.isEmpty;

  static List<T> _liste<T>(Object? json, T Function(Map<String, dynamic>) coz) =>
      [for (final e in (json as List?) ?? const []) coz(e as Map<String, dynamic>)];

  factory HaftalikOzet.fromJson(Map<String, dynamic> j) {
    final sayilar = j['sayilar'] as Map<String, dynamic>;
    final kalan = j['yapilmayanlar'] as Map<String, dynamic>;
    final yapilan = j['yapilanlar'] as Map<String, dynamic>;
    final spor = yapilan['spor'] as Map<String, dynamic>?;
    final hatirlatici = yapilan['hatirlaticilar'] as Map<String, dynamic>?;
    return HaftalikOzet(
      hafta: j['hafta'] as String,
      baslangic: tarihCoz(j['baslangic'] as String),
      bitis: tarihCoz(j['bitis'] as String),
      hazir: j['hazir'] == true,
      bos: j['bos'] == true,
      oncekiHafta: j['oncekiHafta'] as String,
      sonrakiHafta: j['sonrakiHafta'] as String?,
      bitenIs: sayilar['bitenIs'] as int?,
      toplamIs: sayilar['toplamIs'] as int?,
      kitapGunu: sayilar['kitapGunu'] as int?,
      antrenman: sayilar['antrenman'] as int?,
      kiloDegisimi: (sayilar['ortalamaKiloDegisimi'] as num?)?.toDouble(),
      kalanIsler: _liste(kalan['isler'], HaftaIsi.fromJson),
      tutmayanlar: _liste(kalan['aliskanliklar'], AliskanlikHaftasi.fromJson),
      kacanlar: _liste(kalan['hatirlaticilar'], KacanHatirlatici.fromJson),
      aliskanliklar: _liste(yapilan['aliskanliklar'], AliskanlikHaftasi.fromJson),
      kitaplar: _liste(yapilan['kitaplar'], KitapHaftasi.fromJson),
      spor: spor == null ? null : (antrenman: spor['antrenman'] as int, set: spor['set'] as int, hacim: (spor['hacim'] as num).toDouble()),
      tartilar: _liste(yapilan['kilo'], TartiHaftasi.fromJson),
      hatirlaticilar: hatirlatici == null
          ? null
          : (zamaninda: hatirlatici['zamaninda'] as int, gec: hatirlatici['gec'] as int, ertelenen: hatirlatici['ertelenen'] as int),
      bitenIsler: _liste(yapilan['isler'], HaftaIsi.fromJson),
    );
  }
}

/// The "Hafta bitti" card of Bugün.
class HaftaKarti {
  const HaftaKarti({required this.hafta, required this.baslangic, required this.bitis});

  final String hafta;
  final DateTime baslangic;
  final DateTime bitis;

  factory HaftaKarti.fromJson(Map<String, dynamic> j) => HaftaKarti(
        hafta: j['hafta'] as String,
        baslangic: tarihCoz(j['baslangic'] as String),
        bitis: tarihCoz(j['bitis'] as String),
      );
}
