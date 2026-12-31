using System.Net;
using System.Text.RegularExpressions;
using Kafamdakiler.Kilo;
using Kafamdakiler.Spor;
using Microsoft.EntityFrameworkCore;

namespace Kafamdakiler.Tests;

// The web screens of measuring: the weight page, the exercises and the "Ölçüm" section under the habits. Every write is a plain form
// post, so it works without JavaScript; a refused form keeps what was typed.
public sealed partial class OlcumSayfalariTests(UygulamaFabrikasi uygulama) : IClassFixture<UygulamaFabrikasi>
{
    private static CancellationToken Ct => TestContext.Current.CancellationToken;

    private static DateOnly Bugun => KiloIslemleri.Bugun(DateTimeOffset.UtcNow);

    [GeneratedRegex("name=\"__RequestVerificationToken\"[^>]*value=\"([^\"]+)\"")]
    private static partial Regex TokenDeseni();

    private async Task<HttpClient> HazirlaAsync()
    {
        await using var db = uygulama.YeniDb();
        await db.KiloOlcumleri.ExecuteDeleteAsync(Ct);
        await db.KiloAyarlari.ExecuteDeleteAsync(Ct);
        await db.Hareketler.ExecuteDeleteAsync(Ct);
        return await WebOturumu.GirisliAsync(uygulama, UygulamaFabrikasi.SahipEposta, Ct);
    }

    private static async Task<string> SayfaAsync(HttpClient tarayici, string yol)
    {
        var yanit = await tarayici.GetAsync(yol, Ct);
        Assert.Equal(HttpStatusCode.OK, yanit.StatusCode);
        return WebUtility.HtmlDecode(await yanit.Content.ReadAsStringAsync(Ct));
    }

    private static async Task<HttpResponseMessage> PostAsync(HttpClient tarayici, string yol, Dictionary<string, string> alanlar)
    {
        var sayfa = await tarayici.GetStringAsync("/Kilo", Ct);
        alanlar["__RequestVerificationToken"] = TokenDeseni().Match(sayfa).Groups[1].Value;
        return await tarayici.PostAsync(yol, new FormUrlEncodedContent(alanlar), Ct);
    }

    private async Task<List<decimal>> KilolarAsync()
    {
        await using var db = uygulama.YeniDb();
        return await db.KiloOlcumleri.OrderBy(o => o.Gun).Select(o => o.Kg).ToListAsync(Ct);
    }

    [Fact]
    public async Task Kilo_TakesACommaDecimal_AndASecondEntryOfTheDaySaysItReplaced()
    {
        var tarayici = await HazirlaAsync();
        Assert.Contains("Henüz ölçüm yok.", await SayfaAsync(tarayici, "/Kilo"));

        var ilk = await PostAsync(tarayici, "/Kilo?handler=Ekle", new() { ["kg"] = "82,5" });
        Assert.Equal(HttpStatusCode.Redirect, ilk.StatusCode);
        Assert.Contains("Kilo kaydedildi", await SayfaAsync(tarayici, ilk.Headers.Location!.ToString()));
        var ikinci = await PostAsync(tarayici, "/Kilo?handler=Ekle", new() { ["kg"] = "82,1" });

        Assert.Contains("Bugünün ölçümü güncellendi: 82,5 → 82,1 kg", await SayfaAsync(tarayici, ikinci.Headers.Location!.ToString()));
        Assert.Equal([82.1m], await KilolarAsync());
    }

    [Theory]
    [InlineData("500", "Kilo 20 ile 400 arasında olmalı.")]
    [InlineData("82,555", "Kilo en çok iki ondalıklı olabilir.")]
    [InlineData("seksen", "Kilo bir sayı olmalı (ör. 82,5).")]
    public async Task Kilo_ARefusedEntry_KeepsWhatWasTyped_AndWritesNothing(string metin, string cumle)
    {
        var tarayici = await HazirlaAsync();

        var yanit = await PostAsync(tarayici, "/Kilo?handler=Ekle", new() { ["kg"] = metin });

        Assert.Equal(HttpStatusCode.OK, yanit.StatusCode);
        var sayfa = WebUtility.HtmlDecode(await yanit.Content.ReadAsStringAsync(Ct));
        Assert.Contains(cumle, sayfa);
        Assert.Contains($"value=\"{metin}\"", sayfa);
        Assert.Empty(await KilolarAsync());
    }

