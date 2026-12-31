using System.Net;
using System.Net.Http.Json;
using System.Text.Json;
using System.Text.RegularExpressions;
using Kafamdakiler.Aliskanliklar;
using Microsoft.EntityFrameworkCore;

namespace Kafamdakiler.Tests;

// The habit screens of the web (the list, one habit's page, the form), the same as the phone's: what a card and a page hold, where adding,
// the archive and the menu are, the order of the cards, and the quick entries the page's script sends.
public sealed class AliskanlikSayfalariTests(UygulamaFabrikasi uygulama) : IClassFixture<UygulamaFabrikasi>
{
    private CancellationToken Ct => TestContext.Current.CancellationToken;

    private static DateOnly Bugun => AliskanlikIslemleri.Bugun();

    private async Task<HttpClient> HazirlaAsync()
    {
        await using var db = uygulama.YeniDb();
        await db.Aliskanliklar.ExecuteDeleteAsync(Ct);
        return await WebOturumu.GirisliAsync(uygulama, UygulamaFabrikasi.SahipEposta, Ct);
    }

    private async Task<Aliskanlik> EkleAsync(string ad, Action<Aliskanlik>? ayar = null)
    {
        await using var db = uygulama.YeniDb();
        var a = new Aliskanlik
        {
            Ad = ad, Tur = AliskanlikTuru.Sayac, Ikon = "droplet", Renk = "blue", Olcu = Olcu.Sayili, HedefYonu = HedefYonu.EnAz,
            GunlukHedef = 8, Birim = "bardak", Siklik = Siklik.HerGun, Sira = await db.Aliskanliklar.CountAsync(Ct),
        };
        ayar?.Invoke(a);
        db.Aliskanliklar.Add(a);
        await db.SaveChangesAsync(Ct);
        return a;
    }

    private static void Raf(Aliskanlik a)
    {
        a.Tur = AliskanlikTuru.Raf;
        a.GunlukHedef = 30;
        a.Birim = "sayfa";
        a.OgeEtiketi = "Kitap";
    }

    // Belirli günler without today: never planned today.
    private static void BugunDegil(Aliskanlik a)
    {
        a.Siklik = Siklik.BelirliGunler;
        a.Gunler = Gorunum.Haftanin[((int)Bugun.DayOfWeek + 7) % 7]; // tomorrow (Monday = 0)
    }

    private async Task<string> HamAsync(HttpClient tarayici, string yol)
    {
        var yanit = await tarayici.GetAsync(yol, Ct);
        Assert.Equal(HttpStatusCode.OK, yanit.StatusCode);
        return await WebOturumu.HamAsync(yanit, Ct);
    }

    private static string Duz(string html) => Regex.Replace(Regex.Replace(WebUtility.HtmlDecode(html), "<[^>]+>", " "), "\\s+", " ").Trim();

    private static string Kart(string ham, Guid id)
    {
        var bas = ham.IndexOf($"id=\"h-{id}\"", StringComparison.Ordinal);
        return ham[bas..ham.IndexOf("</article>", bas, StringComparison.Ordinal)];
    }

    private static string Token(string ham) =>
        Regex.Match(ham, "name=\"__RequestVerificationToken\"[^>]*value=\"([^\"]+)\"").Groups[1].Value;

    // Posts a form the way the page does; `yerinde` is the page's script (it gets JSON instead of a redirect).
    private async Task<HttpResponseMessage> PostAsync(HttpClient tarayici, string yol, Dictionary<string, string> alanlar, bool yerinde = false)
    {
        var token = Token(await tarayici.GetStringAsync("/Aliskanliklar/Duzenle", Ct));
        using var istek = new HttpRequestMessage(HttpMethod.Post, yol)
        {
            Content = new FormUrlEncodedContent(new Dictionary<string, string>(alanlar) { ["__RequestVerificationToken"] = token }),
        };
        if (yerinde)
            istek.Headers.Add("X-Kd-Yerinde", "1");
        return await tarayici.SendAsync(istek, Ct);
    }

    private async Task<JsonElement> JsonAsync(HttpResponseMessage yanit)
    {
        Assert.Equal(HttpStatusCode.OK, yanit.StatusCode);
        using var json = JsonDocument.Parse(await yanit.Content.ReadAsStringAsync(Ct));
        return json.RootElement.Clone();
    }

    // The card

