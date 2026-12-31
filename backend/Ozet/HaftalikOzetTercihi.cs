using Kafamdakiler.Data;
using Microsoft.EntityFrameworkCore;

namespace Kafamdakiler.Ozet;

// What the app keeps about the weekly summary (K-0049): whether to notify, and the last week whose summary was opened (the "Hafta
// bitti" card of Bugün goes away with it). One row, always row 1; without a row the notification is on.
public class HaftalikOzetAyarlari
{
    public int Id { get; set; } = 1;
    public bool Bildirim { get; set; } = true;
    public DateOnly? SonAcilanHafta { get; set; }
}

public record HaftalikOzetAyarlariDto(bool Bildirim);

public class HaftalikOzetAyarlariYazDto
{
    public bool? Bildirim { get; set; }
}

public static class HaftalikOzetTercihi
{
    public static async Task<HaftalikOzetAyarlari> OkuAsync(AppDbContext db, CancellationToken ct) =>
        await db.HaftalikOzetAyarlari.AsNoTracking().FirstOrDefaultAsync(ct) ?? new HaftalikOzetAyarlari();

    public static Task BildirimAyarlaAsync(AppDbContext db, bool bildirim, CancellationToken ct) =>
        DegistirAsync(db, a => a.Bildirim = bildirim, ct);

    // Opening the same week again writes nothing.
    public static async Task AcildiAsync(AppDbContext db, DateOnly hafta, CancellationToken ct)
    {
        if ((await OkuAsync(db, ct)).SonAcilanHafta != hafta)
            await DegistirAsync(db, a => a.SonAcilanHafta = hafta, ct);
    }

    private static async Task DegistirAsync(AppDbContext db, Action<HaftalikOzetAyarlari> degisiklik, CancellationToken ct)
    {
        var satir = await db.HaftalikOzetAyarlari.FirstOrDefaultAsync(ct);
        if (satir is null)
        {
            satir = new HaftalikOzetAyarlari();
            db.HaftalikOzetAyarlari.Add(satir);
        }

        degisiklik(satir);
        try
        {
            await db.SaveChangesAsync(ct);
        }
        catch (DbUpdateException) when (db.Entry(satir).State == EntityState.Added)
        {
            // Another request made the row first: change that one.
            db.Entry(satir).State = EntityState.Detached;
            var olan = await db.HaftalikOzetAyarlari.FirstAsync(ct);
            degisiklik(olan);
            await db.SaveChangesAsync(ct);
        }
    }
}
