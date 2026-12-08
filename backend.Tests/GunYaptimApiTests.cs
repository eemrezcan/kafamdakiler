using System.Net;
using System.Text.Json;
using Kafamdakiler.Aliskanliklar;
using Kafamdakiler.Hatirlaticilar;
using Kafamdakiler.Yapilacaklar;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.EntityFrameworkCore;

namespace Kafamdakiler.Tests;

// The one "yaptım" of the day view (K-0024, sözleşme §1.1), the chain between a to-do or task and its reminder (§1.2, K-0037/m01) and the
// repeat guard of the day's writes (K2.3a), through the whole app with a fake brain: a to-do ticked counts the turn of the reminders tied to
// it (a repeating one stays open, one turn further), a reminder done ticks the to-do of its own day, a finished task ends the reminders
// tied to it, and a request sent twice under one Idempotency-Key is applied once.
public sealed class GunYaptimApiTests(UygulamaFabrikasi uygulama) : GunTestTabani(uygulama), IClassFixture<UygulamaFabrikasi>
{
    private static string YaptimYolu(string tarih = BugunMetni) => $"/api/gun/{tarih}/yaptim";

    private async Task<(WebApplicationFactory<Program> Fabrika, string Sahip)> HazirlaAsync()
    {
        await GunTemizleAsync();
        var fabrika = GunFabrikasi();
        Beyin.Cikti("gorev bitir", """{"yol": "projects/kitap-kulubu/gorevler/uye-girisi.md", "kimlik": "uye-girisi", "degisen": ["durum"]}""");
        Beyin.Cikti("gorev liste", GorevListesi);
        return (fabrika, await GirisAsync(UygulamaFabrikasi.SahipEposta, fabrika));
    }

    private static string[] Argumanlar(SahteBeyin beyin, string komut, string alt) =>
        beyin.Cagrilar().Select(SahteBeyin.Argumanlar).Single(a => a[0] == komut && a[1] == alt);

    // Opening a one-off reminder again

    [Fact]
    public async Task Yaptim_GeriOpensAClosedOneOffReminder_AndTakesTheCountBack_ButNotARepeatingOne()
    {
        var (fabrika, sahip) = await HazirlaAsync();
        var tek = await HatirlaticiEkleAsync("Eczane", BugunGunu, new TimeOnly(16, 30));
        var tekrarli = await HatirlaticiEkleAsync("Spor", BugunGunu, new TimeOnly(19, 0), Tekrar.Gunluk);
        var acik = await HatirlaticiEkleAsync("Açık olan", BugunGunu, new TimeOnly(20, 0));

        Assert.Equal(HttpStatusCode.OK, (await GonderAsync(HttpMethod.Post, YaptimYolu(), sahip, fabrika, new { kimlik = $"h:{tek.Id}" })).StatusCode);
        Assert.Equal(HatirlaticiDurumu.Tamam, (await HatirlaticiOkuAsync(tek.Id)).Durum);
        await using (var db = YeniDb())
            Assert.Equal(1, await db.HatirlaticiOlaylari.CountAsync(o => o.HatirlaticiId == tek.Id, Ct));

        var geri = await GonderAsync(HttpMethod.Post, YaptimYolu(), sahip, fabrika, new { kimlik = $"h:{tek.Id}", geri = true });
        Assert.Equal(HttpStatusCode.OK, geri.StatusCode);
        Assert.Equal("acik", (await OkuAsync(geri)).GetProperty("oge").GetProperty("durum").GetString());
        Assert.Equal(HatirlaticiDurumu.Acik, (await HatirlaticiOkuAsync(tek.Id)).Durum);
        await using (var db = YeniDb())
            Assert.Equal(0, await db.HatirlaticiOlaylari.CountAsync(o => o.HatirlaticiId == tek.Id, Ct));

        // A repeating reminder has moved on; one that was never done has nothing to open.
        Assert.Equal(HttpStatusCode.OK, (await GonderAsync(HttpMethod.Post, YaptimYolu(), sahip, fabrika, new { kimlik = $"h:{tekrarli.Id}" })).StatusCode);
        Assert.Equal(HttpStatusCode.Conflict, (await GonderAsync(HttpMethod.Post, YaptimYolu(), sahip, fabrika, new { kimlik = $"h:{tekrarli.Id}", geri = true })).StatusCode);
        Assert.Equal(HttpStatusCode.Conflict, (await GonderAsync(HttpMethod.Post, YaptimYolu(), sahip, fabrika, new { kimlik = $"h:{acik.Id}", geri = true })).StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, (await GonderAsync(HttpMethod.Post, YaptimYolu(), sahip, fabrika, new { kimlik = $"h:{Guid.NewGuid()}" })).StatusCode);
    }

