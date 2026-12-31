/// The words of the measuring screens, the same as the web's (backend/Pages/OlcumMetinleri.cs).
library;

import 'package:intl/intl.dart';

import '../data/models/spor.dart';
import 'aliskanlik_gunu.dart';

/// "82,4": up to two decimals, no trailing zeros, with a Turkish comma.
String ondalik(double sayi) {
  final duz = sayi.toStringAsFixed(2).replaceAll(RegExp(r'0+$'), '').replaceAll(RegExp(r'\.$'), '');
  return duz.replaceAll('.', ',');
}

/// "31 Aralık"; the year only when it is not this one.
String tarihAdi(DateTime gun, DateTime bugun) => DateFormat(gun.year == bugun.year ? 'd MMMM' : 'd MMMM yyyy', 'tr').format(gun);

/// The short label of a chart point: "31 Ara".
String kisaTarih(DateTime gun) => DateFormat('d MMM', 'tr').format(gun);

String ayAdi(DateTime gun) => DateFormat('MMM yyyy', 'tr').format(gun);

String kgMetni(double kg) => '${ondalik(kg)} kg';

/// "+1,5 kg", "-0,5 kg", "0 kg".
String farkMetni(double fark) => '${fark > 0 ? '+' : ''}${kgMetni(fark)}';

/// "4.250 kg": the volume of a workout or a period.
String hacimMetni(double kg) => '${NumberFormat('#,##0.##', 'tr').format(kg)} kg';

/// "60 kg × 10", "10 tekrar", "+5 kg × 10" (added to the body), "45 sn", "45 sn · 10 kg".
String setMetni(HareketTuru tur, double? kilo, int? tekrar, int? saniye) {
  if (tur == HareketTuru.sure) return '${saniye ?? ''} sn${kilo == null ? '' : ' · ${kgMetni(kilo)}'}';
  if (kilo == null) return '${tekrar ?? ''} tekrar';
  return '${tur == HareketTuru.vucutAgirligi ? '+' : ''}${kgMetni(kilo)} × ${tekrar ?? ''}';
}

/// "3 × 8-10", "2 × 30-45 sn".
String hedefMetni(HareketTuru tur, int set, int alt, int ust) =>
    '$set × ${alt == ust ? '$alt' : '$alt-$ust'}${tur == HareketTuru.sure ? ' sn' : ''}';

/// "18:30", Istanbul time.
String saatMetni(DateTime an) {
  final yerel = an.toUtc().add(istanbulFarki);
  return '${yerel.hour.toString().padLeft(2, '0')}:${yerel.minute.toString().padLeft(2, '0')}';
}

/// The instant of [saat] (Istanbul) on the workout day [gun]; a time before 05:00 belongs to the night after it.
DateTime gunAni(DateTime gun, int saat, int dakika) =>
    DateTime.utc(gun.year, gun.month, gun.day + (saat < gunDonumu.inHours ? 1 : 0), saat, dakika).subtract(istanbulFarki);

/// "55 dk", "1 sa 10 dk"; null without both times.
String? sureMetni(DateTime? baslangic, DateTime? bitis) {
  if (baslangic == null || bitis == null || bitis.isBefore(baslangic)) return null;
  final dakika = (bitis.difference(baslangic).inSeconds / 60).round();
  if (dakika < 60) return '$dakika dk';
  return dakika % 60 == 0 ? '${dakika ~/ 60} sa' : '${dakika ~/ 60} sa ${dakika % 60} dk';
}

/// The line of a workout in a list: "12 set · 4.250 kg · 55 dk".
String ozetMetni(AntrenmanOzeti a) => [
      '${a.setSayisi} set',
      if (a.hacim > 0) hacimMetni(a.hacim),
      ?sureMetni(a.baslangic, a.bitis),
    ].join(' · ');

/// "Ara 31, 14:05" of a cached chart, Istanbul time.
String okunmaMetni(DateTime an) {
  final yerel = an.toUtc().add(istanbulFarki);
  return '${DateFormat('d MMM', 'tr').format(yerel)} ${saatMetni(an)}';
}
