using Microsoft.EntityFrameworkCore;

namespace Kafamdakiler.Data;

// Settings kept as one row (always row 1), made the first time something is saved.
public static class TekSatir
{
    // Two first saves at once: the later one changes the row the other made instead of failing on its key.
    public static async Task TekSatiriYazAsync<T>(this AppDbContext db, Action<T> degisiklik, CancellationToken ct) where T : class, new()
    {
        var satir = await db.Set<T>().FirstOrDefaultAsync(ct);
        if (satir is null)
        {
            satir = new T();
            db.Add(satir);
        }

        degisiklik(satir);
        try
        {
            await db.SaveChangesAsync(ct);
        }
        catch (DbUpdateException) when (db.Entry(satir).State == EntityState.Added)
        {
            db.Entry(satir).State = EntityState.Detached;
            degisiklik(await db.Set<T>().FirstAsync(ct));
            await db.SaveChangesAsync(ct);
        }
    }
}