    // Carrying an item to the next day (E2)

    private const string Yarin = "2026-11-10";

    private static string DevretYolu(string tarih = BugunMetni) => $"/api/gun/{tarih}/devret";

    [Fact]
    public async Task Devret_AReminderIsSnoozedToTomorrow_AtItsOwnHour()
    {
        var (fabrika, sahip) = await HazirlaAsync();
        var h = await HatirlaticiEkleAsync("Eczane", BugunGunu, new TimeOnly(16, 30));

        var yanit = await GonderAsync(HttpMethod.Post, DevretYolu(), sahip, fabrika, new { kimlik = $"h:{h.Id}" });

        Assert.Equal(HttpStatusCode.OK, yanit.StatusCode);
        var oge = (await OkuAsync(yanit)).GetProperty("oge");
        Assert.Equal(($"h:{h.Id}", Yarin, "16:30"), (oge.GetProperty("kimlik").GetString(), oge.GetProperty("tarih").GetString(), oge.GetProperty("saat").GetString()));
        var sonra = await HatirlaticiOkuAsync(h.Id);
        Assert.Equal(HatirlaticiHesap.An(new DateOnly(2026, 11, 10), new TimeOnly(16, 30)), sonra.ErteleAn);
        Assert.Equal(HatirlaticiDurumu.Acik, sonra.Durum);
        // A closed one cannot be snoozed; an unknown one is a 404.
        await GonderAsync(HttpMethod.Post, YaptimYolu(), sahip, fabrika, new { kimlik = $"h:{h.Id}" });
        Assert.Equal(HttpStatusCode.Conflict, (await GonderAsync(HttpMethod.Post, DevretYolu(), sahip, fabrika, new { kimlik = $"h:{h.Id}" })).StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, (await GonderAsync(HttpMethod.Post, DevretYolu(), sahip, fabrika, new { kimlik = $"h:{Guid.NewGuid()}" })).StatusCode);
    }

    [Fact]
    public async Task Devret_AnEventAndABadIdAreRefused_AndTheBrainIsNotAsked()
    {
        var (fabrika, sahip) = await HazirlaAsync();

        foreach (var kimlik in new[] { $"e:{Guid.NewGuid()}", "x:1", "a3f09c", "h:degil-guid" })
            Assert.Equal(HttpStatusCode.BadRequest, (await GonderAsync(HttpMethod.Post, DevretYolu(), sahip, fabrika, new { kimlik })).StatusCode);
        Assert.Equal(HttpStatusCode.BadRequest, (await GonderAsync(HttpMethod.Post, DevretYolu("dun"), sahip, fabrika, new { kimlik = $"m:{Guid.NewGuid()}" })).StatusCode);
        Assert.Equal(HttpStatusCode.BadRequest, (await GonderAsync(HttpMethod.Post, DevretYolu(), sahip, fabrika, new { })).StatusCode);

        Assert.Equal(0, YapilacakSayisi());
    }

    // The chain: to-do or task -> reminder

