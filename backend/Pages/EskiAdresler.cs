using System.Globalization;
using Kafamdakiler.Yapilacaklar;

namespace Kafamdakiler.Pages;

// The addresses of the pages that are gone (K-0042, K-0043, K-0045) lead to the screen that took their place, so an old bookmark or link
// does not answer 404. The same sign-in rule as the pages: a visitor is sent to sign in first.
public static class EskiAdresler
{
    private static readonly (string Eski, string Yeni)[] Adresler =
    [
        ("/Asistan/{**kalan}", "/"),
        ("/Eylemler/{**kalan}", "/"),
        ("/Gelen/{**kalan}", "/Yakala"),
        ("/Yakalamalar/{**kalan}", "/Yakala"),
        ("/Isler/Detay/{**kalan}", "/Isler"),
        ("/Beyin", "/Isler"),
        ("/Beyin/Index", "/Isler"),
        ("/Beyin/Proje/{**kalan}", "/Isler"),
        ("/Beyin/Ara", "/Isler"),
        ("/Beyin/Not", "/Isler"),
    ];

    public static void MapEskiAdresler(this IEndpointRouteBuilder app, string politika)
    {
        var grup = app.MapGroup("").RequireAuthorization(politika).ExcludeFromDescription();
        foreach (var (eski, yeni) in Adresler)
            grup.MapGet(eski, () => Results.LocalRedirect(yeni));

        grup.MapGet("/Beyin/Gun/{tarih?}", (string? tarih, TimeProvider saat) =>
        {
            var bugun = GunEndpoints.GunCoz("bugun", saat)!.Value;
            return Results.LocalRedirect(tarih is null ? "/" : GunAdresi(tarih, bugun));
        });
    }

    // Where a dated day page went: today is the home page, any other day is that day on the calendar. What is not a date opens the calendar.
    public static string GunAdresi(string tarih, DateOnly bugun) =>
        DateOnly.TryParseExact(tarih, "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, out var gun) && gun.Year is >= 2000 and <= 2100
            ? gun == bugun ? "/" : $"/Takvim?gun={gun:yyyy-MM-dd}"
            : "/Takvim";
}
