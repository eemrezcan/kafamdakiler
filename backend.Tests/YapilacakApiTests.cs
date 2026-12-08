using System.Net;
using System.Text.Json;
using Kafamdakiler.Beyin;
using Kafamdakiler.Hatirlaticilar;
using Kafamdakiler.Yapilacaklar;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Logging.Abstractions;

namespace Kafamdakiler.Tests;

// The to-dos of the app (K-0040/m05, K-0037/m01) through the whole app with a fake brain that answers like the new beyin.py: create, edit,
// delete, validate, the day's weight, "yaptım" (with a task, with a brain error), carry over, leftovers of earlier days, "bugüne çek" and
// the shape of `gorev liste --json` (an object with `gorevler`).
public sealed class YapilacakApiTests(UygulamaFabrikasi uygulama) : GunTestTabani(uygulama), IClassFixture<UygulamaFabrikasi>
{
    private const string Yarin = "2026-11-10";

    // The new shape: an object. `uye-girisi` is two days late on Monday 2026-11-09, `rapor` has no date.
    private const string YeniGorevListesi =
        """{"gorevler": [{"kimlik": "uye-girisi", "baslik": "Üye girişi", "durum": "aktif", "proje": "kitap-kulubu", "alan": null, "yol": "projects/kitap-kulubu/gorevler/uye-girisi.md", "gizli": false, "bitis": "2026-11-07", "tarihi_gelen": true},""" +
        """ {"kimlik": "rapor", "baslik": "Rapor", "durum": "aktif", "proje": null, "alan": "ogrenme", "yol": "ogrenme/gorevler/rapor.md", "gizli": false, "bitis": null}], "bekleyen_sayisi": 0}""";

    private async Task<(WebApplicationFactory<Program> Fabrika, string Sahip)> HazirlaAsync(string? kapasiteSaat = null)
    {
        await GunTemizleAsync();
        await using (var db = YeniDb())
            await db.Yapilacaklar.ExecuteDeleteAsync(Ct);
        Beyin.Cikti("gorev liste", YeniGorevListesi);
        Beyin.Cikti("gorev bitir", """{"kimlik": "uye-girisi", "plan": null}""");
        var fabrika = GunFabrikasi(kapasiteSaat: kapasiteSaat);
        return (fabrika, await GirisAsync(UygulamaFabrikasi.SahipEposta, fabrika));
    }

    private async Task<Yapilacak> EkleAsync(
        string baslik, string gun = BugunMetni, int? tahmin = null, YapilacakDurumu durum = YapilacakDurumu.Acik, string? gorev = null, int sira = 0, TimeOnly? saat = null)
    {
        var y = new Yapilacak
        {
            Baslik = baslik, Gun = DateOnly.Parse(gun), TahminDk = tahmin, TahminKimden = tahmin is null ? null : TahminKimden.Kisi, Durum = durum, GorevKimligi = gorev,
            Sira = sira, Saat = saat,
        };
        await using var db = YeniDb();
        db.Yapilacaklar.Add(y);
        await db.SaveChangesAsync(Ct);
        return y;
    }

    private async Task<Yapilacak> OkuYapilacakAsync(Guid id)
    {
        await using var db = YeniDb();
        return await db.Yapilacaklar.AsNoTracking().SingleAsync(y => y.Id == id, Ct);
    }

    private async Task<JsonElement> GunuAlAsync(WebApplicationFactory<Program> fabrika, string sahip, string gun = BugunMetni)
    {
        var yanit = await GonderAsync(HttpMethod.Get, $"/api/gun/{gun}", sahip, fabrika);
        Assert.Equal(HttpStatusCode.OK, yanit.StatusCode);
        return await OkuAsync(yanit);
    }

    private static JsonElement Satir(JsonElement gun, string kimlik) =>
        gun.GetProperty("ogeler").EnumerateArray().Single(o => o.GetProperty("kimlik").GetString() == kimlik);

    // Create, edit, delete

    [Fact]
    public async Task Ekle_WritesTheRowInTheDatabase_AnswersWithTheListItem_AndTouchesNoBrainCommand()
    {
        var (fabrika, sahip) = await HazirlaAsync();

        var yanit = await GonderAsync(HttpMethod.Post, $"/api/gun/{BugunMetni}/ogeler", sahip, fabrika, new { baslik = "  Rapor yaz ", saat = "09:30", tahminDk = 30, proje = "kitap-kulubu" });

        Assert.Equal(HttpStatusCode.OK, yanit.StatusCode);
        var oge = await OkuAsync(yanit);
        Assert.StartsWith("m:", oge.GetProperty("kimlik").GetString());
        Assert.Equal("plan", oge.GetProperty("tur").GetString());
        Assert.Equal("Rapor yaz", oge.GetProperty("baslik").GetString());
        Assert.Equal("09:30", oge.GetProperty("saat").GetString());
        Assert.Equal(30, oge.GetProperty("tahminDk").GetInt32());
        Assert.Equal("kisi", oge.GetProperty("tahminKimden").GetString());
        Assert.Equal(BugunMetni, oge.GetProperty("tarih").GetString());
        Assert.Equal("acik", oge.GetProperty("durum").GetString());
        Assert.Equal(oge.GetProperty("maddeId").GetString(), oge.GetProperty("kimlik").GetString()![2..]);

        await using var db = YeniDb();
        var satir = await db.Yapilacaklar.AsNoTracking().SingleAsync(Ct);
        Assert.Equal("Rapor yaz", satir.Baslik);
        Assert.Equal(new DateOnly(2026, 11, 9), satir.Gun);
        Assert.Equal(new TimeOnly(9, 30), satir.Saat);
        Assert.Equal(TahminKimden.Kisi, satir.TahminKimden);
        Assert.Equal("kitap-kulubu", satir.Proje);
        Assert.Null(satir.GorevKimligi);
        // The plan is not the brain's: no `gun` command is ever asked for.
        Assert.DoesNotContain(Beyin.Cagrilar().Select(SahteBeyin.Argumanlar), a => a[0] == "gun");
    }

