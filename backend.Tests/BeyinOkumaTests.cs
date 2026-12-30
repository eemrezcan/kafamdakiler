using System.Text.Json;
using Kafamdakiler.Beyin;
using Microsoft.AspNetCore.Http;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Logging.Abstractions;

namespace Kafamdakiler.Tests;

// The brain reads with a fake beyin.py: the error table, the DTO conversion, the hidden-record and closed-folder locks, and the
// vault path lock.
public class BeyinOkumaTests : IDisposable
{
    private static readonly NullLogger Gunluk = NullLogger.Instance;

    private readonly SahteBeyin _beyin = new("ok");

    public void Dispose() => _beyin.Dispose();

    private CancellationToken Ct => TestContext.Current.CancellationToken;

    // Runs the handler's IResult the way the server would and reads back the status and the JSON body.
    internal static async Task<(int Durum, JsonElement Govde)> Oku(IResult sonuc, CancellationToken ct)
    {
        var baglam = new DefaultHttpContext
        {
            RequestServices = new ServiceCollection().AddLogging().AddProblemDetails().BuildServiceProvider(),
        };
        baglam.Response.Body = new MemoryStream();
        await sonuc.ExecuteAsync(baglam);
        baglam.Response.Body.Position = 0;
        var metin = await new StreamReader(baglam.Response.Body).ReadToEndAsync(ct);
        return (baglam.Response.StatusCode, string.IsNullOrEmpty(metin) ? default : JsonDocument.Parse(metin).RootElement.Clone());
    }

    private BeyinIstemcisi Bagli() => _beyin.Istemci();

    private static BeyinIstemcisi Kapali() => new(new BeyinAyari(), GizliYok.Tek);

    // Note path lock

    [Theory]
    [InlineData("projects/kitap-kulubu/notlar/takvim-kutuphanesi.md")]
    [InlineData("gelen/2026-11-03-1840-kitap-onerisi.md")]
    [InlineData("ogrenme/okul/veri-yapilari-ozet.md")]
    [InlineData("etiketler.md")]
    [InlineData("projects/çiçek bahçesi/günlük.md")]
    public void NotYolu_AcceptsPlainRelativeMarkdownPaths(string yol) => Assert.True(NotYolu.Gecerli(yol));

    [Theory]
    [InlineData(null)]
    [InlineData("")]
    [InlineData("/etc/passwd")]
    [InlineData("/projects/kitap-kulubu/index.md")]
    [InlineData("../kisisel/gizli-not.md")]
    [InlineData("projects/../kisisel/gizli-not.md")]
    [InlineData("projects/./kitap-kulubu/index.md")]
    [InlineData("projects//kitap-kulubu/index.md")]
    [InlineData("projects\\kitap-kulubu\\index.md")]
    [InlineData(".beyin/indeks.sqlite3")]
    [InlineData(".beyin/notlar.md")]
    [InlineData("projects/.gizli/x.md")]
    [InlineData(".env.md")]
    [InlineData("projects/kitap-kulubu/index.txt")]
    [InlineData("projects/kitap-kulubu/index")]
    [InlineData("projects/kitap-kulubu/")]
    [InlineData("projects/kitap-kulubu/index.md\n")]
    [InlineData("projects/kitap-kulubu/index.md\0.txt")]
    [InlineData("projects/kitap-kulubu/index.md ")]
    [InlineData("-x.md")]
    [InlineData("finans/ham/ekstre.md")]
    [InlineData("finans/abonelikler.md")]
    [InlineData("kisisel/plan-2026-11-03.md")]
    [InlineData("kisisel/gorevler/dis-randevusu-al.md")]
    [InlineData("KISISEL/tarihler.md")]
    [InlineData("FINANS/HAM/ekstre.md")]
    [InlineData("file:///etc/passwd.md")]
    [InlineData("~/brain/x.md")]
    [InlineData("projects/a..b/x.md")]
    public void NotYolu_RejectsEverythingElse(string? yol) => Assert.False(NotYolu.Gecerli(yol));

    [Fact]
    public void NotYolu_RejectsTooLongPaths() => Assert.False(NotYolu.Gecerli(new string('a', NotYolu.EnUzun) + ".md"));

    [Fact]
    public async Task BrainOff_Is503()
    {
        var (durum, govde) = await Oku(await BeyinOkuma.Projeler(Kapali(), Gunluk, Ct), Ct);

        Assert.Equal(503, durum);
        Assert.Equal("Beyin bağlı değil", govde.GetProperty("title").GetString());
    }

    // Error table

    [Theory]
    [InlineData("gecersiz-arguman", 400)]
    [InlineData("yasak-yol", 400)]
    [InlineData("bulunamadi", 404)]
    [InlineData("gizli", 404)]
    [InlineData("gun-kapali", 502)]
    [InlineData("hata", 502)]
    [InlineData("", 502)]
    public void BrainErrorCode_MapsToStatus(string kod, int beklenen) =>
        Assert.Equal(beklenen, BeyinOkuma.DurumKodu(new BeyinSonucu(BeyinDurumu.BeyinHatasi, HataKodu: kod)));