    [Fact]
    public async Task Card_ShowsFrequencyStreakValueAndSevenDays_ButNoStrengthAndNoPencil()
    {
        var tarayici = await HazirlaAsync();
        var su = await EkleAsync("Su");
        var spor = await EkleAsync("Spor", a => { a.Olcu = Olcu.EvetHayir; a.GunlukHedef = null; a.Birim = null; });
        var kahve = await EkleAsync("Kahve", a => { a.HedefYonu = HedefYonu.EnCok; a.GunlukHedef = 2; a.Birim = "fincan"; });
        var kos = await EkleAsync("Koşu", a => { a.Siklik = Siklik.HaftadaN; a.HaftalikSayi = 1; a.GunlukHedef = 2.5m; a.Birim = "km"; });
        await EkleAsync("Gitar", BugunDegil);
        var raf = await EkleAsync("Okuma", Raf);
        await using (var db = uygulama.YeniDb())
        {
            db.AliskanlikKayitlari.Add(new AliskanlikKaydi { AliskanlikId = su.Id, Tarih = Bugun, Miktar = 8 });
            db.AliskanlikKayitlari.Add(new AliskanlikKaydi { AliskanlikId = kos.Id, Tarih = Bugun, Miktar = 3 });
            await db.SaveChangesAsync(Ct);
        }

        var ham = await HamAsync(tarayici, "/Aliskanliklar");
        var metin = Duz(ham);

        Assert.Contains("Su Her gün · Seri 1 8 / 8 bardak", Duz("<" + Kart(ham, su.Id)));
        Assert.Contains("Haftada 1 gün · Seri 1 hafta", Duz("<" + Kart(ham, kos.Id)));
        Assert.Contains("0 / en çok 2 fincan", Duz("<" + Kart(ham, kahve.Id)));
        Assert.Contains("name=\"delta\" value=\"0.5\"", Kart(ham, kos.Id));
        // Yes/no: the button says it all.
        Assert.DoesNotContain("kd-bar", Kart(ham, spor.Id));
        Assert.Contains("Yaptım", Duz("<" + Kart(ham, spor.Id)));
        Assert.Contains("Devam eden kitap yok.", Duz("<" + Kart(ham, raf.Id)));
        Assert.Contains("Kitap ekle", Duz("<" + Kart(ham, raf.Id)));
        Assert.Contains("is-ok", Kart(ham, su.Id));
        Assert.Equal(7, Regex.Matches(Kart(ham, su.Id), "class=\"kd-strip-day").Count);
        Assert.DoesNotContain("Güç", metin);
        Assert.DoesNotContain("/Aliskanliklar/Duzenle/", ham);
        Assert.DoesNotContain("kd-today", ham);
        // The sections: today's habits with how many are done, then the others.
        Assert.Matches("Bugün · 3 / 5 .*Su .*Bugün planlı değil .*Gitar", metin);
    }

    // One habit's page

    [Fact]
    public async Task Detail_HasThreeNumbers_TheDayGrid_TheAmountChart_AndTheLastFiveSessions()
    {
        var tarayici = await HazirlaAsync();
        var raf = await EkleAsync("Okuma", a => { Raf(a); a.Ogeler.Add(new Oge { Ad = "Kitap bir", Toplam = 300, Durum = OgeDurumu.Devam }); });
        await using (var db = uygulama.YeniDb())
        {
            var oge = await db.Ogeler.SingleAsync(o => o.AliskanlikId == raf.Id, Ct);
            for (var i = 0; i < 6; i++)
                db.Oturumlar.Add(new Oturum { OgeId = oge.Id, Tarih = Bugun.AddDays(i - 6), BaslangicKonum = i * 10, BitisKonum = (i + 1) * 10, Dakika = 15 });
            await db.SaveChangesAsync(Ct);
        }

        var ham = await HamAsync(tarayici, $"/Aliskanliklar/Detay/{raf.Id}");
        var metin = Duz(ham);

        Assert.Equal(3, Regex.Matches(ham, "class=\"kd-stat\"").Count);
        Assert.Contains("Güç, düzenin: yaptığın her gün artar, kaçırınca biraz düşer; tek kaçırma sıfırlamaz.", metin);
        Assert.Matches("Raf Kitap ekle Okudum Devam · 1", metin);
        Assert.Contains("class=\"kd-heat\"", ham);
        Assert.Contains("Günlük miktar (sayfa)", metin);
        Assert.Contains("kd-chart-miktar", ham);
        Assert.DoesNotContain("kd-chart-dakika", ham);
        Assert.DoesNotContain("kd-chart-guc", ham);
        var oturumlar = Duz(ham[ham.IndexOf("id=\"kd-son-oturumlar\"", StringComparison.Ordinal)..ham.IndexOf("aliskanlik-penceresi-baslik", StringComparison.Ordinal)]);
        Assert.Equal(5, Regex.Matches(oturumlar, "Kitap bir · ").Count);
        Assert.Matches("Kitap bir · 50 → 60 .*· 15 dk .*Kitap bir · 10 → 20", oturumlar);
        Assert.DoesNotContain("Kitap bir · 0 → 10", oturumlar);
    }

