using System.Net;
using System.Text.Json;
using Kafamdakiler.Aliskanliklar;
using Kafamdakiler.Beyin;
using Kafamdakiler.Brifing;
using Kafamdakiler.Hatirlaticilar;
using Kafamdakiler.Takvim;
using Kafamdakiler.Yapilacaklar;
using Microsoft.EntityFrameworkCore;

namespace Kafamdakiler.Tests;

// The day view (K-0024, sözleşme §1), the leftovers of yesterday (§1.3) and the day capacity setting (§5), through the whole app:
// one list for plan items, tasks, reminders and events, the join of a reminder with its item, the weight of the day, who may read.
public sealed class GunGorunumuApiTests(UygulamaFabrikasi uygulama) : GunTestTabani(uygulama), IClassFixture<UygulamaFabrikasi>
{
    private async Task<(Microsoft.AspNetCore.Mvc.Testing.WebApplicationFactory<Program> Fabrika, string Sahip)> HazirlaAsync(string? kapasiteSaat = null)
    {
        await GunTemizleAsync();
        // The tasks the API may show (the day leaves out plan items that name any other).
        Beyin.Cikti("gorev liste", Gorevler);
        var fabrika = GunFabrikasi(kapasiteSaat: kapasiteSaat);
        return (fabrika, await GirisAsync(UygulamaFabrikasi.SahipEposta, fabrika));
    }

    // The tasks the API may show, in the new shape of `gorev liste --json`: `uye-girisi` is due today, `eski-is` four days ago.
    private const string Gorevler = """
        {"gorevler": [
          {"kimlik": "uye-girisi", "baslik": "Üye girişi", "durum": "aktif", "oncelik": "orta", "proje": "kitap-kulubu", "yol": "projects/kitap-kulubu/gorevler/uye-girisi.md", "gizli": false, "bitis": "2026-11-09"},
          {"kimlik": "eski-is", "baslik": "Eski iş", "durum": "aktif", "oncelik": "orta", "proje": "kitap-kulubu", "yol": "projects/kitap-kulubu/gorevler/eski-is.md", "gizli": false, "bitis": "2026-11-05"}],
         "bekleyen_sayisi": 0}
        """;

    private static JsonElement Oge(JsonElement gun, string kimlik) =>
        gun.GetProperty("ogeler").EnumerateArray().Single(o => o.GetProperty("kimlik").GetString() == kimlik);

