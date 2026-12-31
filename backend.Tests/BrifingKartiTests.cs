using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Text.Json;
using System.Text.RegularExpressions;
using Kafamdakiler.Brifing;
using Kafamdakiler.Eylemler;
using Kafamdakiler.Hatirlaticilar;
using Kafamdakiler.Yapilacaklar;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.AspNetCore.TestHost;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;

namespace Kafamdakiler.Tests;

// The one sentence of the card, from every kind of card (K-0049).
public class BrifingCumlesiTests
{
    private static BrifingKarti Kart(string tur, int? adet = null, params string[] kimlikler) => new(tur, "b", "m", [.. kimlikler], adet);

    [Fact]
    public void EveryKindOfCard_IsCountedIntoOneSentence()
    {
        List<BrifingKarti> kartlar =
        [
            Kart(BrifingTurleri.Kapasite), Kart(BrifingTurleri.Kalan, 2, "a", "b"), Kart(BrifingTurleri.Plan, 3, "c"),
            Kart(BrifingTurleri.Hatirlatici, null, "h1"), Kart(BrifingTurleri.Hatirlatici, null, "h2"),
            Kart(BrifingTurleri.Onay, 14, "e"), Kart(BrifingTurleri.Takvim, 1, "t"),
        ];

        Assert.Equal(
            "Bugün planda 3 açık iş, 1 etkinlik, 2 yaklaşan hatırlatıcı, dünden kalan 2 iş ve onay bekleyen 14 öneri var; gün yükü kapasiteyi aşıyor.",
            BrifingCumlesi.Kur(kartlar));
    }

    [Theory]
    [InlineData(BrifingTurleri.Plan, "Bugün planda 1 açık iş var.")]
    [InlineData(BrifingTurleri.Kalan, "Bugün dünden kalan 1 iş var.")]
    [InlineData(BrifingTurleri.Hatirlatici, "Bugün 1 yaklaşan hatırlatıcı var.")]
    [InlineData(BrifingTurleri.Onay, "Bugün onay bekleyen 1 öneri var.")]
    [InlineData(BrifingTurleri.Takvim, "Bugün 1 etkinlik var.")]
    [InlineData(BrifingTurleri.Kapasite, "Bugün gün yükü kapasiteyi aşıyor.")]
    public void OneKindAlone_MakesItsOwnSentence(string tur, string beklenen) =>
        Assert.Equal(beklenen, BrifingCumlesi.Kur([Kart(tur, null, "x")]));

    [Fact]
    public void TheEmptyDayCard_OrNoCard_SaysNothing()
    {
        Assert.Null(BrifingCumlesi.Kur([Kart(BrifingTurleri.Bos)]));
        Assert.Null(BrifingCumlesi.Kur([]));
    }
}

// The card on Bugün and on the phone: closed for the day, turned off, its hour (K-0049). A fake claude or none; no model is called.
public sealed partial class BrifingKartiTests(UygulamaFabrikasi uygulama) : IClassFixture<UygulamaFabrikasi>, IDisposable
{
    private static readonly DateTimeOffset Sabah = new(2026, 11, 7, 7, 0, 0, TimeSpan.FromHours(3));

    private readonly List<WebApplicationFactory<Program>> _fabrikalar = [];
    private readonly ElleSaat _saat = new(Sabah.ToUniversalTime());

    public void Dispose()
    {
        foreach (var f in _fabrikalar)
            f.Dispose();
    }

    private static CancellationToken Ct => TestContext.Current.CancellationToken;

    // Without Claude: the rules make the cards.
    private async Task<WebApplicationFactory<Program>> HazirlaAsync(bool hatirlatici = true)
    {
        await using (var db = uygulama.YeniDb())
        {
            await db.BrifingOylari.ExecuteDeleteAsync(Ct);
            await db.Brifingler.ExecuteDeleteAsync(Ct);
            await db.BrifingAyarlari.ExecuteDeleteAsync(Ct);
            await db.Eylemler.ExecuteDeleteAsync(Ct);
            await db.Hatirlaticilar.ExecuteDeleteAsync(Ct);
            if (hatirlatici)
            {
                var an = new DateTimeOffset(2026, 11, 7, 14, 0, 0, TimeSpan.FromHours(3)).ToUniversalTime();
                db.Hatirlaticilar.Add(new Hatirlatici
                {
                    Baslik = "Diş randevusu", Tur = HatirlaticiTuru.Gorev, Gun = HatirlaticiHesap.IstanbulGunu(an),
                    Saat = HatirlaticiHesap.IstanbulSaati(an), Tekrar = Tekrar.Yok, Durum = HatirlaticiDurumu.Acik, SonrakiAn = an,
                });
                await db.SaveChangesAsync(Ct);
            }
        }

        var fabrika = uygulama.WithWebHostBuilder(b =>
        {
            b.UseSetting("Beyin:GonderimAraligiSaniye", "3600").UseSetting("Gelen:OneriAraligiDakika", "600");
            b.ConfigureTestServices(s => s.AddSingleton<TimeProvider>(_saat));
        });
        _fabrikalar.Add(fabrika);
        return fabrika;
    }

