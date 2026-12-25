// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'yonetim.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

Izin _$IzinFromJson(Map<String, dynamic> json) => Izin(
  izin: json['izin'] as String,
  aciklama: json['aciklama'] as String,
  acik: json['acik'] as bool,
);

Map<String, dynamic> _$IzinToJson(Izin instance) => <String, dynamic>{
  'izin': instance.izin,
  'aciklama': instance.aciklama,
  'acik': instance.acik,
};

YonetimBeyinDurumu _$YonetimBeyinDurumuFromJson(Map<String, dynamic> json) =>
    YonetimBeyinDurumu(
      bagli: json['bagli'] as bool,
      vault: json['vault'] as String?,
      bekleyenYakalama: (json['bekleyenYakalama'] as num?)?.toInt() ?? 0,
    );

Map<String, dynamic> _$YonetimBeyinDurumuToJson(YonetimBeyinDurumu instance) =>
    <String, dynamic>{
      'bagli': instance.bagli,
      'vault': instance.vault,
      'bekleyenYakalama': instance.bekleyenYakalama,
    };
