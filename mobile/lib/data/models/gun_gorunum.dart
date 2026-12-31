import 'package:json_annotation/json_annotation.dart';

import 'enums.dart';
import 'hatirlatici.dart';
import 'tarih_donusturucu.dart';

part 'gun_gorunum.g.dart';

// The day view of the UI revision (K-0024, docs-yerel/planlar/ui-revizyon/sozlesme.md §1-§5): `GET /api/gun/{tarih}`, the calendar
// range, the new-item body and the day capacity setting. Only the fields the screens use.

/// How long a day is in minutes, shown as "7 sa 20 dk".
String sureMetni(int dakika) {
  if (dakika <= 0) return '0 dk';
  final s = dakika ~/ 60;
  final d = dakika % 60;
  if (s == 0) return '$d dk';
  if (d == 0) return '$s sa';
  return '$s sa $d dk';
}

/// "09:30" as minutes since midnight; null for no value or a value that is not an hour.
int? saatDakika(String? saat) {
  if (saat == null) return null;
  final p = saat.split(':');
  if (p.length < 2) return null;
  final s = int.tryParse(p[0]);
  final d = int.tryParse(p[1]);
  return s == null || d == null ? null : s * 60 + d;
}

/// Minutes since midnight as "09:30".
String dakikaSaat(int dakika) {
  final d = dakika.clamp(0, 24 * 60 - 1);
  return '${(d ~/ 60).toString().padLeft(2, '0')}:${(d % 60).toString().padLeft(2, '0')}';
}

/// How a priority word orders: 0 first. A row without one counts as normal.
int oncelikSirasi(String? oncelik) => switch (oncelik) { 'yuksek' => 0, 'dusuk' => 2, _ => 1 };

/// `GunYukuDto`: open work against the capacity of the day.
@JsonSerializable()
class GunYuku {
  const GunYuku({
    this.acikTahminDk = 0,
    this.etkinlikDk = 0,
    this.kapasiteDk = 0,
    this.asimDk = 0,
    this.bosDk = 0,
    this.tahminsizSayi = 0,
  });

  final int acikTahminDk;
  final int etkinlikDk;
  final int kapasiteDk;
  final int asimDk;
  final int bosDk;
  final int tahminsizSayi;

  /// Estimates and events together, as the bar shows them.
  int get toplamDk => acikTahminDk + etkinlikDk;

  /// The same numbers worked out again from the open items, for the screen after a queued write moved something.
  GunYuku yenidenHesapla({required int acikTahminDk, required int tahminsizSayi}) {
    final toplam = acikTahminDk + etkinlikDk;
    return GunYuku(
      acikTahminDk: acikTahminDk,
      etkinlikDk: etkinlikDk,
      kapasiteDk: kapasiteDk,
      asimDk: toplam > kapasiteDk ? toplam - kapasiteDk : 0,
      bosDk: kapasiteDk > toplam ? kapasiteDk - toplam : 0,
      tahminsizSayi: tahminsizSayi,
    );
  }

  factory GunYuku.fromJson(Map<String, dynamic> json) => _$GunYukuFromJson(json);
  Map<String, dynamic> toJson() => _$GunYukuToJson(this);
}

/// `DundenKalanDto`: an item yesterday's plan left open.
@JsonSerializable()
class DundenKalan {
  const DundenKalan({required this.maddeId, required this.baslik, this.tahminDk, this.proje, this.projeAdi, this.gun});

  final String maddeId;
  final String baslik;
  final int? tahminDk;
  final String? proje;

  /// The project's name; null from an older server.
  final String? projeAdi;

  /// The day it was on.
  @NullableTarihDonusturucu()
  final DateTime? gun;

  factory DundenKalan.fromJson(Map<String, dynamic> json) => _$DundenKalanFromJson(json);
  Map<String, dynamic> toJson() => _$DundenKalanToJson(this);
}

/// `HatirlaticiOzetDto`: the reminder tied to an item.
@JsonSerializable()
class HatirlaticiOzet {
  const HatirlaticiOzet({
    required this.id,
    this.saat,
    this.tekrar = Tekrar.yok,
    this.gunler,
    this.acil = false,
    this.israrli = false,
    this.onceGun = 0,
  });

  final String id;

