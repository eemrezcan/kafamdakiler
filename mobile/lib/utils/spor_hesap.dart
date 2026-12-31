/// The rules the phone needs while it is offline: the same as the server's (backend/Spor/SporHesap.cs and
/// AntrenmanIslemleri.cs, K-0048). The server stays the judge; these only keep the screen right until it answers.
library;

import '../data/models/spor.dart';

const enCokSet = 20;
const enCokIsinma = 10;
const enCokHedefTekrar = 100;
const enCokTekrar = 1000;
const enCokSaniye = 3600;
const enCokAntrenmanKilosu = 1000.0;

/// How many working sets an exercise added by hand starts with when it was never done.
const varsayilanSet = 3;

/// More than an hour after the last confirmed set, that set's time is when the workout ended.
const unutmaSuresi = Duration(minutes: 60);

DateTime bitisAni(DateTime basildi, DateTime sonOnay) => basildi.difference(sonOnay) > unutmaSuresi ? sonOnay : basildi;

double _yuvarla(double sayi) => (sayi * 100).round() / 100;

/// Weight times reps over the confirmed working sets that have both; a single dumbbell's weight counts twice.
double hacim(Antrenman a) {
  var toplam = 0.0;
  for (final h in a.hareketler) {
    for (final s in h.setler) {
      final kilo = s.kilo, tekrar = s.tekrar;
      if (!s.isinma && s.onaylandi && kilo != null && tekrar != null) toplam += kilo * tekrar * (h.tekDambil ? 2 : 1);
    }
  }
  return _yuvarla(toplam);
}

/// Confirmed working sets.
int setSayisi(Antrenman a) => [for (final h in a.hareketler) for (final s in h.setler) if (s.onaylandi && !s.isinma) s].length;

/// Sets that were confirmed, warm-ups too: without one the workout is not kept.
int onayliSayisi(Antrenman a) => [for (final h in a.hareketler) for (final s in h.setler) if (s.onaylandi) s].length;

/// What finishing would throw away (a skipped exercise is not counted).
int onaysizSayisi(Antrenman a) =>
    [for (final h in a.hareketler) if (!h.atlandi) for (final s in h.setler) if (!s.onaylandi) s].length;

/// The how-manieth row of its exercise [h] is among [satirlar], from 0 (K-0048/m16: an exercise done twice in a day).
int satirNo(List<AntrenmanHareketi> satirlar, AntrenmanHareketi h) =>
    satirlar.where((x) => x.hareketId == h.hareketId && x.id != h.id && x.sira < h.sira).length;

/// Warm-ups first, then in the order they were added.
List<AntrenmanSeti> sirali(Iterable<AntrenmanSeti> setler) => setler.toList()
  ..sort((a, b) => a.isinma == b.isinma ? a.sira.compareTo(b.sira) : (a.isinma ? -1 : 1));

/// Whether the exercises or set counts differ from the planned day. Order does not count, and neither does an exercise of
/// the day that was skipped.
bool yapiDegisti(Antrenman a, AntrenmanGunu gun) {
  final beklenen = [
    for (final h in gun.hareketler)
      if (!h.hareketArsivlendi) (h.hareketId, h.setSayisi, h.isinmaSayisi),
  ];
  final yapilan = [
    for (final h in a.hareketler)
      if (!h.atlandi && h.setler.isNotEmpty)
        (h.hareketId, h.setler.where((s) => !s.isinma).length, h.setler.where((s) => s.isinma).length),
  ];
  for (final atlanan in a.hareketler.where((h) => h.atlandi)) {
    final i = beklenen.indexWhere((g) => g.$1 == atlanan.hareketId);
    if (i >= 0 && beklenen.where((g) => g.$1 == atlanan.hareketId).length > yapilan.where((y) => y.$1 == atlanan.hareketId).length) {
      beklenen.removeAt(i);
    }
  }
  String anahtar((String, int, int) x) => '${x.$1}/${x.$2}/${x.$3}';
  final bir = beklenen.map(anahtar).toList()..sort();
  final iki = yapilan.map(anahtar).toList()..sort();
  if (bir.length != iki.length) return true;
  for (var i = 0; i < bir.length; i++) {
    if (bir[i] != iki[i]) return true;
  }
  return false;
}

