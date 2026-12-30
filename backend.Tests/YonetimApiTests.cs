using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Text.Json;
using Kafamdakiler.Yonetim;
using Microsoft.AspNetCore.Identity;
using Microsoft.Extensions.DependencyInjection;

namespace Kafamdakiler.Tests;

// The whole app: the Asistan's permissions are read from the database on every request (K-0009 eki) and /api/yonetim is
// Sahip only (T07).
public class YonetimApiTests(UygulamaFabrikasi uygulama) : IClassFixture<UygulamaFabrikasi>
{
    private CancellationToken Ct => TestContext.Current.CancellationToken;

    private async Task<string> GirisAsync(string eposta)
    {
        var yanit = await uygulama.CreateClient().PostAsJsonAsync("/api/hesap/login", new { email = eposta, password = UygulamaFabrikasi.Parola }, Ct);
        yanit.EnsureSuccessStatusCode();
        using var json = JsonDocument.Parse(await yanit.Content.ReadAsStringAsync(Ct));
        return json.RootElement.GetProperty("accessToken").GetString()!;
    }

    private async Task<HttpResponseMessage> GonderAsync(HttpMethod yontem, string yol, string? token, object? govde = null)
    {
        using var istek = new HttpRequestMessage(yontem, yol);
        if (token is not null)
            istek.Headers.Authorization = new AuthenticationHeaderValue("Bearer", token);
        if (govde is not null)
            istek.Content = JsonContent.Create(govde);
        return await uygulama.CreateClient().SendAsync(istek, Ct);
    }

    private Task<HttpResponseMessage> IzinAyarlaAsync(string sahipToken, string izin, bool acik) =>
        GonderAsync(HttpMethod.Put, $"/api/yonetim/izinler/{izin}", sahipToken, new { acik });

    // The T07 scenario: the same Asistan token is refused, allowed, then refused again.
    [Fact]
    public async Task Permission_OpenedAndClosed_TakesEffectOnTheNextRequest_WithTheSameToken()
    {
        var sahip = await GirisAsync(UygulamaFabrikasi.SahipEposta);
        var asistan = await GirisAsync(UygulamaFabrikasi.AsistanEposta);

        Assert.Equal(HttpStatusCode.Forbidden, (await GonderAsync(HttpMethod.Get, "/api/beyin/durum", asistan)).StatusCode);

        Assert.Equal(HttpStatusCode.OK, (await IzinAyarlaAsync(sahip, "beyin.oku", true)).StatusCode);
        Assert.Equal(HttpStatusCode.OK, (await GonderAsync(HttpMethod.Get, "/api/beyin/durum", asistan)).StatusCode);

        Assert.Equal(HttpStatusCode.OK, (await IzinAyarlaAsync(sahip, "beyin.oku", false)).StatusCode);
        Assert.Equal(HttpStatusCode.Forbidden, (await GonderAsync(HttpMethod.Get, "/api/beyin/durum", asistan)).StatusCode);
    }

    [Fact]
    public async Task Permission_OfAnotherModule_DoesNotOpenThisOne()
    {
        var sahip = await GirisAsync(UygulamaFabrikasi.SahipEposta);
        var asistan = await GirisAsync(UygulamaFabrikasi.AsistanEposta);

        await IzinAyarlaAsync(sahip, "yakalama.oku", true);
        try
        {
            Assert.Equal(HttpStatusCode.OK, (await GonderAsync(HttpMethod.Get, "/api/yakalamalar", asistan)).StatusCode);
            Assert.Equal(HttpStatusCode.Forbidden, (await GonderAsync(HttpMethod.Get, "/api/beyin/durum", asistan)).StatusCode);
            Assert.Equal(HttpStatusCode.Forbidden, (await GonderAsync(HttpMethod.Get, "/api/aliskanliklar", asistan)).StatusCode);
        }
        finally
        {
            await IzinAyarlaAsync(sahip, "yakalama.oku", false);
        }
    }

    [Fact]
    public async Task Permission_OpenedTwice_IsStoredOnce()
    {
        var sahip = await GirisAsync(UygulamaFabrikasi.SahipEposta);

        await IzinAyarlaAsync(sahip, "aliskanlik.oku", true);
        await IzinAyarlaAsync(sahip, "aliskanlik.oku", true);
        try
        {
            await using var db = uygulama.YeniDb();
            Assert.Equal(1, db.UserClaims.Count(c => c.ClaimType == "izin" && c.ClaimValue == "aliskanlik.oku"));
        }
        finally
        {
            await IzinAyarlaAsync(sahip, "aliskanlik.oku", false);
        }
    }

