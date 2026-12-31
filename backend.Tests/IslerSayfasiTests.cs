using System.Net;
using System.Text.RegularExpressions;
using Kafamdakiler.Aliskanliklar;
using Kafamdakiler.Bildirimler;
using Kafamdakiler.Hatirlaticilar;
using Kafamdakiler.Yapilacaklar;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.EntityFrameworkCore;

namespace Kafamdakiler.Tests;

// The İşler page (K-0046) and the question a tick asks on a task's item (m03), in a browser's shoes: cookies, antiforgery tokens, no
// automatic redirects, no JavaScript. A fake brain behind them.
public sealed partial class IslerSayfasiTests(UygulamaFabrikasi uygulama) : GunTestTabani(uygulama), IClassFixture<UygulamaFabrikasi>
{
    private const string Projeler =
        """[{"kimlik": "kitap-kulubu", "baslik": "Kitap Kulübü", "yol": "projects/kitap-kulubu/index.md"},""" +
        """ {"kimlik": "balkon", "baslik": "Balkon Bahçesi", "yol": "projects/balkon/index.md"}]""";

    private const string Gorevler =
        """[{"kimlik": "sulama", "baslik": "Sulama düzeni", "durum": "aktif", "proje": "balkon", "yol": "projects/balkon/gorevler/sulama.md", "gizli": false, "bitis": "2026-11-06", "bekleyen": []},""" +
        """ {"kimlik": "uye-girisi", "baslik": "Üye girişi", "durum": "aktif", "proje": "kitap-kulubu", "yol": "projects/kitap-kulubu/gorevler/uye-girisi.md", "gizli": false, "bitis": "2026-11-09", "sonraki_adim": "Formu <b>çiz</b>", "bekleyen": []},""" +
        """ {"kimlik": "takvim", "baslik": "Takvim sayfası", "durum": "aktif", "proje": "kitap-kulubu", "yol": "projects/kitap-kulubu/gorevler/takvim.md", "gizli": false, "tetik": "salon belli olunca", "bekleyen": []},""" +
        """ {"kimlik": "logo", "baslik": "Logo seçimi", "durum": "bitti", "proje": "kitap-kulubu", "yol": "projects/kitap-kulubu/gorevler/logo.md", "gizli": false, "bekleyen": []}]""";

    [GeneratedRegex("name=\"__RequestVerificationToken\"[^>]*value=\"([^\"]+)\"")]
    private static partial Regex TokenDeseni();

    private async Task<(WebApplicationFactory<Program> Fabrika, HttpClient Tarayici)> HazirlaAsync(string projeler = Projeler, string gorevler = Gorevler)
    {
        await GunTemizleAsync();
        await using (var db = YeniDb())
            await db.Bildirimler.ExecuteDeleteAsync(Ct);
        Beyin.Cikti("[]");
        Beyin.Cikti("proje liste", projeler);
        Beyin.Cikti("gorev liste", gorevler);
        Beyin.Cikti("gorev ekle", """{"yol": "projects/kitap-kulubu/gorevler/yeni.md", "kimlik": "yeni"}""");
        var fabrika = GunFabrikasi();
        return (fabrika, await WebOturumu.GirisliAsync(fabrika, UygulamaFabrikasi.SahipEposta, Ct));
    }

    private async Task<string> SayfaAsync(HttpClient tarayici, string yol = "/Isler")
    {
        var yanit = await tarayici.GetAsync(yol, Ct);
        Assert.Equal(HttpStatusCode.OK, yanit.StatusCode);
        return await WebOturumu.HamAsync(yanit, Ct);
    }

    private static string Duz(string html) => Regex.Replace(Regex.Replace(WebUtility.HtmlDecode(html), "<[^>]+>", " "), "\\s+", " ").Trim();

    private static string Ana(string html) => html[html.IndexOf("<main", StringComparison.Ordinal)..html.IndexOf("</main>", StringComparison.Ordinal)];

    // Posts the fields to the handler of a page; the token comes from a page of the same session. The redirect is not followed.
    private async Task<HttpResponseMessage> PostAsync(HttpClient tarayici, string sayfa, string islem, Dictionary<string, string> alanlar)
    {
        var token = TokenDeseni().Match(await tarayici.GetStringAsync("/", Ct)).Groups[1].Value;
        Assert.NotEmpty(token);
        var govde = new Dictionary<string, string>(alanlar) { ["__RequestVerificationToken"] = token };
        return await tarayici.PostAsync($"{sayfa}{(sayfa.Contains('?') ? '&' : '?')}handler={islem}", new FormUrlEncodedContent(govde), Ct);
    }

