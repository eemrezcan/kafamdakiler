// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'kilo.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

KiloOlcumu _$KiloOlcumuFromJson(Map<String, dynamic> json) => KiloOlcumu(
  id: json['id'] as String,
  gun: const TarihDonusturucu().fromJson(json['gun'] as String),
  kg: (json['kg'] as num).toDouble(),
);

Map<String, dynamic> _$KiloOlcumuToJson(KiloOlcumu instance) =>
    <String, dynamic>{
      'id': instance.id,
      'gun': const TarihDonusturucu().toJson(instance.gun),
      'kg': instance.kg,
    };

KiloHaftasi _$KiloHaftasiFromJson(Map<String, dynamic> json) => KiloHaftasi(
  baslangic: const TarihDonusturucu().fromJson(json['baslangic'] as String),
  bitis: const TarihDonusturucu().fromJson(json['bitis'] as String),
  olcumSayisi: (json['olcumSayisi'] as num?)?.toInt() ?? 0,
  ortalama: (json['ortalama'] as num?)?.toDouble(),
);

Map<String, dynamic> _$KiloHaftasiToJson(KiloHaftasi instance) =>
    <String, dynamic>{
      'baslangic': const TarihDonusturucu().toJson(instance.baslangic),
      'bitis': const TarihDonusturucu().toJson(instance.bitis),
      'olcumSayisi': instance.olcumSayisi,
      'ortalama': instance.ortalama,
    };

KiloEgilimi _$KiloEgilimiFromJson(Map<String, dynamic> json) => KiloEgilimi(
  yeterli: json['yeterli'] as bool? ?? false,
  ortalama: (json['ortalama'] as num?)?.toDouble(),
  fark: (json['fark'] as num?)?.toDouble(),
  guncelOrtalama: (json['guncelOrtalama'] as num?)?.toDouble(),
  haftalikHiz: (json['haftalikHiz'] as num?)?.toDouble(),
  haftalar:
      (json['haftalar'] as List<dynamic>?)
          ?.map((e) => KiloHaftasi.fromJson(e as Map<String, dynamic>))
          .toList() ??
      const [],
);

Map<String, dynamic> _$KiloEgilimiToJson(KiloEgilimi instance) =>
    <String, dynamic>{
      'yeterli': instance.yeterli,
      'ortalama': instance.ortalama,
      'fark': instance.fark,
      'guncelOrtalama': instance.guncelOrtalama,
      'haftalikHiz': instance.haftalikHiz,
      'haftalar': instance.haftalar.map((e) => e.toJson()).toList(),
    };

KiloNoktasi _$KiloNoktasiFromJson(Map<String, dynamic> json) => KiloNoktasi(
  tarih: const TarihDonusturucu().fromJson(json['tarih'] as String),
  bitis: const TarihDonusturucu().fromJson(json['bitis'] as String),
  kg: (json['kg'] as num?)?.toDouble(),
  ortalama: (json['ortalama'] as num?)?.toDouble(),
  olcumSayisi: (json['olcumSayisi'] as num?)?.toInt() ?? 0,
);

Map<String, dynamic> _$KiloNoktasiToJson(KiloNoktasi instance) =>
    <String, dynamic>{
      'tarih': const TarihDonusturucu().toJson(instance.tarih),
      'bitis': const TarihDonusturucu().toJson(instance.bitis),
      'kg': instance.kg,
      'ortalama': instance.ortalama,
      'olcumSayisi': instance.olcumSayisi,
    };

KiloGrafik _$KiloGrafikFromJson(Map<String, dynamic> json) => KiloGrafik(
  aralik: json['aralik'] as String,
  baslangic: const TarihDonusturucu().fromJson(json['baslangic'] as String),
  bitis: const TarihDonusturucu().fromJson(json['bitis'] as String),
  adim: json['adim'] as String? ?? 'olcum',
  olcumSayisi: (json['olcumSayisi'] as num?)?.toInt() ?? 0,
  ilk: (json['ilk'] as num?)?.toDouble(),
  son: (json['son'] as num?)?.toDouble(),
  fark: (json['fark'] as num?)?.toDouble(),
  enDusuk: (json['enDusuk'] as num?)?.toDouble(),
  enYuksek: (json['enYuksek'] as num?)?.toDouble(),
  hedefKg: (json['hedefKg'] as num?)?.toDouble(),
  noktalar:
      (json['noktalar'] as List<dynamic>?)
          ?.map((e) => KiloNoktasi.fromJson(e as Map<String, dynamic>))
          .toList() ??
      const [],
);

Map<String, dynamic> _$KiloGrafikToJson(KiloGrafik instance) =>
    <String, dynamic>{
      'aralik': instance.aralik,
      'baslangic': const TarihDonusturucu().toJson(instance.baslangic),
      'bitis': const TarihDonusturucu().toJson(instance.bitis),
      'adim': instance.adim,
      'olcumSayisi': instance.olcumSayisi,
      'ilk': instance.ilk,
      'son': instance.son,
      'fark': instance.fark,
      'enDusuk': instance.enDusuk,
      'enYuksek': instance.enYuksek,
      'hedefKg': instance.hedefKg,
      'noktalar': instance.noktalar.map((e) => e.toJson()).toList(),
    };
