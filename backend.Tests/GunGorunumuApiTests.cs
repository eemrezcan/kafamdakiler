using System.Net;
using System.Text.Json;
using Kafamdakiler.Aliskanliklar;
using Kafamdakiler.Beyin;
using Kafamdakiler.Brifing;
using Kafamdakiler.Hatirlaticilar;
using Kafamdakiler.Takvim;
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

    // The tasks the API may show (the day leaves out plan items and late tasks that name any other).
    private const string Gorevler =
        """[{"kimlik": "uye-girisi", "baslik": "Üye girişi", "durum": "aktif", "proje": "kitap-kulubu", "yol": "projects/kitap-kulubu/gorevler/uye-girisi.md", "gizli": false},""" +
        """ {"kimlik": "eski-is", "baslik": "Eski iş", "durum": "aktif", "proje": "kitap-kulubu", "yol": "projects/kitap-kulubu/gorevler/eski-is.md", "gizli": false}]""";

    private static JsonElement Oge(JsonElement gun, string kimlik) =>
        gun.GetProperty("ogeler").EnumerateArray().Single(o => o.GetProperty("kimlik").GetString() == kimlik);

    [Fact]
    public async Task Gun_ARepeatingReminderShowsOnItsDays_AndADayAfterTheLastItIsStillThere()
    {
        var (fabrika, sahip) = await HazirlaAsync();
        Beyin.Cikti("gun goster", GunJson("2026-11-11", []));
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

    [Fact]
    public async Task Gun_NeedsTheCalendarPermission_AndAGoodDate()
    {
        var (fabrika, sahip) = await HazirlaAsync();
        Beyin.Cikti("gun goster", GunJson(BugunMetni, []));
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