    [Fact]
    public async Task Chain_ATickedToDoClosesItsOneOffReminder_AndTheTaskItFinishedTakesTheTaskReminderToo()
    {
        var (fabrika, sahip) = await HazirlaAsync();
        var y = await YapilacakEkleAsync("Girişi bitir", gorev: "uye-girisi", tahmin: 30);
        var yapilacagaBagli = await HatirlaticiEkleAsync("Girişi hatırlat", BugunGunu, new TimeOnly(14, 0), maddeId: y.Id.ToString());
        var gorevHatirlaticisi = await HatirlaticiEkleAsync("Üye girişi hatırlat", BugunGunu, new TimeOnly(17, 0), gorev: "uye-girisi");
        var baskaYapilacak = await YapilacakEkleAsync("Başka iş");
        var ilgisiz = await HatirlaticiEkleAsync("Başka iş", BugunGunu, new TimeOnly(18, 0), maddeId: baskaYapilacak.Id.ToString());

        var yanit = await GonderAsync(HttpMethod.Post, YaptimYolu(), sahip, fabrika, new { kimlik = $"m:{y.Id}" });

        Assert.Equal(HttpStatusCode.OK, yanit.StatusCode);
        var govde = await OkuAsync(yanit);
        var zincir = govde.GetProperty("zincir").EnumerateArray().Select(z => z.GetString()).ToList();
        Assert.Equal("g:uye-girisi", zincir[0]);
        Assert.Equivalent(new[] { $"h:{yapilacagaBagli.Id}", $"h:{gorevHatirlaticisi.Id}" }, zincir.Skip(1));
        Assert.Equal(JsonValueKind.Null, govde.GetProperty("zincirHatasi").ValueKind);
        Assert.Equal(HatirlaticiDurumu.Tamam, (await HatirlaticiOkuAsync(yapilacagaBagli.Id)).Durum);
        Assert.Equal(HatirlaticiDurumu.Tamam, (await HatirlaticiOkuAsync(gorevHatirlaticisi.Id)).Durum);
        // The reminder of another to-do is not touched.
        Assert.Equal(HatirlaticiDurumu.Acik, (await HatirlaticiOkuAsync(ilgisiz.Id)).Durum);
        // The weekly summary counts the two as "yaptım".
        await using var db = YeniDb();
        Assert.Equal(2, await db.HatirlaticiOlaylari.CountAsync(o => o.Tur == HatirlaticiOlayTuru.Yapildi, Ct));
    }

    [Fact]
    public async Task Chain_ARepeatingReminderTiedToAToDo_CountsTodaysTurnAsDone_AndTheNextTurnStaysOpen()
    {
        var (fabrika, sahip) = await HazirlaAsync();
        var y = await YapilacakEkleAsync("Rapor", tahmin: 30);
        var gunluk = await HatirlaticiEkleAsync("Rapor her gün", BugunGunu, new TimeOnly(14, 0), Tekrar.Gunluk, maddeId: y.Id.ToString());
        var bugunkuTur = (await HatirlaticiOkuAsync(gunluk.Id)).SonrakiAn;
        var tek = await HatirlaticiEkleAsync("Rapor bir kez", BugunGunu, new TimeOnly(15, 0), maddeId: y.Id.ToString());

        var yanit = await GonderAsync(HttpMethod.Post, YaptimYolu(), sahip, fabrika, new { kimlik = $"m:{y.Id}" });

        Assert.Equal(HttpStatusCode.OK, yanit.StatusCode);
        Assert.Contains($"h:{gunluk.Id}", (await OkuAsync(yanit)).GetProperty("zincir").EnumerateArray().Select(z => z.GetString()));
        // Today's turn is done, the reminder is not: it is open, one day further. The one-off closed.
        var sonra = await HatirlaticiOkuAsync(gunluk.Id);
        Assert.Equal(HatirlaticiDurumu.Acik, sonra.Durum);
        Assert.Equal(bugunkuTur.AddDays(1), sonra.SonrakiAn);
        Assert.Equal(HatirlaticiDurumu.Tamam, (await HatirlaticiOkuAsync(tek.Id)).Durum);
        // The turn is counted once, and the task is not touched (the to-do has none).
        await using (var db = YeniDb())
            Assert.Equal(1, await db.HatirlaticiOlaylari.CountAsync(o => o.HatirlaticiId == gunluk.Id && o.Tur == HatirlaticiOlayTuru.Yapildi, Ct));
        Assert.Equal(0, BeyinCagrisi("gorev", "bitir"));

        // Tomorrow's list has the next turn, open and on its own row (the to-do is of today).
        var yarin = await OkuAsync(await GonderAsync(HttpMethod.Get, $"/api/gun/{Yarin}", sahip, fabrika));
        var satir = yarin.GetProperty("ogeler").EnumerateArray().Single(o => o.GetProperty("kimlik").GetString() == $"h:{gunluk.Id}");
        Assert.Equal("acik", satir.GetProperty("durum").GetString());
        Assert.Equal("14:00", satir.GetProperty("saat").GetString());
    }

