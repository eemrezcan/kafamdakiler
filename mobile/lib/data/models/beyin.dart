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

/// `AramaSonucuDto`: one search hit.
@JsonSerializable()
class AramaSonucu {
  const AramaSonucu({required this.yol, required this.baslik, this.proje, this.alan, this.alinti});

  /// Vault-relative note path; opens the note screen.
  final String yol;
  final String baslik;
  final String? proje;
  final String? alan;
  final String? alinti;

  factory AramaSonucu.fromJson(Map<String, dynamic> json) => _$AramaSonucuFromJson(json);
  Map<String, dynamic> toJson() => _$AramaSonucuToJson(this);
}

/// `NotDto`: a note to read (Markdown body).
@JsonSerializable()
class BeyinNotu {
  const BeyinNotu({required this.yol, required this.baslik, this.etiketler = const [], this.govde = ''});

  final String yol;
  final String baslik;
  final List<String> etiketler;
  final String govde;

  factory BeyinNotu.fromJson(Map<String, dynamic> json) => _$BeyinNotuFromJson(json);
  Map<String, dynamic> toJson() => _$BeyinNotuToJson(this);
}