  /// "HH:mm".
  final String? saat;
  final Tekrar tekrar;
  final List<HaftaGunu>? gunler;
  final bool acil;
  final bool israrli;
  final int onceGun;

  factory HatirlaticiOzet.fromJson(Map<String, dynamic> json) => _$HatirlaticiOzetFromJson(json);
  Map<String, dynamic> toJson() => _$HatirlaticiOzetToJson(this);
}

/// The four kinds of row in the one list: a plan item, a task, a reminder and a calendar event.
enum YapilacakTuru {
  @JsonValue('plan')
  plan,
  @JsonValue('gorev')
  gorev,
  @JsonValue('hatirlatici')
  hatirlatici,
  @JsonValue('etkinlik')
  etkinlik,
}

/// The answer to "Tamamen mi, bugünlük mü?" on a tick of something that hangs on a task (K-0046/m03). The names are the wire values.
enum TikSecimi { tamamen, bugunluk }

/// Whether a tick asks first: an open item on a task, and not a repeating reminder (that one never finishes its task).
bool tikSorulur(Yapilacak o) =>
    !o.yapildi && o.gorevKimligi != null && (o.tur != YapilacakTuru.hatirlatici || o.hatirlatici?.tekrar == Tekrar.yok);

/// `YapilacakDto`: one row of the day list. [kimlik] is typed by a prefix: `m:` plan item, `g:` task, `h:` reminder, `e:`
/// event (and, on the phone only, [yerelOnek] for an item added offline that has no id yet).
@JsonSerializable()
class Yapilacak {
  const Yapilacak({
    required this.kimlik,
    required this.tur,
    required this.baslik,
    this.saat,
    this.bitisSaati,
    this.tumGun = false,
    this.tahminDk,
    this.sureDk,
    this.durum = 'acik',
    this.proje,
    this.projeAdi,
    this.gecikmeGun,
    this.hatirlatici,
    this.maddeId,
    this.gorevKimligi,
    this.hatirlaticiId,
    this.etkinlikId,
    this.yer,
    this.tarih,
    this.tahminKimden,
    this.oncelik,
  });

  static const yerelOnek = 'yerel:';

  final String kimlik;
  final YapilacakTuru tur;
  final String baslik;
  final String? saat;
  final String? bitisSaati;
  final bool tumGun;
  final int? tahminDk;
  final int? sureDk;

  /// "acik" or "yapildi".
  final String durum;
  final String? proje;

  /// The project's name; [proje] is its id. Null from an older server.
  final String? projeAdi;
  final int? gecikmeGun;
  final HatirlaticiOzet? hatirlatici;
  final String? maddeId;
  final String? gorevKimligi;
  final String? hatirlaticiId;
  final String? etkinlikId;
  final String? yer;

  /// The day of the row (sözleşme E1); the upcoming rows name theirs.
  @NullableTarihDonusturucu()
  final DateTime? tarih;

  /// Who gave [tahminDk]: "kisi" or "claude" (null without an estimate).
  final String? tahminKimden;

  /// "yuksek", "normal" or "dusuk": a plan item's own priority, a task's from the brain (null for a reminder and an event).
  final String? oncelik;

  /// What the screens show for the project.
  String? get projeGorunen => projeAdi ?? proje;

  bool get yapildi => durum == 'yapildi';

  /// Events have no "yaptım".
  bool get yapilabilir => tur != YapilacakTuru.etkinlik;

  /// An item added on the phone that has not been sent yet: it can only be looked at until it is.
  bool get yerel => kimlik.startsWith(yerelOnek);

  /// A plan item of the app (not a task row, a reminder or an event): what can be edited, deleted and dragged.
  bool get yapilacakMi => tur == YapilacakTuru.plan;

  /// The row's own hour as minutes since midnight; null without one (or for an all-day event).
  int? get baslangicDk => tur == YapilacakTuru.etkinlik && tumGun ? null : saatDakika(saat);

  /// A plan item can be put in the day's order by hand while it has no hour and is open.
  bool get siralanabilir => yapilacakMi && !yerel && !yapildi && saat == null;

  /// A task or a plan item counts towards the load of the day while it is open.
  bool get yuke => !yapildi && (tur == YapilacakTuru.plan || tur == YapilacakTuru.gorev);

