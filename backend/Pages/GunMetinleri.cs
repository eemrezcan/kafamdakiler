using System.Globalization;
using Kafamdakiler.Aliskanliklar;
using Kafamdakiler.Hatirlaticilar;
using Kafamdakiler.Yapilacaklar;

namespace Kafamdakiler.Pages;

// What a row of the day list is told with (Turkish display), and what the row partial needs. Pure functions, so they are unit tested.
public static class GunMetinleri
{
    private static readonly CultureInfo Tr = new("tr-TR");

    public static string TurAdi(YapilacakTuru tur) => tur switch
    {
        YapilacakTuru.Plan => "Plan",
        YapilacakTuru.Gorev => "Görev",
        YapilacakTuru.Hatirlatici => "Hatırlatıcı",
        _ => "Etkinlik",
    };

    // The hue class of the row's left edge.
    public static string TurRengi(YapilacakTuru tur) => tur switch
    {
        YapilacakTuru.Plan => "kd-c-violet",
        YapilacakTuru.Gorev => "kd-c-blue",
        YapilacakTuru.Hatirlatici => "kd-c-pink",
        _ => "kd-c-teal",
    };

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

    // "09:00 · her gün · acil": what the reminder of a row says, short.
    public static string HatirlaticiMetni(HatirlaticiOzetDto h)
    {
        var parcalar = new List<string> { h.Saat ?? "saatinde" };
        if (h.OnceGun > 0)
            parcalar.Add($"{h.OnceGun} gün önce");

        parcalar.Add(h.Tekrar switch
        {
            Tekrar.Gunluk => "her gün",
            Tekrar.Haftalik when h.Gunler is { Count: > 0 } gunler => string.Join(", ", gunler.Select(GunKisaltmasi)),
            Tekrar.Haftalik => "her hafta",
            Tekrar.Aylik => "her ay",
            Tekrar.Yillik => "her yıl",
            _ => "",
        });
        if (h.Acil)
            parcalar.Add("acil");
        if (h.Israrli)
            parcalar.Add("ısrarlı");

        return string.Join(" · ", parcalar.Where(p => p.Length > 0));
    }

    // What the day says about its calendar events when Google is not giving them (null when nothing is missing).
    public static string? GoogleNotu(string google) => google switch
    {
        "bagliDegil" => "Google Takvim bağlı değil, etkinlikler görünmüyor.",
        "yenidenBaglan" => "Google Takvim bağlantısı koptu, etkinlikler görünmüyor.",
        _ => null,
    };

    // "1 sa 30 dk", the gap between a row's start and end hours, or null.
    public static string? SaatAraligi(YapilacakDto oge) =>
        oge.TumGun ? "Tüm gün" : oge.Saat is null ? null : oge.BitisSaati is null ? oge.Saat : $"{oge.Saat}–{oge.BitisSaati}";

    // The one word the weight of the day gets: "Sığıyor", "X fazla" (over the day's capacity) or "Az iş var" (under two fifths of it).
    // `Sinif` is the modifier of the bar: is-asim, is-az or is-sigiyor.
    public static (string Etiket, string Sinif) YukDurumu(GunYukuDto yuk)
    {
        var toplam = yuk.AcikTahminDk + yuk.EtkinlikDk;
        if (yuk.AsimDk > 0)
            return ($"{Kafamdakiler.Beyin.BeyinGorunum.Dakika(yuk.AsimDk)} fazla", "is-asim");

        return toplam * 5 < yuk.KapasiteDk * 2 ? ("Az iş var", "is-az") : ("Sığıyor", "is-sigiyor");
    }

    // The bar's fill, 0 to 100.
    public static int Doluluk(GunYukuDto yuk) =>
        Math.Min(100, (int)Math.Round(100.0 * (yuk.AcikTahminDk + yuk.EtkinlikDk) / Math.Max(1, yuk.KapasiteDk)));

    // What "Bir kısmını devret" offers: the open to-dos and tasks without an hour, the least important and the longest first.
    public static List<YapilacakDto> DevretAdaylari(IEnumerable<YapilacakDto> ogeler) =>
        ogeler.Where(o => o is { Durum: YapilacakDurumu.Acik, Tur: YapilacakTuru.Plan or YapilacakTuru.Gorev } && o.Saat is null)
            .OrderByDescending(o => OncelikYardimcisi.Sira(o.Oncelik)).ThenByDescending(o => o.TahminDk ?? 0).ToList();

    public static string OncelikAdi(string? oncelik) => oncelik switch { "yuksek" => "Yüksek", "dusuk" => "Düşük", _ => "Normal" };

    // "d MMMM ddd" (3 Kasım Salı) for the day navigation and the calendar's headings.
    public static string GunEtiketi(DateOnly gun) => gun.ToString("d MMMM ddd", Tr);

    public static string AyBasligi(DateOnly ayBasi) => ayBasi.ToString("MMMM yyyy", Tr);
}

// The row partial's model: the row, the day it is shown on, where its forms send the person back to, and what it may do.
public record GunSatiriModeli(YapilacakDto Oge, DateOnly Gun, string Donus, bool Yazilabilir, IReadOnlyDictionary<string, string>? ProjeAdlari = null)
{
    public string ProjeAdi(string kimlik) => ProjeAdlari is not null && ProjeAdlari.TryGetValue(kimlik, out var ad) ? ad : kimlik;
}

// The reminder fields partial's model: the reminder the row has (null for a new one). A record, because a null `model` would fall back to the parent's.
public record HatirlaticiAlanlari(HatirlaticiOzetDto? Ozet);

// The new-item form partial's model: the day it adds to and where it goes back to.
// `Gorevler` are the brain's open tasks it may tie the to-do to; `Kimlik` keeps the field ids of two forms on one page apart.
public record YeniOgeModeli(DateOnly Gun, string Donus, IReadOnlyList<Kafamdakiler.Beyin.AcikGorevDto>? Gorevler = null, string Kimlik = "yeni");

// The day's weight card: the view of the day, the day it is shown for and whether it is today's page.
public record GunOzetiModeli(GunGorunumuDto Gorunum, DateOnly Gun, bool BugunSayfasi, string Donus, string? SonrakiGunAdresi);

// The list of the day: the view, the day, where the forms come back to, whether it may be written, and the project titles.
public record GunListesiModeli(GunGorunumuDto Gorunum, DateOnly Gun, string Donus, bool Yazilabilir, IReadOnlyDictionary<string, string> ProjeAdlari);

// The hour-by-hour view's model: the day's rows, whether they may be moved, and where its calls go.
public record SaatSaatModeli(GunGorunumuDto Gorunum, DateOnly Gun, string Donus, bool Yazilabilir, string SayfaAdresi);