/// The day after "Günü de güncelle": the workout's exercises and set counts, the day's own targets where it had them. What
/// was only left out today (skipped, or archived and so never started) stays at its old place.
AntrenmanGunu gunuYaz(AntrenmanGunu gun, Antrenman a) {
  final satirlar = [...a.hareketler]..sort((x, y) => x.sira.compareTo(y.sira));
  final yeni = <GunHareketi>[];
  for (final h in satirlar.where((h) => !h.atlandi)) {
    final calisma = h.setler.where((s) => !s.isinma).length;
    if (calisma == 0) continue;
    final ayni = gun.hareketler.where((e) => e.hareketId == h.hareketId).toList();
    final no = satirNo(satirlar, h);
    final eski = no < ayni.length ? ayni[no] : ayni.firstOrNull;
    final sure = h.tur == HareketTuru.sure;
    final sinir = sure ? enCokSaniye : enCokHedefTekrar;
    final yapilan = [
      for (final s in h.setler)
        if (!s.isinma && (sure ? s.saniye : s.tekrar) != null) (sure ? s.saniye : s.tekrar)!,
    ]..sort();
    final alt = (eski?.tekrarAlt ?? h.tekrarAlt ?? yapilan.firstOrNull ?? (sure ? 30 : 8)).clamp(1, sinir);
    final ust = (eski?.tekrarUst ?? h.tekrarUst ?? yapilan.lastOrNull ?? (sure ? 60 : 12)).clamp(alt, sinir);
    final isinma = h.setler.where((s) => s.isinma).length;
    yeni.add(GunHareketi(
      id: no < ayni.length ? eski?.id : null,
      hareketId: h.hareketId,
      hareketAdi: h.ad,
      tur: h.tur,
      setSayisi: calisma > enCokSet ? enCokSet : calisma,
      tekrarAlt: alt,
      tekrarUst: ust,
      isinmaSayisi: isinma > enCokIsinma ? enCokIsinma : isinma,
    ));
  }

  final atlanan = {for (final h in satirlar) if (h.atlandi) (h.hareketId, satirNo(satirlar, h))};
  for (var i = 0; i < gun.hareketler.length; i++) {
    final eski = gun.hareketler[i];
    final kalir = eski.hareketArsivlendi ||
        atlanan.contains((eski.hareketId, gun.hareketler.take(i).where((e) => e.hareketId == eski.hareketId).length));
    if (!kalir ||
        yeni.where((y) => y.hareketId == eski.hareketId).length >= gun.hareketler.where((e) => e.hareketId == eski.hareketId).length) {
      continue;
    }
    yeni.insert(i < yeni.length ? i : yeni.length, eski);
  }

  return AntrenmanGunu(id: gun.id, ad: gun.ad, sira: gun.sira, arsivlendi: gun.arsivlendi, kullanildi: true, hareketler: yeni);
}

/// The days take turns: the first active day after [sonGunId], going back to the start. [gunler] in order.
String? siradakiGun(List<AntrenmanGunu> gunler, String? sonGunId) {
  final son = gunler.indexWhere((g) => g.id == sonGunId);
  for (var k = 1; k <= gunler.length; k++) {
    final aday = gunler[(son + k) % gunler.length];
    if (!aday.arsivlendi) return aday.id;
  }
  return null;
}

/// Newer first: by day, then by the start.
int yeniOnce(Antrenman a, Antrenman b) {
  final gun = b.gun.compareTo(a.gun);
  if (gun != 0) return gun;
  return (b.baslangic ?? b.gun).compareTo(a.baslangic ?? a.gun);
}

