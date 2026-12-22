import '../data/models/aliskanlik.dart';
import '../data/models/enums.dart';
import '../data/models/gun.dart';
import 'aliskanlik_gunu.dart';
import 'dogrulama.dart';

// The words and numbers of the habit screens, the same as on the web (backend/Aliskanliklar/Gorunum.cs).

const gunAdlari = {
  HaftaGunu.pzt: 'Pzt',
  HaftaGunu.sal: 'Sal',
  HaftaGunu.car: 'Çar',
  HaftaGunu.per: 'Per',
  HaftaGunu.cum: 'Cum',
  HaftaGunu.cmt: 'Cmt',
  HaftaGunu.paz: 'Paz',
};

/// The short name of a date's weekday.
String gunKisa(DateTime tarih) => gunAdlari[HaftaGunu.values[tarih.weekday - 1]]!;

/// "Her gün", "Haftada 3 gün" or "Pzt, Cum".
String siklikMetni(Aliskanlik a) => switch (a.siklik) {
      Siklik.herGun => 'Her gün',
      Siklik.haftadaN => 'Haftada ${a.haftalikSayi} gün',
      Siklik.belirliGunler => (a.gunler ?? const <HaftaGunu>[]).map((g) => gunAdlari[g]!).join(', '),
    };

/// "Seri 3", "Seri 3 hafta" for a weekly goal; empty while there is no streak.
String seriMetni(Aliskanlik a) => a.seri == 0
    ? ''
    : a.siklik == Siklik.haftadaN
        ? 'Seri ${a.seri} hafta'
        : 'Seri ${a.seri}';

/// "6 / 8 bardak", "1 / en çok 2 fincan".
String bugunMetni(Aliskanlik a) {
  final hedef = '${a.hedefYonu == HedefYonu.enCok ? 'en çok ' : ''}${sayiMetni(a.gunlukHedef ?? 0)}';
  return '${sayiMetni(a.bugun?.miktar ?? 0)} / $hedef ${a.birim ?? ''}'.trimRight();
}

/// The line under the name on the habit's page: "Her gün · günde en az 30 sayfa".
String hedefSatiri(Aliskanlik a) {
  final hedef = a.olcu == Olcu.sayili
      ? '${a.hedefYonu == HedefYonu.enAz ? 'günde en az' : 'günde en çok'} ${sayiMetni(a.gunlukHedef ?? 0)} ${a.birim ?? ''}'.trimRight()
      : 'evet / hayır${a.hedefYonu == HedefYonu.enCok ? ' (sınır)' : ''}';
  return '${siklikMetni(a)} · $hedef';
}

/// The step of − / +: whole numbers, or halves when the goal itself is fractional.
double adim(Aliskanlik a) {
  final hedef = a.gunlukHedef;
  return hedef != null && hedef != hedef.roundToDouble() ? 0.5 : 1;
}

/// One day of the dots and of the day map.
enum GunDurumu { tamam, kismen, yapilmadi, planliDegil, yoktu }

GunDurumu gunDurumu(Gun g, DateTime olusturulma) {
  if (g.tarih.isBefore(aliskanlikGunu(olusturulma))) return GunDurumu.yoktu;
  if (!g.planli) return GunDurumu.planliDegil;
  if (g.deger >= 1) return GunDurumu.tamam;
  return g.deger > 0 ? GunDurumu.kismen : GunDurumu.yapilmadi;
}