    [Fact]
    public async Task Gun_PutsToDosTasksRemindersAndEventsInOneList_WithTheWeightOfTheDay()
    {
        var (fabrika, sahip) = await HazirlaAsync();
        var rapor = await YapilacakEkleAsync("Rapor yaz", tahmin: 30, sira: 0);
        var mail = await YapilacakEkleAsync("Mail cevapla", tahmin: 15, sira: 1);
        await EtkinlikEkleAsync("Toplantı", IstAn(2026, 11, 9, 10), IstAn(2026, 11, 9, 11), yer: "Ofis");
        var bagli = await HatirlaticiEkleAsync("Rapor için hatırlat", BugunGunu, new TimeOnly(14, 0), maddeId: rapor.Id.ToString());
        var bagsiz = await HatirlaticiEkleAsync("Eczaneye uğra", BugunGunu, new TimeOnly(16, 30));
        var saatsiz = await HatirlaticiEkleAsync("Çiçekleri sula", BugunGunu);

        var yanit = await GonderAsync(HttpMethod.Get, "/api/gun/bugun", sahip, fabrika);
        Assert.Equal(HttpStatusCode.OK, yanit.StatusCode);
        var gun = await OkuAsync(yanit);

        Assert.Equal(BugunMetni, gun.GetProperty("tarih").GetString());
        Assert.True(gun.GetProperty("bugun").GetBoolean());
        Assert.False(gun.GetProperty("kapandi").GetBoolean());
        // The order: by the clock first (event 10:00, the to-do whose reminder is at 14:00, the reminder at 16:30), then the late task, then the
        // to-dos without an hour (the to-do first, the task due today after it), and the reminder without an hour last.
        Assert.Equal(
            ["e:", $"m:{rapor.Id}", $"h:{bagsiz.Id}", "g:eski-is", $"m:{mail.Id}", "g:uye-girisi", $"h:{saatsiz.Id}"],
            gun.GetProperty("ogeler").EnumerateArray().Select(o => o.GetProperty("kimlik").GetString()!).Select(k => k.StartsWith("e:") ? "e:" : k));

        // A reminder tied to a to-do is not a row of its own: it is in the to-do's `hatirlatici`, and gives it its hour.
        Assert.DoesNotContain(gun.GetProperty("ogeler").EnumerateArray(), o => o.GetProperty("kimlik").GetString() == $"h:{bagli.Id}");
        var satir = Oge(gun, $"m:{rapor.Id}");
        Assert.Equal("plan", satir.GetProperty("tur").GetString());
        Assert.Equal("Rapor yaz", satir.GetProperty("baslik").GetString());
        Assert.Equal("14:00", satir.GetProperty("saat").GetString());
        Assert.Equal(30, satir.GetProperty("tahminDk").GetInt32());
        Assert.Equal("acik", satir.GetProperty("durum").GetString());
        Assert.Equal(rapor.Id.ToString(), satir.GetProperty("maddeId").GetString());
        var ozet = satir.GetProperty("hatirlatici");
        Assert.Equal(bagli.Id, ozet.GetProperty("id").GetGuid());
        Assert.Equal("14:00", ozet.GetProperty("saat").GetString());
        Assert.Equal("yok", ozet.GetProperty("tekrar").GetString());
        Assert.False(ozet.GetProperty("acil").GetBoolean());
        Assert.Equal(0, ozet.GetProperty("onceGun").GetInt32());

        // A task due today is a task row, not a to-do row; the late one carries its lateness.
        var gorev = Oge(gun, "g:uye-girisi");
        Assert.Equal("gorev", gorev.GetProperty("tur").GetString());
        Assert.Equal("uye-girisi", gorev.GetProperty("gorevKimligi").GetString());
        Assert.Equal(JsonValueKind.Null, gorev.GetProperty("maddeId").ValueKind);
        var gecikmis = Oge(gun, "g:eski-is");
        Assert.Equal(4, gecikmis.GetProperty("gecikmeGun").GetInt32());

        var etkinlik = gun.GetProperty("ogeler").EnumerateArray().Single(o => o.GetProperty("tur").GetString() == "etkinlik");
        Assert.Equal("10:00", etkinlik.GetProperty("saat").GetString());
        Assert.Equal("11:00", etkinlik.GetProperty("bitisSaati").GetString());
        Assert.Equal(60, etkinlik.GetProperty("sureDk").GetInt32());
        Assert.Equal("Ofis", etkinlik.GetProperty("yer").GetString());
        Assert.Equal("acik", etkinlik.GetProperty("durum").GetString());
        Assert.NotEqual(JsonValueKind.Null, etkinlik.GetProperty("etkinlikId").ValueKind);

        var kendi = Oge(gun, $"h:{bagsiz.Id}");
        Assert.Equal("hatirlatici", kendi.GetProperty("tur").GetString());
        Assert.Equal("16:30", kendi.GetProperty("saat").GetString());
        Assert.Equal(bagsiz.Id, kendi.GetProperty("hatirlaticiId").GetGuid());
        Assert.Equal(JsonValueKind.Null, Oge(gun, $"h:{saatsiz.Id}").GetProperty("saat").ValueKind);

        // Open to-dos: 30 + 15 minutes of estimate; the two task rows have none. 360 minutes of capacity (the default), the event takes 60.
        var yuk = gun.GetProperty("yuk");
        Assert.Equal(45, yuk.GetProperty("acikTahminDk").GetInt32());
        Assert.Equal(60, yuk.GetProperty("etkinlikDk").GetInt32());
        Assert.Equal(360, yuk.GetProperty("kapasiteDk").GetInt32());
        Assert.Equal(0, yuk.GetProperty("asimDk").GetInt32());
        Assert.Equal(255, yuk.GetProperty("bosDk").GetInt32());
        Assert.Equal(2, yuk.GetProperty("tahminsizSayi").GetInt32());

        // Every row carries its day: the list's day for the to-dos, the events and the reminders of that day; a late task keeps its due day.
        Assert.All(gun.GetProperty("ogeler").EnumerateArray(), o => Assert.Equal(JsonValueKind.String, o.GetProperty("tarih").ValueKind));
        Assert.Equal(BugunMetni, satir.GetProperty("tarih").GetString());
        Assert.Equal(BugunMetni, gorev.GetProperty("tarih").GetString());
        Assert.Equal("2026-11-05", gecikmis.GetProperty("tarih").GetString());
        Assert.Equal(BugunMetni, etkinlik.GetProperty("tarih").GetString());
        Assert.Equal(BugunMetni, kendi.GetProperty("tarih").GetString());

        var kaynaklar = gun.GetProperty("kaynaklar");
        Assert.Equal("tamam", kaynaklar.GetProperty("plan").GetString());
        Assert.Equal("kapali", kaynaklar.GetProperty("google").GetString());
        Assert.Empty(Beyin.Cagrilar().Select(SahteBeyin.Argumanlar).Where(a => a[0] == "gun"));
    }

