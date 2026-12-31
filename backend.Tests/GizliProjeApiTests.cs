using System.Data.Common;
using System.Net;
using System.Text.Json;
using Kafamdakiler.Asistan;
using Kafamdakiler.Bildirimler;
using Kafamdakiler.Brifing;
using Kafamdakiler.Eylemler;
using Kafamdakiler.Gizlilik;
using Kafamdakiler.Gmail;
using Kafamdakiler.Hatirlaticilar;
using Kafamdakiler.Ozet;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.AspNetCore.TestHost;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;

namespace Kafamdakiler.Tests;

// Hiding a project (K-0046/m04), through the whole app with a fake brain, a fake claude, a fake Gmail and a fake push sender. One project
// ("Tansiyon Takibi") has a task, a to-do, reminders and every kind of stored text about it; each surface is first asked before hiding
// (it must show the marker, or the check after it would prove nothing), then after hiding, then after bringing it back. "Tansiyon" is in
// every text of the hidden project and in none of the visible one's, except a visible task that mentions it.
public sealed class GizliProjeApiTests(UygulamaFabrikasi uygulama) : GunTestTabani(uygulama), IClassFixture<UygulamaFabrikasi>, IDisposable
{
    private const string Marka = "tansiyon";

    private const string Projeler =
        """[{"kimlik": "kitap-kulubu", "baslik": "Kitap Kulübü", "yol": "projects/kitap-kulubu/index.md"},""" +
        """ {"kimlik": "tansiyon", "baslik": "Tansiyon Takibi", "yol": "projects/tansiyon/index.md"}]""";

    private const string Gorevler =
        """[{"kimlik": "uye-girisi", "baslik": "Üye girişi", "durum": "aktif", "proje": "kitap-kulubu", "yol": "projects/kitap-kulubu/gorevler/uye-girisi.md", "gizli": false, "bitis": "2026-11-09", "oncelik": "orta", "sonraki_adim": "Tansiyon Takibi bitince bak", "bekleyen": []},""" +
        """ {"kimlik": "tansiyon-olc", "baslik": "Tansiyon ölç", "durum": "aktif", "proje": "tansiyon", "yol": "projects/tansiyon/gorevler/tansiyon-olc.md", "gizli": false, "bitis": "2026-11-09", "oncelik": "yuksek", "bekleyen": []},""" +
        """ {"kimlik": "tansiyon-rapor", "baslik": "Tansiyon raporu", "durum": "aktif", "proje": "tansiyon", "yol": "projects/tansiyon/gorevler/tansiyon-rapor.md", "gizli": false, "bitis": "2026-11-11", "bekleyen": []}]""";

    private readonly SahteClaude _claude = new();
    private readonly SahtePushGondericisi _push = new();
    private readonly SahteGmail _gmail = new();
    // Push is on when a key file exists; the fake sender never reads it.
    private readonly string _anahtar = Path.GetTempFileName();

    public new void Dispose()
    {
        base.Dispose();
        _claude.Dispose();
        File.Delete(_anahtar);
    }

    private WebApplicationFactory<Program> Uygulamam(IGizliProjeKaynagi? kaynak = null) =>
        Fabrika(Pazartesi, google: true, ek: b =>
        {
            b.UseSetting("Beyin:Komut", Beyin.Komut).UseSetting("Beyin:Vault", Beyin.Vault).UseSetting("Claude:Komut", _claude.Komut)
                .UseSetting("Gmail:Acik", "true").UseSetting("Gmail:AralikDakika", "600").UseSetting("Firebase:AnahtarDosyasi", _anahtar);
            b.ConfigureTestServices(s =>
            {
                s.AddSingleton<IPushGondericisi>(_push);
                s.AddSingleton<IGmailIstemcisi>(_gmail);
                if (kaynak is not null)
                    s.AddSingleton(kaynak);
            });
        });

    private sealed record Kurulum(
        WebApplicationFactory<Program> Fabrika, string Sahip, Guid YapilacakId, Guid HatirlaticiId, Guid MaddeHatirlaticiId, Guid EylemId, Guid BildirimId);

