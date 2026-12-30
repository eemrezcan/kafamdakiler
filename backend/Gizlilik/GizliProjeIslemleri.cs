using Kafamdakiler.Beyin;
using Kafamdakiler.Data;
using Kafamdakiler.Isler;
using Microsoft.EntityFrameworkCore;
using Npgsql;

namespace Kafamdakiler.Gizlilik;

// Hiding and unhiding a project (K-0046/m04). Both write one row of GizliProjeler; nothing of the project is deleted or changed.
public class GizliProjeIslemleri(AppDbContext db, BeyinIstemcisi beyin, TimeProvider saat, ILogger<GizliProjeIslemleri> log)
{
    public Task<List<GizliProjeDto>> ListeAsync(CancellationToken ct) =>
        db.GizliProjeler.AsNoTracking().OrderBy(p => p.GizlenmeAni).Select(p => new GizliProjeDto(p.Kimlik, p.Ad, p.GizlenmeAni)).ToListAsync(ct);

    // The project's name and task ids are read while it can still be seen. A brain that cannot be read refuses: what cannot be listed
    // cannot be hidden.
    public async Task<BeyinYaniti<GizliProjeDto>> GizleAsync(string kimlik, CancellationToken ct)
    {
        if (await db.GizliProjeler.AsNoTracking().FirstOrDefaultAsync(p => p.Kimlik == kimlik, ct) is { } gizli)
            return Tamam(gizli);

        var projeler = await BeyinOkuma.ProjelerAl(beyin, log, ct);
        if (!projeler.Basarili)
            return new BeyinYaniti<GizliProjeDto>(projeler.Durum, Baslik: projeler.Baslik, Ayrinti: projeler.Ayrinti);
        if (projeler.Veri!.FirstOrDefault(p => p.Kimlik == kimlik) is not { } proje)
            return new BeyinYaniti<GizliProjeDto>(StatusCodes.Status404NotFound, Baslik: "Bulunamadı", Ayrinti: "Böyle bir proje yok.");
        var gorevler = await BeyinOkuma.TumGorevlerAl(beyin, log, ct);
        if (!gorevler.Basarili)
            return new BeyinYaniti<GizliProjeDto>(gorevler.Durum, Baslik: gorevler.Baslik, Ayrinti: gorevler.Ayrinti);

        var yeni = new GizliProje
        {
            Kimlik = kimlik,
            Ad = proje.Baslik.Length <= 200 ? proje.Baslik : proje.Baslik[..200],
            Gorevler = gorevler.Veri!.Where(g => g.Proje == kimlik).Select(g => g.Kimlik).Distinct().ToList(),
            GizlenmeAni = saat.GetUtcNow(),
        };
        db.GizliProjeler.Add(yeni);
        try
        {
            await db.SaveChangesAsync(ct);
        }
        catch (DbUpdateException e) when (e.InnerException is PostgresException { SqlState: PostgresErrorCodes.UniqueViolation })
        {
            // Two requests at once: the other one hid it, which is what was asked.
        }

        return Tamam(yeni);
    }

    public Task GosterAsync(string kimlik, CancellationToken ct) => db.GizliProjeler.Where(p => p.Kimlik == kimlik).ExecuteDeleteAsync(ct);

    private static BeyinYaniti<GizliProjeDto> Tamam(GizliProje p) => new(StatusCodes.Status200OK, new GizliProjeDto(p.Kimlik, p.Ad, p.GizlenmeAni));
}
