using System.Net;
using System.Text.RegularExpressions;
using Kafamdakiler.Spor;
using Microsoft.EntityFrameworkCore;

namespace Kafamdakiler.Tests;

// The workout screens: every step is a plain form post (no JavaScript), a refused form keeps what was typed, and the Asistan is
// stopped at the door.
public sealed partial class SporSayfalariTests(UygulamaFabrikasi uygulama) : IClassFixture<UygulamaFabrikasi>
{
    private static CancellationToken Ct => TestContext.Current.CancellationToken;

    private static DateOnly Bugun => AntrenmanIslemleri.Bugun(TimeProvider.System);

    [GeneratedRegex("name=\"__RequestVerificationToken\"[^>]*value=\"([^\"]+)\"")]
    private static partial Regex TokenDeseni();

    private HttpClient _tarayici = null!;

    private async Task HazirlaAsync()
    {
        await using var db = uygulama.YeniDb();
        await db.Antrenmanlar.ExecuteDeleteAsync(Ct);
        await db.AntrenmanGunleri.ExecuteDeleteAsync(Ct);
        await db.Hareketler.ExecuteDeleteAsync(Ct);
        _tarayici = await WebOturumu.GirisliAsync(uygulama, UygulamaFabrikasi.SahipEposta, Ct);
    }

    private async Task<string> SayfaAsync(string yol)
    {
        var yanit = await _tarayici.GetAsync(yol, Ct);
        Assert.True(yanit.StatusCode == HttpStatusCode.OK, $"{yol}: {(int)yanit.StatusCode}");
        return await WebOturumu.MetinAsync(yanit, Ct);
    }

    private async Task<HttpResponseMessage> PostAsync(string yol, Dictionary<string, string>? alanlar = null)
    {
        alanlar ??= [];
        var sayfa = await _tarayici.GetStringAsync("/Kilo", Ct);
        alanlar["__RequestVerificationToken"] = TokenDeseni().Match(sayfa).Groups[1].Value;
        return await _tarayici.PostAsync(yol, new FormUrlEncodedContent(alanlar), Ct);
    }

    // A write that succeeds redirects; this follows it and returns the page.
    private async Task<(string Adres, string Sayfa)> YazAsync(string yol, Dictionary<string, string>? alanlar = null)
    {
        var yanit = await PostAsync(yol, alanlar);
        Assert.True(yanit.StatusCode == HttpStatusCode.Redirect, $"{yol}: {(int)yanit.StatusCode} {await WebOturumu.MetinAsync(yanit, Ct)}");
        var adres = yanit.Headers.Location!.ToString();
        return (adres, await SayfaAsync(adres));
    }

    // The same page again with the sentence: nothing was written.
    private async Task<string> RedAsync(string yol, Dictionary<string, string> alanlar)
    {
        var yanit = await PostAsync(yol, alanlar);
        Assert.Equal(HttpStatusCode.OK, yanit.StatusCode);
        return await WebOturumu.MetinAsync(yanit, Ct);
    }

    private async Task<List<AntrenmanSeti>> SetlerAsync()
    {
        await using var db = uygulama.YeniDb();
        return await db.AntrenmanSetleri.OrderByDescending(s => s.Isinma).ThenBy(s => s.Sira).ToListAsync(Ct);
    }

    private async Task<Guid> TekIdAsync<T>(Func<Data.AppDbContext, IQueryable<T>> sorgu)
    {
        await using var db = uygulama.YeniDb();
        return (Guid)(object)(await sorgu(db).SingleAsync(Ct))!;
    }

    private async Task<(Guid Hareket, Guid Gun)> HareketVeGunAsync()
    {
        await YazAsync("/Spor/Hareketler?handler=Ekle", new() { ["form.Ad"] = "Bench press", ["form.KasGrubu"] = "Gogus", ["form.Adim"] = "2,5" });
        var hareket = await TekIdAsync(db => db.Hareketler.Select(h => h.Id));
        var (adres, _) = await YazAsync("/Spor/Gunler?handler=Ekle", new() { ["ad"] = "İtiş" });
        var gun = await TekIdAsync(db => db.AntrenmanGunleri.Select(g => g.Id));
        Assert.EndsWith(gun.ToString(), adres);
        var (_, sayfa) = await YazAsync(adres, new()
        {
            ["ad"] = "İtiş", ["islem"] = "ekle", ["yeni.HareketId"] = hareket.ToString(),
            ["yeni.Set"] = "3", ["yeni.Alt"] = "8", ["yeni.Ust"] = "10", ["yeni.Isinma"] = "0",
        });
        Assert.Contains("Hareket eklendi", sayfa);
        return (hareket, gun);
    }

