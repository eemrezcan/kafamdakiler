using System.Net;
using Kafamdakiler.Spor;
using Microsoft.EntityFrameworkCore;

namespace Kafamdakiler.Tests;

// The exercise API: CRUD, one name once, client ids, the sample list, and the Asistan's permissions.
public sealed class HareketApiTests(UygulamaFabrikasi uygulama) : OlcumTestTabani(uygulama)
{
    private const string Yol = "/api/spor/hareketler";

    private async Task<string> HazirlaAsync()
    {
        await using var db = Uygulama.YeniDb();
        await db.Hareketler.ExecuteDeleteAsync(Ct);
        return await GirisAsync();
    }

    [Fact]
    public async Task Crud_AddsChangesArchivesAndDeletesAnExercise()
    {
        var sahip = await HazirlaAsync();

        var ekle = await GonderAsync(HttpMethod.Post, Yol, sahip, new { ad = "  Bench   press ", kasGrubu = "gogus" });
        Assert.Equal(HttpStatusCode.Created, ekle.StatusCode);
        var h = await OkuAsync(ekle);
        var id = h.GetProperty("id").GetGuid();
        Assert.Equal("Bench press", h.GetProperty("ad").GetString());
        Assert.Equal("gogus", h.GetProperty("kasGrubu").GetString());

        var degistir = await GonderAsync(HttpMethod.Put, $"{Yol}/{id}", sahip, new { ad = "Bench Press", kasGrubu = "triceps", arsivlendi = true });
        Assert.Equal(HttpStatusCode.OK, degistir.StatusCode);
        Assert.True((await OkuAsync(degistir)).GetProperty("arsivlendi").GetBoolean());

        Assert.Empty((await OkuAsync(await GonderAsync(HttpMethod.Get, Yol, sahip))).EnumerateArray());
        Assert.Single((await OkuAsync(await GonderAsync(HttpMethod.Get, $"{Yol}?arsiv=true", sahip))).EnumerateArray());

        Assert.Equal(HttpStatusCode.NoContent, (await GonderAsync(HttpMethod.Delete, $"{Yol}/{id}", sahip)).StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, (await GonderAsync(HttpMethod.Get, $"{Yol}/{id}", sahip)).StatusCode);
    }

    [Fact]
    public async Task TheSameNameTwice_IsAConflict_ThatSaysWhichOneHoldsIt()
    {
        var sahip = await HazirlaAsync();
        var ilk = (await OkuAsync(await GonderAsync(HttpMethod.Post, Yol, sahip, new { ad = "Incline press", kasGrubu = "gogus" }))).GetProperty("id").GetGuid();
        var diger = (await OkuAsync(await GonderAsync(HttpMethod.Post, Yol, sahip, new { ad = "Squat", kasGrubu = "bacak" }))).GetProperty("id").GetGuid();

        var yeni = await GonderAsync(HttpMethod.Post, Yol, sahip, new { ad = "INCLINE  PRESS", kasGrubu = "omuz" });
        Assert.Equal(HttpStatusCode.Conflict, yeni.StatusCode);
        Assert.Equal(ilk, (await OkuAsync(yeni)).GetProperty("mevcutId").GetGuid());
        var ad = await GonderAsync(HttpMethod.Put, $"{Yol}/{diger}", sahip, new { ad = "incline press", kasGrubu = "bacak" });
        Assert.Equal(HttpStatusCode.Conflict, ad.StatusCode);

        await using var db = Uygulama.YeniDb();
        Assert.Equal(["Incline press", "Squat"], await db.Hareketler.OrderBy(x => x.Ad).Select(x => x.Ad).ToListAsync(Ct));
    }