    [Fact]
    public async Task Ekle_TheSecondOneComesAfterTheFirstInTheDaysOrder()
    {
        var (fabrika, sahip) = await HazirlaAsync();

        await GonderAsync(HttpMethod.Post, $"/api/gun/{BugunMetni}/ogeler", sahip, fabrika, new { baslik = "Birinci" });
        await GonderAsync(HttpMethod.Post, $"/api/gun/{BugunMetni}/ogeler", sahip, fabrika, new { baslik = "İkinci" });

        var gun = await GunuAlAsync(fabrika, sahip);
        var basliklar = gun.GetProperty("ogeler").EnumerateArray().Where(o => o.GetProperty("tur").GetString() == "plan").Select(o => o.GetProperty("baslik").GetString()).ToList();
        Assert.Equal(["Birinci", "İkinci"], basliklar);
    }

    [Fact]
    public async Task Ekle_WithAReminder_TiesItToTheNewToDoByItsId()
    {
        var (fabrika, sahip) = await HazirlaAsync();

        var yanit = await GonderAsync(HttpMethod.Post, $"/api/gun/{Yarin}/ogeler", sahip, fabrika, new
        {
            baslik = "Rapor yaz", saat = "09:30", tahminDk = 30, hatirlatici = new { tekrar = "yok", acil = true },
        });

        Assert.Equal(HttpStatusCode.OK, yanit.StatusCode);
        var oge = await OkuAsync(yanit);
        await using var db = YeniDb();
        var h = await db.Hatirlaticilar.AsNoTracking().SingleAsync(Ct);
        Assert.Equal(oge.GetProperty("maddeId").GetString(), h.MaddeId);
        Assert.Equal(new DateOnly(2026, 11, 10), h.Gun);
        Assert.Equal(new TimeOnly(9, 30), h.Saat);
        Assert.True(h.Acil);
        Assert.Equal(h.Id, oge.GetProperty("hatirlatici").GetProperty("id").GetGuid());
    }

    [Theory]
    [InlineData("""{"baslik": ""}""", "baslik")]
    [InlineData("""{"baslik": "   "}""", "baslik")]
    [InlineData("""{"baslik": "x", "tahminDk": 0}""", "tahminDk")]
    [InlineData("""{"baslik": "x", "tahminDk": 721}""", "tahminDk")]
    [InlineData("""{"baslik": "x", "proje": "p-ppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppppp"}""", "proje")]
    [InlineData("""{"baslik": "x", "tahminKimden": "claude"}""", "tahminKimden")]
    [InlineData("""{"baslik": "x", "gorevKimligi": "BÜYÜK harf"}""", "gorevKimligi")]
    [InlineData("""{"baslik": "iki\nsatır"}""", "baslik")]
    public async Task Ekle_RefusesWhatIsWrong_AndWritesNothing(string govde, string alan)
    {
        var (fabrika, sahip) = await HazirlaAsync();

        using var istek = new HttpRequestMessage(HttpMethod.Post, $"/api/gun/{BugunMetni}/ogeler")
        {
            Content = new StringContent(govde, System.Text.Encoding.UTF8, "application/json"),
        };
        istek.Headers.Authorization = new System.Net.Http.Headers.AuthenticationHeaderValue("Bearer", sahip);
        var yanit = await fabrika.CreateClient().SendAsync(istek, Ct);

        Assert.Equal(HttpStatusCode.BadRequest, yanit.StatusCode);
        var hata = await OkuAsync(yanit);
        Assert.Contains(hata.GetProperty("errors").EnumerateObject(), e => string.Equals(e.Name, alan, StringComparison.OrdinalIgnoreCase));
        await using var db = YeniDb();
        Assert.Empty(await db.Yapilacaklar.ToListAsync(Ct));
    }

    [Fact]
    public async Task Ekle_AnEstimateAtTheLimits_IsAccepted_AndTheTitleAtTwoHundred()
    {
        var (fabrika, sahip) = await HazirlaAsync();

        foreach (var (baslik, tahmin) in new[] { (new string('a', 200), 1), ("b", 720) })
        {
            var yanit = await GonderAsync(HttpMethod.Post, $"/api/gun/{BugunMetni}/ogeler", sahip, fabrika, new { baslik, tahminDk = tahmin });
            Assert.Equal(HttpStatusCode.OK, yanit.StatusCode);
        }
    }