    private async Task<Kurulum> KurAsync()
    {
        await GunTemizleAsync();
        await using (var db = YeniDb())
        {
            await db.AsistanMesajlari.ExecuteDeleteAsync(Ct);
            await db.Bildirimler.IgnoreQueryFilters().ExecuteDeleteAsync(Ct);
            await db.UserClaims.Where(c => c.ClaimType == "izin").ExecuteDeleteAsync(Ct);
        }

        Beyin.Cikti("[]");
        Beyin.Cikti("proje liste", Projeler);
        Beyin.Cikti("gorev liste", Gorevler);
        _claude.YapiliYanit("""{"oneriler": [], "kartlar": []}""");

        var fabrika = Uygulamam();
        await BaglaAsync(fabrika);
        var sahip = await GirisAsync(UygulamaFabrikasi.SahipEposta, fabrika);

        var yapilacak = await YapilacakEkleAsync("Tansiyon sabah ölçümü", gorev: "tansiyon-olc");
        await YapilacakEkleAsync("Üye formunu yaz", gorev: "uye-girisi");
        var hatirlatici = await HatirlaticiEkleAsync("Tansiyon ilacı", BugunGunu, new TimeOnly(6, 55), gorev: "tansiyon-olc");
        var maddeHatirlaticisi = await HatirlaticiEkleAsync("Tansiyon aleti", BugunGunu, new TimeOnly(18, 0), maddeId: yapilacak.Id.ToString(), maddeTarihi: BugunGunu);
        await HatirlaticiEkleAsync("Eczane", BugunGunu, new TimeOnly(6, 50));

        var sahipId = await SahipKimligiAsync(fabrika);
        var an = Pazartesi.ToUniversalTime().AddMinutes(-10);
        var eylem = new Eylem
        {
            Tur = "gorev-kapat", Yuk = """{"gorev": "tansiyon-olc"}""", Ozet = "Görevi kapat: Tansiyon ölç", Kaynak = "ses", CreatedAt = an,
        };
        var bildirim = new Bildirim
        {
            KullaniciId = sahipId, Baslik = "Tansiyon ölç", Metin = "Görevin vakti geldi · tansiyon", KaynakTuru = "gorev", HedefKimligi = "tansiyon",
            Anahtar = "gorev:projects/tansiyon/gorevler/tansiyon-olc.md:2026-11-08", OlusmaAni = an,
        };
        await using (var db = YeniDb())
        {
            db.Eylemler.Add(eylem);
            db.Bildirimler.Add(bildirim);
            db.EylemGunlukleri.Add(new EylemGunlugu { EylemId = eylem.Id, Tur = eylem.Tur, Aciklama = "Önerildi: Tansiyon ölç", Zaman = an });
            db.AsistanMesajlari.Add(new AsistanMesaji
            {
                KullaniciId = sahipId, Zaman = an, Tur = AsistanMesajTuru.Kullanici, Metin = "Tansiyon Takibi için bir görev aç", Kaynak = "yazi", GirdiId = Guid.NewGuid(),
            });
            db.Brifingler.Add(new GunlukBrifing
            {
                Gun = BugunGunu, UretimAni = an, Yontem = BrifingYontemi.Hesap, Kartlar = """[{"tur": "gorev", "metin": "Tansiyon Takibi gecikti"}]""",
            });
            await db.SaveChangesAsync(Ct);
        }

        return new Kurulum(fabrika, sahip, yapilacak.Id, hatirlatici.Id, maddeHatirlaticisi.Id, eylem.Id, bildirim.Id);
    }

    private Task<HttpResponseMessage> GizleAsync(Kurulum k, string proje = "tansiyon") =>
        GonderAsync(HttpMethod.Put, $"/api/isler/gizlenenler/{proje}", k.Sahip, k.Fabrika);

    private Task<HttpResponseMessage> GosterAsync(Kurulum k) =>
        GonderAsync(HttpMethod.Delete, "/api/isler/gizlenenler/tansiyon", k.Sahip, k.Fabrika);

    private async Task<string> GovdeAsync(Kurulum k, string yol)
    {
        var yanit = await GonderAsync(HttpMethod.Get, yol, k.Sahip, k.Fabrika);
        var govde = await yanit.Content.ReadAsStringAsync(Ct);
        // A stored briefing that quotes a hidden project is as good as none (404).
        var yok = yanit.StatusCode == HttpStatusCode.NotFound && yol.StartsWith("/api/brifing/", StringComparison.Ordinal);
        Assert.True(yanit.IsSuccessStatusCode || yok, $"{yol}: {(int)yanit.StatusCode} {govde}");
        return govde;
    }

