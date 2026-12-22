using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Text.Json;
using System.Text.RegularExpressions;
using Kafamdakiler.Aliskanliklar;

namespace Kafamdakiler.Tests;

// The whole app: the habit list carries its last 7 days, can be reordered, and a shelf habit lists its sessions.
public class AliskanlikApiTests(UygulamaFabrikasi uygulama) : IClassFixture<UygulamaFabrikasi>
{
    private const string Yol = "/api/aliskanliklar";

    private CancellationToken Ct => TestContext.Current.CancellationToken;

    private static DateOnly Bugun => AliskanlikIslemleri.Bugun();

    private async Task<string> GirisAsync(string eposta = UygulamaFabrikasi.SahipEposta)
    {
        var yanit = await uygulama.CreateClient().PostAsJsonAsync("/api/hesap/login", new { email = eposta, password = UygulamaFabrikasi.Parola }, Ct);
        yanit.EnsureSuccessStatusCode();
        return (await OkuAsync(yanit)).GetProperty("accessToken").GetString()!;
    }

    private async Task<HttpResponseMessage> GonderAsync(HttpMethod yontem, string yol, string? token, object? govde = null)
    {
        using var istek = new HttpRequestMessage(yontem, yol);
        if (token is not null)
            istek.Headers.Authorization = new AuthenticationHeaderValue("Bearer", token);
        if (govde is not null)
            istek.Content = JsonContent.Create(govde);
        return await uygulama.CreateClient().SendAsync(istek, Ct);
    }

    private async Task<JsonElement> OkuAsync(HttpResponseMessage yanit)
    {
        using var json = JsonDocument.Parse(await yanit.Content.ReadAsStringAsync(Ct));
        return json.RootElement.Clone();
    }

    private static object Sayac(string ad, int? sira = null) => new
    {
        ad, tur = "sayac", ikon = "droplet", renk = "blue", olcu = "sayili", gunlukHedef = 8, birim = "bardak", sira,
    };

    private async Task<JsonElement> EkleAsync(string token, object govde)
    {
        var yanit = await GonderAsync(HttpMethod.Post, Yol, token, govde);
        Assert.Equal(HttpStatusCode.Created, yanit.StatusCode);
        return await OkuAsync(yanit);
    }

    private async Task<Guid> SayacEkleAsync(string token, string ad) => (await EkleAsync(token, Sayac(ad))).GetProperty("id").GetGuid();

    private async Task<Guid> RafEkleAsync(string token) => (await EkleAsync(token, new
    {
        ad = "Okuma", tur = "raf", ikon = "book-open", renk = "violet", olcu = "sayili", gunlukHedef = 30, birim = "sayfa", ogeEtiketi = "Kitap",
    })).GetProperty("id").GetGuid();

    private async Task<Guid> KitapEkleAsync(string token, Guid raf, string ad, int? toplam = null)
    {
        var yanit = await GonderAsync(HttpMethod.Post, $"{Yol}/{raf}/ogeler", token, new { ad, toplam, durum = "devam" });
        Assert.Equal(HttpStatusCode.Created, yanit.StatusCode);
        return (await OkuAsync(yanit)).GetProperty("id").GetGuid();
    }

    private async Task OturumEkleAsync(string token, Guid kitap, int bitisKonum, int gunOnce = 0)
    {
        var yanit = await GonderAsync(HttpMethod.Post, $"/api/ogeler/{kitap}/oturumlar", token,
            new { bitisKonum, dakika = 10, baslangicAni = DateTimeOffset.UtcNow.AddDays(-gunOnce) });
        Assert.Equal(HttpStatusCode.Created, yanit.StatusCode);
    }

    private async Task<List<JsonElement>> ListeAsync(string token, bool arsiv = false) =>
        (await OkuAsync(await GonderAsync(HttpMethod.Get, $"{Yol}?arsiv={(arsiv ? "true" : "false")}", token))).EnumerateArray().ToList();

    private async Task<List<Guid>> IdlerAsync(string token) => (await ListeAsync(token)).Select(a => a.GetProperty("id").GetGuid()).ToList();

    private async Task<int> SiraAsync(string token, Guid id) =>
        (await OkuAsync(await GonderAsync(HttpMethod.Get, $"{Yol}/{id}", token))).GetProperty("sira").GetInt32();

    private Task<HttpResponseMessage> SiralaAsync(string? token, object? idler) =>
        GonderAsync(HttpMethod.Put, $"{Yol}/sira", token, new { idler });

    // Last 7 days

