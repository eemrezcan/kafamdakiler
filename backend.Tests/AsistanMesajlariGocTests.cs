using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Infrastructure;
using Microsoft.EntityFrameworkCore.Migrations;

namespace Kafamdakiler.Tests;

// The migration that removes the old assistant's conversation: a table with rows goes, the rest of the data stays,
// and the way back puts the table in place empty.
public class AsistanMesajlariGocTests : IAsyncLifetime
{
    private const string Onceki = "20261231161955_HaftalikOzetEkrani";

    private readonly TestVeritabani _vt = new();

    public ValueTask InitializeAsync() => _vt.InitializeAsync();

    public ValueTask DisposeAsync() => _vt.DisposeAsync();

    private static CancellationToken Ct => TestContext.Current.CancellationToken;

    [Fact]
    public async Task TheConversationGoes_TheRestStays_AndTheWayBackIsAnEmptyTable()
    {
        await using (var db = _vt.YeniDb())
        {
            await db.Database.EnsureDeletedAsync(Ct);
            await db.Database.GetService<IMigrator>().MigrateAsync(Onceki, Ct);
            await db.Database.ExecuteSqlRawAsync("""
                INSERT INTO "AsistanMesajlari" ("Id", "KullaniciId", "Zaman", "Tur", "Metin", "Kaynak", "GirdiId")
                    VALUES (gen_random_uuid(), gen_random_uuid(), now(), 'Kullanici', 'eski söz', 'yazi', gen_random_uuid());
                INSERT INTO "GizliProjeler" ("Kimlik", "Ad", "Gorevler", "GizlenmeAni") VALUES ('balkon', 'Balkon', ARRAY['sula'], now());
                INSERT INTO "EylemIzinleri" ("Tur", "Kip", "ArdArdaRed", "GuncellemeAni") VALUES ('gorev-ekle', 'Yasak', 1, now());
                """, Ct);
        }

        await using var sonra = _vt.YeniDb();
        var gocmen = sonra.Database.GetService<IMigrator>();
        await gocmen.MigrateAsync(null, Ct);

        Assert.False(await TabloVarAsync(sonra));
        Assert.Equal("gorev-ekle", (await sonra.EylemIzinleri.AsNoTracking().SingleAsync(Ct)).Tur);
        // The hidden-record query used to read the table: with a hidden project in place it still runs.
        Assert.Empty(await sonra.GizliKayitlar.ToListAsync(Ct));

        await gocmen.MigrateAsync(Onceki, Ct);
        Assert.True(await TabloVarAsync(sonra));
        Assert.Equal(0, await sonra.Database.SqlQueryRaw<int>("""SELECT count(*)::int AS "Value" FROM "AsistanMesajlari" """).SingleAsync(Ct));

        await gocmen.MigrateAsync(null, Ct);
        Assert.False(await TabloVarAsync(sonra));
    }

    private static Task<bool> TabloVarAsync(DbContext db) =>
        db.Database.SqlQueryRaw<bool>("""SELECT to_regclass('"AsistanMesajlari"') IS NOT NULL AS "Value" """).SingleAsync(Ct);
}