    [Fact]
    public async Task Chain_AFinishedTaskEndsTheRepeatingRemindersTiedToIt_FromTheTaskRowAndFromAToDoTiedToIt()
    {
        var (fabrika, sahip) = await HazirlaAsync();
        var birinci = await HatirlaticiEkleAsync("Üye girişi her gün", BugunGunu, new TimeOnly(17, 0), Tekrar.Gunluk, gorev: "uye-girisi");
        var ikinci = await HatirlaticiEkleAsync("Üye girişi her hafta", BugunGunu, new TimeOnly(18, 0), Tekrar.Haftalik, gorev: "uye-girisi");

        // The task row's "yaptım".
        var gorevSatiri = await GonderAsync(HttpMethod.Post, YaptimYolu(), sahip, fabrika, new { kimlik = "g:uye-girisi" });
        Assert.Equal(HttpStatusCode.OK, gorevSatiri.StatusCode);
        Assert.Equivalent(new[] { $"h:{birinci.Id}", $"h:{ikinci.Id}" }, (await OkuAsync(gorevSatiri)).GetProperty("zincir").EnumerateArray().Select(z => z.GetString()));
        Assert.Equal(HatirlaticiDurumu.Tamam, (await HatirlaticiOkuAsync(birinci.Id)).Durum);
        Assert.Equal(HatirlaticiDurumu.Tamam, (await HatirlaticiOkuAsync(ikinci.Id)).Durum);

        // A to-do tied to the task: ticking it finishes the task, and the repeating reminder of the task ends (the one of the to-do only moves on).
        var y = await YapilacakEkleAsync("Yine girişi bitir", gorev: "uye-girisi");
        var gorevinki = await HatirlaticiEkleAsync("Yine her gün", BugunGunu, new TimeOnly(19, 0), Tekrar.Gunluk, gorev: "uye-girisi");
        var yapilacaginki = await HatirlaticiEkleAsync("Yapılacak her gün", BugunGunu, new TimeOnly(20, 0), Tekrar.Gunluk, maddeId: y.Id.ToString());
        var onceki = (await HatirlaticiOkuAsync(yapilacaginki.Id)).SonrakiAn;

        Assert.Equal(HttpStatusCode.OK, (await GonderAsync(HttpMethod.Post, YaptimYolu(), sahip, fabrika, new { kimlik = $"m:{y.Id}" })).StatusCode);

        Assert.Equal(HatirlaticiDurumu.Tamam, (await HatirlaticiOkuAsync(gorevinki.Id)).Durum);
        var devam = await HatirlaticiOkuAsync(yapilacaginki.Id);
        Assert.Equal(HatirlaticiDurumu.Acik, devam.Durum);
        Assert.Equal(onceki.AddDays(1), devam.SonrakiAn);
    }

    [Fact]
    public async Task Chain_UntickingDoesNotTouchTheReminder()
    {
        var (fabrika, sahip) = await HazirlaAsync();
        var y = await YapilacakEkleAsync("Rapor", durum: YapilacakDurumu.Yapildi);
        var h = await HatirlaticiEkleAsync("Rapor hatırlat", BugunGunu, new TimeOnly(14, 0), maddeId: y.Id.ToString());

        Assert.Equal(HttpStatusCode.OK, (await GonderAsync(HttpMethod.Post, YaptimYolu(), sahip, fabrika, new { kimlik = $"m:{y.Id}", geri = true })).StatusCode);

        Assert.Equal(YapilacakDurumu.Acik, (await YapilacakOkuAsync(y.Id)).Durum);
        Assert.Equal(HatirlaticiDurumu.Acik, (await HatirlaticiOkuAsync(h.Id)).Durum);
    }

    // The chain: reminder -> to-do or task

