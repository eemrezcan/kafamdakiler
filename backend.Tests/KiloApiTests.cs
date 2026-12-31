using System.Net;
using System.Text.Json;
using Kafamdakiler.Kilo;
using Microsoft.EntityFrameworkCore;

namespace Kafamdakiler.Tests;

// The weight API: one measurement a day, client ids, limits, the trend and the chart, and the Asistan's permissions.
public sealed class KiloApiTests(UygulamaFabrikasi uygulama) : OlcumTestTabani(uygulama)
{
    private static DateOnly Bugun => KiloIslemleri.Bugun(DateTimeOffset.UtcNow);

    private static string Tarih(int gunOnce) => Bugun.AddDays(-gunOnce).ToString("yyyy-MM-dd");

    private async Task<string> HazirlaAsync()
    {
        await using var db = Uygulama.YeniDb();
        await db.KiloOlcumleri.ExecuteDeleteAsync(Ct);
        return await GirisAsync();
    }

    [Fact]
    public async Task Crud_AddsReadsChangesAndDeletesAMeasurement()
    {
        var sahip = await HazirlaAsync();

        var ekle = await GonderAsync(HttpMethod.Post, "/api/kilo", sahip, new { kg = 82.5 });
        Assert.Equal(HttpStatusCode.Created, ekle.StatusCode);
        var olcum = await OkuAsync(ekle);
        var id = olcum.GetProperty("id").GetGuid();
        Assert.Equal(Tarih(0), olcum.GetProperty("gun").GetString());
        Assert.Equal(82.5m, olcum.GetProperty("kg").GetDecimal());
        Assert.False(olcum.GetProperty("uzerineYazildi").GetBoolean());

        Assert.Equal(HttpStatusCode.OK, (await GonderAsync(HttpMethod.Get, $"/api/kilo/{id}", sahip)).StatusCode);
        var degistir = await GonderAsync(HttpMethod.Put, $"/api/kilo/{id}", sahip, new { gun = Tarih(1), kg = 81.75 });
        Assert.Equal(HttpStatusCode.OK, degistir.StatusCode);
        Assert.Equal(81.75m, (await OkuAsync(degistir)).GetProperty("kg").GetDecimal());

        var liste = await OkuAsync(await GonderAsync(HttpMethod.Get, "/api/kilo", sahip));
        Assert.Equal(Tarih(1), Assert.Single(liste.EnumerateArray()).GetProperty("gun").GetString());
        Assert.Empty((await OkuAsync(await GonderAsync(HttpMethod.Get, $"/api/kilo?baslangic={Tarih(0)}", sahip))).EnumerateArray());

        Assert.Equal(HttpStatusCode.NoContent, (await GonderAsync(HttpMethod.Delete, $"/api/kilo/{id}", sahip)).StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, (await GonderAsync(HttpMethod.Get, $"/api/kilo/{id}", sahip)).StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, (await GonderAsync(HttpMethod.Delete, $"/api/kilo/{id}", sahip)).StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, (await GonderAsync(HttpMethod.Put, $"/api/kilo/{id}", sahip, new { kg = 80 })).StatusCode);
    }

    [Fact]
    public async Task ASecondEntryOfADay_ReplacesTheNumber_AndSaysSo()
    {
        var sahip = await HazirlaAsync();
        var ilk = await OkuAsync(await GonderAsync(HttpMethod.Post, "/api/kilo", sahip, new { id = Guid.CreateVersion7(), kg = 83 }));

        var ikinci = await GonderAsync(HttpMethod.Post, "/api/kilo", sahip, new { id = Guid.CreateVersion7(), kg = 82.4 });

        Assert.Equal(HttpStatusCode.OK, ikinci.StatusCode);
        var yanit = await OkuAsync(ikinci);
        Assert.True(yanit.GetProperty("uzerineYazildi").GetBoolean());
        Assert.Equal(83m, yanit.GetProperty("oncekiKg").GetDecimal());
        Assert.Equal(82.4m, yanit.GetProperty("kg").GetDecimal());
        // The record of the day keeps its id.
        Assert.Equal(ilk.GetProperty("id").GetGuid(), yanit.GetProperty("id").GetGuid());
        await using var db = Uygulama.YeniDb();
        Assert.Equal(82.4m, (await db.KiloOlcumleri.SingleAsync(Ct)).Kg);
    }

