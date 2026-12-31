using System.Net;
using System.Text.Json;
using Kafamdakiler.Spor;
using Microsoft.EntityFrameworkCore;

namespace Kafamdakiler.Tests;

// The workout API: planned days, the one open workout, prefill and confirming, finishing, history, charts and permissions.
public sealed class SporApiTests(UygulamaFabrikasi uygulama) : OlcumTestTabani(uygulama)
{
    private string _sahip = "";

    private static DateOnly Bugun => AntrenmanIslemleri.Bugun(TimeProvider.System);

    private static string Tarih(int gunOnce) => Bugun.AddDays(-gunOnce).ToString("yyyy-MM-dd");

    private async Task HazirlaAsync()
    {
        await using var db = Uygulama.YeniDb();
        await db.Antrenmanlar.ExecuteDeleteAsync(Ct);
        await db.AntrenmanGunleri.ExecuteDeleteAsync(Ct);
        await db.Hareketler.ExecuteDeleteAsync(Ct);
        _sahip = await GirisAsync();
    }

    private async Task<JsonElement> IsteAsync(HttpMethod yontem, string yol, object? govde = null, HttpStatusCode beklenen = HttpStatusCode.OK)
    {
        var yanit = await GonderAsync(yontem, yol, _sahip, govde);
        var metin = await yanit.Content.ReadAsStringAsync(Ct);
        Assert.True(beklenen == yanit.StatusCode, $"{yontem} {yol}: {(int)yanit.StatusCode} {metin}");
        return metin.Length == 0 ? default : await OkuAsync(yanit);
    }

    private Task<JsonElement> OkuYolAsync(string yol) => IsteAsync(HttpMethod.Get, yol);

    private static Guid Id(JsonElement e) => e.GetProperty("id").GetGuid();

    private async Task<Guid> HareketAsync(string ad, string tur = "agirlik", bool tekDambil = false, string kas = "gogus") =>
        Id(await IsteAsync(HttpMethod.Post, "/api/spor/hareketler",
            new { ad, kasGrubu = kas, tur, tekDambil }, HttpStatusCode.Created));

    private static object Satir(Guid hareketId, int set = 3, int alt = 8, int ust = 10, int isinma = 0) =>
        new { hareketId, setSayisi = set, tekrarAlt = alt, tekrarUst = ust, isinmaSayisi = isinma };

    private async Task<Guid> GunAsync(string ad, params object[] hareketler) =>
        Id(await IsteAsync(HttpMethod.Post, "/api/spor/gunler", new { ad, hareketler }, HttpStatusCode.Created));

    private Task<JsonElement> BaslatAsync(Guid? gunId = null, int gunOnce = 0) =>
        IsteAsync(HttpMethod.Post, "/api/spor/antrenmanlar", new { gunId, gun = Tarih(gunOnce) }, HttpStatusCode.Created);

    private Task<JsonElement> BitirAsync(Guid id, bool gunuGuncelle = false) =>
        IsteAsync(HttpMethod.Post, $"/api/spor/antrenmanlar/{id}/bitir", new { gunuGuncelle });

    private static JsonElement[] Hareketler(JsonElement antrenman) => antrenman.GetProperty("hareketler").EnumerateArray().ToArray();

    private static JsonElement[] Setler(JsonElement antrenman, int hareket = 0) =>
        Hareketler(antrenman)[hareket].GetProperty("setler").EnumerateArray().ToArray();

    private static decimal? Sayi(JsonElement e, string ad) =>
        e.GetProperty(ad).ValueKind == JsonValueKind.Null ? null : e.GetProperty(ad).GetDecimal();

    // "60x10✓ 60x8" for the sets of one exercise.
    private static string Yaz(JsonElement antrenman, int hareket = 0) => string.Join(' ', Setler(antrenman, hareket).Select(s =>
        FormattableString.Invariant($"{Sayi(s, "kilo")}x{Sayi(s, "tekrar")}{(s.GetProperty("onaylandi").GetBoolean() ? "✓" : "")}")));

    private Task<JsonElement> OnaylaAsync(JsonElement antrenman, int sira, decimal? kilo, int tekrar, int hareket = 0) =>
        IsteAsync(HttpMethod.Put, $"/api/spor/setler/{Id(Setler(antrenman, hareket)[sira])}", new { kilo, tekrar, onaylandi = true });

    // A finished workout of the day with every set done at `kilo`.
    private async Task<JsonElement> YapAsync(Guid gunId, decimal kilo, int tekrar, int gunOnce)
    {
        var a = await BaslatAsync(gunId, gunOnce);
        for (var i = 0; i < Setler(a).Length; i++)
            await OnaylaAsync(a, i, kilo, tekrar);
        return (await BitirAsync(Id(a))).GetProperty("antrenman");
    }

