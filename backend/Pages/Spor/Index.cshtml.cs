using System.Globalization;
using Kafamdakiler.Data;
using Kafamdakiler.Olcum;
using Kafamdakiler.Spor;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;

namespace Kafamdakiler.Pages.Spor;

// The workout screen: the open workout or the day whose turn it is, the charts and the history (SporRaporu, the same as the API).
public class IndexModel(AppDbContext db, TimeProvider saat) : PageModel
{
    private const int ListeBoyu = 20;

    [BindProperty(Name = "aralik", SupportsGet = true)]
    public string? AralikKodu { get; set; }

    [BindProperty(SupportsGet = true)]
    public bool Hepsi { get; set; }

    public DateOnly Bugun { get; private set; }

    public SporDurumDto Durum { get; private set; } = null!;

    // The days that can be started, the one whose turn it is first.
    public List<GunDto> Gunler { get; private set; } = [];

    public GunDto? Siradaki { get; private set; }

    public Aralik Donem { get; private set; } = null!;

    public SporGrafikDto Grafik { get; private set; } = null!;

    public List<AntrenmanOzetDto> Gecmis { get; private set; } = [];

    public bool DahaVar { get; private set; }

    public string? Hata { get; private set; }

    public string? YazilanGun { get; private set; }

    public Guid? YazilanGunId { get; private set; }

    [TempData]
    public string? Bildirim { get; set; }

    public async Task OnGetAsync(CancellationToken ct) => await YukleAsync(ct);

    // `gunId` null: a free workout. `gun`: the date of a past one; left out: today.
    public async Task<IActionResult> OnPostBaslatAsync(Guid? gunId, string? gun, CancellationToken ct)
    {
        DateOnly? tarih = null;
        if (!string.IsNullOrWhiteSpace(gun))
        {
            if (!DateOnly.TryParseExact(gun, "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, out var okunan))
                return await ReddetAsync("Gün okunamadı.", gun, gunId, ct);
            tarih = okunan;
        }

        var (sonuc, id, acik, _) = await AntrenmanIslemleri.BaslatAsync(db, saat, new AntrenmanBaslatDto { GunId = gunId, Gun = tarih }, ct);
        if (sonuc.Basarili)
            return RedirectToPage("Antrenman", new { id });

        if (acik is { } acikId)
        {
            Bildirim = sonuc.Mesaj;
            return RedirectToPage("Antrenman", new { id = acikId });
        }

        return await ReddetAsync(sonuc.Mesaj!, gun, gunId, ct);
    }

    private async Task<IActionResult> ReddetAsync(string hata, string? gun, Guid? gunId, CancellationToken ct)
    {
        (Hata, YazilanGun, YazilanGunId) = (hata, gun, gunId);
        await YukleAsync(ct);
        return Page();
    }

    private async Task YukleAsync(CancellationToken ct)
    {
        Bugun = AntrenmanIslemleri.Bugun(saat);
        Durum = await SporRaporu.DurumAsync(db, saat, ct);
        Gunler = await AntrenmanGunuIslemleri.GunlerAsync(db, false, ct);
        Siradaki = Gunler.FirstOrDefault(g => g.Id == Durum.SiradakiGunId);
        Donem = Aralik.Coz(AralikKodu, Bugun) ?? Aralik.Coz(null, Bugun)!;
        AralikKodu = Donem.Kod;
        Grafik = await SporRaporu.GrafikAsync(db, Donem, null, ct);
        var liste = await SporRaporu.OzetlerAsync(db, null, null, true, Hepsi ? null : ListeBoyu + 1, ct);
        DahaVar = !Hepsi && liste.Count > ListeBoyu;
        Gecmis = DahaVar ? liste.Take(ListeBoyu).ToList() : liste;
    }
}
