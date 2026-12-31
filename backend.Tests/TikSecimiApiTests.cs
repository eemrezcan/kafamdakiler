using System.Net;
using System.Text.Json;
using Kafamdakiler.Bildirimler;
using Kafamdakiler.Hatirlaticilar;
using Kafamdakiler.Yapilacaklar;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.AspNetCore.TestHost;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;

namespace Kafamdakiler.Tests;

// "Tamamen mi, bugünlük mü?" (K-0046/m03) through the whole app with a fake brain: "bugünlük" closes the day's work and leaves the task
// open, quiets today's reminders, can be taken back, and writes once however often it is sent; and taking a task off today (K-0046/m05).
public sealed class TikSecimiApiTests(UygulamaFabrikasi uygulama) : GunTestTabani(uygulama), IClassFixture<UygulamaFabrikasi>
{
    // Due today, so the day lists it until something of the day says otherwise.
    private const string Gorevler =
        """[{"kimlik": "uye-girisi", "baslik": "Üye girişi", "durum": "aktif", "proje": "kitap-kulubu", "yol": "projects/kitap-kulubu/gorevler/uye-girisi.md", "gizli": false, "bitis": "2026-11-09", "bekleyen": []}]""";

    private const string Yol = $"/api/gun/{BugunMetni}/yaptim";

    private async Task<(WebApplicationFactory<Program> Fabrika, string Sahip)> HazirlaAsync()
    {
        await GunTemizleAsync();
        await using (var db = YeniDb())
            await db.UserClaims.Where(c => c.ClaimType == "izin").ExecuteDeleteAsync(Ct);
        Beyin.Cikti("[]");
        Beyin.Cikti("proje liste", """[{"kimlik": "kitap-kulubu", "baslik": "Kitap Kulübü", "yol": "projects/kitap-kulubu/index.md"}]""");
        Beyin.Cikti("gorev liste", Gorevler);
        Beyin.Cikti("gorev bitir", """{"yol": "projects/kitap-kulubu/gorevler/uye-girisi.md", "kimlik": "uye-girisi", "degisen": ["durum"]}""");
        var fabrika = GunFabrikasi();
        return (fabrika, await GirisAsync(UygulamaFabrikasi.SahipEposta, fabrika));
    }

    private Task<HttpResponseMessage> TikAsync(
        WebApplicationFactory<Program> fabrika, string? token, string kimlik, string? secim = "bugunluk", bool geri = false, string? anahtar = null) =>
        AnahtarliGonderAsync(HttpMethod.Post, Yol, token, fabrika, new { kimlik, secim, geri }, anahtar ?? Anahtar());

    private async Task<JsonElement> TamamAsync(Task<HttpResponseMessage> istek)
    {
        var yanit = await istek;
        Assert.True(yanit.StatusCode == HttpStatusCode.OK, await yanit.Content.ReadAsStringAsync(Ct));
        return await OkuAsync(yanit);
    }

    private async Task<List<(string Kimlik, string Durum)>> GunAsync(WebApplicationFactory<Program> fabrika, string token, string tarih = BugunMetni)
    {
        var yanit = await TamamAsync(GonderAsync(HttpMethod.Get, $"/api/gun/{tarih}", token, fabrika));
        return yanit.GetProperty("ogeler").EnumerateArray().Select(o => (o.GetProperty("kimlik").GetString()!, o.GetProperty("durum").GetString()!)).ToList();
    }

    private async Task<List<Yapilacak>> YapilacaklarAsync()
    {
        await using var db = YeniDb();
        return await db.Yapilacaklar.AsNoTracking().OrderBy(y => y.CreatedAt).ToListAsync(Ct);
    }

    private async Task<int> OlaySayisiAsync()
    {
        await using var db = YeniDb();
        return await db.HatirlaticiOlaylari.CountAsync(Ct);
    }

    private static DateTimeOffset An(int gun, int saat, int dakika = 0) => IstAn(2026, 11, gun, saat, dakika).ToUniversalTime();

