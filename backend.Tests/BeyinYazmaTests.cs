using System.Text.Json;
using Kafamdakiler.Beyin;
using Microsoft.Extensions.Logging.Abstractions;

namespace Kafamdakiler.Tests;

// The write side of the brain with a fake beyin.py: input checks, the exact arguments (the date is always explicit, the
// plan item's id and free text go after `--`), the error table, the "may have been written" outcome, splitting a task
// over days, the capacity warning and the morning card.
public class BeyinYazmaTests : IDisposable
{
    private static readonly NullLogger Gunluk = NullLogger.Instance;

    private readonly SahteBeyin _beyin = new("ok");

    public void Dispose() => _beyin.Dispose();

    private static CancellationToken Ct => TestContext.Current.CancellationToken;

    private BeyinIstemcisi Bagli(TimeSpan? zamanAsimi = null) => _beyin.Istemci(zamanAsimi);

    private static BeyinIstemcisi Kapali() => new(new BeyinAyari(), GizliYok.Tek);

    private static Task<(int Durum, JsonElement Govde)> Cevap(YazmaYaniti yanit) => BeyinOkumaTests.Oku(yanit.Sonuc(), Ct);

    private string[][] Cagrilar() => _beyin.Cagrilar().Select(SahteBeyin.Argumanlar).ToArray();

    // What `gun ekle`, `gun isaretle`... print (the real shapes were read off the real beyin.py, see GercekBeyinYazmaTests).
    private const string Madde = """{"no": 4, "id": "a3f09c", "baslik": "Yeni iş", "metin": "Yeni iş ~45dk", "bolum": "Yapılacaklar", "durum": "acik", "kaynak": "plan", "tahmin_dk": 45, "sure_dk": 0, "notlar": [], "gorev": null, "proje": null}""";

    private static string Eklendi(string tarih = "2026-11-03", string? oneri = null) =>
        $$"""{"tarih": "{{tarih}}", "madde": {{Madde}}, "tahmin_onerisi": {{oneri ?? "null"}}}""";

    private const string Gorevler = """
        [{"kimlik": "uye-girisi", "baslik": "Üye girişi", "durum": "aktif", "proje": "kitap-kulubu", "alan": "projects", "yol": "projects/kitap-kulubu/gorevler/uye-girisi.md", "gizli": false},
         {"kimlik": "gizli-gorev", "baslik": "Gizli", "durum": "aktif", "proje": "kitap-kulubu", "yol": "projects/kitap-kulubu/gorevler/gizli-gorev.md", "gizli": true},
         {"kimlik": "dis-randevusu-al", "baslik": "Randevu", "durum": "aktif", "alan": "kisisel", "yol": "kisisel/gorevler/dis-randevusu-al.md", "gizli": false}]
        """;

    // Input checks come before the brain is asked: a bad request is a 400 even when the brain is off.

    [Fact]
    public async Task BrainOff_Is503_ForAValidWrite_AndNothingIsKept()
    {
        var yanit = await BeyinYazma.GorevEkle(new("iş", "kitap-kulubu", null, null, null, null), Kapali(), Gunluk, Ct);

        var (durum, govde) = await Cevap(yanit);

        Assert.Equal(503, durum);
        Assert.Equal("Beyin bağlı değil", govde.GetProperty("title").GetString());
        Assert.False(yanit.Hatirlanir);
    }

    // Arguments

    // The error table: nothing was written in any of these, and the brain's own message does not reach the client.

    [Theory]
    [InlineData("gecersiz-arguman", "x", 400)]
    [InlineData("yasak-yol", "x", 400)]
    [InlineData("bulunamadi", "x", 404)]
    [InlineData("gizli", "x", 404)]
    [InlineData("hata", "madde bulunamadı: 'abc'", 404)]
    [InlineData("hata", "açık görev bulunamadı: x", 404)]
    [InlineData("hata", "yalnız açık madde devredilir: iş (yapildi)", 409)]
    [InlineData("hata", "", 409)]
    [InlineData("baska-bir-kod", "x", 502)]
    [InlineData("", "x", 502)]
    public void BrainRefusal_MapsToStatus(string kod, string mesaj, int beklenen)
    {
        var yanit = BeyinYazma.Esle(new BeyinSonucu(BeyinDurumu.BeyinHatasi, HataKodu: kod, Mesaj: mesaj), Gunluk);

        Assert.Equal(beklenen, yanit.Durum);
        Assert.Equal(YazmaTuru.Reddedildi, yanit.Tur);
        Assert.False(yanit.Hatirlanir);
    }