    [Fact]
    public async Task ARefusedStep_LeavesItsFieldInSight()
    {
        await HazirlaAsync();
        Assert.DoesNotContain("kd-ayrinti\" open", await SayfaAsync("/Spor/Hareketler"));

        var sayfa = await RedAsync("/Spor/Hareketler?handler=Ekle",
            new() { ["form.Ad"] = "Bench press", ["form.KasGrubu"] = "Gogus", ["form.Adim"] = "25" });

        Assert.Contains("0,5 ile 20", sayfa);
        Assert.Contains("kd-ayrinti\" open", sayfa);
    }

    [Fact]
    public async Task AWorkout_FromTheDayToTheHistory_WithoutJavaScript()
    {
        await HazirlaAsync();
        Assert.Contains("Henüz antrenman günü yok.", await SayfaAsync("/Spor"));
        var (hareket, gun) = await HareketVeGunAsync();

        var bos = await SayfaAsync("/Spor");
        Assert.Contains("Sıradaki gün", bos);
        Assert.Contains("Bench press 3 × 8-10", bos);
        Assert.Contains("İtiş başlat", await SayfaAsync("/Aliskanliklar"));

        var (adres, antrenman) = await YazAsync("/Spor?handler=Baslat", new() { ["gunId"] = gun.ToString() });
        Assert.Contains("Antrenmanı bitir", antrenman);
        var id = Guid.Parse(adres.Split('/')[^1]);
        var setler = await SetlerAsync();
        string SetYolu(int i) => $"/Spor/Antrenman/{id}?handler=Set&setId={setler[i].Id}";

        // A refused set keeps what was typed and confirms nothing.
        var red = await RedAsync(SetYolu(0), new() { ["kg"] = "altmış", ["tekrar"] = "9", ["islem"] = "onayla" });
        Assert.Contains("Kilo bir sayı olmalı (ör. 82,5).", red);
        Assert.Contains("value=\"altmış\"", red);
        Assert.Contains("Kiloyu yaz.", await RedAsync(SetYolu(0), new() { ["kg"] = "", ["tekrar"] = "9", ["islem"] = "onayla" }));
        Assert.All(await SetlerAsync(), s => Assert.Null(s.OnayAni));

        // A comma decimal; the address points at the next set, and the weight went on to it.
        var (sonrasi, sayfa) = await YazAsync(SetYolu(0), new() { ["kg"] = "62,5", ["tekrar"] = "10", ["islem"] = "onayla" });
        Assert.EndsWith($"#s-{setler[1].Id}", sonrasi);
        Assert.Contains("62,5 kg × 10", sayfa);
        Assert.Equal([62.5m, 62.5m, 62.5m], (await SetlerAsync()).Select(s => s.Kilo!.Value));
        // Taken back and confirmed again.
        await YazAsync(SetYolu(0), new() { ["islem"] = "geri" });
        Assert.All(await SetlerAsync(), s => Assert.Null(s.OnayAni));
        await YazAsync(SetYolu(0), new() { ["kg"] = "62,5", ["tekrar"] = "10", ["islem"] = "onayla" });
        await YazAsync(SetYolu(1), new() { ["kg"] = "62,5", ["tekrar"] = "10", ["islem"] = "onayla" });
        Assert.Contains("Antrenmana devam et", await SayfaAsync("/Aliskanliklar"));
        Assert.Contains("Yarım kalan antrenman", await SayfaAsync("/Spor"));
        Assert.DoesNotContain("62,5 kg × 10", await SayfaAsync($"/Spor/Hareket/{hareket}"));

        // Finishing says what will be left out and writes only after that.
        var soru = await RedAsync($"/Spor/Antrenman/{id}?handler=Bitir", []);
        Assert.Contains("1 set onaylanmadı.", soru);
        Assert.Contains("Yine de bitir", soru);
        var (_, bitti) = await YazAsync($"/Spor/Antrenman/{id}?handler=Bitir", new() { ["onay"] = "true" });
        Assert.Contains("Antrenman bitti; 1 onaylanmamış set kaydedilmedi", bitti);
        Assert.Contains("2 set · 1.250 kg", bitti);
        Assert.Equal(2, (await SetlerAsync()).Count);

        var spor = await SayfaAsync("/Spor?aralik=1y");
        Assert.Contains("aylık", spor);
        Assert.Contains("1.250 kg", spor);
        Assert.Contains("haftada ortalama", spor);
        var hareketSayfasi = await SayfaAsync($"/Spor/Hareket/{hareket}");
        Assert.Contains("62,5 kg × 10", hareketSayfasi);
        Assert.Contains("En ağır set", hareketSayfasi);

        // The next workout shows the last time under the exercise.
        var (_, ikinci) = await YazAsync("/Spor?handler=Baslat", new() { ["gunId"] = gun.ToString() });
        Assert.Contains("Geçen sefer (", ikinci);
        Assert.Contains("62,5 kg × 10 · 62,5 kg × 10", ikinci);
    }