    [Fact]
    public async Task Management_IsForTheSahipOnly()
    {
        var sahip = await GirisAsync(UygulamaFabrikasi.SahipEposta);
        var asistan = await GirisAsync(UygulamaFabrikasi.AsistanEposta);
        var yollar = new[] { "/api/yonetim/izinler", "/api/yonetim/beyin" };

        foreach (var yol in yollar)
        {
            Assert.Equal(HttpStatusCode.Unauthorized, (await GonderAsync(HttpMethod.Get, yol, null)).StatusCode);
            Assert.Equal(HttpStatusCode.Forbidden, (await GonderAsync(HttpMethod.Get, yol, asistan)).StatusCode);
            Assert.Equal(HttpStatusCode.OK, (await GonderAsync(HttpMethod.Get, yol, sahip)).StatusCode);
        }

        // Even with every permission open, the Asistan cannot change permissions.
        foreach (var izin in Izinler.Tumu)
            await IzinAyarlaAsync(sahip, izin.Ad, true);
        try
        {
            Assert.Equal(HttpStatusCode.Forbidden, (await IzinAyarlaAsync(asistan, "beyin.oku", false)).StatusCode);
        }
        finally
        {
            foreach (var izin in Izinler.Tumu)
                await IzinAyarlaAsync(sahip, izin.Ad, false);
        }
    }

    [Fact]
    public async Task PermissionList_ShowsEveryKnownPermission_AndRejectsUnknownOnes()
    {
        var sahip = await GirisAsync(UygulamaFabrikasi.SahipEposta);

        var liste = await (await GonderAsync(HttpMethod.Get, "/api/yonetim/izinler", sahip)).Content.ReadFromJsonAsync<List<IzinDto>>(Ct);
        Assert.NotNull(liste);
        Assert.Equal(Izinler.Tumu.Select(i => i.Ad), liste.Select(i => i.Izin));
        Assert.All(liste, i => Assert.False(i.Acik));

        Assert.Equal(HttpStatusCode.NotFound, (await IzinAyarlaAsync(sahip, "sahip.hersey", true)).StatusCode);
        Assert.Equal(HttpStatusCode.BadRequest, (await GonderAsync(HttpMethod.Put, "/api/yonetim/izinler/beyin.oku", sahip, new { })).StatusCode);
    }

    // K-0042: the work cards, the inbox, the sending queue and the project repos left the API, for the Sahip too. (/api/isler, where the work
    // cards were, is now the projects and tasks of K-0046.)
    [Theory]
    [InlineData("/api/gelen")]
    [InlineData("/api/yonetim/gonderim")]
    [InlineData("/api/yonetim/proje-repolari")]
    [InlineData("/api/beyin/projeler/kitap-kulubu/repo")]
    // K-0045: searching the brain, opening a note and a project's detail left too.
    [InlineData("/api/beyin/ara?q=kitap")]
    [InlineData("/api/beyin/not?yol=projects%2Fkitap-kulubu%2Findex.md")]
    [InlineData("/api/beyin/projeler/kitap-kulubu")]
    public async Task RemovedEndpoints_AreGone(string yol)
    {
        var sahip = await GirisAsync(UygulamaFabrikasi.SahipEposta);

        Assert.Equal(HttpStatusCode.NotFound, (await GonderAsync(HttpMethod.Get, yol, sahip)).StatusCode);
    }

    // The refresh token stops working; that is the whole promise of the button.
    [Fact]
    public async Task ClosingSessions_RefusesTheRefreshToken()
    {
        var yanit = await uygulama.CreateClient().PostAsJsonAsync("/api/hesap/login", new { email = UygulamaFabrikasi.AsistanEposta, password = UygulamaFabrikasi.Parola }, Ct);
        using var json = JsonDocument.Parse(await yanit.Content.ReadAsStringAsync(Ct));
        var yenileme = json.RootElement.GetProperty("refreshToken").GetString();

        var once = await uygulama.CreateClient().PostAsJsonAsync("/api/hesap/refresh", new { refreshToken = yenileme }, Ct);
        Assert.Equal(HttpStatusCode.OK, once.StatusCode);
        using var yeni = JsonDocument.Parse(await once.Content.ReadAsStringAsync(Ct));
        yenileme = yeni.RootElement.GetProperty("refreshToken").GetString();

        using (var kapsam = uygulama.Services.CreateScope())
            await YonetimIslemleri.AsistaninOturumlariniKapatAsync(kapsam.ServiceProvider.GetRequiredService<UserManager<IdentityUser<Guid>>>());

        var sonra = await uygulama.CreateClient().PostAsJsonAsync("/api/hesap/refresh", new { refreshToken = yenileme }, Ct);
        Assert.Equal(HttpStatusCode.Unauthorized, sonra.StatusCode);
    }


}