    [Fact]
    public async Task Chain_AReminderDoneTicksItsToDo_AndFinishesItsTaskWhenTheToDoIsTiedToOne()
    {
        var (fabrika, sahip) = await HazirlaAsync();
        var sade = await YapilacakEkleAsync("Rapor");
        var gorevli = await YapilacakEkleAsync("Girişi bitir", gorev: "uye-girisi");
        var sadeninki = await HatirlaticiEkleAsync("Rapor", BugunGunu, new TimeOnly(14, 0), maddeId: sade.Id.ToString());
        var gorevlininki = await HatirlaticiEkleAsync("Giriş", BugunGunu, new TimeOnly(17, 0), maddeId: gorevli.Id.ToString());

        var ilk = await OkuAsync(await GonderAsync(HttpMethod.Post, YaptimYolu(), sahip, fabrika, new { kimlik = $"h:{sadeninki.Id}" }));
        Assert.Equal([$"m:{sade.Id}"], ilk.GetProperty("zincir").EnumerateArray().Select(z => z.GetString()));
        Assert.Equal(YapilacakDurumu.Yapildi, (await YapilacakOkuAsync(sade.Id)).Durum);
        Assert.Equal(0, BeyinCagrisi("gorev", "bitir"));

        var ikinci = await OkuAsync(await GonderAsync(HttpMethod.Post, YaptimYolu(), sahip, fabrika, new { kimlik = $"h:{gorevlininki.Id}" }));
        Assert.Equal([$"m:{gorevli.Id}", "g:uye-girisi"], ikinci.GetProperty("zincir").EnumerateArray().Select(z => z.GetString()));
        Assert.Equal(YapilacakDurumu.Yapildi, (await YapilacakOkuAsync(gorevli.Id)).Durum);
        Assert.Equal("uye-girisi", Argumanlar(Beyin, "gorev", "bitir")[^1]);
    }

    [Fact]
    public async Task Chain_ARepeatingReminderTicksOnlyTheToDoOfItsOwnDay_AndNeverFinishesATask()
    {
        var (fabrika, sahip) = await HazirlaAsync();
        var bugunku = await YapilacakEkleAsync("Bugünün işi");
        var dunku = await YapilacakEkleAsync("Dünün işi", BugunGunu.AddDays(-3));
        var gorevli = await YapilacakEkleAsync("Girişi bitir", gorev: "uye-girisi");
        var birinci = await HatirlaticiEkleAsync("Bugün", BugunGunu, new TimeOnly(14, 0), Tekrar.Gunluk, maddeId: bugunku.Id.ToString());
        var ikinci = await HatirlaticiEkleAsync("Dün", BugunGunu, new TimeOnly(15, 0), Tekrar.Gunluk, maddeId: dunku.Id.ToString());
        var ucuncu = await HatirlaticiEkleAsync("Görevli", BugunGunu, new TimeOnly(17, 0), Tekrar.Gunluk, maddeId: gorevli.Id.ToString());

        Assert.Equal([$"m:{bugunku.Id}"], (await OkuAsync(await GonderAsync(HttpMethod.Post, YaptimYolu(), sahip, fabrika, new { kimlik = $"h:{birinci.Id}" }))).GetProperty("zincir").EnumerateArray().Select(z => z.GetString()));
        Assert.Empty((await OkuAsync(await GonderAsync(HttpMethod.Post, YaptimYolu(), sahip, fabrika, new { kimlik = $"h:{ikinci.Id}" }))).GetProperty("zincir").EnumerateArray());
        // The to-do tied to a task of today is ticked, the task is not finished: a repeating reminder never ends it.
        Assert.Equal([$"m:{gorevli.Id}"], (await OkuAsync(await GonderAsync(HttpMethod.Post, YaptimYolu(), sahip, fabrika, new { kimlik = $"h:{ucuncu.Id}" }))).GetProperty("zincir").EnumerateArray().Select(z => z.GetString()));

        Assert.Equal(YapilacakDurumu.Yapildi, (await YapilacakOkuAsync(bugunku.Id)).Durum);
        Assert.Equal(YapilacakDurumu.Acik, (await YapilacakOkuAsync(dunku.Id)).Durum);
        Assert.Equal(YapilacakDurumu.Yapildi, (await YapilacakOkuAsync(gorevli.Id)).Durum);
        Assert.Equal(0, BeyinCagrisi("gorev", "bitir"));
        // All three counted their turn: they are open, one day further.
        foreach (var h in new[] { birinci, ikinci, ucuncu })
            Assert.Equal(HatirlaticiDurumu.Acik, (await HatirlaticiOkuAsync(h.Id)).Durum);
    }

    // The repeat guard

