import 'dart:convert';

import '../../utils/aliskanlik_gunu.dart';
import '../../utils/gun_degeri.dart';
import '../models/aliskanlik.dart';
import '../models/enums.dart';
import '../models/oge.dart';
import '../models/oturum.dart';
import '../models/eylem.dart';
import '../models/gun_gorunum.dart';
import '../models/gun.dart';
import '../models/hatirlatici.dart';
import '../models/isler.dart';
import '../../utils/hatirlatici_islemleri.dart';
import '../models/yakalama.dart';
import '../services/database/app_database.dart';

/// Lays the writes that are still queued on the phone over a server (or
/// cached) habit list, so the screen shows them at once (optimistic update).
/// A cached "today" that belongs to an earlier day is shown as zero.
///
/// [bekleyenler] must be in queue order. [bugun] is the habit day of now.
List<Aliskanlik> bekleyenleriUygula(
  List<Aliskanlik> liste,
  List<BekleyenIslemlerData> bekleyenler,
  DateTime bugun,
) {
  return [for (final a in liste) _aliskanligaUygula(a, bekleyenler, bugun)];
}

Aliskanlik _aliskanligaUygula(Aliskanlik a, List<BekleyenIslemlerData> bekleyenler, DateTime bugun) {
  final eskiGun = a.bugun != null && a.bugun!.tarih != bugun;
  var miktar = a.bugun != null && !eskiGun ? a.bugun!.miktar : 0.0;
  var dakika = a.bugun != null && !eskiGun ? a.bugun!.dakika : null;
  var devam = a.devamEdenler;
  var degisti = eskiGun;

  for (final b in bekleyenler) {
    switch (b.tur) {
      case BekleyenTur.gunYaz when b.hedefId == a.id && tarihCoz(b.tarih!) == bugun:
        final g = GunYaz.fromJson(jsonDecode(b.govde) as Map<String, dynamic>);
        miktar = g.miktar;
        dakika = g.dakika;
        degisti = true;
      case BekleyenTur.gunSil when b.hedefId == a.id && tarihCoz(b.tarih!) == bugun:
        miktar = 0;
        dakika = null;
        degisti = true;
      case BekleyenTur.oturumEkle when devam.any((o) => o.id == b.hedefId):
        final o = OturumEkle.fromJson(jsonDecode(b.govde) as Map<String, dynamic>);
        final gun = aliskanlikGunu(o.baslangicAni ?? b.olusturulma);
        devam = [
          for (final x in devam)
            if (x.id == b.hedefId) _ozetiIlerlet(x, o.bitisKonum) else x,
        ];
        if (gun == bugun && o.baslangicKonum != null) {
          miktar += o.bitisKonum - o.baslangicKonum!;
          dakika = (dakika ?? 0) + (o.dakika ?? 0);
        }
        degisti = true;
      default:
        break;
    }
  }
  if (!degisti) return a;

  // A cache of an earlier day says nothing about whether the habit is planned today.
  final planli = eskiGun ? _planliMi(a, bugun) : a.bugunPlanli;
  final durum = BugunDurumu(
    tarih: bugun,
    miktar: miktar,
    dakika: dakika,
    deger: gunDegeri(olcu: a.olcu, hedefYonu: a.hedefYonu, hedef: a.gunlukHedef, miktar: miktar),
    planli: planli,
  );
  return a.copyWith(devamEdenler: devam, bugun: durum, sonGunler: _sonYediGun(a, durum));
}

/// The seven dots up to [bugun.tarih]: the cached days that are still inside the window, today taken from [bugun].
List<Gun> _sonYediGun(Aliskanlik a, BugunDurumu bugun) {
  final eski = {for (final g in a.sonGunler) g.tarih: g};
  return [
    for (var i = 6; i >= 1; i--)
      if (bugun.tarih.subtract(Duration(days: i)) case final t)
        eski[t] ?? Gun(tarih: t, miktar: 0, deger: 0, planli: _planliMi(a, t), guc: 0),
    Gun(tarih: bugun.tarih, miktar: bugun.miktar, dakika: bugun.dakika, deger: bugun.deger, planli: bugun.planli, guc: eski[bugun.tarih]?.guc ?? a.guc),
  ];
}

