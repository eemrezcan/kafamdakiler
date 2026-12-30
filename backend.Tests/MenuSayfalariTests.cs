using System.Net;
using System.Text.RegularExpressions;
using Kafamdakiler.Beyin;

namespace Kafamdakiler.Tests;

// The main menu on the web (K-0043): five tabs in the top bar on a wide screen and the same five in a bottom bar on a narrow one,
// the two screens that are not built yet, and the addresses of the pages that are gone. Which of the two bars shows is the
// stylesheet's work (768px); the page carries both.
public sealed partial class MenuSayfalariTests(UygulamaFabrikasi uygulama) : IClassFixture<UygulamaFabrikasi>
{
    // Name, address, Lucide icon: the same order as the phone's.
    private static readonly (string Ad, string Adres, string Simge)[] Sekmeler =
    [
        ("Bugün", "/", "calendar-check"),
        ("Takvim", "/Takvim", "calendar-days"),
        ("Yakala", "/Yakala", "pencil"),
        ("İşler", "/Isler", "list-todo"),
        ("Alışkanlıklar", "/Aliskanliklar", "target"),
    ];

    private static CancellationToken Ct => TestContext.Current.CancellationToken;

    [GeneratedRegex("<div [^>]*class=\"kd-nav-links\"[^>]*>(.*?)</div>", RegexOptions.Singleline)]
    private static partial Regex UstMenuDeseni();

    [GeneratedRegex("<nav [^>]*class=\"kd-alt-cubuk\"[^>]*>(.*?)</nav>", RegexOptions.Singleline)]
    private static partial Regex AltCubukDeseni();

    [GeneratedRegex("<a [^>]*>.*?</a>", RegexOptions.Singleline)]
    private static partial Regex BaglantiDeseni();

    [GeneratedRegex("href=\"([^\"]*)\"")]
    private static partial Regex AdresDeseni();

    [GeneratedRegex("<[^>]+>")]
    private static partial Regex EtiketDeseni();

    private Task<HttpClient> SahipAsync() => WebOturumu.GirisliAsync(uygulama, UygulamaFabrikasi.SahipEposta, Ct);

    private static async Task<string> SayfaAsync(HttpClient tarayici, string yol)
    {
        var yanit = await tarayici.GetAsync(yol, Ct);
        Assert.Equal(HttpStatusCode.OK, yanit.StatusCode);
        return await WebOturumu.MetinAsync(yanit, Ct);
    }

    private record Baglanti(string Ad, string Adres, bool Secili, string Html);

    private static List<Baglanti> Baglantilar(Regex bolum, string sayfa) =>
        BaglantiDeseni().Matches(bolum.Match(sayfa).Groups[1].Value)
            .Select(m => new Baglanti(
                EtiketDeseni().Replace(m.Value, "").Trim(),
                AdresDeseni().Match(m.Value).Groups[1].Value,
                m.Value.Contains("aria-current=\"page\""),
                m.Value))
            .ToList();

    [Fact]
    public async Task TheMenu_HasTheFiveTabsInOrder_InTheTopBarAndInTheBottomBar()
    {
        var sayfa = await SayfaAsync(await SahipAsync(), "/");

        foreach (var bolum in new[] { UstMenuDeseni(), AltCubukDeseni() })
        {
            var baglantilar = Baglantilar(bolum, sayfa);
            Assert.Equal(Sekmeler.Select(s => s.Ad), baglantilar.Select(b => b.Ad));
            Assert.Equal(Sekmeler.Select(s => s.Adres), baglantilar.Select(b => b.Adres));
        }
    }

