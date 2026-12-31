using System.Net;
using System.Text.Json;
using System.Text.RegularExpressions;
using Kafamdakiler.Gmail;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.AspNetCore.TestHost;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;

namespace Kafamdakiler.Tests;

// The scan's settings on the management page and in /api/yonetim/gmail (K-0044/m04): the interval from the database, "scan
// now" with only one round at a time, and what is said when Google or Claude is missing. No call goes to Google or to a model.
public sealed partial class GmailTaramaAyariApiTests(UygulamaFabrikasi uygulama) : TakvimTestTabani(uygulama), IClassFixture<UygulamaFabrikasi>, IDisposable
{
    private readonly SahteGmail _gmail = new();
    private readonly SahteClaude _claude = new();
    private readonly TaskCompletionSource _kapi = new(TaskCreationOptions.RunContinuationsAsynchronously);

    public new void Dispose()
    {
        _kapi.TrySetResult();
        base.Dispose();
        _claude.Dispose();
    }

    // Gmail that holds the listing until the test opens the gate, so a round can be caught running.
    private sealed class BekleyenGmail(SahteGmail ic, Task kapi) : IGmailIstemcisi
    {
        public async Task<IReadOnlyList<string>> KimlikleriListeleAsync(string sorgu, int enCok, string erisimToken, CancellationToken ct)
        {
            var liste = await ic.KimlikleriListeleAsync(sorgu, enCok, erisimToken, ct);
            await kapi.WaitAsync(ct);
            return liste;
        }

        public Task<GmailPosta?> PostaGetirAsync(string kimlik, string erisimToken, CancellationToken ct) => ic.PostaGetirAsync(kimlik, erisimToken, ct);
    }

    private async Task<WebApplicationFactory<Program>> HazirlaAsync(bool bagli = true, bool claude = true, bool gmailAcik = true, bool bekleyen = false)
    {
        await TemizleAsync();
        await using (var db = YeniDb())
            await db.GmailTaramaAyarlari.ExecuteDeleteAsync(Ct);

        var fabrika = Fabrika(ek: b =>
        {
            b.UseSetting("Gmail:Acik", gmailAcik ? "true" : "false").UseSetting("Gmail:AralikDakika", "180");
            if (claude)
                b.UseSetting("Claude:Komut", _claude.Komut);
            b.ConfigureTestServices(s => s.AddSingleton<IGmailIstemcisi>(bekleyen ? new BekleyenGmail(_gmail, _kapi.Task) : _gmail));
        });
        if (bagli)
            await BaglaAsync(fabrika);
        return fabrika;
    }

    private async Task<JsonElement> DurumAsync(WebApplicationFactory<Program> fabrika, string sahip) =>
        await OkuAsync(await GonderAsync(HttpMethod.Get, "/api/yonetim/gmail", sahip, fabrika));

    private static List<string?> Eksikler(JsonElement durum) => durum.GetProperty("eksikler").EnumerateArray().Select(e => e.GetString()).ToList();

    [Fact]
    public async Task TheInterval_ComesFromTheSettingUntilTheSahipChoosesOne_AndTheChoiceIsStored()
    {
        var fabrika = await HazirlaAsync();
        var sahip = await GirisAsync(UygulamaFabrikasi.SahipEposta, fabrika);

        var durum = await DurumAsync(fabrika, sahip);
        Assert.Equal(180, durum.GetProperty("aralikDakika").GetInt32());
        Assert.Equal([15, 30, 60, 180, 0], durum.GetProperty("secenekler").EnumerateArray().Select(s => s.GetInt32()));
        Assert.Equal(JsonValueKind.Null, durum.GetProperty("sonTarama").ValueKind);
        Assert.Empty(Eksikler(durum));

        foreach (var dakika in new[] { 30, 0 })
        {
            var yanit = await GonderAsync(HttpMethod.Put, "/api/yonetim/gmail", sahip, fabrika, new { aralikDakika = dakika });
            Assert.Equal(HttpStatusCode.OK, yanit.StatusCode);
            Assert.Equal(dakika, (await OkuAsync(yanit)).GetProperty("aralikDakika").GetInt32());
        }

        foreach (var govde in new object[] { new { aralikDakika = 45 }, new { aralikDakika = -15 }, new { } })
            Assert.Equal(HttpStatusCode.BadRequest, (await GonderAsync(HttpMethod.Put, "/api/yonetim/gmail", sahip, fabrika, govde)).StatusCode);

        await using var db = YeniDb();
        Assert.Equal(0, (await db.GmailTaramaAyarlari.AsNoTracking().SingleAsync(Ct)).AralikDakika);
    }

