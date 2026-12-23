using System.Net;
using System.Text.RegularExpressions;
using Kafamdakiler.Hatirlaticilar;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.AspNetCore.TestHost;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;

namespace Kafamdakiler.Tests;

// The web pages of the Kat 2 modules, in a browser's shoes (cookies, antiforgery tokens, no automatic redirects): the weekly
// summary and the Google Calendar part of Yönetim, and the timeline. Fakes stand in for the brain and Google.
public sealed partial class KatIkiWebSayfalariTests(UygulamaFabrikasi uygulama) : TakvimTestTabani(uygulama), IClassFixture<UygulamaFabrikasi>, IDisposable
{
    private readonly List<SahteBeyin> _beyinler = [];

    [GeneratedRegex("name=\"__RequestVerificationToken\"[^>]*value=\"([^\"]+)\"")]
    private static partial Regex TokenDeseni();

    public new void Dispose()
    {
        foreach (var b in _beyinler)
            b.Dispose();
        base.Dispose();
    }

    private const string GunPlani = """
        {"tarih": "2026-11-07", "gun_adi": "7 Kasım 2026", "hafta_gunu": "Cumartesi", "bugun": true, "plan_var": true, "kapandi": false,
         "bolumler": [{"ad": "Yapılacaklar", "maddeler": [{"no": 1, "id": "a1", "baslik": "Benzersiz plan işi", "durum": "acik", "tahmin_dk": 30}]}]}
        """;

    // The app with the fake brain (when given) and the Google settings (the base class's).
    private WebApplicationFactory<Program> WebFabrika(SahteBeyin? beyin = null, bool google = true, DateTimeOffset? an = null) =>
        Fabrika(an, google, ek: b =>
        {
            if (beyin is not null)
                b.UseSetting("Beyin:Komut", beyin.Komut).UseSetting("Beyin:Vault", beyin.Vault);
        });

    private SahteBeyin Beyin(Action<SahteBeyin> kur)
    {
        var beyin = new SahteBeyin("ok");
        kur(beyin);
        _beyinler.Add(beyin);
        return beyin;
    }

    private async Task<HttpClient> SahipAsync(WebApplicationFactory<Program> fabrika) =>
        await WebOturumu.GirisliAsync(fabrika, UygulamaFabrikasi.SahipEposta, Ct);

    private async Task<HttpResponseMessage> PostAsync(HttpClient tarayici, string tokenSayfasi, string yol, Dictionary<string, string>? alanlar = null)
    {
        var sayfa = await tarayici.GetStringAsync(tokenSayfasi, Ct);
        var token = TokenDeseni().Match(sayfa).Groups[1].Value;
        Assert.NotEmpty(token);
        var govde = new Dictionary<string, string>(alanlar ?? []) { ["__RequestVerificationToken"] = token };
        return await tarayici.PostAsync(yol, new FormUrlEncodedContent(govde), Ct);
    }

    private async Task<string> MetinAsync(HttpClient tarayici, string yol)
    {
        var yanit = await tarayici.GetAsync(yol, Ct);
        Assert.Equal(HttpStatusCode.OK, yanit.StatusCode);
        return await WebOturumu.MetinAsync(yanit, Ct);
    }

    // Weekly summary (Yönetim)

    [Fact]
    public async Task Yonetim_WeeklySummary_ShowsNoneYet_WritesOnTheButton_AndLeavesTheWrittenWeekAlone()
    {
        await TemizleAsync();
        await using (var db = YeniDb())
            await db.HaftalikOzetler.ExecuteDeleteAsync(Ct);
        var beyin = Beyin(_ => { });
        var tarayici = await SahipAsync(WebFabrika(beyin));

        Assert.Contains("Henüz yazılmadı", await MetinAsync(tarayici, "/Yonetim"));

        var ilk = await PostAsync(tarayici, "/Yonetim", "/Yonetim?handler=OzetYaz");
        Assert.Equal(HttpStatusCode.Redirect, ilk.StatusCode);
        var sayfa = await MetinAsync(tarayici, "/Yonetim");
        Assert.Contains("Haftalık özet beyne yazıldı (2026-W45)", sayfa);
        Assert.Contains("2026-W45 · yazıldı", sayfa);

        await PostAsync(tarayici, "/Yonetim", "/Yonetim?handler=OzetYaz");
        Assert.Contains("zaten yazılmış", await MetinAsync(tarayici, "/Yonetim"));
        Assert.Single(beyin.Cagrilar(), c => SahteBeyin.Argumanlar(c)[0] == "not-ekle");
    }

