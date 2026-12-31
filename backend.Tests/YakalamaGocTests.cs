using Kafamdakiler.Yakalamalar;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Infrastructure;
using Microsoft.EntityFrameworkCore.Migrations;

namespace Kafamdakiler.Tests;

// The migration that adds the reading of captures (K-0047). What matters most: the captures that were already there never go to
// Claude, and nothing is lost, forwards or back.
public class YakalamaGocTests : IAsyncLifetime
{
    private const string Onceki = "20261230192857_GizliProjeVeGunlukKapanis";

    private readonly TestVeritabani _vt = new();

    public ValueTask InitializeAsync() => _vt.InitializeAsync();

    public ValueTask DisposeAsync() => _vt.DisposeAsync();

    private static CancellationToken Ct => TestContext.Current.CancellationToken;

    private static async Task<bool> KolonVarAsync(Data.AppDbContext db, string tablo, string kolon) =>
        await db.Database.SqlQuery<bool>(
            $"""SELECT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_name = {tablo} AND column_name = {kolon}) AS "Value" """).SingleAsync(Ct);

    [Fact]
    public async Task TheMigrations_MatchTheModel_AndRunOnAnEmptyDatabase_ForwardsAndBack()
    {
        await using var db = _vt.YeniDb();
        await db.Database.EnsureDeletedAsync(Ct);
        var gocmen = db.Database.GetService<IMigrator>();
        await gocmen.MigrateAsync(null, Ct);

        Assert.False(db.Database.HasPendingModelChanges());
        Assert.True(await KolonVarAsync(db, "Yakalamalar", "Okuma"));

        await gocmen.MigrateAsync(Onceki, Ct);

        Assert.False(await KolonVarAsync(db, "Yakalamalar", "Okuma"));
        Assert.False(await KolonVarAsync(db, "Eylemler", "YakalamaId"));

        await gocmen.MigrateAsync(null, Ct);

        Assert.Empty(await db.Database.GetPendingMigrationsAsync(Ct));
    }

    [Fact]
    public async Task OnAFilledDatabase_TheOldCapturesAreClosedToClaude_AndNothingIsLost_ForwardsAndBack()
    {
        var yakalama = Guid.CreateVersion7();
        var eylem = Guid.CreateVersion7();
        await using var db = _vt.YeniDb();
        await db.Database.EnsureDeletedAsync(Ct);
        var gocmen = db.Database.GetService<IMigrator>();
        await gocmen.MigrateAsync(Onceki, Ct);
        await db.Database.ExecuteSqlAsync($"""
            INSERT INTO "Yakalamalar" ("Id", "Metin", "Durum", "YakalandiAt", "CreatedAt", "GuncellendiAt", "DenemeSayisi")
            VALUES ({yakalama}, 'eski yakalama', 'Bekliyor', now(), now(), now(), 0)
            """, Ct);
        await db.Database.ExecuteSqlAsync($$"""
            INSERT INTO "Eylemler" ("Id", "Tur", "Yuk", "Ozet", "Kaynak", "DisKaynak", "Durum", "CreatedAt")
            VALUES ({{eylem}}, 'hatirlatici-kur', '{}', 'eski öneri', 'gmail', TRUE, 'Bekliyor', now())
            """, Ct);

        await gocmen.MigrateAsync(null, Ct);

        var y = await db.Yakalamalar.AsNoTracking().SingleAsync(Ct);
        Assert.Equal((yakalama, "eski yakalama", false, YakalamaOkumasi.Kapali, 0), (y.Id, y.Metin, y.ClaudeBaksin, y.Okuma, y.OkumaDenemesi));
        Assert.Null(y.SonrakiOkumaAni);
        Assert.Null(y.IslendiAt);
        var e = await db.Eylemler.AsNoTracking().SingleAsync(Ct);
        Assert.Equal((eylem, null), (e.Id, e.YakalamaId));

        await gocmen.MigrateAsync(Onceki, Ct);
        await gocmen.MigrateAsync(null, Ct);

        Assert.Equal("eski yakalama", (await db.Yakalamalar.AsNoTracking().SingleAsync(Ct)).Metin);
        Assert.Single(await db.Eylemler.AsNoTracking().ToListAsync(Ct));
    }

    [Fact]
    public async Task DeletingACapture_LeavesItsActions_WithoutTheCapture()
    {
        await using var db = _vt.YeniDb();
        await db.Database.EnsureDeletedAsync(Ct);
        await db.Database.MigrateAsync(Ct);
        var y = new Yakalama { Metin = "x", YakalandiAt = DateTimeOffset.UtcNow };
        db.Yakalamalar.Add(y);
        db.Eylemler.Add(new Eylemler.Eylem { Tur = "hatirlatici-kur", Ozet = "x", Kaynak = "yakala", YakalamaId = y.Id });
        await db.SaveChangesAsync(Ct);

        await db.Database.ExecuteSqlAsync($"""DELETE FROM "Yakalamalar" WHERE "Id" = {y.Id}""", Ct);

        Assert.Null((await db.Eylemler.AsNoTracking().SingleAsync(Ct)).YakalamaId);
    }
}
