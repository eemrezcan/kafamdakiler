// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'spor.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

Hareket _$HareketFromJson(Map<String, dynamic> json) => Hareket(
  id: json['id'] as String,
  ad: json['ad'] as String,
  kasGrubu: $enumDecode(_$KasGrubuEnumMap, json['kasGrubu']),
  tur:
      $enumDecodeNullable(_$HareketTuruEnumMap, json['tur']) ??
      HareketTuru.agirlik,
  tekDambil: json['tekDambil'] as bool? ?? false,
  artisAdimi: (json['artisAdimi'] as num?)?.toDouble() ?? 2.5,
  not: json['not'] as String?,
  arsivlendi: json['arsivlendi'] as bool? ?? false,
);

Map<String, dynamic> _$HareketToJson(Hareket instance) => <String, dynamic>{
  'id': instance.id,
  'ad': instance.ad,
  'kasGrubu': _$KasGrubuEnumMap[instance.kasGrubu]!,
  'tur': _$HareketTuruEnumMap[instance.tur]!,
  'tekDambil': instance.tekDambil,
  'artisAdimi': instance.artisAdimi,
  'not': instance.not,
  'arsivlendi': instance.arsivlendi,
};

const _$KasGrubuEnumMap = {
  KasGrubu.gogus: 'gogus',
  KasGrubu.sirt: 'sirt',
  KasGrubu.omuz: 'omuz',
  KasGrubu.biceps: 'biceps',
  KasGrubu.triceps: 'triceps',
  KasGrubu.bacak: 'bacak',
  KasGrubu.kalca: 'kalca',
  KasGrubu.karin: 'karin',
  KasGrubu.diger: 'diger',
};

const _$HareketTuruEnumMap = {
  HareketTuru.agirlik: 'agirlik',
  HareketTuru.vucutAgirligi: 'vucutAgirligi',
  HareketTuru.sure: 'sure',
};

HareketYaz _$HareketYazFromJson(Map<String, dynamic> json) => HareketYaz(
  id: json['id'] as String?,
  ad: json['ad'] as String,
  kasGrubu: $enumDecode(_$KasGrubuEnumMap, json['kasGrubu']),
  tur:
      $enumDecodeNullable(_$HareketTuruEnumMap, json['tur']) ??
      HareketTuru.agirlik,
  tekDambil: json['tekDambil'] as bool? ?? false,
  artisAdimi: (json['artisAdimi'] as num?)?.toDouble() ?? 2.5,
  not: json['not'] as String?,
  arsivlendi: json['arsivlendi'] as bool? ?? false,
);

Map<String, dynamic> _$HareketYazToJson(HareketYaz instance) =>
    <String, dynamic>{
      'id': instance.id,
      'ad': instance.ad,
      'kasGrubu': _$KasGrubuEnumMap[instance.kasGrubu]!,
      'tur': _$HareketTuruEnumMap[instance.tur]!,
      'tekDambil': instance.tekDambil,
      'artisAdimi': instance.artisAdimi,
      'not': instance.not,
      'arsivlendi': instance.arsivlendi,
    };

GunHareketi _$GunHareketiFromJson(Map<String, dynamic> json) => GunHareketi(
  id: json['id'] as String?,
  hareketId: json['hareketId'] as String,
  hareketAdi: json['hareketAdi'] as String? ?? '',
  tur:
      $enumDecodeNullable(_$HareketTuruEnumMap, json['tur']) ??
      HareketTuru.agirlik,
  hareketArsivlendi: json['hareketArsivlendi'] as bool? ?? false,
  setSayisi: (json['setSayisi'] as num).toInt(),
  tekrarAlt: (json['tekrarAlt'] as num).toInt(),
  tekrarUst: (json['tekrarUst'] as num).toInt(),
  isinmaSayisi: (json['isinmaSayisi'] as num?)?.toInt() ?? 0,
);