    private static async Task<string> GirisAsync(string eposta, WebApplicationFactory<Program> fabrika)
    {
        var yanit = await fabrika.CreateClient().PostAsJsonAsync("/api/hesap/login", new { email = eposta, password = UygulamaFabrikasi.Parola }, Ct);
        yanit.EnsureSuccessStatusCode();
        using var json = JsonDocument.Parse(await yanit.Content.ReadAsStringAsync(Ct));
        return json.RootElement.GetProperty("accessToken").GetString()!;
    }

    private static async Task<HttpResponseMessage> GonderAsync(
        HttpMethod yontem, string yol, string? token, WebApplicationFactory<Program> fabrika, object? govde = null)
    {
        using var istek = new HttpRequestMessage(yontem, yol);
        if (token is not null)
            istek.Headers.Authorization = new AuthenticationHeaderValue("Bearer", token);
        if (govde is not null)
            istek.Content = JsonContent.Create(govde);
        return await fabrika.CreateClient().SendAsync(istek, Ct);
    }

    private static async Task<JsonElement> OkuAsync(HttpResponseMessage yanit)
    {
        using var json = JsonDocument.Parse(await yanit.Content.ReadAsStringAsync(Ct));
        return json.RootElement.Clone();
    }

    private static Task<HttpResponseMessage> Bugun(string token, WebApplicationFactory<Program> fabrika) =>
        GonderAsync(HttpMethod.Get, "/api/brifing/bugun", token, fabrika);

    [Fact]
    public async Task TheApi_CarriesTheSentence_AndClosingForTheDay_HoldsUntilTheNextDaysBriefing()
    {
        var fabrika = await HazirlaAsync();
        var sahip = await GirisAsync(UygulamaFabrikasi.SahipEposta, fabrika);

        var brifing = await OkuAsync(await Bugun(sahip, fabrika));
        Assert.Equal("Bugün 1 yaklaşan hatırlatıcı var.", brifing.GetProperty("cumle").GetString());
        Assert.False(brifing.GetProperty("kapali").GetBoolean());

        for (var i = 0; i < 2; i++)
        {
            var kapat = await GonderAsync(HttpMethod.Post, "/api/brifing/bugun/kapat", sahip, fabrika);
            Assert.Equal(HttpStatusCode.OK, kapat.StatusCode);
            Assert.True((await OkuAsync(kapat)).GetProperty("kapali").GetBoolean());
        }

        Assert.True((await OkuAsync(await Bugun(sahip, fabrika))).GetProperty("kapali").GetBoolean());

        // The next morning's briefing is a new one, open.
        _saat.Simdi = _saat.Simdi.AddDays(1);
        sahip = await GirisAsync(UygulamaFabrikasi.SahipEposta, fabrika);
        Assert.False((await OkuAsync(await Bugun(sahip, fabrika))).GetProperty("kapali").GetBoolean());
    }

    [Fact]
    public async Task ClosingWithoutABriefing_Is404_AndOnlyTheSahipMayCloseOrChangeTheSettings()
    {
        var fabrika = await HazirlaAsync();
        var sahip = await GirisAsync(UygulamaFabrikasi.SahipEposta, fabrika);
        var asistan = await GirisAsync(UygulamaFabrikasi.AsistanEposta, fabrika);

        Assert.Equal(HttpStatusCode.NotFound, (await GonderAsync(HttpMethod.Post, "/api/brifing/bugun/kapat", sahip, fabrika)).StatusCode);
        foreach (var (yontem, yol, govde) in new (HttpMethod, string, object?)[]
        {
            (HttpMethod.Post, "/api/brifing/bugun/kapat", null),
            (HttpMethod.Get, "/api/ayarlar/brifing", null),
            (HttpMethod.Put, "/api/ayarlar/brifing", new { acik = false, saat = "08:00" }),
        })
        {
            Assert.Equal(HttpStatusCode.Forbidden, (await GonderAsync(yontem, yol, asistan, fabrika, govde)).StatusCode);
            Assert.Equal(HttpStatusCode.Unauthorized, (await GonderAsync(yontem, yol, null, fabrika, govde)).StatusCode);
        }
    }