    [Fact]
    public async Task TheBottomBar_HasAnIconForEveryTab_AndYakalaIsTheRoundButton()
    {
        var tarayici = await SahipAsync();
        var sayfa = await SayfaAsync(tarayici, "/");
        var simgeler = await tarayici.GetStringAsync("/img/icons.svg", Ct);

        var alt = Baglantilar(AltCubukDeseni(), sayfa);

        Assert.Equal(Sekmeler.Length, alt.Count);
        foreach (var (sekme, baglanti) in Sekmeler.Zip(alt))
        {
            Assert.Contains($"/img/icons.svg#lucide-{sekme.Simge}\"", baglanti.Html);
            Assert.Contains($"id=\"lucide-{sekme.Simge}\"", simgeler);
            Assert.Equal(sekme.Ad == "Yakala", baglanti.Html.Contains("kd-sekme--yakala"));
        }
    }

    [Theory]
    [InlineData("/", "Bugün")]
    [InlineData("/Takvim", "Takvim")]
    [InlineData("/Hatirlaticilar", "Takvim")]
    [InlineData("/Yakala", "Yakala")]
    [InlineData("/Isler", "İşler")]
    [InlineData("/Aliskanliklar", "Alışkanlıklar")]
    [InlineData("/Yonetim", null)]
    public async Task TheTabOfThePageYouAreOn_IsTheSelectedOne_InBothBars(string yol, string? beklenen)
    {
        var sayfa = await SayfaAsync(await SahipAsync(), yol);

        foreach (var bolum in new[] { UstMenuDeseni(), AltCubukDeseni() })
            Assert.Equal(
                beklenen is null ? [] : [beklenen],
                Baglantilar(bolum, sayfa).Where(b => b.Secili).Select(b => b.Ad));
    }

    [Fact]
    public async Task TheDrawer_KeepsOnlyThePagesThatAreNotTabs_AndTheProfileButtonOpensIt()
    {
        var sayfa = await SayfaAsync(await SahipAsync(), "/");

        var cekmece = sayfa[sayfa.IndexOf("id=\"kd-pages-title\"", StringComparison.Ordinal)..sayfa.IndexOf("id=\"kd-theme-title\"", StringComparison.Ordinal)];
        Assert.Equal(["Yönetim", "Gün kapasitesi"], BaglantiDeseni().Matches(cekmece).Select(m => EtiketDeseni().Replace(m.Value, "").Trim()));
        var ustCubuk = sayfa[sayfa.IndexOf("<header", StringComparison.Ordinal)..sayfa.IndexOf("</header>", StringComparison.Ordinal)];
        Assert.Contains("data-bs-target=\"#kd-settings\"\n", ustCubuk.Replace("\r", ""));
        Assert.DoesNotContain("aria-label=\"Ayarlar\"", ustCubuk);
    }

    [Theory]
    [InlineData("/Yakala", "Aklındakiler", "Yakala", "pencil",
        "Aklına geleni yazıyla, sesle ya da fotoğrafla buraya bırakacaksın. Bu ekran hazırlanıyor.")]
    [InlineData("/Isler", "Projeler ve görevler", "İşler", "list-todo",
        "Projelerin ve görevlerin burada duracak; istediğini bugüne alacaksın. Bu ekran hazırlanıyor.")]
    public async Task AScreenThatIsNotBuilt_SaysSo_WithNothingToPress(string yol, string ustSatir, string ad, string simge, string cumle)
    {
        var sayfa = await SayfaAsync(await SahipAsync(), yol);

        var ana = sayfa[sayfa.IndexOf("<main", StringComparison.Ordinal)..sayfa.IndexOf("</main>", StringComparison.Ordinal)];
        Assert.Contains($"<p class=\"kd-eyebrow\">{ustSatir}</p>", ana);
        Assert.Contains($"<h1 class=\"kd-page-title\">{ad}</h1>", ana);
        Assert.Contains("kd-empty--ekran", ana);
        Assert.Contains($"#lucide-{simge}\"", ana);
        Assert.Contains("<h2 class=\"kd-empty-title\">Henüz bir şey yok</h2>", ana);
        Assert.Contains(cumle, ana);
        foreach (var yok in new[] { "<a ", "<button", "<form", "<input", "kd-fab" })
            Assert.DoesNotContain(yok, ana);
    }