    [Fact]
    public async Task TheSameClientId_ReturnsTheExistingRecord_AndTwoAtOnceMakeOne()
    {
        var sahip = await HazirlaAsync();
        var id = Guid.CreateVersion7();

        var ikisi = await Task.WhenAll(
            GonderAsync(HttpMethod.Post, "/api/kilo", sahip, new { id, gun = Tarih(3), kg = 80 }),
            GonderAsync(HttpMethod.Post, "/api/kilo", sahip, new { id, gun = Tarih(3), kg = 80 }));
        Assert.All(ikisi, y => Assert.True(y.IsSuccessStatusCode));

        // A retry does not take back a later change.
        await GonderAsync(HttpMethod.Put, $"/api/kilo/{id}", sahip, new { kg = 79 });
        var tekrar = await GonderAsync(HttpMethod.Post, "/api/kilo", sahip, new { id, gun = Tarih(3), kg = 80 });
        Assert.Equal(HttpStatusCode.OK, tekrar.StatusCode);
        Assert.Equal(79m, (await OkuAsync(tekrar)).GetProperty("kg").GetDecimal());

        await using var db = Uygulama.YeniDb();
        Assert.Equal(1, await db.KiloOlcumleri.CountAsync(Ct));
    }

    [Fact]
    public async Task MovingAMeasurementOntoADayThatHasOne_IsAConflict()
    {
        var sahip = await HazirlaAsync();
        var dun = (await OkuAsync(await GonderAsync(HttpMethod.Post, "/api/kilo", sahip, new { gun = Tarih(1), kg = 80 }))).GetProperty("id").GetGuid();
        await GonderAsync(HttpMethod.Post, "/api/kilo", sahip, new { kg = 81 });

        var tasi = await GonderAsync(HttpMethod.Put, $"/api/kilo/{dun}", sahip, new { gun = Tarih(0), kg = 80 });

        Assert.Equal(HttpStatusCode.Conflict, tasi.StatusCode);
        await using var db = Uygulama.YeniDb();
        Assert.Equal(2, await db.KiloOlcumleri.CountAsync(Ct));
    }

    [Theory]
    [InlineData("""{"kg":19.99}""")]
    [InlineData("""{"kg":400.01}""")]
    [InlineData("""{"kg":80.555}""")]
    [InlineData("""{}""")]
    [InlineData("""{"kg":80,"gun":"2999-01-01"}""")]
    [InlineData("""{"kg":"abc"}""")]
    public async Task AValueThatCannotBeTaken_IsA400_AndNothingIsWritten(string govde)
    {
        var sahip = await HazirlaAsync();

        var yanit = await GonderAsync(HttpMethod.Post, "/api/kilo", sahip, JsonSerializer.Deserialize<JsonElement>(govde));

        Assert.Equal(HttpStatusCode.BadRequest, yanit.StatusCode);
        await using var db = Uygulama.YeniDb();
        Assert.False(await db.KiloOlcumleri.AnyAsync(Ct));
    }

    [Fact]
    public async Task TheEdges_20And400_AreTaken()
    {
        var sahip = await HazirlaAsync();

        Assert.Equal(HttpStatusCode.Created, (await GonderAsync(HttpMethod.Post, "/api/kilo", sahip, new { gun = Tarih(1), kg = 20 })).StatusCode);
        Assert.Equal(HttpStatusCode.Created, (await GonderAsync(HttpMethod.Post, "/api/kilo", sahip, new { kg = 400 })).StatusCode);
    }

