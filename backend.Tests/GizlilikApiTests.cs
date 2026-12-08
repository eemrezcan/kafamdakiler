using System.Net;
using System.Text.Json;
using Kafamdakiler.Yapilacaklar;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.EntityFrameworkCore;

namespace Kafamdakiler.Tests;

// What the brain keeps private stays private in the day view (K-0024, E9): a late task that is hidden, or lives in `kisisel/` or `finans/`, is not
// a row of the day, is not counted in its weight, and cannot be pulled into the day through "bring to today". The filter is the one of the task reads
// (BeyinOkuma.AcikGorevlerAl), which every path that names a brain task goes through. The to-dos are the app's own rows and are not private to the brain.
public sealed class GizlilikApiTests(UygulamaFabrikasi uygulama) : GunTestTabani(uygulama), IClassFixture<UygulamaFabrikasi>
{
    // All four are late on Monday 2026-11-09 and the brain lists them all (the `gizli` one is the case where the flag, not the folder, closes it).
    private const string Gorevler = """
        {"gorevler": [
          {"kimlik": "uye-girisi", "baslik": "Üye girişi", "durum": "aktif", "oncelik": "orta", "proje": "kitap-kulubu", "yol": "projects/kitap-kulubu/gorevler/uye-girisi.md", "gizli": false, "bitis": "2026-11-05", "tarihi_gelen": true},
          {"kimlik": "dis-randevusu-al", "baslik": "Diş randevusu al", "durum": "aktif", "oncelik": "orta", "alan": "kisisel", "yol": "kisisel/gorevler/dis-randevusu-al.md", "gizli": false, "bitis": "2026-11-04", "tarihi_gelen": true},
          {"kimlik": "butce-planla", "baslik": "Bütçe planla", "durum": "aktif", "oncelik": "orta", "alan": "finans", "yol": "finans/gorevler/butce-planla.md", "gizli": false, "bitis": "2026-11-03", "tarihi_gelen": true},
          {"kimlik": "isaretli-gizli", "baslik": "Gizli işaretli", "durum": "aktif", "oncelik": "orta", "proje": "kitap-kulubu", "yol": "projects/kitap-kulubu/gorevler/isaretli-gizli.md", "gizli": true, "bitis": "2026-11-02", "tarihi_gelen": true}],
         "bekleyen_sayisi": 0}
        """;

    private async Task<(WebApplicationFactory<Program> Fabrika, string Sahip)> HazirlaAsync()
    {
        await GunTemizleAsync();
        await using (var db = YeniDb())
            await db.Yapilacaklar.ExecuteDeleteAsync(Ct);
        Beyin.Cikti("gorev liste", Gorevler);
        var fabrika = GunFabrikasi();
        return (fabrika, await GirisAsync(UygulamaFabrikasi.SahipEposta, fabrika));
    }

    private static List<string> Kimlikler(JsonElement gun) => gun.GetProperty("ogeler").EnumerateArray().Select(o => o.GetProperty("kimlik").GetString()!).Order().ToList();

    [Fact]
    public async Task Day_LeavesOutTheLateTasksOfHiddenAndClosedFolders()
    {
        var (fabrika, sahip) = await HazirlaAsync();

        var yanit = await GonderAsync(HttpMethod.Get, "/api/gun/bugun", sahip, fabrika);

        Assert.Equal(HttpStatusCode.OK, yanit.StatusCode);
        var gun = await OkuAsync(yanit);
        Assert.Equal(["g:uye-girisi"], Kimlikler(gun));
        Assert.Equal(4, gun.GetProperty("ogeler").EnumerateArray().Single().GetProperty("gecikmeGun").GetInt32());
        Assert.DoesNotContain("randevusu", gun.GetRawText());
        Assert.DoesNotContain("Bütçe", gun.GetRawText());
        Assert.DoesNotContain("Gizli", gun.GetRawText());
    }

    [Theory]
    [InlineData("dis-randevusu-al")]
    [InlineData("butce-planla")]
    [InlineData("isaretli-gizli")]
    public async Task BugunCek_CannotReachAClosedTask_ItIsNotFound_AndNoToDoIsOpened(string gorev)
    {
        var (fabrika, sahip) = await HazirlaAsync();

        var yanit = await GonderAsync(HttpMethod.Post, $"/api/gun/{BugunMetni}/bugune-cek", sahip, fabrika, new { gorevKimligi = gorev });

        Assert.Equal(HttpStatusCode.NotFound, yanit.StatusCode);
        Assert.Equal(0, YapilacakSayisi());
    }

    [Fact]
    public async Task Calendar_DoesNotShowTheClosedTasks()
    {
        var (fabrika, sahip) = await HazirlaAsync();

        var yanit = await GonderAsync(HttpMethod.Get, "/api/takvim?baslangic=2026-11-09&bitis=2026-11-12", sahip, fabrika);

        Assert.Equal(HttpStatusCode.OK, yanit.StatusCode);
        var metin = (await OkuAsync(yanit)).GetRawText();
        Assert.DoesNotContain("randevusu", metin);
        Assert.DoesNotContain("Bütçe", metin);
        Assert.DoesNotContain("Gizli", metin);
    }

    [Fact]
    public async Task Day_WhenTheTasksCannotBeRead_SaysSo_AndTheToDosAreStillThere()
    {
        var (fabrika, sahip) = await HazirlaAsync();
        Beyin.Cikti("gorev liste", """{"hata": {"kod": "bozuk", "mesaj": "okunamadı"}}""", cikis: 1);
        await using (var db = YeniDb())
        {
            db.Yapilacaklar.Add(new Yapilacak { Baslik = "Kalan", Gun = BugunGunu });
            await db.SaveChangesAsync(Ct);
        }

        var gun = await OkuAsync(await GonderAsync(HttpMethod.Get, "/api/gun/bugun", sahip, fabrika));

        Assert.Equal("okunamadi", gun.GetProperty("kaynaklar").GetProperty("plan").GetString());
        Assert.Single(Kimlikler(gun));
    }
}