    [Fact]
    public void OtherFailures_MapToStatus()
    {
        Assert.Equal(503, BeyinOkuma.DurumKodu(new BeyinSonucu(BeyinDurumu.BagliDegil)));
        Assert.Equal(504, BeyinOkuma.DurumKodu(new BeyinSonucu(BeyinDurumu.ZamanAsimi)));
        Assert.Equal(502, BeyinOkuma.DurumKodu(new BeyinSonucu(BeyinDurumu.BozukCikti)));
    }

    [Fact]
    public async Task BrainError_BecomesProblem_WithoutTheBrainsOwnMessage()
    {
        _beyin.Cikti("""{"hata": {"kod": "bulunamadi", "mesaj": "bulunamadı: /srv/gizli/yer/x.md"}}""", cikis: 1);

        var (durum, govde) = await Oku(await BeyinOkuma.Projeler(Bagli(), Gunluk, Ct), Ct);

        Assert.Equal(404, durum);
        Assert.DoesNotContain("/srv", govde.ToString());
    }

    [Fact]
    public async Task UnexpectedShape_Is502()
    {
        _beyin.Cikti("""{"bu": "liste degil"}""");

        Assert.Equal(502, (await Oku(await BeyinOkuma.Projeler(Bagli(), Gunluk, Ct), Ct)).Durum);
    }

    // Arguments

    [Fact]
    public async Task TheReads_AskTheBrainOnlyForTasksAndProjectNames()
    {
        _beyin.Cikti("[]");
        var istemci = Bagli();

        await BeyinOkuma.Projeler(istemci, Gunluk, Ct);
        await BeyinOkuma.AcikGorevlerAl(istemci, Gunluk, Ct);
        await BeyinOkuma.IzinliGorevlerAl(istemci, Gunluk, Ct);

        Assert.Equal(["proje liste", "gorev liste", "gorev liste"], _beyin.Cagrilar().Select(c => string.Join(' ', SahteBeyin.Argumanlar(c).Take(2))));
    }

    [Fact]
    public async Task NoReadEverPassesGizliDahil()
    {
        _beyin.Cikti("[]");
        var istemci = Bagli();

        await BeyinOkuma.Projeler(istemci, Gunluk, Ct);
        await BeyinOkuma.AcikGorevlerAl(istemci, Gunluk, Ct);
        await BeyinOkuma.IzinliGorevlerAl(istemci, Gunluk, Ct);

        Assert.Equal(3, _beyin.Cagrilar().Count);
        foreach (var cagri in _beyin.Cagrilar())
            Assert.DoesNotContain(SahteBeyin.Argumanlar(cagri), a => a.Contains("gizli", StringComparison.OrdinalIgnoreCase));
    }

    // Conversion and the fail-closed locks, with outputs the real brain should never give but the API must survive.

    [Fact]
    public async Task Projeler_DropsHiddenProjects_AndKeepsOnlyKimlikAndBaslik()
    {
        _beyin.Cikti("""
            [{"kimlik": "a", "baslik": "A", "yol": "projects/a/index.md", "repolar": ["/home/x/repo"], "gizli": false},
             {"kimlik": "b", "baslik": "B", "yol": "projects/b/index.md", "gizli": true},
             {"kimlik": "c", "baslik": "C", "gizli": "evet"}]
            """);

        var (durum, govde) = await Oku(await BeyinOkuma.Projeler(Bagli(), Gunluk, Ct), Ct);

        Assert.Equal(200, durum);
        Assert.Equal(["a"], govde.EnumerateArray().Select(p => p.GetProperty("kimlik").GetString()).ToArray());
        Assert.DoesNotContain("repo", govde.ToString());
        Assert.DoesNotContain("yol", govde.ToString());
    }

    // The closed folders (finans/, kisisel/): nothing from them leaves, wherever the brain mentions a path.

    [Fact]
    public async Task Projeler_DropsProjectsFromTheClosedFolders()
    {
        _beyin.Cikti("""
            [{"kimlik": "a", "baslik": "A", "yol": "projects/a/index.md"},
             {"kimlik": "k", "baslik": "K", "yol": "kisisel/k/index.md"},
             {"kimlik": "f", "baslik": "F", "yol": "Finans/f/index.md"}]
            """);

        var (_, liste) = await Oku(await BeyinOkuma.Projeler(Bagli(), Gunluk, Ct), Ct);

        Assert.Equal(["a"], liste.EnumerateArray().Select(p => p.GetProperty("kimlik").GetString()).ToArray());
    }

    [Fact]
    public async Task AcikGorevler_DropsHiddenTasksAndTheOnesInTheClosedFolders()
    {
        _beyin.Cikti("""
            [{"kimlik": "g1", "baslik": "Açık", "yol": "projects/a/gorevler/g1.md"},
             {"kimlik": "g2", "baslik": "Gizli", "yol": "projects/a/gorevler/g2.md", "gizli": true},
             {"kimlik": "g3", "baslik": "Kişisel", "yol": "kisisel/gorevler/dis-randevusu-al.md"},
             {"kimlik": "g4", "baslik": "Finans", "yol": "finans/borc.md"}]
            """);

        var yanit = await BeyinOkuma.AcikGorevlerAl(Bagli(), Gunluk, Ct);

        Assert.Equal(["g1"], yanit.Veri!.Select(g => g.Kimlik));
    }
}
