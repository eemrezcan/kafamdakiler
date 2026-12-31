using System.Net;
using Kafamdakiler.Brifing;
using Microsoft.Extensions.DependencyInjection;

namespace Kafamdakiler.Tests;

// The calendar in the morning briefing (K2.7): today's events go into its input and its cards.
public sealed class TakvimBrifingTests(UygulamaFabrikasi uygulama) : TakvimTestTabani(uygulama), IClassFixture<UygulamaFabrikasi>
{
    private async Task<BrifingGirdisi> GirdiAsync(Microsoft.AspNetCore.Mvc.Testing.WebApplicationFactory<Program> fabrika)
    {
        using var kapsam = fabrika.Services.CreateScope();
        var sonuc = await kapsam.ServiceProvider.GetRequiredService<BrifingGirdiOkuyucu>().OkuAsync(Bugun, Ct);
        return sonuc.Girdi ?? throw new InvalidOperationException(sonuc.Mesaj);
    }

    [Fact]
    public async Task TheBriefingsInput_HoldsTodaysEvents_AllDayFirst_ThenByTheClock_AndNotOtherDays()
    {
        await TemizleAsync();
        var fabrika = Fabrika();
        await EtkinlikEkleAsync("Öğleden sonra", IstAn(2026, 11, 7, 14), IstAn(2026, 11, 7, 15));
        await EtkinlikEkleAsync("Sabah", IstAn(2026, 11, 7, 9, 30), IstAn(2026, 11, 7, 10, 15));
        await TumGunEtkinligiEkleAsync("Tatil", Bugun, Bugun);
        await EtkinlikEkleAsync("Dünkü", IstAn(2026, 11, 6, 10), IstAn(2026, 11, 6, 11));
        await EtkinlikEkleAsync("Yarınki", IstAn(2026, 11, 8, 10), IstAn(2026, 11, 8, 11));
        await EtkinlikEkleAsync("Gece 04:59", IstAn(2026, 11, 7, 4, 59), IstAn(2026, 11, 7, 5, 30));

        var girdi = await GirdiAsync(fabrika);

        Assert.Equal(["Tatil", "Sabah", "Öğleden sonra"], girdi.Takvim.Select(t => t.Baslik));
        Assert.Equal(["Tüm gün", "09:30–10:15", "14:00–15:00"], girdi.Takvim.Select(t => t.Saat));
        Assert.False(girdi.Bos);
        Assert.Contains("takvim", girdi.DesteklenenTurler());
        Assert.Contains("Sabah", girdi.Metin());
        Assert.Equal(girdi.Takvim.Select(t => t.Kimlik).Order(), girdi.Havuz("takvim").Order());
    }

    [Fact]
    public async Task TheBriefingsInput_CutsTheEventsAtAFixedNumber()
    {
        await TemizleAsync();
        var fabrika = Fabrika();
        for (var i = 0; i < BrifingGirdiOkuyucu.EnCokTakvim + 5; i++)
            await EtkinlikEkleAsync($"E{i:00}", IstAn(2026, 11, 7, 6, i), IstAn(2026, 11, 7, 6, i + 1));

        var girdi = await GirdiAsync(fabrika);

        Assert.Equal(BrifingGirdiOkuyucu.EnCokTakvim, girdi.Takvim.Count);
        Assert.Equal("E00", girdi.Takvim[0].Baslik);
    }

    [Fact]
    public async Task ADayWithOnlyEvents_IsNotAnEmptyDay_AndTheRulesMakeACalendarCardThatLinksToThem()
    {
        await TemizleAsync();
        var fabrika = Fabrika();
        var e1 = await EtkinlikEkleAsync("Toplantı", IstAn(2026, 11, 7, 10), IstAn(2026, 11, 7, 11));
        var e2 = await EtkinlikEkleAsync("Randevu", IstAn(2026, 11, 7, 15), IstAn(2026, 11, 7, 16));
        var sahip = await GirisAsync(UygulamaFabrikasi.SahipEposta, fabrika);

        var yanit = await GonderAsync(HttpMethod.Get, "/api/brifing/bugun", sahip, fabrika);

        Assert.Equal(HttpStatusCode.OK, yanit.StatusCode);
        var govde = await OkuAsync(yanit);
        Assert.Equal("hesap", govde.GetProperty("yontem").GetString());
        var kart = Assert.Single(govde.GetProperty("kartlar").EnumerateArray(), k => k.GetProperty("tur").GetString() == "takvim");
        Assert.Contains("2 takvim etkinliği", kart.GetProperty("baslik").GetString());
        Assert.Equal(
            new[] { e1.Id.ToString(), e2.Id.ToString() }.Order(),
            kart.GetProperty("bagliKimlikler").EnumerateArray().Select(k => k.GetString()!).Order());
        Assert.Contains("10:00", kart.GetProperty("metin").GetString());
    }

    [Fact]
    public async Task WithNoEventsAndNothingElse_TheBriefingIsStillTheEmptyDayOne()
    {
        await TemizleAsync();
        var fabrika = Fabrika();
        var sahip = await GirisAsync(UygulamaFabrikasi.SahipEposta, fabrika);

        var govde = await OkuAsync(await GonderAsync(HttpMethod.Get, "/api/brifing/bugun", sahip, fabrika));

        var kart = Assert.Single(govde.GetProperty("kartlar").EnumerateArray());
        Assert.Equal("bos", kart.GetProperty("tur").GetString());
    }
}
