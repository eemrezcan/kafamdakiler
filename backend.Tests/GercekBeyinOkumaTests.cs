using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Text.Json;
using Kafamdakiler.Beyin;
using Microsoft.AspNetCore.Http;
using Microsoft.Extensions.Logging.Abstractions;

namespace Kafamdakiler.Tests;

// The reads against the real beyin.py and a throwaway copy of ornek-beyin/ with extra hidden records added (a hidden project
// with a task, a hidden task). Skipped when beyin.py is not on this machine.
// The point: whatever is marked hidden, or lives in a closed folder, does not come out.
public sealed class GercekBeyinOkumaTests(UygulamaFabrikasi uygulama) : IClassFixture<UygulamaFabrikasi>, IDisposable
{
    private const string GizliKelime = "zebraluk";

    private static readonly NullLogger Gunluk = NullLogger.Instance;

    private readonly string _vault = Path.Combine(Path.GetTempPath(), "kd-okuma-" + Guid.NewGuid().ToString("N"));

    public void Dispose()
    {
        if (Directory.Exists(_vault))
            Directory.Delete(_vault, recursive: true);
    }

    private static CancellationToken Ct => TestContext.Current.CancellationToken;

    private BeyinIstemcisi Hazirla()
    {
        var ayar = TestAyari.GercekBeyin(_vault);
        Assert.True(OrnekBeyinKopyasi.HazirlaGerekirse(ayar));

        Yaz("projects/gizli-proje/index.md", $"---\nbaslik: Gizli Proje\ntur: proje\nrepolar: []\ntags: []\ngizli: true\n---\n# Gizli Proje\n\n## Durum\n{GizliKelime} durumu\n\n## Sıradaki adım\n{GizliKelime} adımı\n");
        Yaz("projects/gizli-proje/gorevler/sir-gorev.md", $"---\nbaslik: Gizli proje görevi {GizliKelime}\ntur: gorev\ndurum: aktif\nbitis: 2026-11-01\ntags: []\nkanit: []\n---\n\n# Gizli proje görevi\n");
        Yaz("projects/kitap-kulubu/gorevler/gizli-gorev.md", $"---\nbaslik: Gizli görev {GizliKelime}\ntur: gorev\ndurum: aktif\nbitis: 2026-11-01\ntags: []\nkanit: []\ngizli: true\n---\n\n# Gizli görev\n");
        return new BeyinIstemcisi(ayar, GizliYok.Tek);
    }

    private void Yaz(string yol, string icerik)
    {
        var tam = Path.Combine(_vault, yol);
        Directory.CreateDirectory(Path.GetDirectoryName(tam)!);
        File.WriteAllText(tam, icerik);
    }

    private static async Task<(int Durum, JsonElement Govde)> Oku(Task<IResult> sonuc) =>
        await BeyinOkumaTests.Oku(await sonuc, Ct);

    private static string[] Alan(JsonElement liste, string ad) =>
        liste.EnumerateArray().Select(e => e.GetProperty(ad).GetString()!).ToArray();

    [Fact]
    public async Task Projeler_HasTheVisibleProjects()
    {
        var beyin = Hazirla();

        var (durum, govde) = await Oku(BeyinOkuma.Projeler(beyin, Gunluk, Ct));

        Assert.Equal(200, durum);
        var kimlikler = Alan(govde, "kimlik");
        Assert.Contains("balkon-bahcesi", kimlikler);
        Assert.Contains("kitap-kulubu", kimlikler);
        Assert.Contains("staj-hazirligi", kimlikler);
    }