    [Fact]
    public async Task Idempotency_AddTickAndCarry_SentTwiceUnderOneKey_AreAppliedOnce_AndTheSecondGetsTheFirstAnswer()
    {
        var (fabrika, sahip) = await HazirlaAsync();
        var gunluk = await HatirlaticiEkleAsync("Spor", BugunGunu, new TimeOnly(19, 0), Tekrar.Gunluk);
        var ilkTur = (await HatirlaticiOkuAsync(gunluk.Id)).SonrakiAn;
        var tasinacak = await YapilacakEkleAsync("Taşınacak");
        var once = YapilacakSayisi();

        // Add: one row.
        var ekle = Anahtar();
        var e1 = await AnahtarliGonderAsync(HttpMethod.Post, $"/api/gun/{BugunMetni}/ogeler", sahip, fabrika, new { baslik = "Bir kez" }, ekle);
        var e2 = await AnahtarliGonderAsync(HttpMethod.Post, $"/api/gun/{BugunMetni}/ogeler", sahip, fabrika, new { baslik = "Bir kez" }, ekle);
        Assert.Equal(HttpStatusCode.OK, e1.StatusCode);
        Assert.Equal(await e1.Content.ReadAsStringAsync(Ct), await e2.Content.ReadAsStringAsync(Ct));
        Assert.False(e1.Headers.Contains("Idempotent-Replayed"));
        Assert.Equal("true", e2.Headers.GetValues("Idempotent-Replayed").Single());
        Assert.Equal(once + 1, YapilacakSayisi());

        // Tick: a repeating reminder's turn is counted once (a second real run would move it a second day on).
        var yaptim = Anahtar();
        var y1 = await AnahtarliGonderAsync(HttpMethod.Post, YaptimYolu(), sahip, fabrika, new { kimlik = $"h:{gunluk.Id}" }, yaptim);
        var y2 = await AnahtarliGonderAsync(HttpMethod.Post, YaptimYolu(), sahip, fabrika, new { kimlik = $"h:{gunluk.Id}" }, yaptim);
        Assert.Equal(HttpStatusCode.OK, y1.StatusCode);
        Assert.Equal(await y1.Content.ReadAsStringAsync(Ct), await y2.Content.ReadAsStringAsync(Ct));
        Assert.Equal("true", y2.Headers.GetValues("Idempotent-Replayed").Single());
        Assert.Equal(ilkTur.AddDays(1), (await HatirlaticiOkuAsync(gunluk.Id)).SonrakiAn);
        await using (var db = YeniDb())
            Assert.Equal(1, await db.HatirlaticiOlaylari.CountAsync(o => o.HatirlaticiId == gunluk.Id && o.Tur == HatirlaticiOlayTuru.Yapildi, Ct));

        // Carry: the to-do moves one day, once (a second real run would be refused: it is already on that day).
        var devret = Anahtar();
        var d1 = await AnahtarliGonderAsync(HttpMethod.Post, DevretYolu(), sahip, fabrika, new { kimlik = $"m:{tasinacak.Id}" }, devret);
        var d2 = await AnahtarliGonderAsync(HttpMethod.Post, DevretYolu(), sahip, fabrika, new { kimlik = $"m:{tasinacak.Id}" }, devret);
        Assert.Equal(HttpStatusCode.OK, d1.StatusCode);
        Assert.Equal(HttpStatusCode.OK, d2.StatusCode);
        Assert.Equal(await d1.Content.ReadAsStringAsync(Ct), await d2.Content.ReadAsStringAsync(Ct));
        Assert.Equal("true", d2.Headers.GetValues("Idempotent-Replayed").Single());
        Assert.Equal(new DateOnly(2026, 11, 10), (await YapilacakOkuAsync(tasinacak.Id)).Gun);
    }

    [Fact]
    public async Task Idempotency_AToDoTickedTwiceUnderOneKey_FinishesTheTaskOnce()
    {
        var (fabrika, sahip) = await HazirlaAsync();
        var y = await YapilacakEkleAsync("Girişi bitir", gorev: "uye-girisi");
        var anahtar = Anahtar();

        var birinci = await AnahtarliGonderAsync(HttpMethod.Post, YaptimYolu(), sahip, fabrika, new { kimlik = $"m:{y.Id}", sureDk = 25 }, anahtar);
        var ikinci = await AnahtarliGonderAsync(HttpMethod.Post, YaptimYolu(), sahip, fabrika, new { kimlik = $"m:{y.Id}", sureDk = 25 }, anahtar);

        Assert.Equal(HttpStatusCode.OK, birinci.StatusCode);
        Assert.Equal("true", ikinci.Headers.GetValues("Idempotent-Replayed").Single());
        Assert.Equal(1, BeyinCagrisi("gorev", "bitir"));
        Assert.Equal(25, (await YapilacakOkuAsync(y.Id)).GercekSureDk);
    }

