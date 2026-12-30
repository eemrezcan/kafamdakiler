using System.Text.Json;
using Kafamdakiler.Beyin;
using Microsoft.AspNetCore.Http;
using Microsoft.Extensions.Logging.Abstractions;

namespace Kafamdakiler.Tests;

// The reads against the real beyin.py and a throwaway copy of ornek-beyin/ with extra hidden records added (a hidden project
// with a task, a hidden task). Skipped when beyin.py is not on this machine.
// The point: whatever is marked hidden, or lives in a closed folder, does not come out.
public sealed class GercekBeyinOkumaTests : IDisposable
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
        return new BeyinIstemcisi(ayar);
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

    [Fact(Skip = "K-0045/b01: `proje liste` does not say which project is hidden, so it cannot be left out yet.")]
    public async Task Projeler_LeavesOutTheHiddenProject()
    {
        var beyin = Hazirla();

        var (_, govde) = await Oku(BeyinOkuma.Projeler(beyin, Gunluk, Ct));

        Assert.DoesNotContain("gizli-proje", govde.ToString());
    }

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