    private static readonly string[] ApiYuzeyleri =
    [
        "/api/isler",
        $"/api/gun/{BugunMetni}",
        $"/api/gun/{BugunMetni}/ogeler",
        $"/api/takvim?baslangic={BugunMetni}&bitis=2026-11-15",
        "/api/gorevler/acik",
        "/api/beyin/projeler",
        "/api/hatirlaticilar",
        "/api/hatirlaticilar?yaklasan=7",
        "/api/zaman-cizelgesi",
        "/api/bildirimler",
        "/api/eylemler",
        "/api/asistan/akis",
        $"/api/brifing/{BugunMetni}",
    ];

    private static readonly string[] WebYuzeyleri = ["/", "/Takvim", "/Hatirlaticilar", "/Bildirimler"];

    private static bool Gorunuyor(string metin) => metin.Contains(Marka, StringComparison.OrdinalIgnoreCase);

    private async Task<List<string>> MarkayiGosterenlerAsync(Kurulum k)
    {
        var gosterenler = new List<string>();
        foreach (var yol in ApiYuzeyleri)
        {
            if (Gorunuyor(await GovdeAsync(k, yol)))
                gosterenler.Add(yol);
        }

        var tarayici = await WebOturumu.GirisliAsync(k.Fabrika, UygulamaFabrikasi.SahipEposta, Ct);
        foreach (var yol in WebYuzeyleri)
        {
            var yanit = await tarayici.GetAsync(yol, Ct);
            Assert.Equal(HttpStatusCode.OK, yanit.StatusCode);
            if (Gorunuyor(await WebOturumu.HamAsync(yanit, Ct)))
                gosterenler.Add("web " + yol);
        }

        return gosterenler;
    }

    [Fact]
    public async Task Gizle_NoApiOrPageShowsTheProject_AndBringingItBackRestoresEverything()
    {
        var k = await KurAsync();
        var hepsi = ApiYuzeyleri.Concat(WebYuzeyleri.Select(y => "web " + y)).ToList();
        Assert.Equal(hepsi, await MarkayiGosterenlerAsync(k));

        var gizle = await GizleAsync(k);
        Assert.Equal(HttpStatusCode.OK, gizle.StatusCode);

        Assert.Empty(await MarkayiGosterenlerAsync(k));
        // What is not hidden is still there.
        var gun = await GovdeAsync(k, $"/api/gun/{BugunMetni}");
        Assert.Contains("Eczane", gun);
        Assert.Contains("uye-girisi", await GovdeAsync(k, "/api/isler"));
        // The mention of the hidden name in a visible task is masked, not dropped with the task.
        Assert.Contains("•••", (await OkuAsync(await GonderAsync(HttpMethod.Get, "/api/isler", k.Sahip, k.Fabrika))).GetRawText().Replace("\\u2022", "•"));

        // Only the Sahip's own list of hidden projects says the name.
        Assert.Contains("Tansiyon Takibi", await GovdeAsync(k, "/api/isler/gizlenenler"));

        Assert.Equal(HttpStatusCode.NoContent, (await GosterAsync(k)).StatusCode);
        Assert.Equal(hepsi, await MarkayiGosterenlerAsync(k));
        await using var db = YeniDb();
        Assert.Empty(await db.GizliProjeler.ToListAsync(Ct));
    }

