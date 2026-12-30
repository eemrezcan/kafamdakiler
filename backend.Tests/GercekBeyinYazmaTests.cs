using System.Text.Json;
using Kafamdakiler.Beyin;
using Microsoft.Extensions.Logging.Abstractions;

namespace Kafamdakiler.Tests;

// The write side against the real beyin.py and a throwaway copy of ornek-beyin/ (the template is never written to).
// Skipped when beyin.py is not on this machine (see TestAyari.GercekBeyin). What the fake brain answers is only as good as
// what these tests read off the real one: the shapes, the id format, "tick closes the linked task", the proof the brain accepts.
public sealed class GercekBeyinYazmaTests : IDisposable
{
    private static readonly NullLogger Gunluk = NullLogger.Instance;

    private readonly string _vault = Path.Combine(Path.GetTempPath(), "kd-yazma-" + Guid.NewGuid().ToString("N"));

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
        return new BeyinIstemcisi(ayar, GizliYok.Tek);
    }

    private void Yaz(string yol, string icerik)
    {
        var tam = Path.Combine(_vault, yol);
        Directory.CreateDirectory(Path.GetDirectoryName(tam)!);
        File.WriteAllText(tam, icerik);
    }

    private static async Task<(int Durum, JsonElement Govde)> Oku(YazmaYaniti yanit) =>
        await BeyinOkumaTests.Oku(yanit.Sonuc(), Ct);

    private static async Task<JsonElement> Gorev(BeyinIstemcisi beyin, string kimlik)
    {
        var sonuc = await beyin.CalistirAsync(["gorev", "liste", "--durum=hepsi"], Ct);
        Assert.True(sonuc.Basarili, sonuc.Mesaj);
        return sonuc.Veri!.Value.GetProperty("gorevler").EnumerateArray().Single(g => g.GetProperty("kimlik").GetString() == kimlik);
    }

    private static async Task<string> GorevOlustur(BeyinIstemcisi beyin, string baslik)
    {
        var (durum, govde) = await Oku(await BeyinYazma.GorevEkle(new(baslik, "kitap-kulubu", null, null, null, null), beyin, Gunluk, Ct));
        Assert.Equal(200, durum);
        return govde.GetProperty("kimlik").GetString()!;
    }

    [Fact]
    public async Task ProjectTask_AddThenFinish_TheAppsOwnProofIsAccepted()
    {
        var beyin = Hazirla();
        var kimlik = await GorevOlustur(beyin, "Gerçek komut deneme görevi");
        Assert.Equal("aktif", (await Gorev(beyin, kimlik)).GetProperty("durum").GetString());

        // The proof is `onay:uygulama-<date>`: the project task is refused without proof, and the brain checks its shape.
        var bitir = await Oku(await BeyinYazma.GorevBitir(kimlik, beyin, Gunluk, new ElleSaat(new DateTimeOffset(2026, 12, 1, 12, 0, 0, TimeSpan.Zero)), Ct));

        Assert.Equal(200, bitir.Durum);
        Assert.Equal(kimlik, bitir.Govde.GetProperty("kimlik").GetString());
        var gorev = await Gorev(beyin, kimlik);
        Assert.Equal("bitti", gorev.GetProperty("durum").GetString());
        Assert.Contains("onay:uygulama-2026-12-01", gorev.GetProperty("kanit").EnumerateArray().Select(k => k.GetString()));
    }

    [Fact]
    public async Task FinishingTwice_IsARefusal_NotAServerError()
    {
        var beyin = Hazirla();
        var kimlik = await GorevOlustur(beyin, "İki kez bitirilen görev");
        var saat = new ElleSaat(new DateTimeOffset(2026, 12, 1, 12, 0, 0, TimeSpan.Zero));
        await BeyinYazma.GorevBitir(kimlik, beyin, Gunluk, saat, Ct);

        // The list the API looks the task up in shows open tasks only, so a finished one is simply "not found".
        var ikinci = await Oku(await BeyinYazma.GorevBitir(kimlik, beyin, Gunluk, saat, Ct));

        Assert.Equal(404, ikinci.Durum);
    }

    [Fact]
    public async Task HiddenAndClosedFolderTasks_LookLikeTheyDoNotExist_AndAreNeverTouched()
    {
        var beyin = Hazirla();
        Yaz("projects/kitap-kulubu/gorevler/gizli-gorev.md", "---\nbaslik: Gizli görev zebraluk\ntur: gorev\nproje: kitap-kulubu\ndurum: aktif\ntags: []\nkanit: []\ngizli: true\n---\n\n# Gizli görev\n");
        var onceki = File.ReadAllText(Path.Combine(_vault, "projects/kitap-kulubu/gorevler/gizli-gorev.md"));

        foreach (var kimlik in new[] { "gizli-gorev", "dis-randevusu-al", "hic-yok" })
        {
            var bitir = await Oku(await BeyinYazma.GorevBitir(kimlik, beyin, Gunluk, TimeProvider.System, Ct));

            Assert.Equal(404, bitir.Durum);
            Assert.DoesNotContain("zebraluk", bitir.Govde.ToString());
        }

        Assert.Equal(onceki, File.ReadAllText(Path.Combine(_vault, "projects/kitap-kulubu/gorevler/gizli-gorev.md")));
    }

    [Fact]
    public async Task AnAreaTask_AndTheClosedAreas()
    {
        var beyin = Hazirla();

        var ogrenme = await Oku(await BeyinYazma.GorevEkle(new("Alan görevi", null, "ogrenme", null, null, null), beyin, Gunluk, Ct));
        var finans = await Oku(await BeyinYazma.GorevEkle(new("Para görevi", null, "finans", null, null, null), beyin, Gunluk, Ct));

        Assert.Equal(200, ogrenme.Durum);
        Assert.Equal(400, finans.Durum);
        Assert.False(File.Exists(Path.Combine(_vault, "finans/gorevler/para-gorevi.md")));
    }
}
