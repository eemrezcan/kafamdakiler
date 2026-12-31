using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Text.Json;
using Kafamdakiler.Yonetim;
using Microsoft.AspNetCore.Identity;
using Microsoft.Extensions.DependencyInjection;

namespace Kafamdakiler.Tests;

// Signing in and calling the API, for the tests of the measuring screens (workouts and weight).
public abstract class OlcumTestTabani(UygulamaFabrikasi uygulama) : IClassFixture<UygulamaFabrikasi>
{
    protected UygulamaFabrikasi Uygulama => uygulama;

    protected static CancellationToken Ct => TestContext.Current.CancellationToken;

    protected async Task<string> GirisAsync(string eposta = UygulamaFabrikasi.SahipEposta)
    {
        var yanit = await uygulama.CreateClient().PostAsJsonAsync("/api/hesap/login", new { email = eposta, password = UygulamaFabrikasi.Parola }, Ct);
        yanit.EnsureSuccessStatusCode();
        return (await OkuAsync(yanit)).GetProperty("accessToken").GetString()!;
    }

    protected async Task<HttpResponseMessage> GonderAsync(HttpMethod yontem, string yol, string? token, object? govde = null)
    {
        using var istek = new HttpRequestMessage(yontem, yol);
        if (token is not null)
            istek.Headers.Authorization = new AuthenticationHeaderValue("Bearer", token);
        if (govde is not null)
            istek.Content = JsonContent.Create(govde);
        return await uygulama.CreateClient().SendAsync(istek, Ct);
    }

    protected static async Task<JsonElement> OkuAsync(HttpResponseMessage yanit)
    {
        using var json = JsonDocument.Parse(await yanit.Content.ReadAsStringAsync(Ct));
        return json.RootElement.Clone();
    }

    protected async Task IzinAsync(string izin, bool acik)
    {
        using var kapsam = uygulama.Services.CreateScope();
        await YonetimIslemleri.IzinAyarlaAsync(kapsam.ServiceProvider.GetRequiredService<UserManager<IdentityUser<Guid>>>(), izin, acik);
    }
}