    [Fact]
    public async Task Ekle_WithATask_TiesTheToDoToIt_TakesItsProject_AndAnUnknownTaskIs404()
    {
        var (fabrika, sahip) = await HazirlaAsync();

        var iyi = await GonderAsync(HttpMethod.Post, $"/api/gun/{BugunMetni}/ogeler", sahip, fabrika, new { baslik = "Girişi bitir", gorevKimligi = "uye-girisi" });
        var yok = await GonderAsync(HttpMethod.Post, $"/api/gun/{BugunMetni}/ogeler", sahip, fabrika, new { baslik = "Yok", gorevKimligi = "olmayan-gorev" });

        Assert.Equal(HttpStatusCode.OK, iyi.StatusCode);
        var oge = await OkuAsync(iyi);
        Assert.Equal("uye-girisi", oge.GetProperty("gorevKimligi").GetString());
        Assert.Equal("kitap-kulubu", oge.GetProperty("proje").GetString());
        Assert.Equal(HttpStatusCode.NotFound, yok.StatusCode);
        await using var db = YeniDb();
        Assert.Single(await db.Yapilacaklar.ToListAsync(Ct));
    }

    [Fact]
    public async Task Duzenle_ReplacesTheFields_TheEstimateBecomesThePersons_AndANullClearsIt()
    {
        var (fabrika, sahip) = await HazirlaAsync();
        var y = await EkleAsync("Eski", tahmin: 20, saat: new TimeOnly(8, 0));
        await using (var db = YeniDb())
            await db.Yapilacaklar.Where(x => x.Id == y.Id).ExecuteUpdateAsync(s => s.SetProperty(x => x.TahminKimden, TahminKimden.Claude), Ct);

        var yanit = await GonderAsync(HttpMethod.Put, $"/api/gun/{BugunMetni}/ogeler/m:{y.Id}", sahip, fabrika, new { baslik = "Yeni", tahminDk = 45, sureDk = 50 });

        Assert.Equal(HttpStatusCode.OK, yanit.StatusCode);
        var son = await OkuYapilacakAsync(y.Id);
        Assert.Equal("Yeni", son.Baslik);
        Assert.Equal(45, son.TahminDk);
        Assert.Equal(TahminKimden.Kisi, son.TahminKimden);
        Assert.Equal(50, son.GercekSureDk);
        Assert.Null(son.Saat);
    }

    [Fact]
    public async Task Duzenle_ValidatesLikeAdd_AndAnUnknownToDoIs404()
    {
        var (fabrika, sahip) = await HazirlaAsync();
        var y = await EkleAsync("Eski");

        var kotu = await GonderAsync(HttpMethod.Put, $"/api/gun/{BugunMetni}/ogeler/m:{y.Id}", sahip, fabrika, new { baslik = "", tahminDk = 5000 });
        var yok = await GonderAsync(HttpMethod.Put, $"/api/gun/{BugunMetni}/ogeler/m:{Guid.NewGuid()}", sahip, fabrika, new { baslik = "x" });

        Assert.Equal(HttpStatusCode.BadRequest, kotu.StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, yok.StatusCode);
        Assert.Equal("Eski", (await OkuYapilacakAsync(y.Id)).Baslik);
    }

    [Fact]
    public async Task Sil_RemovesTheToDoAndItsReminders_NotAnother()
    {
        var (fabrika, sahip) = await HazirlaAsync();
        var y = await EkleAsync("Silinecek");
        var kalan = await EkleAsync("Kalacak");
        var bagli = await HatirlaticiEkleAsync("bağlı", BugunGunu, maddeId: y.Id.ToString());
        var baska = await HatirlaticiEkleAsync("başka", BugunGunu, maddeId: kalan.Id.ToString());

        var yanit = await GonderAsync(HttpMethod.Delete, $"/api/gun/{BugunMetni}/ogeler/m:{y.Id}", sahip, fabrika);

        Assert.Equal(HttpStatusCode.NoContent, yanit.StatusCode);
        await using var db = YeniDb();
        Assert.Equal([kalan.Id], await db.Yapilacaklar.Select(x => x.Id).ToListAsync(Ct));
        Assert.Equal([baska.Id], await db.Hatirlaticilar.Select(h => h.Id).ToListAsync(Ct));
        Assert.DoesNotContain(await db.Hatirlaticilar.ToListAsync(Ct), h => h.Id == bagli.Id);
        Assert.Equal(HttpStatusCode.NotFound, (await GonderAsync(HttpMethod.Delete, $"/api/gun/{BugunMetni}/ogeler/m:{y.Id}", sahip, fabrika)).StatusCode);
    }

    [Fact]
    public async Task Liste_GivesTheDaysToDosOnly()
    {
        var (fabrika, sahip) = await HazirlaAsync();
        await EkleAsync("Bugün işi");
        await EkleAsync("Yarın işi", Yarin);

        var yanit = await GonderAsync(HttpMethod.Get, $"/api/gun/{BugunMetni}/ogeler", sahip, fabrika);

        Assert.Equal(HttpStatusCode.OK, yanit.StatusCode);
        var liste = await OkuAsync(yanit);
        Assert.Equal(["Bugün işi"], liste.EnumerateArray().Select(o => o.GetProperty("baslik").GetString()).ToList());
    }

    // The day's weight