    [Fact]
    public async Task SonGunler_IsTheLastSevenDays_AndMatchesTheDaysEndpoint()
    {
        var sahip = await GirisAsync();
        var su = await SayacEkleAsync(sahip, "Su");
        foreach (var (gunOnce, miktar) in new[] { (0, 5), (3, 8), (9, 8) })
            Assert.Equal(HttpStatusCode.OK,
                (await GonderAsync(HttpMethod.Put, $"{Yol}/{su}/kayitlar/{Bugun.AddDays(-gunOnce):yyyy-MM-dd}", sahip, new { miktar, dakika = 2 })).StatusCode);
        var raf = await RafEkleAsync(sahip);
        await OturumEkleAsync(sahip, await KitapEkleAsync(sahip, raf, "Kitap"), 30, gunOnce: 1);
        var bos = await SayacEkleAsync(sahip, "Boş");

        var liste = await ListeAsync(sahip);

        foreach (var id in new[] { su, raf, bos })
        {
            var gunler = await OkuAsync(await GonderAsync(HttpMethod.Get, $"{Yol}/{id}/gunler?baslangic={Bugun.AddDays(-6):yyyy-MM-dd}", sahip));
            var listede = liste.Single(a => a.GetProperty("id").GetGuid() == id).GetProperty("sonGunler");
            var tek = (await OkuAsync(await GonderAsync(HttpMethod.Get, $"{Yol}/{id}", sahip))).GetProperty("sonGunler");

            Assert.Equal(7, listede.GetArrayLength());
            Assert.Equal(Enumerable.Range(0, 7).Select(i => $"{Bugun.AddDays(i - 6):yyyy-MM-dd}"),
                listede.EnumerateArray().Select(g => g.GetProperty("tarih").GetString()));
            Assert.Equal(gunler.GetRawText(), listede.GetRawText());
            Assert.Equal(gunler.GetRawText(), tek.GetRawText());
        }

        var suGunleri = liste.Single(a => a.GetProperty("id").GetGuid() == su).GetProperty("sonGunler");
        Assert.Equal(5m, suGunleri[6].GetProperty("miktar").GetDecimal());
        Assert.Equal(8m, suGunleri[3].GetProperty("miktar").GetDecimal());
    }

    // Order

    [Fact]
    public async Task Sira_LeftOut_AppendsOnPost_AndIsKeptOnPut_SentValueIsWritten()
    {
        var sahip = await GirisAsync();
        var ilk = await SayacEkleAsync(sahip, "Bir");
        var ikinci = await SayacEkleAsync(sahip, "İki");
        var sira = await SiraAsync(sahip, ikinci);
        Assert.Equal(await SiraAsync(sahip, ilk) + 1, sira);
        Assert.Equal(ikinci, (await IdlerAsync(sahip))[^1]);

        Assert.Equal(HttpStatusCode.OK, (await GonderAsync(HttpMethod.Put, $"{Yol}/{ikinci}", sahip, Sayac("İki yeni"))).StatusCode);
        Assert.Equal(sira, await SiraAsync(sahip, ikinci));

        Assert.Equal(HttpStatusCode.OK, (await GonderAsync(HttpMethod.Put, $"{Yol}/{ikinci}", sahip, Sayac("İki", 7000))).StatusCode);
        Assert.Equal(7000, await SiraAsync(sahip, ikinci));
        Assert.Equal(3, (await EkleAsync(sahip, Sayac("Üç", 3))).GetProperty("sira").GetInt32());

        Assert.Equal(HttpStatusCode.BadRequest, (await GonderAsync(HttpMethod.Post, Yol, sahip, Sayac("Eksi", -1))).StatusCode);
    }

    [Fact]
    public async Task Reorder_ShowsInTheList()
    {
        var sahip = await GirisAsync();
        await SayacEkleAsync(sahip, "A");
        await SayacEkleAsync(sahip, "B");
        await SayacEkleAsync(sahip, "C");
        var yeni = await IdlerAsync(sahip);
        yeni.Reverse();

        Assert.Equal(HttpStatusCode.NoContent, (await SiralaAsync(sahip, yeni)).StatusCode);

        Assert.Equal(yeni, await IdlerAsync(sahip));
    }

