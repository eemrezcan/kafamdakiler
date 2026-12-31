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
