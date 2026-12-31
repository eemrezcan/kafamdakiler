using Kafamdakiler.Data;
using Kafamdakiler.Olcum;
using Kafamdakiler.Spor;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;
using Microsoft.EntityFrameworkCore;

namespace Kafamdakiler.Pages.Spor;

// One exercise: its heaviest set and volume over a period, and what was done each time.
public class HareketModel(AppDbContext db, TimeProvider saat) : PageModel
{
    private const int ListeBoyu = 30;

    [BindProperty(Name = "aralik", SupportsGet = true)]
    public string? AralikKodu { get; set; }

    public DateOnly Bugun { get; private set; }

    public HareketDto Hareket { get; private set; } = null!;

    public Aralik Donem { get; private set; } = null!;

    public SporGrafikDto Grafik { get; private set; } = null!;

    public List<HareketGecmisiDto> Gecmis { get; private set; } = [];

    public async Task<IActionResult> OnGetAsync(Guid id, CancellationToken ct)
    {
        if (await db.Hareketler.AsNoTracking().FirstOrDefaultAsync(h => h.Id == id, ct) is not { } hareket)
            return NotFound();

        Hareket = SporIslemleri.DtoYap(hareket);
        Bugun = AntrenmanIslemleri.Bugun(saat);
        Donem = Aralik.Coz(AralikKodu, Bugun) ?? Aralik.Coz(null, Bugun)!;
        Grafik = await SporRaporu.GrafikAsync(db, Donem, id, ct);
        Gecmis = await SporRaporu.HareketGecmisiAsync(db, id, ListeBoyu, ct);
        return Page();
    }
}
