using System.Net;
using System.Text.Json;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.EntityFrameworkCore;

namespace Kafamdakiler.Tests;

// GET /api/isler (K-0046/m01, m02, m05): the brain's projects and tasks in one answer, late projects first, what waits and what is done
// apart, and whether today's list already has the task. A fake brain behind the whole app.
public sealed class IslerApiTests(UygulamaFabrikasi uygulama) : GunTestTabani(uygulama), IClassFixture<UygulamaFabrikasi>
{
    private const string Projeler =
        """[{"kimlik": "bos", "baslik": "Boş Proje", "yol": "projects/bos/index.md"},""" +
        """ {"kimlik": "kitap-kulubu", "baslik": "Kitap Kulübü", "yol": "projects/kitap-kulubu/index.md"},""" +
        """ {"kimlik": "balkon", "baslik": "Balkon Bahçesi", "yol": "projects/balkon/index.md"},""" +
        """ {"kimlik": "staj", "baslik": "Staj Hazırlığı", "yol": "projects/staj/index.md"}]""";

    private static string Gorev(string kimlik, string? proje, string durum = "aktif", string? bitis = null, string? ek = null, string? yol = null) =>
        $$"""{"kimlik": "{{kimlik}}", "baslik": "Görev {{kimlik}}", "durum": "{{durum}}", "proje": {{(proje is null ? "null" : $"\"{proje}\"")}}, "yol": "{{yol ?? (proje is null ? $"ogrenme/gorevler/{kimlik}.md" : $"projects/{proje}/gorevler/{kimlik}.md")}}", "gizli": false, "bitis": {{(bitis is null ? "null" : $"\"{bitis}\"")}}{{(ek is null ? ", \"bekleyen\": []" : ", " + ek)}}}""";

    private static readonly string Gorevler = "[" + string.Join(", ",
        Gorev("sulama", "balkon", bitis: "2026-11-06"),
        Gorev("uye-girisi", "kitap-kulubu", bitis: "2026-11-12", ek: "\"oncelik\": \"yuksek\", \"sonraki_adim\": \"Formu çiz\", \"bekleyen\": []"),
        Gorev("tetikli", "kitap-kulubu", ek: "\"tetik\": \"takvim bitince\", \"bekleyen\": []"),
        Gorev("sirada", "kitap-kulubu", ek: "\"bekleyen\": [\"uye-girisi\"]"),
        Gorev("bitmis", "kitap-kulubu", "bitti", bitis: "2026-11-01"),
        Gorev("iptal", "kitap-kulubu", "iptal"),
        Gorev("cv", "staj"),
        Gorev("basvuru", "staj", "engelli"),
        Gorev("rapor", null),
        Gorev("kapali-klasor", null, yol: "kisisel/gorevler/kapali-klasor.md")) + "]";

    private async Task<(WebApplicationFactory<Program> Fabrika, string Sahip)> HazirlaAsync()
    {
        await GunTemizleAsync();
        await using (var db = YeniDb())
            await db.UserClaims.Where(c => c.ClaimType == "izin").ExecuteDeleteAsync(Ct);
        Beyin.Cikti("[]");
        Beyin.Cikti("proje liste", Projeler);
        Beyin.Cikti("gorev liste", Gorevler);
        var fabrika = GunFabrikasi();
        return (fabrika, await GirisAsync(UygulamaFabrikasi.SahipEposta, fabrika));
    }

    private async Task<JsonElement> IslerAsync(WebApplicationFactory<Program> fabrika, string token)
    {
        var yanit = await GonderAsync(HttpMethod.Get, "/api/isler", token, fabrika);
        Assert.True(yanit.StatusCode == HttpStatusCode.OK, await yanit.Content.ReadAsStringAsync(Ct));
        return await OkuAsync(yanit);
    }

    private static JsonElement Proje(JsonElement isler, string ad) =>
        isler.GetProperty("projeler").EnumerateArray().Single(p => p.GetProperty("ad").GetString() == ad);

    private static string[] Kimlikler(JsonElement proje, string bolum) =>
        proje.GetProperty(bolum).EnumerateArray().Select(g => g.GetProperty("kimlik").GetString()!).ToArray();