    [Fact]
    public async Task TheSameClientId_ReturnsTheExistingExercise()
    {
        var sahip = await HazirlaAsync();
        var govde = new { id = Guid.CreateVersion7(), ad = "Deadlift", kasGrubu = "sirt" };

        Assert.Equal(HttpStatusCode.Created, (await GonderAsync(HttpMethod.Post, Yol, sahip, govde)).StatusCode);
        var tekrar = await GonderAsync(HttpMethod.Post, Yol, sahip, govde);
        Assert.Equal(HttpStatusCode.OK, tekrar.StatusCode);
        Assert.Equal(govde.id, (await OkuAsync(tekrar)).GetProperty("id").GetGuid());
    }

    [Fact]
    public async Task AWrongBody_IsA400()
    {
        var sahip = await HazirlaAsync();

        foreach (var govde in new object[]
                 {
                     new { ad = "", kasGrubu = "gogus" }, new { ad = "   ", kasGrubu = "gogus" }, new { ad = new string('a', 101), kasGrubu = "gogus" },
                     new { ad = "x" }, new { ad = "x", kasGrubu = "kanat" }, new { ad = "x", kasGrubu = 99 },
                 })
        {
            Assert.Equal(HttpStatusCode.BadRequest, (await GonderAsync(HttpMethod.Post, Yol, sahip, govde)).StatusCode);
        }

        await using var db = Uygulama.YeniDb();
        Assert.False(await db.Hareketler.AnyAsync(Ct));
    }

    [Fact]
    public async Task TheSampleList_IsAddedOnlyWhenAsked_AndOnlyWhatIsMissing()
    {
        var sahip = await HazirlaAsync();
        Assert.Empty((await OkuAsync(await GonderAsync(HttpMethod.Get, Yol, sahip))).EnumerateArray());
        await GonderAsync(HttpMethod.Post, Yol, sahip, new { ad = "squat", kasGrubu = "bacak" });

        var ilk = await OkuAsync(await GonderAsync(HttpMethod.Post, $"{Yol}/ornekler", sahip));
        var ikinci = await OkuAsync(await GonderAsync(HttpMethod.Post, $"{Yol}/ornekler", sahip));

        Assert.Equal(SporIslemleri.Ornekler.Count - 1, ilk.GetProperty("eklenen").GetInt32());
        Assert.Equal(0, ikinci.GetProperty("eklenen").GetInt32());
        Assert.Equal(SporIslemleri.Ornekler.Count, (await OkuAsync(await GonderAsync(HttpMethod.Get, Yol, sahip))).GetArrayLength());
    }

    [Fact]
    public async Task Permissions_TheAssistantNeedsSporOkuToReadAndSporYazToWrite()
    {
        await HazirlaAsync();
        var asistan = await GirisAsync(UygulamaFabrikasi.AsistanEposta);
        var govde = new { ad = "Squat", kasGrubu = "bacak" };
        Assert.Equal(HttpStatusCode.Unauthorized, (await GonderAsync(HttpMethod.Get, Yol, null)).StatusCode);
        Assert.Equal(HttpStatusCode.Forbidden, (await GonderAsync(HttpMethod.Get, Yol, asistan)).StatusCode);
        Assert.Equal(HttpStatusCode.Forbidden, (await GonderAsync(HttpMethod.Post, Yol, asistan, govde)).StatusCode);
        Assert.Equal(HttpStatusCode.Forbidden, (await GonderAsync(HttpMethod.Post, $"{Yol}/ornekler", asistan)).StatusCode);

        try
        {
            await IzinAsync(SporPolicies.Oku, true);
            Assert.Equal(HttpStatusCode.OK, (await GonderAsync(HttpMethod.Get, Yol, asistan)).StatusCode);
            Assert.Equal(HttpStatusCode.Forbidden, (await GonderAsync(HttpMethod.Post, Yol, asistan, govde)).StatusCode);

            await IzinAsync(SporPolicies.Yaz, true);
            Assert.Equal(HttpStatusCode.Created, (await GonderAsync(HttpMethod.Post, Yol, asistan, govde)).StatusCode);
        }
        finally
        {
            await IzinAsync(SporPolicies.Oku, false);
            await IzinAsync(SporPolicies.Yaz, false);
        }
    }
}
