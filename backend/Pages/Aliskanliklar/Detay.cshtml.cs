using Kafamdakiler.Aliskanliklar;
using Kafamdakiler.Data;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;
using Microsoft.EntityFrameworkCore;

namespace Kafamdakiler.Pages.Aliskanliklar;

public class DetayModel(AppDbContext db) : PageModel
{
    // The day grid covers at most ~6 months and at least 5 weeks (what a narrow screen shows); the chart, 30 days.
    private const int HaritaGunu = 183;
    private const int HaritaHaftasi = 5;
    private const int GrafikGunu = 30;

    public AliskanlikDto Aliskanlik { get; private set; } = null!;

    public AliskanlikFormModeli Form { get; private set; } = null!;

    // Day grid cells, week by week (Monday first); null pads the first week. Narrow screens hide the first `EskiHucre`.
    public List<GunDto?> Hucreler { get; private set; } = [];

    public int EskiHucre { get; private set; }

    public bool KayitVar { get; private set; }

    public object Grafik { get; private set; } = null!;

    // A shelf habit's shelf, on the page itself; empty for the other kinds.
    public RafVerisi Raf { get; private set; } = RafVerisi.Bos;

    public List<AliskanlikOturumDto> SonOturumlar { get; private set; } = [];

    [TempData]
    public string? Hata { get; set; }

    // Short success message, shown once as a toast by the layout.
    [TempData]
    public string? Bildirim { get; set; }

    public async Task<IActionResult> OnGetAsync(Guid id, CancellationToken ct)
    {
        var a = await db.Aliskanliklar.FindAsync([id], ct);
        if (a is null)
            return NotFound();

        var bugun = AliskanlikIslemleri.Bugun();
        Aliskanlik = (await AliskanlikEndpoints.DtoYapAsync(db, [a], ct))[0];
        Form = new(DuzenleModel.Girdi(a), a.Id, a.Olcu == Olcu.EvetHayir && a.HedefYonu == HedefYonu.EnCok, "detay");

        var gunler = await AliskanlikEndpoints.GunleriHesaplaAsync(db, a, bugun.AddDays(-(HaritaGunu - 1)), bugun, ct);
        static DateOnly Pazartesi(DateOnly gun) => gun.AddDays(-(((int)gun.DayOfWeek + 6) % 7));
        var darBasi = Pazartesi(bugun).AddDays(-7 * (HaritaHaftasi - 1));
        var ilkGun = AliskanlikHesap.AliskanlikGunu(Aliskanlik.Olusturulma);
        var basi = Pazartesi(ilkGun) < darBasi ? Pazartesi(ilkGun) : darBasi;
        var harita = gunler.Where(g => g.Tarih >= basi).ToList();

        // Pad the start so the first column begins on a Monday.
        var bos = ((int)harita[0].Tarih.DayOfWeek + 6) % 7;
        Hucreler = [.. Enumerable.Repeat<GunDto?>(null, bos), .. harita];
        EskiHucre = bos + harita.Count(g => g.Tarih < darBasi);
        KayitVar = gunler.Any(g => g.Miktar > 0);

        var son = gunler.TakeLast(GrafikGunu).ToList();
        Grafik = new
        {
            etiketler = son.Select(g => Gorunum.GunAy(g.Tarih)).ToArray(),
            miktar = son.Select(g => g.Miktar).ToArray(),
            hedef = Aliskanlik.GunlukHedef,
            birim = Aliskanlik.Birim ?? "",
        };

        if (a.Tur == AliskanlikTuru.Raf)
        {
            Raf = await RafVerisi.YukleAsync(db, a.Id, ct);
            SonOturumlar = await OgeEndpoints.SonOturumlarAsync(db, a.Id, 5, ct);
        }

        return Page();
    }

    // The reading log of the modal: which book, where the person got to, and how long it took. The same rules as the item page's progress form.
    public async Task<IActionResult> OnPostOkumaAsync(Guid id, Guid ogeId, decimal? bitisKonum, int? dakika, string? donus, CancellationToken ct)
    {
        var oge = await AliskanlikIslemleri.OgeSorgu(db).FirstOrDefaultAsync(o => o.Id == ogeId && o.AliskanlikId == id, ct);
        if (oge is null)
            return NotFound();

        string? hata = null;
        if (bitisKonum is null)
        {
            hata = "Nereye kadar geldiğini yaz.";
        }
        else
        {
            var (sonuc, _) = await AliskanlikIslemleri.OturumEkleAsync(db, oge, new OturumEkleDto { BitisKonum = bitisKonum.Value, Dakika = dakika }, ct);
            if (sonuc.Basarili)
                Bildirim = "Okuma kaydedildi";
            else
                hata = sonuc.Mesaj;
        }

        // The script of Bugün sends the same form and updates the strip in place: it gets the outcome, not a redirect.
        if (Request.Headers.ContainsKey(Yerinde.Baslik))
        {
            Bildirim = null;
            return new JsonResult(new { tamam = hata is null, mesaj = hata ?? "Okuma kaydedildi" });
        }

        // The modal on Bugün says "donus=bugun" (nothing else is read from it): back to Bugün, which shows its own error line.
        if (donus == "bugun")
        {
            if (hata is not null)
                TempData["YazmaHatasi"] = hata;
            return RedirectToPage("/Index", null, null, "h-" + id);
        }

        Hata = hata;
        return RedirectToPage(null, null, new { id }, "raf");
    }
}