    [Fact]
    public async Task GunYuku_IsTheOpenEstimatesPlusTheEventsMinutes_AgainstTheCapacity_AndItGrowsWhenOneIsAdded()
    {
        var (fabrika, sahip) = await HazirlaAsync(kapasiteSaat: "2");
        await EkleAsync("İki", tahmin: 45, sira: 1);
        await EkleAsync("Bir", tahmin: 30, sira: 0);
        await EkleAsync("Biten", tahmin: 60, durum: YapilacakDurumu.Yapildi, sira: 2);
        await EkleAsync("Tahminsiz", sira: 3);
        await EtkinlikEkleAsync("Toplantı", IstAn(2026, 11, 9, 14), IstAn(2026, 11, 9, 15));

        var once = (await GunuAlAsync(fabrika, sahip)).GetProperty("yuk");
        Assert.Equal(75, once.GetProperty("acikTahminDk").GetInt32());
        Assert.Equal(60, once.GetProperty("etkinlikDk").GetInt32());
        Assert.Equal(120, once.GetProperty("kapasiteDk").GetInt32());
        Assert.Equal(15, once.GetProperty("asimDk").GetInt32());
        Assert.Equal(0, once.GetProperty("bosDk").GetInt32());
        // The to-do without an estimate and the late task.
        Assert.Equal(2, once.GetProperty("tahminsizSayi").GetInt32());

        await GonderAsync(HttpMethod.Post, $"/api/gun/{BugunMetni}/ogeler", sahip, fabrika, new { baslik = "Yeni", tahminDk = 30 });

        var sonra = (await GunuAlAsync(fabrika, sahip)).GetProperty("yuk");
        Assert.Equal(105, sonra.GetProperty("acikTahminDk").GetInt32());
        Assert.Equal(45, sonra.GetProperty("asimDk").GetInt32());
    }

    [Fact]
    public async Task Gun_ListsTheToDosInTheirOrder_TheOnesWithAnHourFirstByTheClock_AndTheSummaryComesFromTheNumbersWithoutAPlan()
    {
        var (fabrika, sahip) = await HazirlaAsync();
        await EkleAsync("Sonra", sira: 0);
        await EkleAsync("Önce", sira: 1);
        await EkleAsync("Saatli", sira: 2, saat: new TimeOnly(8, 0));

        var gun = await GunuAlAsync(fabrika, sahip);

        var plan = gun.GetProperty("ogeler").EnumerateArray().Where(o => o.GetProperty("tur").GetString() == "plan").Select(o => o.GetProperty("baslik").GetString()).ToList();
        Assert.Equal(["Saatli", "Sonra", "Önce"], plan);
        // The late task of the fake brain is open work of the day too.
        Assert.Equal("Bugün 4 açık iş var.", gun.GetProperty("ozet").GetString());
        Assert.Equal("tamam", gun.GetProperty("kaynaklar").GetProperty("plan").GetString());
    }

    [Fact]
    public async Task Gun_WhenTheTasksCannotBeRead_TheToDosAreStillThere_AndTheSourceSaysSo()
    {
        var (fabrika, sahip) = await HazirlaAsync();
        await EkleAsync("Elimdeki");
        Beyin.Cikti("gorev liste", """{"hata": {"kod": "hata", "mesaj": "bozuk"}}""", 1);

        var gun = await GunuAlAsync(fabrika, sahip);

        Assert.Equal("okunamadi", gun.GetProperty("kaynaklar").GetProperty("plan").GetString());
        Assert.Equal(["Elimdeki"], gun.GetProperty("ogeler").EnumerateArray().Select(o => o.GetProperty("baslik").GetString()).ToList());
    }

    // "Yaptım"

    [Fact]
    public async Task Yaptim_WithoutATask_MarksItDone_KeepsTheRealTime_QuietsItsReminder_AndAsksTheBrainForNothing()
    {
        var (fabrika, sahip) = await HazirlaAsync();
        var y = await EkleAsync("Rapor", tahmin: 30);
        var h = await HatirlaticiEkleAsync("hatırlat", BugunGunu, maddeId: y.Id.ToString());

        var yanit = await GonderAsync(HttpMethod.Post, $"/api/gun/{BugunMetni}/yaptim", sahip, fabrika, new { kimlik = $"m:{y.Id}", sureDk = 35 });

        Assert.Equal(HttpStatusCode.OK, yanit.StatusCode);
        var govde = await OkuAsync(yanit);
        Assert.Equal("yapildi", govde.GetProperty("oge").GetProperty("durum").GetString());
        Assert.Equal(35, govde.GetProperty("oge").GetProperty("sureDk").GetInt32());
        Assert.Equal(JsonValueKind.Null, govde.GetProperty("zincirHatasi").ValueKind);
        Assert.Contains($"h:{h.Id}", govde.GetProperty("zincir").EnumerateArray().Select(z => z.GetString()));
        var son = await OkuYapilacakAsync(y.Id);
        Assert.Equal(YapilacakDurumu.Yapildi, son.Durum);
        Assert.Equal(35, son.GercekSureDk);
        Assert.NotNull(son.YapilmaAni);
        Assert.Equal(HatirlaticiDurumu.Tamam, (await HatirlaticiOkuAsync(h.Id)).Durum);
        Assert.Empty(Beyin.Cagrilar().Select(SahteBeyin.Argumanlar).Where(a => a[0] == "gorev" && a[1] == "bitir"));
    }

