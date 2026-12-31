using Kafamdakiler.Data;
using Microsoft.EntityFrameworkCore;

namespace Kafamdakiler.Gizlilik;

// What BeyinIstemcisi asks before it lets an answer of the brain out. Reading it may fail; the caller then gives nothing.
public interface IGizliProjeKaynagi
{
    Task<List<GizliProje>> OkuAsync(CancellationToken ct);

    // Tasks of a hidden project that were not known when it was hidden.
    Task GorevEkleAsync(string projeKimligi, IReadOnlyCollection<string> gorevler, CancellationToken ct);
}

// The rows of GizliProjeler. The brain client lives as long as the app, so each read takes a database scope of its own.
public class GizliProjeKaynagi(IServiceScopeFactory kapsamlar) : IGizliProjeKaynagi
{
    public async Task<List<GizliProje>> OkuAsync(CancellationToken ct)
    {
        await using var kapsam = kapsamlar.CreateAsyncScope();
        return await kapsam.ServiceProvider.GetRequiredService<AppDbContext>().GizliProjeler.AsNoTracking().ToListAsync(ct);
    }

    public async Task GorevEkleAsync(string projeKimligi, IReadOnlyCollection<string> gorevler, CancellationToken ct)
    {
        await using var kapsam = kapsamlar.CreateAsyncScope();
        var db = kapsam.ServiceProvider.GetRequiredService<AppDbContext>();
        if (await db.GizliProjeler.FindAsync([projeKimligi], ct) is not { } proje)
            return;

        proje.Gorevler = [.. proje.Gorevler.Union(gorevler)];
        await db.SaveChangesAsync(ct);
    }
}