    public static TheoryData<string, string> EskiAdresler => new()
    {
        { "/Asistan", "/" },
        { "/Asistan?suzgec=bekleyen", "/" },
        { "/Eylemler", "/" },
        { "/Eylemler/01a2a477-31f5-71ab-a701-719b943100b4", "/" },
        { "/Gelen", "/Yakala" },
        { "/Yakalamalar", "/Yakala" },
        { "/Yakalamalar/Duzenle", "/Yakala" },
        { "/Yakalamalar/Duzenle/01a2a477-31f5-71ab-a701-719b943100b4", "/Yakala" },
        { "/Isler/Detay/takvim-sayfasi", "/Isler" },
        { "/Beyin", "/Isler" },
        { "/Beyin/Index", "/Isler" },
        { "/Beyin/Proje/kitap-kulubu", "/Isler" },
        { "/Beyin/Ara", "/Isler" },
        { "/Beyin/Ara?q=kitap", "/Isler" },
        { "/Beyin/Not", "/Isler" },
        { "/Beyin/Not?yol=projects%2Fkitap-kulubu%2Findex.md", "/Isler" },
        { "/Beyin/Gun", "/" },
        { "/Beyin/Gun/2026-11-03", "/Takvim?gun=2026-11-03" },
        { "/Beyin/Gun/dun", "/Takvim" },
        { "/2026-11-03", "/Takvim?gun=2026-11-03" },
        { "/2031-01-15", "/Takvim?gun=2031-01-15" },
        { "/2026-13-40", "/Takvim" },
    };

    [Theory]
    [MemberData(nameof(EskiAdresler))]
    public async Task AnOldAddress_LeadsToWhatTookItsPlace(string eski, string yeni)
    {
        var yanit = await (await SahipAsync()).GetAsync(eski, Ct);

        Assert.Equal(HttpStatusCode.Redirect, yanit.StatusCode);
        Assert.Equal(yeni, yanit.Headers.Location!.OriginalString);
    }

    [Fact]
    public async Task TodaysDatedAddress_IsTheHomePage()
    {
        var bugun = GunSiniri.Bugun(DateTimeOffset.UtcNow).ToString("yyyy-MM-dd");

        var yanit = await (await SahipAsync()).GetAsync($"/{bugun}", Ct);

        Assert.Equal(HttpStatusCode.Redirect, yanit.StatusCode);
        Assert.Equal("/", yanit.Headers.Location!.OriginalString);
    }

    [Fact]
    public async Task TheCalendar_OpensTheDayAnOldAddressAskedFor_AndHasNoLinkBackToADayPage()
    {
        var sayfa = await SayfaAsync(await SahipAsync(), "/Takvim?gun=2026-11-03");

        Assert.Contains("3 Kasım", sayfa);
        Assert.DoesNotContain("Günün sayfasını aç", sayfa);
    }

    [Theory]
    [InlineData("/Yakala")]
    [InlineData("/Isler")]
    [InlineData("/Gelen")]
    [InlineData("/Asistan")]
    [InlineData("/Beyin/Gun/2026-11-03")]
    [InlineData("/Beyin/Ara")]
    [InlineData("/Beyin/Not")]
    public async Task TheNewScreensAndTheOldAddresses_AreForTheSahipOnly(string yol)
    {
        var anonim = await uygulama.CreateClient(new() { AllowAutoRedirect = false }).GetAsync(yol, Ct);
        var asistan = await (await WebOturumu.GirisliAsync(uygulama, UygulamaFabrikasi.AsistanEposta, Ct)).GetAsync(yol, Ct);

        Assert.Equal("/Hesap/Giris", anonim.Headers.Location!.AbsolutePath);
        Assert.Equal("/Hesap/Erisim", asistan.Headers.Location!.AbsolutePath);
    }

    [Fact]
    public async Task ASignedOutVisitor_SeesNeitherBar()
    {
        var sayfa = await uygulama.CreateClient().GetStringAsync("/Hesap/Giris", Ct);

        Assert.DoesNotContain("kd-alt-cubuk", sayfa);
        Assert.DoesNotContain("kd-nav-links", sayfa);
    }
}