    [Fact]
    public async Task Gun_ALateOpenReminderShowsOnToday_AClosedOneAsDone_AndATaskReminderJoinsTheLateTask()
    {
        var (fabrika, sahip) = await HazirlaAsync();
        var gecikmis = await HatirlaticiEkleAsync("Dünkü hatırlatıcı", BugunGunu.AddDays(-2), new TimeOnly(9, 0));
        var tamam = await HatirlaticiEkleAsync("Sabah ilacı", BugunGunu, new TimeOnly(6, 0), durum: HatirlaticiDurumu.Tamam);
        var gorevBagli = await HatirlaticiEkleAsync("Eski işi hatırla", BugunGunu, new TimeOnly(18, 0), gorev: "eski-is");

        var gun = await OkuAsync(await GonderAsync(HttpMethod.Get, "/api/gun/bugun", sahip, fabrika));

        var gec = Oge(gun, $"h:{gecikmis.Id}");
        Assert.Equal("acik", gec.GetProperty("durum").GetString());
        Assert.Equal(2, gec.GetProperty("gecikmeGun").GetInt32());
        // A late one shows how late it is, not its old hour, and comes before the rows of the day that have no hour.
        Assert.Equal(JsonValueKind.Null, gec.GetProperty("saat").ValueKind);
        var kimlikler = gun.GetProperty("ogeler").EnumerateArray().Select(o => o.GetProperty("kimlik").GetString()).ToList();
        Assert.True(kimlikler.IndexOf($"h:{gecikmis.Id}") < kimlikler.IndexOf("g:uye-girisi"));
        Assert.Equal("yapildi", Oge(gun, $"h:{tamam.Id}").GetProperty("durum").GetString());

        // The reminder tied to the task joins the task's row (and gives it its hour); it is not a row of its own.
        var gorev = Oge(gun, "g:eski-is");
        Assert.Equal(gorevBagli.Id, gorev.GetProperty("hatirlatici").GetProperty("id").GetGuid());
        Assert.Equal("18:00", gorev.GetProperty("saat").GetString());
        Assert.Equal(4, gorev.GetProperty("gecikmeGun").GetInt32());
        Assert.DoesNotContain(kimlikler, k => k == $"h:{gorevBagli.Id}");

        // Late reminders are today's business only: on another day the old one is not listed.
        var yarin = await OkuAsync(await GonderAsync(HttpMethod.Get, "/api/gun/2026-11-10", sahip, fabrika));
        Assert.DoesNotContain(yarin.GetProperty("ogeler").EnumerateArray(), o => o.GetProperty("kimlik").GetString() == $"h:{gecikmis.Id}");
    }