    [Fact]
    public async Task Days_AreAddedChangedOrderedAndArchived_AUsedOneStays()
    {
        await HazirlaAsync();
        var bench = await HareketAsync("Bench");
        var fly = await HareketAsync("Fly");
        var push1 = await GunAsync("Push 1", Satir(bench, isinma: 1), Satir(fly, set: 2, alt: 12, ust: 12));
        var push2 = await GunAsync("Push 2", Satir(bench));

        var gun = await OkuYolAsync($"/api/spor/gunler/{push1}");
        var satirlar = gun.GetProperty("hareketler").EnumerateArray().ToArray();
        Assert.Equal(["Bench", "Fly"], satirlar.Select(h => h.GetProperty("hareketAdi").GetString()));
        Assert.Equal(1, satirlar[0].GetProperty("isinmaSayisi").GetInt32());

        // The whole list is sent: the order is the array's, a row left out goes away, a kept row keeps its id.
        var degisti = await IsteAsync(HttpMethod.Put, $"/api/spor/gunler/{push1}", new
        {
            ad = "İtiş 1",
            hareketler = new object[] { new { id = Id(satirlar[1]), hareketId = fly, setSayisi = 4, tekrarAlt = 10, tekrarUst = 15 } },
        });
        var tek = Assert.Single(degisti.GetProperty("hareketler").EnumerateArray());
        Assert.Equal(Id(satirlar[1]), Id(tek));
        Assert.Equal(4, tek.GetProperty("setSayisi").GetInt32());

        await IsteAsync(HttpMethod.Put, "/api/spor/gunler/sira", new { idler = new[] { push2, push1 } }, HttpStatusCode.NoContent);
        Assert.Equal(["Push 2", "İtiş 1"],
            (await OkuYolAsync("/api/spor/gunler")).EnumerateArray().Select(g => g.GetProperty("ad").GetString()));
        await IsteAsync(HttpMethod.Put, "/api/spor/gunler/sira", new { idler = new[] { push2 } }, HttpStatusCode.BadRequest);

        // Limits: sets, targets the wrong way round, reps above 100.
        foreach (var kotu in new[] { Satir(bench, set: 21), Satir(bench, alt: 10, ust: 8), Satir(bench, alt: 8, ust: 101), Satir(Guid.NewGuid()) })
            await IsteAsync(HttpMethod.Post, "/api/spor/gunler", new { ad = "Kötü", hareketler = new[] { kotu } }, HttpStatusCode.BadRequest);
        await IsteAsync(HttpMethod.Post, "/api/spor/gunler", new { ad = " " }, HttpStatusCode.BadRequest);

        await YapAsync(push2, 60, 8, 1);
        await IsteAsync(HttpMethod.Delete, $"/api/spor/gunler/{push2}", beklenen: HttpStatusCode.Conflict);
        await IsteAsync(HttpMethod.Put, $"/api/spor/gunler/{push2}", new { ad = "Push 2", arsivlendi = true, hareketler = new[] { Satir(bench) } });
        Assert.Equal(["İtiş 1"],
            (await OkuYolAsync("/api/spor/gunler")).EnumerateArray().Select(g => g.GetProperty("ad").GetString()));
        await IsteAsync(HttpMethod.Delete, $"/api/spor/gunler/{push1}", beklenen: HttpStatusCode.NoContent);
    }

    [Fact]
    public async Task StartingADay_BringsItsSetsReady_AndNothingCountsUntilConfirmed()
    {
        await HazirlaAsync();
        var bench = await HareketAsync("Bench");
        var push = await GunAsync("Push", Satir(bench, isinma: 1));

        var a = await BaslatAsync(push);

        // No history: no weight, the lower target; the warm-up comes first.
        Assert.Equal("x8 x8 x8 x8", Yaz(a));
        Assert.Equal([true, false, false, false], Setler(a).Select(s => s.GetProperty("isinma").GetBoolean()));
        Assert.Equal(0, a.GetProperty("setSayisi").GetInt32());
        Assert.Equal(4, a.GetProperty("onaysizSet").GetInt32());
        Assert.False(a.GetProperty("yapiDegisti").GetBoolean());
        Assert.Equal(JsonValueKind.Null, Hareketler(a)[0].GetProperty("gecenSefer").ValueKind);

        // A weight set cannot be confirmed without a weight.
        await IsteAsync(HttpMethod.Put, $"/api/spor/setler/{Id(Setler(a)[1])}", new { tekrar = 8, onaylandi = true }, HttpStatusCode.BadRequest);
        foreach (var kotu in new object[] { new { kilo = 1000.5, tekrar = 8 }, new { kilo = 60.125, tekrar = 8 }, new { kilo = 60, tekrar = 1001 } })
            await IsteAsync(HttpMethod.Put, $"/api/spor/setler/{Id(Setler(a)[1])}", kotu, HttpStatusCode.BadRequest);

        // A new weight goes on to the later unconfirmed sets of the same kind, not to the warm-up.
        var b = await OnaylaAsync(a, 1, 62.5m, 10);
        Assert.Equal("x8 62.5x10✓ 62.5x8 62.5x8", Yaz(b));
        var c = await IsteAsync(HttpMethod.Put, $"/api/spor/setler/{Id(Setler(a)[2])}", new { kilo = 60, tekrar = 8 });
        Assert.Equal("x8 62.5x10✓ 60x8 60x8", Yaz(c));
        Assert.Equal(1, c.GetProperty("setSayisi").GetInt32());
        Assert.Equal(625m, c.GetProperty("hacim").GetDecimal());

        // Taking the tick back.
        var d = await IsteAsync(HttpMethod.Put, $"/api/spor/setler/{Id(Setler(a)[1])}", new { kilo = 62.5, tekrar = 10, onaylandi = false });
        Assert.Equal(0, d.GetProperty("setSayisi").GetInt32());

        // The open workout is nobody's history yet.
        Assert.Empty((await OkuYolAsync($"/api/spor/hareketler/{bench}/gecmis")).EnumerateArray());
        Assert.Equal(0, (await OkuYolAsync("/api/spor/grafik")).GetProperty("setSayisi").GetInt32());
        var durum = await OkuYolAsync("/api/spor/durum");
        Assert.Equal(Id(a), Id(durum.GetProperty("acik")));
        Assert.Equal(0, durum.GetProperty("buHafta").GetInt32());
    }

    [Fact]
    public async Task OnlyOneWorkoutIsOpen_AndTheSameClientIdReturnsIt()
    {
        await HazirlaAsync();
        var id = Guid.CreateVersion7();

        await IsteAsync(HttpMethod.Post, "/api/spor/antrenmanlar", new { id }, HttpStatusCode.Created);
        Assert.Equal(id, Id(await IsteAsync(HttpMethod.Post, "/api/spor/antrenmanlar", new { id })));

        var red = await IsteAsync(HttpMethod.Post, "/api/spor/antrenmanlar", new { }, HttpStatusCode.Conflict);
        Assert.Equal(id, red.GetProperty("acikId").GetGuid());
        await IsteAsync(HttpMethod.Post, "/api/spor/antrenmanlar",
            new { gun = Bugun.AddDays(1).ToString("yyyy-MM-dd") }, HttpStatusCode.Conflict);

        await IsteAsync(HttpMethod.Delete, $"/api/spor/antrenmanlar/{id}", beklenen: HttpStatusCode.NoContent);
        await IsteAsync(HttpMethod.Post, "/api/spor/antrenmanlar",
            new { gun = Bugun.AddDays(1).ToString("yyyy-MM-dd") }, HttpStatusCode.BadRequest);
        await IsteAsync(HttpMethod.Post, "/api/spor/antrenmanlar", new { gunId = Guid.NewGuid() }, HttpStatusCode.BadRequest);

        // Two starts at the same moment make one.
        var ikisi = await Task.WhenAll(
            GonderAsync(HttpMethod.Post, "/api/spor/antrenmanlar", _sahip, new { }),
            GonderAsync(HttpMethod.Post, "/api/spor/antrenmanlar", _sahip, new { }));
        Assert.Equal([HttpStatusCode.Created, HttpStatusCode.Conflict], ikisi.Select(y => y.StatusCode).Order());
    }

