using System.Net;
using System.Text.Json;
using Kafamdakiler.Aliskanliklar;
using Kafamdakiler.Hatirlaticilar;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.EntityFrameworkCore;

namespace Kafamdakiler.Tests;

// A new item of the day with its reminder (K-0024, sözleşme §4) and the reminder shortcut of an item (§2), through the whole app with a
// fake brain: the estimate goes in the brain's own syntax, the reminder is tied to the item that was just written, what is wrong is
// refused before anything is written, and a repeated request is applied once.
public sealed class GunOgeApiTests(UygulamaFabrikasi uygulama) : GunTestTabani(uygulama), IClassFixture<UygulamaFabrikasi>
{
    private const string Yarin = "2026-11-10";
    private const string Yeni = "e1e1e1";

    private async Task<(WebApplicationFactory<Program> Fabrika, string Sahip)> HazirlaAsync()
    {
        await GunTemizleAsync();
        var fabrika = GunFabrikasi();
        Beyin.Cikti("gun ekle", $$"""{"tarih": "{{Yarin}}", "madde": {{Madde(Yeni, "Rapor yaz ~30dk", tahmin: 30)}}, "tahmin_onerisi": null}""");
        Beyin.Cikti("gun goster", GunJson(Yarin, [Madde(Yeni, "Rapor yaz ~30dk", tahmin: 30)]));
        return (fabrika, await GirisAsync(UygulamaFabrikasi.SahipEposta, fabrika));
    }

    private async Task<List<Hatirlatici>> HatirlaticilariOkuAsync()
    {
        await using var db = YeniDb();
        return await db.Hatirlaticilar.AsNoTracking().ToListAsync(Ct);
    }

    // §4

    [Fact]
    public async Task OgeEkle_NeedsThePlanPermission_AndTheReminderPermissionWhenItAsksForAReminder()
    {
        var (fabrika, sahip) = await HazirlaAsync();
        var asistan = await GirisAsync(UygulamaFabrikasi.AsistanEposta, fabrika);
        await IzinKapatAsync(sahip, "plan.yaz", fabrika);
        await IzinKapatAsync(sahip, "hatirlatici.yaz", fabrika);
        var yol = $"/api/gun/{Yarin}/ogeler";
        var duz = new { baslik = "Rapor yaz" };
        var hatirlaticili = new { baslik = "Rapor yaz", hatirlatici = new { tekrar = "yok", saat = "10:00" } };

        Assert.Equal(HttpStatusCode.Unauthorized, (await GonderAsync(HttpMethod.Post, yol, null, fabrika, duz)).StatusCode);
        Assert.Equal(HttpStatusCode.Forbidden, (await GonderAsync(HttpMethod.Post, yol, asistan, fabrika, duz)).StatusCode);
        await IzinAsync(sahip, "plan.yaz", fabrika);
        // Plan permission only: a plain item goes through, one that wants a reminder does not (and nothing is written for it).
        Assert.Equal(HttpStatusCode.Forbidden, (await GonderAsync(HttpMethod.Post, yol, asistan, fabrika, hatirlaticili)).StatusCode);
        Assert.Equal(0, YapilacakSayisi());
        Assert.Equal(HttpStatusCode.OK, (await GonderAsync(HttpMethod.Post, yol, asistan, fabrika, duz)).StatusCode);
        await IzinAsync(sahip, "hatirlatici.yaz", fabrika);
        Assert.Equal(HttpStatusCode.OK, (await GonderAsync(HttpMethod.Post, yol, asistan, fabrika, hatirlaticili)).StatusCode);
        Assert.Single(await HatirlaticilariOkuAsync());
    }

    // §2: the reminder of an item

}
