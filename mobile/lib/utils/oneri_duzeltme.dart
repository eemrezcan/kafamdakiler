/// "Düzelt" before Kur, and the line that says what was set up: the same rules as the web's `OneriDuzeltme`
/// (backend/Pages/OneriDuzeltme.cs). Which of title, day and time a kind has, and under which names, is all this knows;
/// the corrected payload is checked by the server when it is applied.
library;

import '../data/models/eylem.dart';

const _hatirlatici = 'hatirlatici-kur';
const _plan = 'plan-ekle';
const _gorev = 'gorev-ekle';
const _takvimEkle = 'takvim-ekle';
const _takvimTasi = 'takvim-tasi';

/// Null: the kind has no such field. An empty text: it has one and nothing is in it.
class OneriAlanlari {
  const OneriAlanlari({this.baslik, this.gun, this.saat, this.gunEtiketi = 'Gün'});

  final String? baslik;

  /// "2030-01-31".
  final String? gun;

  /// "14:30".
  final String? saat;
  final String gunEtiketi;

  bool get varMi => baslik != null || gun != null || saat != null;
}

OneriAlanlari oneriAlanlari(Eylem e) {
  final y = e.yuk;
  switch (e.tur) {
    case _hatirlatici:
      final saat = _metin(y, 'saat');
      return OneriAlanlari(baslik: _metin(y, 'baslik'), gun: _metin(y, 'gun'), saat: saat.length >= 5 ? saat.substring(0, 5) : saat);
    case _plan:
      return OneriAlanlari(baslik: _metin(y, 'metin'), gun: _metin(y, 'gun'));
    case _gorev:
      return OneriAlanlari(baslik: _metin(y, 'baslik'), gun: _metin(y, 'bitis'), gunEtiketi: 'Bitiş');
    case _takvimEkle || _takvimTasi:
      final baslik = e.tur == _takvimEkle ? _metin(y, 'baslik') : null;
      if (y['tumGun'] == true) return OneriAlanlari(baslik: baslik, gun: _metin(y, 'gun'));
      final an = _An.coz(_metin(y, 'baslangic'));
      return OneriAlanlari(baslik: baslik, gun: an?.gun ?? '', saat: an?.saat ?? '');
    default:
      return const OneriAlanlari();
  }
}

/// What was set up, in one line. The summary is written when the suggestion arrives, so after a correction it still says
/// the old thing: when it no longer holds what the payload says, the line is made from the payload.
String kurulanMetni(Eylem e) {
  final a = oneriAlanlari(e);
  if ([a.baslik ?? '', a.gun ?? '', a.saat ?? ''].every(e.ozet.contains)) return okunurMetin(e.ozet);
  final zaman = '${a.gun ?? ''} ${a.saat ?? ''}'.trim();
  final baslik = (a.baslik == null || a.baslik!.isEmpty) ? e.ozet : a.baslik!;
  return okunurMetin(zaman.isEmpty ? baslik : '$baslik ($zaman)');
}

const _aylar = ['Oca', 'Şub', 'Mar', 'Nis', 'May', 'Haz', 'Tem', 'Ağu', 'Eyl', 'Eki', 'Kas', 'Ara'];
final _gunDeseni = RegExp(r'\b\d{4}-\d{2}-\d{2}\b');

/// A stored text with its days as a person reads them: "2027-01-12 10:00" becomes "12 Oca 2027 10:00".
String okunurMetin(String metin) => metin.replaceAllMapped(_gunDeseni, (m) {
      final gun = _gunCoz(m[0]!);
      return gun == null ? m[0]! : '${gun.day} ${_aylar[gun.month - 1]} ${gun.year}';
    });

/// The payload with what the person changed; null when nothing differs, so the stored one is applied. A value left out
/// (null) is not a change; an emptied one is, and the kind's own check says whether it may be empty.
Map<String, dynamic>? duzeltilmisYuk(Eylem e, {String? baslik, String? gun, String? saat}) {
  final eski = oneriAlanlari(e);
  String? degisen(String? alan, String? yeni) => alan == null || yeni?.trim() == alan ? null : yeni?.trim();
  baslik = degisen(eski.baslik, baslik);
  gun = degisen(eski.gun, gun);
  saat = degisen(eski.saat, saat);
  if (baslik == null && gun == null && saat == null) return null;

  final y = Map<String, dynamic>.of(e.yuk);
  if (baslik != null) y[e.tur == _plan ? 'metin' : 'baslik'] = baslik;
  switch (e.tur) {
    case _hatirlatici:
      _yaz(y, 'gun', gun);
      _yaz(y, 'saat', saat == null || saat.isEmpty ? saat : '$saat:00');
    case _plan:
      _yaz(y, 'gun', gun);
    case _gorev:
      _yaz(y, 'bitis', gun);
    case _takvimEkle || _takvimTasi:
      _etkinlikZamani(y, gun, saat);
  }
  return y;
}

