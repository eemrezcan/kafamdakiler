using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Text.Json;
using Kafamdakiler.Data;
using Microsoft.AspNetCore.Identity;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;

namespace Kafamdakiler.Tests;

// The sign-in side of the app (K-0010): public registration is closed, and the two accounts come from the seed.
public class HesapGirisiTests(UygulamaFabrikasi uygulama) : IClassFixture<UygulamaFabrikasi>
{
    private CancellationToken Ct => TestContext.Current.CancellationToken;

    [Fact]
    public async Task PublicRegister_IsClosed_AndCreatesNoAccount()
    {
        var eposta = $"yabanci-{Guid.NewGuid():N}@test.local";

        var yanit = await uygulama.CreateClient().PostAsJsonAsync("/api/hesap/register", new { email = eposta, password = UygulamaFabrikasi.Parola }, Ct);

        Assert.Equal(HttpStatusCode.NotFound, yanit.StatusCode);
        await using var db = uygulama.YeniDb();
        Assert.False(await db.Users.AnyAsync(u => u.Email == eposta, Ct));
        // The same stranger cannot sign in either.
        var giris = await uygulama.CreateClient().PostAsJsonAsync("/api/hesap/login", new { email = eposta, password = UygulamaFabrikasi.Parola }, Ct);
        Assert.Equal(HttpStatusCode.Unauthorized, giris.StatusCode);
    }

    [Fact]
    public async Task SeededAccounts_AreInTheirRoles_AndTakeThePasswordsOfTheSettings()
    {
        using var kapsam = uygulama.Services.CreateScope();
        var kullanicilar = kapsam.ServiceProvider.GetRequiredService<UserManager<IdentityUser<Guid>>>();

        var sahip = await kullanicilar.FindByEmailAsync(UygulamaFabrikasi.SahipEposta);
        var asistan = await kullanicilar.FindByEmailAsync(UygulamaFabrikasi.AsistanEposta);

        Assert.NotNull(sahip);
        Assert.NotNull(asistan);
        Assert.Equal([SeedData.OwnerRole], await kullanicilar.GetRolesAsync(sahip));
        Assert.Equal([SeedData.AssistantRole], await kullanicilar.GetRolesAsync(asistan));
        Assert.True(await kullanicilar.CheckPasswordAsync(sahip, UygulamaFabrikasi.Parola));
        Assert.True(await kullanicilar.CheckPasswordAsync(asistan, UygulamaFabrikasi.Parola));
    }

    // No password is written in the code: with the setting empty, the app refuses to start instead of seeding a default.
    [Fact]
    public void SeedWithAMissingPassword_StopsTheStartup()
    {
        var bos = uygulama.WithWebHostBuilder(b => b.UseSetting("Seed:SahipPassword", ""));

        Assert.Throws<InvalidOperationException>(() => bos.CreateClient());
    }

    // The web uses Identity's cookie sign-in (not a token): the cookie opens the Sahip's pages, nobody else's.
    [Fact]
    public async Task WebSignIn_IsACookie_ThatOpensTheSahipsPages_AndAnonymousVisitorsAreSentToSignIn()
    {
        var anonim = uygulama.CreateClient(new() { AllowAutoRedirect = false });
        var anonimYanit = await anonim.GetAsync("/Hesap/Sifre", Ct);
        Assert.Equal(HttpStatusCode.Redirect, anonimYanit.StatusCode);
        Assert.Equal("/Hesap/Giris", anonimYanit.Headers.Location!.AbsolutePath);

        var tarayici = await WebOturumu.GirisliAsync(uygulama, UygulamaFabrikasi.SahipEposta, Ct);

        Assert.Null(tarayici.DefaultRequestHeaders.Authorization);
        Assert.Equal(HttpStatusCode.OK, (await tarayici.GetAsync("/Hesap/Sifre", Ct)).StatusCode);
    }

    // Razor Pages and the API are one application (K-0007 m01).
    [Fact]
    public async Task TheWebPagesAndTheApi_AreServedByTheSameApp()
    {
        var istemci = uygulama.CreateClient();

        Assert.Equal(HttpStatusCode.OK, (await istemci.GetAsync("/Hesap/Giris", Ct)).StatusCode);
        Assert.Equal(HttpStatusCode.OK, (await istemci.GetAsync("/api/surum", Ct)).StatusCode);
    }

    // The Sahip role passes every permission policy without holding any `izin` claim (K-0009 m03); the Asistan needs the claim.
    [Fact]
    public async Task TheSahip_PassesAPermissionPolicy_WithoutAnyClaim_WhereTheAsistanIsRefused()
    {
        var sahip = await GirisAsync(UygulamaFabrikasi.SahipEposta);
        var asistan = await GirisAsync(UygulamaFabrikasi.AsistanEposta);

        Assert.Equal(HttpStatusCode.OK, (await GetAsync("/api/beyin/durum", sahip)).StatusCode);
        Assert.Equal(HttpStatusCode.Forbidden, (await GetAsync("/api/beyin/durum", asistan)).StatusCode);
    }

    private async Task<string> GirisAsync(string eposta)
    {
        var yanit = await uygulama.CreateClient().PostAsJsonAsync("/api/hesap/login", new { email = eposta, password = UygulamaFabrikasi.Parola }, Ct);
        yanit.EnsureSuccessStatusCode();
        using var json = JsonDocument.Parse(await yanit.Content.ReadAsStringAsync(Ct));
        return json.RootElement.GetProperty("accessToken").GetString()!;
    }

    private async Task<HttpResponseMessage> GetAsync(string yol, string token)
    {
        using var istek = new HttpRequestMessage(HttpMethod.Get, yol);
        istek.Headers.Authorization = new AuthenticationHeaderValue("Bearer", token);
        return await uygulama.CreateClient().SendAsync(istek, Ct);
    }
}