  Yapilacak copyWith({
    String? durum,
    String? baslik,
    String? saat,
    bool saatTemizle = false,
    int? tahminDk,
    bool tahminTemizle = false,
    int? sureDk,
    bool sureTemizle = false,
    String? proje,
    bool projeTemizle = false,
    String? oncelik,
    String? tahminKimden,
    HatirlaticiOzet? hatirlatici,
    bool hatirlaticiTemizle = false,
  }) =>
      Yapilacak(
        kimlik: kimlik,
        tur: tur,
        baslik: baslik ?? this.baslik,
        saat: saatTemizle ? null : (saat ?? this.saat),
        bitisSaati: bitisSaati,
        tumGun: tumGun,
        tahminDk: tahminTemizle ? null : (tahminDk ?? this.tahminDk),
        sureDk: sureTemizle ? null : (sureDk ?? this.sureDk),
        durum: durum ?? this.durum,
        proje: projeTemizle ? null : (proje ?? this.proje),
        // A changed project id makes the old name wrong.
        projeAdi: projeTemizle || (proje != null && proje != this.proje) ? null : projeAdi,
        gecikmeGun: gecikmeGun,
        hatirlatici: hatirlaticiTemizle ? null : (hatirlatici ?? this.hatirlatici),
        maddeId: maddeId,
        gorevKimligi: gorevKimligi,
        hatirlaticiId: hatirlaticiId,
        etkinlikId: etkinlikId,
        yer: yer,
        tarih: tarih,
        tahminKimden: tahminKimden ?? this.tahminKimden,
        oncelik: oncelik ?? this.oncelik,
      );

  factory Yapilacak.fromJson(Map<String, dynamic> json) => _$YapilacakFromJson(json);
  Map<String, dynamic> toJson() => _$YapilacakToJson(this);
}

/// The server's order of one day, worked out again on the phone for a row that was added, moved or edited before the server has
/// answered: what has an hour by the clock (an event before another row at the same minute), then late ones (the later first), all-day
/// events, the to-dos and tasks by priority and then the order they were in, and reminders without an hour last.
List<Yapilacak> gunSirala(Iterable<Yapilacak> ogeler) {
  int grup(Yapilacak o) => o.saat != null && !o.tumGun
      ? 0
      : o.gecikmeGun != null
          ? 1
          : o.tumGun
              ? 2
              : o.tur == YapilacakTuru.hatirlatici
                  ? 4
                  : 3;
  final liste = [for (final (i, o) in ogeler.indexed) (o: o, i: i)];
  liste.sort((a, b) {
    final ga = grup(a.o), gb = grup(b.o);
    if (ga != gb) return ga.compareTo(gb);
    if (ga == 0) {
      final c = a.o.saat!.compareTo(b.o.saat!);
      if (c != 0) return c;
    }
    final ea = a.o.tur == YapilacakTuru.etkinlik ? 0 : 1, eb = b.o.tur == YapilacakTuru.etkinlik ? 0 : 1;
    if (ea != eb) return ea.compareTo(eb);
    final gc = (b.o.gecikmeGun ?? 0).compareTo(a.o.gecikmeGun ?? 0);
    if (gc != 0) return gc;
    if (ga == 3) {
      final oc = oncelikSirasi(a.o.oncelik).compareTo(oncelikSirasi(b.o.oncelik));
      if (oc != 0) return oc;
    }
    return a.i.compareTo(b.i);
  });
  return [for (final x in liste) x.o];
}

/// `GunGorunumuDto.kaynaklar`: where the day's data came from, for the "okunamadı" notes.
@JsonSerializable()
class GunKaynaklari {
  const GunKaynaklari({this.plan = 'tamam', this.google = 'kapali', this.sonEsitleme});

  /// "yok", "tamam" or "okunamadi".
  final String plan;

  /// "kapali", "bagliDegil", "bagli" or "yenidenBaglan".
  final String google;
  final DateTime? sonEsitleme;

  factory GunKaynaklari.fromJson(Map<String, dynamic> json) => _$GunKaynaklariFromJson(json);
  Map<String, dynamic> toJson() => _$GunKaynaklariToJson(this);
}

/// `GunGorunumDto`: the one read behind Bugün and the day list of Takvim.
@JsonSerializable()
@TarihDonusturucu()
class GunGorunum {
  const GunGorunum({
    required this.tarih,
    this.bugun = false,
    this.kapandi = false,
    this.ozet,
    this.yuk = const GunYuku(),
    this.dundenKalanlar = const [],
    this.ogeler = const [],
    this.kaynaklar = const GunKaynaklari(),
  });