/// The server's rule: only "Belirli günler" has unplanned days.
bool _planliMi(Aliskanlik a, DateTime gun) =>
    a.siklik != Siklik.belirliGunler || (a.gunler ?? const <HaftaGunu>[]).contains(HaftaGunu.values[gun.weekday - 1]);

OgeOzet _ozetiIlerlet(OgeOzet o, double bitis) => o.copyWith(
      guncelKonum: bitis,
      ilerleme: o.toplam == null || o.toplam == 0 ? null : (bitis / o.toplam!).clamp(0, 1).toDouble(),
    );

/// Same for one item: the position moves to the last queued session's end.
Oge ogeyeBekleyenleriUygula(Oge oge, List<BekleyenIslemlerData> bekleyenler) {
  var konum = oge.guncelKonum;
  var degisti = false;
  for (final b in bekleyenler) {
    if (b.tur != BekleyenTur.oturumEkle || b.hedefId != oge.id) continue;
    konum = OturumEkle.fromJson(jsonDecode(b.govde) as Map<String, dynamic>).bitisKonum;
    degisti = true;
  }
  if (!degisti) return oge;
  final toplam = oge.toplam;
  return oge.copyWith(
    guncelKonum: konum,
    ilerleme: toplam == null || toplam == 0 ? null : (konum / toplam).clamp(0, 1).toDouble(),
  );
}

/// Lays the queued capture writes over the server's captures, newest first.
///
/// - A queued new capture is a row of its own ([YakalamaKonumu.telefonda]).
/// - A queued edit shows the new content; a queued delete hides the row.
/// - A capture that already went to the brain is never changed on the screen
///   (the server would refuse the write anyway); a finished one can still be
///   deleted or taken back ("Geri koy").
/// - A write the server refused ([BekleyenIslemlerData.hata]) is not applied;
///   its reason is attached to the row, so the list can show it.
///
/// [bekleyenler] holds the unsent entries, refused ones included, in queue order.
List<YakalamaSatiri> yakalamalaraBekleyenleriUygula(
  List<Yakalama> sunucu,
  List<BekleyenIslemlerData> bekleyenler,
) {
  final satirlar = <String, YakalamaSatiri>{
    for (final y in sunucu)
      y.id: YakalamaSatiri(
        id: y.id,
        metin: y.metin,
        fotografId: y.fotografId,
        hedef: y.hedef,
        konum: y.durum == YakalamaDurumu.bekliyor ? YakalamaKonumu.sunucuda : YakalamaKonumu.beyinde,
        islendi: y.durum == YakalamaDurumu.islendi,
        yakalandiAt: y.yakalandiAt,
        claudeBaksin: y.claudeBaksin,
        okuma: y.okuma,
        islendiAt: y.islendiAt,
      ),
  };

  YakalamaGovde govdesi(BekleyenIslemlerData b) => YakalamaGovde.fromJson(jsonDecode(b.govde) as Map<String, dynamic>);

  for (final b in bekleyenler) {
    final hedef = satirlar[b.hedefId];
    switch (b.tur) {
      case BekleyenTur.yakalamaEkle:
        final g = govdesi(b);
        satirlar[b.hedefId] = YakalamaSatiri(
          id: b.hedefId,
          metin: g.yaz.metin,
          fotografId: g.yaz.fotografId,
          fotografYolu: g.fotografYolu,
          hedef: g.yaz.hedef,
          konum: YakalamaKonumu.telefonda,
          islendi: false,
          yakalandiAt: g.yaz.yakalandiAt,
          claudeBaksin: g.yaz.claudeBaksin,
          hata: b.hata,
        );
      case BekleyenTur.yakalamaGuncelle when hedef != null && hedef.degistirilebilir:
        if (b.hata != null) {
          satirlar[b.hedefId] = hedef.copyWith(hata: b.hata);
          break;
        }
        final g = govdesi(b);
        satirlar[b.hedefId] = hedef.copyWith(
          metin: g.yaz.metin,
          metinSil: g.yaz.metin == null,
          fotografSil: g.yaz.fotografId == null && g.fotografYolu == null,
          fotografId: g.yaz.fotografId,
          fotografYolu: g.fotografYolu,
          konum: YakalamaKonumu.telefonda,
          claudeBaksin: g.yaz.claudeBaksin,
          okumaSil: true,
          icerikDegisti: g.icerikDegisti || hedef.icerikDegisti,
        );
      case BekleyenTur.yakalamaSil when hedef != null && hedef.silinebilir:
        if (b.hata == null) {
          satirlar.remove(b.hedefId);
        } else {
          satirlar[b.hedefId] = hedef.copyWith(hata: b.hata);
        }
      case BekleyenTur.yakalamaGeriKoy when hedef != null && hedef.islendi:
        satirlar[b.hedefId] = b.hata == null
            ? hedef.copyWith(konum: YakalamaKonumu.telefonda, islendi: false, okumaSil: true)
            : hedef.copyWith(hata: b.hata);
      case BekleyenTur.yakalamaYenidenOku when hedef != null && hedef.degistirilebilir:
        satirlar[b.hedefId] = b.hata == null
            ? hedef.copyWith(konum: YakalamaKonumu.telefonda, okumaSil: true)
            : hedef.copyWith(hata: b.hata);
      default:
        break;
    }
  }

  return satirlar.values.toList()
    ..sort((a, b) {
      final tarih = b.yakalandiAt.compareTo(a.yakalandiAt);
      return tarih != 0 ? tarih : b.id.compareTo(a.id);
    });
}