    [Fact]
    public async Task TheWorkoutMenu_SkipsAddsAndRemoves_AndTheDayFollowsOnlyWhenAsked()
    {
        await HazirlaAsync();
        var (_, gun) = await HareketVeGunAsync();
        await YazAsync("/Spor/Hareketler?handler=Ekle", new() { ["form.Ad"] = "Plank", ["form.KasGrubu"] = "Karin", ["form.Tur"] = "Sure" });
        var plank = await TekIdAsync(db => db.Hareketler.Where(h => h.Ad == "Plank").Select(h => h.Id));
        var (adres, _) = await YazAsync("/Spor?handler=Baslat", new() { ["gunId"] = gun.ToString() });
        var id = Guid.Parse(adres.Split('/')[^1]);
        var satir = await TekIdAsync(db => db.AntrenmanHareketleri.Select(h => h.Id));
        string Yol(string islem) => $"/Spor/Antrenman/{id}?handler={islem}&satirId={satir}";

        Assert.Contains("Bugün atlandı.", (await YazAsync(Yol("Atla"), new() { ["atlandi"] = "true" })).Sayfa);
        await YazAsync(Yol("Atla"), new() { ["atlandi"] = "false" });
        Assert.Contains("sehpa 3. delik", (await YazAsync(Yol("Not"), new() { ["not"] = "sehpa 3. delik" })).Sayfa);
        await YazAsync(Yol("SetEkle"), new() { ["isinma"] = "true" });
        Assert.Equal(4, (await SetlerAsync()).Count);

        var (_, ekli) = await YazAsync($"/Spor/Antrenman/{id}?handler=HareketEkle", new() { ["hareketId"] = plank.ToString() });
        Assert.Contains("saniye", ekli);
        var plankSeti = (await SetlerAsync()).First(s => s.Tekrar is null && s.Kilo is null && !s.Isinma);
        await using (var db = uygulama.YeniDb())
        {
            plankSeti = await db.AntrenmanSetleri
                .FirstAsync(s => db.AntrenmanHareketleri.Any(h => h.Id == s.AntrenmanHareketiId && h.HareketId == plank), Ct);
        }

        await YazAsync($"/Spor/Antrenman/{id}?handler=Set&setId={plankSeti.Id}", new() { ["saniye"] = "45", ["islem"] = "onayla" });

        var soru = await RedAsync($"/Spor/Antrenman/{id}?handler=Bitir", []);
        Assert.Contains("Günü de güncelle", soru);
        await YazAsync($"/Spor/Antrenman/{id}?handler=Bitir", new() { ["onay"] = "true", ["gunuGuncelle"] = "true" });

        var gunSayfasi = await SayfaAsync($"/Spor/Gun/{gun}");
        Assert.Contains("aria-label=\"Plank\"", gunSayfasi);
        Assert.Contains("aria-label=\"Bench press\"", gunSayfasi);
        // A used day can be archived, not deleted.
        Assert.DoesNotContain("Günü sil", gunSayfasi);
    }

    [Fact]
    public async Task TheDayForm_KeepsWhatWasTyped_WhenRefused()
    {
        await HazirlaAsync();
        var (hareket, gun) = await HareketVeGunAsync();
        Guid satir;
        await using (var db = uygulama.YeniDb())
            satir = (await db.GunHareketleri.SingleAsync(Ct)).Id;
        Dictionary<string, string> Form(string set) => new()
        {
            ["ad"] = "İtiş", ["islem"] = "kaydet", ["satirlar[0].Id"] = satir.ToString(), ["satirlar[0].HareketId"] = hareket.ToString(),
            ["satirlar[0].Set"] = set, ["satirlar[0].Alt"] = "8", ["satirlar[0].Ust"] = "10", ["satirlar[0].Isinma"] = "",
        };

        var cok = await RedAsync($"/Spor/Gun/{gun}", Form("25"));
        Assert.Contains("set sayısı 1 ile 20 arasında olmalı.", cok);
        Assert.Contains("value=\"25\"", cok);
        Assert.Contains("sayıları tam sayı olarak yaz.", await RedAsync($"/Spor/Gun/{gun}", Form("üç")));

        await YazAsync($"/Spor/Gun/{gun}", Form("5"));
        await using var son = uygulama.YeniDb();
        Assert.Equal(5, (await son.GunHareketleri.SingleAsync(Ct)).SetSayisi);
    }