    [Fact]
    public async Task Yonetim_WeeklySummary_WithoutTheBrain_SaysSo_AndRecordsNothing()
    {
        await TemizleAsync();
        await using (var db = YeniDb())
            await db.HaftalikOzetler.ExecuteDeleteAsync(Ct);
        var tarayici = await SahipAsync(WebFabrika());

        await PostAsync(tarayici, "/Yonetim", "/Yonetim?handler=OzetYaz");

        var sayfa = await MetinAsync(tarayici, "/Yonetim");
        Assert.Contains("Beyin bağlı değil; haftalık özet yazılamadı.", sayfa);
        Assert.Contains("Henüz yazılmadı", sayfa);
    }

    // Google Calendar (Yönetim)

    [Fact]
    public async Task Yonetim_GoogleSettingsMissing_SaysTheCalendarIsOff()
    {
        await TemizleAsync();
        var tarayici = await SahipAsync(WebFabrika(google: false));

        var sayfa = await MetinAsync(tarayici, "/Yonetim");

        Assert.Contains("takvim kapalı", sayfa);
        Assert.DoesNotContain("Google Takvim'i bağla", sayfa);
    }

    [Fact]
    public async Task Yonetim_ConnectsThroughTheCallback_ShowsTheStatus_AndCutsTheConnection()
    {
        await TemizleAsync();
        var fabrika = WebFabrika();
        var tarayici = await SahipAsync(fabrika);

        var onceki = await MetinAsync(tarayici, "/Yonetim");
        Assert.Contains("Google Takvim'i bağla", onceki);
        Assert.DoesNotContain("Bağlantıyı kes", onceki);

        // To Google's consent screen; its state ties the return to this connect.
        var baslat = await PostAsync(tarayici, "/Yonetim", "/Yonetim?handler=GoogleBagla");
        Assert.Equal(HttpStatusCode.Redirect, baslat.StatusCode);
        var adres = baslat.Headers.Location!.OriginalString;
        Assert.StartsWith("https://accounts.google.com/", adres);
        var state = QueryDegeri(adres, "state");

        var donus = await tarayici.GetAsync($"/google/donus?state={Uri.EscapeDataString(state)}&code=kod-1", Ct);
        Assert.Equal(HttpStatusCode.Redirect, donus.StatusCode);
        var yonetim = await MetinAsync(tarayici, donus.Headers.Location!.OriginalString);
        Assert.Contains("Google Takvim bağlandı.", yonetim);
        Assert.Contains("Bağlantıyı kes", yonetim);
        Assert.DoesNotContain("Google Takvim'i bağla", yonetim);

        var kes = await PostAsync(tarayici, "/Yonetim", "/Yonetim?handler=GoogleKes");
        Assert.Equal(HttpStatusCode.Redirect, kes.StatusCode);
        await using (var db = YeniDb())
            Assert.Empty(await db.GoogleBaglantilari.ToListAsync(Ct));
        var sonra = await MetinAsync(tarayici, "/Yonetim");
        Assert.Contains("Google Takvim'i bağla", sonra);
        Assert.Contains("Google Takvim bağlantısı kesildi", sonra);
    }

    [Fact]
    public async Task Yonetim_GoogleConnected_ShowsTheLastSyncAndSyncsNow_NotConnected_ShowsOnlyTheConnectRow()
    {
        await TemizleAsync();
        var tarayici = await SahipAsync(WebFabrika());

        var bagliDegil = await MetinAsync(tarayici, "/Yonetim");
        Assert.Contains("Google Takvim'i bağla", bagliDegil);
        Assert.DoesNotContain("Şimdi eşitle", bagliDegil);
        Assert.DoesNotContain("Son eşitleme", bagliDegil);

        var baslat = await PostAsync(tarayici, "/Yonetim", "/Yonetim?handler=GoogleBagla");
        var state = QueryDegeri(baslat.Headers.Location!.OriginalString, "state");
        await tarayici.GetAsync($"/google/donus?state={Uri.EscapeDataString(state)}&code=kod-1", Ct);

        var bagli = await MetinAsync(tarayici, "/Yonetim");
        Assert.Contains("Son eşitleme", bagli);
        Assert.Contains("Şimdi eşitle", bagli);
        Assert.DoesNotContain("Google Takvim'i bağla", bagli);

        var esitle = await PostAsync(tarayici, "/Yonetim", "/Yonetim?handler=GoogleEsitle");
        Assert.Equal(HttpStatusCode.Redirect, esitle.StatusCode);
        Assert.Contains("Takvim eşitlendi", await MetinAsync(tarayici, "/Yonetim"));
    }