    [Fact]
    public async Task Gizle_HiddenRowsCannotBeReachedByTheirIds_AndTheCountsLeaveThemOut()
    {
        var k = await KurAsync();
        var bildirimSayisi = async () => (await OkuAsync(await GonderAsync(HttpMethod.Get, "/api/bildirimler/sayi", k.Sahip, k.Fabrika))).GetProperty("okunmamis").GetInt32();
        var asistanSayisi = async () => (await OkuAsync(await GonderAsync(HttpMethod.Get, "/api/asistan/sayi", k.Sahip, k.Fabrika))).GetProperty("bekleyen").GetInt32();
        Assert.Equal((1, 1), (await bildirimSayisi(), await asistanSayisi()));

        await GizleAsync(k);

        Assert.Equal((0, 0), (await bildirimSayisi(), await asistanSayisi()));
        var istekler = new (HttpMethod Yontem, string Yol, object? Govde)[]
        {
            (HttpMethod.Get, $"/api/hatirlaticilar/{k.HatirlaticiId}", null),
            (HttpMethod.Get, $"/api/hatirlaticilar/{k.MaddeHatirlaticiId}", null),
            (HttpMethod.Delete, $"/api/hatirlaticilar/{k.HatirlaticiId}", null),
            (HttpMethod.Get, $"/api/bildirimler/{k.BildirimId}", null),
            (HttpMethod.Get, $"/api/eylemler/{k.EylemId}", null),
            (HttpMethod.Post, $"/api/eylemler/{k.EylemId}/uygula", null),
            (HttpMethod.Post, $"/api/gun/{BugunMetni}/yaptim", new { kimlik = $"m:{k.YapilacakId}" }),
            (HttpMethod.Post, $"/api/gun/{BugunMetni}/yaptim", new { kimlik = $"h:{k.HatirlaticiId}" }),
            (HttpMethod.Post, $"/api/gun/{BugunMetni}/yaptim", new { kimlik = "g:tansiyon-olc" }),
            (HttpMethod.Post, $"/api/gun/{BugunMetni}/bugune-cek", new { gorevKimligi = "tansiyon-olc" }),
        };
        foreach (var (yontem, yol, govde) in istekler)
        {
            var yanit = await AnahtarliGonderAsync(yontem, yol, k.Sahip, k.Fabrika, govde, Anahtar());
            Assert.True(yanit.StatusCode == HttpStatusCode.NotFound, $"{yontem} {yol} -> {(int)yanit.StatusCode} {await yanit.Content.ReadAsStringAsync(Ct)}");
        }

        // Writes to the brain that name the hidden project or its task are refused before the brain is asked.
        var ekle = await AnahtarliGonderAsync(HttpMethod.Post, "/api/beyin/gorevler", k.Sahip, k.Fabrika, new { baslik = "Yeni", proje = "tansiyon" }, Anahtar());
        var bitir = await AnahtarliGonderAsync(HttpMethod.Post, "/api/beyin/gorevler/tansiyon-olc/bitir", k.Sahip, k.Fabrika, new { }, Anahtar());
        Assert.False(ekle.IsSuccessStatusCode);
        Assert.False(bitir.IsSuccessStatusCode);
        Assert.Equal((0, 0), (BeyinCagrisi("gorev", "ekle"), BeyinCagrisi("gorev", "bitir")));

        // Hiding deletes nothing.
        await using var db = YeniDb();
        Assert.Equal(2, await db.Yapilacaklar.IgnoreQueryFilters().CountAsync(Ct));
        Assert.Equal(3, await db.Hatirlaticilar.IgnoreQueryFilters().CountAsync(Ct));
        Assert.Equal(1, await db.Eylemler.IgnoreQueryFilters().CountAsync(Ct));
    }