  final DateTime tarih;
  final bool bugun;
  final bool kapandi;

  /// One or two sentences from the assistant; null when it has nothing to say.
  final String? ozet;
  final GunYuku yuk;
  final List<DundenKalan> dundenKalanlar;
  final List<Yapilacak> ogeler;
  final GunKaynaklari kaynaklar;

  /// The open rows that count towards the load, the ones "Bir kısmını devret" offers.
  List<Yapilacak> get devredilebilir => [for (final o in ogeler) if (o.yuke && !o.yerel) o];

  int get acikSayi => ogeler.where((o) => o.yapilabilir && !o.yapildi).length;

  GunGorunum copyWith({
    GunYuku? yuk,
    List<DundenKalan>? dundenKalanlar,
    List<Yapilacak>? ogeler,
  }) =>
      GunGorunum(
        tarih: tarih,
        bugun: bugun,
        kapandi: kapandi,
        ozet: ozet,
        yuk: yuk ?? this.yuk,
        dundenKalanlar: dundenKalanlar ?? this.dundenKalanlar,
        ogeler: ogeler ?? this.ogeler,
        kaynaklar: kaynaklar,
      );

  factory GunGorunum.fromJson(Map<String, dynamic> json) => _$GunGorunumFromJson(json);
  Map<String, dynamic> toJson() => _$GunGorunumToJson(this);
}

/// `POST /api/gun/{tarih}/yaptim` answer: the row as it is now and the ids that closed with it (the chain of §1.2).
@JsonSerializable()
class YaptimYaniti {
  const YaptimYaniti({required this.oge, this.zincir = const [], this.zincirHatasi});

  final Yapilacak oge;
  final List<String> zincir;

  /// The tick is saved, but something tied to it was not done (the task could not be finished in the brain).
  final String? zincirHatasi;

  factory YaptimYaniti.fromJson(Map<String, dynamic> json) => _$YaptimYanitiFromJson(json);
  Map<String, dynamic> toJson() => _$YaptimYanitiToJson(this);
}

/// `TakvimGunuDto.sayilar`.
@JsonSerializable()
class TakvimSayilari {
  const TakvimSayilari({this.plan = 0, this.gorev = 0, this.hatirlatici = 0, this.etkinlik = 0});

  final int plan;
  final int gorev;
  final int hatirlatici;
  final int etkinlik;

  int get toplam => plan + gorev + hatirlatici + etkinlik;

  factory TakvimSayilari.fromJson(Map<String, dynamic> json) => _$TakvimSayilariFromJson(json);
  Map<String, dynamic> toJson() => _$TakvimSayilariToJson(this);
}

/// `TakvimGunuDto`: a day's dots on the week strip and the month grid.
@JsonSerializable()
@TarihDonusturucu()
class TakvimGunu {
  const TakvimGunu({required this.tarih, this.sayilar = const TakvimSayilari(), this.yukAsimi = false});

  final DateTime tarih;
  final TakvimSayilari sayilar;
  final bool yukAsimi;

  factory TakvimGunu.fromJson(Map<String, dynamic> json) => _$TakvimGunuFromJson(json);
  Map<String, dynamic> toJson() => _$TakvimGunuToJson(this);
}

/// `TakvimAraligiDto`: the days of a range (at most 42) and the upcoming items.
@JsonSerializable()
class TakvimAraligi {
  const TakvimAraligi({this.gunler = const [], this.yaklasan = const []});

  final List<TakvimGunu> gunler;
  final List<Yapilacak> yaklasan;

  TakvimGunu? gun(DateTime tarih) {
    for (final g in gunler) {
      if (g.tarih.year == tarih.year && g.tarih.month == tarih.month && g.tarih.day == tarih.day) return g;
    }
    return null;
  }

  factory TakvimAraligi.fromJson(Map<String, dynamic> json) => _$TakvimAraligiFromJson(json);
  Map<String, dynamic> toJson() => _$TakvimAraligiToJson(this);
}