/// The confirmed sets of the [no]th row of [hareketId] in [a], counting the rows that have one; warm-ups first. Empty when
/// there is no such row.
List<AntrenmanSeti> onaylilar(Antrenman a, String hareketId, [int no = 0]) {
  final satirlar = [
    for (final h in a.hareketler)
      if (h.hareketId == hareketId && h.setler.any((s) => s.onaylandi)) h,
  ]..sort((x, y) => x.sira.compareTo(y.sira));
  return no < satirlar.length ? sirali(satirlar[no].setler.where((s) => s.onaylandi)) : [];
}

/// The workout among [adaylar] (newest first) the [no]th row of an exercise reads: one of the same planned day when there
/// is one, and the newest of those with such a row, else with a first row.
({Antrenman antrenman, List<AntrenmanSeti> setler})? kaynakSatir(List<Antrenman> adaylar, String hareketId, String? gunId, int no) {
  final yapan = adaylar.where((a) => onaylilar(a, hareketId).isNotEmpty).toList();
  final ayniGun = gunId == null ? <Antrenman>[] : yapan.where((a) => a.gunId == gunId).toList();
  final secilecek = ayniGun.isNotEmpty ? ayniGun : yapan;
  for (final n in {no, 0}) {
    for (final a in secilecek) {
      final setler = onaylilar(a, hareketId, n);
      if (setler.isNotEmpty) return (antrenman: a, setler: setler);
    }
  }
  return null;
}

/// "Geçen sefer" out of one row of a workout: its working sets; null when it has none.
GecenSefer? gecenSeferi(Antrenman a, List<AntrenmanSeti> onayli) {
  final setler = [
    for (final s in onayli)
      if (!s.isinma) GecenSet(kilo: s.kilo, tekrar: s.tekrar, saniye: s.saniye),
  ];
  return setler.isEmpty ? null : GecenSefer(antrenmanId: a.id, gun: a.gun, setler: setler);
}

/// The values a set starts with, out of the sets of the last time ([kaynak]): the same place among its kind, else the last of
/// its kind. Without one the weight stays empty and the reps are the lower target.
({double? kilo, int? tekrar, int? saniye}) setDegeri(
  List<AntrenmanSeti> kaynak, {
  required bool isinma,
  required int sira,
  required HareketTuru tur,
  int? hedef,
}) {
  final ayni = kaynak.where((s) => s.isinma == isinma).toList();
  final s = sira < ayni.length ? ayni[sira] : ayni.lastOrNull;
  return tur == HareketTuru.sure
      ? (kilo: s?.kilo, tekrar: null, saniye: s?.saniye ?? hedef)
      : (kilo: s?.kilo, tekrar: s?.tekrar ?? hedef, saniye: null);
}

/// "Artır" of the server's suggestion: every planned working set of the last time at one weight and up to the upper target.
Oneri? artirOnerisi(AntrenmanHareketi h, GecenSefer gecen) {
  final ust = h.tekrarUst;
  if (h.tur == HareketTuru.sure || ust == null || gecen.setler.isEmpty) return null;
  final kilo = gecen.setler.first.kilo;
  if (kilo == null || gecen.setler.length < (h.hedefSet ?? 1)) return null;
  if (gecen.setler.any((s) => s.kilo != kilo || (s.tekrar ?? 0) < ust)) return null;
  final yeni = _yuvarla(kilo + h.artisAdimi);
  return yeni > enCokAntrenmanKilosu ? null : Oneri(kilo: yeni, artir: true);
}

bool _ayniSefer(GecenSefer? a, GecenSefer? b) =>
    a != null &&
    b != null &&
    a.antrenmanId == b.antrenmanId &&
    a.setler.length == b.setler.length &&
    [for (var i = 0; i < a.setler.length; i++) i]
        .every((i) => a.setler[i].kilo == b.setler[i].kilo && a.setler[i].tekrar == b.setler[i].tekrar && a.setler[i].saniye == b.setler[i].saniye);