    [Fact]
    public async Task Yaptim_WithATask_FinishesItInTheBrainWithTheAppsProof_AndTheTasksReminderGoesQuietToo()
    {
        var (fabrika, sahip) = await HazirlaAsync();
        var y = await EkleAsync("Girişi bitir", gorev: "uye-girisi");
        var gorevHatirlaticisi = await HatirlaticiEkleAsync("görev", BugunGunu, gorev: "uye-girisi");

        var yanit = await GonderAsync(HttpMethod.Post, $"/api/gun/{BugunMetni}/yaptim", sahip, fabrika, new { kimlik = $"m:{y.Id}" });

        Assert.Equal(HttpStatusCode.OK, yanit.StatusCode);
        var govde = await OkuAsync(yanit);
        Assert.Equal(JsonValueKind.Null, govde.GetProperty("zincirHatasi").ValueKind);
        Assert.Contains("g:uye-girisi", govde.GetProperty("zincir").EnumerateArray().Select(z => z.GetString()));
        var bitir = Beyin.Cagrilar().Select(SahteBeyin.Argumanlar).Single(a => a[0] == "gorev" && a[1] == "bitir");
        Assert.Contains("--kanit=onay:uygulama-2026-11-09", bitir);
        Assert.Equal("uye-girisi", bitir[^1]);
        Assert.Equal(YapilacakDurumu.Yapildi, (await OkuYapilacakAsync(y.Id)).Durum);
        Assert.Equal(HatirlaticiDurumu.Tamam, (await HatirlaticiOkuAsync(gorevHatirlaticisi.Id)).Durum);
    }

    [Fact]
    public async Task Yaptim_WhenTheBrainRefuses_TheToDoStaysDone_TheAnswerSaysSo_AndItsOwnReminderStillGoesQuiet()
    {
        var (fabrika, sahip) = await HazirlaAsync();
        Beyin.Cikti("gorev bitir", """{"hata": {"kod": "hata", "mesaj": "kanıt yok"}}""", 1);
        var y = await EkleAsync("Girişi bitir", gorev: "uye-girisi");
        var kendi = await HatirlaticiEkleAsync("kendi", BugunGunu, maddeId: y.Id.ToString(), gorev: "uye-girisi");
        var sadeceGorev = await HatirlaticiEkleAsync("görevin", BugunGunu, gorev: "uye-girisi");

        var yanit = await GonderAsync(HttpMethod.Post, $"/api/gun/{BugunMetni}/yaptim", sahip, fabrika, new { kimlik = $"m:{y.Id}" });

        Assert.Equal(HttpStatusCode.OK, yanit.StatusCode);
        var govde = await OkuAsync(yanit);
        Assert.Contains("Bağlı görev bitirilemedi", govde.GetProperty("zincirHatasi").GetString());
        Assert.Equal("yapildi", govde.GetProperty("oge").GetProperty("durum").GetString());
        Assert.Equal(YapilacakDurumu.Yapildi, (await OkuYapilacakAsync(y.Id)).Durum);
        Assert.Equal(HatirlaticiDurumu.Tamam, (await HatirlaticiOkuAsync(kendi.Id)).Durum);
        // The task is still open, so the reminder tied only to it keeps reminding.
        Assert.Equal(HatirlaticiDurumu.Acik, (await HatirlaticiOkuAsync(sadeceGorev.Id)).Durum);
    }

    [Fact]
    public async Task Yaptim_WithNoBrainAtAll_StillMarksTheToDoDone()
    {
        await GunTemizleAsync();
        await using (var db = YeniDb())
            await db.Yapilacaklar.ExecuteDeleteAsync(Ct);
        var fabrika = Fabrika(Pazartesi, google: false);
        var sahip = await GirisAsync(UygulamaFabrikasi.SahipEposta, fabrika);
        var y = await EkleAsync("Girişi bitir", gorev: "uye-girisi");

        var yanit = await GonderAsync(HttpMethod.Post, $"/api/gun/{BugunMetni}/yaptim", sahip, fabrika, new { kimlik = $"m:{y.Id}" });

        Assert.Equal(HttpStatusCode.OK, yanit.StatusCode);
        Assert.Contains("Bağlı görev bitirilemedi", (await OkuAsync(yanit)).GetProperty("zincirHatasi").GetString());
        Assert.Equal(YapilacakDurumu.Yapildi, (await OkuYapilacakAsync(y.Id)).Durum);
    }

    [Fact]
    public async Task Yaptim_GeriAl_OpensItAgain_AndTickingTwiceChangesNothing()
    {
        var (fabrika, sahip) = await HazirlaAsync();
        var y = await EkleAsync("Rapor");

        await GonderAsync(HttpMethod.Post, $"/api/gun/{BugunMetni}/yaptim", sahip, fabrika, new { kimlik = $"m:{y.Id}" });
        var ikinci = await GonderAsync(HttpMethod.Post, $"/api/gun/{BugunMetni}/yaptim", sahip, fabrika, new { kimlik = $"m:{y.Id}" });
        Assert.Equal(HttpStatusCode.OK, ikinci.StatusCode);
        var ilkAni = (await OkuYapilacakAsync(y.Id)).YapilmaAni;

        var geri = await GonderAsync(HttpMethod.Post, $"/api/gun/{BugunMetni}/yaptim", sahip, fabrika, new { kimlik = $"m:{y.Id}", geri = true });

        Assert.Equal(HttpStatusCode.OK, geri.StatusCode);
        var son = await OkuYapilacakAsync(y.Id);
        Assert.Equal(YapilacakDurumu.Acik, son.Durum);
        Assert.Null(son.YapilmaAni);
        Assert.NotNull(ilkAni);
    }

    [Fact]
    public async Task Yaptim_AnUnknownToDo_Is404_AndARealTimeOutOfRangeIs400()
    {
        var (fabrika, sahip) = await HazirlaAsync();
        var y = await EkleAsync("Rapor");

        var yok = await GonderAsync(HttpMethod.Post, $"/api/gun/{BugunMetni}/yaptim", sahip, fabrika, new { kimlik = $"m:{Guid.NewGuid()}" });
        var kotu = await GonderAsync(HttpMethod.Post, $"/api/gun/{BugunMetni}/yaptim", sahip, fabrika, new { kimlik = $"m:{y.Id}", sureDk = 0 });

        Assert.Equal(HttpStatusCode.NotFound, yok.StatusCode);
        Assert.Equal(HttpStatusCode.BadRequest, kotu.StatusCode);
        Assert.Equal(YapilacakDurumu.Acik, (await OkuYapilacakAsync(y.Id)).Durum);
    }