    [Fact]
    public async Task OnlyTheSahip_SeesAndChangesTheScan()
    {
        var fabrika = await HazirlaAsync();
        var asistan = await GirisAsync(UygulamaFabrikasi.AsistanEposta, fabrika);
        var istekler = new (HttpMethod, string, object?)[]
        {
            (HttpMethod.Get, "/api/yonetim/gmail", null),
            (HttpMethod.Put, "/api/yonetim/gmail", new { aralikDakika = 15 }),
            (HttpMethod.Post, "/api/yonetim/gmail/tara", null),
        };

        foreach (var (yontem, yol, govde) in istekler)
        {
            Assert.Equal(HttpStatusCode.Forbidden, (await GonderAsync(yontem, yol, asistan, fabrika, govde)).StatusCode);
            Assert.Equal(HttpStatusCode.Unauthorized, (await GonderAsync(yontem, yol, null, fabrika, govde)).StatusCode);
        }

        Assert.Empty(_gmail.Sorgular);
        await using var db = YeniDb();
        Assert.Empty(await db.GmailTaramaAyarlari.ToListAsync(Ct));
    }

    [Fact]
    public async Task ScanNow_RunsOneRound_AndPressingAgainStartsNoSecondOne()
    {
        var fabrika = await HazirlaAsync(bekleyen: true);
        var sahip = await GirisAsync(UygulamaFabrikasi.SahipEposta, fabrika);

        var ilk = await GonderAsync(HttpMethod.Post, "/api/yonetim/gmail/tara", sahip, fabrika);
        var ikinci = await GonderAsync(HttpMethod.Post, "/api/yonetim/gmail/tara", sahip, fabrika);
        var ucuncu = await GonderAsync(HttpMethod.Post, "/api/yonetim/gmail/tara", sahip, fabrika);

        Assert.Equal(HttpStatusCode.Accepted, ilk.StatusCode);
        Assert.Equal(HttpStatusCode.OK, ikinci.StatusCode);
        Assert.Equal(HttpStatusCode.OK, ucuncu.StatusCode);
        Assert.True((await OkuAsync(ikinci)).GetProperty("suruyor").GetBoolean());

        _kapi.SetResult();
        await fabrika.Services.GetRequiredService<GmailTaramaKosucusu>().Tur.WaitAsync(TimeSpan.FromSeconds(30), Ct);

        Assert.Single(_gmail.Sorgular);
        var durum = await DurumAsync(fabrika, sahip);
        Assert.False(durum.GetProperty("suruyor").GetBoolean());
        Assert.NotEqual(JsonValueKind.Null, durum.GetProperty("sonTarama").ValueKind);
        Assert.Equal(0, durum.GetProperty("sonSayilar").GetProperty("gelen").GetInt32());

        // And once it is over, the next press starts a new round.
        Assert.Equal(HttpStatusCode.Accepted, (await GonderAsync(HttpMethod.Post, "/api/yonetim/gmail/tara", sahip, fabrika)).StatusCode);
    }

    [Theory]
    [InlineData(false, true, true, "Google hesabı bağlı değil.")]
    [InlineData(true, false, true, "Claude bağlı değil.")]
    [InlineData(true, true, false, "Gmail taraması sunucu ayarında kapalı (Gmail:Acik).")]
    public async Task WhenSomethingIsMissing_TheScreensSayWhat_AndNothingStarts(bool bagli, bool claude, bool gmailAcik, string eksik)
    {
        var fabrika = await HazirlaAsync(bagli, claude, gmailAcik);
        var sahip = await GirisAsync(UygulamaFabrikasi.SahipEposta, fabrika);

        Assert.Equal([eksik], Eksikler(await DurumAsync(fabrika, sahip)));
        var yanit = await GonderAsync(HttpMethod.Post, "/api/yonetim/gmail/tara", sahip, fabrika);
        Assert.Equal(HttpStatusCode.Conflict, yanit.StatusCode);
        Assert.Equal(eksik, (await OkuAsync(yanit)).GetProperty("detail").GetString());
        Assert.Empty(_gmail.Sorgular);

        // The page shows the sentence in place of the button.
        var tarayici = await WebOturumu.GirisliAsync(fabrika, UygulamaFabrikasi.SahipEposta, Ct);
        var sayfa = await WebOturumu.MetinAsync(await tarayici.GetAsync("/Yonetim", Ct), Ct);
        Assert.Contains(eksik, sayfa);
        Assert.DoesNotContain("Şimdi tara", sayfa);
    }