    [Fact]
    public async Task FirstSavesAtOnce_AllSucceed()
    {
        var fabrika = await HazirlaAsync();
        var sahip = await GirisAsync(UygulamaFabrikasi.SahipEposta, fabrika);

        var yanitlar = await Task.WhenAll(Enumerable.Range(6, 8).Select(saat =>
            GonderAsync(HttpMethod.Put, "/api/ayarlar/brifing", sahip, fabrika, new { acik = true, saat = $"{saat:00}:00" })));

        Assert.All(yanitlar, y => Assert.Equal(HttpStatusCode.OK, y.StatusCode));
    }

    [Fact]
    public async Task TheSettings_ChooseTheHour_AndTurnTheBriefingOff()
    {
        var fabrika = await HazirlaAsync();
        var sahip = await GirisAsync(UygulamaFabrikasi.SahipEposta, fabrika);

        var ayar = await OkuAsync(await GonderAsync(HttpMethod.Get, "/api/ayarlar/brifing", sahip, fabrika));
        Assert.Equal((true, "06:30"), (ayar.GetProperty("acik").GetBoolean(), ayar.GetProperty("saat").GetString()));

        foreach (var govde in new object[] { new { saat = "07:00" }, new { acik = true }, new { acik = true, saat = "04:59" }, new { acik = true, saat = "sabah" } })
            Assert.Equal(HttpStatusCode.BadRequest, (await GonderAsync(HttpMethod.Put, "/api/ayarlar/brifing", sahip, fabrika, govde)).StatusCode);

        // A later hour: at 07:00 there is nothing yet.
        await GonderAsync(HttpMethod.Put, "/api/ayarlar/brifing", sahip, fabrika, new { acik = true, saat = "8:15" });
        var erken = await Bugun(sahip, fabrika);
        Assert.Equal(HttpStatusCode.NotFound, erken.StatusCode);
        Assert.Contains("08:15", (await OkuAsync(erken)).GetProperty("detail").GetString());

        await GonderAsync(HttpMethod.Put, "/api/ayarlar/brifing", sahip, fabrika, new { acik = false, saat = "06:30" });
        var kapali = await Bugun(sahip, fabrika);
        Assert.Equal(HttpStatusCode.NotFound, kapali.StatusCode);
        Assert.Equal("Brifing kapalı", (await OkuAsync(kapali)).GetProperty("title").GetString());
        Assert.Equal(HttpStatusCode.NotFound, (await GonderAsync(HttpMethod.Post, "/api/brifing/bugun/yenile", sahip, fabrika)).StatusCode);
        await using var db = uygulama.YeniDb();
        Assert.Empty(await db.Brifingler.ToListAsync(Ct));
    }

    [Fact]
    public async Task TheCountOnTheCard_IsWhatTheServerCounted_NotOnlyTheLinkedIds()
    {
        var fabrika = await HazirlaAsync(hatirlatici: false);
        await using (var db = uygulama.YeniDb())
        {
            for (var i = 0; i < 14; i++)
                db.Eylemler.Add(new Eylem { Tur = "hatirlatici-kur", Yuk = "{}", Ozet = $"Öneri {i}", Kaynak = "gmail", CreatedAt = _saat.Simdi.AddHours(-1) });
            await db.SaveChangesAsync(Ct);
        }

        var sahip = await GirisAsync(UygulamaFabrikasi.SahipEposta, fabrika);

        Assert.Equal("Bugün onay bekleyen 14 öneri var.", (await OkuAsync(await Bugun(sahip, fabrika))).GetProperty("cumle").GetString());
    }

    [Fact]
    public async Task AToDoTheSahipLetGoOf_IsNotCountedAsLeftOver()
    {
        var fabrika = await HazirlaAsync(hatirlatici: false);
        var kalan = new Yapilacak { Baslik = "Kalan iş", Gun = new DateOnly(2026, 11, 6), Durum = YapilacakDurumu.Acik };
        var birakilan = new Yapilacak { Baslik = "Bırakılan iş", Gun = new DateOnly(2026, 11, 6), Durum = YapilacakDurumu.Acik };
        await using (var db = uygulama.YeniDb())
        {
            await db.Yapilacaklar.ExecuteDeleteAsync(Ct);
            db.Yapilacaklar.AddRange(kalan, birakilan);
            await db.SaveChangesAsync(Ct);
            var sahipId = await db.Users.Where(u => u.Email == UygulamaFabrikasi.SahipEposta).Select(u => u.Id).SingleAsync(Ct);
            db.BirakilanMaddeler.Add(new BirakilanMadde
            {
                Tarih = new DateOnly(2026, 11, 7), MaddeId = birakilan.Id.ToString(), KullaniciId = sahipId, BirakmaAni = _saat.Simdi,
            });
            await db.SaveChangesAsync(Ct);
        }

        var brifing = await OkuAsync(await Bugun(await GirisAsync(UygulamaFabrikasi.SahipEposta, fabrika), fabrika));
        await using (var db = uygulama.YeniDb())
            await db.Yapilacaklar.ExecuteDeleteAsync(Ct);

        Assert.Equal("Bugün dünden kalan 1 iş var.", brifing.GetProperty("cumle").GetString());
        Assert.DoesNotContain("Bırakılan iş", brifing.GetRawText());
    }