    [Fact]
    public async Task Reorder_WithAWrongList_Is400_AndChangesNothing()
    {
        var sahip = await GirisAsync();
        await SayacEkleAsync(sahip, "D");
        await SayacEkleAsync(sahip, "E");
        var arsivli = (await EkleAsync(sahip, new
        {
            ad = "Eski", tur = "sayac", ikon = "droplet", renk = "blue", olcu = "evetHayir", arsivlendi = true,
        })).GetProperty("id").GetGuid();
        var once = (await ListeAsync(sahip)).Select(a => (a.GetProperty("id").GetGuid(), a.GetProperty("sira").GetInt32())).ToList();
        var tam = once.Select(a => a.Item1).Reverse().ToList();

        var yanlislar = new List<Guid>?[]
        {
            tam[1..],                               // missing
            [.. tam, Guid.CreateVersion7()],        // one too many
            [.. tam[1..], Guid.CreateVersion7()],   // unknown
            [.. tam, arsivli],                      // archived, on top of the full list
            [.. tam[1..], arsivli],                 // archived, instead of one
            [.. tam[1..], tam[1]],                  // twice
            [],
            null,
        };
        foreach (var idler in yanlislar)
        {
            var yanit = await SiralaAsync(sahip, idler);
            Assert.Equal(HttpStatusCode.BadRequest, yanit.StatusCode);
            Assert.True((await OkuAsync(yanit)).GetProperty("errors").TryGetProperty("idler", out _));
        }

        Assert.Equal(once, (await ListeAsync(sahip)).Select(a => (a.GetProperty("id").GetGuid(), a.GetProperty("sira").GetInt32())));
    }

    // The web form goes through the same operation: a new habit is appended, an edit keeps the place.
    [Fact]
    public async Task WebForm_AppendsANewHabit_AndKeepsItsPlaceOnEdit()
    {
        var sahip = await GirisAsync();
        var onceki = await SayacEkleAsync(sahip, "Önceki");
        var tarayici = await WebOturumu.GirisliAsync(uygulama, UygulamaFabrikasi.SahipEposta, Ct);
        var sayfa = await tarayici.GetStringAsync("/Aliskanliklar/Duzenle?tur=Sayac", Ct);
        var token = Regex.Match(sayfa, "name=\"__RequestVerificationToken\"[^>]*value=\"([^\"]+)\"").Groups[1].Value;
        var ad = "Web " + Guid.NewGuid().ToString("N");
        FormUrlEncodedContent Form(string yeniAd) => new(new Dictionary<string, string>
        {
            ["__RequestVerificationToken"] = token, ["Input.Tur"] = "Sayac", ["Input.Ad"] = yeniAd, ["Input.Ikon"] = "droplet",
            ["Input.Renk"] = "blue", ["Input.Olcu"] = "EvetHayir", ["Input.HedefYonu"] = "EnAz", ["Input.Siklik"] = "HerGun",
        });

        Assert.Equal(HttpStatusCode.Redirect, (await tarayici.PostAsync("/Aliskanliklar/Duzenle", Form(ad), Ct)).StatusCode);
        var eklenen = (await ListeAsync(sahip))[^1];
        Assert.Equal(ad, eklenen.GetProperty("ad").GetString());
        var id = eklenen.GetProperty("id").GetGuid();
        var sira = eklenen.GetProperty("sira").GetInt32();
        Assert.Equal(await SiraAsync(sahip, onceki) + 1, sira);

        Assert.Equal(HttpStatusCode.Redirect, (await tarayici.PostAsync($"/Aliskanliklar/Duzenle/{id}", Form(ad + " 2"), Ct)).StatusCode);
        Assert.Equal(sira, await SiraAsync(sahip, id));
    }

    // Sessions of a habit