    [Fact]
    public async Task Projects_LateOnesFirst_ThenByWhatIsOpen_WithUnassignedTasksUnderDiger()
    {
        var (fabrika, sahip) = await HazirlaAsync();

        var isler = await IslerAsync(fabrika, sahip);

        Assert.Equal("2026-11-09", isler.GetProperty("tarih").GetString());
        Assert.Equal(
            ["Balkon Bahçesi", "Kitap Kulübü", "Staj Hazırlığı", "Diğer", "Boş Proje"],
            isler.GetProperty("projeler").EnumerateArray().Select(p => p.GetProperty("ad").GetString()!));
        var balkon = Proje(isler, "Balkon Bahçesi");
        Assert.Equal((1, 1), (balkon.GetProperty("acikSayisi").GetInt32(), balkon.GetProperty("gecikenSayisi").GetInt32()));
        Assert.Equal(3, balkon.GetProperty("acik")[0].GetProperty("gecikmeGun").GetInt32());
        Assert.Equal(JsonValueKind.Null, Proje(isler, "Diğer").GetProperty("kimlik").ValueKind);
        // A closed folder's task is not there at all.
        Assert.Equal(["rapor"], Kimlikler(Proje(isler, "Diğer"), "acik"));
    }

    [Fact]
    public async Task AProject_HasOpenWaitingAndDoneApart_AndNoCancelledTask()
    {
        var (fabrika, sahip) = await HazirlaAsync();

        var kitap = Proje(await IslerAsync(fabrika, sahip), "Kitap Kulübü");

        Assert.Equal(["uye-girisi"], Kimlikler(kitap, "acik"));
        Assert.Equal(["tetikli", "sirada"], Kimlikler(kitap, "bekleyen"));
        Assert.Equal(["bitmis"], Kimlikler(kitap, "yapilan"));
        // What waits counts as open; what is done is not late, however old its day.
        Assert.Equal((3, 0), (kitap.GetProperty("acikSayisi").GetInt32(), kitap.GetProperty("gecikenSayisi").GetInt32()));
        var acik = kitap.GetProperty("acik")[0];
        Assert.Equal(("Formu çiz", "2026-11-12", "yuksek"), (acik.GetProperty("sonrakiAdim").GetString(), acik.GetProperty("bitis").GetString(), acik.GetProperty("oncelik").GetString()));
        Assert.Equal("takvim bitince", kitap.GetProperty("bekleyen")[0].GetProperty("beklemeKosulu").GetString());
        Assert.Equal(["Görev uye-girisi"], kitap.GetProperty("bekleyen")[1].GetProperty("bekledigi").EnumerateArray().Select(b => b.GetString()!));
        Assert.Equal(["basvuru"], Kimlikler(Proje(await IslerAsync(fabrika, sahip), "Staj Hazırlığı"), "bekleyen"));
    }

    [Fact]
    public async Task ATaskPutOnTodaysList_SaysSo_UntilItIsTakenOff()
    {
        var (fabrika, sahip) = await HazirlaAsync();
        async Task<bool> BugundeAsync() =>
            Proje(await IslerAsync(fabrika, sahip), "Kitap Kulübü").GetProperty("acik")[0].GetProperty("bugunde").GetBoolean();
        Assert.False(await BugundeAsync());

        var cek = await AnahtarliGonderAsync(HttpMethod.Post, $"/api/gun/{BugunMetni}/bugune-cek", sahip, fabrika, new { gorevKimligi = "uye-girisi" }, Anahtar());
        Assert.True(cek.IsSuccessStatusCode, await cek.Content.ReadAsStringAsync(Ct));
        Assert.True(await BugundeAsync());

        await GonderAsync(HttpMethod.Post, $"/api/gun/{BugunMetni}/bugunden-cikar", sahip, fabrika, new { gorevKimligi = "uye-girisi" });
        Assert.False(await BugundeAsync());
    }

    [Fact]
    public async Task TheAsistan_ReadsOnlyWithBeyinOku_AndAnUnreadableBrainIsAnError()
    {
        var (fabrika, sahip) = await HazirlaAsync();
        var asistan = await GirisAsync(UygulamaFabrikasi.AsistanEposta, fabrika);
        Assert.Equal(HttpStatusCode.Unauthorized, (await GonderAsync(HttpMethod.Get, "/api/isler", null, fabrika)).StatusCode);
        Assert.Equal(HttpStatusCode.Forbidden, (await GonderAsync(HttpMethod.Get, "/api/isler", asistan, fabrika)).StatusCode);

        await IzinAsync(sahip, "beyin.oku", fabrika);
        await IslerAsync(fabrika, await GirisAsync(UygulamaFabrikasi.AsistanEposta, fabrika));

        Beyin.Cikti("gorev liste", "down", 1);
        var bozuk = await GonderAsync(HttpMethod.Get, "/api/isler", sahip, fabrika);
        Assert.False(bozuk.IsSuccessStatusCode);
        Assert.NotEmpty((await OkuAsync(bozuk)).GetProperty("detail").GetString()!);
    }
}
