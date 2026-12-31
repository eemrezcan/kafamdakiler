using System.Globalization;
using Kafamdakiler.Kilo;
using Kafamdakiler.Olcum;
using Kafamdakiler.Spor;

namespace Kafamdakiler.Pages;

// The words of the measuring screens (workouts and weight).
public static class OlcumMetinleri
{
    private static readonly CultureInfo Tr = new("tr-TR");

    // "31 Aralık"; the year only when it is not this one.
    public static string Tarih(DateOnly gun, DateOnly bugun) => gun.ToString(gun.Year == bugun.Year ? "d MMMM" : "d MMMM yyyy", Tr);

    // The short label of a chart point: "31 Ara".
    public static string KisaTarih(DateOnly gun) => gun.ToString("d MMM", Tr);

    public static string AyAdi(DateOnly gun) => gun.ToString("MMM yyyy", Tr);

    public static string Kg(decimal kg) => Ondalik.Yaz(kg) + " kg";

    // "+1,5 kg", "-0,5 kg", "0 kg".
    public static string Fark(decimal fark) => (fark > 0 ? "+" : "") + Kg(fark);

    public static string KasGrubuAdi(KasGrubu kas) => kas switch
    {
        KasGrubu.Gogus => "Göğüs",
        KasGrubu.Sirt => "Sırt",
        KasGrubu.Omuz => "Omuz",
        KasGrubu.Biceps => "Biceps",
        KasGrubu.Triceps => "Triceps",
        KasGrubu.Bacak => "Bacak",
        KasGrubu.Kalca => "Kalça",
        KasGrubu.Karin => "Karın",
        _ => "Diğer",
    };

    public static string TurAdi(HareketTuru tur) => tur switch
    {
        HareketTuru.VucutAgirligi => "Vücut ağırlığı",
        HareketTuru.Sure => "Süre",
        _ => "Ağırlık + tekrar",
    };

    // "4.250 kg": the volume of a workout or a period.
    public static string Hacim(decimal kg) => kg.ToString("#,0.##", Tr) + " kg";

    // One set as it reads: "60 kg × 10", "10 tekrar", "+5 kg × 10" (added to the body), "45 sn", "45 sn · 10 kg".
    public static string Set(HareketTuru tur, decimal? kilo, int? tekrar, int? saniye)
    {
        if (tur == HareketTuru.Sure)
            return $"{saniye} sn" + (kilo is { } ek ? $" · {Kg(ek)}" : "");
        if (kilo is not { } agirlik)
            return $"{tekrar} tekrar";
        return $"{(tur == HareketTuru.VucutAgirligi ? "+" : "")}{Kg(agirlik)} × {tekrar}";
    }

    // "3 × 8-10", "2 × 30-45 sn".
    public static string Hedef(HareketTuru tur, int set, int alt, int ust) =>
        $"{set} × {(alt == ust ? alt.ToString(Tr) : $"{alt}-{ust}")}{(tur == HareketTuru.Sure ? " sn" : "")}";

    public static string Saat(DateTimeOffset an) =>
        Kafamdakiler.Hatirlaticilar.HatirlaticiHesap.IstanbulSaati(an).ToString("HH:mm", CultureInfo.InvariantCulture);

    // "55 dk", "1 sa 10 dk"; null without both times.
    public static string? Sure(DateTimeOffset? baslangic, DateTimeOffset? bitis)
    {
        if (baslangic is not { } b || bitis is not { } s || s < b)
            return null;

        var dakika = (int)Math.Round((s - b).TotalMinutes);
        return dakika < 60 ? $"{dakika} dk" : dakika % 60 == 0 ? $"{dakika / 60} sa" : $"{dakika / 60} sa {dakika % 60} dk";
    }

    // The line of a workout in a list: "12 set · 4.250 kg · 55 dk".
    public static string Ozet(AntrenmanOzetDto a) => string.Join(" · ", new[]
    {
        $"{a.SetSayisi} set",
        a.Hacim > 0 ? Hacim(a.Hacim) : null,
        Sure(a.Baslangic, a.Bitis),
    }.Where(x => x is not null));

    // What a saved weight says: a second entry of the day tells that it replaced the first.
    public static string KiloYazildi(KiloIslemleri.Yazma yazma, DateOnly bugun)
    {
        var olcum = yazma.Olcum!;
        if (!yazma.UzerineYazildi)
            return "Kilo kaydedildi";

        var gun = olcum.Gun == bugun ? "Bugünün" : $"{Tarih(olcum.Gun, bugun)} gününün";
        return $"{gun} ölçümü güncellendi: {Ondalik.Yaz(yazma.OncekiKg!.Value)} → {Kg(olcum.Kg)}";
    }
}
