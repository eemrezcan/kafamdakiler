using System.Globalization;
using Kafamdakiler.Aliskanliklar;
using Kafamdakiler.Beyin;
using Kafamdakiler.Hatirlaticilar;
using Kafamdakiler.Yapilacaklar;

namespace Kafamdakiler.Pages;

// What a row of the day list is told with (Turkish display), and what the row partial needs. Pure functions, so they are unit tested.
public static class GunMetinleri
{
    private static readonly CultureInfo Tr = new("tr-TR");

    public static string GunKisaltmasi(Gunler gun) => gun switch
    {
        Gunler.Pzt => "Pzt",
        Gunler.Sal => "Sal",
        Gunler.Car => "Çar",
        Gunler.Per => "Per",
        Gunler.Cum => "Cum",
        Gunler.Cmt => "Cmt",
        Gunler.Paz => "Paz",
        _ => "",
    };

    // How often a reminder comes back, short ("her ay", "Pzt, Çar"); null for a one-off.
    public static string? TekrarMetni(HatirlaticiOzetDto? h) => h?.Tekrar switch
    {
        Tekrar.Gunluk => "her gün",
        Tekrar.Haftalik when h.Gunler is { Count: > 0 } gunler => string.Join(", ", gunler.Select(GunKisaltmasi)),
        Tekrar.Haftalik => "her hafta",
        Tekrar.Aylik => "her ay",
        Tekrar.Yillik => "her yıl",
        _ => null,
    };

    // What the day says about its calendar events when Google is not giving them (null when nothing is missing).
    public static string? GoogleNotu(string google) => google switch
    {
        "bagliDegil" => "Google Takvim bağlı değil, etkinlikler görünmüyor.",
        "yenidenBaglan" => "Google Takvim bağlantısı koptu, etkinlikler görünmüyor.",
        _ => null,
    };

    // The grey line under a row's title, in the order of the contract: an event's hours, place, project name, lateness, repeat, estimate,
    // and the real time of a finished to-do. `Gecikme` marks the piece shown in red.
    public static List<(string Metin, bool Gecikme)> SatirAyrintisi(YapilacakDto oge)
    {
        var parcalar = new List<(string?, bool)>
        {
            (oge.Tur != YapilacakTuru.Etkinlik ? null : oge.TumGun ? "Tüm gün" : oge.BitisSaati is null ? null : $"{oge.Saat}–{oge.BitisSaati}", false),
            (oge.Yer, false),
            (oge.ProjeAdi ?? oge.Proje, false),
            (oge.GecikmeGun is { } kac ? kac > 0 ? $"{kac} gün gecikti" : "Gecikti" : null, true),
            (TekrarMetni(oge.Hatirlatici), false),
            (oge.Tur != YapilacakTuru.Etkinlik && oge.TahminDk is { } dk ? BeyinGorunum.Dakika(dk) : null, false),
            (oge is { Durum: YapilacakDurumu.Yapildi, Tur: YapilacakTuru.Plan, SureDk: { } gercek } ? $"gerçek {BeyinGorunum.Dakika(gercek)}" : null, false),
        };
        return parcalar.Where(p => !string.IsNullOrWhiteSpace(p.Item1)).Select(p => (p.Item1!, p.Item2)).ToList();
    }

    // The muted line on the sheet of a row: "22 Aralık · tahmin 1 sa · öncelik yüksek · proje".
    public static string SayfaSatiri(YapilacakDto oge, DateOnly gun)
    {
        var plan = oge.Tur == YapilacakTuru.Plan;
        var parcalar = new List<string?>
        {
            gun.ToString("d MMMM", Tr),
            oge.TahminDk is { } dk && oge.Tur != YapilacakTuru.Etkinlik ? $"tahmin {BeyinGorunum.Dakika(dk)}" : null,
            plan && oge.SureDk is { } gercek ? $"gerçek {BeyinGorunum.Dakika(gercek)}" : null,
            oge.Oncelik is not null && oge.Tur is YapilacakTuru.Plan or YapilacakTuru.Gorev ? $"öncelik {OncelikAdi(oge.Oncelik).ToLower(Tr)}" : null,
            oge.ProjeAdi ?? oge.Proje,
        };
        return string.Join(" · ", parcalar.Where(p => p is not null));
    }

    // The stripe on a row's left edge: a to-do or task that has a priority. None for reminders, events, and done rows.
    public static string? SeritSinifi(YapilacakDto oge) =>
        oge.Durum != YapilacakDurumu.Yapildi && oge.Tur is YapilacakTuru.Plan or YapilacakTuru.Gorev && oge.Oncelik is { } o ? "kd-oncelik-" + o : null;

    // The one sentence under the day's bar and its class: is-asim (over), is-az (at least half of the capacity free) or is-sigiyor.
    public static (string Mesaj, string Sinif) YukMesaji(GunYukuDto yuk, bool bugunSayfasi)
    {
        if (yuk.AsimDk > 0)
            return ($"{BeyinGorunum.Dakika(yuk.AsimDk)} fazla.", "is-asim");

        return yuk.BosDk * 2 >= yuk.KapasiteDk
            ? ($"{(bugunSayfasi ? "Bugün" : "Bu gün")} az iş var, {BeyinGorunum.Dakika(yuk.BosDk)} boşluk.", "is-az")
            : ($"Sığıyor. {BeyinGorunum.Dakika(yuk.BosDk)} boşluk kaldı.", "is-sigiyor");
    }