    [Fact]
    public async Task APastWorkout_IsEntered_AndItsTimesCorrected()
    {
        await HazirlaAsync();
        var (_, gun) = await HareketVeGunAsync();
        var dun = Bugun.AddDays(-1).ToString("yyyy-MM-dd");

        var (adres, _) = await YazAsync("/Spor?handler=Baslat", new() { ["gunId"] = gun.ToString(), ["gun"] = dun });
        var id = Guid.Parse(adres.Split('/')[^1]);
        var set = (await SetlerAsync())[0];
        await YazAsync($"/Spor/Antrenman/{id}?handler=Set&setId={set.Id}", new() { ["kg"] = "40", ["tekrar"] = "8", ["islem"] = "onayla" });
        await YazAsync($"/Spor/Antrenman/{id}?handler=Bitir", new() { ["onay"] = "true" });
        var (_, sayfa) = await YazAsync($"/Spor/Antrenman/{id}?handler=Duzenle",
            new() { ["gun"] = dun, ["basla"] = "23:30", ["bitis"] = "00:20", ["not"] = "gece" });

        // Past midnight is still the same day of the app.
        Assert.Contains("23:30–00:20 · 50 dk", sayfa);
        Assert.Contains("gece", sayfa);
        // A finished workout's set is corrected in place.
        await YazAsync($"/Spor/Antrenman/{id}?handler=Set&setId={set.Id}", new() { ["kg"] = "42,5", ["tekrar"] = "8", ["islem"] = "kaydet" });
        Assert.Equal(42.5m, Assert.Single(await SetlerAsync()).Kilo);

        var silindi = await YazAsync($"/Spor/Antrenman/{id}?handler=Sil");
        Assert.Contains("Antrenman silindi", silindi.Sayfa);
        Assert.Contains("Henüz biten antrenman yok.", silindi.Sayfa);
    }

    [Fact]
    public async Task AWorkoutAcrossTheTurnOfTheDay_IsEdited_AndASecondPressOnDeleteIsNoError()
    {
        await HazirlaAsync();
        var (_, gun) = await HareketVeGunAsync();
        var dun = Bugun.AddDays(-2).ToString("yyyy-MM-dd");
        var (adres, _) = await YazAsync("/Spor?handler=Baslat", new() { ["gunId"] = gun.ToString(), ["gun"] = dun });
        var id = Guid.Parse(adres.Split('/')[^1]);
        var setler = await SetlerAsync();

        await YazAsync($"/Spor/Antrenman/{id}?handler=Set&setId={setler[2].Id}", new() { ["islem"] = "sil" });
        await YazAsync($"/Spor/Antrenman/{id}?handler=Set&setId={setler[2].Id}", new() { ["islem"] = "sil" });
        Assert.Equal(2, (await SetlerAsync()).Count);

        await YazAsync($"/Spor/Antrenman/{id}?handler=Set&setId={setler[0].Id}", new() { ["kg"] = "40", ["tekrar"] = "8", ["islem"] = "onayla" });
        await YazAsync($"/Spor/Antrenman/{id}?handler=Bitir", new() { ["onay"] = "true" });
        var (_, sayfa) = await YazAsync($"/Spor/Antrenman/{id}?handler=Duzenle",
            new() { ["gun"] = dun, ["basla"] = "04:40", ["bitis"] = "05:35", ["not"] = "erken" });

        Assert.Contains("04:40–05:35 · 55 dk", sayfa);
        Assert.Contains("erken", sayfa);

        await YazAsync($"/Spor/Antrenman/{id}?handler=Sil");
        Assert.Contains("Henüz biten antrenman yok.", (await YazAsync($"/Spor/Antrenman/{id}?handler=Sil")).Sayfa);
    }

    [Theory]
    [InlineData("/Spor")]
    [InlineData("/Spor/Gunler")]
    [InlineData("/Spor/Hareketler")]
    public async Task TheAsistan_IsRefusedAtTheDoor(string yol)
    {
        var asistan = await WebOturumu.GirisliAsync(uygulama, UygulamaFabrikasi.AsistanEposta, Ct);

        var yanit = await asistan.GetAsync(yol, Ct);

        Assert.NotEqual(HttpStatusCode.OK, yanit.StatusCode);
    }
}