    [Fact]
    public async Task TrendAndChart_AreComputedByTheServer_AndAnUnknownPeriodIsA400()
    {
        var sahip = await HazirlaAsync();
        var bos = await OkuAsync(await GonderAsync(HttpMethod.Get, "/api/kilo/egilim", sahip));
        Assert.False(bos.GetProperty("yeterli").GetBoolean());
        Assert.Equal(JsonValueKind.Null, bos.GetProperty("fark").ValueKind);

        await GonderAsync(HttpMethod.Post, "/api/kilo", sahip, new { gun = Tarih(8), kg = 84 });
        await GonderAsync(HttpMethod.Post, "/api/kilo", sahip, new { kg = 83 });

        var egilim = await OkuAsync(await GonderAsync(HttpMethod.Get, "/api/kilo/egilim", sahip));
        Assert.True(egilim.GetProperty("yeterli").GetBoolean());
        Assert.Equal(83.5m, egilim.GetProperty("ortalama").GetDecimal());
        Assert.Equal(-1m, egilim.GetProperty("fark").GetDecimal());
        Assert.Equal(4, egilim.GetProperty("haftalar").GetArrayLength());

        var grafik = await OkuAsync(await GonderAsync(HttpMethod.Get, "/api/kilo/grafik", sahip));
        Assert.Equal("1a", grafik.GetProperty("aralik").GetString());
        Assert.Equal("olcum", grafik.GetProperty("adim").GetString());
        Assert.Equal(2, grafik.GetProperty("olcumSayisi").GetInt32());
        Assert.Equal(-1m, grafik.GetProperty("fark").GetDecimal());
        foreach (var (aralik, adim) in new[] { ("3a", "olcum"), ("6a", "hafta"), ("1y", "hafta") })
        {
            var g = await OkuAsync(await GonderAsync(HttpMethod.Get, $"/api/kilo/grafik?aralik={aralik}", sahip));
            Assert.Equal(adim, g.GetProperty("adim").GetString());
        }

        Assert.Equal(HttpStatusCode.BadRequest, (await GonderAsync(HttpMethod.Get, "/api/kilo/grafik?aralik=2a", sahip)).StatusCode);
    }

    [Fact]
    public async Task Permissions_TheAssistantNeedsKiloOkuToReadAndKiloYazToWrite()
    {
        await HazirlaAsync();
        var asistan = await GirisAsync(UygulamaFabrikasi.AsistanEposta);
        Assert.Equal(HttpStatusCode.Unauthorized, (await GonderAsync(HttpMethod.Get, "/api/kilo", null)).StatusCode);
        foreach (var yol in new[] { "/api/kilo", "/api/kilo/egilim", "/api/kilo/grafik" })
            Assert.Equal(HttpStatusCode.Forbidden, (await GonderAsync(HttpMethod.Get, yol, asistan)).StatusCode);
        Assert.Equal(HttpStatusCode.Forbidden, (await GonderAsync(HttpMethod.Post, "/api/kilo", asistan, new { kg = 80 })).StatusCode);

        try
        {
            await IzinAsync(KiloPolicies.Oku, true);
            Assert.Equal(HttpStatusCode.OK, (await GonderAsync(HttpMethod.Get, "/api/kilo", asistan)).StatusCode);
            Assert.Equal(HttpStatusCode.Forbidden, (await GonderAsync(HttpMethod.Post, "/api/kilo", asistan, new { kg = 80 })).StatusCode);
            Assert.Equal(HttpStatusCode.Forbidden, (await GonderAsync(HttpMethod.Delete, $"/api/kilo/{Guid.NewGuid()}", asistan)).StatusCode);

            await IzinAsync(KiloPolicies.Yaz, true);
            Assert.Equal(HttpStatusCode.Created, (await GonderAsync(HttpMethod.Post, "/api/kilo", asistan, new { kg = 80 })).StatusCode);
        }
        finally
        {
            await IzinAsync(KiloPolicies.Oku, false);
            await IzinAsync(KiloPolicies.Yaz, false);
        }
    }
}