    [Fact]
    public async Task Finishing_DropsUnconfirmedSets_AndAWorkoutWithoutAnyIsNotKept()
    {
        await HazirlaAsync();
        var bench = await HareketAsync("Bench");
        var fly = await HareketAsync("Fly");
        var push = await GunAsync("Push", Satir(bench), Satir(fly));

        var bos = await BaslatAsync(push);
        var atildi = await BitirAsync(Id(bos));
        Assert.False(atildi.GetProperty("kaydedildi").GetBoolean());
        Assert.Equal(6, atildi.GetProperty("atilanSet").GetInt32());
        await IsteAsync(HttpMethod.Get, $"/api/spor/antrenmanlar/{Id(bos)}", beklenen: HttpStatusCode.NotFound);

        var a = await BaslatAsync(push);
        await OnaylaAsync(a, 0, 60, 8);
        var sonuc = await BitirAsync(Id(a));

        Assert.True(sonuc.GetProperty("kaydedildi").GetBoolean());
        Assert.Equal(5, sonuc.GetProperty("atilanSet").GetInt32());
        var bitmis = sonuc.GetProperty("antrenman");
        Assert.Equal("60x8✓", Yaz(bitmis));
        Assert.Single(Hareketler(bitmis));
        Assert.True(bitmis.GetProperty("bitti").GetBoolean());
        Assert.Equal("Push", bitmis.GetProperty("gunAdi").GetString());
        // Finishing again (an offline retry) changes nothing; a done set is not unticked.
        Assert.True((await BitirAsync(Id(a))).GetProperty("kaydedildi").GetBoolean());
        await IsteAsync(HttpMethod.Put, $"/api/spor/setler/{Id(Setler(bitmis)[0])}",
            new { kilo = 60, tekrar = 8, onaylandi = false }, HttpStatusCode.Conflict);
        // The day itself did not change.
        Assert.Equal(2, (await OkuYolAsync($"/api/spor/gunler/{push}")).GetProperty("hareketler").GetArrayLength());
    }

    [Fact]
    public async Task ChangesDuringAWorkout_ReachTheDayOnlyWhenAsked()
    {
        await HazirlaAsync();
        var bench = await HareketAsync("Bench");
        var fly = await HareketAsync("Fly");
        var dips = await HareketAsync("Dips", "vucutAgirligi", kas: "triceps");
        var push = await GunAsync("Push", Satir(bench), Satir(fly));

        // An added exercise has as many sets as the last time it was done (three when never).
        async Task<JsonElement> DegistirilmisAsync(int dipsSeti)
        {
            var a = await BaslatAsync(push);
            var id = Id(a);
            // One set more, one exercise taken out, one added.
            var fazla = await IsteAsync(HttpMethod.Post, $"/api/spor/antrenmanlar/{id}/hareketler/{Id(Hareketler(a)[0])}/setler",
                new { }, HttpStatusCode.Created);
            Assert.Equal(4, Setler(fazla).Length);
            await IsteAsync(HttpMethod.Delete, $"/api/spor/antrenmanlar/{id}/hareketler/{Id(Hareketler(a)[1])}", beklenen: HttpStatusCode.NoContent);
            var ekli = await IsteAsync(HttpMethod.Post, $"/api/spor/antrenmanlar/{id}/hareketler", new { hareketId = dips }, HttpStatusCode.Created);
            Assert.Equal(dipsSeti, Setler(ekli, 1).Length);
            Assert.True(ekli.GetProperty("yapiDegisti").GetBoolean());
            await OnaylaAsync(ekli, 0, 60, 8);
            await OnaylaAsync(ekli, 0, null, 12, hareket: 1);
            return await OkuYolAsync($"/api/spor/antrenmanlar/{id}");
        }

        var ilk = await DegistirilmisAsync(3);
        Assert.False((await BitirAsync(Id(ilk))).GetProperty("gunGuncellendi").GetBoolean());
        Assert.Equal(["Bench", "Fly"], (await OkuYolAsync($"/api/spor/gunler/{push}")).GetProperty("hareketler").EnumerateArray()
            .Select(h => h.GetProperty("hareketAdi").GetString()));

        var ikinci = await DegistirilmisAsync(1);
        Assert.True((await BitirAsync(Id(ikinci), gunuGuncelle: true)).GetProperty("gunGuncellendi").GetBoolean());
        var gun = (await OkuYolAsync($"/api/spor/gunler/{push}")).GetProperty("hareketler").EnumerateArray().ToArray();
        Assert.Equal(["Bench", "Dips"], gun.Select(h => h.GetProperty("hareketAdi").GetString()));
        Assert.Equal(4, gun[0].GetProperty("setSayisi").GetInt32());
        Assert.Equal(8, gun[0].GetProperty("tekrarAlt").GetInt32());

        // The past keeps what was done, and the finished workout can become a day of its own.
        var yeniGun = await IsteAsync(HttpMethod.Post, $"/api/spor/antrenmanlar/{Id(ilk)}/gun-olarak-kaydet",
            new { ad = "Push kısa" }, HttpStatusCode.Created);
        Assert.Equal(1, yeniGun.GetProperty("hareketler")[0].GetProperty("setSayisi").GetInt32());
    }