/// Lays the queued approval decisions over the server's (or cached) actions, in queue order, so an action approved,
/// rejected or undone offline moves at once. A decision only counts when the action is in the state it needs
/// (a waiting or failed one can be approved or rejected, an applied one undone); the server would answer 409 otherwise.
/// A capture deleted or rewritten on the phone takes its waiting and failed suggestions with it, as on the server.
/// Each decision is applied at the moment it was queued ([BekleyenIslemlerData.olusturulma]).
/// [bekleyenler] holds the unsent entries without the refused ones.
List<Eylem> eylemlereBekleyenleriUygula(List<Eylem> sunucu, List<BekleyenIslemlerData> bekleyenler) {
  final harita = <String, Eylem>{for (final e in sunucu) e.id: e};
  for (final b in bekleyenler) {
    if (b.tur == BekleyenTur.yakalamaSil ||
        (b.tur == BekleyenTur.yakalamaGuncelle && (jsonDecode(b.govde) as Map<String, dynamic>)['icerikDegisti'] == true)) {
      harita.removeWhere((_, e) => e.yakalamaId == b.hedefId && _karariBekler(e));
      continue;
    }
    final mevcut = harita[b.hedefId];
    if (mevcut == null) continue;
    switch (b.tur) {
      case BekleyenTur.eylemUygula
          when mevcut.durum == EylemDurumu.bekliyor || (mevcut.durum == EylemDurumu.hatali && mevcut.yenidenDenenir):
        final yuk = (jsonDecode(b.govde) as Map<String, dynamic>)['yuk'] as Map<String, dynamic>?;
        harita[b.hedefId] = mevcut.copyWith(
          durum: EylemDurumu.uygulandi,
          yuk: yuk,
          kararAni: b.olusturulma,
          uygulamaAni: b.olusturulma,
        );
      case BekleyenTur.eylemReddet when _karariBekler(mevcut):
        harita[b.hedefId] = mevcut.copyWith(durum: EylemDurumu.reddedildi, kararAni: b.olusturulma);
      case BekleyenTur.eylemGeriAl when mevcut.durum == EylemDurumu.uygulandi:
        harita[b.hedefId] = mevcut.copyWith(durum: EylemDurumu.geriAlindi, geriAlmaAni: b.olusturulma);
      default:
        break;
    }
  }
  return harita.values.toList();
}

/// Waiting, or failed and still to be dealt with.
bool _karariBekler(Eylem e) => e.durum == EylemDurumu.bekliyor || e.durum == EylemDurumu.hatali;

