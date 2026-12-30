// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'beyin.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

AcikGorev _$AcikGorevFromJson(Map<String, dynamic> json) => AcikGorev(
  kimlik: json['kimlik'] as String,
  baslik: json['baslik'] as String,
  proje: json['proje'] as String?,
  projeAdi: json['projeAdi'] as String?,
  bitis: const NullableTarihDonusturucu().fromJson(json['bitis'] as String?),
  oncelik: json['oncelik'] as String?,
);

Map<String, dynamic> _$AcikGorevToJson(AcikGorev instance) => <String, dynamic>{
  'kimlik': instance.kimlik,
  'baslik': instance.baslik,
  'proje': instance.proje,
  'projeAdi': instance.projeAdi,
  'bitis': const NullableTarihDonusturucu().toJson(instance.bitis),
  'oncelik': instance.oncelik,
};

AramaSonucu _$AramaSonucuFromJson(Map<String, dynamic> json) => AramaSonucu(
  yol: json['yol'] as String,
  baslik: json['baslik'] as String,
  proje: json['proje'] as String?,
  alan: json['alan'] as String?,
  alinti: json['alinti'] as String?,
);

Map<String, dynamic> _$AramaSonucuToJson(AramaSonucu instance) =>
    <String, dynamic>{
      'yol': instance.yol,
      'baslik': instance.baslik,
      'proje': instance.proje,
      'alan': instance.alan,
      'alinti': instance.alinti,
    };

BeyinNotu _$BeyinNotuFromJson(Map<String, dynamic> json) => BeyinNotu(
  yol: json['yol'] as String,
  baslik: json['baslik'] as String,
  etiketler:
      (json['etiketler'] as List<dynamic>?)?.map((e) => e as String).toList() ??
      const [],
  govde: json['govde'] as String? ?? '',
);

Map<String, dynamic> _$BeyinNotuToJson(BeyinNotu instance) => <String, dynamic>{
  'yol': instance.yol,
  'baslik': instance.baslik,
  'etiketler': instance.etiketler,
  'govde': instance.govde,
};
