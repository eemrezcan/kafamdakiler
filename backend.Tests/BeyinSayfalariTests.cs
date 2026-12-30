using System.Net;
using System.Text.RegularExpressions;
using Kafamdakiler.Aliskanliklar;
using Kafamdakiler.Beyin;
using Microsoft.AspNetCore.Mvc.Testing;

namespace Kafamdakiler.Tests;

// The pages of the web that read the second brain (the day with its brain tasks, on Bugün and on Takvim), the whole app with a
// fake beyin.py behind it.
// The two things these tests hold on to: the brain being off never breaks a page; and nothing a task title contains reaches
// the page as markup.
public sealed partial class BeyinSayfalariTests(UygulamaFabrikasi uygulama) : IClassFixture<UygulamaFabrikasi>, IDisposable
{
    private const string Kotu = "<script>alert('xss')</script>";

    private readonly SahteBeyin _beyin = new("ok");
    private WebApplicationFactory<Program>? _acik;

    // The app with the fake brain connected.
    private WebApplicationFactory<Program> Acik => _acik ??= uygulama.WithWebHostBuilder(b => b
        .UseSetting("Beyin:Komut", _beyin.Komut)
        .UseSetting("Beyin:Vault", _beyin.Vault));

    public void Dispose()
    {
        _acik?.Dispose();
        _beyin.Dispose();
    }

    private CancellationToken Ct => TestContext.Current.CancellationToken;

    private Task<HttpClient> SahipAsync(bool beyinBagli) =>
        WebOturumu.GirisliAsync(beyinBagli ? Acik : uygulama, UygulamaFabrikasi.SahipEposta, Ct);

    private async Task<(HttpStatusCode Durum, string Ham, string Metin)> AlAsync(HttpClient tarayici, string yol)
    {
        var yanit = await tarayici.GetAsync(yol, Ct);
        return (yanit.StatusCode, await WebOturumu.HamAsync(yanit, Ct), await WebOturumu.MetinAsync(yanit, Ct));
    }

    [GeneratedRegex("<script", RegexOptions.IgnoreCase)]
    private static partial Regex ScriptEtiketi();

    private static readonly string[] Sayfalar = ["/", "/Takvim"];

    private static readonly string Gecikmis =
        """{"gorevler": [{"kimlik": "g", "baslik": "Gecikmiş iş", "durum": "aktif", "proje": "p", "yol": "projects/p/gorevler/g.md", "bitis": "2020-01-01", "tarihi_gelen": true}]}""";

    // Who may open them

    [Fact]
    public async Task EveryPage_SendsAnAnonymousVisitorToTheSignInPage()
    {
        var tarayici = uygulama.CreateClient(new WebApplicationFactoryClientOptions { AllowAutoRedirect = false });

        foreach (var sayfa in Sayfalar)
        {
            var yanit = await tarayici.GetAsync(sayfa, Ct);
            Assert.Equal(HttpStatusCode.Redirect, yanit.StatusCode);
            Assert.Equal("/Hesap/Giris", yanit.Headers.Location!.AbsolutePath);
        }
    }

    [Fact]
    public async Task EveryPage_IsClosedToTheAsistan()
    {
        _beyin.Cikti(Gecikmis);
        var tarayici = await WebOturumu.GirisliAsync(Acik, UygulamaFabrikasi.AsistanEposta, Ct);

        foreach (var sayfa in Sayfalar)
        {
            var yanit = await tarayici.GetAsync(sayfa, Ct);
            Assert.Equal(HttpStatusCode.Redirect, yanit.StatusCode);
            Assert.Equal("/Hesap/Erisim", yanit.Headers.Location!.AbsolutePath);
        }

        Assert.Empty(_beyin.Cagrilar());
    }

    // The brain is off