Map<String, dynamic> _$GunHareketiToJson(GunHareketi instance) =>
    <String, dynamic>{
      'id': instance.id,
      'hareketId': instance.hareketId,
      'hareketAdi': instance.hareketAdi,
      'tur': _$HareketTuruEnumMap[instance.tur]!,
      'hareketArsivlendi': instance.hareketArsivlendi,
      'setSayisi': instance.setSayisi,
      'tekrarAlt': instance.tekrarAlt,
      'tekrarUst': instance.tekrarUst,
      'isinmaSayisi': instance.isinmaSayisi,
    };

AntrenmanGunu _$AntrenmanGunuFromJson(Map<String, dynamic> json) =>
    AntrenmanGunu(
      id: json['id'] as String,
      ad: json['ad'] as String,
      sira: (json['sira'] as num?)?.toInt() ?? 0,
      arsivlendi: json['arsivlendi'] as bool? ?? false,
      kullanildi: json['kullanildi'] as bool? ?? false,
      hareketler:
          (json['hareketler'] as List<dynamic>?)
              ?.map((e) => GunHareketi.fromJson(e as Map<String, dynamic>))
              .toList() ??
          const [],
    );

Map<String, dynamic> _$AntrenmanGunuToJson(AntrenmanGunu instance) =>
    <String, dynamic>{
      'id': instance.id,
      'ad': instance.ad,
      'sira': instance.sira,
      'arsivlendi': instance.arsivlendi,
      'kullanildi': instance.kullanildi,
      'hareketler': instance.hareketler.map((e) => e.toJson()).toList(),
    };

GecenSet _$GecenSetFromJson(Map<String, dynamic> json) => GecenSet(
  isinma: json['isinma'] as bool? ?? false,
  kilo: (json['kilo'] as num?)?.toDouble(),
  tekrar: (json['tekrar'] as num?)?.toInt(),
  saniye: (json['saniye'] as num?)?.toInt(),
);

Map<String, dynamic> _$GecenSetToJson(GecenSet instance) => <String, dynamic>{
  'isinma': instance.isinma,
  'kilo': instance.kilo,
  'tekrar': instance.tekrar,
  'saniye': instance.saniye,
};

GecenSefer _$GecenSeferFromJson(Map<String, dynamic> json) => GecenSefer(
  antrenmanId: json['antrenmanId'] as String,
  gun: const TarihDonusturucu().fromJson(json['gun'] as String),
  setler:
      (json['setler'] as List<dynamic>?)
          ?.map((e) => GecenSet.fromJson(e as Map<String, dynamic>))
          .toList() ??
      const [],
);

Map<String, dynamic> _$GecenSeferToJson(GecenSefer instance) =>
    <String, dynamic>{
      'antrenmanId': instance.antrenmanId,
      'gun': const TarihDonusturucu().toJson(instance.gun),
      'setler': instance.setler.map((e) => e.toJson()).toList(),
    };

Oneri _$OneriFromJson(Map<String, dynamic> json) =>
    Oneri(kilo: (json['kilo'] as num).toDouble(), artir: json['artir'] as bool);

Map<String, dynamic> _$OneriToJson(Oneri instance) => <String, dynamic>{
  'kilo': instance.kilo,
  'artir': instance.artir,
};

AntrenmanSeti _$AntrenmanSetiFromJson(Map<String, dynamic> json) =>
    AntrenmanSeti(
      id: json['id'] as String,
      sira: (json['sira'] as num?)?.toInt() ?? 0,
      isinma: json['isinma'] as bool? ?? false,
      kilo: (json['kilo'] as num?)?.toDouble(),
      tekrar: (json['tekrar'] as num?)?.toInt(),
      saniye: (json['saniye'] as num?)?.toInt(),
      onaylandi: json['onaylandi'] as bool? ?? false,
      onayAni: json['onayAni'] == null
          ? null
          : DateTime.parse(json['onayAni'] as String),
      sunucuda: json['sunucuda'] as bool? ?? false,
    );

