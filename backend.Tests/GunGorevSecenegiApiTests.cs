using System.Net;
using System.Text.Json;

namespace Kafamdakiler.Tests;

// What the new-item form and the rows name from the brain (sözleşme "Bugün ve Takvim"): GET /api/gorevler/acik, the project titles on the
// day and calendar rows, and the one count of a day in the summary sentence.
public sealed class GunGorevSecenegiApiTests(UygulamaFabrikasi uygulama) : GunTestTabani(uygulama), IClassFixture<UygulamaFabrikasi>
{
    private const string Gorevler = """
        {"gorevler": [
          {"kimlik": "uye-girisi", "baslik": "Üye girişi", "durum": "aktif", "oncelik": "orta", "proje": "kitap-kulubu", "yol": "projects/kitap-kulubu/gorevler/uye-girisi.md", "gizli": false, "bitis": "2026-11-09"},
          {"kimlik": "sir", "baslik": "Gizli iş", "durum": "aktif", "proje": "kitap-kulubu", "yol": "projects/kitap-kulubu/gorevler/sir.md", "gizli": true, "bitis": "2026-11-09"},
          {"kimlik": "rapor", "baslik": "Rapor", "durum": "aktif", "proje": null, "yol": "ogrenme/gorevler/rapor.md", "gizli": false, "bitis": null}],
         "bekleyen_sayisi": 0}
        """;

    private const string Projeler = """[{"kimlik": "kitap-kulubu", "baslik": "Kitap Kulübü", "yol": "projects/kitap-kulubu/index.md"}]""";

    private async Task<(Microsoft.AspNetCore.Mvc.Testing.WebApplicationFactory<Program> Fabrika, string Sahip)> HazirlaAsync()
    {
        await GunTemizleAsync();
        Beyin.Cikti("proje liste", Projeler);
        Beyin.Cikti("gorev liste", Gorevler);
        var fabrika = GunFabrikasi();
        return (fabrika, await GirisAsync(UygulamaFabrikasi.SahipEposta, fabrika));
    }

    [Fact]
    public async Task AcikGorevler_ListsTheOpenTasksWithTheirProjectNames_AndNeverAHiddenOne()
    {
        var (fabrika, sahip) = await HazirlaAsync();

        var yanit = await GonderAsync(HttpMethod.Get, "/api/gorevler/acik", sahip, fabrika);

        Assert.Equal(HttpStatusCode.OK, yanit.StatusCode);
        var liste = (await OkuAsync(yanit)).EnumerateArray().ToList();
        Assert.Equal(["uye-girisi", "rapor"], liste.Select(g => g.GetProperty("kimlik").GetString()));
        Assert.Equal("Üye girişi", liste[0].GetProperty("baslik").GetString());
        Assert.Equal("kitap-kulubu", liste[0].GetProperty("proje").GetString());
        Assert.Equal("Kitap Kulübü", liste[0].GetProperty("projeAdi").GetString());
        Assert.Equal("2026-11-09", liste[0].GetProperty("bitis").GetString());
        Assert.Equal("normal", liste[0].GetProperty("oncelik").GetString());
        Assert.Equal(JsonValueKind.Null, liste[1].GetProperty("projeAdi").ValueKind);
        Assert.Equal(JsonValueKind.Null, liste[1].GetProperty("oncelik").ValueKind);
    }

    [Fact]
    public async Task AcikGorevler_NeedsTheBrainReadPermission_AndSaysSoWhenTheBrainCannotBeRead()
    {
        var (fabrika, sahip) = await HazirlaAsync();

        Assert.Equal(HttpStatusCode.Unauthorized, (await GonderAsync(HttpMethod.Get, "/api/gorevler/acik", null, fabrika)).StatusCode);
        await IzinKapatAsync(sahip, "beyin.oku", fabrika);
        var asistan = await GirisAsync(UygulamaFabrikasi.AsistanEposta, fabrika);
        Assert.Equal(HttpStatusCode.Forbidden, (await GonderAsync(HttpMethod.Get, "/api/gorevler/acik", asistan, fabrika)).StatusCode);
        await IzinAsync(sahip, "beyin.oku", fabrika);

        Beyin.Cikti("gorev liste", "bozuk");
        var bozuk = await GonderAsync(HttpMethod.Get, "/api/gorevler/acik", sahip, fabrika);
        var beyinUcu = await GonderAsync(HttpMethod.Get, "/api/beyin/projeler/kitap-kulubu", sahip, fabrika);
        Assert.False(bozuk.IsSuccessStatusCode);
        Assert.False(beyinUcu.IsSuccessStatusCode);
        Assert.Equal(HttpStatusCode.BadGateway, bozuk.StatusCode);
    }

    [Fact]
    public async Task TheDayAndTheUpcomingRows_CarryTheProjectName()
    {
        var (fabrika, sahip) = await HazirlaAsync();
        await using (var db = YeniDb())
        {
            db.Yapilacaklar.Add(new Yapilacaklar.Yapilacak { Baslik = "Dünden", Gun = BugunGunu.AddDays(-1), Proje = "kitap-kulubu" });
            db.Yapilacaklar.Add(new Yapilacaklar.Yapilacak { Baslik = "Yarın", Gun = BugunGunu.AddDays(1), Proje = "kitap-kulubu" });
            await db.SaveChangesAsync(Ct);
        }

        var gun = await OkuAsync(await GonderAsync(HttpMethod.Get, "/api/gun/bugun", sahip, fabrika));

        var gorev = gun.GetProperty("ogeler").EnumerateArray().Single(o => o.GetProperty("kimlik").GetString() == "g:uye-girisi");
        Assert.Equal("kitap-kulubu", gorev.GetProperty("proje").GetString());
        Assert.Equal("Kitap Kulübü", gorev.GetProperty("projeAdi").GetString());
        Assert.Equal("Kitap Kulübü", gun.GetProperty("dundenKalanlar")[0].GetProperty("projeAdi").GetString());

        var aralik = await OkuAsync(await GonderAsync(HttpMethod.Get, $"/api/takvim?baslangic={BugunMetni}&bitis={BugunMetni}", sahip, fabrika));
        var yarin = aralik.GetProperty("yaklasan").EnumerateArray().Single(o => o.GetProperty("baslik").GetString() == "Yarın");
        Assert.Equal("Kitap Kulübü", yarin.GetProperty("projeAdi").GetString());
    }

    [Fact]
    public async Task TheSummarySentence_CountsTheSameAsTheList_EveryOpenRowButTheEvents()
    {
        var (fabrika, sahip) = await HazirlaAsync();
        await YapilacakEkleAsync("Açık iş");
        await YapilacakEkleAsync("Biten iş", durum: Yapilacaklar.YapilacakDurumu.Yapildi);
        await HatirlaticiEkleAsync("Eczaneye uğra", BugunGunu, new TimeOnly(16, 30));
        await EtkinlikEkleAsync("Toplantı", IstAn(2026, 11, 9, 10), IstAn(2026, 11, 9, 11));

        var gun = await OkuAsync(await GonderAsync(HttpMethod.Get, "/api/gun/bugun", sahip, fabrika));

        // The to-do, the task due today and the reminder; not the finished one, not the event.
        Assert.StartsWith("Bugün 3 açık iş var", gun.GetProperty("ozet").GetString());
    }
}