/// Lays the finished workouts the phone holds ([yerel], newest first) over a prepared one: what the server did not know when
/// it prepared it. Each row of an exercise reads the same row of the past, of the same day when there is one (K-0048/m16),
/// and takes "geçen sefer" and the values from it.
void yerelGecmisiUygula(Antrenman hazir, List<Antrenman> yerel) {
  final adaylar = yerel.where((a) => a.id != hazir.id).toList();
  // What the server prepared, before anything here changes it.
  final hazirlanan = {for (final h in hazir.hareketler) h.id: h.gecenSefer};
  for (final h in hazir.hareketler) {
    final no = satirNo(hazir.hareketler, h);
    var kaynak = kaynakSatir(adaylar, h.hareketId, hazir.gunId, no);
    if (kaynak == null) continue;
    final gecen = h.gecenSefer;
    final sahibi = kaynak.antrenman;
    // Another day's workout only speaks when the server knew no earlier time at all.
    if (hazir.gunId != null && sahibi.gunId != hazir.gunId && gecen != null) continue;
    // A first row here does not replace what the server has of a later row (the server's later row read the first one
    // only when both prepared rows say the same).
    if (no > 0 && onaylilar(sahibi, h.hareketId, no).isEmpty) {
      final ilk = hazir.hareketler.firstWhere((x) => x.hareketId == h.hareketId && satirNo(hazir.hareketler, x) == 0);
      if (gecen != null && !_ayniSefer(gecen, hazirlanan[ilk.id])) continue;
    }
    // What the server prepared may already be newer (another device).
    if (gecen != null && gecen.antrenmanId != sahibi.id && gecen.gun.isAfter(sahibi.gun)) continue;

    var isinma = 0, calisma = 0;
    for (final s in h.setler) {
      final sira = s.isinma ? isinma++ : calisma++;
      // A kind the last time did not have keeps what the server prepared.
      if (s.onaylandi || !kaynak.setler.any((k) => k.isinma == s.isinma)) continue;
      final d = setDegeri(kaynak.setler, isinma: s.isinma, sira: sira, tur: h.tur, hedef: h.tekrarAlt);
      s
        ..kilo = d.kilo
        ..tekrar = d.tekrar
        ..saniye = d.saniye;
    }
    h.gecenSefer = gecenSeferi(sahibi, kaynak.setler) ?? h.gecenSefer;
    h.oneri = h.gecenSefer == null ? null : artirOnerisi(h, h.gecenSefer!);
  }
}

/// The sentence of a value that cannot be written, or null. A confirmed set also needs what its type is about.
String? degerHatasi(HareketTuru tur, AntrenmanSeti s, {required bool onayli}) {
  final kilo = s.kilo;
  if (kilo != null && (kilo < 0 || kilo > enCokAntrenmanKilosu || !enCokIkiHane(kilo))) {
    return 'Kilo 0 ile 1000 arasında, en çok iki ondalıklı olmalı.';
  }
  final tekrar = s.tekrar;
  if (tekrar != null && (tekrar < 1 || tekrar > enCokTekrar)) return 'Tekrar 1 ile 1000 arasında olmalı.';
  final saniye = s.saniye;
  if (saniye != null && (saniye < 1 || saniye > enCokSaniye)) return 'Süre 1 ile 3600 saniye arasında olmalı.';
  if (!onayli) return null;
  if (tur == HareketTuru.sure) return saniye == null ? 'Süreyi yaz.' : null;
  if (tur == HareketTuru.agirlik && kilo == null) return 'Kiloyu yaz.';
  return tekrar == null ? 'Tekrar sayısını yaz.' : null;
}

bool enCokIkiHane(double sayi) => (sayi * 100 - (sayi * 100).round()).abs() < 1e-6;
