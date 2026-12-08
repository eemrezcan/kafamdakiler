using System.Net;
using System.Text.Json;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.EntityFrameworkCore;

namespace Kafamdakiler.Tests;

// What the brain keeps private stays private in the new views (K-0024, E9): a task that is hidden, or lives in `kisisel/` or `finans/`, is not in the
// day, the calendar, the leftovers of yesterday or any answer of the new endpoints, and cannot be ticked, carried or given a reminder through them.
// The plan file does not say where a task lives, so the filter is the list of tasks the API may show (BeyinOkuma.IzinliGorevlerAl).
public sealed class GizlilikApiTests(UygulamaFabrikasi uygulama) : GunTestTabani(uygulama), IClassFixture<UygulamaFabrikasi>
{
    // The brain's own hidden task (`gizli-gorev`) is not in this list at all: it leaves hidden tasks out itself. The one marked `gizli` is, and is left out here.
    private const string Gorevler = """
        [{"kimlik": "uye-girisi", "baslik": "Üye girişi", "durum": "aktif", "proje": "kitap-kulubu", "yol": "projects/kitap-kulubu/gorevler/uye-girisi.md", "gizli": false, "bitis": "2026-11-10"},
         {"kimlik": "dis-randevusu-al", "baslik": "Diş randevusu al", "durum": "aktif", "alan": "kisisel", "yol": "kisisel/gorevler/dis-randevusu-al.md", "gizli": false, "bitis": "2026-11-10"},
         {"kimlik": "butce-planla", "baslik": "Bütçe planla", "durum": "aktif", "alan": "finans", "yol": "finans/gorevler/butce-planla.md", "gizli": false, "bitis": "2026-11-10"},
         {"kimlik": "isaretli-gizli", "baslik": "Gizli işaretli", "durum": "aktif", "proje": "kitap-kulubu", "yol": "projects/kitap-kulubu/gorevler/isaretli-gizli.md", "gizli": true, "bitis": "2026-11-10"}]
        """;

    // The brain's day lists every one of them, the closed ones with 100 minutes each so that a leak shows in the weight of the day.
    private static string[] Maddeler() =>
    [
        Madde("a1b1c1", "Normal iş", tahmin: 30),
        Madde("g:uye-girisi", "Üye girişi", gorev: "uye-girisi", tahmin: 40),
        Madde("g:dis-randevusu-al", "Diş randevusu al", gorev: "dis-randevusu-al", tahmin: 100),
        Madde("f1f1f1", "Maliyet çıkar", gorev: "butce-planla", tahmin: 100),
        Madde("g:gizli-gorev", "Gizli görev", gorev: "gizli-gorev", tahmin: 100),
        Madde("d1d1d1", "Gizli işaretli bağlı", gorev: "isaretli-gizli", tahmin: 100),
        Madde("b2b2b2", "Bağsız iş", tahmin: 20),
    ];

    private async Task<(WebApplicationFactory<Program> Fabrika, string Sahip)> HazirlaAsync()
    {
        await GunTemizleAsync();
        Beyin.Cikti("gorev liste", Gorevler);
        var geciken = "[" + string.Join(",", Geciken("uye-girisi", "Üye girişi", "2026-11-05", 4), Geciken("dis-randevusu-al", "Diş randevusu al", "2026-11-04", 5), Geciken("gizli-gorev", "Gizli görev", "2026-11-03", 6)) + "]";
        Beyin.Cikti("gun goster", GunJson(BugunMetni, Maddeler(), geciken));
        Beyin.CiktiTarihli("gun goster", DunMetni, GunJson(DunMetni, Maddeler()));
        Beyin.Cikti("gun isaretle", IsaretlendiJson(BugunMetni, Madde("a1b1c1", "Normal iş", "yapildi")));
        Beyin.Cikti("gun devret", $$"""{"tarih": "{{BugunMetni}}", "devredilen_gun": "2026-11-10", "madde": {{Madde("a1b1c1", "Normal iş")}}}""");
        Beyin.Cikti("gorev bitir", """{"yol": "x", "kimlik": "x", "degisen": ["durum"]}""");
        var fabrika = GunFabrikasi();
        return (fabrika, await GirisAsync(UygulamaFabrikasi.SahipEposta, fabrika));
    }

    private static List<string> Kimlikler(JsonElement gun) => gun.GetProperty("ogeler").EnumerateArray().Select(o => o.GetProperty("kimlik").GetString()!).Order().ToList();

    private int Yazmalar() => BeyinCagrisi("gun", "isaretle") + BeyinCagrisi("gun", "devret") + YapilacakSayisi() + BeyinCagrisi("gorev", "bitir");

    // The old endpoints and readers (E9 for what the old screens, the timeline and the briefing still use)

}