    [Fact]
    public async Task ASkippedExercise_DoesNotChangeTheDay_AndKeepsItsPlaceWhenTheDayIsUpdated()
    {
        await HazirlaAsync();
        var bench = await HareketAsync("Bench");
        var fly = await HareketAsync("Fly");
        var row = await HareketAsync("Row", kas: "sirt");
        var dips = await HareketAsync("Dips", kas: "triceps");
        var push = await GunAsync("Push", Satir(bench), Satir(fly, set: 2, alt: 12, ust: 15, isinma: 1), Satir(row));

        async Task<JsonElement> FlyAtlaAsync()
        {
            var a = await BaslatAsync(push);
            var atlandi = await IsteAsync(HttpMethod.Put, $"/api/spor/antrenmanlar/{Id(a)}/hareketler/{Id(Hareketler(a)[1])}", new { atlandi = true });
            Assert.False(atlandi.GetProperty("yapiDegisti").GetBoolean());
            await OnaylaAsync(atlandi, 0, 60, 8);
            return atlandi;
        }

        // Skipping alone: nothing to write back, also when asked to.
        var yalniz = await FlyAtlaAsync();
        Assert.False((await BitirAsync(Id(yalniz), gunuGuncelle: true)).GetProperty("gunGuncellendi").GetBoolean());

        var a = await FlyAtlaAsync();
        var ekli = await IsteAsync(HttpMethod.Post, $"/api/spor/antrenmanlar/{Id(a)}/hareketler", new { hareketId = dips }, HttpStatusCode.Created);
        Assert.True(ekli.GetProperty("yapiDegisti").GetBoolean());
        Assert.True((await BitirAsync(Id(a), gunuGuncelle: true)).GetProperty("gunGuncellendi").GetBoolean());

        var gun = (await OkuYolAsync($"/api/spor/gunler/{push}")).GetProperty("hareketler").EnumerateArray().ToArray();
        Assert.Equal(["Bench", "Fly", "Row", "Dips"], gun.Select(h => h.GetProperty("hareketAdi").GetString()));
        Assert.Equal(
            (2, 12, 15, 1),
            (gun[1].GetProperty("setSayisi").GetInt32(), gun[1].GetProperty("tekrarAlt").GetInt32(),
                gun[1].GetProperty("tekrarUst").GetInt32(), gun[1].GetProperty("isinmaSayisi").GetInt32()));
    }

    // What a phone sends after a workout done without a connection.
    private static object Bitmis(Guid id, Guid? gunId, Guid hareketId, DateTimeOffset basla, DateTimeOffset bitis,
        bool gunuGuncelle = false, bool onayli = true) => new
    {
        id,
        gunId,
        baslangic = basla,
        bitti = true,
        bitis,
        gunuGuncelle,
        hareketler = new[]
        {
            new
            {
                id = Guid.CreateVersion7(), hareketId, tekrarAlt = 8, tekrarUst = 10, hedefSet = 2,
                setler = new object[]
                {
                    new { id = Guid.CreateVersion7(), kilo = 60, tekrar = 8, onaylandi = onayli, onayAni = basla.AddMinutes(5) },
                    new { id = Guid.CreateVersion7(), kilo = 60, tekrar = 8, onaylandi = false },
                },
            },
        },
    };

    [Fact]
    public async Task AWorkoutFinishedOffline_IsWrittenInOneRequest_BesideTheOpenOne()
    {
        await HazirlaAsync();
        var bench = await HareketAsync("Bench");
        var push = await GunAsync("Push", Satir(bench));
        var acik = await BaslatAsync(push);
        var id = Guid.CreateVersion7();
        var basla = DateTimeOffset.UtcNow.AddHours(-30);
        var govde = Bitmis(id, push, bench, basla, basla.AddHours(5), gunuGuncelle: true);

        var yazildi = await IsteAsync(HttpMethod.Post, "/api/spor/antrenmanlar", govde, HttpStatusCode.Created);

        Assert.True(yazildi.GetProperty("bitti").GetBoolean());
        Assert.Equal("60x8✓", Yaz(yazildi));
        // Forgotten open on the phone for five hours: it ended at its last set.
        Assert.Equal(basla.AddMinutes(5), yazildi.GetProperty("bitis").GetDateTimeOffset(), TimeSpan.FromSeconds(1));
        Assert.Equal(AntrenmanIslemleri.Bugun(new Sabit(basla)).ToString("yyyy-MM-dd"), yazildi.GetProperty("gun").GetString());
        // Two planned sets against the day's three: written back, as asked.
        Assert.Equal(2, (await OkuYolAsync($"/api/spor/gunler/{push}")).GetProperty("hareketler")[0].GetProperty("setSayisi").GetInt32());
        // The open one is as it was.
        var durum = await OkuYolAsync("/api/spor/durum");
        Assert.Equal(Id(acik), Id(durum.GetProperty("acik")));
        Assert.Equal(3, Setler(await OkuYolAsync($"/api/spor/antrenmanlar/{Id(acik)}")).Length);

        // Sent again: the same record, unchanged.
        Assert.Equal(id, Id(await IsteAsync(HttpMethod.Post, "/api/spor/antrenmanlar", govde)));
        Assert.Equal(1, (await OkuYolAsync("/api/spor/antrenmanlar/" + id)).GetProperty("setSayisi").GetInt32());
    }

    [Fact]
    public async Task AFinishedSend_TakesThePlaceOfTheSameOpenWorkout_AndNeedsAConfirmedSet()
    {
        await HazirlaAsync();
        var bench = await HareketAsync("Bench");
        var id = Guid.CreateVersion7();
        var basla = DateTimeOffset.UtcNow.AddHours(-1);
        // The start arrived, then the connection was gone.
        await IsteAsync(HttpMethod.Post, "/api/spor/antrenmanlar", new { id }, HttpStatusCode.Created);

        await IsteAsync(HttpMethod.Post, "/api/spor/antrenmanlar",
            Bitmis(id, null, bench, basla, basla.AddMinutes(10), onayli: false), HttpStatusCode.BadRequest);
        Assert.False((await OkuYolAsync($"/api/spor/antrenmanlar/{id}")).GetProperty("bitti").GetBoolean());

        var yazildi = await IsteAsync(HttpMethod.Post, "/api/spor/antrenmanlar", Bitmis(id, null, bench, basla, basla.AddMinutes(10)));

        Assert.True(yazildi.GetProperty("bitti").GetBoolean());
        Assert.Equal("60x8✓", Yaz(yazildi));
        Assert.Equal(basla.AddMinutes(10), yazildi.GetProperty("bitis").GetDateTimeOffset(), TimeSpan.FromSeconds(1));
        Assert.Equal(JsonValueKind.Null, (await OkuYolAsync("/api/spor/durum")).GetProperty("acik").ValueKind);
    }

