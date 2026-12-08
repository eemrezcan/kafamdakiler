using System.Net;
using System.Text.Json;
using Kafamdakiler.Aliskanliklar;
using Kafamdakiler.Hatirlaticilar;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.EntityFrameworkCore;

namespace Kafamdakiler.Tests;

// The one "yaptım" of the day view (K-0024, sözleşme §1.1) and the chain between a task and its reminder (§1.2), through the whole app
// with a fake brain: the id's prefix decides where it goes, what is tied together closes together (both ways, and from every old
// route too), a failed step of the chain never undoes the first, and a repeated request is applied once.
public sealed class GunYaptimApiTests(UygulamaFabrikasi uygulama) : GunTestTabani(uygulama), IClassFixture<UygulamaFabrikasi>
{
    private const string Rapor = "a3f09c";

    private static string YaptimYolu(string tarih = BugunMetni) => $"/api/gun/{tarih}/yaptim";

    private async Task<(WebApplicationFactory<Program> Fabrika, string Sahip)> HazirlaAsync()
    {
        await GunTemizleAsync();
        var fabrika = GunFabrikasi();
        Beyin.Cikti("gun goster", GunJson(BugunMetni, [Madde(Rapor, "Rapor yaz", durum: "yapildi", tahmin: 30), Madde("g:uye-girisi", "Üye girişi", gorev: "uye-girisi")]));
        Beyin.Cikti("gun isaretle", IsaretlendiJson(BugunMetni, Madde(Rapor, "Rapor yaz", "yapildi", 30)));
        Beyin.Cikti("gorev bitir", """{"yol": "projects/kitap-kulubu/gorevler/uye-girisi.md", "kimlik": "uye-girisi", "degisen": ["durum"]}""");
        Beyin.Cikti("gorev liste", GorevListesi);
        return (fabrika, await GirisAsync(UygulamaFabrikasi.SahipEposta, fabrika));
    }

    private static string[] Argumanlar(SahteBeyin beyin, string komut, string alt) =>
        beyin.Cagrilar().Select(SahteBeyin.Argumanlar).Single(a => a[0] == komut && a[1] == alt);

    // Prefix routing

    // The chain: item or task -> reminder

    // The chain: reminder -> item or task

    // The old routes run the chain too

    // Idempotency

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

    private async Task<(WebApplicationFactory<Program> Fabrika, string Sahip)> DevretHazirlaAsync()
    {
        var (fabrika, sahip) = await HazirlaAsync();
        // The brain's answers: the item carried to tomorrow, the item made for a task tomorrow, and tomorrow's plan with both in it.
        Beyin.Cikti("gun devret", $$"""{"tarih": "{{BugunMetni}}", "devredilen_gun": "{{Yarin}}", "madde": {{Madde("e1e1e1", "Rapor yaz ~30dk", tahmin: 30)}}}""");
        Beyin.Cikti("gun ekle", $$"""{"tarih": "{{Yarin}}", "madde": {{Madde("e2e2e2", "Üye girişi", gorev: "uye-girisi")}}, "tahmin_onerisi": null}""");
        Beyin.CiktiTarihli("gun goster", Yarin, GunJson(Yarin, [Madde("e1e1e1", "Rapor yaz ~30dk", tahmin: 30), Madde("e2e2e2", "Üye girişi", gorev: "uye-girisi")]));
        return (fabrika, sahip);
    }

    [Fact]
    public async Task Devret_AReminderIsSnoozedToTomorrow_AtItsOwnHour()
    {
        var (fabrika, sahip) = await DevretHazirlaAsync();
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
        var (fabrika, sahip) = await DevretHazirlaAsync();

        foreach (var kimlik in new[] { $"e:{Guid.NewGuid()}", "x:1", "a3f09c", "h:degil-guid" })
            Assert.Equal(HttpStatusCode.BadRequest, (await GonderAsync(HttpMethod.Post, DevretYolu(), sahip, fabrika, new { kimlik })).StatusCode);
        Assert.Equal(HttpStatusCode.BadRequest, (await GonderAsync(HttpMethod.Post, DevretYolu("dun"), sahip, fabrika, new { kimlik = $"m:{Rapor}" })).StatusCode);
        Assert.Equal(HttpStatusCode.BadRequest, (await GonderAsync(HttpMethod.Post, DevretYolu(), sahip, fabrika, new { })).StatusCode);

        Assert.Equal(0, BeyinCagrisi("gun", "devret") + YapilacakSayisi());
    }

}
