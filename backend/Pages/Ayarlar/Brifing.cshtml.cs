using Kafamdakiler.Brifing;
using Kafamdakiler.Data;
using Kafamdakiler.Ozet;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;

namespace Kafamdakiler.Pages.Ayarlar;

// The morning briefing and the weekly summary (K-0049): the same settings and the same limits as /api/ayarlar/brifing.
// The web is the Sahip's, so there is no further check.
public class BrifingModel(AppDbContext db, BrifingAyari yedek) : PageModel
{
    [BindProperty]
    public bool Acik { get; set; }

    [BindProperty]
    public string? Saat { get; set; }

    [BindProperty]
    public bool OzetBildirimi { get; set; }

    [TempData]
    public string? Bildirim { get; set; }

    public async Task OnGetAsync(CancellationToken ct)
    {
        var ayar = await BrifingTercihi.DtoAsync(db, yedek, ct);
        (Acik, Saat) = (ayar.Acik, ayar.Saat);
        OzetBildirimi = (await HaftalikOzetTercihi.OkuAsync(db, ct)).Bildirim;
    }

    public async Task<IActionResult> OnPostAsync(CancellationToken ct)
    {
        if (await BrifingTercihi.YazAsync(db, Acik, Saat, ct) is { } hata)
        {
            ModelState.AddModelError(nameof(Saat), hata.Mesaj);
            OzetBildirimi = (await HaftalikOzetTercihi.OkuAsync(db, ct)).Bildirim;
            return Page();
        }

        Bildirim = "Kaydedildi";
        return RedirectToPage();
    }

    public async Task<IActionResult> OnPostOzetAsync(CancellationToken ct)
    {
        await HaftalikOzetTercihi.BildirimAyarlaAsync(db, OzetBildirimi, ct);
        Bildirim = "Kaydedildi";
        return RedirectToPage();
    }
}