    [Fact]
    public async Task TheClock_FollowsTheChosenInterval_WithoutARestart()
    {
        var fabrika = await HazirlaAsync();
        var sahip = await GirisAsync(UygulamaFabrikasi.SahipEposta, fabrika);
        var kosucu = fabrika.Services.GetRequiredService<GmailTaramaKosucusu>();
        var ayar = fabrika.Services.GetRequiredService<GmailAyari>();

        async Task<bool> BakAsync(int dakikaSonra)
        {
            Saat.Simdi = Saat.Simdi.AddMinutes(dakikaSonra);
            using var kapsam = fabrika.Services.CreateScope();
            var db = kapsam.ServiceProvider.GetRequiredService<Data.AppDbContext>();
            var basladi = kosucu.VaktiGeldiyseBaslat(await GmailTaramaYonetimi.AralikAsync(db, ayar, Ct));
            await kosucu.Tur.WaitAsync(TimeSpan.FromSeconds(30), Ct);
            return basladi;
        }

        async Task SecAsync(int dakika) =>
            Assert.Equal(HttpStatusCode.OK, (await GonderAsync(HttpMethod.Put, "/api/yonetim/gmail", sahip, fabrika, new { aralikDakika = dakika })).StatusCode);

        // Nothing right after start-up; the first round comes after one interval.
        kosucu.VaktiGeldiyseBaslat(TimeSpan.Zero);
        Assert.False(await BakAsync(0));
        await SecAsync(30);
        Assert.False(await BakAsync(29));
        Assert.True(await BakAsync(1));
        Assert.False(await BakAsync(29));

        // Turned off: never. "Scan now" still works, and the clock counts from it.
        await SecAsync(0);
        Assert.False(await BakAsync(24 * 60));
        sahip = await GirisAsync(UygulamaFabrikasi.SahipEposta, fabrika); // the day that passed ended the session
        Assert.Equal(HttpStatusCode.Accepted, (await GonderAsync(HttpMethod.Post, "/api/yonetim/gmail/tara", sahip, fabrika)).StatusCode);
        await kosucu.Tur.WaitAsync(TimeSpan.FromSeconds(30), Ct);
        await SecAsync(15);
        Assert.False(await BakAsync(14));
        Assert.True(await BakAsync(1));
    }

    [GeneratedRegex("name=\"__RequestVerificationToken\"[^>]*value=\"([^\"]+)\"")]
    private static partial Regex TokenDeseni();

    [Fact]
    public async Task ThePage_SavesTheInterval_AndStartsARound()
    {
        var fabrika = await HazirlaAsync();
        var tarayici = await WebOturumu.GirisliAsync(fabrika, UygulamaFabrikasi.SahipEposta, Ct);

        async Task<HttpResponseMessage> PostAsync(string handler, Dictionary<string, string> alanlar)
        {
            var sayfa = await tarayici.GetStringAsync("/Yonetim", Ct);
            alanlar["__RequestVerificationToken"] = TokenDeseni().Match(sayfa).Groups[1].Value;
            return await tarayici.PostAsync($"/Yonetim?handler={handler}", new FormUrlEncodedContent(alanlar), Ct);
        }

        Assert.Equal(HttpStatusCode.Redirect, (await PostAsync("GmailAralik", new() { ["aralikDakika"] = "60" })).StatusCode);
        var sayfa = await WebOturumu.MetinAsync(await tarayici.GetAsync("/Yonetim", Ct), Ct);
        Assert.Contains("value=\"60\" class=\"btn btn-sm btn-primary\"", sayfa);
        Assert.Contains("Şimdi tara", sayfa);
        Assert.Equal(HttpStatusCode.BadRequest, (await PostAsync("GmailAralik", new() { ["aralikDakika"] = "7" })).StatusCode);

        Assert.Equal(HttpStatusCode.Redirect, (await PostAsync("GmailTara", new())).StatusCode);
        await fabrika.Services.GetRequiredService<GmailTaramaKosucusu>().Tur.WaitAsync(TimeSpan.FromSeconds(30), Ct);
        Assert.Single(_gmail.Sorgular);
    }
}