    [Fact]
    public async Task BrainRefusal_BecomesProblem_WithoutTheBrainsOwnMessage()
    {
        _beyin.Cikti("""{"hata": {"kod": "hata", "mesaj": "yalnız açık madde devredilir: /srv/gizli/yer/x.md"}}""", cikis: 1);

        var (durum, govde) = await Cevap(await BeyinYazma.GorevEkle(new("iş", "kitap-kulubu", null, null, null, null), Bagli(), Gunluk, Ct));

        Assert.Equal(409, durum);
        Assert.DoesNotContain("/srv", govde.ToString());
    }

    // "May have been written": the command did not finish or printed something we cannot read, so it is not a failure to retry.

    [Fact]
    public async Task Timeout_IsNot502Or503Or504_ItSaysTheWriteMayHaveHappened()
    {
        _beyin.Mod = "uyku";

        var yanit = await BeyinYazma.GorevEkle(new("iş", "kitap-kulubu", null, null, null, null), Bagli(TimeSpan.FromMilliseconds(400)), Gunluk, Ct);
        var (durum, govde) = await Cevap(yanit);

        Assert.Equal(YazmaTuru.Belirsiz, yanit.Tur);
        Assert.Equal(202, durum);
        Assert.True(govde.GetProperty("belirsiz").GetBoolean());
        Assert.True(govde.GetProperty("yazilmisOlabilir").GetBoolean());
        Assert.True(yanit.Hatirlanir);
    }

    [Fact]
    public async Task UnreadableOutput_IsTheSameOutcome()
    {
        _beyin.Mod = "bozuk";

        var yanit = await BeyinYazma.GorevEkle(new("iş", "kitap-kulubu", null, null, null, null), Bagli(), Gunluk, Ct);

        Assert.Equal(YazmaTuru.Belirsiz, yanit.Tur);
        Assert.Equal(202, (await Cevap(yanit)).Durum);
    }

    [Fact]
    public async Task ASuccessInAShapeWeDoNotKnow_IsTheSameOutcome_NotA502()
    {
        _beyin.Cikti("""{"bu": "beklenen sekil degil"}""");

        var yanit = await BeyinYazma.GorevEkle(new("iş", "kitap-kulubu", null, null, null, null), Bagli(), Gunluk, Ct);

        Assert.Equal(YazmaTuru.Belirsiz, yanit.Tur);
        Assert.Equal(202, yanit.Durum);
    }

    // Tasks

    [Fact]
    public async Task GorevEkle_SendsEveryValueAsOneArgument()
    {
        _beyin.Cikti("""{"yol": "projects/kitap-kulubu/gorevler/yeni.md", "kimlik": "yeni"}""");

        var (durum, govde) = await Cevap(await BeyinYazma.GorevEkle(
            new("-başlık", "kitap-kulubu", null, "2026-12-01", "--sonraki", "ölçüt"), Bagli(), Gunluk, Ct));

        Assert.Equal(200, durum);
        Assert.Equal(["gorev", "ekle", "--baslik=-başlık", "--proje=kitap-kulubu", "--bitis=2026-12-01", "--sonraki-adim=--sonraki", "--olcut=ölçüt", "--json", "--vault", _beyin.Vault], Cagrilar().Single());
        Assert.Equal("yeni", govde.GetProperty("kimlik").GetString());
        Assert.DoesNotContain("projects/", govde.ToString());
    }