    // Carry over

    [Fact]
    public async Task Devret_MovesTheToDoToTheNextDay_OrToTheDayGiven_KeepsItsReminder_AndADoneOneIs409()
    {
        var (fabrika, sahip) = await HazirlaAsync();
        var y = await EkleAsync("Rapor", tahmin: 30);
        var biten = await EkleAsync("Biten", durum: YapilacakDurumu.Yapildi);
        var h = await HatirlaticiEkleAsync("hatırlat", BugunGunu, maddeId: y.Id.ToString());

        var yarina = await GonderAsync(HttpMethod.Post, $"/api/gun/{BugunMetni}/devret", sahip, fabrika, new { kimlik = $"m:{y.Id}" });

        Assert.Equal(HttpStatusCode.OK, yarina.StatusCode);
        var oge = (await OkuAsync(yarina)).GetProperty("oge");
        Assert.Equal(Yarin, oge.GetProperty("tarih").GetString());
        Assert.Equal(new DateOnly(2026, 11, 10), (await OkuYapilacakAsync(y.Id)).Gun);
        Assert.Equal(h.Id, oge.GetProperty("hatirlatici").GetProperty("id").GetGuid());

        var uzaga = await GonderAsync(HttpMethod.Post, $"/api/gun/{Yarin}/devret", sahip, fabrika, new { kimlik = $"m:{y.Id}", gun = "2026-11-20" });
        Assert.Equal(HttpStatusCode.OK, uzaga.StatusCode);
        Assert.Equal(new DateOnly(2026, 11, 20), (await OkuYapilacakAsync(y.Id)).Gun);

        var ayniGun = await GonderAsync(HttpMethod.Post, $"/api/gun/{Yarin}/devret", sahip, fabrika, new { kimlik = $"m:{y.Id}", gun = "2026-11-20" });
        Assert.Equal(HttpStatusCode.BadRequest, ayniGun.StatusCode);
        var bitenYanit = await GonderAsync(HttpMethod.Post, $"/api/gun/{BugunMetni}/devret", sahip, fabrika, new { kimlik = $"m:{biten.Id}" });
        Assert.Equal(HttpStatusCode.Conflict, bitenYanit.StatusCode);
    }

    [Fact]
    public async Task Devret_ATaskThatHasNoToDo_GetsOneOnTheNextDay()
    {
        var (fabrika, sahip) = await HazirlaAsync();

        var yanit = await GonderAsync(HttpMethod.Post, $"/api/gun/{BugunMetni}/devret", sahip, fabrika, new { kimlik = "g:uye-girisi" });

        Assert.Equal(HttpStatusCode.OK, yanit.StatusCode);
        await using var db = YeniDb();
        var y = await db.Yapilacaklar.AsNoTracking().SingleAsync(Ct);
        Assert.Equal(new DateOnly(2026, 11, 10), y.Gun);
        Assert.Equal("uye-girisi", y.GorevKimligi);
        Assert.Equal("Üye girişi", y.Baslik);
    }

    // Leftovers of the days before

    [Fact]
    public async Task DundenKalanlar_AreTheOpenToDosOfTheDaysBefore_NotTheDoneOnes_AndTodaysAreNotLeftovers()
    {
        var (fabrika, sahip) = await HazirlaAsync();
        var dun = await EkleAsync("Dünkü", DunMetni, tahmin: 25);
        await EkleAsync("Dünkü biten", DunMetni, durum: YapilacakDurumu.Yapildi);
        var gecenHafta = await EkleAsync("Üç gün önceki", "2026-11-06");
        await EkleAsync("Bir aydan eski", "2026-10-01");
        await EkleAsync("Bugünkü");

        var gun = await GunuAlAsync(fabrika, sahip);

        var kalanlar = gun.GetProperty("dundenKalanlar").EnumerateArray().ToList();
        Assert.Equal([gecenHafta.Id.ToString(), dun.Id.ToString()], kalanlar.Select(k => k.GetProperty("maddeId").GetString()).ToList());
        Assert.Equal(25, kalanlar[1].GetProperty("tahminDk").GetInt32());
        Assert.Equal(DunMetni, kalanlar[1].GetProperty("gun").GetString());
        // They are not rows of today's list, and another day has no leftovers.
        Assert.DoesNotContain(gun.GetProperty("ogeler").EnumerateArray(), o => o.GetProperty("baslik").GetString() == "Dünkü");
        Assert.Empty((await GunuAlAsync(fabrika, sahip, Yarin)).GetProperty("dundenKalanlar").EnumerateArray());
    }