    [Fact]
    public async Task Bugunluk_OnATaskRow_ClosesOnlyToday_AndCanBeTakenBack()
    {
        var (fabrika, sahip) = await HazirlaAsync();
        Assert.Contains(("g:uye-girisi", "acik"), await GunAsync(fabrika, sahip));

        var yanit = await TamamAsync(TikAsync(fabrika, sahip, "g:uye-girisi"));

        var yapilacak = Assert.Single(await YapilacaklarAsync());
        Assert.Equal((YapilacakDurumu.Yapildi, "uye-girisi", "Üye girişi"), (yapilacak.Durum, yapilacak.GorevKimligi, yapilacak.Baslik));
        Assert.Equal($"m:{yapilacak.Id}", yanit.GetProperty("oge").GetProperty("kimlik").GetString());
        Assert.Equal(0, BeyinCagrisi("gorev", "bitir"));
        Assert.DoesNotContain(await GunAsync(fabrika, sahip), o => o.Kimlik == "g:uye-girisi" || o.Durum == "acik");
        // The next day the task is due again.
        var yarin = GunFabrikasi(an: IstAn(2026, 11, 10, 7));
        Assert.Contains(("g:uye-girisi", "acik"), await GunAsync(yarin, await GirisAsync(UygulamaFabrikasi.SahipEposta, yarin), "2026-11-10"));

        // Back again: the to-do the tick made goes, and the task's own row is on the day.
        await TamamAsync(TikAsync(fabrika, sahip, $"m:{yapilacak.Id}", secim: null, geri: true));
        Assert.Empty(await YapilacaklarAsync());
        Assert.Contains(("g:uye-girisi", "acik"), await GunAsync(fabrika, sahip));
    }

    [Fact]
    public async Task Bugunluk_OnATaskToDo_QuietsTodaysReminders_AndTakingItBackPutsThemWhereTheyWere()
    {
        var (fabrika, sahip) = await HazirlaAsync();
        var y = await YapilacakEkleAsync("Formu yaz", gorev: "uye-girisi");
        var tek = await HatirlaticiEkleAsync("Bu akşam", BugunGunu, new TimeOnly(18, 0), gorev: "uye-girisi");
        var tekrarli = await HatirlaticiEkleAsync("Her gün", BugunGunu, new TimeOnly(21, 0), Tekrar.Gunluk, maddeId: y.Id.ToString(), maddeTarihi: BugunGunu);
        var ileride = await HatirlaticiEkleAsync("Haftaya", BugunGunu.AddDays(7), new TimeOnly(10, 0), gorev: "uye-girisi");

        await TamamAsync(TikAsync(fabrika, sahip, $"m:{y.Id}"));

        Assert.Equal(YapilacakDurumu.Yapildi, (await YapilacakOkuAsync(y.Id)).Durum);
        Assert.Equal(0, BeyinCagrisi("gorev", "bitir"));
        var (t, r, i) = (await HatirlaticiOkuAsync(tek.Id), await HatirlaticiOkuAsync(tekrarli.Id), await HatirlaticiOkuAsync(ileride.Id));
        Assert.Equal((HatirlaticiDurumu.Acik, An(10, 18)), (t.Durum, t.EtkinAn));
        Assert.Equal((HatirlaticiDurumu.Acik, An(10, 21)), (r.Durum, r.EtkinAn));
        Assert.Equal(ileride.EtkinAn, i.EtkinAn);
        Assert.Equal(1, await OlaySayisiAsync());

        await TamamAsync(TikAsync(fabrika, sahip, $"m:{y.Id}", secim: null, geri: true));

        var geri = await YapilacakOkuAsync(y.Id);
        Assert.Equal((YapilacakDurumu.Acik, (string?)null), (geri.Durum, geri.GunlukKapanis));
        Assert.Equal((tek.EtkinAn, tekrarli.EtkinAn), ((await HatirlaticiOkuAsync(tek.Id)).EtkinAn, (await HatirlaticiOkuAsync(tekrarli.Id)).EtkinAn));
        Assert.Equal(0, await OlaySayisiAsync());
    }