/// The reminder part of the new-item body and of the shortcut on an item (`HatirlaticiYazDto`'s hour, repeat, days, urgent,
/// nagging and "days before" fields).
@JsonSerializable(includeIfNull: false)
class HatirlaticiGovde {
  const HatirlaticiGovde({
    this.saat,
    this.tekrar = Tekrar.yok,
    this.gunler,
    this.acil = false,
    this.israrli = false,
    this.onceGun = 0,
  });

  /// "HH:mm"; null falls back to the item's hour, then the default morning hour on the server.
  final String? saat;
  final Tekrar tekrar;

  /// The weekdays of a weekly repeat, written like the habit's `gunler`; empty means the day's own weekday.
  final List<HaftaGunu>? gunler;
  final bool acil;
  final bool israrli;
  final int onceGun;

  factory HatirlaticiGovde.fromJson(Map<String, dynamic> json) => _$HatirlaticiGovdeFromJson(json);
  Map<String, dynamic> toJson() => _$HatirlaticiGovdeToJson(this);
}

/// Body of `POST /api/gun/{tarih}/ogeler` (the "yapılacak" form). [oncelik] left out: the tied task's, else normal.
@JsonSerializable(includeIfNull: false)
class YeniOgeYaz {
  const YeniOgeYaz({
    required this.baslik,
    this.saat,
    this.tahminDk,
    this.proje,
    this.oncelik,
    this.gorevKimligi,
    this.hatirlatici,
    this.projeAdi,
  });

  final String baslik;
  final String? saat;
  final int? tahminDk;
  final String? proje;
  final String? oncelik;
  final String? gorevKimligi;
  final HatirlaticiGovde? hatirlatici;

  /// Only for the phone's own copy of the row until the write is sent (the server reads the name itself).
  final String? projeAdi;

  factory YeniOgeYaz.fromJson(Map<String, dynamic> json) => _$YeniOgeYazFromJson(json);
  Map<String, dynamic> toJson() => _$YeniOgeYazToJson(this);

  /// What goes over the wire.
  Map<String, dynamic> govde() => toJson()..remove('projeAdi');
}

/// Body of `PUT /api/gun/{tarih}/ogeler/{kimlik}`: the fields are replaced as given, so a null clears the hour, the estimate, the
/// real time or the project (the nulls are sent). [oncelik] null leaves the priority as it is.
@JsonSerializable()
class OgeDuzenle {
  const OgeDuzenle({required this.baslik, this.saat, this.tahminDk, this.sureDk, this.proje, this.oncelik});

  final String baslik;
  final String? saat;
  final int? tahminDk;
  final int? sureDk;
  final String? proje;
  final String? oncelik;

  /// The edit that keeps everything of [o] as it is.
  factory OgeDuzenle.dan(Yapilacak o) =>
      OgeDuzenle(baslik: o.baslik, saat: o.saat, tahminDk: o.tahminDk, sureDk: o.sureDk, proje: o.proje, oncelik: o.oncelik);

  factory OgeDuzenle.fromJson(Map<String, dynamic> json) => _$OgeDuzenleFromJson(json);
  Map<String, dynamic> toJson() => _$OgeDuzenleToJson(this);
}

/// Body of `POST /api/gun/{tarih}/bugune-cek`: a task of the brain becomes a to-do of the day, tied to it. [baslik] is only for the
/// phone's own copy of the row until the write is sent (the server reads the title from the task).
@JsonSerializable(includeIfNull: false)
class BugunCekYaz {
  const BugunCekYaz({required this.gorevKimligi, this.saat, this.tahminDk, this.oncelik, this.baslik});

  final String gorevKimligi;
  final String? saat;
  final int? tahminDk;
  final String? oncelik;
  final String? baslik;

  factory BugunCekYaz.fromJson(Map<String, dynamic> json) => _$BugunCekYazFromJson(json);

  /// What goes over the wire.
  Map<String, dynamic> toJson() => _$BugunCekYazToJson(this);
  Map<String, dynamic> govde() => toJson()..remove('baslik');
}

/// `GET/PUT /api/ayarlar/gun`: minutes a day holds, on weekdays and at the weekend.
@JsonSerializable()
class GunAyari {
  const GunAyari({this.haftaIciDk = 360, this.haftaSonuDk = 180});

  final int haftaIciDk;
  final int haftaSonuDk;

  factory GunAyari.fromJson(Map<String, dynamic> json) => _$GunAyariFromJson(json);
  Map<String, dynamic> toJson() => _$GunAyariToJson(this);
}