    [Fact]
    public async Task Dunden_Birak_HidesItForGood_Al_BringsItToToday_AndBothRepeatSafely()
    {
        var (fabrika, sahip) = await HazirlaAsync();
        var birakilacak = await EkleAsync("Bırakılacak", DunMetni);
        var alinacak = await EkleAsync("Alınacak", DunMetni);

        var birak = await GonderAsync(HttpMethod.Post, $"/api/gun/{BugunMetni}/dunden/{birakilacak.Id}/birak", sahip, fabrika);
        var birakTekrar = await GonderAsync(HttpMethod.Post, $"/api/gun/{BugunMetni}/dunden/{birakilacak.Id}/birak", sahip, fabrika);
        var al = await GonderAsync(HttpMethod.Post, $"/api/gun/{BugunMetni}/dunden/{alinacak.Id}/al", sahip, fabrika);

        Assert.Equal(HttpStatusCode.OK, birak.StatusCode);
        Assert.Equal(HttpStatusCode.OK, birakTekrar.StatusCode);
        Assert.Equal(HttpStatusCode.OK, al.StatusCode);
        Assert.Equal(new DateOnly(2026, 11, 9), (await OkuYapilacakAsync(alinacak.Id)).Gun);
        // The dropped one stays in the database, open, and is not offered again — not even tomorrow.
        Assert.Equal(YapilacakDurumu.Acik, (await OkuYapilacakAsync(birakilacak.Id)).Durum);
        var gun = await GunuAlAsync(fabrika, sahip);
        Assert.Empty(gun.GetProperty("dundenKalanlar").EnumerateArray());
        Assert.NotEqual(JsonValueKind.Undefined, Satir(gun, $"m:{alinacak.Id}").ValueKind);
        var yarinFabrikasi = GunFabrikasi(IstAn(2026, 11, 10, 7));
        var yarinki = await GonderAsync(HttpMethod.Get, $"/api/gun/{Yarin}", await GirisAsync(UygulamaFabrikasi.SahipEposta, yarinFabrikasi), yarinFabrikasi);
        // Tomorrow the one that was taken (and not done) is a leftover again; the dropped one is not.
        Assert.Equal([alinacak.Id.ToString()], (await OkuAsync(yarinki)).GetProperty("dundenKalanlar").EnumerateArray().Select(k => k.GetProperty("maddeId").GetString()).ToList());
        Assert.Equal(HttpStatusCode.NotFound, (await GonderAsync(HttpMethod.Post, $"/api/gun/{BugunMetni}/dunden/{Guid.NewGuid()}/birak", sahip, fabrika)).StatusCode);
        Assert.Equal(HttpStatusCode.BadRequest, (await GonderAsync(HttpMethod.Post, $"/api/gun/{BugunMetni}/dunden/a3f09c/al", sahip, fabrika)).StatusCode);
    }

    // The tasks of the brain on today's list

    [Fact]
    public async Task Gun_ShowsTheLateTasksOfTheNewListShape_AndATaskWithoutADateIsNotThere()
    {
        var (fabrika, sahip) = await HazirlaAsync();

        var gun = await GunuAlAsync(fabrika, sahip);

        var geciken = Satir(gun, "g:uye-girisi");
        Assert.Equal("gorev", geciken.GetProperty("tur").GetString());
        Assert.Equal(2, geciken.GetProperty("gecikmeGun").GetInt32());
        Assert.Equal("kitap-kulubu", geciken.GetProperty("proje").GetString());
        Assert.DoesNotContain(gun.GetProperty("ogeler").EnumerateArray(), o => o.GetProperty("kimlik").GetString() == "g:rapor");
        // Not today: the late task is today's business only.
        Assert.DoesNotContain((await GunuAlAsync(fabrika, sahip, Yarin)).GetProperty("ogeler").EnumerateArray(), o => o.GetProperty("tur").GetString() == "gorev");
    }

    [Fact]
    public async Task BugunCek_OpensAToDoTiedToTheLateTask_TheLateRowShowsOnIt_AndTappingTwiceMakesOne()
    {
        var (fabrika, sahip) = await HazirlaAsync();

        var ilk = await GonderAsync(HttpMethod.Post, $"/api/gun/{BugunMetni}/bugune-cek", sahip, fabrika, new { gorevKimligi = "uye-girisi", tahminDk = 40, saat = "10:00" });
        var ikinci = await GonderAsync(HttpMethod.Post, $"/api/gun/{BugunMetni}/bugune-cek", sahip, fabrika, new { gorevKimligi = "uye-girisi" });

        Assert.Equal(HttpStatusCode.OK, ilk.StatusCode);
        var oge = await OkuAsync(ilk);
        Assert.Equal("Üye girişi", oge.GetProperty("baslik").GetString());
        Assert.Equal("uye-girisi", oge.GetProperty("gorevKimligi").GetString());
        Assert.Equal(40, oge.GetProperty("tahminDk").GetInt32());
        Assert.Equal(HttpStatusCode.OK, ikinci.StatusCode);
        Assert.Equal(oge.GetProperty("kimlik").GetString(), (await OkuAsync(ikinci)).GetProperty("kimlik").GetString());
        await using (var db = YeniDb())
            Assert.Single(await db.Yapilacaklar.ToListAsync(Ct));

        var gun = await GunuAlAsync(fabrika, sahip);
        Assert.DoesNotContain(gun.GetProperty("ogeler").EnumerateArray(), o => o.GetProperty("kimlik").GetString() == "g:uye-girisi");
        var satir = Satir(gun, oge.GetProperty("kimlik").GetString()!);
        Assert.Equal(2, satir.GetProperty("gecikmeGun").GetInt32());
        Assert.Equal(40, gun.GetProperty("yuk").GetProperty("acikTahminDk").GetInt32());
    }