/// Lays the queued reminder writes over the server's (or cached) reminders, in queue order, so a reminder made,
/// changed, done or snoozed offline shows at once. Each write is applied at the moment it was queued
/// ([BekleyenIslemlerData.olusturulma]). [bekleyenler] holds the unsent entries without the refused ones.
List<Hatirlatici> hatirlaticilaraBekleyenleriUygula(List<Hatirlatici> sunucu, List<BekleyenIslemlerData> bekleyenler) {
  final harita = <String, Hatirlatici>{for (final h in sunucu) h.id: h};
  for (final b in geriAlinanlariAyikla(bekleyenler)) {
    final govde = jsonDecode(b.govde) as Map<String, dynamic>;
    final mevcut = harita[b.hedefId];
    switch (b.tur) {
      case BekleyenTur.hatirlaticiEkle:
        harita[b.hedefId] = hatirlaticiYazdan(HatirlaticiYaz.fromJson(govde), b.olusturulma);
      case BekleyenTur.hatirlaticiGuncelle when mevcut != null:
        harita[b.hedefId] = hatirlaticiYazdan(HatirlaticiYaz.fromJson(govde), b.olusturulma, mevcut: mevcut);
      case BekleyenTur.hatirlaticiSil:
        harita.remove(b.hedefId);
      case BekleyenTur.hatirlaticiYaptim when mevcut != null:
        harita[b.hedefId] = hatirlaticiYaptim(mevcut, b.olusturulma);
      case BekleyenTur.hatirlaticiErtele when mevcut != null:
        harita[b.hedefId] = hatirlaticiErtele(mevcut, govde['sure'] as String, b.olusturulma);
      case BekleyenTur.gunYaptim when govde['secim'] != null:
        _tikiHatirlaticilaraUygula(harita, b, govde);
      default:
        break;
    }
  }
  return harita.values.toList();
}

/// What an answered tick does to the reminders of the item (K-0046/m03), as the server does it: "bugünlük" quiets today (a one-off
/// waits for tomorrow, a repeating one counts today's turn), "tamamen" closes the one-offs.
void _tikiHatirlaticilaraUygula(Map<String, Hatirlatici> harita, BekleyenIslemlerData b, Map<String, dynamic> govde) {
  final kimlik = b.hedefId.substring(2);
  final gorev = govde['gorev'] as String?;
  final bugunluk = govde['secim'] == TikSecimi.bugunluk.name;
  for (final h in [...harita.values]) {
    final ilgili = h.id == kimlik || h.maddeId == kimlik || (gorev != null && h.gorevKimligi == gorev);
    if (!ilgili || h.durum != HatirlaticiDurumu.acik) continue;
    if (bugunluk) {
      if (aliskanlikGunu(h.etkinAn).isAfter(aliskanlikGunu(b.olusturulma))) continue;
      harita[h.id] = h.tekrar == Tekrar.yok
          ? hatirlaticiErtele(h, ErteleSuresi.yarin, b.olusturulma)
          : hatirlaticiYaptim(h, b.olusturulma);
    } else if (h.tekrar == Tekrar.yok) {
      harita[h.id] = hatirlaticiYaptim(h, b.olusturulma);
    }
  }
}

/// The queue without the ticks that were taken back and their take backs, while both still wait.
List<BekleyenIslemlerData> geriAlinanlariAyikla(List<BekleyenIslemlerData> bekleyenler) {
  final asillar = <String>{};
  final geriAlmalar = <String>{};
  for (final b in bekleyenler) {
    if (b.tur != BekleyenTur.gunYaptim) continue;
    final asil = (jsonDecode(b.govde) as Map<String, dynamic>)['asil'] as String?;
    if (asil == null || !bekleyenler.any((x) => x.id == asil)) continue;
    asillar.add(asil);
    geriAlmalar.add(b.id);
  }
  return [for (final b in bekleyenler) if (!asillar.contains(b.id) && !geriAlmalar.contains(b.id)) b];
}

