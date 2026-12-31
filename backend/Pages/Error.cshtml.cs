using System.Diagnostics;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;

namespace Kafamdakiler.Pages;

/// <summary>The page shown for a failed request: an address that leads nowhere, a form that went stale, or an error of the app itself.</summary>
[ResponseCache(Duration = 0, Location = ResponseCacheLocation.None, NoStore = true)]
[IgnoreAntiforgeryToken]
public class ErrorModel : PageModel
{
    [BindProperty(SupportsGet = true)]
    public int? Kod { get; set; }

    /// <summary>Only for the app's own errors: the id that finds the error in the server's log.</summary>
    public string? IstekKimligi => Kod is >= 400 and < 500 ? null : Activity.Current?.Id ?? HttpContext.TraceIdentifier;

    public string Baslik => Kod switch
    {
        404 => "Böyle bir sayfa yok",
        >= 400 and < 500 => "Bu istek işlenemedi",
        _ => "Bir şeyler ters gitti",
    };

    public string Aciklama => Kod switch
    {
        404 => "Silinmiş ya da adresi değişmiş olabilir.",
        >= 400 and < 500 => "Sayfa uzun süre açık kalmış olabilir; yeniden açıp tekrar dene.",
        _ => "Yaptığın iş kaydedilmemiş olabilir; geri dönüp tekrar dene.",
    };
}