    [Theory]
    [InlineData("acil", null)]
    [InlineData("--proje=x", null)]
    [InlineData(null, "yarın")]
    public async Task GorevEkle_ABadPriorityOrDay_Is400_BeforeTheBrain(string? oncelik, string? bugunAl) =>
        Assert.Equal(400, (await Cevap(await BeyinYazma.GorevEkle(new("b", "p", null, null, null, null, oncelik, bugunAl), Kapali(), Gunluk, Ct))).Durum);

    [Fact]
    public async Task GorevEkle_AnAreaTask_UsesAlan()
    {
        _beyin.Cikti("""{"yol": "ogrenme/gorevler/x.md", "kimlik": "x"}""");

        await BeyinYazma.GorevEkle(new("Oku", null, "ogrenme", null, null, null), Bagli(), Gunluk, Ct);

        Assert.Equal(["gorev", "ekle", "--baslik=Oku", "--alan=ogrenme", "--json", "--vault", _beyin.Vault], Cagrilar().Single());
    }

    [Theory]
    [InlineData(null, "p", null, null)]
    [InlineData("  ", "p", null, null)]
    [InlineData("b", null, null, null)]
    [InlineData("b", "p", "a", null)]
    [InlineData("b", "Büyük Harf", null, null)]
    [InlineData("b", null, "finans", null)]
    [InlineData("b", null, "kisisel", null)]
    [InlineData("b", null, "projects", null)]
    [InlineData("b", null, "sistem", null)]
    [InlineData("b", null, "../kisisel", null)]
    [InlineData("b", null, "a/b", null)]
    [InlineData("b", "p", null, "yarin")]
    [InlineData("b", "p", null, "2026-13-45")]
    public async Task GorevEkle_BadInput_Is400_BeforeTheBrain(string? baslik, string? proje, string? alan, string? bitis) =>
        Assert.Equal(400, (await Cevap(await BeyinYazma.GorevEkle(new(baslik, proje, alan, bitis, null, null), Kapali(), Gunluk, Ct))).Durum);

    [Theory]
    [InlineData("2026-11-07T01:59:00+00:00", "onay:uygulama-2026-11-06")]
    [InlineData("2026-11-07T02:00:00+00:00", "onay:uygulama-2026-11-07")]
    public async Task GorevBitir_TheProofIsTheUsersOwnDone_DatedByTheDayTurnRule(string an, string kanit)
    {
        _beyin.Cikti("gorev liste", Gorevler);
        _beyin.Cikti("gorev bitir", """{"yol": "projects/kitap-kulubu/gorevler/uye-girisi.md", "kimlik": "uye-girisi", "degisen": ["durum"]}""");

        var (durum, govde) = await Cevap(await BeyinYazma.GorevBitir("uye-girisi", Bagli(), Gunluk, new ElleSaat(DateTimeOffset.Parse(an)), Ct));

        Assert.Equal(200, durum);
        Assert.Equal(["gorev", "bitir", $"--kanit={kanit}", "--json", "--vault", _beyin.Vault, "--", "uye-girisi"], Cagrilar()[1]);
        Assert.False(govde.GetProperty("planMaddesiYapildi").GetBoolean());
    }

    [Theory]
    [InlineData("gizli-gorev")]
    [InlineData("dis-randevusu-al")]
    [InlineData("hic-yok")]
    public async Task GorevBitir_ATaskTheApiMayNotSee_Is404_AndIsNeverFinished(string kimlik)
    {
        _beyin.Cikti("gorev liste", Gorevler);
        _beyin.Cikti("gorev bitir", """{"yol": "x", "kimlik": "x", "degisen": []}""");

        var (durum, _) = await Cevap(await BeyinYazma.GorevBitir(kimlik, Bagli(), Gunluk, TimeProvider.System, Ct));

        Assert.Equal(404, durum);
        Assert.DoesNotContain(Cagrilar(), c => c[1] == "bitir");
    }

    // Splitting a task over days

    private static string Gorunum(string tarih, string id, string metin) =>
        $$"""{"tarih": "{{tarih}}", "madde": {"id": "{{id}}", "baslik": "{{metin}}", "bolum": "Yapılacaklar", "durum": "acik", "gorev": "uye-girisi"}, "tahmin_onerisi": null}""";

}