    // The bar in percent of its own length: the violet part (up to the capacity) and where the capacity mark stands (100 when the day fits).
    public static (int Dolu, int Kapasite) Cubuk(GunYukuDto yuk)
    {
        var toplam = yuk.AcikTahminDk + yuk.EtkinlikDk;
        var tavan = Math.Max(1, Math.Max(toplam, yuk.KapasiteDk));
        return ((int)Math.Round(100.0 * Math.Min(toplam, yuk.KapasiteDk) / tavan), (int)Math.Round(100.0 * yuk.KapasiteDk / tavan));
    }

    // The value under a habit's ring, as on the phone: with a daily goal "0 / 30", a shelf without one the share of its book, a yes/no habit a word.
    public static string SeritEtiketi(AliskanlikDto a)
    {
        var miktar = Gorunum.Sayi(a.Bugun.Miktar);
        if (a.Tur == AliskanlikTuru.Raf)
            return a.GunlukHedef is { } rafHedefi ? $"{miktar} / {Gorunum.Sayi(rafHedefi)}"
                : a.DevamEdenler.Count == 0 ? "Oku" : $"%{Math.Round((a.DevamEdenler[0].Ilerleme ?? 0) * 100)}";
        if (a.Olcu == Olcu.EvetHayir)
            return a.Bugun.Deger >= 1 ? "tamam" : "bekliyor";
        return a.GunlukHedef is { } hedef ? $"{miktar} / {Gorunum.Sayi(hedef)}" : miktar;
    }

    // What "Bir kısmını devret" offers: the open to-dos and tasks without an hour, the least important and the longest first.
    public static List<YapilacakDto> DevretAdaylari(IEnumerable<YapilacakDto> ogeler) =>
        ogeler.Where(o => o is { Durum: YapilacakDurumu.Acik, Tur: YapilacakTuru.Plan or YapilacakTuru.Gorev } && o.Saat is null)
            .OrderByDescending(o => OncelikYardimcisi.Sira(o.Oncelik)).ThenByDescending(o => o.TahminDk ?? 0).ToList();

    public static string OncelikAdi(string? oncelik) => oncelik switch { "yuksek" => "Yüksek", "dusuk" => "Düşük", _ => "Normal" };

    // "d MMMM ddd" (3 Kasım Salı) for the day navigation and the calendar's headings.
    public static string GunEtiketi(DateOnly gun) => gun.ToString("d MMMM ddd", Tr);

    // The small line over a page's name ("Salı, 22 Aralık") and the heading of a day on the calendar ("Salı 22 Aralık"); the style makes them capitals.
    public static string UstTarih(DateOnly gun) => gun.ToString("dddd, d MMMM", Tr);

    public static string TakvimGunBasligi(DateOnly gun) => gun.ToString("dddd d MMMM", Tr);

    // "21 – 27 Aralık", or "28 Aralık – 3 Ocak" when the week crosses a month.
    public static string HaftaAraligi(DateOnly ilk)
    {
        var son = ilk.AddDays(6);
        return $"{ilk.ToString(ilk.Month == son.Month ? "%d" : "d MMMM", Tr)} – {son.ToString("d MMMM", Tr)}";
    }

    public static string AyBasligi(DateOnly ayBasi) => ayBasi.ToString("MMMM yyyy", Tr);
}

// The row partial's model: the row, the day it is shown on, where its forms send the person back to, and whether it may be written.
public record GunSatiriModeli(YapilacakDto Oge, DateOnly Gun, string Donus, bool Yazilabilir)
{
    // The id of the row's sheet (the modal); an id has a colon, which a CSS selector cannot take.
    public static string PencereKimligi(string kimlik) => "oge-" + kimlik.Replace(':', '-');
}

// The reminder fields partial's model: the reminder the row has (null for a new one). A record, because a null `model` would fall back to the parent's.
public record HatirlaticiAlanlari(HatirlaticiOzetDto? Ozet);

// The form of a new to-do (`Oge` null) or of one being edited. `Gorevler` are the brain's open tasks a new one may be tied to;
// `GorevOkunamadi` says they could not be read. `Kimlik` keeps the field ids of the forms on one page apart.
public record YapilacakFormuModeli(
    DateOnly Gun, string Donus, IReadOnlyList<AcikGorevDto>? Gorevler = null, bool GorevOkunamadi = false, YapilacakDto? Oge = null, string Kimlik = "yeni");

// The day's weight card: the view of the day, the day it is shown for and whether it is today's page.
public record GunOzetiModeli(GunGorunumuDto Gorunum, DateOnly Gun, bool BugunSayfasi, string Donus);

// A day's work, the same on Bugün and Takvim: the list and the hour-by-hour view. `Takvim` chooses the heading (the day and its load) and
// the words of an empty day; `SayfaAdresi` is where the block's calls go.
public record GunBolumuModeli(GunGorunumuDto Gorunum, DateOnly Gun, string Donus, bool Yazilabilir, string SayfaAdresi, bool Takvim = false);

// The hour-by-hour view's model: the day's rows, whether they may be moved, and where its calls go.
public record SaatSaatModeli(GunGorunumuDto Gorunum, DateOnly Gun, string Donus, bool Yazilabilir, string SayfaAdresi);