    // The places that hand text to Claude, send a notification or write a summary, by the name of the class that reads the project or task.
    [Fact]
    public async Task Gizle_ClaudeInputsNotificationsAndTheWeeklySummary_NeverCarryTheProject()
    {
        var k = await KurAsync();
        await GizleAsync(k);
        await using (var db = YeniDb())
        {
            await db.Brifingler.IgnoreQueryFilters().ExecuteDeleteAsync(Ct);
            db.BildirimCihazlari.Add(new BildirimCihazi { KullaniciId = await SahipKimligiAsync(k.Fabrika), Token = "telefon-" + Guid.NewGuid().ToString("N") });
            await db.SaveChangesAsync(Ct);
        }

        // AsistanSiniflandirici (projects, open tasks, today's plan) and IsCikarServisi (projects).
        // What Claude answers does not matter here, only what it was handed.
        await GonderAsync(HttpMethod.Post, "/api/asistan/girdi", k.Sahip, k.Fabrika, new { id = Guid.NewGuid(), metin = "Yarın raporu bitir", kaynak = "yazi" });
        await GonderAsync(HttpMethod.Post, "/api/is-cikar", k.Sahip, k.Fabrika, new { metin = "Yarın raporu bitir", bugun = BugunMetni });
        // BrifingGirdiOkuyucu through BrifingHazirlayici.
        var brifing = await GonderAsync(HttpMethod.Post, "/api/brifing/bugun/yenile", k.Sahip, k.Fabrika);
        Assert.True(brifing.IsSuccessStatusCode, await brifing.Content.ReadAsStringAsync(Ct));
        Assert.False(Gorunuyor(await brifing.Content.ReadAsStringAsync(Ct)));
        // GmailTarayici (projects).
        _gmail.Ekle("m1", "Final sınavı", "Final sınavı 20 Kasım Cuma günü saat 10:00'da yapılacaktır.");
        using var kapsam = k.Fabrika.Services.CreateScope();
        await kapsam.ServiceProvider.GetRequiredService<GmailTarayici>().TurAsync(Ct);

        var cagrilar = _claude.Cagrilar();
        Assert.True(cagrilar.Count >= 4, $"{cagrilar.Count} calls");
        Assert.All(cagrilar, c => Assert.False(Gorunuyor(c.GetProperty("stdin").GetString()! + string.Join(' ', SahteClaude.Argumanlar(c))), c.GetRawText()));
        // And the visible project did reach them, so the check above looked at real input.
        Assert.Contains(cagrilar, c => string.Join(' ', SahteClaude.Argumanlar(c)).Contains("kitap-kulubu", StringComparison.Ordinal));

        // GorevBildirimci (due tasks of high priority: only the hidden one is high) and HatirlaticiBildirimci.
        using var bildirimKapsami = k.Fabrika.Services.CreateScope();
        var gorevTuru = await bildirimKapsami.ServiceProvider.GetRequiredService<GorevBildirimci>().TurAsync(Ct);
        Assert.Equal(new GorevTuruOzeti(true), gorevTuru);
        Assert.Equal(1, await bildirimKapsami.ServiceProvider.GetRequiredService<HatirlaticiBildirimci>().TurAsync(Ct));
        await using (var db = YeniDb())
        {
            var yeni = await db.Bildirimler.AsNoTracking().Where(b => b.KaynakTuru == "hatirlatici").ToListAsync(Ct);
            Assert.Equal("Eczane", Assert.Single(yeni).Baslik);
        }

        // HaftalikOzetOlusturucu: the hidden reminder that was missed is not counted.
        await using var ozetDb = bildirimKapsami.ServiceProvider.GetRequiredService<Kafamdakiler.Data.AppDbContext>();
        var ozet = await new HaftalikOzetOlusturucu(ozetDb).OlusturAsync(BugunGunu, Pazartesi.ToUniversalTime(), Ct);
        Assert.False(Gorunuyor(ozet));
        Assert.Contains("Kaçan: 1", ozet);
    }

    [Fact]
    public async Task Gizle_HoldsWithTheBrainDown_AndATaskAddedLaterIsHiddenToo()
    {
        var k = await KurAsync();
        await GizleAsync(k);

        // A task that appears in the hidden project after hiding is noted on the next read of the brain.
        Beyin.Cikti("gorev liste", Gorevler.TrimEnd(']') +
            """, {"kimlik": "tansiyon-yeni", "baslik": "Yeni ölçüm", "durum": "aktif", "proje": "tansiyon", "yol": "projects/tansiyon/gorevler/tansiyon-yeni.md", "gizli": false}]""");
        await HatirlaticiEkleAsync("Tansiyon yeni hatırlatıcı", BugunGunu, new TimeOnly(20, 0), gorev: "tansiyon-yeni");
        Assert.False(Gorunuyor(await GovdeAsync(k, "/api/isler")));
        Assert.DoesNotContain("yeni hatırlatıcı", await GovdeAsync(k, "/api/hatirlaticilar/?durum=acik"));

        Beyin.Cikti("gorev liste", "brain is down", 1);
        Beyin.Cikti("proje liste", "brain is down", 1);
        var hatirlaticilar = await GovdeAsync(k, "/api/hatirlaticilar");
        Assert.False(Gorunuyor(hatirlaticilar));
        Assert.Contains("Eczane", hatirlaticilar);
        Assert.False(Gorunuyor(await GovdeAsync(k, $"/api/gun/{BugunMetni}")));
    }

