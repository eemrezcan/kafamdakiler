using System.Globalization;
using Kafamdakiler.Beyin;
using Kafamdakiler.Bildirimler;
using Kafamdakiler.Hatirlaticilar;
using Kafamdakiler.Ozet;
using Kafamdakiler.Yapilacaklar;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;

namespace Kafamdakiler.Pages;

// The weekly summary (K-0049): what was left first, then what was done. The same numbers as GET /api/ozet/{hafta}.
public class OzetModel(HaftalikOzetGorunumu gorunum, GunIslemleri islemler, TimeProvider saat) : PageModel
{
    private static readonly CultureInfo Tr = new("tr-TR");

    public HaftalikOzetDto Ozet { get; private set; } = null!;

    public DateOnly Bugun => GunSiniri.Bugun(saat.GetUtcNow());

    [TempData]
    public string? Bildirim { get; set; }

    [TempData]
    public string? YazmaHatasi { get; set; }

    public async Task<IActionResult> OnGetAsync(string? hafta, CancellationToken ct)
    {
        var pazartesi = gorunum.Varsayilan();
        if (hafta is not null && !HaftalikOzetGorunumu.HaftaCoz(hafta, out pazartesi))
            return NotFound();
        if (await gorunum.GetirAsync(pazartesi, BildirimEndpoints.KullaniciId(User), ct) is not { } ozet)
            return NotFound();

        Ozet = ozet;
        await gorunum.AcildiAsync(pazartesi, ct);
        return Page();
    }

    // "Bugüne al": the to-do moves to today (it is not copied); pressing it again changes nothing. Not tied to the request.
    public async Task<IActionResult> OnPostBuguneAlAsync(string? hafta, Guid id)
    {
        var sonuc = await islemler.DundenAlAsync(Bugun, id.ToString(), CancellationToken.None);
        if (sonuc.Basarili)
            Bildirim = "Bugüne alındı";
        else
            YazmaHatasi = sonuc.Ayrinti ?? sonuc.Alanlar?.Values.SelectMany(x => x).FirstOrDefault() ?? "Bugüne alınamadı.";

        return RedirectToPage("/Ozet", new { hafta });
    }

    // "Çarşamba 09:00", Istanbul time.
    public static string Zaman(DateTimeOffset an) =>
        $"{GunAdi(HatirlaticiHesap.IstanbulGunu(an))} {HatirlaticiHesap.IstanbulSaati(an).ToString("HH:mm", CultureInfo.InvariantCulture)}";

    public static string GunAdi(DateOnly gun) => gun.ToString("dddd", Tr);
}