Map<String, dynamic> _$AntrenmanSetiToJson(AntrenmanSeti instance) =>
    <String, dynamic>{
      'id': instance.id,
      'sira': instance.sira,
      'isinma': instance.isinma,
      'kilo': instance.kilo,
      'tekrar': instance.tekrar,
      'saniye': instance.saniye,
      'onaylandi': instance.onaylandi,
      'onayAni': instance.onayAni?.toIso8601String(),
      'sunucuda': instance.sunucuda,
    };

AntrenmanHareketi _$AntrenmanHareketiFromJson(Map<String, dynamic> json) =>
    AntrenmanHareketi(
      id: json['id'] as String,
      hareketId: json['hareketId'] as String,
      ad: json['ad'] as String,
      kasGrubu:
          $enumDecodeNullable(_$KasGrubuEnumMap, json['kasGrubu']) ??
          KasGrubu.diger,
      tur:
          $enumDecodeNullable(_$HareketTuruEnumMap, json['tur']) ??
          HareketTuru.agirlik,
      tekDambil: json['tekDambil'] as bool? ?? false,
      artisAdimi: (json['artisAdimi'] as num?)?.toDouble() ?? 2.5,
      not: json['not'] as String?,
      sira: (json['sira'] as num?)?.toInt() ?? 0,
      hedefSet: (json['hedefSet'] as num?)?.toInt(),
      tekrarAlt: (json['tekrarAlt'] as num?)?.toInt(),
      tekrarUst: (json['tekrarUst'] as num?)?.toInt(),
      atlandi: json['atlandi'] as bool? ?? false,
      gecenSefer: json['gecenSefer'] == null
          ? null
          : GecenSefer.fromJson(json['gecenSefer'] as Map<String, dynamic>),
      oneri: json['oneri'] == null
          ? null
          : Oneri.fromJson(json['oneri'] as Map<String, dynamic>),
      setler: (json['setler'] as List<dynamic>?)
          ?.map((e) => AntrenmanSeti.fromJson(e as Map<String, dynamic>))
          .toList(),
    );

Map<String, dynamic> _$AntrenmanHareketiToJson(AntrenmanHareketi instance) =>
    <String, dynamic>{
      'id': instance.id,
      'hareketId': instance.hareketId,
      'ad': instance.ad,
      'kasGrubu': _$KasGrubuEnumMap[instance.kasGrubu]!,
      'tur': _$HareketTuruEnumMap[instance.tur]!,
      'tekDambil': instance.tekDambil,
      'artisAdimi': instance.artisAdimi,
      'not': instance.not,
      'sira': instance.sira,
      'hedefSet': instance.hedefSet,
      'tekrarAlt': instance.tekrarAlt,
      'tekrarUst': instance.tekrarUst,
      'atlandi': instance.atlandi,
      'gecenSefer': instance.gecenSefer?.toJson(),
      'oneri': instance.oneri?.toJson(),
      'setler': instance.setler.map((e) => e.toJson()).toList(),
    };

Antrenman _$AntrenmanFromJson(Map<String, dynamic> json) => Antrenman(
  id: json['id'] as String,
  gun: const TarihDonusturucu().fromJson(json['gun'] as String),
  gunId: json['gunId'] as String?,
  gunAdi: json['gunAdi'] as String?,
  baslangic: json['baslangic'] == null
      ? null
      : DateTime.parse(json['baslangic'] as String),
  bitis: json['bitis'] == null ? null : DateTime.parse(json['bitis'] as String),
  bitti: json['bitti'] as bool? ?? false,
  not: json['not'] as String?,
  hareketler: (json['hareketler'] as List<dynamic>?)
      ?.map((e) => AntrenmanHareketi.fromJson(e as Map<String, dynamic>))
      .toList(),
  ayna: json['ayna'] as bool? ?? false,
  sunucudan: json['sunucudan'] as bool? ?? false,
  degisti: json['degisti'] as bool? ?? false,
  gunuGuncelle: json['gunuGuncelle'] as bool? ?? false,
  bitirildi: json['bitirildi'] as bool? ?? false,
);

