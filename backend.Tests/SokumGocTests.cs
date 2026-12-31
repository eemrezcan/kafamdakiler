using Kafamdakiler.Bildirimler;
using Kafamdakiler.Eylemler;
using Microsoft.AspNetCore.Identity;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Infrastructure;
using Microsoft.EntityFrameworkCore.Migrations;

namespace Kafamdakiler.Tests;

// The migration that takes out the inbox and the project repos (K-0042): two tables drop, and the rows that name the removed
// kinds of work are deleted with them. Run on an empty database, on a filled one, and back down.
public class SokumGocTests : IAsyncLifetime
{
    private const string Onceki = "20261208174040_YapilacakOncelik";

    private readonly TestVeritabani _vt = new();

    public ValueTask InitializeAsync() => _vt.InitializeAsync();

    public ValueTask DisposeAsync() => _vt.DisposeAsync();

    private static CancellationToken Ct => TestContext.Current.CancellationToken;

    private static async Task<bool> TabloVarAsync(Data.AppDbContext db, string ad) =>
        await db.Database.SqlQuery<bool>($"""SELECT to_regclass({'"' + ad + '"'}) IS NOT NULL AS "Value" """).SingleAsync(Ct);

    [Fact]
    public async Task TheMigrations_MatchTheModel_AndRunOnAnEmptyDatabase()
    {
        // A second context on a database made by the migrations themselves, not by EnsureCreated.
        await using var db = _vt.YeniDb();
        await db.Database.EnsureDeletedAsync(Ct);
        await db.Database.MigrateAsync(Ct);

        Assert.False(db.Database.HasPendingModelChanges());
        Assert.Empty(await db.Database.GetPendingMigrationsAsync(Ct));
        Assert.False(await TabloVarAsync(db, "GelenKartlari"));
        Assert.False(await TabloVarAsync(db, "ProjeRepolari"));
        Assert.True(await TabloVarAsync(db, "Eylemler"));
    }

    [Fact]
    public async Task TheMigration_OnAFilledDatabase_DeletesOnlyTheRowsOfTheRemovedKinds()
    {
        var kisi = Guid.CreateVersion7();
        await using (var db = _vt.YeniDb())
        {
            await db.Database.EnsureDeletedAsync(Ct);
            await db.Database.GetService<IMigrator>().MigrateAsync(Onceki, Ct);

            // The tables both versions share are written with the model; the two that go, and the actions (which have gained a
            // column since), with SQL.
            db.Users.Add(new IdentityUser<Guid> { Id = kisi, UserName = "goc@test" });
            foreach (var tur in new[] { "yerlestir", "is-ac", "hatirlatici-kur" })
            {
                await db.Database.ExecuteSqlAsync($$"""
                    INSERT INTO "Eylemler" ("Id", "Tur", "Yuk", "Ozet", "Kaynak", "DisKaynak", "Durum", "CreatedAt")
                    VALUES ({{Guid.CreateVersion7()}}, {{tur}}, '{}', {{tur}}, 'yazi', FALSE, 'Bekliyor', now())
                    """, Ct);
                db.EylemIzinleri.Add(new EylemIzni { Tur = tur });
            }

            foreach (var kaynak in new[] { "is", "hatirlatici" })
                db.Bildirimler.Add(new Bildirim { KullaniciId = kisi, Baslik = kaynak, Metin = "m", KaynakTuru = kaynak });
            foreach (var izin in new[] { "isler.oku", "isler.yaz", "gelen.oku", "gelen.yaz", "gun.oku" })
                db.UserClaims.Add(new IdentityUserClaim<Guid> { UserId = kisi, ClaimType = "izin", ClaimValue = izin });
            await db.SaveChangesAsync(Ct);

            await db.Database.ExecuteSqlRawAsync("""
                INSERT INTO "GelenKartlari" ("Kart", "DenemeSayisi", "LaptoptaIslenecek") VALUES ('gelen/a.md', 0, FALSE);
                INSERT INTO "ProjeRepolari" ("ProjeKimligi", "Depo", "GuncellendiAt") VALUES ('kitap-kulubu', 'emre/kitap', now());
                """, Ct);
        }

        await using var sonra = _vt.YeniDb();
        await sonra.Database.MigrateAsync(Ct);

        Assert.Equal("hatirlatici-kur", Assert.Single(await sonra.Eylemler.ToListAsync(Ct)).Tur);
        Assert.Equal("hatirlatici-kur", Assert.Single(await sonra.EylemIzinleri.ToListAsync(Ct)).Tur);
        Assert.Equal("hatirlatici", Assert.Single(await sonra.Bildirimler.ToListAsync(Ct)).KaynakTuru);
        Assert.Equal("gun.oku", Assert.Single(await sonra.UserClaims.ToListAsync(Ct)).ClaimValue);
        Assert.False(await TabloVarAsync(sonra, "GelenKartlari"));
        Assert.False(await TabloVarAsync(sonra, "ProjeRepolari"));
    }

    [Fact]
    public async Task TheMigration_GoesDownToTheTwoTables_AndUpAgain()
    {
        await using var db = _vt.YeniDb();
        await db.Database.EnsureDeletedAsync(Ct);
        var gocmen = db.Database.GetService<IMigrator>();
        await gocmen.MigrateAsync(null, Ct);

        await gocmen.MigrateAsync(Onceki, Ct);

        Assert.True(await TabloVarAsync(db, "GelenKartlari"));
        Assert.True(await TabloVarAsync(db, "ProjeRepolari"));

        await gocmen.MigrateAsync(null, Ct);

        Assert.Empty(await db.Database.GetPendingMigrationsAsync(Ct));
        Assert.False(await TabloVarAsync(db, "GelenKartlari"));
    }
}