    [Fact]
    public async Task Kilo_AJumpOfMoreThanFivePercent_IsAskedOnce_AndWrittenWhenConfirmed()
    {
        var tarayici = await HazirlaAsync();
        await PostAsync(tarayici, "/Kilo?handler=Ekle", new() { ["kg"] = "78,4", ["gun"] = Bugun.AddDays(-1).ToString("yyyy-MM-dd") });

        var soru = await PostAsync(tarayici, "/Kilo?handler=Ekle", new() { ["kg"] = "87,4" });
        Assert.Equal(HttpStatusCode.OK, soru.StatusCode);
        Assert.Contains("78,4 yerine 87,4 yazdın, doğru mu?", WebUtility.HtmlDecode(await soru.Content.ReadAsStringAsync(Ct)));
        Assert.Equal([78.4m], await KilolarAsync());

        var evet = await PostAsync(tarayici, "/Kilo?handler=Ekle", new() { ["kg"] = "87,4", ["onay"] = "true" });
        Assert.Equal(HttpStatusCode.Redirect, evet.StatusCode);
        Assert.Equal([78.4m, 87.4m], await KilolarAsync());
    }

    [Fact]
    public async Task Kilo_ShowsTheChartOfTheChosenPeriod_TheTableAndTheTrend()
    {
        var tarayici = await HazirlaAsync();
        await using (var db = uygulama.YeniDb())
        {
            db.KiloOlcumleri.AddRange(new KiloOlcumu { Gun = Bugun.AddDays(-8), Kg = 84 }, new KiloOlcumu { Gun = Bugun, Kg = 83 });
            await db.SaveChangesAsync(Ct);
        }

        var birAy = await SayfaAsync(tarayici, "/Kilo");
        Assert.Contains("aria-current=\"true\">1 ay</a>", birAy);
        Assert.Contains("kd-grafik-kilo-veri", birAy);
        Assert.Contains("<caption class=\"visually-hidden\">", birAy);
        Assert.Contains("Son dört hafta", birAy);
        Assert.Contains("haftada -1 kg", birAy);

        var yil = await SayfaAsync(tarayici, "/Kilo?aralik=1y");
        Assert.Contains("aria-current=\"true\">1 yıl</a>", yil);
        Assert.Contains("haftalık ortalama", yil);
        Assert.DoesNotContain("Son dört hafta", yil);
        // An unknown period falls back to a month on the page.
        Assert.Contains("aria-current=\"true\">1 ay</a>", await SayfaAsync(tarayici, "/Kilo?aralik=2a"));
    }

    [Fact]
    public async Task Kilo_EditsDeletesAndKeepsTheTarget()
    {
        var tarayici = await HazirlaAsync();
        await PostAsync(tarayici, "/Kilo?handler=Ekle", new() { ["kg"] = "80" });
        Guid id;
        await using (var db = uygulama.YeniDb())
            id = (await db.KiloOlcumleri.SingleAsync(Ct)).Id;

        var reddedilen = await PostAsync(tarayici, $"/Kilo?handler=Duzenle&id={id}", new() { ["kg"] = "1000" });
        Assert.Contains("value=\"1000\"", await reddedilen.Content.ReadAsStringAsync(Ct));
        await PostAsync(tarayici, $"/Kilo?handler=Duzenle&id={id}", new() { ["kg"] = "79,5", ["gun"] = Bugun.ToString("yyyy-MM-dd") });
        Assert.Equal([79.5m], await KilolarAsync());

        await PostAsync(tarayici, "/Kilo?handler=Hedef", new() { ["hedef"] = "75,5" });
        Assert.Contains("Kesik çizgi hedef: 75,5 kg.", await SayfaAsync(tarayici, "/Kilo"));
        await PostAsync(tarayici, "/Kilo?handler=Hedef", new() { ["hedef"] = "" });
        Assert.DoesNotContain("Kesik çizgi hedef", await SayfaAsync(tarayici, "/Kilo"));

        await PostAsync(tarayici, $"/Kilo?handler=Sil&id={id}", new());
        Assert.Empty(await KilolarAsync());
        // The button pressed twice.
        Assert.Equal(HttpStatusCode.Redirect, (await PostAsync(tarayici, $"/Kilo?handler=Sil&id={id}", new())).StatusCode);
    }

    [Fact]
    public async Task TheMeasureSection_IsUnderTheHabits_AndTakesTodaysWeight()
    {
        var tarayici = await HazirlaAsync();
        var bos = await SayfaAsync(tarayici, "/Aliskanliklar");
        Assert.Contains("id=\"olcum\"", bos);
        Assert.Contains("Henüz ölçüm yok.", bos);
        Assert.DoesNotContain("id=\"olcum\"", await SayfaAsync(tarayici, "/Aliskanliklar?arsiv=true"));

        var yanlis = await PostAsync(tarayici, "/Aliskanliklar?handler=Kilo", new() { ["kg"] = "abc" });
        var sayfa = await SayfaAsync(tarayici, yanlis.Headers.Location!.ToString());
        Assert.Contains("Kilo bir sayı olmalı", sayfa);
        Assert.Contains("value=\"abc\"", sayfa);

        var dogru = await PostAsync(tarayici, "/Aliskanliklar?handler=Kilo", new() { ["kg"] = "82,5" });
        Assert.Contains("Son: 82,5 kg", await SayfaAsync(tarayici, dogru.Headers.Location!.ToString()));
        Assert.Equal([82.5m], await KilolarAsync());
    }

