using Kafamdakiler.Beyin;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;

namespace Kafamdakiler.Pages;

// What the pages that read the second brain share. Every read goes through BeyinOkuma's typed reads (the same hidden-record
// and closed-folder locks as /api/beyin, and never `--gizli-dahil`); this holds how a write's outcome is shown.
public abstract class BeyinSayfasi(BeyinIstemcisi beyin, ILogger<BeyinIstemcisi> gunluk) : PageModel
{
    protected BeyinIstemcisi Istemci => beyin;

    protected ILogger Gunluk => gunluk;

    // Short success message of a write, shown once as a toast by the layout.
    [TempData]
    public string? Bildirim { get; set; }

    // Why a write did not (fully) happen, shown once above the page.
    [TempData]
    public string? YazmaHatasi { get; set; }

    // A write's outcome as a message and a redirect back to the same page (post-redirect-get). Nothing is hidden: a
    // refusal says why, a half-done split says which days were written, an uncertain write says it may have happened.
    protected IActionResult Don(YazmaYaniti yanit, string basari)
    {
        switch (yanit.Tur)
        {
            case YazmaTuru.Tamam:
                Bildirim = basari;
                break;
            case YazmaTuru.Belirsiz when yanit.Veri is BelirsizYazmaDto belirsiz:
                YazmaHatasi = belirsiz.Ayrinti;
                break;
            default:
                YazmaHatasi = yanit.Alanlar is not null
                    ? string.Join(" ", yanit.Alanlar.Values.SelectMany(m => m))
                    : yanit.Ayrinti ?? yanit.Baslik ?? "İşlem yapılamadı.";
                break;
        }

        return DonusSonucu();
    }

    // Where a write goes back to; a page whose forms post from several views overrides it.
    protected virtual IActionResult DonusSonucu() => RedirectToPage();
}