    [Fact]
    public async Task HabitSessions_AreNewestFirst_AcrossFinishedAndDroppedItems()
    {
        var sahip = await GirisAsync();
        var raf = await RafEkleAsync(sahip);
        var biten = await KitapEkleAsync(sahip, raf, "Biten", toplam: 20);
        var birakilan = await KitapEkleAsync(sahip, raf, "Bırakılan");
        var suren = await KitapEkleAsync(sahip, raf, "Süren");
        await OturumEkleAsync(sahip, biten, 20, gunOnce: 5);       // reaches the total: finished
        await OturumEkleAsync(sahip, birakilan, 10, gunOnce: 4);
        await OturumEkleAsync(sahip, suren, 5, gunOnce: 3);
        await OturumEkleAsync(sahip, suren, 9, gunOnce: 2);
        await OturumEkleAsync(sahip, suren, 12, gunOnce: 1);
        await OturumEkleAsync(sahip, suren, 15);
        Assert.Equal(HttpStatusCode.OK,
            (await GonderAsync(HttpMethod.Put, $"/api/ogeler/{birakilan}", sahip, new { ad = "Bırakılan", durum = "birakildi" })).StatusCode);

        var varsayilan = (await OkuAsync(await GonderAsync(HttpMethod.Get, $"{Yol}/{raf}/oturumlar", sahip))).EnumerateArray().ToList();
        var hepsi = (await OkuAsync(await GonderAsync(HttpMethod.Get, $"{Yol}/{raf}/oturumlar?adet=50", sahip))).EnumerateArray().ToList();

        Assert.Equal(5, varsayilan.Count);
        Assert.Equal(new[] { 15, 12, 9, 5, 10, 20 }, hepsi.Select(o => o.GetProperty("bitisKonum").GetInt32()));
        Assert.Equal(new[] { "Süren", "Süren", "Süren", "Süren", "Bırakılan", "Biten" }, hepsi.Select(o => o.GetProperty("ogeAd").GetString()));
        Assert.Equal(new[] { true, false, false, false, true, true }, hepsi.Select(o => o.GetProperty("son").GetBoolean()));

        // Every field of OturumDto, with the same values as the item's own list.
        var ogeninki = (await OkuAsync(await GonderAsync(HttpMethod.Get, $"/api/ogeler/{suren}/oturumlar", sahip)))[0];
        foreach (var alan in ogeninki.EnumerateObject())
            Assert.Equal(alan.Value.GetRawText(), hepsi[0].GetProperty(alan.Name).GetRawText());

        Assert.Single((await OkuAsync(await GonderAsync(HttpMethod.Get, $"{Yol}/{raf}/oturumlar?adet=1", sahip))).EnumerateArray());
    }

    [Fact]
    public async Task HabitSessions_RefuseABadCount_AndAreEmptyOrMissingWhereThereIsNoShelf()
    {
        var sahip = await GirisAsync();
        var su = await SayacEkleAsync(sahip, "Sayaç");

        foreach (var adet in new[] { "0", "51", "-1", "iki" })
            Assert.Equal(HttpStatusCode.BadRequest, (await GonderAsync(HttpMethod.Get, $"{Yol}/{su}/oturumlar?adet={adet}", sahip)).StatusCode);

        var bos = await GonderAsync(HttpMethod.Get, $"{Yol}/{su}/oturumlar", sahip);
        Assert.Equal(HttpStatusCode.OK, bos.StatusCode);
        Assert.Equal(0, (await OkuAsync(bos)).GetArrayLength());

        Assert.Equal(HttpStatusCode.NotFound, (await GonderAsync(HttpMethod.Get, $"{Yol}/{Guid.NewGuid()}/oturumlar", sahip)).StatusCode);
    }

    // Permissions (K-0009): the list and the sessions need aliskanlik.oku, the order needs aliskanlik.yaz.

    [Fact]
    public async Task Permissions_ReadOpensTheListAndSessions_OnlyWriteOpensTheOrder()
    {
        var sahip = await GirisAsync();
        var asistan = await GirisAsync(UygulamaFabrikasi.AsistanEposta);
        var raf = await RafEkleAsync(sahip);
        Task<HttpResponseMessage> IzinAsync(string izin, bool acik) =>
            GonderAsync(HttpMethod.Put, $"/api/yonetim/izinler/{izin}", sahip, new { acik });
        async Task<HttpStatusCode> OkumaAsync(string? token, string yol) => (await GonderAsync(HttpMethod.Get, yol, token)).StatusCode;

        foreach (var yol in new[] { Yol, $"{Yol}/{raf}/oturumlar" })
        {
            Assert.Equal(HttpStatusCode.Unauthorized, await OkumaAsync(null, yol));
            Assert.Equal(HttpStatusCode.Forbidden, await OkumaAsync(asistan, yol));
        }
        Assert.Equal(HttpStatusCode.Unauthorized, (await SiralaAsync(null, new List<Guid>())).StatusCode);
        Assert.Equal(HttpStatusCode.Forbidden, (await SiralaAsync(asistan, await IdlerAsync(sahip))).StatusCode);

        try
        {
            await IzinAsync("aliskanlik.oku", true);
            Assert.Equal(HttpStatusCode.OK, await OkumaAsync(asistan, Yol));
            Assert.Equal(HttpStatusCode.OK, await OkumaAsync(asistan, $"{Yol}/{raf}/oturumlar"));
            Assert.Equal(HttpStatusCode.Forbidden, (await SiralaAsync(asistan, await IdlerAsync(sahip))).StatusCode);

            await IzinAsync("aliskanlik.yaz", true);
            Assert.Equal(HttpStatusCode.NoContent, (await SiralaAsync(asistan, await IdlerAsync(sahip))).StatusCode);
        }
        finally
        {
            await IzinAsync("aliskanlik.oku", false);
            await IzinAsync("aliskanlik.yaz", false);
        }
    }
}
