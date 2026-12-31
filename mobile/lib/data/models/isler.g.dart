// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'isler.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

IslerGorev _$IslerGorevFromJson(Map<String, dynamic> json) => IslerGorev(
  kimlik: json['kimlik'] as String,
  baslik: json['baslik'] as String,
  durum: json['durum'] as String? ?? 'aktif',
  oncelik: json['oncelik'] as String?,
  bitis: const NullableTarihDonusturucu().fromJson(json['bitis'] as String?),
  gecikmeGun: (json['gecikmeGun'] as num?)?.toInt(),
  sonrakiAdim: json['sonrakiAdim'] as String?,
  beklemeKosulu: json['beklemeKosulu'] as String?,
  bekledigi:
      (json['bekledigi'] as List<dynamic>?)?.map((e) => e as String).toList() ??
      const [],
  bugunde:
      $enumDecodeNullable(_$BugundeHaliEnumMap, json['bugunde']) ??
      BugundeHali.yok,
);

Map<String, dynamic> _$IslerGorevToJson(IslerGorev instance) =>
    <String, dynamic>{
      'kimlik': instance.kimlik,
      'baslik': instance.baslik,
      'durum': instance.durum,
      'oncelik': instance.oncelik,
      'bitis': const NullableTarihDonusturucu().toJson(instance.bitis),
      'gecikmeGun': instance.gecikmeGun,
      'sonrakiAdim': instance.sonrakiAdim,
      'beklemeKosulu': instance.beklemeKosulu,
      'bekledigi': instance.bekledigi,
      'bugunde': _$BugundeHaliEnumMap[instance.bugunde]!,
    };

const _$BugundeHaliEnumMap = {
  BugundeHali.yok: 'yok',
  BugundeHali.yapilacak: 'yapilacak',
  BugundeHali.vakti: 'vakti',
};

IslerProje _$IslerProjeFromJson(Map<String, dynamic> json) => IslerProje(
  kimlik: json['kimlik'] as String?,
  ad: json['ad'] as String,
  acikSayisi: (json['acikSayisi'] as num?)?.toInt() ?? 0,
  gecikenSayisi: (json['gecikenSayisi'] as num?)?.toInt() ?? 0,
  acik:
      (json['acik'] as List<dynamic>?)
          ?.map((e) => IslerGorev.fromJson(e as Map<String, dynamic>))
          .toList() ??
      const [],
  bekleyen:
      (json['bekleyen'] as List<dynamic>?)
          ?.map((e) => IslerGorev.fromJson(e as Map<String, dynamic>))
          .toList() ??
      const [],
  yapilan:
      (json['yapilan'] as List<dynamic>?)
          ?.map((e) => IslerGorev.fromJson(e as Map<String, dynamic>))
          .toList() ??
      const [],
);

Map<String, dynamic> _$IslerProjeToJson(IslerProje instance) =>
    <String, dynamic>{
      'kimlik': instance.kimlik,
      'ad': instance.ad,
      'acikSayisi': instance.acikSayisi,
      'gecikenSayisi': instance.gecikenSayisi,
      'acik': instance.acik.map((e) => e.toJson()).toList(),
      'bekleyen': instance.bekleyen.map((e) => e.toJson()).toList(),
      'yapilan': instance.yapilan.map((e) => e.toJson()).toList(),
    };

Isler _$IslerFromJson(Map<String, dynamic> json) => Isler(
  tarih: const TarihDonusturucu().fromJson(json['tarih'] as String),
  projeler:
      (json['projeler'] as List<dynamic>?)
          ?.map((e) => IslerProje.fromJson(e as Map<String, dynamic>))
          .toList() ??
      const [],
);

Map<String, dynamic> _$IslerToJson(Isler instance) => <String, dynamic>{
  'tarih': const TarihDonusturucu().toJson(instance.tarih),
  'projeler': instance.projeler.map((e) => e.toJson()).toList(),
};

GizliProje _$GizliProjeFromJson(Map<String, dynamic> json) =>
    GizliProje(kimlik: json['kimlik'] as String, ad: json['ad'] as String);

Map<String, dynamic> _$GizliProjeToJson(GizliProje instance) =>
    <String, dynamic>{'kimlik': instance.kimlik, 'ad': instance.ad};