    [Fact]
    public async Task Yonetim_SyncNowWithoutAConnection_SaysSoAndChangesNothing()
    {
        await TemizleAsync();
        var tarayici = await SahipAsync(WebFabrika());

        var esitle = await PostAsync(tarayici, "/Yonetim", "/Yonetim?handler=GoogleEsitle");

        Assert.Equal(HttpStatusCode.Redirect, esitle.StatusCode);
        Assert.Contains("Google bağlı değil.", await MetinAsync(tarayici, "/Yonetim"));
    }

    [Theory]
    [InlineData("reddedildi", "Google'da izin verilmedi.")]
    [InlineData("sureDoldu", "süresi doldu")]
    [InlineData("<script>alert(1)</script>", "Google bağlantıyı tamamlayamadı")]
    public async Task Yonetim_ACallbackThatFailed_SaysWhy_WithFixedTextsOnly(string neden, string beklenen)
    {
        await TemizleAsync();
        var tarayici = await SahipAsync(WebFabrika());

        var yanit = await tarayici.GetAsync($"/Yonetim?google=hata&neden={Uri.EscapeDataString(neden)}", Ct);

        Assert.Equal(HttpStatusCode.OK, yanit.StatusCode);
        Assert.Contains(beklenen, await WebOturumu.MetinAsync(yanit, Ct));
        Assert.DoesNotContain("<script>alert(1)", await WebOturumu.HamAsync(yanit, Ct));
    }

    // The day's list (home page and day page): events, reminders and the plan are rows of one list (K-0024)

    [Fact]
    public async Task Home_ShowsTheEventsInTheOneList_InTheOrderOfTheClock_WithTheAllDayEventAfterThem()
    {
        await TemizleAsync();
        await EtkinlikEkleAsync("Dişçi randevusu", IstAn(2026, 11, 7, 10), IstAn(2026, 11, 7, 11), yer: "Kadıköy");
        await EtkinlikEkleAsync("Sabah toplantısı", IstAn(2026, 11, 7, 9), IstAn(2026, 11, 7, 9, 30));
        await TumGunEtkinligiEkleAsync("Tüm gün konferans", Bugun, Bugun);
        var tarayici = await SahipAsync(WebFabrika());

        var sayfa = await MetinAsync(tarayici, "/");

        // The timeline card is gone; its rows are in "Yapılacaklar". The briefing above names the same events, so the list is what is read.
        Assert.DoesNotContain("Zaman çizelgesi", sayfa);
        var liste = sayfa[sayfa.IndexOf("class=\"kd-gun-liste\"", StringComparison.Ordinal)..];
        Assert.Contains("10:00–11:00", liste);
        Assert.Contains("Kadıköy", liste);
        Assert.True(liste.IndexOf("Sabah toplantısı", StringComparison.Ordinal) < liste.IndexOf("Dişçi randevusu", StringComparison.Ordinal));
        Assert.True(liste.IndexOf("Dişçi randevusu", StringComparison.Ordinal) < liste.IndexOf("Tüm gün konferans", StringComparison.Ordinal));
        Assert.Contains("Tüm gün", liste);
        // An event cannot be "done": it has no "Yaptım" form.
        Assert.DoesNotContain("handler=Yaptim", liste.Split("Dişçi randevusu")[0].Split("Sabah toplantısı")[1]);
    }

    [Fact]
    public async Task Home_WithGoogleNotConnected_TellsThatTheEventsAreMissing()
    {
        await TemizleAsync();
        var tarayici = await SahipAsync(WebFabrika());

        var sayfa = await MetinAsync(tarayici, "/");

        Assert.Contains("Google Takvim bağlı değil", sayfa);
    }

    [Fact]
    public async Task Pages_AreForTheSahipOnly()
    {
        var fabrika = WebFabrika();
        var anonim = fabrika.CreateClient(new() { AllowAutoRedirect = false });
        foreach (var yol in new[] { "/", "/Aliskanliklar", "/Yonetim" })
        {
            var yanit = await anonim.GetAsync(yol, Ct);
            Assert.Equal(HttpStatusCode.Redirect, yanit.StatusCode);
            Assert.Contains("/Hesap/Giris", yanit.Headers.Location!.OriginalString);
        }
    }
}