    [Fact]
    public async Task Gun_ARepeatingReminderShowsOnItsDays_AndADayAfterTheLastItIsStillThere()
    {
        var (fabrika, sahip) = await HazirlaAsync();
        // Every Monday and Wednesday from today on.
        var haftalik = await HatirlaticiEkleAsync(
            "Spor", BugunGunu, new TimeOnly(19, 0), Tekrar.Haftalik, gunler: Gunler.Pzt | Gunler.Car);

        // Wednesday 11 Nov is a day of the rule; Tuesday 10 Nov is not.
        var carsamba = await OkuAsync(await GonderAsync(HttpMethod.Get, "/api/gun/2026-11-11", sahip, fabrika));
        var oge = Oge(carsamba, $"h:{haftalik.Id}");
        Assert.Equal("19:00", oge.GetProperty("saat").GetString());
        Assert.Equal("haftalik", oge.GetProperty("hatirlatici").GetProperty("tekrar").GetString());
        Assert.Equal(["pzt", "car"], oge.GetProperty("hatirlatici").GetProperty("gunler").EnumerateArray().Select(g => g.GetString()));

        var sali = await OkuAsync(await GonderAsync(HttpMethod.Get, "/api/gun/2026-11-10", sahip, fabrika));
        Assert.DoesNotContain(sali.GetProperty("ogeler").EnumerateArray(), o => o.GetProperty("kimlik").GetString() == $"h:{haftalik.Id}");
    }

    // The day capacity (§5)