/// Lays the queued day-view writes over one day of the day view (optimistic update), in queue order, so a tick, a new row,
/// an edit, a delete, a reminder, a carry-over, a "Bırak" or a new order shows at once, offline too. [bekleyenler] holds the
/// unsent entries without the refused ones: a write the server refused is no longer applied.
///
/// - A new row (a new to-do, a task pulled to the day, yesterday's leftover brought here) is shown as `yerel:<queue id>`: it cannot be
///   ticked or edited until it is sent.
/// - Carrying an item of this day away takes it off the list; a leftover brought to today takes it off "Dünden kalanlar".
/// - A queued order of the day's to-dos without an hour is applied to them (the priority groups stay: the list is sorted by the
///   server's rule afterwards, and the order only counts inside a priority).
/// - The load is worked out again from the open rows. The capacity is the server's, kept as it came.
GunGorunum gunGorunumuneBekleyenleriUygula(GunGorunum gun, List<BekleyenIslemlerData> bekleyenler) {
  final tarih = tarihMetni(gun.tarih);
  var ogeler = [...gun.ogeler];
  var dunden = [...gun.dundenKalanlar];
  var degisti = false;

  void degistir(String kimlik, Yapilacak Function(Yapilacak) f) {
    for (var i = 0; i < ogeler.length; i++) {
      if (ogeler[i].kimlik == kimlik) {
        ogeler[i] = f(ogeler[i]);
        degisti = true;
      }
    }
  }

  HatirlaticiOzet ozet(String id, Map<String, dynamic> istek) {
    final g = HatirlaticiGovde.fromJson(istek);
    return HatirlaticiOzet(id: id, saat: g.saat, tekrar: g.tekrar, gunler: g.gunler, acil: g.acil, israrli: g.israrli, onceGun: g.onceGun);
  }

  for (final b in bekleyenler) {
    final govde = jsonDecode(b.govde) as Map<String, dynamic>;
    switch (b.tur) {
      case BekleyenTur.gunYaptim when b.tarih == tarih:
        final geri = govde['geri'] == true;
        final sure = govde['sureDk'] as int?;
        degistir(b.hedefId, (o) => o.copyWith(durum: geri ? 'acik' : 'yapildi', sureDk: sure));
      case BekleyenTur.beyinGorevBitir:
        degistir('g:${b.hedefId}', (o) => o.copyWith(durum: 'yapildi'));
      case BekleyenTur.gunBugundenCikar when b.tarih == tarih:
        final once = ogeler.length;
        ogeler.removeWhere((o) => o.tur == YapilacakTuru.plan && o.gorevKimligi == b.hedefId && !o.yapildi);
        degisti |= ogeler.length != once;
      case BekleyenTur.gunOgeEkle when b.tarih == tarih:
        final y = YeniOgeYaz.fromJson(govde);
        ogeler.add(Yapilacak(
          kimlik: '${Yapilacak.yerelOnek}${b.id}',
          tur: YapilacakTuru.plan,
          baslik: y.baslik,
          saat: y.saat ?? y.hatirlatici?.saat,
          tahminDk: y.tahminDk,
          tahminKimden: y.tahminDk == null ? null : 'kisi',
          proje: y.proje,
          projeAdi: y.projeAdi,
          oncelik: y.oncelik ?? 'normal',
          gorevKimligi: y.gorevKimligi,
          hatirlatici: y.hatirlatici == null ? null : ozet('yerel', y.hatirlatici!.toJson()),
        ));
        degisti = true;
      case BekleyenTur.gunBugunCek when b.tarih == tarih:
        final y = BugunCekYaz.fromJson(govde);
        if (ogeler.any((o) => o.gorevKimligi == y.gorevKimligi && o.tur == YapilacakTuru.plan && !o.yapildi)) break;
        // The task's own row (a late one) is replaced by the to-do tied to it, as the server's list does.
        ogeler.removeWhere((o) => o.tur == YapilacakTuru.gorev && o.gorevKimligi == y.gorevKimligi);
        ogeler.add(Yapilacak(
          kimlik: '${Yapilacak.yerelOnek}${b.id}',
          tur: YapilacakTuru.plan,
          baslik: y.baslik ?? y.gorevKimligi,
          saat: y.saat,
          tahminDk: y.tahminDk,
          tahminKimden: y.tahminDk == null ? null : 'kisi',
          oncelik: y.oncelik ?? 'normal',
          gorevKimligi: y.gorevKimligi,
        ));
        degisti = true;
      case BekleyenTur.gunOgeDuzenle when b.tarih == tarih:
        final d = OgeDuzenle.fromJson(govde);
        degistir(
          b.hedefId,
          (o) => o.copyWith(
            baslik: d.baslik,
            saat: d.saat,
            saatTemizle: d.saat == null,
            tahminDk: d.tahminDk,
            tahminTemizle: d.tahminDk == null,
            tahminKimden: d.tahminDk != o.tahminDk && d.tahminDk != null ? 'kisi' : null,
            sureDk: d.sureDk,
            sureTemizle: d.sureDk == null,
            proje: d.proje,
            projeTemizle: d.proje == null,
            oncelik: d.oncelik,
          ),
        );
      case BekleyenTur.gunOgeSil when b.tarih == tarih:
        final once = ogeler.length;
        ogeler.removeWhere((o) => o.kimlik == b.hedefId);
        degisti |= ogeler.length != once;
      case BekleyenTur.ogeHatirlaticiYaz when b.tarih == tarih:
        final istek = Map<String, dynamic>.from(govde['istek'] as Map);
        degistir(b.hedefId, (o) {
          final h = ozet(o.hatirlatici?.id ?? 'yerel', istek);
          return o.copyWith(hatirlatici: h, saat: o.saat == null ? h.saat : null);
        });
      case BekleyenTur.ogeHatirlaticiSil when b.tarih == tarih:
        degistir(b.hedefId, (o) => o.copyWith(hatirlaticiTemizle: true));
      case BekleyenTur.dundenBirak when b.tarih == tarih:
        final once = dunden.length;
        dunden.removeWhere((d) => d.maddeId == b.hedefId);
        degisti |= dunden.length != once;
      case BekleyenTur.gunDundenAl when b.tarih == tarih:
        // Brought here from yesterday's leftovers: off that list, onto this day.
        final once = dunden.length;
        dunden.removeWhere((d) => d.maddeId == b.hedefId);
        degisti |= dunden.length != once;
        if (ogeler.any((o) => o.maddeId == b.hedefId)) break;
        ogeler.add(Yapilacak(
          kimlik: '${Yapilacak.yerelOnek}${b.id}',
          tur: YapilacakTuru.plan,
          baslik: govde['baslik'] as String,
          tahminDk: govde['tahminDk'] as int?,
          proje: govde['proje'] as String?,
          projeAdi: govde['projeAdi'] as String?,
          oncelik: 'normal',
        ));
        degisti = true;
      case BekleyenTur.gunDevret when b.tarih == tarih:
        final once = ogeler.length;
        ogeler.removeWhere((o) => o.kimlik == b.hedefId);
        degisti |= ogeler.length != once;
      case BekleyenTur.gunSira when b.tarih == tarih:
        final sira = [for (final k in govde['kimlikler'] as List) k as String];
        // The listed to-dos take the first places of the rows they stand in, in the given order; the other rows keep theirs.
        final yerler = [for (var i = 0; i < ogeler.length; i++) if (sira.contains(ogeler[i].kimlik)) i];
        final sirali = [for (final k in sira) ...ogeler.where((o) => o.kimlik == k)];
        if (yerler.length == sirali.length) {
          for (var i = 0; i < yerler.length; i++) {
            ogeler[yerler[i]] = sirali[i];
          }
          degisti = true;
        }
      default:
        break;
    }
  }
  if (!degisti) return gun;

  ogeler = gunSirala(ogeler);
  final yukluler = ogeler.where((o) => o.yuke).toList();
  return gun.copyWith(
    ogeler: ogeler,
    dundenKalanlar: dunden,
    yuk: gun.yuk.yenidenHesapla(
      acikTahminDk: yukluler.fold<int>(0, (t, o) => t + (o.tahminDk ?? 0)),
      tahminsizSayi: yukluler.where((o) => o.tahminDk == null).length,
    ),
  );
}

