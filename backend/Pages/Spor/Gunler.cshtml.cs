using Kafamdakiler.Data;
using Kafamdakiler.Spor;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;

namespace Kafamdakiler.Pages.Spor;

// The planned days: add one, put them in turn order, open one to edit. Works without JavaScript.
public class GunlerModel(AppDbContext db) : PageModel
{
    public List<GunDto> Gunler { get; private set; } = [];

    public List<GunDto> Arsiv { get; private set; } = [];

    public string? Hata { get; private set; }

    public string? YazilanAd { get; private set; }

    [TempData]
    public string? Bildirim { get; set; }

    public async Task OnGetAsync(CancellationToken ct) => await YukleAsync(ct);

    // The new day starts empty; its exercises are added on its own page.
    public async Task<IActionResult> OnPostEkleAsync(string? ad, CancellationToken ct)
    {
        var (sonuc, id, _) = await AntrenmanGunuIslemleri.EkleAsync(db, new GunYazDto { Ad = ad ?? "" }, ct);
        if (sonuc.Basarili)
            return RedirectToPage("Gun", new { id });

        (Hata, YazilanAd) = (sonuc.Mesaj, ad);
        await YukleAsync(ct);
        return Page();
    }

    // `yon`: -1 one up, 1 one down among the active days.
    public async Task<IActionResult> OnPostTasiAsync(Guid id, int yon, CancellationToken ct)
    {
        var idler = (await AntrenmanGunuIslemleri.GunlerAsync(db, false, ct)).Select(g => g.Id).ToList();
        var i = idler.IndexOf(id);
        var j = i + Math.Sign(yon);
        if (i >= 0 && j >= 0 && j < idler.Count)
        {
            (idler[i], idler[j]) = (idler[j], idler[i]);
            await AntrenmanGunuIslemleri.SiralaAsync(db, idler, ct);
        }

        return RedirectToPage();
    }

    private async Task YukleAsync(CancellationToken ct)
    {
        var hepsi = await AntrenmanGunuIslemleri.GunlerAsync(db, null, ct);
        Gunler = hepsi.Where(g => !g.Arsivlendi).ToList();
        Arsiv = hepsi.Where(g => g.Arsivlendi).ToList();
    }
}