    [Fact]
    public async Task TheSameIdTwiceInOneBody_IsRefused_NotAServerError()
    {
        await HazirlaAsync();
        var bench = await HareketAsync("Bench");
        var id = Guid.CreateVersion7();
        var cift = new { hareketId = bench, setler = new[] { new { id, kilo = 60, tekrar = 8 }, new { id, kilo = 60, tekrar = 8 } } };

        await IsteAsync(HttpMethod.Post, "/api/spor/antrenmanlar", new { hareketler = new[] { cift } }, HttpStatusCode.BadRequest);
        await IsteAsync(HttpMethod.Post, "/api/spor/antrenmanlar", new { hareketler = new object?[] { null } }, HttpStatusCode.BadRequest);
        await IsteAsync(HttpMethod.Post, "/api/spor/gunler", new { ad = "x", hareketler = new object?[] { null } }, HttpStatusCode.BadRequest);
        var a = await BaslatAsync();
        await IsteAsync(HttpMethod.Post, $"/api/spor/antrenmanlar/{Id(a)}/hareketler", cift, HttpStatusCode.BadRequest);
        var ilk = await IsteAsync(HttpMethod.Post, $"/api/spor/antrenmanlar/{Id(a)}/hareketler",
            new { hareketId = bench, setler = new[] { new { id, kilo = 60, tekrar = 8 } } }, HttpStatusCode.Created);
        var ikinci = await IsteAsync(HttpMethod.Post, $"/api/spor/antrenmanlar/{Id(a)}/hareketler", new { hareketId = bench }, HttpStatusCode.Created);
        await IsteAsync(HttpMethod.Post, $"/api/spor/antrenmanlar/{Id(a)}/hareketler/{Id(Hareketler(ikinci)[1])}/setler",
            new { id }, HttpStatusCode.Conflict);
        await IsteAsync(HttpMethod.Post, $"/api/spor/antrenmanlar/{Id(a)}/hareketler",
            new { hareketId = bench, setler = new[] { new { id, kilo = 60, tekrar = 8 } } }, HttpStatusCode.Conflict);
        Assert.Single(Setler(ilk));
    }

    private sealed class Sabit(DateTimeOffset an) : TimeProvider
    {
        public override DateTimeOffset GetUtcNow() => an;
    }

    [Fact]
    public async Task LastTime_FillsTheNextWorkout_AndACompleteOneSuggestsMore()
    {
        await HazirlaAsync();
        var bench = await HareketAsync("Bench");
        var push = await GunAsync("Push", Satir(bench));
        var ilk = await YapAsync(push, 60, 10, gunOnce: 7);

        var a = await BaslatAsync(push);

        Assert.Equal("60x10 60x10 60x10", Yaz(a));
        var hareket = Hareketler(a)[0];
        var gecen = hareket.GetProperty("gecenSefer");
        Assert.Equal(Id(ilk), gecen.GetProperty("antrenmanId").GetGuid());
        Assert.Equal(Tarih(7), gecen.GetProperty("gun").GetString());
        Assert.Equal(3, gecen.GetProperty("setler").GetArrayLength());
        Assert.Equal(62.5m, hareket.GetProperty("oneri").GetProperty("kilo").GetDecimal());
        Assert.True(hareket.GetProperty("oneri").GetProperty("artir").GetBoolean());

        // Applied to the sets not done yet, and then gone.
        await OnaylaAsync(a, 0, 60, 10);
        var b = await IsteAsync(HttpMethod.Put, $"/api/spor/antrenmanlar/{Id(a)}/hareketler/{Id(hareket)}/kilo", new { kilo = 62.5 });
        Assert.Equal("60x10✓ 62.5x10 62.5x10", Yaz(b));
        Assert.Equal(JsonValueKind.Null, Hareketler(b)[0].GetProperty("oneri").ValueKind);
    }

    [Fact]
    public async Task ThreeShortWorkouts_SuggestAStepDown()
    {
        await HazirlaAsync();
        var bench = await HareketAsync("Bench");
        var push = await GunAsync("Push", Satir(bench, set: 1));
        foreach (var gunOnce in new[] { 21, 14, 7 })
            await YapAsync(push, 60, 6, gunOnce);

        var a = await BaslatAsync(push);

        var oneri = Hareketler(a)[0].GetProperty("oneri");
        Assert.Equal(57.5m, oneri.GetProperty("kilo").GetDecimal());
        Assert.False(oneri.GetProperty("artir").GetBoolean());
    }