    // Hiding in the app, over the real beyin.py's own shapes (K-0046/m04): the brain still lists the project, the app does not pass it on.
    [Fact]
    public async Task AProjectHiddenInTheApp_LeavesEveryReadOfTheRealBrain_AndComesBack()
    {
        Hazirla();
        var ayar = TestAyari.GercekBeyin(_vault);
        using var fabrika = uygulama.WithWebHostBuilder(b => b.UseSetting("Beyin:Komut", ayar.Komut).UseSetting("Beyin:Vault", ayar.Vault));
        var istemci = fabrika.CreateClient();
        var giris = await istemci.PostAsJsonAsync("/api/hesap/login", new { email = UygulamaFabrikasi.SahipEposta, password = UygulamaFabrikasi.Parola }, Ct);
        giris.EnsureSuccessStatusCode();
        istemci.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue(
            "Bearer", (await giris.Content.ReadFromJsonAsync<JsonElement>(Ct)).GetProperty("accessToken").GetString());

        // Compared as parsed text: in the raw body Turkish letters are escaped.
        async Task<string> OkunanlarAsync()
        {
            var hepsi = new System.Text.StringBuilder();
            foreach (var yol in new[] { "/api/beyin/projeler", "/api/isler", "/api/gorevler/acik" })
            {
                var yanit = await istemci.GetAsync(yol, Ct);
                Assert.True(yanit.IsSuccessStatusCode, $"{yol}: {await yanit.Content.ReadAsStringAsync(Ct)}");
                hepsi.Append(Metinler(await yanit.Content.ReadFromJsonAsync<JsonElement>(Ct)));
            }

            return hepsi.ToString();
        }

        var once = await OkunanlarAsync();
        Assert.Contains("kitap-kulubu", once);
        Assert.Contains("uye-girisi", once);
        Assert.Contains("gizli-proje", once);

        foreach (var proje in new[] { "kitap-kulubu", "gizli-proje" })
            Assert.Equal(HttpStatusCode.OK, (await istemci.PutAsync($"/api/isler/gizlenenler/{proje}", null, Ct)).StatusCode);

        var sonra = await OkunanlarAsync();
        Assert.DoesNotContain("kitap-kulubu", sonra);
        Assert.DoesNotContain("Kitap Kulübü", sonra);
        Assert.DoesNotContain("uye-girisi", sonra);
        Assert.DoesNotContain("gizli-proje", sonra);
        Assert.DoesNotContain("Gizli Proje", sonra);
        Assert.DoesNotContain(GizliKelime, sonra);
        Assert.Contains("balkon-bahcesi", sonra);

        foreach (var proje in new[] { "kitap-kulubu", "gizli-proje" })
            Assert.Equal(HttpStatusCode.NoContent, (await istemci.DeleteAsync($"/api/isler/gizlenenler/{proje}", Ct)).StatusCode);
        Assert.Contains("uye-girisi", await OkunanlarAsync());
    }

    private static string Metinler(JsonElement e) => e.ValueKind switch
    {
        JsonValueKind.Object => string.Concat(e.EnumerateObject().Select(a => Metinler(a.Value))),
        JsonValueKind.Array => string.Concat(e.EnumerateArray().Select(Metinler)),
        JsonValueKind.String => e.GetString() + "\n",
        _ => "",
    };

    [Fact]
    public async Task Tasks_NeverIncludeTheHiddenOne()
    {
        var beyin = Hazirla();

        var acik = await BeyinOkuma.AcikGorevlerAl(beyin, Gunluk, Ct);
        var izinli = await BeyinOkuma.IzinliGorevlerAl(beyin, Gunluk, Ct);

        Assert.True(acik.Basarili);
        Assert.Contains(acik.Veri!, g => g.Kimlik == "uye-girisi");
        Assert.DoesNotContain(acik.Veri!, g => g.Kimlik == "gizli-gorev");
        Assert.Contains("uye-girisi", izinli);
        Assert.DoesNotContain("gizli-gorev", izinli);
    }

    // finans/ and kisisel/ are closed to the API: the brain does list their tasks, the answer must not carry them.
    [Fact]
    public async Task Tasks_NeverIncludeTheClosedFolders_EvenWhenTheBrainListsThem()
    {
        var beyin = Hazirla();

        var ham = await beyin.CalistirAsync(["gorev", "liste"], Ct);
        Assert.True(ham.Basarili, ham.Mesaj);
        var kapali = ham.Veri!.Value.GetProperty("gorevler").EnumerateArray()
            .Where(g => NotYolu.Kapali(g.GetProperty("yol").GetString()))
            .Select(g => g.GetProperty("kimlik").GetString()!).ToList();
        Assert.NotEmpty(kapali);

        var acik = await BeyinOkuma.AcikGorevlerAl(beyin, Gunluk, Ct);

        Assert.DoesNotContain(acik.Veri!, g => kapali.Contains(g.Kimlik));
    }
}