Map<String, dynamic> _$AntrenmanToJson(Antrenman instance) => <String, dynamic>{
  'id': instance.id,
  'gun': const TarihDonusturucu().toJson(instance.gun),
  'gunId': instance.gunId,
  'gunAdi': instance.gunAdi,
  'baslangic': instance.baslangic?.toIso8601String(),
  'bitis': instance.bitis?.toIso8601String(),
  'bitti': instance.bitti,
  'not': instance.not,
  'hareketler': instance.hareketler.map((e) => e.toJson()).toList(),
  'ayna': instance.ayna,
  'sunucudan': instance.sunucudan,
  'degisti': instance.degisti,
  'gunuGuncelle': instance.gunuGuncelle,
  'bitirildi': instance.bitirildi,
};

AntrenmanOzeti _$AntrenmanOzetiFromJson(Map<String, dynamic> json) =>
    AntrenmanOzeti(
      id: json['id'] as String,
      gun: const TarihDonusturucu().fromJson(json['gun'] as String),
      gunAdi: json['gunAdi'] as String?,
      baslangic: json['baslangic'] == null
          ? null
          : DateTime.parse(json['baslangic'] as String),
      bitis: json['bitis'] == null
          ? null
          : DateTime.parse(json['bitis'] as String),
      bitti: json['bitti'] as bool? ?? true,
      hareketSayisi: (json['hareketSayisi'] as num?)?.toInt() ?? 0,
      setSayisi: (json['setSayisi'] as num?)?.toInt() ?? 0,
      hacim: (json['hacim'] as num?)?.toDouble() ?? 0,
    );

Map<String, dynamic> _$AntrenmanOzetiToJson(AntrenmanOzeti instance) =>
    <String, dynamic>{
      'id': instance.id,
      'gun': const TarihDonusturucu().toJson(instance.gun),
      'gunAdi': instance.gunAdi,
      'baslangic': instance.baslangic?.toIso8601String(),
      'bitis': instance.bitis?.toIso8601String(),
      'bitti': instance.bitti,
      'hareketSayisi': instance.hareketSayisi,
      'setSayisi': instance.setSayisi,
      'hacim': instance.hacim,
    };

SporDurumu _$SporDurumuFromJson(Map<String, dynamic> json) => SporDurumu(
  acik: json['acik'] == null
      ? null
      : AntrenmanOzeti.fromJson(json['acik'] as Map<String, dynamic>),
  siradakiGunId: json['siradakiGunId'] as String?,
  son: json['son'] == null
      ? null
      : AntrenmanOzeti.fromJson(json['son'] as Map<String, dynamic>),
  buHafta: (json['buHafta'] as num?)?.toInt() ?? 0,
);

Map<String, dynamic> _$SporDurumuToJson(SporDurumu instance) =>
    <String, dynamic>{
      'acik': instance.acik?.toJson(),
      'siradakiGunId': instance.siradakiGunId,
      'son': instance.son?.toJson(),
      'buHafta': instance.buHafta,
    };

HareketGecmisi _$HareketGecmisiFromJson(Map<String, dynamic> json) =>
    HareketGecmisi(
      antrenmanId: json['antrenmanId'] as String,
      gun: const TarihDonusturucu().fromJson(json['gun'] as String),
      gunAdi: json['gunAdi'] as String?,
      setler:
          (json['setler'] as List<dynamic>?)
              ?.map((e) => GecenSet.fromJson(e as Map<String, dynamic>))
              .toList() ??
          const [],
    );