    // The redirect of a write, followed once: where it went and what the page says there.
    private async Task<(string Adres, string Sayfa)> IzleAsync(HttpClient tarayici, HttpResponseMessage yanit)
    {
        Assert.Equal(HttpStatusCode.Redirect, yanit.StatusCode);
        var adres = yanit.Headers.Location!.OriginalString;
        return (adres, await SayfaAsync(tarayici, adres.Split('#')[0]));
    }

    [Fact]
    public async Task ThePage_ListsTheProjectsClosed_LateFirst_WithTheirTasksInside()
    {
        var (_, tarayici) = await HazirlaAsync();

        var sayfa = Ana(await SayfaAsync(tarayici));
        var metin = Duz(sayfa);

        Assert.True(metin.IndexOf("Balkon Bahçesi", StringComparison.Ordinal) < metin.IndexOf("Kitap Kulübü", StringComparison.Ordinal));
        Assert.Contains("Balkon Bahçesi 1 gecikti · 1 açık", metin);
        Assert.Contains("Kitap Kulübü 2 açık", metin);
        Assert.Contains("Sulama düzeni 3 gün gecikti", metin);
        Assert.Contains("Üye girişi Bugün bitiyor", metin);
        Assert.Contains("Bekleyenler 1", metin);
        Assert.Contains("Bekleme koşulu salon belli olunca", metin);
        Assert.Contains("Yapılanlar 1 Logo seçimi", metin);
        Assert.Contains("Bugüne al", metin);
        // What the brain wrote is text, never markup.
        Assert.Contains("Formu &lt;b&gt;", sayfa);
        Assert.DoesNotContain("<b>", sayfa);
        // Nothing is open until it is asked for; `ac` opens one project.
        Assert.DoesNotMatch("<details class=\"kd-proje\"[^>]* open", sayfa);
        var acik = Ana(await SayfaAsync(tarayici, "/Isler?ac=balkon"));
        Assert.Matches("<details class=\"kd-proje\" id=\"p-balkon\"[^>]* open", acik);
        Assert.DoesNotMatch("<details class=\"kd-proje\" id=\"p-kitap-kulubu\"[^>]* open", acik);
    }

    [Fact]
    public async Task BugunAl_PutsTheTaskOnToday_AndTheSameButtonTakesItOff()
    {
        var (_, tarayici) = await HazirlaAsync();

        var (adres, sonra) = await IzleAsync(tarayici, await PostAsync(tarayici, "/Isler", "BugunAl",
            new() { ["gorev"] = "takvim", ["ac"] = "kitap-kulubu" }));

        Assert.Equal("/Isler?ac=kitap-kulubu#p-kitap-kulubu", adres);
        Assert.Contains("Bugünde ✓", Duz(sonra));
        Assert.Contains("handler=BugundenCikar", sonra);
        await using (var db = YeniDb())
            Assert.Equal("takvim", (await db.Yapilacaklar.SingleAsync(Ct)).GorevKimligi);

        var (_, cikti) = await IzleAsync(tarayici, await PostAsync(tarayici, "/Isler", "BugundenCikar",
            new() { ["gorev"] = "takvim", ["ac"] = "kitap-kulubu" }));

        Assert.DoesNotContain("Bugünde ✓", Duz(cikti));
        await using (var db = YeniDb())
            Assert.Empty(await db.Yapilacaklar.ToListAsync(Ct));
    }

    // Most tasks have no day: the grey line is there only when there is something to say.
    [Fact]
    public async Task ATaskWithNoDay_HasNoSecondLine_UnlessItsPriorityIsHigh()
    {
        var (_, tarayici) = await HazirlaAsync(gorevler:
            """[{"kimlik": "sade", "baslik": "Sade iş", "durum": "aktif", "proje": "balkon", "yol": "projects/balkon/gorevler/sade.md", "gizli": false, "bekleyen": []},""" +
            """ {"kimlik": "acil", "baslik": "Acil iş", "durum": "aktif", "proje": "balkon", "yol": "projects/balkon/gorevler/acil.md", "gizli": false, "oncelik": "yuksek", "bekleyen": []}]""");

        var sayfa = WebUtility.HtmlDecode(Ana(await SayfaAsync(tarayici)));

        Assert.DoesNotContain("Bitiş yok", sayfa);
        Assert.Equal("yüksek öncelik", Duz(Assert.Single(Regex.Matches(sayfa, "<span class=\"kd-oge-alt\">(.*?)</span>\\s*</span>\\s*</summary>", RegexOptions.Singleline)).Groups[1].Value));
    }