/// A moved start takes the end with it, so the event keeps its length (and its offset).
void _etkinlikZamani(Map<String, dynamic> y, String? gun, String? saat) {
  if (gun == null && saat == null) return;
  if (y['tumGun'] == true) {
    final eskiGun = _gunCoz(_metin(y, 'gun'));
    final yeniGun = _gunCoz(gun ?? '');
    final son = _gunCoz(_metin(y, 'bitisGunu'));
    if (eskiGun != null && yeniGun != null && son != null) y['bitisGunu'] = _gunMetni(son.add(yeniGun.difference(eskiGun)));
    _yaz(y, 'gun', gun);
    return;
  }

  final bas = _An.coz(_metin(y, 'baslangic'));
  if (bas == null) return;
  final tarih = gun ?? bas.gun;
  final saatMetni = saat ?? bas.saat;
  final yeni = _gunCoz(tarih) != null && RegExp(r'^([01]\d|2[0-3]):[0-5]\d$').hasMatch(saatMetni)
      ? _An.coz('${tarih}T$saatMetni:00${bas.ofset}')
      : null;
  if (yeni == null) {
    // Written as it is, so the server refuses it with its own sentence.
    y['baslangic'] = '${tarih}T$saatMetni';
    return;
  }
  y['baslangic'] = yeni.metin;
  final bitis = _An.coz(_metin(y, 'bitis'));
  if (bitis != null) y['bitis'] = yeni.ekle(bitis.an.difference(bas.an)).metin;
}

void _yaz(Map<String, dynamic> y, String ad, String? deger) {
  if (deger == null) return;
  if (deger.isEmpty) {
    y.remove(ad);
  } else {
    y[ad] = deger;
  }
}

String _metin(Map<String, dynamic> y, String ad) => y[ad] is String ? y[ad] as String : '';

DateTime? _gunCoz(String metin) {
  if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(metin)) return null;
  final g = DateTime.tryParse('${metin}T00:00:00Z');
  return g == null || _gunMetni(g) != metin ? null : g;
}

String _iki(int sayi) => sayi.toString().padLeft(2, '0');

String _gunMetni(DateTime g) => '${g.year.toString().padLeft(4, '0')}-${_iki(g.month)}-${_iki(g.day)}';

/// A moment as it is written, with its own offset; `DateTime.parse` alone would turn it into UTC and lose the clock the
/// person reads.
class _An {
  const _An(this.yerel, this.ofset);

  /// The written clock, kept as a UTC value so it can be moved without a time zone.
  final DateTime yerel;

  /// "+03:00", "Z" written as "+00:00", or empty when the text had none.
  final String ofset;

  static final _desen = RegExp(r'^(\d{4}-\d{2}-\d{2})[T ](\d{2}:\d{2}(?::\d{2})?)(?:\.\d+)?(Z|[+-]\d{2}:?\d{2})?$');

  static _An? coz(String metin) {
    final m = _desen.firstMatch(metin);
    if (m == null) return null;
    final yerel = DateTime.tryParse('${m[1]}T${m[2]}Z');
    if (yerel == null) return null;
    final ham = m[3] ?? '';
    final ofset = ham == 'Z' ? '+00:00' : (ham.length == 5 ? '${ham.substring(0, 3)}:${ham.substring(3)}' : ham);
    return _An(yerel, ofset);
  }

  String get gun => _gunMetni(yerel);
  String get saat => '${_iki(yerel.hour)}:${_iki(yerel.minute)}';
  String get metin => '${gun}T$saat:${_iki(yerel.second)}$ofset';

  /// The instant it names.
  DateTime get an {
    if (ofset.isEmpty) return yerel;
    final dakika = int.parse(ofset.substring(1, 3)) * 60 + int.parse(ofset.substring(4));
    return yerel.subtract(Duration(minutes: ofset.startsWith('-') ? -dakika : dakika));
  }

  _An ekle(Duration sure) => _An(yerel.add(sure), ofset);
}