    [Fact]
    public async Task Ayar_FallsBackToTheConfiguredHours_ThenTheSahipSetsWeekdayAndWeekendApart_AndEveryReaderUsesIt()
    {
        var (fabrika, sahip) = await HazirlaAsync(kapasiteSaat: "5");
        var asistan = await GirisAsync(UygulamaFabrikasi.AsistanEposta, fabrika);
        await IzinAsync(sahip, "takvim.oku", fabrika);
        // 2026-11-14 is a Saturday. 200 minutes of open estimates on Monday and on Saturday, and a done one that does not count.
        foreach (var gun in new[] { BugunGunu, new DateOnly(2026, 11, 14) })
        {
            await YapilacakEkleAsync("Büyük iş", gun, tahmin: 200);
            await YapilacakEkleAsync("Biten", gun, tahmin: 90, durum: YapilacakDurumu.Yapildi);
        }

        // Without a row: Gun:KapasiteSaat for both kinds of day.
        var yedek = await OkuAsync(await GonderAsync(HttpMethod.Get, "/api/ayarlar/gun", asistan, fabrika));
        Assert.Equal(300, yedek.GetProperty("haftaIciDk").GetInt32());
        Assert.Equal(300, yedek.GetProperty("haftaSonuDk").GetInt32());
        var yedekYuk = (await OkuAsync(await GonderAsync(HttpMethod.Get, "/api/gun/bugun", sahip, fabrika))).GetProperty("yuk");
        Assert.Equal(300, yedekYuk.GetProperty("kapasiteDk").GetInt32());
        Assert.Equal(100, yedekYuk.GetProperty("bosDk").GetInt32());

        // Only the Sahip sets it; the same input is refused when it is out of range.
        Assert.Equal(HttpStatusCode.Forbidden, (await GonderAsync(HttpMethod.Put, "/api/ayarlar/gun", asistan, fabrika, new { haftaIciDk = 120, haftaSonuDk = 60 })).StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized, (await GonderAsync(HttpMethod.Put, "/api/ayarlar/gun", null, fabrika, new { haftaIciDk = 120, haftaSonuDk = 60 })).StatusCode);
        Assert.Equal(HttpStatusCode.BadRequest, (await GonderAsync(HttpMethod.Put, "/api/ayarlar/gun", sahip, fabrika, new { haftaIciDk = 0, haftaSonuDk = 60 })).StatusCode);
        Assert.Equal(HttpStatusCode.BadRequest, (await GonderAsync(HttpMethod.Put, "/api/ayarlar/gun", sahip, fabrika, new { haftaIciDk = 120 })).StatusCode);
        var koy = await GonderAsync(HttpMethod.Put, "/api/ayarlar/gun", sahip, fabrika, new { haftaIciDk = 240, haftaSonuDk = 120 });
        Assert.Equal(HttpStatusCode.OK, koy.StatusCode);
        Assert.Equal(120, (await OkuAsync(koy)).GetProperty("haftaSonuDk").GetInt32());
        // Putting it again changes the one row.
        Assert.Equal(HttpStatusCode.OK, (await GonderAsync(HttpMethod.Put, "/api/ayarlar/gun", sahip, fabrika, new { haftaIciDk = 250, haftaSonuDk = 120 })).StatusCode);
        await using (var db = YeniDb())
            Assert.Equal(1, await db.GunAyarlari.CountAsync(Ct));

        var okunan = await OkuAsync(await GonderAsync(HttpMethod.Get, "/api/ayarlar/gun", asistan, fabrika));
        Assert.Equal(250, okunan.GetProperty("haftaIciDk").GetInt32());

        // The day view: Monday 250 (50 free), Saturday 120 (so 80 over, nothing free).
        var pazartesi = (await OkuAsync(await GonderAsync(HttpMethod.Get, "/api/gun/bugun", sahip, fabrika))).GetProperty("yuk");
        Assert.Equal(200, pazartesi.GetProperty("acikTahminDk").GetInt32());
        Assert.Equal(250, pazartesi.GetProperty("kapasiteDk").GetInt32());
        Assert.Equal(0, pazartesi.GetProperty("asimDk").GetInt32());
        Assert.Equal(50, pazartesi.GetProperty("bosDk").GetInt32());
        var cumartesi = (await OkuAsync(await GonderAsync(HttpMethod.Get, "/api/gun/2026-11-14", sahip, fabrika))).GetProperty("yuk");
        Assert.Equal(120, cumartesi.GetProperty("kapasiteDk").GetInt32());
        Assert.Equal(80, cumartesi.GetProperty("asimDk").GetInt32());
        Assert.Equal(0, cumartesi.GetProperty("bosDk").GetInt32());

        // The calendar grid flags the same day as over; the timeline reads the same setting.
        var takvim = await OkuAsync(await GonderAsync(HttpMethod.Get, "/api/takvim?baslangic=2026-11-09&bitis=2026-11-15", sahip, fabrika));
        var gunler = takvim.GetProperty("gunler").EnumerateArray().ToDictionary(g => g.GetProperty("tarih").GetString()!, g => g.GetProperty("yukAsimi").GetBoolean());
        Assert.False(gunler[BugunMetni]);
        Assert.True(gunler["2026-11-14"]);
        var cizelge = await OkuAsync(await GonderAsync(HttpMethod.Get, "/api/zaman-cizelgesi?gun=2026-11-14", sahip, fabrika));
        Assert.Equal(120, cizelge.GetProperty("kapasite").GetProperty("kapasiteDk").GetInt32());
        Assert.Equal(80, cizelge.GetProperty("kapasite").GetProperty("asimDk").GetInt32());
    }