    // A task that is on today only because its day has come says so, and there is nothing to press: no to-do to take off.
    [Fact]
    public async Task ATaskOnTodayByItsDay_SaysBugunde_WithoutAButton()
    {
        var (_, tarayici) = await HazirlaAsync();

        var sayfa = WebUtility.HtmlDecode(Ana(await SayfaAsync(tarayici)));

        foreach (var kimlik in new[] { "sulama", "uye-girisi" })
            Assert.DoesNotContain($"name=\"gorev\" value=\"{kimlik}\"", sayfa);
        Assert.Contains("name=\"gorev\" value=\"takvim\"", sayfa);
        Assert.Equal(2, Regex.Matches(sayfa, "<span class=\"kd-bugune is-vakti\" title=\"Vakti geldiği için Bugün'de\">").Count);
        Assert.Contains("Bugünde : vakti geldiği için Bugün'de", Duz(sayfa));
    }

    [Fact]
    public async Task GorevEkle_WritesToTheBrain_AndKeepsWhatWasTypedWhenItCannot()
    {
        var (_, tarayici) = await HazirlaAsync();

        var (_, sonra) = await IzleAsync(tarayici, await PostAsync(tarayici, "/Isler", "GorevEkle",
            new() { ["ac"] = "kitap-kulubu", ["baslik"] = "Afiş bas", ["bitis"] = "2026-11-20" }));

        Assert.Contains("Görev eklendi", Duz(sonra));
        var komut = Assert.Single(Beyin.Cagrilar().Select(SahteBeyin.Argumanlar), a => a[0] == "gorev" && a[1] == "ekle");
        Assert.Equal(["gorev", "ekle", "--baslik=Afiş bas", "--proje=kitap-kulubu", "--bitis=2026-11-20"], komut.Take(5));

        var (_, hatali) = await IzleAsync(tarayici, await PostAsync(tarayici, "/Isler", "GorevEkle",
            new() { ["ac"] = "kitap-kulubu", ["baslik"] = "Kaybolmasın", ["bitis"] = "yarın" }));

        Assert.Contains("role=\"alert\"", hatali);
        Assert.Contains("value=\"Kaybolmas&#x131;n\"", hatali);
        Assert.Equal(1, BeyinCagrisi("gorev", "ekle"));
    }

    [Fact]
    public async Task GorevEkle_WithItsNextStepPriorityAndToday_WritesOnce_AndPutsItOnTheDay()
    {
        // The list the brain answers after the add has the new task in it.
        var (_, tarayici) = await HazirlaAsync(gorevler: Gorevler[..^1] +
            """, {"kimlik": "yeni", "baslik": "Afiş bas", "durum": "gelen", "proje": "kitap-kulubu", "yol": "projects/kitap-kulubu/gorevler/yeni.md", "gizli": false, "oncelik": "yuksek", "bekleyen": []}]""");

        var (_, sonra) = await IzleAsync(tarayici, await PostAsync(tarayici, "/Isler", "GorevEkle",
            new() { ["ac"] = "kitap-kulubu", ["baslik"] = "Afiş bas", ["adim"] = "Matbaayı ara", ["bugun"] = "true", ["yuksek"] = "true" }));

        Assert.Contains("Görev eklendi, Bugün'de", Duz(sonra));
        var komut = Assert.Single(Beyin.Cagrilar().Select(SahteBeyin.Argumanlar), a => a[0] == "gorev" && a[1] == "ekle");
        Assert.Equal(["gorev", "ekle", "--baslik=Afiş bas", "--proje=kitap-kulubu", "--sonraki-adim=Matbaayı ara", "--oncelik=yuksek"], komut.Take(6));
        await using var db = YeniDb();
        var y = await db.Yapilacaklar.SingleAsync(Ct);
        Assert.Equal(("yeni", Oncelik.Yuksek), (y.GorevKimligi, y.Oncelik));
    }