/// Lays the queued writes over İşler (optimistic update): a task taken to or off today's list, a finished or closed-for-today one and
/// a new task. [bekleyenler] holds the unsent entries without the refused ones, hidden projects and taken back ticks; [bugun] is
/// today, the only day whose list the screen speaks of.
Isler islereBekleyenleriUygula(Isler isler, List<BekleyenIslemlerData> bekleyenler, DateTime bugun) {
  final tarih = tarihMetni(bugun);
  final haller = <String, BugundeHali>{};
  final bitenler = <String>{};
  final yeniler = <String, List<IslerGorev>>{};
  // A task whose day came is on today's list by itself, with or without a to-do.
  final vakti = {
    for (final p in isler.projeler)
      for (final g in p.gorevler)
        if (g.bitis != null && !g.bitis!.isAfter(bugun)) g.kimlik,
  };
  BugundeHali bosta(String gorev) => vakti.contains(gorev) ? BugundeHali.vakti : BugundeHali.yok;

  for (final b in bekleyenler) {
    final govde = jsonDecode(b.govde) as Map<String, dynamic>;
    switch (b.tur) {
      case BekleyenTur.gunBugunCek when b.tarih == tarih:
        haller[govde['gorevKimligi'] as String] = BugundeHali.yapilacak;
      case BekleyenTur.gunOgeEkle when b.tarih == tarih && govde['gorevKimligi'] != null:
        haller[govde['gorevKimligi'] as String] = BugundeHali.yapilacak;
      case BekleyenTur.gunBugundenCikar when b.tarih == tarih:
        haller[b.hedefId] = bosta(b.hedefId);
      case BekleyenTur.gunYaptim when govde['geri'] != true:
        // A task row names its task itself; a to-do or reminder row only when the tick asked.
        final gorev = b.hedefId.startsWith('g:') ? b.hedefId.substring(2) : govde['gorev'] as String?;
        if (gorev == null) break;
        if (govde['secim'] == TikSecimi.bugunluk.name) {
          if (b.tarih == tarih) haller[gorev] = BugundeHali.yok;
        } else {
          bitenler.add(gorev);
        }
      case BekleyenTur.beyinGorevEkle:
        final istek = govde['istek'] as Map<String, dynamic>;
        final bitis = istek['bitis'] == null ? null : tarihCoz(istek['bitis'] as String);
        (yeniler[istek['proje'] as String? ?? ''] ??= []).add(IslerGorev(
          kimlik: '${IslerGorev.yerelOnek}${b.id}',
          baslik: istek['baslik'] as String,
          durum: 'gelen',
          oncelik: istek['oncelik'] as String?,
          sonrakiAdim: istek['sonrakiAdim'] as String?,
          bugunde: istek['bugunAl'] == null ? BugundeHali.yok : BugundeHali.yapilacak,
          bitis: bitis,
          gecikmeGun: bitis != null && bitis.isBefore(bugun) ? bugun.difference(bitis).inDays : null,
        ));
      default:
        break;
    }
  }
  // A copy of another day says what was on that day's list: of today only the due dates are known.
  final eskiGun = isler.tarih != bugun;
  if (!eskiGun && haller.isEmpty && bitenler.isEmpty && yeniler.isEmpty) return isler;

  IslerGorev uygula(IslerGorev g) {
    final hal = haller[g.kimlik] ?? (eskiGun ? bosta(g.kimlik) : null);
    return hal == null ? g : g.bugundeOlarak(hal);
  }

  IslerProje proje(IslerProje p) {
    final acik = [
      for (final g in p.acik) if (!bitenler.contains(g.kimlik)) uygula(g),
      ...?yeniler[p.kimlik],
    ];
    final bekleyen = [for (final g in p.bekleyen) if (!bitenler.contains(g.kimlik)) uygula(g)];
    final yapilan = [
      ...p.yapilan,
      for (final g in [...p.acik, ...p.bekleyen]) if (bitenler.contains(g.kimlik)) g.bugundeOlarak(BugundeHali.yok),
    ];
    return IslerProje(
      kimlik: p.kimlik,
      ad: p.ad,
      acikSayisi: acik.length + bekleyen.length,
      gecikenSayisi: [...acik, ...bekleyen].where((g) => g.gecikmeGun != null).length,
      acik: acik,
      bekleyen: bekleyen,
      yapilan: yapilan,
    );
  }

  return Isler(tarih: isler.tarih, projeler: [for (final p in isler.projeler) proje(p)]);
}