    [Fact]
    public async Task BugunCek_AnUnknownTask_Is404_AndABadIdIs400()
    {
        var (fabrika, sahip) = await HazirlaAsync();

        Assert.Equal(HttpStatusCode.NotFound, (await GonderAsync(HttpMethod.Post, $"/api/gun/{BugunMetni}/bugune-cek", sahip, fabrika, new { gorevKimligi = "olmayan" })).StatusCode);
        Assert.Equal(HttpStatusCode.BadRequest, (await GonderAsync(HttpMethod.Post, $"/api/gun/{BugunMetni}/bugune-cek", sahip, fabrika, new { gorevKimligi = "BÜYÜK" })).StatusCode);
        await using var db = YeniDb();
        Assert.Empty(await db.Yapilacaklar.ToListAsync(Ct));
    }

    [Fact]
    public async Task Yaptim_OnALateTaskRow_FinishesTheTask_AndTheToDosTiedToItAreDoneToo()
    {
        var (fabrika, sahip) = await HazirlaAsync();
        var bagli = await EkleAsync("Yarının işi", Yarin, gorev: "uye-girisi");

        var yanit = await GonderAsync(HttpMethod.Post, $"/api/gun/{BugunMetni}/yaptim", sahip, fabrika, new { kimlik = "g:uye-girisi" });

        Assert.Equal(HttpStatusCode.OK, yanit.StatusCode);
        Assert.Equal(YapilacakDurumu.Yapildi, (await OkuYapilacakAsync(bagli.Id)).Durum);
        Assert.Single(Beyin.Cagrilar().Select(SahteBeyin.Argumanlar), a => a[0] == "gorev" && a[1] == "bitir");
    }

    // The shape of `gorev liste --json`

    [Fact]
    public async Task GorevListesi_IsReadFromTheGorevlerKey_HiddenAndClosedFolderTasksStayOut()
    {
        using var beyin = new SahteBeyin("ok");
        beyin.Cikti("gorev liste", """
            {"gorevler": [
              {"kimlik": "acik-bir", "baslik": "Açık bir", "durum": "aktif", "proje": "p", "alan": null, "yol": "projects/p/gorevler/acik-bir.md", "gizli": false, "bitis": "2026-11-08", "sonraki_adim": "başla"},
              {"kimlik": "gizli", "baslik": "Gizli", "durum": "aktif", "yol": "projects/p/gorevler/gizli.md", "gizli": true, "bitis": null},
              {"kimlik": "kisisel-is", "baslik": "Kişisel", "durum": "aktif", "yol": "kisisel/gorevler/kisisel-is.md", "gizli": false, "bitis": null}],
             "bekleyen_sayisi": 3}
            """);

        var yanit = await BeyinOkuma.AcikGorevlerAl(beyin.Istemci(), NullLogger.Instance, Ct);

        Assert.True(yanit.Basarili);
        var gorev = Assert.Single(yanit.Veri!);
        Assert.Equal("acik-bir", gorev.Kimlik);
        Assert.Equal(new DateOnly(2026, 11, 8), gorev.Bitis);
        Assert.Equal("başla", gorev.SonrakiAdim);
        Assert.Equal(["acik-bir"], (await BeyinOkuma.IzinliGorevlerAl(beyin.Istemci(), NullLogger.Instance, Ct)).ToList());
    }

    [Fact]
    public async Task GorevListesi_TheOldBareListIsNotTheShapeAnyMore_ItIsABadAnswer()
    {
        using var beyin = new SahteBeyin("ok");
        beyin.Cikti("gorev liste", """[{"kimlik": "a", "baslik": "A", "yol": "projects/p/gorevler/a.md"}]""");

        var yanit = await BeyinOkuma.AcikGorevlerAl(beyin.Istemci(), NullLogger.Instance, Ct);

        Assert.False(yanit.Basarili);
        Assert.Equal(StatusCodes.Status502BadGateway, yanit.Durum);
    }

    // The calendar range

    [Fact]
    public async Task Takvim_CountsTheToDosOfEachDay_AndTheirEstimatesAgainstTheCapacity_AndListsTheComingOnes()
    {
        var (fabrika, sahip) = await HazirlaAsync(kapasiteSaat: "1");
        await EkleAsync("Bir", tahmin: 40);
        await EkleAsync("İki", tahmin: 40);
        await EkleAsync("Biten", durum: YapilacakDurumu.Yapildi);
        var gelecek = await EkleAsync("Gelecek", "2026-11-12", tahmin: 15);

        var yanit = await GonderAsync(HttpMethod.Get, "/api/takvim?baslangic=2026-11-09&bitis=2026-11-12", sahip, fabrika);

        Assert.Equal(HttpStatusCode.OK, yanit.StatusCode);
        var govde = await OkuAsync(yanit);
        var gunler = govde.GetProperty("gunler").EnumerateArray().ToList();
        Assert.Equal(3, gunler[0].GetProperty("sayilar").GetProperty("plan").GetInt32());
        Assert.True(gunler[0].GetProperty("yukAsimi").GetBoolean());
        Assert.Equal(1, gunler[3].GetProperty("sayilar").GetProperty("plan").GetInt32());
        Assert.False(gunler[3].GetProperty("yukAsimi").GetBoolean());
        Assert.Contains(govde.GetProperty("yaklasan").EnumerateArray(), o => o.GetProperty("kimlik").GetString() == $"m:{gelecek.Id}");
        // No `gun` command is asked for any day.
        Assert.DoesNotContain(Beyin.Cagrilar().Select(SahteBeyin.Argumanlar), a => a[0] == "gun");
    }
}