    [Fact]
    public async Task Detail_WithoutRecordsSaysSo_AndAYesNoHabitHasNoAmountChart()
    {
        var tarayici = await HazirlaAsync();
        var spor = await EkleAsync("Spor", a => { a.Olcu = Olcu.EvetHayir; a.GunlukHedef = null; a.Birim = null; });

        var bos = await HamAsync(tarayici, $"/Aliskanliklar/Detay/{spor.Id}");
        await using (var db = uygulama.YeniDb())
        {
            db.AliskanlikKayitlari.Add(new AliskanlikKaydi { AliskanlikId = spor.Id, Tarih = Bugun, Miktar = 1 });
            await db.SaveChangesAsync(Ct);
        }
        var dolu = await HamAsync(tarayici, $"/Aliskanliklar/Detay/{spor.Id}");

        Assert.Contains("Henüz kayıt yok.", Duz(bos));
        Assert.DoesNotContain("class=\"kd-heat\"", bos);
        Assert.Contains("class=\"kd-heat\"", dolu);
        Assert.DoesNotContain("kd-chart-miktar", dolu);
        Assert.DoesNotContain("Son oturumlar", Duz(dolu));
    }

    // Adding, the archive and the menu

    [Fact]
    public async Task Adding_IsThePlusButton_TheArchiveIsAtTheBottom_AndTheHeaderHasNoButtons()
    {
        var tarayici = await HazirlaAsync();

        var bos = await HamAsync(tarayici, "/Aliskanliklar");

        Assert.Contains("Henüz alışkanlık yok. Sağ alttaki + ile ekle.", Duz(bos));
        var ekle = Regex.Match(bos, "<a class=\"kd-fab\"[^>]*>").Value;
        Assert.Contains("data-bs-target=\"#aliskanlik-penceresi\"", ekle);
        Assert.Contains("href=\"/Aliskanliklar/Duzenle\"", ekle);
        Assert.Contains("id=\"aliskanlik-penceresi\"", bos);
        Assert.Contains("class=\"kd-arsiv-satiri\"", bos);
        Assert.DoesNotContain("kd-btn-add", bos);
        Assert.Contains("Arşivde alışkanlık yok.", Duz(await HamAsync(tarayici, "/Aliskanliklar?arsiv=true")));

        var form = await HamAsync(tarayici, "/Aliskanliklar/Duzenle");
        var turler = Regex.Matches(form, "<input[^>]*name=\"Input.Tur\"[^>]*>").Select(m => m.Value).ToList();
        Assert.Equal(2, turler.Count);
        Assert.Contains(turler, t => t.Contains("value=\"Sayac\""));
        Assert.Contains(turler, t => t.Contains("value=\"Raf\""));
        Assert.DoesNotContain("handler=Sil", form);
        // Outside the window "Vazgeç" is a plain link: a dismiss attribute there would stop it from going anywhere.
        Assert.Matches("<a[^>]*href=\"/Aliskanliklar\"[^>]*>Vazgeç", System.Net.WebUtility.HtmlDecode(form));
        Assert.DoesNotContain("data-bs-dismiss=\"modal\">Vazgeç", System.Net.WebUtility.HtmlDecode(form));
    }

    [Fact]
    public async Task TheHabitPage_EditsArchivesAndDeletesFromItsMenu()
    {
        var tarayici = await HazirlaAsync();
        var su = await EkleAsync("Su", a => a.Arsivlendi = true);

        var ham = await HamAsync(tarayici, $"/Aliskanliklar/Detay/{su.Id}");

        var menu = ham[ham.IndexOf("aria-label=\"Diğer işlemler\"", StringComparison.Ordinal)..];
        menu = menu[..menu.IndexOf("</ul>", StringComparison.Ordinal)];
        Assert.Contains($"/Aliskanliklar/Duzenle/{su.Id}", menu);
        Assert.Contains("handler=Arsivle", menu);
        Assert.Contains("handler=Sil", menu);
        Assert.Contains("data-kd-onay=", menu);
        Assert.Contains("Arşivden çıkar", Duz(menu));
        Assert.Contains(">Arşivde</span>", WebUtility.HtmlDecode(ham));
    }

    // The order