    [Fact]
    public async Task Bugunluk_OnAOneOffTaskReminder_KeepsItForTomorrow_AndOnTheOthersIsAPlainTick()
    {
        var (fabrika, sahip) = await HazirlaAsync();
        var bagli = await HatirlaticiEkleAsync("Formu gönder", BugunGunu, new TimeOnly(16, 0), gorev: "uye-girisi");
        var bagsiz = await HatirlaticiEkleAsync("Eczane", BugunGunu, new TimeOnly(17, 0));
        var isi = await YapilacakEkleAsync("Bağsız iş");

        await TamamAsync(TikAsync(fabrika, sahip, $"h:{bagli.Id}"));

        var h = await HatirlaticiOkuAsync(bagli.Id);
        Assert.Equal((HatirlaticiDurumu.Acik, An(10, 16)), (h.Durum, h.EtkinAn));
        var kapanan = Assert.Single(await YapilacaklarAsync(), x => x.GorevKimligi == "uye-girisi");
        Assert.Equal((YapilacakDurumu.Yapildi, "Formu gönder"), (kapanan.Durum, kapanan.Baslik));

        // Nothing hangs on a task here: the choice changes nothing.
        await TamamAsync(TikAsync(fabrika, sahip, $"h:{bagsiz.Id}"));
        await TamamAsync(TikAsync(fabrika, sahip, $"m:{isi.Id}"));
        Assert.Equal(HatirlaticiDurumu.Tamam, (await HatirlaticiOkuAsync(bagsiz.Id)).Durum);
        var duz = await YapilacakOkuAsync(isi.Id);
        Assert.Equal((YapilacakDurumu.Yapildi, (string?)null), (duz.Durum, duz.GunlukKapanis));
        Assert.Equal(0, BeyinCagrisi("gorev", "bitir"));

        await TamamAsync(TikAsync(fabrika, sahip, $"m:{kapanan.Id}", secim: null, geri: true));
        Assert.Equal(bagli.EtkinAn, (await HatirlaticiOkuAsync(bagli.Id)).EtkinAn);
        Assert.DoesNotContain(await YapilacaklarAsync(), x => x.GorevKimligi == "uye-girisi");
    }

    [Fact]
    public async Task Bugunluk_AReminderSetAfterTheDayWasClosed_IsQuietedByItsOwnTick()
    {
        var (fabrika, sahip) = await HazirlaAsync();
        await TamamAsync(TikAsync(fabrika, sahip, "g:uye-girisi"));
        var sonradan = await HatirlaticiEkleAsync("Sonradan", BugunGunu, new TimeOnly(19, 0), gorev: "uye-girisi");

        await TamamAsync(TikAsync(fabrika, sahip, $"h:{sonradan.Id}"));

        Assert.Equal(An(10, 19), (await HatirlaticiOkuAsync(sonradan.Id)).EtkinAn);
        var yapilacak = Assert.Single(await YapilacaklarAsync());
        await TamamAsync(TikAsync(fabrika, sahip, $"m:{yapilacak.Id}", secim: null, geri: true));
        Assert.Equal(sonradan.EtkinAn, (await HatirlaticiOkuAsync(sonradan.Id)).EtkinAn);
    }

    // Closed for today and taken on again: a later tick closes the new to-do, also when it is reached through a reminder of the task.
    [Fact]
    public async Task Bugunluk_AfterTheTaskWasTakenOnAgain_ClosesTheNewToDo()
    {
        var (fabrika, sahip) = await HazirlaAsync();
        await TamamAsync(TikAsync(fabrika, sahip, "g:uye-girisi"));
        await TamamAsync(AnahtarliGonderAsync(HttpMethod.Post, $"/api/gun/{BugunMetni}/bugune-cek", sahip, fabrika, new { gorevKimligi = "uye-girisi" }, Anahtar()));
        var h = await HatirlaticiEkleAsync("Formu gönder", BugunGunu, new TimeOnly(16, 0), gorev: "uye-girisi");

        await TamamAsync(TikAsync(fabrika, sahip, $"h:{h.Id}"));

        var yapilacaklar = await YapilacaklarAsync();
        Assert.Equal(2, yapilacaklar.Count);
        Assert.All(yapilacaklar, y => Assert.Equal(YapilacakDurumu.Yapildi, y.Durum));
    }