    [Fact]
    public async Task BrainOff_TheDayPagesOpen_WithoutAWarning()
    {
        var tarayici = await SahipAsync(beyinBagli: false);

        foreach (var sayfa in Sayfalar)
        {
            var (durum, _, metin) = await AlAsync(tarayici, sayfa);
            Assert.Equal(HttpStatusCode.OK, durum);
            Assert.DoesNotContain("Beyin bağlı değil", metin);
        }

        // The rest of the app is not touched by it.
        Assert.Equal(HttpStatusCode.OK, (await tarayici.GetAsync("/Yonetim", Ct)).StatusCode);
    }

    [Fact]
    public async Task BrainConnectedButBroken_IsAMessageToo_NotAnError()
    {
        _beyin.Mod = "bozuk";
        var tarayici = await SahipAsync(beyinBagli: true);

        var (bugunDurumu, _, bugunMetni) = await AlAsync(tarayici, "/");
        Assert.Equal(HttpStatusCode.OK, bugunDurumu);
        Assert.Contains("Beyindeki görevler şu an okunamadı", bugunMetni);
        Assert.Equal(HttpStatusCode.OK, (await AlAsync(tarayici, "/Takvim")).Durum);
    }

    [Fact]
    public async Task NoPageEverPassesGizliDahil_ToTheBrain()
    {
        _beyin.Cikti(Gecikmis);
        var tarayici = await SahipAsync(beyinBagli: true);

        foreach (var sayfa in Sayfalar)
            await tarayici.GetAsync(sayfa, Ct);

        var cagrilar = _beyin.Cagrilar();
        Assert.NotEmpty(cagrilar);
        foreach (var cagri in cagrilar)
            Assert.DoesNotContain(SahteBeyin.Argumanlar(cagri), a => a.Contains("gizli", StringComparison.OrdinalIgnoreCase));
    }

    // Nothing from a title reaches the page as markup

    // The scripts a page loads on its own (the layout's). A hostile text must not add one.
    private async Task<int> ScriptSayisiAsync(HttpClient tarayici, string yol, string cikti)
    {
        _beyin.Cikti(cikti);
        return ScriptEtiketi().Matches((await AlAsync(tarayici, yol)).Ham).Count;
    }

    [Fact]
    public async Task HostileTitles_AreEscapedOnTheDayPage()
    {
        var tarayici = await SahipAsync(beyinBagli: true);
        var kotuMetin = Kotu.Replace("'", "\\u0027");
        var temiz = await ScriptSayisiAsync(tarayici, "/", Gecikmis);

        // A late brain task is a row of today's list.
        _beyin.Cikti(Gecikmis.Replace("Gecikmiş iş", kotuMetin));
        var (durum, ham, _) = await AlAsync(tarayici, "/");

        Assert.Equal(HttpStatusCode.OK, durum);
        Assert.Equal(temiz, ScriptEtiketi().Matches(ham).Count);
        Assert.DoesNotContain("<script>alert", ham);
        // The text did reach the page, as text.
        Assert.Contains("&lt;script&gt;", ham);
    }

    // No page makes markup out of text: no Html.Raw, no HtmlString.
    [Fact]
    public void NoPage_MakesMarkupOutOfText()
    {
        var kok = DepoKoku();
        var sayfalar = Directory.EnumerateFiles(Path.Combine(kok, "backend", "Pages"), "*.*", SearchOption.AllDirectories)
            .Where(f => f.EndsWith(".cshtml") || f.EndsWith(".cs"))
            .ToList();
        Assert.NotEmpty(sayfalar);

        foreach (var dosya in sayfalar)
        {
            var icerik = File.ReadAllText(dosya);
            Assert.DoesNotContain("Html.Raw", icerik);
            Assert.DoesNotContain("new HtmlString(", icerik);
            Assert.DoesNotContain("HtmlContentBuilder", icerik);
        }
    }

    private static string DepoKoku()
    {
        var klasor = new DirectoryInfo(AppContext.BaseDirectory);
        while (klasor is not null && !Directory.Exists(Path.Combine(klasor.FullName, "backend", "Pages")))
            klasor = klasor.Parent;

        return klasor?.FullName ?? throw new DirectoryNotFoundException("backend/Pages not found above the test folder.");
    }
}