    [Fact]
    public async Task GorevEkle_ATaskDueToday_IsNotAddedToTheDayTwice()
    {
        var (_, tarayici) = await HazirlaAsync();

        await PostAsync(tarayici, "/Isler", "GorevEkle",
            new() { ["ac"] = "kitap-kulubu", ["baslik"] = "Afiş bas", ["bitis"] = "2026-11-09", ["bugun"] = "true" });

        Assert.Equal(1, BeyinCagrisi("gorev", "ekle"));
        await using var db = YeniDb();
        Assert.Empty(await db.Yapilacaklar.ToListAsync(Ct));
    }

    // The task is in the brain already: it must not be offered for adding again.
    [Fact]
    public async Task GorevEkle_WhenTheDayCannotTakeIt_SaysTheTaskIsThere()
    {
        var (_, tarayici) = await HazirlaAsync();

        var (_, sonra) = await IzleAsync(tarayici, await PostAsync(tarayici, "/Isler", "GorevEkle",
            new() { ["ac"] = "kitap-kulubu", ["baslik"] = "Listede yok", ["bugun"] = "true" }));

        Assert.Contains("Görev eklendi ama Bugün'e alınamadı", Duz(sonra));
        Assert.DoesNotContain("value=\"Listede yok\"", sonra);
    }

    [Fact]
    public async Task Gizle_TakesTheProjectOffThePage_AndGizlenenlerBringsItBack()
    {
        var (_, tarayici) = await HazirlaAsync();
        Assert.Contains("Balkon Bahçesi gizlensin mi?", Duz(await SayfaAsync(tarayici)));

        var (adres, sonra) = await IzleAsync(tarayici, await PostAsync(tarayici, "/Isler", "Gizle", new() { ["proje"] = "balkon", ["ac"] = "balkon" }));

        Assert.Equal("/Isler", adres);
        var metin = Duz(Ana(sonra));
        Assert.DoesNotContain("Sulama", metin);
        // The name stands only in the list of hidden projects.
        Assert.Contains("Gizlenenler · 1 proje Balkon Bahçesi Geri aç", metin);
        Assert.Single(Regex.Matches(metin, "Balkon Bahçesi"));

        var (_, geri) = await IzleAsync(tarayici, await PostAsync(tarayici, "/Isler", "Goster", new() { ["proje"] = "balkon" }));

        Assert.Contains("Sulama düzeni", Duz(geri));
        Assert.DoesNotContain("Gizlenenler ·", Duz(geri));
    }

    [Fact]
    public async Task EachState_SaysItsOwnSentence()
    {
        var (_, tarayici) = await HazirlaAsync(projeler: "[]", gorevler: "[]");
        Assert.Contains("Henüz proje ya da görev yok.", Duz(await SayfaAsync(tarayici)));

        Beyin.Cikti("proje liste", "down", 1);
        Assert.Contains("Projeler şu an okunamadı.", Duz(await SayfaAsync(tarayici)));

        var beyinsiz = Fabrika(Pazartesi, google: false);
        var diger = await WebOturumu.GirisliAsync(beyinsiz, UygulamaFabrikasi.SahipEposta, Ct);
        Assert.Contains("İkinci beyin bu bilgisayara bağlı değil.", Duz(await SayfaAsync(diger)));

        Beyin.Cikti("proje liste", Projeler);
        Beyin.Cikti("gorev liste", Gorevler);
        foreach (var proje in new[] { "balkon", "kitap-kulubu" })
            await PostAsync(tarayici, "/Isler", "Gizle", new() { ["proje"] = proje });
        Assert.Contains("Görünen proje yok.", Duz(await SayfaAsync(tarayici)));
    }

    // The tick's question (K-0046/m03) on the three pages that tick.

    private static int SoruSayisi(string html) => Regex.Matches(html, "value=\"bugunluk\"").Count;

