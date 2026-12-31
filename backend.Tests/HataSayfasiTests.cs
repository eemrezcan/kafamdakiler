using System.Net;

namespace Kafamdakiler.Tests;

// What a person sees when an address leads nowhere or a form field cannot hold what was typed: the app's own words, in Turkish.
public sealed class HataSayfasiTests(UygulamaFabrikasi uygulama) : IClassFixture<UygulamaFabrikasi>
{
    private static CancellationToken Ct => TestContext.Current.CancellationToken;

    [Theory]
    [InlineData("/yok-boyle")]
    [InlineData("/Privacy")]
    [InlineData("/Aliskanliklar/Detay/00000000-0000-0000-0000-000000000000")]
    [InlineData("/Hatirlaticilar/Duzenle/00000000-0000-0000-0000-000000000000")]
    public async Task AnAddressThatLeadsNowhere_StaysA404_AndSaysSo(string adres)
    {
        using var tarayici = await WebOturumu.GirisliAsync(uygulama, UygulamaFabrikasi.SahipEposta, Ct);

        var yanit = await tarayici.GetAsync(adres, Ct);
        var metin = await WebOturumu.MetinAsync(yanit, Ct);

        Assert.Equal(HttpStatusCode.NotFound, yanit.StatusCode);
        Assert.Contains("Böyle bir sayfa yok", metin);
        Assert.Contains("Bugün'e dön", metin);
        Assert.DoesNotContain("Hata kaydı", metin);
    }

    [Fact]
    public async Task AnUnknownApiAddress_IsNotAnsweredWithAPage()
    {
        using var tarayici = uygulama.CreateClient();

        var yanit = await tarayici.GetAsync("/api/yok-boyle", Ct);

        Assert.Equal(HttpStatusCode.NotFound, yanit.StatusCode);
        Assert.NotEqual("text/html", yanit.Content.Headers.ContentType?.MediaType);
    }

    [Fact]
    public async Task ANumberFieldThatCannotHoldTheValue_SaysSoInTurkish()
    {
        using var tarayici = await WebOturumu.GirisliAsync(uygulama, UygulamaFabrikasi.SahipEposta, Ct);
        var form = await WebOturumu.MetinAsync(await tarayici.GetAsync("/Ayarlar/Gun", Ct), Ct);
        var belirtec = System.Text.RegularExpressions.Regex.Match(form, "name=\"__RequestVerificationToken\" type=\"hidden\" value=\"([^\"]+)\"").Groups[1].Value;

        var yanit = await tarayici.PostAsync("/Ayarlar/Gun", new FormUrlEncodedContent(new Dictionary<string, string>
        {
            ["Input.HaftaIciDk"] = "12.5",
            ["Input.HaftaSonuDk"] = "90",
            ["__RequestVerificationToken"] = belirtec,
        }), Ct);
        var metin = await WebOturumu.MetinAsync(yanit, Ct);

        Assert.Contains("'12.5' buraya yazılamaz.", metin);
        Assert.DoesNotContain("is not valid", metin);
    }

    [Fact]
    public async Task PermissionsChangedAtTheSameMoment_NeverEndInAServerError()
    {
        using var tarayici = await WebOturumu.GirisliAsync(uygulama, UygulamaFabrikasi.SahipEposta, Ct);
        var form = await WebOturumu.MetinAsync(await tarayici.GetAsync("/Yonetim", Ct), Ct);
        var belirtec = System.Text.RegularExpressions.Regex.Match(form, "name=\"__RequestVerificationToken\" type=\"hidden\" value=\"([^\"]+)\"").Groups[1].Value;

        var yanitlar = await Task.WhenAll(Enumerable.Range(0, 24).Select(i => tarayici.PostAsync("/Yonetim?handler=Izin", new FormUrlEncodedContent(new Dictionary<string, string>
        {
            ["izin"] = i % 2 == 0 ? "aliskanlik.oku" : "yakalama.oku",
            ["acik"] = i % 4 < 2 ? "false" : "true",
            ["__RequestVerificationToken"] = belirtec,
        }), Ct)));

        Assert.All(yanitlar, y => Assert.True((int)y.StatusCode < 500, $"{(int)y.StatusCode}"));
    }
}
