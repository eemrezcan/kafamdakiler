import 'package:json_annotation/json_annotation.dart';

import 'tarih_donusturucu.dart';

part 'beyin.g.dart';

// The read side of the second brain (`/api/beyin`, backend/Beyin/BeyinDtos.cs):
// only the fields the screens need.

/// One row of `GET /api/gorevler/acik`: an open task of any project, for "Göreve bağla".
@JsonSerializable()
@NullableTarihDonusturucu()
class AcikGorev {
  const AcikGorev({required this.kimlik, required this.baslik, this.proje, this.projeAdi, this.bitis, this.oncelik});

  final String kimlik;
  final String baslik;
  final String? proje;
  final String? projeAdi;
  final DateTime? bitis;
  final String? oncelik;

  factory AcikGorev.fromJson(Map<String, dynamic> json) => _$AcikGorevFromJson(json);
  Map<String, dynamic> toJson() => _$AcikGorevToJson(this);
}