    [Theory]
    [InlineData("tamamen")]
    [InlineData(null)]
    public async Task Tamamen_OrNoChoice_FinishesTheTaskInTheBrain(string? secim)
    {
        var (fabrika, sahip) = await HazirlaAsync();

        await TamamAsync(TikAsync(fabrika, sahip, "g:uye-girisi", secim));

        Assert.Equal(1, BeyinCagrisi("gorev", "bitir"));
        await using var db = YeniDb();
        Assert.All(await db.Yapilacaklar.ToListAsync(Ct), y => Assert.Null(y.GunlukKapanis));
    }

    [Fact]
    public async Task AChoiceThatIsNeither_IsRefused()
    {
        var (fabrika, sahip) = await HazirlaAsync();

        Assert.Equal(HttpStatusCode.BadRequest, (await TikAsync(fabrika, sahip, "g:uye-girisi", "yarimlik")).StatusCode);
        Assert.Empty(await YapilacaklarAsync());
    }

    [Fact]
    public async Task Bugunluk_SentAgain_WritesOnce()
    {
        var (fabrika, sahip) = await HazirlaAsync();
        await HatirlaticiEkleAsync("Her gün", BugunGunu, new TimeOnly(21, 0), Tekrar.Gunluk, gorev: "uye-girisi");
        var anahtar = Anahtar();

        var ilk = await TamamAsync(TikAsync(fabrika, sahip, "g:uye-girisi", anahtar: anahtar));
        var ayniAnahtar = await TamamAsync(TikAsync(fabrika, sahip, "g:uye-girisi", anahtar: anahtar));
        var yeniAnahtar = await TamamAsync(TikAsync(fabrika, sahip, "g:uye-girisi"));

        var yapilacak = Assert.Single(await YapilacaklarAsync());
        Assert.All([ilk, ayniAnahtar, yeniAnahtar], y => Assert.Equal($"m:{yapilacak.Id}", y.GetProperty("oge").GetProperty("kimlik").GetString()));
        Assert.Equal(1, await OlaySayisiAsync());
    }

    // Two requests at the same moment (a double click without a shared key): on a task row the index holds, on a to-do the row's lock.
    [Theory]
    [InlineData(false)]
    [InlineData(true)]
    public async Task Bugunluk_TwiceAtOnce_WritesOnce(bool yapilacakVar)
    {
        var (fabrika, sahip) = await HazirlaAsync();
        var kimlik = "g:uye-girisi";
        if (yapilacakVar)
            kimlik = $"m:{(await YapilacakEkleAsync("Formu yaz", gorev: "uye-girisi")).Id}";
        await HatirlaticiEkleAsync("Her gün", BugunGunu, new TimeOnly(21, 0), Tekrar.Gunluk, gorev: "uye-girisi");
        // The brain is slow, so both requests are inside before either has written.
        Beyin.Gecikme(0.5);

        string[] anahtarlar = [Anahtar(), Anahtar()];

        var yanitlar = await Task.WhenAll(anahtarlar.Select(a => TikAsync(fabrika, sahip, kimlik, anahtar: a)));

        Assert.All(yanitlar, y => Assert.Equal(HttpStatusCode.OK, y.StatusCode));
        Assert.Single(await YapilacaklarAsync());
        Assert.Equal(1, await OlaySayisiAsync());
        // Both keys kept their answer, the one of the request that lost the race too: sent again, each gets it back.
        for (var i = 0; i < anahtarlar.Length; i++)
            Assert.True(JsonElement.DeepEquals(await OkuAsync(yanitlar[i]), await TamamAsync(TikAsync(fabrika, sahip, kimlik, anahtar: anahtarlar[i]))));
    }

