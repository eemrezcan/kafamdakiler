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