    [GeneratedRegex("name=\"__RequestVerificationToken\"[^>]*value=\"([^\"]+)\"")]
    private static partial Regex TokenDeseni();

    [Fact]
    public async Task Bugun_ShowsTheCard_OnlyWhenThereIsSomethingToSay_AndClosesAndComesBack()
    {
        // An empty day: the only card is the empty-day one, so nothing is shown.
        var bos = await HazirlaAsync(hatirlatici: false);
        await Bugun(await GirisAsync(UygulamaFabrikasi.SahipEposta, bos), bos);
        var tarayici = await WebOturumu.GirisliAsync(bos, UygulamaFabrikasi.SahipEposta, Ct);
        Assert.DoesNotContain("Sabah brifingi ·", await WebOturumu.MetinAsync(await tarayici.GetAsync("/", Ct), Ct));

        var fabrika = await HazirlaAsync();
        tarayici = await WebOturumu.GirisliAsync(fabrika, UygulamaFabrikasi.SahipEposta, Ct);
        // The page never makes one itself.
        Assert.DoesNotContain("Sabah brifingi ·", await WebOturumu.MetinAsync(await tarayici.GetAsync("/", Ct), Ct));
        await Bugun(await GirisAsync(UygulamaFabrikasi.SahipEposta, fabrika), fabrika);

        var sayfa = await WebOturumu.MetinAsync(await tarayici.GetAsync("/", Ct), Ct);
        Assert.Contains("Sabah brifingi · 07:00", sayfa);
        Assert.Contains("Bugün 1 yaklaşan hatırlatıcı var.", sayfa);
        Assert.Contains("/Hatirlaticilar/Duzenle/", sayfa);
        Assert.Contains("Bugünlük kapat", sayfa);

        async Task<HttpResponseMessage> PostAsync(string handler)
        {
            var form = await tarayici.GetStringAsync("/", Ct);
            var alanlar = new Dictionary<string, string> { ["__RequestVerificationToken"] = TokenDeseni().Match(form).Groups[1].Value };
            return await tarayici.PostAsync($"/?handler={handler}", new FormUrlEncodedContent(alanlar), Ct);
        }

        var yenile = await PostAsync("BrifingYenile");
        Assert.Equal(HttpStatusCode.Redirect, yenile.StatusCode);
        Assert.Contains("brifing=acik", yenile.Headers.Location!.OriginalString);
        Assert.Contains("<details class=\"kd-brifing\" id=\"kd-brifing\" open", await WebOturumu.HamAsync(await tarayici.GetAsync("/?brifing=acik", Ct), Ct));

        Assert.Equal(HttpStatusCode.Redirect, (await PostAsync("BrifingKapat")).StatusCode);
        Assert.DoesNotContain("Sabah brifingi ·", await WebOturumu.MetinAsync(await tarayici.GetAsync("/", Ct), Ct));
    }

    [Fact]
    public async Task TheSettingsPage_SavesTheSameSettings()
    {
        var fabrika = await HazirlaAsync();
        var tarayici = await WebOturumu.GirisliAsync(fabrika, UygulamaFabrikasi.SahipEposta, Ct);
        var sayfa = await tarayici.GetStringAsync("/Ayarlar/Brifing", Ct);
        Assert.Contains("value=\"06:30\"", sayfa);

        async Task<HttpResponseMessage> KaydetAsync(string acik, string saat)
        {
            var form = await tarayici.GetStringAsync("/Ayarlar/Brifing", Ct);
            return await tarayici.PostAsync("/Ayarlar/Brifing", new FormUrlEncodedContent(new Dictionary<string, string>
            {
                ["__RequestVerificationToken"] = TokenDeseni().Match(form).Groups[1].Value, ["Acik"] = acik, ["Saat"] = saat,
            }), Ct);
        }

        Assert.Equal(HttpStatusCode.Redirect, (await KaydetAsync("false", "07:45")).StatusCode);
        await using (var db = uygulama.YeniDb())
        {
            var satir = await db.BrifingAyarlari.AsNoTracking().SingleAsync(Ct);
            Assert.Equal((false, new TimeOnly(7, 45)), (satir.Acik, satir.Saat));
        }

        var erken = await KaydetAsync("true", "04:00");
        Assert.Equal(HttpStatusCode.OK, erken.StatusCode);
        Assert.Contains("05:00", await WebOturumu.MetinAsync(erken, Ct));
    }
}
