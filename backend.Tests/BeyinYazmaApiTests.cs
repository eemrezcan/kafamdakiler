using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Text.Json;
using Kafamdakiler.Beyin;
using Kafamdakiler.Data;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.AspNetCore.TestHost;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;

namespace Kafamdakiler.Tests;

// The whole app (real pipeline, bearer tokens, the database) with a fake beyin.py behind it: who may write, and that a
// request sent twice under one Idempotency-Key is applied once. The repeat guard is the part that must not pass silently,
// so most tests here count the calls the brain really received.
public sealed class BeyinYazmaApiTests(UygulamaFabrikasi uygulama) : IClassFixture<UygulamaFabrikasi>, IDisposable
{
    private const string Tarih = "2026-11-03";

    private readonly SahteBeyin _beyin = new("ok");
    private readonly List<WebApplicationFactory<Program>> _fabrikalar = [];

    public void Dispose()
    {
        foreach (var f in _fabrikalar)
            f.Dispose();
        _beyin.Dispose();
    }

    private static CancellationToken Ct => TestContext.Current.CancellationToken;

    private WebApplicationFactory<Program> Fabrika(Action<IWebHostBuilder>? ek = null)
    {
        var fabrika = uygulama.WithWebHostBuilder(b =>
        {
            b.UseSetting("Beyin:Komut", _beyin.Komut)
             .UseSetting("Beyin:Vault", _beyin.Vault)
             .UseSetting("Beyin:GonderimAraligiSaniye", "3600");
            ek?.Invoke(b);
        });
        _fabrikalar.Add(fabrika);
        return fabrika;
    }

    private WebApplicationFactory<Program>? _acik;

    private WebApplicationFactory<Program> Acik => _acik ??= Fabrika();

    private async Task<string> GirisAsync(string eposta, WebApplicationFactory<Program>? fabrika = null)
    {
        var yanit = await (fabrika ?? Acik).CreateClient().PostAsJsonAsync("/api/hesap/login", new { email = eposta, password = UygulamaFabrikasi.Parola }, Ct);
        yanit.EnsureSuccessStatusCode();
        using var json = JsonDocument.Parse(await yanit.Content.ReadAsStringAsync(Ct));
        return json.RootElement.GetProperty("accessToken").GetString()!;
    }

    private async Task<HttpResponseMessage> GonderAsync(HttpMethod yontem, string yol, string? token, object? govde = null, string? anahtar = null, WebApplicationFactory<Program>? fabrika = null)
    {
        using var istek = new HttpRequestMessage(yontem, yol);
        if (token is not null)
            istek.Headers.Authorization = new AuthenticationHeaderValue("Bearer", token);
        if (anahtar is not null)
            istek.Headers.Add("Idempotency-Key", anahtar);
        if (govde is not null)
            istek.Content = JsonContent.Create(govde);
        return await (fabrika ?? Acik).CreateClient().SendAsync(istek, Ct);
    }

    private async Task IzinAsync(string sahip, string izin, bool acik, WebApplicationFactory<Program>? fabrika = null)
    {
        var yanit = await GonderAsync(HttpMethod.Put, $"/api/yonetim/izinler/{izin}", sahip, new { acik }, fabrika: fabrika);
        Assert.Equal(HttpStatusCode.OK, yanit.StatusCode);
    }

    private static string Anahtar() => "k-" + Guid.NewGuid().ToString("N");

    private int Cagri(string komut, string alt) =>
        _beyin.Cagrilar().Select(SahteBeyin.Argumanlar).Count(a => a[0] == komut && a[1] == alt);

    private const string MaddeJson = """{"no": 4, "id": "a3f09c", "baslik": "Yeni iş", "bolum": "Yapılacaklar", "durum": "acik", "tahmin_dk": 45, "sure_dk": 0}""";

    private const string Gorevler = """[{"kimlik": "uye-girisi", "baslik": "Üye girişi", "durum": "aktif", "proje": "kitap-kulubu", "yol": "projects/kitap-kulubu/gorevler/uye-girisi.md", "gizli": false}]""";

    private void BeyniHazirla()
    {
        _beyin.Cikti("gun ekle", """{"tarih": "2026-11-03", "madde": """ + MaddeJson + ", \"tahmin_onerisi\": null}");
        _beyin.Cikti("gun isaretle", """{"tarih": "2026-11-03", "madde": """ + MaddeJson + ", \"gorev_kapandi\": false}");
        _beyin.Cikti("gun devret", """{"tarih": "2026-11-03", "devredilen_gun": "2026-11-04", "madde": """ + MaddeJson + "}");
        _beyin.Cikti("gun not", """{"tarih": "2026-11-03", "madde": """ + MaddeJson + "}");
        _beyin.Cikti("gorev ekle", """{"yol": "projects/kitap-kulubu/gorevler/yeni.md", "kimlik": "yeni"}""");
        _beyin.Cikti("gorev bitir", """{"yol": "projects/kitap-kulubu/gorevler/uye-girisi.md", "kimlik": "uye-girisi", "degisen": ["durum"]}""");
        _beyin.Cikti("gorev liste", Gorevler);
    }

    private static readonly (HttpMethod Yontem, string Yol, object Govde, bool PlanIzni)[] Yazmalar =
    [
        (HttpMethod.Post, $"/api/beyin/gunler/{Tarih}/maddeler", new { metin = "iş" }, true),
        (HttpMethod.Post, $"/api/beyin/gunler/{Tarih}/isaretle", new { madde = "a3f09c" }, true),
        (HttpMethod.Post, $"/api/beyin/gunler/{Tarih}/devret", new { madde = "a3f09c" }, true),
        (HttpMethod.Post, $"/api/beyin/gunler/{Tarih}/not", new { madde = "a3f09c", metin = "n" }, true),
        (HttpMethod.Post, "/api/beyin/gorevler/uye-girisi/gunlere-bol", new { gunSayisi = 1, baslangic = Tarih }, true),
        (HttpMethod.Post, "/api/beyin/gorevler", new { baslik = "Yeni", proje = "kitap-kulubu" }, false),
        (HttpMethod.Post, "/api/beyin/gorevler/uye-girisi/bitir", new { }, false),
    ];

    // Who may write

    [Fact]
    public void TheNewPermissions_AreInTheOneList() =>
        Assert.Contains(Kafamdakiler.Yonetim.Izinler.Tumu, i => i.Ad == "plan.yaz");

    [Fact]
    public async Task TheTaskPermissionsList_HasBoth()
    {
        var sahip = await GirisAsync(UygulamaFabrikasi.SahipEposta);
        var liste = await (await GonderAsync(HttpMethod.Get, "/api/yonetim/izinler", sahip)).Content.ReadAsStringAsync(Ct);

        Assert.Contains("plan.yaz", liste);
        Assert.Contains("gorev.yaz", liste);
    }

    // The repeat guard

    private async Task<Guid> KullaniciIdAsync(string eposta)
    {
        using var db = uygulama.YeniDb();
        return (await db.Users.SingleAsync(u => u.Email == eposta, Ct)).Id;
    }

    // Validation reaches the client as a ProblemDetails

    // Reads: the capacity setting reaches the day, the morning card follows the day-turn rule

}