    [Fact]
    public async Task Bugunluk_WhenTheBrainDoesNotAnswer_ClosesWhatItCan_AndWritesNothingForATaskRow()
    {
        var (fabrika, sahip) = await HazirlaAsync();
        var h = await HatirlaticiEkleAsync("Formu gönder", BugunGunu, new TimeOnly(16, 0), gorev: "uye-girisi");
        Beyin.Cikti("gorev liste", "down", 1);
        Beyin.Cikti("proje liste", "down", 1);

        // A task row has no title of its own without the brain: an error, and nothing written.
        var satir = await TikAsync(fabrika, sahip, "g:uye-girisi");
        Assert.False(satir.IsSuccessStatusCode);
        Assert.Empty(await YapilacaklarAsync());
        Assert.Equal(h.EtkinAn, (await HatirlaticiOkuAsync(h.Id)).EtkinAn);

        // A reminder and a to-do do: they close for today with no brain at all.
        await TamamAsync(TikAsync(fabrika, sahip, $"h:{h.Id}"));
        var y = await YapilacakEkleAsync("Formu yaz", gorev: "baska-gorev");
        await TamamAsync(TikAsync(fabrika, sahip, $"m:{y.Id}"));
        Assert.All(await YapilacaklarAsync(), x => Assert.Equal(YapilacakDurumu.Yapildi, x.Durum));
        Assert.Equal(0, BeyinCagrisi("gorev", "bitir"));
    }

    [Fact]
    public async Task TheChoice_NeedsThePermissionOfWhatItWrites()
    {
        var (fabrika, sahip) = await HazirlaAsync();
        var y = await YapilacakEkleAsync("Formu yaz", gorev: "uye-girisi");
        var asistan = await GirisAsync(UygulamaFabrikasi.AsistanEposta, fabrika);
        await IzinAsync(sahip, "takvim.oku", fabrika);
        await IzinAsync(sahip, "gorev.yaz", fabrika);
        asistan = await GirisAsync(UygulamaFabrikasi.AsistanEposta, fabrika);

        // "gorev.yaz" alone does not put anything on the day.
        Assert.Equal(HttpStatusCode.Forbidden, (await TikAsync(fabrika, asistan, "g:uye-girisi")).StatusCode);
        // Nor does it with a new task: refused before the brain is asked, so no half of it is written.
        var yeni = await GonderAsync(HttpMethod.Post, "/api/beyin/gorevler", asistan, fabrika, new { baslik = "Yeni", proje = "kitap-kulubu", bugunAl = BugunMetni });
        Assert.Equal(HttpStatusCode.Forbidden, yeni.StatusCode);
        Assert.Equal(0, BeyinCagrisi("gorev", "ekle"));

        await IzinKapatAsync(sahip, "gorev.yaz", fabrika);
        await IzinAsync(sahip, "plan.yaz", fabrika);
        asistan = await GirisAsync(UygulamaFabrikasi.AsistanEposta, fabrika);

        // "plan.yaz" alone does not finish a task, not even through its to-do when that is asked for by name.
        Assert.Equal(HttpStatusCode.Forbidden, (await TikAsync(fabrika, asistan, $"m:{y.Id}", "tamamen")).StatusCode);
        Assert.Equal(HttpStatusCode.Forbidden, (await TikAsync(fabrika, asistan, "g:uye-girisi", "tamamen")).StatusCode);
        Assert.Equal(HttpStatusCode.OK, (await TikAsync(fabrika, asistan, $"m:{y.Id}")).StatusCode);
        Assert.Equal(0, BeyinCagrisi("gorev", "bitir"));
    }