    [Theory]
    [InlineData("/Kilo")]
    [InlineData("/Spor/Hareketler")]
    public async Task TheMeasureScreens_LightTheHabitsTab_AndAreTheOwnersOnly(string yol)
    {
        var tarayici = await HazirlaAsync();
        var sayfa = await SayfaAsync(tarayici, yol);
        Assert.Matches("<a class=\"kd-sekme[^>]*aria-current=\"page\"[^>]*href=\"/Aliskanliklar\"", sayfa);

        var asistan = await WebOturumu.GirisliAsync(uygulama, UygulamaFabrikasi.AsistanEposta, Ct);
        var yanit = await asistan.GetAsync(yol, Ct);
        Assert.Equal(HttpStatusCode.Redirect, yanit.StatusCode);
        Assert.Contains("/Hesap/Erisim", yanit.Headers.Location!.ToString());
    }

    [Fact]
    public async Task Exercises_AreAddedOnlyFromTheSampleButton_AndAddedChangedArchivedAndDeletedByForms()
    {
        var tarayici = await HazirlaAsync();
        var bos = await SayfaAsync(tarayici, "/Spor/Hareketler");
        Assert.Contains("Henüz hareket yok.", bos);
        await using (var db = uygulama.YeniDb())
            Assert.False(await db.Hareketler.AnyAsync(Ct));

        await PostAsync(tarayici, "/Spor/Hareketler?handler=Ornekler", new());
        Assert.Contains("Bench press", await SayfaAsync(tarayici, "/Spor/Hareketler"));

        var ayni = await PostAsync(tarayici, "/Spor/Hareketler?handler=Ekle",
            new() { ["Ad"] = "bench press", ["KasGrubu"] = "Gogus", ["Tur"] = "Agirlik", ["Adim"] = "2,5" });
        var ayniSayfa = WebUtility.HtmlDecode(await ayni.Content.ReadAsStringAsync(Ct));
        Assert.Contains("“Bench press” adında bir hareket zaten var.", ayniSayfa);
        Assert.Contains("value=\"bench press\"", ayniSayfa);

        await PostAsync(tarayici, "/Spor/Hareketler?handler=Ekle",
            new() { ["Ad"] = "Dips", ["KasGrubu"] = "Triceps", ["Tur"] = "VucutAgirligi", ["Adim"] = "1,25", ["Not"] = "paralel bar" });
        Guid id;
        await using (var db = uygulama.YeniDb())
        {
            var dips = await db.Hareketler.SingleAsync(h => h.Ad == "Dips", Ct);
            Assert.Equal((HareketTuru.VucutAgirligi, 1.25m, "paralel bar"), (dips.Tur, dips.ArtisAdimi, dips.Not));
            id = dips.Id;
        }

        await PostAsync(tarayici, $"/Spor/Hareketler?handler=Duzenle&id={id}",
            new() { ["Ad"] = "Dips (ağırlıklı)", ["KasGrubu"] = "Triceps", ["Tur"] = "VucutAgirligi", ["Adim"] = "5" });
        await PostAsync(tarayici, $"/Spor/Hareketler?handler=Arsiv&id={id}", new());
        await using (var db = uygulama.YeniDb())
        {
            var dips = await db.Hareketler.SingleAsync(h => h.Id == id, Ct);
            Assert.Equal(("Dips (ağırlıklı)", true, 5m), (dips.Ad, dips.Arsivlendi, dips.ArtisAdimi));
        }

        await PostAsync(tarayici, $"/Spor/Hareketler?handler=Sil&id={id}", new());
        await using (var db = uygulama.YeniDb())
            Assert.False(await db.Hareketler.AnyAsync(h => h.Id == id, Ct));
    }

    [Fact]
    public async Task ANewReminderCanBeOpenedFilledIn()
    {
        var tarayici = await HazirlaAsync();

        var sayfa = await SayfaAsync(tarayici, "/Hatirlaticilar/Duzenle?baslik=Tart%C4%B1l&tekrar=Haftalik");

        Assert.Contains("value=\"Tartıl\"", sayfa);
        Assert.Matches("<option value=\"Haftalik\" selected=\"selected\">", sayfa);
    }
}