    [Fact]
    public async Task APastWorkout_ChangesWhatLastTimeSays_AndMovingItAwayChangesItBack()
    {
        await HazirlaAsync();
        var bench = await HareketAsync("Bench");
        var push = await GunAsync("Push", Satir(bench, set: 1));
        await YapAsync(push, 60, 8, gunOnce: 14);
        var acik = await BaslatAsync(push);
        Assert.Equal("60x8", Yaz(await HazirlikAsync(push)));
        await IsteAsync(HttpMethod.Delete, $"/api/spor/antrenmanlar/{Id(acik)}", beklenen: HttpStatusCode.NoContent);

        var gecmis = await YapAsync(push, 70, 8, gunOnce: 3);

        Assert.Equal(JsonValueKind.Null, gecmis.GetProperty("baslangic").ValueKind);
        Assert.Equal(JsonValueKind.Null, gecmis.GetProperty("bitis").ValueKind);
        Assert.Equal("70x8", Yaz(await HazirlikAsync(push)));
        // Editing the past one: a set added to a finished workout is a done set, a changed weight stays on its set.
        var fazla = await IsteAsync(HttpMethod.Post, $"/api/spor/antrenmanlar/{Id(gecmis)}/hareketler/{Id(Hareketler(gecmis)[0])}/setler",
            new { kilo = 72.5, tekrar = 5 }, HttpStatusCode.Created);
        Assert.Equal("70x8✓ 72.5x5✓", Yaz(fazla));
        var degisti = await IsteAsync(HttpMethod.Put, $"/api/spor/setler/{Id(Setler(fazla)[0])}", new { kilo = 67.5, tekrar = 8 });
        Assert.Equal("67.5x8✓ 72.5x5✓", Yaz(degisti));
        var tasindi = await IsteAsync(HttpMethod.Put, $"/api/spor/antrenmanlar/{Id(gecmis)}", new { gun = Tarih(20), not = "eski" });
        Assert.Equal(Tarih(20), tasindi.GetProperty("gun").GetString());
        Assert.Equal("60x8", Yaz(await HazirlikAsync(push)));

        await IsteAsync(HttpMethod.Delete, $"/api/spor/antrenmanlar/{Id(gecmis)}", beklenen: HttpStatusCode.NoContent);
        Assert.Equal("60x8", Yaz(await HazirlikAsync(push)));
    }

    private Task<JsonElement> HazirlikAsync(Guid gunId) => OkuYolAsync($"/api/spor/gunler/{gunId}/hazirlik");

    [Fact]
    public async Task AForgottenWorkout_EndsAtItsLastSet_AndTheTimesCanBeCorrected()
    {
        await HazirlaAsync();
        var bench = await HareketAsync("Bench");
        var simdi = DateTimeOffset.UtcNow;
        var sonSet = simdi.AddHours(-3);
        var push = await GunAsync("Push", Satir(bench, set: 1));
        var a = await IsteAsync(HttpMethod.Post, "/api/spor/antrenmanlar",
            new { gunId = push, baslangic = simdi.AddHours(-4) }, HttpStatusCode.Created);
        await IsteAsync(HttpMethod.Put, $"/api/spor/setler/{Id(Setler(a)[0])}", new { kilo = 60, tekrar = 8, onaylandi = true, onayAni = sonSet });

        var bitmis = (await BitirAsync(Id(a))).GetProperty("antrenman");

        Assert.Equal(sonSet, bitmis.GetProperty("bitis").GetDateTimeOffset(), TimeSpan.FromSeconds(1));
        await IsteAsync(HttpMethod.Put, $"/api/spor/antrenmanlar/{Id(a)}",
            new { gun = Tarih(0), baslangic = simdi, bitis = simdi.AddHours(-1) }, HttpStatusCode.BadRequest);
        var duzeltildi = await IsteAsync(HttpMethod.Put, $"/api/spor/antrenmanlar/{Id(a)}",
            new { gun = Tarih(0), baslangic = simdi.AddHours(-4), bitis = simdi.AddHours(-2) });
        Assert.Equal(simdi.AddHours(-2), duzeltildi.GetProperty("bitis").GetDateTimeOffset(), TimeSpan.FromSeconds(1));
    }

    [Fact]
    public async Task ATimeAheadOfNow_IsRefused_AtStartAndWhenCorrected()
    {
        await HazirlaAsync();
        var ileri = DateTimeOffset.UtcNow.AddHours(2);

        await IsteAsync(HttpMethod.Post, "/api/spor/antrenmanlar", new { gun = Tarih(0), baslangic = ileri }, HttpStatusCode.BadRequest);

        var id = Id(await BaslatAsync());
        await IsteAsync(HttpMethod.Put, $"/api/spor/antrenmanlar/{id}", new { gun = Tarih(0), baslangic = ileri }, HttpStatusCode.BadRequest);
    }

    [Fact]
    public async Task TheDaysTakeTurns_InTheStateOfTheDay()
    {
        await HazirlaAsync();
        var bench = await HareketAsync("Bench");
        Assert.Equal(JsonValueKind.Null, (await OkuYolAsync("/api/spor/durum")).GetProperty("siradakiGunId").ValueKind);
        var push = await GunAsync("Push", Satir(bench, set: 1));
        var pull = await GunAsync("Pull", Satir(bench, set: 1));

        async Task<Guid> SiradakiAsync() => (await OkuYolAsync("/api/spor/durum")).GetProperty("siradakiGunId").GetGuid();
        Assert.Equal(push, await SiradakiAsync());
        await YapAsync(push, 60, 8, gunOnce: 0);
        Assert.Equal(pull, await SiradakiAsync());
        // A free workout does not move the turn.
        var bos = await BaslatAsync();
        var ekli = await IsteAsync(HttpMethod.Post, $"/api/spor/antrenmanlar/{Id(bos)}/hareketler", new { hareketId = bench }, HttpStatusCode.Created);
        await OnaylaAsync(ekli, 0, 60, 8);
        await BitirAsync(Id(bos));
        Assert.Equal(pull, await SiradakiAsync());
        await YapAsync(pull, 60, 8, gunOnce: 0);
        Assert.Equal(push, await SiradakiAsync());
        Assert.Equal(3, (await OkuYolAsync("/api/spor/durum")).GetProperty("buHafta").GetInt32());
    }

    [Fact]
    public async Task AnotherExerciseForToday_BringsItsOwnNumbers_UntilASetIsDone()
    {
        await HazirlaAsync();
        var bench = await HareketAsync("Bench");
        var press = await HareketAsync("Press", tekDambil: true);
        var push = await GunAsync("Push", Satir(bench, set: 2));
        var pressGunu = await GunAsync("Press günü", Satir(press, set: 1));
        await YapAsync(pressGunu, 20, 9, gunOnce: 2);

        var a = await BaslatAsync(push);
        var satir = $"/api/spor/antrenmanlar/{Id(a)}/hareketler/{Id(Hareketler(a)[0])}";
        var b = await IsteAsync(HttpMethod.Put, satir, new { hareketId = press });

        Assert.Equal("20x9 20x9", Yaz(b));
        Assert.True(b.GetProperty("yapiDegisti").GetBoolean());
        await OnaylaAsync(b, 0, 20, 9);
        await IsteAsync(HttpMethod.Put, satir, new { hareketId = bench }, HttpStatusCode.Conflict);
        // One dumbbell is written, two are lifted: 20 × 9 × 2.
        Assert.Equal(360m, (await OkuYolAsync($"/api/spor/antrenmanlar/{Id(a)}")).GetProperty("hacim").GetDecimal());
    }