    [Fact]
    public async Task Bugun_AsksOnlyOnWhatHangsOnATask_AndTheAnswerGoesThrough()
    {
        var (_, tarayici) = await HazirlaAsync();
        var bagli = await YapilacakEkleAsync("Formu yaz", gorev: "uye-girisi");
        await YapilacakEkleAsync("Ekmek al");
        await HatirlaticiEkleAsync("Her gün sulama", BugunGunu, new TimeOnly(20, 0), Tekrar.Gunluk, gorev: "sulama");
        await HatirlaticiEkleAsync("Eczane", BugunGunu, new TimeOnly(17, 0));

        var sayfa = await SayfaAsync(tarayici, "/");

        // The to-do of the task and the late task's own row; not the free to-do, the repeating reminder or the free one.
        Assert.Equal(2, SoruSayisi(sayfa));
        Assert.Contains($"popovertarget=\"tik-m-{bagli.Id}\"", sayfa);
        Assert.Contains("popovertarget=\"tik-g-sulama\"", sayfa);
        Assert.Contains("Tamamen mi, bugünlük mü?", Duz(sayfa));

        var (_, sonra) = await IzleAsync(tarayici, await PostAsync(tarayici, "/", "Yaptim&tarih=2026-11-09",
            new() { ["kimlik"] = $"m:{bagli.Id}", ["secim"] = "bugunluk" }));

        Assert.Contains("Bugünlük kapandı; görev açık", Duz(sonra));
        Assert.Equal(YapilacakDurumu.Yapildi, (await YapilacakOkuAsync(bagli.Id)).Durum);
        Assert.Equal(0, BeyinCagrisi("gorev", "bitir"));
    }

    [Fact]
    public async Task Hatirlaticilar_AsksOnAOneOffTaskReminder()
    {
        var (_, tarayici) = await HazirlaAsync();
        var bagli = await HatirlaticiEkleAsync("Formu gönder", BugunGunu, new TimeOnly(16, 0), gorev: "uye-girisi");
        await HatirlaticiEkleAsync("Eczane", BugunGunu, new TimeOnly(17, 0));

        var sayfa = await SayfaAsync(tarayici, "/Hatirlaticilar");
        Assert.Equal(1, SoruSayisi(sayfa));
        Assert.Contains($"popovertarget=\"tik-{bagli.Id}\"", sayfa);

        var (_, sonra) = await IzleAsync(tarayici, await PostAsync(tarayici, $"/Hatirlaticilar?id={bagli.Id}", "Yaptim", new() { ["secim"] = "bugunluk" }));

        Assert.Contains("Bugünlük kapandı; görev açık", Duz(sonra));
        var h = await HatirlaticiOkuAsync(bagli.Id);
        Assert.Equal((HatirlaticiDurumu.Acik, IstAn(2026, 11, 10, 16).ToUniversalTime()), (h.Durum, h.EtkinAn));
        Assert.Equal(0, BeyinCagrisi("gorev", "bitir"));
    }

    [Fact]
    public async Task Bildirimler_AsksOnAOneOffTaskReminder()
    {
        var (fabrika, tarayici) = await HazirlaAsync();
        var bagli = await HatirlaticiEkleAsync("Formu gönder", BugunGunu, new TimeOnly(6, 0), gorev: "uye-girisi");
        var bildirim = new Bildirim
        {
            KullaniciId = await SahipKimligiAsync(fabrika), Baslik = "Formu gönder", Metin = "bugün", KaynakTuru = "hatirlatici",
            HedefKimligi = bagli.Id.ToString(), OlusmaAni = Pazartesi.ToUniversalTime(),
        };
        await using (var db = YeniDb())
        {
            db.Bildirimler.Add(bildirim);
            await db.SaveChangesAsync(Ct);
        }

        var sayfa = await SayfaAsync(tarayici, "/Bildirimler");
        Assert.Equal(1, SoruSayisi(sayfa));

        var (_, sonra) = await IzleAsync(tarayici, await PostAsync(tarayici, $"/Bildirimler?id={bildirim.Id}", "Yaptim", new() { ["secim"] = "bugunluk" }));

        Assert.Contains("Bugünlük kapandı; görev açık", Duz(sonra));
        Assert.Equal(HatirlaticiDurumu.Acik, (await HatirlaticiOkuAsync(bagli.Id)).Durum);
        Assert.Equal(0, BeyinCagrisi("gorev", "bitir"));
    }

    [Fact]
    public async Task ThePage_IsForTheSahipOnly()
    {
        var (fabrika, _) = await HazirlaAsync();
        var disaridan = fabrika.CreateClient(new WebApplicationFactoryClientOptions { AllowAutoRedirect = false });

        var yanit = await disaridan.GetAsync("/Isler", Ct);

        Assert.Equal(HttpStatusCode.Redirect, yanit.StatusCode);
        Assert.Contains("/Hesap/Giris", yanit.Headers.Location!.OriginalString);
    }
}