    [Fact]
    public async Task Idempotency_WithoutAKey_EveryRequestRuns_LikeTheWebDoes()
    {
        var (fabrika, sahip) = await HazirlaAsync();
        await using var db = YeniDb();
        var oncekiKayit = await db.BeyinIslemleri.CountAsync(Ct);

        await GonderAsync(HttpMethod.Post, $"/api/gun/{BugunMetni}/ogeler", sahip, fabrika, new { baslik = "Anahtarsız" });
        await GonderAsync(HttpMethod.Post, $"/api/gun/{BugunMetni}/ogeler", sahip, fabrika, new { baslik = "Anahtarsız" });

        Assert.Equal(2, YapilacakSayisi());
        Assert.Equal(oncekiKayit, await db.BeyinIslemleri.CountAsync(Ct));
    }

    [Fact]
    public async Task Idempotency_TheSameKeyWithOtherInput_Is422_AndNothingNewIsWritten()
    {
        var (fabrika, sahip) = await HazirlaAsync();
        var y = await YapilacakEkleAsync("Rapor");
        var anahtar = Anahtar();
        await AnahtarliGonderAsync(HttpMethod.Post, $"/api/gun/{BugunMetni}/ogeler", sahip, fabrika, new { baslik = "Birinci" }, anahtar);

        var baskaBaslik = await AnahtarliGonderAsync(HttpMethod.Post, $"/api/gun/{BugunMetni}/ogeler", sahip, fabrika, new { baslik = "İkinci" }, anahtar);
        var baskaGun = await AnahtarliGonderAsync(HttpMethod.Post, $"/api/gun/{Yarin}/ogeler", sahip, fabrika, new { baslik = "Birinci" }, anahtar);
        var baskaIslem = await AnahtarliGonderAsync(HttpMethod.Post, YaptimYolu(), sahip, fabrika, new { kimlik = $"m:{y.Id}" }, anahtar);

        Assert.Equal(HttpStatusCode.UnprocessableEntity, baskaBaslik.StatusCode);
        Assert.Equal(HttpStatusCode.UnprocessableEntity, baskaGun.StatusCode);
        Assert.Equal(HttpStatusCode.UnprocessableEntity, baskaIslem.StatusCode);
        Assert.Equal(2, YapilacakSayisi());
        Assert.Equal(YapilacakDurumu.Acik, (await YapilacakOkuAsync(y.Id)).Durum);
    }

    [Fact]
    public async Task Idempotency_TheKeyBelongsToTheUser_TwoUsersMayUseTheSameString()
    {
        var (fabrika, sahip) = await HazirlaAsync();
        var asistan = await GirisAsync(UygulamaFabrikasi.AsistanEposta, fabrika);
        await IzinAsync(sahip, "plan.yaz", fabrika);
        var anahtar = Anahtar();
        try
        {
            var a = await AnahtarliGonderAsync(HttpMethod.Post, $"/api/gun/{BugunMetni}/ogeler", sahip, fabrika, new { baslik = "İş" }, anahtar);
            var b = await AnahtarliGonderAsync(HttpMethod.Post, $"/api/gun/{BugunMetni}/ogeler", asistan, fabrika, new { baslik = "İş" }, anahtar);

            Assert.Equal(HttpStatusCode.OK, a.StatusCode);
            Assert.Equal(HttpStatusCode.OK, b.StatusCode);
            Assert.False(b.Headers.Contains("Idempotent-Replayed"));
            Assert.Equal(2, YapilacakSayisi());
        }
        finally
        {
            await IzinKapatAsync(sahip, "plan.yaz", fabrika);
        }
    }

    [Theory]
    [InlineData("a b")]
    [InlineData("a/b")]
    [InlineData("-baslayamaz")]
    [InlineData("kkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkk")]
    public async Task Idempotency_ABadKey_Is400_AndNothingRuns(string anahtar)
    {
        var (fabrika, sahip) = await HazirlaAsync();

        var yanit = await AnahtarliGonderAsync(HttpMethod.Post, $"/api/gun/{BugunMetni}/ogeler", sahip, fabrika, new { baslik = "İş" }, anahtar);

        Assert.Equal(HttpStatusCode.BadRequest, yanit.StatusCode);
        Assert.Equal(0, YapilacakSayisi());
    }