    // The reminders set on the to-do are the person's, not the to-do's: they stay, on the task, and ring at their time.
    [Fact]
    public async Task BugundenCikar_KeepsTheRemindersOfTheToDo_OnTheTask_AndTheyStillRing()
    {
        var (fabrika, sahip) = await HazirlaAsync();
        var y = await YapilacakEkleAsync("Formu yaz", gorev: "uye-girisi");
        var ikisineBagli = await HatirlaticiEkleAsync("İkisine bağlı", BugunGunu, new TimeOnly(16, 0), maddeId: y.Id.ToString(), maddeTarihi: BugunGunu, gorev: "uye-girisi");
        var yalnizIse = await HatirlaticiEkleAsync("Yalnız işe bağlı", BugunGunu, new TimeOnly(16, 0), maddeId: y.Id.ToString(), maddeTarihi: BugunGunu);

        await TamamAsync(GonderAsync(HttpMethod.Post, $"/api/gun/{BugunMetni}/bugunden-cikar", sahip, fabrika, new { gorevKimligi = "uye-girisi" }));

        Assert.Empty(await YapilacaklarAsync());
        foreach (var once in new[] { ikisineBagli, yalnizIse })
        {
            var sonra = await HatirlaticiOkuAsync(once.Id);
            Assert.Equal((null, null, "uye-girisi", HatirlaticiDurumu.Acik, once.EtkinAn), (sonra.MaddeId, sonra.MaddeTarihi, sonra.GorevKimligi, sonra.Durum, sonra.EtkinAn));
        }

        await using (var db = YeniDb())
        {
            var kimlik = await db.Users.Where(u => u.Email == UygulamaFabrikasi.SahipEposta).Select(u => u.Id).SingleAsync(Ct);
            db.BildirimCihazlari.Add(new BildirimCihazi { KullaniciId = kimlik, Token = "telefon-" + Guid.NewGuid().ToString("N") });
            await db.SaveChangesAsync(Ct);
        }

        // Push is on when a key file exists; the fake sender never reads it.
        var anahtar = Path.GetTempFileName();
        var vaktinde = Fabrika(IstAn(2026, 11, 9, 16, 1), google: false, ek: b =>
        {
            b.UseSetting("Firebase:AnahtarDosyasi", anahtar);
            b.ConfigureTestServices(s => s.AddSingleton<IPushGondericisi>(new SahtePushGondericisi()));
        });
        using (var kapsam = vaktinde.Services.CreateScope())
            Assert.Equal(2, await kapsam.ServiceProvider.GetRequiredService<HatirlaticiBildirimci>().TurAsync(Ct));
        File.Delete(anahtar);
    }

    [Fact]
    public async Task BugundenCikar_TakesTheOpenToDosOfTheTaskOffTheDay_AndLeavesTheDoneOnes()
    {
        var (fabrika, sahip) = await HazirlaAsync();
        var acik = await YapilacakEkleAsync("Açık", gorev: "uye-girisi");
        var bitmis = await YapilacakEkleAsync("Bitmiş", gorev: "uye-girisi", durum: YapilacakDurumu.Yapildi);
        var yarin = await YapilacakEkleAsync("Yarın", gun: BugunGunu.AddDays(1), gorev: "uye-girisi");
        var cikarYolu = $"/api/gun/{BugunMetni}/bugunden-cikar";

        var ilk = await TamamAsync(GonderAsync(HttpMethod.Post, cikarYolu, sahip, fabrika, new { gorevKimligi = "uye-girisi" }));
        var ikinci = await TamamAsync(GonderAsync(HttpMethod.Post, cikarYolu, sahip, fabrika, new { gorevKimligi = "uye-girisi" }));

        Assert.Equal((1, 0), (ilk.GetProperty("silinen").GetInt32(), ikinci.GetProperty("silinen").GetInt32()));
        Assert.Equal(new[] { bitmis.Id, yarin.Id }.Order(), (await YapilacaklarAsync()).Select(y => y.Id).Order());
        Assert.Equal(0, BeyinCagrisi("gorev", "bitir"));

        var asistan = await GirisAsync(UygulamaFabrikasi.AsistanEposta, fabrika);
        Assert.Equal(HttpStatusCode.Forbidden, (await GonderAsync(HttpMethod.Post, cikarYolu, asistan, fabrika, new { gorevKimligi = "uye-girisi" })).StatusCode);
        Assert.Equal(HttpStatusCode.BadRequest, (await GonderAsync(HttpMethod.Post, cikarYolu, sahip, fabrika, new { gorevKimligi = "Büyük Harf" })).StatusCode);
    }
}