    private sealed class OkunamayanKaynak : IGizliProjeKaynagi
    {
        private sealed class Kapali() : DbException("the list cannot be read");

        public Task<List<GizliProje>> OkuAsync(CancellationToken ct) => throw new Kapali();

        public Task GorevEkleAsync(string projeKimligi, IReadOnlyCollection<string> gorevler, CancellationToken ct) => throw new Kapali();
    }

    [Fact]
    public async Task Gizle_WhenTheHiddenListCannotBeRead_NothingComesOut()
    {
        var k = await KurAsync();
        await GizleAsync(k);

        // The brain side: without the list, no project or task name is passed on.
        var kapali = k with { Fabrika = Uygulamam(new OkunamayanKaynak()) };
        foreach (var yol in new[] { "/api/beyin/projeler", "/api/gorevler/acik", "/api/isler" })
        {
            var yanit = await GonderAsync(HttpMethod.Get, yol, k.Sahip, kapali.Fabrika);
            var govde = await yanit.Content.ReadAsStringAsync(Ct);
            Assert.False(yanit.IsSuccessStatusCode, $"{yol}: {govde}");
            Assert.False(Gorunuyor(govde) || govde.Contains("Kitap Kulübü", StringComparison.Ordinal), $"{yol}: {govde}");
        }

        // The database side: the filters read the table itself, so without it the rows do not come out either.
        await using var db = YeniDb();
        await db.Database.ExecuteSqlRawAsync("""ALTER TABLE "GizliProjeler" RENAME TO "GizliProjelerYok" """, Ct);
        try
        {
            foreach (var yol in new[] { "/api/hatirlaticilar", $"/api/gun/{BugunMetni}", "/api/bildirimler", "/api/eylemler" })
            {
                var yanit = await GonderAsync(HttpMethod.Get, yol, k.Sahip, k.Fabrika);
                Assert.False(yanit.IsSuccessStatusCode, yol);
                Assert.False(Gorunuyor(await yanit.Content.ReadAsStringAsync(Ct)), yol);
            }
        }
        finally
        {
            await db.Database.ExecuteSqlRawAsync("""ALTER TABLE "GizliProjelerYok" RENAME TO "GizliProjeler" """, CancellationToken.None);
        }
    }

    [Fact]
    public async Task Gizle_IsOnlyTheSahips_AndAsksForAProjectThatExists()
    {
        var k = await KurAsync();
        foreach (var izin in new[] { "beyin.oku", "gorev.yaz", "plan.yaz", "hatirlatici.yaz" })
            await IzinAsync(k.Sahip, izin, k.Fabrika);
        var asistan = await GirisAsync(UygulamaFabrikasi.AsistanEposta, k.Fabrika);

        Assert.Equal(HttpStatusCode.Forbidden, (await GonderAsync(HttpMethod.Put, "/api/isler/gizlenenler/tansiyon", asistan, k.Fabrika)).StatusCode);
        Assert.Equal(HttpStatusCode.Forbidden, (await GonderAsync(HttpMethod.Get, "/api/isler/gizlenenler", asistan, k.Fabrika)).StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized, (await GonderAsync(HttpMethod.Put, "/api/isler/gizlenenler/tansiyon", null, k.Fabrika)).StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, (await GizleAsync(k, "boyle-bir-proje-yok")).StatusCode);

        // Twice is the same as once, and the Asistan cannot bring it back.
        Assert.Equal(HttpStatusCode.OK, (await GizleAsync(k)).StatusCode);
        Assert.Equal(HttpStatusCode.OK, (await GizleAsync(k)).StatusCode);
        Assert.Equal(HttpStatusCode.Forbidden, (await GonderAsync(HttpMethod.Delete, "/api/isler/gizlenenler/tansiyon", asistan, k.Fabrika)).StatusCode);
        await using var db = YeniDb();
        var gizli = await db.GizliProjeler.SingleAsync(Ct);
        Assert.Equal(("tansiyon", "Tansiyon Takibi"), (gizli.Kimlik, gizli.Ad));
        Assert.Equal(["tansiyon-olc", "tansiyon-rapor"], gizli.Gorevler.Order(StringComparer.Ordinal));
    }
}