    [Fact]
    public async Task Yuk_CountsOverAndFreeFromTheOpenEstimatesAndTheEventsMinutes_NotFromTheDoneOnesOrTheOnesWithoutAnEstimate()
    {
        var (fabrika, sahip) = await HazirlaAsync(kapasiteSaat: "2");
        await YapilacakEkleAsync("Bir", tahmin: 30);
        await YapilacakEkleAsync("Biten", tahmin: 500, durum: YapilacakDurumu.Yapildi);
        await YapilacakEkleAsync("Tahminsiz");
        await EtkinlikEkleAsync("Toplantı", IstAn(2026, 11, 9, 14), IstAn(2026, 11, 9, 15));

        // 30 + 60 of 120: 30 free.
        var bos = (await OkuAsync(await GonderAsync(HttpMethod.Get, "/api/gun/bugun", sahip, fabrika))).GetProperty("yuk");
        Assert.Equal((30, 60, 120, 0, 30), (bos.GetProperty("acikTahminDk").GetInt32(), bos.GetProperty("etkinlikDk").GetInt32(), bos.GetProperty("kapasiteDk").GetInt32(), bos.GetProperty("asimDk").GetInt32(), bos.GetProperty("bosDk").GetInt32()));
        // The to-do without an estimate and the two task rows of the list; the done one is not counted.
        Assert.Equal(3, bos.GetProperty("tahminsizSayi").GetInt32());

        // Exactly full is neither over nor free.
        await YapilacakEkleAsync("Tam dolsun", tahmin: 30);
        var dolu = (await OkuAsync(await GonderAsync(HttpMethod.Get, "/api/gun/bugun", sahip, fabrika))).GetProperty("yuk");
        Assert.Equal((0, 0), (dolu.GetProperty("asimDk").GetInt32(), dolu.GetProperty("bosDk").GetInt32()));

        // One more minute is one minute over.
        await YapilacakEkleAsync("Bir dakika", tahmin: 1);
        var tasti = (await OkuAsync(await GonderAsync(HttpMethod.Get, "/api/gun/bugun", sahip, fabrika))).GetProperty("yuk");
        Assert.Equal((1, 0), (tasti.GetProperty("asimDk").GetInt32(), tasti.GetProperty("bosDk").GetInt32()));
    }

    [Fact]
    public async Task Gun_NeedsTheCalendarPermission_AndAGoodDate()
    {
        var (fabrika, sahip) = await HazirlaAsync();
        var asistan = await GirisAsync(UygulamaFabrikasi.AsistanEposta, fabrika);
        await IzinKapatAsync(sahip, "takvim.oku", fabrika);

        Assert.Equal(HttpStatusCode.Unauthorized, (await GonderAsync(HttpMethod.Get, "/api/gun/bugun", null, fabrika)).StatusCode);
        Assert.Equal(HttpStatusCode.Forbidden, (await GonderAsync(HttpMethod.Get, "/api/gun/bugun", asistan, fabrika)).StatusCode);
        Assert.Equal(HttpStatusCode.Forbidden, (await GonderAsync(HttpMethod.Get, "/api/takvim?baslangic=2026-11-01&bitis=2026-11-30", asistan, fabrika)).StatusCode);
        Assert.Empty(Beyin.Cagrilar());

        await IzinAsync(sahip, "takvim.oku", fabrika);
        Assert.Equal(HttpStatusCode.OK, (await GonderAsync(HttpMethod.Get, "/api/gun/bugun", asistan, fabrika)).StatusCode);
        foreach (var kotu in new[] { "dun", "2026-13-40", "09-11-2026", "1999-01-01" })
            Assert.Equal(HttpStatusCode.BadRequest, (await GonderAsync(HttpMethod.Get, $"/api/gun/{kotu}", sahip, fabrika)).StatusCode);
    }

    [Fact]
    public async Task Gun_WithoutABrain_SaysSoInsteadOfFailing_AndAnUnreadablePlanIsNotAnEmptyDay()
    {
        await GunTemizleAsync();
        var brainsiz = Fabrika(Pazartesi, google: false);
        var sahip = await GirisAsync(UygulamaFabrikasi.SahipEposta, brainsiz);
        await HatirlaticiEkleAsync("Eczaneye uğra", BugunGunu, new TimeOnly(16, 30));

        var gun = await OkuAsync(await GonderAsync(HttpMethod.Get, "/api/gun/bugun", sahip, brainsiz));
        Assert.Equal("yok", gun.GetProperty("kaynaklar").GetProperty("plan").GetString());
        Assert.Single(gun.GetProperty("ogeler").EnumerateArray());

        Beyin.Mod = "hata";
        var bozuk = GunFabrikasi();
        var sahip2 = await GirisAsync(UygulamaFabrikasi.SahipEposta, bozuk);
        var okunamayan = await OkuAsync(await GonderAsync(HttpMethod.Get, "/api/gun/bugun", sahip2, bozuk));
        Assert.Equal("okunamadi", okunamayan.GetProperty("kaynaklar").GetProperty("plan").GetString());
        Assert.Single(okunamayan.GetProperty("ogeler").EnumerateArray());
    }

    // The day capacity (§5)

}