Map<String, dynamic> _$HareketGecmisiToJson(HareketGecmisi instance) =>
    <String, dynamic>{
      'antrenmanId': instance.antrenmanId,
      'gun': const TarihDonusturucu().toJson(instance.gun),
      'gunAdi': instance.gunAdi,
      'setler': instance.setler.map((e) => e.toJson()).toList(),
    };

SporDilimi _$SporDilimiFromJson(Map<String, dynamic> json) => SporDilimi(
  baslangic: const TarihDonusturucu().fromJson(json['baslangic'] as String),
  bitis: const TarihDonusturucu().fromJson(json['bitis'] as String),
  antrenmanSayisi: (json['antrenmanSayisi'] as num?)?.toInt() ?? 0,
  setSayisi: (json['setSayisi'] as num?)?.toInt() ?? 0,
  hacim: (json['hacim'] as num?)?.toDouble() ?? 0,
  enAgir: (json['enAgir'] as num?)?.toDouble(),
);

Map<String, dynamic> _$SporDilimiToJson(SporDilimi instance) =>
    <String, dynamic>{
      'baslangic': const TarihDonusturucu().toJson(instance.baslangic),
      'bitis': const TarihDonusturucu().toJson(instance.bitis),
      'antrenmanSayisi': instance.antrenmanSayisi,
      'setSayisi': instance.setSayisi,
      'hacim': instance.hacim,
      'enAgir': instance.enAgir,
    };

KasGrubuSetleri _$KasGrubuSetleriFromJson(Map<String, dynamic> json) =>
    KasGrubuSetleri(
      kasGrubu: $enumDecode(_$KasGrubuEnumMap, json['kasGrubu']),
      haftalikOrtalama: (json['haftalikOrtalama'] as num?)?.toDouble() ?? 0,
      buHafta: (json['buHafta'] as num?)?.toInt() ?? 0,
    );

Map<String, dynamic> _$KasGrubuSetleriToJson(KasGrubuSetleri instance) =>
    <String, dynamic>{
      'kasGrubu': _$KasGrubuEnumMap[instance.kasGrubu]!,
      'haftalikOrtalama': instance.haftalikOrtalama,
      'buHafta': instance.buHafta,
    };

SporGrafik _$SporGrafikFromJson(Map<String, dynamic> json) => SporGrafik(
  aralik: json['aralik'] as String,
  baslangic: const TarihDonusturucu().fromJson(json['baslangic'] as String),
  bitis: const TarihDonusturucu().fromJson(json['bitis'] as String),
  adim: json['adim'] as String? ?? 'hafta',
  antrenmanSayisi: (json['antrenmanSayisi'] as num?)?.toInt() ?? 0,
  setSayisi: (json['setSayisi'] as num?)?.toInt() ?? 0,
  hacim: (json['hacim'] as num?)?.toDouble() ?? 0,
  enAgir: (json['enAgir'] as num?)?.toDouble(),
  noktalar:
      (json['noktalar'] as List<dynamic>?)
          ?.map((e) => SporDilimi.fromJson(e as Map<String, dynamic>))
          .toList() ??
      const [],
  kasGruplari:
      (json['kasGruplari'] as List<dynamic>?)
          ?.map((e) => KasGrubuSetleri.fromJson(e as Map<String, dynamic>))
          .toList() ??
      const [],
);

Map<String, dynamic> _$SporGrafikToJson(SporGrafik instance) =>
    <String, dynamic>{
      'aralik': instance.aralik,
      'baslangic': const TarihDonusturucu().toJson(instance.baslangic),
      'bitis': const TarihDonusturucu().toJson(instance.bitis),
      'adim': instance.adim,
      'antrenmanSayisi': instance.antrenmanSayisi,
      'setSayisi': instance.setSayisi,
      'hacim': instance.hacim,
      'enAgir': instance.enAgir,
      'noktalar': instance.noktalar.map((e) => e.toJson()).toList(),
      'kasGruplari': instance.kasGruplari.map((e) => e.toJson()).toList(),
    };
