using Kafamdakiler.Eylemler;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Infrastructure;
using Microsoft.EntityFrameworkCore.Migrations;

namespace Kafamdakiler.Tests;

// The migration that retires the mode which applied suggestions by itself (K-0044/m03): the rows that hold it ask again,
// and no row is deleted.
public class KendinYapGocTests : IAsyncLifetime
{
    private const string Onceki = "20261231150330_AddWorkoutsAndWeight";

    private readonly TestVeritabani _vt = new();

    public ValueTask InitializeAsync() => _vt.InitializeAsync();

    public ValueTask DisposeAsync() => _vt.DisposeAsync();

    private static CancellationToken Ct => TestContext.Current.CancellationToken;

    [Fact]
    public async Task StoredKendinYapRows_AskFromNowOn_AndNothingElseChanges()
    {
        await using (var db = _vt.YeniDb())
        {
            await db.Database.EnsureDeletedAsync(Ct);
            await db.Database.GetService<IMigrator>().MigrateAsync(Onceki, Ct);
            // The model can no longer write the old value, so the rows are written with SQL.
            await db.Database.ExecuteSqlRawAsync("""
                INSERT INTO "EylemIzinleri" ("Tur", "Kip", "ArdArdaRed", "GuncellemeAni") VALUES
                    ('hatirlatici-kur', 'KendinYap', 2, now()), ('takvim-ekle', 'Yasak', 0, now()), ('gorev-ekle', 'Sor', 1, now());
                """, Ct);
        }

        await using var sonra = _vt.YeniDb();
        await sonra.Database.MigrateAsync(Ct);

        var satirlar = await sonra.EylemIzinleri.AsNoTracking().OrderBy(i => i.Tur).ToListAsync(Ct);
        Assert.Equal(
            [("gorev-ekle", EylemKipi.Sor, 1), ("hatirlatici-kur", EylemKipi.Sor, 2), ("takvim-ekle", EylemKipi.Yasak, 0)],
            satirlar.Select(i => (i.Tur, i.Kip, i.ArdArdaRed)));
    }
}