    [Fact]
    public async Task Idempotency_ARefusedWrite_IsNotKept_SoTheSameKeyCanBeTriedAgain()
    {
        var (fabrika, sahip) = await HazirlaAsync();
        var gelecek = new Yapilacak { Baslik = "Henüz yok", Gun = BugunGunu };
        var anahtar = Anahtar();

        // The to-do is not there yet: 404, and the key is not kept.
        var red = await AnahtarliGonderAsync(HttpMethod.Post, YaptimYolu(), sahip, fabrika, new { kimlik = $"m:{gelecek.Id}" }, anahtar);
        await using (var db = YeniDb())
        {
            Assert.DoesNotContain(await db.BeyinIslemleri.ToListAsync(Ct), i => i.Anahtar == anahtar);
            db.Yapilacaklar.Add(gelecek);
            await db.SaveChangesAsync(Ct);
        }

        // It exists now: the same key runs, and then replays.
        var tekrar = await AnahtarliGonderAsync(HttpMethod.Post, YaptimYolu(), sahip, fabrika, new { kimlik = $"m:{gelecek.Id}" }, anahtar);
        var yineTekrar = await AnahtarliGonderAsync(HttpMethod.Post, YaptimYolu(), sahip, fabrika, new { kimlik = $"m:{gelecek.Id}" }, anahtar);

        Assert.Equal(HttpStatusCode.NotFound, red.StatusCode);
        Assert.Equal(HttpStatusCode.OK, tekrar.StatusCode);
        Assert.False(tekrar.Headers.Contains("Idempotent-Replayed"));
        Assert.Equal("true", yineTekrar.Headers.GetValues("Idempotent-Replayed").Single());
        Assert.Equal(YapilacakDurumu.Yapildi, (await YapilacakOkuAsync(gelecek.Id)).Durum);
    }

    [Fact]
    public async Task Idempotency_BadInput_Is400WithTheFieldName_AndNothingIsKeptUnderTheKey()
    {
        var (fabrika, sahip) = await HazirlaAsync();
        var anahtar = Anahtar();

        var yanit = await AnahtarliGonderAsync(HttpMethod.Post, $"/api/gun/{BugunMetni}/ogeler", sahip, fabrika, new { baslik = "", tahminDk = 5000 }, anahtar);

        Assert.Equal(HttpStatusCode.BadRequest, yanit.StatusCode);
        await using var db = YeniDb();
        Assert.DoesNotContain(await db.BeyinIslemleri.ToListAsync(Ct), i => i.Anahtar == anahtar);
        Assert.Equal(0, YapilacakSayisi());
    }

    [Fact]
    public async Task Idempotency_TwoRequestsAtOnceUnderOneKey_RunOnce()
    {
        var (fabrika, sahip) = await HazirlaAsync();
        // The brain is slow, so that the second request meets the first one's claim while it still runs.
        Beyin.Gecikme(1.5);
        var y = await YapilacakEkleAsync("Girişi bitir", gorev: "uye-girisi");
        var anahtar = Anahtar();

        var yanitlar = await Task.WhenAll(
            AnahtarliGonderAsync(HttpMethod.Post, YaptimYolu(), sahip, fabrika, new { kimlik = $"m:{y.Id}" }, anahtar),
            AnahtarliGonderAsync(HttpMethod.Post, YaptimYolu(), sahip, fabrika, new { kimlik = $"m:{y.Id}" }, anahtar));

        // One ran. The other either met the claim while it ran (409) or came after it finished (the same answer).
        Assert.Equal(1, BeyinCagrisi("gorev", "bitir"));
        Assert.Contains(yanitlar, r => r.StatusCode == HttpStatusCode.OK);
        Assert.All(yanitlar, r => Assert.Contains(r.StatusCode, new[] { HttpStatusCode.OK, HttpStatusCode.Conflict }));

        // And once it is done, the key replays.
        var sonra = await AnahtarliGonderAsync(HttpMethod.Post, YaptimYolu(), sahip, fabrika, new { kimlik = $"m:{y.Id}" }, anahtar);
        Assert.Equal(HttpStatusCode.OK, sonra.StatusCode);
        Assert.Equal("true", sonra.Headers.GetValues("Idempotent-Replayed").Single());
        Assert.Equal(1, BeyinCagrisi("gorev", "bitir"));
    }
}