    [Fact]
    public async Task Order_ASectionsCardsTradePlaces_TheOthersStay_AndAWrongListChangesNothing()
    {
        var tarayici = await HazirlaAsync();
        var bir = await EkleAsync("Bir");
        var gitar = await EkleAsync("Gitar", BugunDegil);
        var iki = await EkleAsync("İki");
        var token = Token(await HamAsync(tarayici, "/Aliskanliklar"));
        async Task<JsonElement> SiralaAsync(params Guid[] kimlikler)
        {
            using var istek = new HttpRequestMessage(HttpMethod.Post, "/Aliskanliklar?handler=Sira") { Content = JsonContent.Create(new { kimlikler }) };
            istek.Headers.Add("RequestVerificationToken", token);
            return await JsonAsync(await tarayici.SendAsync(istek, Ct));
        }
        async Task<List<Guid>> SiraAsync()
        {
            await using var db = uygulama.YeniDb();
            return await db.Aliskanliklar.OrderBy(a => a.Sira).Select(a => a.Id).ToListAsync(Ct);
        }

        Assert.True((await SiralaAsync(iki.Id, bir.Id)).GetProperty("tamam").GetBoolean());
        Assert.Equal([iki.Id, gitar.Id, bir.Id], await SiraAsync());

        Assert.False((await SiralaAsync(bir.Id, Guid.NewGuid())).GetProperty("tamam").GetBoolean());
        Assert.False((await SiralaAsync(bir.Id, bir.Id)).GetProperty("tamam").GetBoolean());
        Assert.Equal([iki.Id, gitar.Id, bir.Id], await SiraAsync());

        // Bugün's rings follow the same order.
        var serit = await HamAsync(tarayici, "/");
        Assert.True(serit.IndexOf($"id=\"h-{iki.Id}\"", StringComparison.Ordinal) < serit.IndexOf($"id=\"h-{bir.Id}\"", StringComparison.Ordinal));
    }

    // Quick entries and the form

    [Fact]
    public async Task QuickEntry_SentByTheScript_AnswersTheOutcome_AndWithoutItStillRedirects()
    {
        var tarayici = await HazirlaAsync();
        var su = await EkleAsync("Su");

        var arti = await JsonAsync(await PostAsync(tarayici, $"/Aliskanliklar?handler=Sayi&id={su.Id}", new() { ["delta"] = "1" }, yerinde: true));
        var yanlis = await JsonAsync(await PostAsync(tarayici, $"/Aliskanliklar?handler=Ayarla&id={su.Id}", new() { ["miktar"] = "-3" }, yerinde: true));
        var betiksiz = await PostAsync(tarayici, $"/Aliskanliklar?handler=Sayi&id={su.Id}", new() { ["delta"] = "1" });

        Assert.True(arti.GetProperty("tamam").GetBoolean());
        Assert.False(yanlis.GetProperty("tamam").GetBoolean());
        Assert.Contains("0 ya da daha büyük", yanlis.GetProperty("mesaj").GetString());
        Assert.Equal(HttpStatusCode.Redirect, betiksiz.StatusCode);
        await using var db = uygulama.YeniDb();
        Assert.Equal(2m, (await db.AliskanlikKayitlari.SingleAsync(k => k.AliskanlikId == su.Id, Ct)).Miktar);
    }

    [Fact]
    public async Task Form_KeepsWhatWasTypedWhenRefused_AndAYesNoHabitIsAtLeastUnlessItAlreadyWasALimit()
    {
        var tarayici = await HazirlaAsync();
        var sinir = await EkleAsync("Eski sınır", a => { a.Olcu = Olcu.EvetHayir; a.HedefYonu = HedefYonu.EnCok; a.GunlukHedef = null; a.Birim = null; });
        Dictionary<string, string> Form(string ad, string olcu) => new()
        {
            ["Input.Tur"] = "Sayac", ["Input.Ad"] = ad, ["Input.Ikon"] = "droplet", ["Input.Renk"] = "blue",
            ["Input.Olcu"] = olcu, ["Input.HedefYonu"] = "EnCok", ["Input.Siklik"] = "HerGun",
        };

        var reddedilen = await PostAsync(tarayici, "/Aliskanliklar/Duzenle", Form("Yazdığım ad", "Sayili"), yerinde: true);
        var yeni = await JsonAsync(await PostAsync(tarayici, "/Aliskanliklar/Duzenle", Form("Yeni", "EvetHayir"), yerinde: true));
        var eski = await PostAsync(tarayici, $"/Aliskanliklar/Duzenle/{sinir.Id}", Form("Eski sınır 2", "EvetHayir"));

        var sayfa = WebUtility.HtmlDecode(await reddedilen.Content.ReadAsStringAsync(Ct));
        Assert.Equal(HttpStatusCode.OK, reddedilen.StatusCode);
        Assert.Contains("value=\"Yazdığım ad\"", sayfa);
        Assert.Contains("birim zorunlu", sayfa);
        Assert.StartsWith("/Aliskanliklar#h-", yeni.GetProperty("git").GetString());
        Assert.Equal(HttpStatusCode.Redirect, eski.StatusCode);
        await using var db = uygulama.YeniDb();
        Assert.Equal(HedefYonu.EnAz, (await db.Aliskanliklar.SingleAsync(a => a.Ad == "Yeni", Ct)).HedefYonu);
        Assert.Equal(HedefYonu.EnCok, (await db.Aliskanliklar.SingleAsync(a => a.Id == sinir.Id, Ct)).HedefYonu);
    }
}