    [Fact]
    public async Task AnExerciseInUse_IsNotDeletedAndKeepsItsType()
    {
        await HazirlaAsync();
        var bench = await HareketAsync("Bench");
        var push = await GunAsync("Push", Satir(bench, set: 1));

        await IsteAsync(HttpMethod.Delete, $"/api/spor/hareketler/{bench}", beklenen: HttpStatusCode.Conflict);
        await YapAsync(push, 60, 8, gunOnce: 1);
        await IsteAsync(HttpMethod.Delete, $"/api/spor/hareketler/{bench}", beklenen: HttpStatusCode.Conflict);
        await IsteAsync(HttpMethod.Put, $"/api/spor/hareketler/{bench}",
            new { ad = "Bench", kasGrubu = "gogus", tur = "sure" }, HttpStatusCode.Conflict);
        await IsteAsync(HttpMethod.Put, $"/api/spor/hareketler/{bench}", new { ad = "Bench press", kasGrubu = "gogus", tur = "agirlik" });
    }

    [Fact]
    public async Task AClientThatPreparedItOffline_SendsTheWholeWorkoutWithItsIds()
    {
        await HazirlaAsync();
        var plank = await HareketAsync("Plank", "sure", kas: "karin");
        var id = Guid.CreateVersion7();
        var satirId = Guid.CreateVersion7();
        var setId = Guid.CreateVersion7();
        var govde = new
        {
            id,
            hareketler = new[] { new { id = satirId, hareketId = plank, tekrarAlt = 30, tekrarUst = 60, setler = new[] { new { id = setId, saniye = 30 } } } },
        };

        var a = await IsteAsync(HttpMethod.Post, "/api/spor/antrenmanlar", govde, HttpStatusCode.Created);
        await IsteAsync(HttpMethod.Post, "/api/spor/antrenmanlar", govde);

        Assert.Equal(satirId, Id(Hareketler(a)[0]));
        Assert.Equal(setId, Id(Assert.Single(Setler(a))));
        // The same set and exercise sent again are not doubled.
        var yine = await IsteAsync(HttpMethod.Post, $"/api/spor/antrenmanlar/{id}/hareketler/{satirId}/setler", new { id = setId, saniye = 30 });
        Assert.Single(Setler(yine));
        await IsteAsync(HttpMethod.Post, $"/api/spor/antrenmanlar/{id}/hareketler", new { id = satirId, hareketId = plank });
        var onayli = await IsteAsync(HttpMethod.Put, $"/api/spor/setler/{setId}", new { saniye = 45, onaylandi = true });
        Assert.Equal(45, Setler(onayli)[0].GetProperty("saniye").GetInt32());
        await IsteAsync(HttpMethod.Delete, $"/api/spor/setler/{setId}", beklenen: HttpStatusCode.NoContent);
        await IsteAsync(HttpMethod.Delete, $"/api/spor/antrenmanlar/{id}/hareketler/{satirId}", beklenen: HttpStatusCode.NoContent);
        await IsteAsync(HttpMethod.Delete, $"/api/spor/setler/{setId}", beklenen: HttpStatusCode.NotFound);
    }

    [Fact]
    public async Task TheChart_CountsConfirmedWorkingSetsOfFinishedWorkouts()
    {
        await HazirlaAsync();
        var bench = await HareketAsync("Bench");
        var row = await HareketAsync("Row", kas: "sirt");
        var push = await GunAsync("Push", Satir(bench, set: 2, isinma: 1), Satir(row, set: 1));
        var a = await BaslatAsync(push);
        await OnaylaAsync(a, 0, 20, 12); // warm-up
        await OnaylaAsync(a, 1, 60, 10);
        await OnaylaAsync(a, 0, 50, 8, hareket: 1);
        await BitirAsync(Id(a));

        var grafik = await OkuYolAsync("/api/spor/grafik");
        Assert.Equal("1a", grafik.GetProperty("aralik").GetString());
        Assert.Equal("hafta", grafik.GetProperty("adim").GetString());
        Assert.Equal(1, grafik.GetProperty("antrenmanSayisi").GetInt32());
        Assert.Equal(2, grafik.GetProperty("setSayisi").GetInt32());
        Assert.Equal(1000m, grafik.GetProperty("hacim").GetDecimal());
        Assert.Equal(2, grafik.GetProperty("kasGruplari").GetArrayLength());
        Assert.Equal(1000m, grafik.GetProperty("noktalar").EnumerateArray().Last().GetProperty("hacim").GetDecimal());

        var tek = await OkuYolAsync($"/api/spor/grafik?aralik=1y&hareket={bench}");
        Assert.Equal("ay", tek.GetProperty("adim").GetString());
        Assert.Equal(60m, tek.GetProperty("enAgir").GetDecimal());
        Assert.Equal(600m, tek.GetProperty("hacim").GetDecimal());
        Assert.Empty(tek.GetProperty("kasGruplari").EnumerateArray());

        await IsteAsync(HttpMethod.Get, "/api/spor/grafik?aralik=2a", beklenen: HttpStatusCode.BadRequest);
        await IsteAsync(HttpMethod.Get, $"/api/spor/grafik?hareket={Guid.NewGuid()}", beklenen: HttpStatusCode.NotFound);
        var ozet = Assert.Single((await OkuYolAsync("/api/spor/antrenmanlar")).EnumerateArray());
        Assert.Equal(2, ozet.GetProperty("setSayisi").GetInt32());
        var gecmis = Assert.Single((await OkuYolAsync($"/api/spor/hareketler/{bench}/gecmis")).EnumerateArray());
        Assert.Equal(2, gecmis.GetProperty("setler").GetArrayLength());
    }

