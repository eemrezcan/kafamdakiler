using Kafamdakiler.Data;
using Kafamdakiler.Eylemler;
using Microsoft.EntityFrameworkCore;

namespace Kafamdakiler.Yakalamalar;

// The one place that says how a capture moves as its suggestions are decided (K-0047), and how its writers take turns.
public static class YakalamaGecisleri
{
    // Everything that writes a capture or its suggestions (a decision, an edit, a delete, the reader) takes the capture's row first,
    // so they go one at a time and each sees what the one before it wrote. Holds until the caller's transaction ends.
    public static Task KilitleAsync(AppDbContext db, Guid yakalamaId, CancellationToken ct) =>
        db.Database.ExecuteSqlAsync($"""SELECT 1 FROM "Yakalamalar" WHERE "Id" = {yakalamaId} FOR UPDATE""", ct);

    // A capture's suggestions, the ones of a hidden project too: the state goes by what is there, not by what is shown.
    public static IQueryable<Eylem> Onerileri(AppDbContext db, Guid yakalamaId) =>
        db.Eylemler.IgnoreQueryFilters().Where(e => e.YakalamaId == yakalamaId);

    // After a suggestion was applied, rejected or undone. It changes the tracked capture; the caller saves it together with the decision.
    // Done (İşlenenler) when nothing of it waits or failed and something was set up; an undo brings it back to the list, and it is not
    // read again (the reading state is left as it is).
    public static async Task KararSonrasiAsync(AppDbContext db, Eylem eylem, DateTimeOffset simdi, CancellationToken ct)
    {
        if (eylem.YakalamaId is not { } id || await db.Yakalamalar.FindAsync([id], ct) is not { } y)
            return;

        if (eylem.Durum == EylemDurumu.GeriAlindi)
        {
            if (y.Durum == YakalamaDurumu.Islendi)
                GeriKoy(y);
            return;
        }

        if (y.Durum != YakalamaDurumu.Bekliyor)
            return;

        var durumlar = await Onerileri(db, id).Where(e => e.Id != eylem.Id).Select(e => e.Durum).ToListAsync(ct);
        durumlar.Add(eylem.Durum);
        if (!durumlar.Any(d => d is EylemDurumu.Bekliyor or EylemDurumu.Hatali) && durumlar.Contains(EylemDurumu.Uygulandi))
            Isle(y, simdi);
    }

    public static void Isle(Yakalama y, DateTimeOffset simdi)
    {
        y.Durum = YakalamaDurumu.Islendi;
        y.IslendiAt = simdi;
    }

    public static void GeriKoy(Yakalama y)
    {
        y.Durum = YakalamaDurumu.Bekliyor;
        y.IslendiAt = null;
    }

    // The suggestions that still wait are withdrawn (the capture changed or goes away). Nobody rejected them: the run of rejections
    // of their kind is not touched. Failed ones are closed and cut loose, so they neither hold the new reading back nor stay in the list of
    // what could not be set up. The caller saves.
    public static async Task OnerileriKaldirAsync(AppDbContext db, Guid yakalamaId, CancellationToken ct)
    {
        var acik = await Onerileri(db, yakalamaId)
            .Where(e => e.Durum == EylemDurumu.Bekliyor || e.Durum == EylemDurumu.Hatali).ToListAsync(ct);
        foreach (var e in acik)
        {
            if (e.Durum == EylemDurumu.Bekliyor)
                db.Eylemler.Remove(e);
            else
                (e.YakalamaId, e.Durum) = (null, EylemDurumu.Reddedildi);
        }
    }
}