    [Fact]
    public async Task ADayWithTheSameExerciseTwice_StartsEachRowWithItsOwnSets_AndUpdatesEachRow()
    {
        await HazirlaAsync();
        var bench = await HareketAsync("Bench");
        var push = await GunAsync("Push", Satir(bench, set: 2, alt: 4, ust: 6), Satir(bench, set: 2, alt: 12, ust: 15));
        var ilk = await BaslatAsync(push, gunOnce: 3);
        await OnaylaAsync(ilk, 0, 100, 5);
        await OnaylaAsync(ilk, 1, 100, 5);
        await OnaylaAsync(ilk, 0, 70, 12, hareket: 1);
        await OnaylaAsync(ilk, 1, 70, 12, hareket: 1);
        await BitirAsync(Id(ilk));

        var sonraki = await BaslatAsync(push);

        Assert.Equal("100x5 100x5", Yaz(sonraki));
        Assert.Equal("70x12 70x12", Yaz(sonraki, 1));
        Assert.Equal(70m, Sayi(Hareketler(sonraki)[1].GetProperty("gecenSefer").GetProperty("setler")[0], "kilo"));

        // One more set in the light row, written back: each row keeps its own targets.
        await IsteAsync(HttpMethod.Post, $"/api/spor/antrenmanlar/{Id(sonraki)}/hareketler/{Id(Hareketler(sonraki)[1])}/setler", new { }, HttpStatusCode.Created);
        await OnaylaAsync(sonraki, 0, 100, 5);
        await BitirAsync(Id(sonraki), gunuGuncelle: true);
        var gun = (await OkuYolAsync($"/api/spor/gunler/{push}")).GetProperty("hareketler").EnumerateArray()
            .Select(h => (h.GetProperty("setSayisi").GetInt32(), h.GetProperty("tekrarAlt").GetInt32(), h.GetProperty("tekrarUst").GetInt32()));
        Assert.Equal([(2, 4, 6), (3, 12, 15)], gun);
    }

    [Fact]
    public async Task AnExerciseAddedToAFinishedWorkout_NeedsWholeSets()
    {
        await HazirlaAsync();
        var bench = await HareketAsync("Bench");
        var biten = await YapAsync(await GunAsync("Push", Satir(bench)), 60, 8, 2);
        var yol = $"/api/spor/antrenmanlar/{Id(biten)}/hareketler";

        await IsteAsync(HttpMethod.Post, yol, new { hareketId = bench, setler = new[] { new { } } }, HttpStatusCode.BadRequest);
        await IsteAsync(HttpMethod.Post, yol, new { hareketId = bench, setler = new[] { new { kilo = 50, tekrar = 10 } } }, HttpStatusCode.Created);

        Assert.Equal(4, (await OkuYolAsync($"/api/spor/antrenmanlar/{Id(biten)}")).GetProperty("setSayisi").GetInt32());
    }

    [Fact]
    public async Task FinishingTwiceAtOnce_ClosesItOnce_AndIsNotAnError()
    {
        await HazirlaAsync();
        var push = await GunAsync("Push", Satir(await HareketAsync("Bench")));
        var a = await BaslatAsync(push);
        await OnaylaAsync(a, 0, 60, 8);
        await using var bir = Uygulama.YeniDb();
        await using var iki = Uygulama.YeniDb();
        // Both presses read the open workout before either has written.
        var ilk = (await AntrenmanIslemleri.BulAsync(bir, Id(a), Ct))!;
        var ikinci = (await AntrenmanIslemleri.BulAsync(iki, Id(a), Ct))!;

        var s1 = await AntrenmanIslemleri.BitirAsync(bir, TimeProvider.System, ilk, new BitirDto(), Ct);
        var s2 = await AntrenmanIslemleri.BitirAsync(iki, TimeProvider.System, ikinci, new BitirDto(), Ct);

        Assert.Equal((true, 2), (s1.Kaydedildi, s1.AtilanSet));
        Assert.True(s2.Sonuc.Basarili && s2.Kaydedildi);
        Assert.Equal("60x8✓", Yaz(await OkuYolAsync($"/api/spor/antrenmanlar/{Id(a)}")));
    }

    [Fact]
    public async Task AWorkoutFinishedOffline_IsKept_WhenItsDayWasDeletedMeanwhile()
    {
        await HazirlaAsync();
        var bench = await HareketAsync("Bench");
        var push = await GunAsync("Push", Satir(bench));
        await IsteAsync(HttpMethod.Delete, $"/api/spor/gunler/{push}", beklenen: HttpStatusCode.NoContent);
        var basla = DateTimeOffset.UtcNow.AddHours(-3);

        var kayit = await IsteAsync(HttpMethod.Post, "/api/spor/antrenmanlar",
            Bitmis(Guid.CreateVersion7(), push, bench, basla, basla.AddHours(1), gunuGuncelle: true), HttpStatusCode.Created);

        Assert.Equal(JsonValueKind.Null, kayit.GetProperty("gunId").ValueKind);
        Assert.Equal("60x8✓", Yaz(kayit));
        // One that is only starting still says so.
        await IsteAsync(HttpMethod.Post, "/api/spor/antrenmanlar", new { gunId = push }, HttpStatusCode.BadRequest);
    }

    [Theory]
    [InlineData("/api/spor/durum")]
    [InlineData("/api/spor/gunler")]
    [InlineData("/api/spor/antrenmanlar")]
    [InlineData("/api/spor/grafik")]
    public async Task WithoutThePermission_TheAsistanIsRefused(string yol)
    {
        var asistan = await GirisAsync(UygulamaFabrikasi.AsistanEposta);

        Assert.Equal(HttpStatusCode.Forbidden, (await GonderAsync(HttpMethod.Get, yol, asistan)).StatusCode);
        Assert.Equal(HttpStatusCode.Forbidden, (await GonderAsync(HttpMethod.Post, "/api/spor/antrenmanlar", asistan, new { })).StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized, (await GonderAsync(HttpMethod.Get, yol, null)).StatusCode);
    }
}
