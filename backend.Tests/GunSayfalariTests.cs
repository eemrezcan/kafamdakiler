using System.Net;
using System.Text.RegularExpressions;
using Kafamdakiler.Aliskanliklar;
using Kafamdakiler.Bildirimler;
using Kafamdakiler.Hatirlaticilar;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.EntityFrameworkCore;

namespace Kafamdakiler.Tests;

// The web pages of K-0024 (Bugün's one list, Takvim, the day capacity, the shelf inside the habit page) in a browser's shoes: cookies,
// antiforgery tokens, no automatic redirects. A fake beyin.py behind them and a clock the test owns (Monday 2026-11-09, 07:00 in Istanbul:
// the brain's day is 2026-11-09, yesterday was a Sunday). What they hold on to: every way of finishing an item runs the chain with its
// reminder, a refusal is said on the page, and a page that is not the Sahip's stays closed.
public sealed partial class GunSayfalariTests(UygulamaFabrikasi uygulama) : GunTestTabani(uygulama), IClassFixture<UygulamaFabrikasi>
{
    private const string Proje = """[{"kimlik": "kitap-kulubu", "baslik": "Kitap Kulübü", "yol": "projects/kitap-kulubu/index.md"}]""";

    [GeneratedRegex("name=\"__RequestVerificationToken\"[^>]*value=\"([^\"]+)\"")]
    private static partial Regex TokenDeseni();

    private async Task<(WebApplicationFactory<Program> Fabrika, HttpClient Tarayici)> HazirlaAsync(string? kapasiteSaat = null)
    {
        await GunTemizleAsync();
        await using (var db = YeniDb())
        {
            await db.Bildirimler.ExecuteDeleteAsync(Ct);
            await db.Oturumlar.ExecuteDeleteAsync(Ct);
            await db.Ogeler.ExecuteDeleteAsync(Ct);
            await db.Aliskanliklar.ExecuteDeleteAsync(Ct);
        }

        Beyin.Cikti("[]");
        Beyin.Cikti("proje liste", Proje);
        Beyin.Cikti("gorev liste", GorevListesi);
        var fabrika = GunFabrikasi(kapasiteSaat: kapasiteSaat);
        return (fabrika, await WebOturumu.GirisliAsync(fabrika, UygulamaFabrikasi.SahipEposta, Ct));
    }

    private async Task<string> HamAsync(HttpClient tarayici, string yol)
    {
        var yanit = await tarayici.GetAsync(yol, Ct);
        Assert.Equal(HttpStatusCode.OK, yanit.StatusCode);
        return await WebOturumu.HamAsync(yanit, Ct);
    }

    private static string Metin(string ham) => WebUtility.HtmlDecode(ham);

    // The words of a piece of HTML, one space between them.
    private static string Duz(string html) => Regex.Replace(Regex.Replace(Metin(html), "<[^>]+>", " "), "\\s+", " ").Trim();

    // Posts the fields to the handler of a page; the token comes from that page. The answer is the redirect, not followed.
    private async Task<HttpResponseMessage> PostAsync(HttpClient tarayici, string sayfa, string islem, Dictionary<string, string> alanlar)
    {
        var token = TokenDeseni().Match(await tarayici.GetStringAsync(sayfa.Split('?')[0], Ct)).Groups[1].Value;
        Assert.NotEmpty(token);
        var govde = new Dictionary<string, string>(alanlar) { ["__RequestVerificationToken"] = token };
        var ayrac = sayfa.Contains('?') ? "&" : "?";
        var adres = islem.Length == 0 ? sayfa : $"{sayfa}{ayrac}handler={islem}";
        return await tarayici.PostAsync(adres, new FormUrlEncodedContent(govde), Ct);
    }

    private async Task<string> SonrakiAsync(HttpClient tarayici, HttpResponseMessage yonlendirme)
    {
        Assert.Equal(HttpStatusCode.Redirect, yonlendirme.StatusCode);
        var yanit = await tarayici.GetAsync(yonlendirme.Headers.Location, Ct);
        return Metin(await yanit.Content.ReadAsStringAsync(Ct));
    }

    // The part of the page that belongs to one row of the day list.
    private static string Satir(string ham, string kimlik)
    {
        var bas = ham.IndexOf($"data-kd-oge=\"{kimlik}\"", StringComparison.Ordinal);
        Assert.True(bas >= 0, $"row {kimlik} is not on the page");
        var son = ham.IndexOf("data-kd-oge=\"", bas + 10, StringComparison.Ordinal);
        return son < 0 ? ham[bas..] : ham[bas..son];
    }

    private string[][] Cagrilar(string komut, string alt) =>
        Beyin.Cagrilar().Select(SahteBeyin.Argumanlar).Where(c => c[0] == komut && c[1] == alt).ToArray();

    private const string MaddeSonucu = """{"id": "a3f09c", "baslik": "Rapor yaz", "bolum": "Yapılacaklar", "durum": "yapildi"}""";

    private void BugunPlani(string[] maddeler, string geciken = "[]") => Beyin.Cikti("gun goster", GunJson(BugunMetni, maddeler, geciken));

    // Bugün: the one list

    [Fact]
    public async Task Bugun_Yaptim_OnATaskWithAReminder_FinishesTheTask_AndClosesTheReminder()
    {
        var (_, tarayici) = await HazirlaAsync();
        BugunPlani([], geciken: "[" + Geciken("uye-girisi", "Üye girişi", "2026-11-07", 2) + "]");
        Beyin.Cikti("gorev bitir", """{"yol": "projects/kitap-kulubu/gorevler/uye-girisi.md", "kimlik": "uye-girisi", "degisen": ["durum"]}""");
        var h = await HatirlaticiEkleAsync("Üye girişini hatırlat", BugunGunu, new TimeOnly(15, 0), gorev: "uye-girisi");

        var sonraki = await SonrakiAsync(tarayici, await PostAsync(tarayici, "/", "Yaptim", new() { ["kimlik"] = "g:uye-girisi", ["geri"] = "false" }));

        Assert.Single(Cagrilar("gorev", "bitir"));
        Assert.Equal(HatirlaticiDurumu.Tamam, (await HatirlaticiOkuAsync(h.Id)).Durum);
        Assert.Contains("bağlı 1 iş de kapandı", sonraki);
    }

    [Fact]
    public async Task Bugun_Yaptim_OnAFreeReminder_ClosesIt_AndUndoOpensItAgain()
    {
        var (_, tarayici) = await HazirlaAsync();
        BugunPlani([]);
        var h = await HatirlaticiEkleAsync("Eczaneye uğra", BugunGunu, new TimeOnly(16, 30));

        await SonrakiAsync(tarayici, await PostAsync(tarayici, "/", "Yaptim", new() { ["kimlik"] = $"h:{h.Id}", ["geri"] = "false" }));
        Assert.Equal(HatirlaticiDurumu.Tamam, (await HatirlaticiOkuAsync(h.Id)).Durum);

        var geri = await SonrakiAsync(tarayici, await PostAsync(tarayici, "/", "Yaptim", new() { ["kimlik"] = $"h:{h.Id}", ["geri"] = "true" }));
        Assert.Equal(HatirlaticiDurumu.Acik, (await HatirlaticiOkuAsync(h.Id)).Durum);
        Assert.Contains("Yeniden açıldı", geri);
    }

    [Fact]
    public async Task ProjectPage_FinishingATask_ClosesTheReminderTiedToIt()
    {
        var (_, tarayici) = await HazirlaAsync();
        Beyin.Cikti("proje goster", """{"kimlik": "kitap-kulubu", "baslik": "Kitap Kulübü", "yol": "projects/kitap-kulubu/index.md", "durum": "d", "siradaki_adim": "s", "acik_gorevler": [{"kimlik": "uye-girisi", "baslik": "Üye girişi", "durum": "aktif", "yol": "projects/kitap-kulubu/gorevler/uye-girisi.md"}], "son_gunluk": []}""");
        Beyin.Cikti("gorev bitir", """{"yol": "projects/kitap-kulubu/gorevler/uye-girisi.md", "kimlik": "uye-girisi", "degisen": ["durum"]}""");
        var h = await HatirlaticiEkleAsync("Üye girişini hatırlat", BugunGunu, new TimeOnly(15, 0), gorev: "uye-girisi");

        var sonraki = await SonrakiAsync(tarayici, await PostAsync(tarayici, "/Beyin/Proje/kitap-kulubu", "GorevBitir", new() { ["gorev"] = "uye-girisi" }));

        Assert.Equal(HatirlaticiDurumu.Tamam, (await HatirlaticiOkuAsync(h.Id)).Durum);
        Assert.Contains("bağlı hatırlatıcı da kapandı", sonraki);
    }

    // Bugün: carry over, split, the reminder of a row

    [Fact]
    public async Task Bugun_TheNewItemForm_WithoutTheReminderCheckbox_IgnoresTheReminderFields()
    {
        var (_, tarayici) = await HazirlaAsync();
        BugunPlani([]);
        Beyin.Cikti("gun ekle", $$"""{"tarih": "{{BugunMetni}}", "madde": {"id": "a3f09c", "baslik": "Rapor yaz", "bolum": "Yapılacaklar", "durum": "acik"}, "tahmin_onerisi": null}""");

        await SonrakiAsync(tarayici, await PostAsync(tarayici, "/", "Ekle", new() { ["yeni.Baslik"] = "Rapor yaz", ["h.Saat"] = "14:00", ["h.Tekrar"] = "gunluk" }));

        await using var db = YeniDb();
        Assert.Empty(await db.Hatirlaticilar.ToListAsync(Ct));
    }

    // Bugün: what yesterday left

    // The capacity page

    [Fact]
    public async Task CapacityPage_ShowsTheFallback_SavesBothValues_AndRefusesNonsense()
    {
        var (_, tarayici) = await HazirlaAsync(kapasiteSaat: "5");

        var ilk = Metin(await HamAsync(tarayici, "/Ayarlar/Gun"));
        Assert.Contains("yapılandırmadaki varsayılan", ilk);
        Assert.Contains("value=\"300\"", await HamAsync(tarayici, "/Ayarlar/Gun"));

        var kotu = await PostAsync(tarayici, "/Ayarlar/Gun", "", new() { ["Input.HaftaIciDk"] = "0", ["Input.HaftaSonuDk"] = "60" });
        Assert.Equal(HttpStatusCode.OK, kotu.StatusCode);
        Assert.Contains("1 ile 1440", Metin(await kotu.Content.ReadAsStringAsync(Ct)));
        await using (var db = YeniDb())
            Assert.Empty(await db.GunAyarlari.ToListAsync(Ct));

        await SonrakiAsync(tarayici, await PostAsync(tarayici, "/Ayarlar/Gun", "", new() { ["Input.HaftaIciDk"] = "420", ["Input.HaftaSonuDk"] = "90" }));
        await using (var db = YeniDb())
        {
            var satir = await db.GunAyarlari.SingleAsync(Ct);
            Assert.Equal((420, 90), (satir.HaftaIciDk, satir.HaftaSonuDk));
        }

        var sonra = await HamAsync(tarayici, "/Ayarlar/Gun");
        Assert.Contains("value=\"420\"", sonra);
        Assert.DoesNotContain("yapılandırmadaki varsayılan", Metin(sonra));
    }

    [Theory]
    [InlineData("/Takvim")]
    [InlineData("/Bildirimler")]
    [InlineData("/Ayarlar/Gun")]
    public async Task TheNewPages_AreClosedToVisitorsAndToTheAsistan(string yol)
    {
        var (fabrika, _) = await HazirlaAsync();

        var anonim = await fabrika.CreateClient(new WebApplicationFactoryClientOptions { AllowAutoRedirect = false }).GetAsync(yol, Ct);
        Assert.Equal(HttpStatusCode.Redirect, anonim.StatusCode);
        Assert.Equal("/Hesap/Giris", anonim.Headers.Location!.AbsolutePath);

        var asistan = await WebOturumu.GirisliAsync(fabrika, UygulamaFabrikasi.AsistanEposta, Ct);
        var yanit = await asistan.GetAsync(yol, Ct);
        Assert.Equal(HttpStatusCode.Redirect, yanit.StatusCode);
        Assert.Equal("/Hesap/Erisim", yanit.Headers.Location!.AbsolutePath);
    }

    // Takvim

    [Fact]
    public async Task Takvim_AnotherDayAndMonth_AreAskedForInTheAddress_AndABadOneFallsBackToToday()
    {
        var (_, tarayici) = await HazirlaAsync();
        BugunPlani([]);
        await EtkinlikEkleAsync("Dişçi", IstAn(2026, 12, 3, 10), IstAn(2026, 12, 3, 11));

        var aralik = Metin(await HamAsync(tarayici, "/Takvim?ay=2026-12&gun=2026-12-03"));
        Assert.Contains("Aralık 2026", aralik);
        Assert.Contains("Perşembe 3 Aralık", aralik);
        Assert.Contains("Dişçi", aralik);

        var bozuk = await HamAsync(tarayici, "/Takvim?ay=bozuk&gun=yok");
        Assert.Contains("Kasım 2026", Metin(bozuk));
        Assert.Contains("kd-ay-gun is-bugun is-secili", bozuk);
    }

    [Fact]
    public async Task Takvim_WithNoBrain_StillShowsRemindersAndEvents_WithoutAWarning()
    {
        await GunTemizleAsync();
        await EtkinlikEkleAsync("Dişçi", IstAn(2026, 11, 9, 10), IstAn(2026, 11, 9, 11));
        // The plain fixture has no brain: the app is built without a fake one.
        var fabrika = Fabrika(Pazartesi, google: false);
        var tarayici = await WebOturumu.GirisliAsync(fabrika, UygulamaFabrikasi.SahipEposta, Ct);

        var metin = Metin(await HamAsync(tarayici, "/Takvim"));

        Assert.DoesNotContain("beyin ayarlı değil", metin);
        Assert.Contains("Dişçi", metin);
    }

    // Habits: the shelf inside the habit's page, and the reading log

    private async Task<(Guid AliskanlikId, Guid OgeId)> RafAliskanligiAsync(string kitap = "Suç ve Ceza", decimal toplam = 600)
    {
        await using var db = YeniDb();
        var a = new Aliskanlik
        {
            Ad = "Okuma", Tur = AliskanlikTuru.Raf, Ikon = "book-open", Renk = "violet", Olcu = Olcu.Sayili, HedefYonu = HedefYonu.EnAz,
            GunlukHedef = 20, Birim = "sayfa", OgeEtiketi = "Kitap", Siklik = Siklik.HerGun,
        };
        var o = new Oge { Ad = kitap, Toplam = toplam, Durum = OgeDurumu.Devam };
        a.Ogeler.Add(o);
        a.Ogeler.Add(new Oge { Ad = "Sıradaki kitap", Toplam = 200, Durum = OgeDurumu.Siradaki });
        db.Aliskanliklar.Add(a);
        await db.SaveChangesAsync(Ct);
        return (a.Id, o.Id);
    }

    [Fact]
    public async Task ShelfCard_ShowsTheBookWithABarAndAnOkudumButton_AndItsFormIsInAModal()
    {
        var (_, tarayici) = await HazirlaAsync();
        var (_, ogeId) = await RafAliskanligiAsync();

        var ham = await HamAsync(tarayici, "/Aliskanliklar");

        // The card holds no input row any more: a button opens the modal, and the modal holds the same form (same handler).
        Assert.Contains($"data-bs-target=\"#okudum-{ogeId}\"", ham);
        var modal = ham[ham.IndexOf($"id=\"okudum-{ogeId}\"", StringComparison.Ordinal)..];
        modal = modal[..modal.IndexOf("</form>", StringComparison.Ordinal)];
        Assert.Contains("handler=Ilerleme", modal);
        Assert.Contains($"name=\"ogeId\" value=\"{ogeId}\"", modal);
        Assert.Contains("name=\"bitisKonum\"", modal);
        Assert.Contains("name=\"dakika\"", modal);
        Assert.DoesNotContain("kd-progress-form", ham[..ham.IndexOf($"id=\"okudum-{ogeId}\"", StringComparison.Ordinal)]);
        Assert.Contains("0 / 600 sayfa", Metin(ham));
        Assert.Contains("role=\"progressbar\"", ham[..ham.IndexOf($"id=\"okudum-{ogeId}\"", StringComparison.Ordinal)]);
    }

    [Fact]
    public async Task ShelfHabit_ShowsItsShelfOnItsOwnPage_AndTheOldShelfAddressRedirectsThere()
    {
        var (_, tarayici) = await HazirlaAsync();
        var (id, _) = await RafAliskanligiAsync();

        var ham = await HamAsync(tarayici, $"/Aliskanliklar/Detay/{id}");

        Assert.Contains("id=\"raf\"", ham);
        Assert.Contains("Suç ve Ceza", Metin(ham));
        Assert.Contains("Sıradaki kitap", Metin(ham));
        Assert.Contains("Devam · 1", Metin(ham));
        Assert.Contains("data-bs-target=\"#okuma-modal\"", ham);
        Assert.Contains("id=\"okuma-modal\"", ham);
        Assert.Contains("name=\"bitisKonum\"", ham);
        Assert.Contains("name=\"dakika\"", ham);

        var eski = await tarayici.GetAsync($"/Aliskanliklar/Raf/{id}", Ct);
        Assert.Equal(HttpStatusCode.Redirect, eski.StatusCode);
        Assert.Equal($"/Aliskanliklar/Detay/{id}#raf", eski.Headers.Location!.OriginalString);
    }

    [Fact]
    public async Task APlainHabit_HasNoShelfNoModal_AndItsOldShelfAddressGoesToItsPage()
    {
        var (_, tarayici) = await HazirlaAsync();
        Guid id;
        await using (var db = YeniDb())
        {
            var a = new Aliskanlik
            {
                Ad = "Su", Tur = AliskanlikTuru.Sayac, Ikon = "book", Renk = "blue", Olcu = Olcu.EvetHayir, HedefYonu = HedefYonu.EnAz, GunlukHedef = 1, Siklik = Siklik.HerGun,
            };
            db.Aliskanliklar.Add(a);
            await db.SaveChangesAsync(Ct);
            id = a.Id;
        }

        var ham = await HamAsync(tarayici, $"/Aliskanliklar/Detay/{id}");
        var eski = await tarayici.GetAsync($"/Aliskanliklar/Raf/{id}", Ct);

        Assert.DoesNotContain("id=\"raf\"", ham);
        Assert.DoesNotContain("okuma-modal", ham);
        Assert.Equal($"/Aliskanliklar/Detay/{id}", eski.Headers.Location!.OriginalString);
    }

    [Fact]
    public async Task ReadingLog_FromTheModal_AddsASession_AndComesBackToTheShelf()
    {
        var (_, tarayici) = await HazirlaAsync();
        var (id, ogeId) = await RafAliskanligiAsync();

        var yanit = await PostAsync(tarayici, $"/Aliskanliklar/Detay/{id}", "Okuma", new() { ["ogeId"] = ogeId.ToString(), ["bitisKonum"] = "35", ["dakika"] = "40" });

        Assert.Equal($"/Aliskanliklar/Detay/{id}#raf", yanit.Headers.Location!.OriginalString);
        Assert.Contains("Okuma kaydedildi", await SonrakiAsync(tarayici, yanit));
        await using var db = YeniDb();
        var oturum = await db.Oturumlar.SingleAsync(Ct);
        Assert.Equal((ogeId, 0m, 35m, 40), (oturum.OgeId, oturum.BaslangicKonum, oturum.BitisKonum, oturum.Dakika));
    }

    [Fact]
    public async Task ReadingLog_SaysWhatIsWrong_AndRefusesABookOfAnotherHabit()
    {
        var (_, tarayici) = await HazirlaAsync();
        var (id, ogeId) = await RafAliskanligiAsync();

        var eksik = await SonrakiAsync(tarayici, await PostAsync(tarayici, $"/Aliskanliklar/Detay/{id}", "Okuma", new() { ["ogeId"] = ogeId.ToString() }));
        var tasan = await SonrakiAsync(tarayici, await PostAsync(tarayici, $"/Aliskanliklar/Detay/{id}", "Okuma", new() { ["ogeId"] = ogeId.ToString(), ["bitisKonum"] = "700" }));
        var baska = await PostAsync(tarayici, $"/Aliskanliklar/Detay/{id}", "Okuma", new() { ["ogeId"] = Guid.NewGuid().ToString(), ["bitisKonum"] = "10" });

        Assert.Contains("Nereye kadar geldiğini yaz", eksik);
        Assert.Contains("aşamaz", tasan);
        Assert.Equal(HttpStatusCode.NotFound, baska.StatusCode);
        await using var db = YeniDb();
        Assert.Empty(await db.Oturumlar.ToListAsync(Ct));
    }

    // Beyin

    [Fact]
    public async Task Beyin_HasTheSearchOnTop_AndTheProjectsBelow()
    {
        var (_, tarayici) = await HazirlaAsync();

        var ham = await HamAsync(tarayici, "/Beyin");
        var metin = Metin(ham);

        Assert.Contains("<title>Beyin - Kafamdakiler", metin);
        Assert.Contains("action=\"/Beyin/Ara\"", ham);
        Assert.Contains("name=\"q\"", ham);
        Assert.Contains("Kitap Kulübü", metin);
        // The search comes before the projects.
        Assert.True(ham.IndexOf("name=\"q\"", StringComparison.Ordinal) < ham.IndexOf("href=\"/Beyin/Proje/kitap-kulubu\"", StringComparison.Ordinal));
        Assert.Contains("href=\"/Beyin/Proje/kitap-kulubu\"", ham);
    }

    // The notification center and the bell

    private async Task<Bildirim> BildirimEkleAsync(
        WebApplicationFactory<Program> fabrika, string baslik, int dakikaOnce, bool okundu = false, string kaynak = "asistan", string? hedef = null, Guid? kullanici = null)
    {
        var b = new Bildirim
        {
            KullaniciId = kullanici ?? await SahipKimligiAsync(fabrika), Baslik = baslik, Metin = baslik + " metni", KaynakTuru = kaynak, HedefKimligi = hedef,
            OlusmaAni = Pazartesi.ToUniversalTime().AddMinutes(-dakikaOnce), OkunmaAni = okundu ? Pazartesi.ToUniversalTime() : null,
        };
        await using var db = YeniDb();
        db.Bildirimler.Add(b);
        await db.SaveChangesAsync(Ct);
        return b;
    }

    private async Task<Bildirim> BildirimOkuAsync(Guid id)
    {
        await using var db = YeniDb();
        return await db.Bildirimler.AsNoTracking().SingleAsync(b => b.Id == id, Ct);
    }

    [Fact]
    public async Task TheBell_CountsTheUnreadOnesOfThisPerson_AndIsQuietAtZero()
    {
        var (fabrika, tarayici) = await HazirlaAsync();
        BugunPlani([]);

        var bos = await HamAsync(tarayici, "/");
        Assert.Contains("class=\"kd-icon-btn kd-zil", bos);
        Assert.DoesNotContain("data-kd-zil-sayi", bos);

        await BildirimEkleAsync(fabrika, "Bir", 5);
        await BildirimEkleAsync(fabrika, "İki", 4);
        await BildirimEkleAsync(fabrika, "Okunmuş", 3, okundu: true);
        await BildirimEkleAsync(fabrika, "Başkasının", 2, kullanici: Guid.NewGuid());

        var ham = await HamAsync(tarayici, "/");
        Assert.Matches("data-kd-zil-sayi>2<", ham);
        Assert.Contains("2 okunmamış", Metin(ham));
        // The bell is not one of the five entries.
        Assert.DoesNotContain("Bildirimler</a>", Regex.Match(ham, "<div (?:b-[a-z0-9]+ )?class=\"kd-nav-links\"[^>]*>.*?</div>", RegexOptions.Singleline).Value);
    }

    [Fact]
    public async Task Bildirimler_ListsOwnRowsNewestFirst_WithTheUnreadMarked_AndNeverSomeoneElses()
    {
        var (fabrika, tarayici) = await HazirlaAsync();
        BugunPlani([]);
        await BildirimEkleAsync(fabrika, "Eski olan", 30, okundu: true);
        await BildirimEkleAsync(fabrika, "Yeni olan", 1);
        await BildirimEkleAsync(fabrika, "Başkasının bildirimi", 2, kullanici: Guid.NewGuid());

        var ham = await HamAsync(tarayici, "/Bildirimler");
        var metin = Metin(ham);

        Assert.Contains("<title>Bildirimler - Kafamdakiler", metin);
        Assert.True(metin.IndexOf("Yeni olan", StringComparison.Ordinal) < metin.IndexOf("Eski olan", StringComparison.Ordinal));
        Assert.DoesNotContain("Başkasının", metin);
        // Only the unread row has the marker and the "Okundu" button.
        Assert.Single(Regex.Matches(ham, "kd-bildirim is-okunmamis"));
        Assert.Single(Regex.Matches(ham, "handler=Okundu"));
        Assert.Contains("handler=TumuOkundu", ham);
    }

    [Fact]
    public async Task Bildirimler_MarksOneAsRead_OrAllOfThem_AndDeletesNothing()
    {
        var (fabrika, tarayici) = await HazirlaAsync();
        BugunPlani([]);
        var bir = await BildirimEkleAsync(fabrika, "Bir", 3);
        var iki = await BildirimEkleAsync(fabrika, "İki", 2);
        var baskasi = await BildirimEkleAsync(fabrika, "Başkasının", 1, kullanici: Guid.NewGuid());

        await SonrakiAsync(tarayici, await PostAsync(tarayici, $"/Bildirimler?id={bir.Id}", "Okundu", new()));
        Assert.NotNull((await BildirimOkuAsync(bir.Id)).OkunmaAni);
        Assert.Null((await BildirimOkuAsync(iki.Id)).OkunmaAni);

        var hepsi = await SonrakiAsync(tarayici, await PostAsync(tarayici, "/Bildirimler", "TumuOkundu", new()));
        Assert.Contains("Hepsi okundu", hepsi);
        Assert.NotNull((await BildirimOkuAsync(iki.Id)).OkunmaAni);
        // Somebody else's row is not touched, and no row is gone.
        Assert.Null((await BildirimOkuAsync(baskasi.Id)).OkunmaAni);
        await using var db = YeniDb();
        Assert.Equal(3, await db.Bildirimler.CountAsync(Ct));
        Assert.DoesNotContain("handler=TumuOkundu", await HamAsync(tarayici, "/Bildirimler"));
    }

    [Fact]
    public async Task Bildirimler_PagesBackwardsInThirties_FromTheOldestRowShown()
    {
        var (fabrika, tarayici) = await HazirlaAsync();
        BugunPlani([]);
        var sahip = await SahipKimligiAsync(fabrika);
        await using (var db = YeniDb())
        {
            for (var i = 0; i < 35; i++)
                db.Bildirimler.Add(new Bildirim
                {
                    KullaniciId = sahip, Baslik = $"Sıra {i:00}", Metin = "m", KaynakTuru = "asistan", OlusmaAni = Pazartesi.ToUniversalTime().AddMinutes(-i), OkunmaAni = Pazartesi.ToUniversalTime(),
                });
            await db.SaveChangesAsync(Ct);
        }

        var ilk = await HamAsync(tarayici, "/Bildirimler");
        Assert.Equal(30, Regex.Matches(ilk, "data-kd-bildirim=").Count);
        Assert.Contains("Sıra 00", Metin(ilk));
        Assert.DoesNotContain("Sıra 30", Metin(ilk));
        var baglanti = Regex.Match(ilk, "href=\"([^\"]*once=[^\"]*)\"").Groups[1].Value;
        Assert.NotEmpty(baglanti);

        var ikinci = await HamAsync(tarayici, WebUtility.HtmlDecode(baglanti));
        Assert.Equal(5, Regex.Matches(ikinci, "data-kd-bildirim=").Count);
        Assert.Contains("Sıra 30", Metin(ikinci));
        Assert.Contains("Sıra 34", Metin(ikinci));
        Assert.DoesNotContain("once=", ikinci);
    }

    [Fact]
    public async Task Bildirimler_AReminderNotification_OffersYaptimAndErtele_UntilTheReminderIsClosed()
    {
        var (fabrika, tarayici) = await HazirlaAsync();
        BugunPlani([]);
        var acik = await HatirlaticiEkleAsync("Eczaneye uğra", BugunGunu, new TimeOnly(16, 30));
        var kapali = await HatirlaticiEkleAsync("Kapanmış", BugunGunu, new TimeOnly(17, 0), durum: HatirlaticiDurumu.Tamam);
        await BildirimEkleAsync(fabrika, "Eczaneye uğra", 5, kaynak: "hatirlatici", hedef: acik.Id.ToString());
        await BildirimEkleAsync(fabrika, "Kapanmış", 6, kaynak: "hatirlatici", hedef: kapali.Id.ToString());
        await BildirimEkleAsync(fabrika, "Sormadan yaptı", 7);

        var ham = await HamAsync(tarayici, "/Bildirimler");

        // Buttons only for the open reminder; the closed one says so; other kinds have none.
        Assert.Single(Regex.Matches(ham, "handler=Yaptim"));
        Assert.Equal(2, Regex.Matches(ham, "handler=Ertele").Count);
        Assert.Contains("Tamam", Metin(ham));
        Assert.Contains($"href=\"/Hatirlaticilar/Duzenle/{acik.Id}\"", ham);
    }

    [Fact]
    public async Task Bildirimler_Ertele_SnoozesTheReminder_AndABadDurationIsSaid()
    {
        var (fabrika, tarayici) = await HazirlaAsync();
        BugunPlani([]);
        var h = await HatirlaticiEkleAsync("Eczaneye uğra", BugunGunu, new TimeOnly(16, 30));
        var b = await BildirimEkleAsync(fabrika, "Eczaneye uğra", 5, kaynak: "hatirlatici", hedef: h.Id.ToString());

        var kotu = await SonrakiAsync(tarayici, await PostAsync(tarayici, $"/Bildirimler?id={b.Id}", "Ertele", new() { ["sure"] = "ikigun" }));
        Assert.Contains("Süre 1s ya da yarin olmalı", kotu);
        Assert.Null((await HatirlaticiOkuAsync(h.Id)).ErteleAn);
        Assert.Null((await BildirimOkuAsync(b.Id)).OkunmaAni);

        var iyi = await SonrakiAsync(tarayici, await PostAsync(tarayici, $"/Bildirimler?id={b.Id}", "Ertele", new() { ["sure"] = "1s" }));
        Assert.Contains("Ertelendi", iyi);
        Assert.NotNull((await HatirlaticiOkuAsync(h.Id)).ErteleAn);
        Assert.NotNull((await BildirimOkuAsync(b.Id)).OkunmaAni);
    }

    [Fact]
    public async Task Bildirimler_AGuessedNotificationOrReminderId_ChangesNothing()
    {
        var (fabrika, tarayici) = await HazirlaAsync();
        BugunPlani([]);
        var h = await HatirlaticiEkleAsync("Eczaneye uğra", BugunGunu, new TimeOnly(16, 30));
        // Somebody else's notification for the reminder, and one of the Sahip's that is not a reminder's.
        var baskasi = await BildirimEkleAsync(fabrika, "Başkasının", 5, kaynak: "hatirlatici", hedef: h.Id.ToString(), kullanici: Guid.NewGuid());
        var duz = await BildirimEkleAsync(fabrika, "Sormadan yaptı", 4, hedef: h.Id.ToString());

        var biri = await SonrakiAsync(tarayici, await PostAsync(tarayici, $"/Bildirimler?id={baskasi.Id}", "Yaptim", new()));
        var digeri = await SonrakiAsync(tarayici, await PostAsync(tarayici, $"/Bildirimler?id={duz.Id}", "Ertele", new() { ["sure"] = "1s" }));
        await SonrakiAsync(tarayici, await PostAsync(tarayici, $"/Bildirimler?id={baskasi.Id}", "Okundu", new()));

        Assert.Contains("hatırlatıcısı artık yok", biri);
        Assert.Contains("hatırlatıcısı artık yok", digeri);
        var okunan = await HatirlaticiOkuAsync(h.Id);
        Assert.Equal((HatirlaticiDurumu.Acik, null), (okunan.Durum, okunan.ErteleAn));
        Assert.Null((await BildirimOkuAsync(baskasi.Id)).OkunmaAni);
    }

    [Fact]
    public async Task Bildirimler_APostWithAForeignReturnAddress_GoesBackToThePageItself()
    {
        var (fabrika, tarayici) = await HazirlaAsync();
        BugunPlani([]);
        var b = await BildirimEkleAsync(fabrika, "Bir", 3);

        var yerel = await PostAsync(tarayici, $"/Bildirimler?id={b.Id}", "Okundu", new() { ["donus"] = "/Takvim" });
        var yabanci = await PostAsync(tarayici, $"/Bildirimler?id={b.Id}", "Okundu", new() { ["donus"] = "https://kotu.example/x" });

        Assert.Equal("/Takvim", yerel.Headers.Location!.OriginalString);
        Assert.Equal("/Bildirimler", yabanci.Headers.Location!.OriginalString);
    }

    // W3: the habit strip, the primary button

    private async Task<Aliskanlik> AliskanlikEkleAsync(string ad, AliskanlikTuru tur, Olcu olcu, decimal? hedef = null, string? birim = null, bool kitap = false)
    {
        await using var db = YeniDb();
        var a = new Aliskanlik
        {
            Ad = ad, Tur = tur, Ikon = "book", Renk = "blue", Olcu = olcu, HedefYonu = HedefYonu.EnAz, GunlukHedef = hedef, Birim = birim,
            OgeEtiketi = tur == AliskanlikTuru.Raf ? "Kitap" : null, Siklik = Siklik.HerGun,
        };
        if (kitap)
            a.Ogeler.Add(new Oge { Ad = "Suç ve Ceza", Toplam = 600, Durum = OgeDurumu.Devam });
        db.Aliskanliklar.Add(a);
        await db.SaveChangesAsync(Ct);
        return a;
    }

    [Fact]
    public async Task TheHabitStrip_ShowsRingNameAndValue_AndEachKindHasItsOwnTap_AndTheBigCardsStayOnTheHabitsPage()
    {
        var (_, tarayici) = await HazirlaAsync();
        BugunPlani([]);
        var evet = await AliskanlikEkleAsync("Egzersiz", AliskanlikTuru.Sayac, Olcu.EvetHayir, 1);
        var sayi = await AliskanlikEkleAsync("Su", AliskanlikTuru.Sayac, Olcu.Sayili, 8, "bardak");
        var raf = await AliskanlikEkleAsync("Okuma", AliskanlikTuru.Raf, Olcu.Sayili, 20, "sayfa", kitap: true);
        var bosRaf = await AliskanlikEkleAsync("Boş raf", AliskanlikTuru.Raf, Olcu.Sayili, 20, "sayfa");

        var ham = await HamAsync(tarayici, "/");

        Assert.DoesNotContain("class=\"kd-habit ", ham);
        Assert.Contains("class=\"kd-habit ", await HamAsync(tarayici, "/Aliskanliklar"));
        // Ring, name and today's value on each; the ring carries the progress.
        var metin = Duz(ham[ham.IndexOf("class=\"kd-serit\"", StringComparison.Ordinal)..]);
        Assert.Contains("Egzersiz bekliyor", metin);
        Assert.Contains("Su 0 / 8", metin);
        Assert.Contains("Okuma 0 / 20", metin);
        Assert.Contains("style=\"--p:0\"", ham);
        // Yes/no: a tick form; counter: +1 step; shelf with a book: the reading log modal; shelf without one: the shelf page.
        Assert.Contains($"/Aliskanliklar?id={evet.Id}&amp;handler=Tik", ham);
        Assert.Contains($"/Aliskanliklar?id={sayi.Id}&amp;handler=Sayi", ham);
        Assert.Contains("name=\"delta\" value=\"1\"", ham);
        Assert.Contains($"data-bs-target=\"#okuma-{raf.Id}\"", ham);
        Assert.Contains($"id=\"okuma-{raf.Id}\"", ham);
        Assert.Contains($"href=\"/Aliskanliklar/Detay/{bosRaf.Id}\"", ham);
        Assert.DoesNotContain($"id=\"okuma-{bosRaf.Id}\"", ham);
        // Each tap is at least a button of its own size class (44px is checked in the browser); none of them is a bare icon.
        Assert.Equal(4, Regex.Matches(ham, "class=\"kd-serit-dugme\"").Count);
    }

    [Fact]
    public async Task TheHabitStrip_ItsScriptGetsTheOutcomeInsteadOfARedirect_ForATickAStepAndAReading()
    {
        var (_, tarayici) = await HazirlaAsync();
        BugunPlani([]);
        var evet = await AliskanlikEkleAsync("Egzersiz", AliskanlikTuru.Sayac, Olcu.EvetHayir, 1);
        var sayi = await AliskanlikEkleAsync("Su", AliskanlikTuru.Sayac, Olcu.Sayili, 8, "bardak");
        var raf = await AliskanlikEkleAsync("Okuma", AliskanlikTuru.Raf, Olcu.Sayili, 20, "sayfa", kitap: true);
        var kitap = raf.Ogeler[0].Id.ToString();

        var ham = await HamAsync(tarayici, "/");
        Assert.Contains("id=\"kd-bugun-aliskanlik\"", ham);
        Assert.Contains("/js/aliskanliklar.js", ham);
        Assert.Equal(3, Regex.Matches(ham, "<form[^>]*data-kd-yerinde").Count);

        tarayici.DefaultRequestHeaders.Add("X-Kd-Yerinde", "1");
        async Task<(bool Tamam, string? Mesaj)> GonderAsync(string yol, string islem, Dictionary<string, string> alanlar)
        {
            var yanit = await PostAsync(tarayici, yol, islem, new(alanlar) { ["donus"] = "bugun" });
            Assert.Equal(HttpStatusCode.OK, yanit.StatusCode);
            using var json = System.Text.Json.JsonDocument.Parse(await yanit.Content.ReadAsStringAsync(Ct));
            return (json.RootElement.GetProperty("tamam").GetBoolean(), json.RootElement.GetProperty("mesaj").GetString());
        }

        Assert.Equal((true, "İşaretlendi"), await GonderAsync($"/Aliskanliklar?id={evet.Id}", "Tik", []));
        Assert.True((await GonderAsync($"/Aliskanliklar?id={sayi.Id}", "Sayi", new() { ["delta"] = "1" })).Tamam);
        Assert.Equal((true, "Okuma kaydedildi"),
            await GonderAsync($"/Aliskanliklar/Detay/{raf.Id}", "Okuma", new() { ["ogeId"] = kitap, ["bitisKonum"] = "12" }));
        var hatali = await GonderAsync($"/Aliskanliklar/Detay/{raf.Id}", "Okuma", new() { ["ogeId"] = kitap });
        Assert.Equal((false, "Nereye kadar geldiğini yaz."), hatali);

        // The message was said by the script; the page does not say it again.
        var sonra = Duz(await HamAsync(tarayici, "/"));
        Assert.Contains("Su 1 / 8", sonra);
        Assert.Contains("Okuma 12 / 20", sonra);
        Assert.DoesNotContain("Okuma kaydedildi", sonra);
    }

    [Fact]
    public async Task TheHabitStrip_TheTapsWork_TheCounterGoesUpAndTheTickIsMade_BothBackOnBugun()
    {
        var (_, tarayici) = await HazirlaAsync();
        BugunPlani([]);
        var evet = await AliskanlikEkleAsync("Egzersiz", AliskanlikTuru.Sayac, Olcu.EvetHayir, 1);
        var sayi = await AliskanlikEkleAsync("Su", AliskanlikTuru.Sayac, Olcu.Sayili, 8, "bardak");

        var arti = await PostAsync(tarayici, $"/Aliskanliklar?id={sayi.Id}", "Sayi", new() { ["delta"] = "1", ["donus"] = "bugun" });
        var tik = await PostAsync(tarayici, $"/Aliskanliklar?id={evet.Id}", "Tik", new() { ["donus"] = "bugun" });

        Assert.Equal($"/#h-{sayi.Id}", arti.Headers.Location!.OriginalString);
        Assert.Equal($"/#h-{evet.Id}", tik.Headers.Location!.OriginalString);
        await using (var db = YeniDb())
        {
            Assert.Equal(1m, Assert.Single(await db.AliskanlikKayitlari.Where(k => k.AliskanlikId == sayi.Id).ToListAsync(Ct)).Miktar);
            Assert.True(await db.AliskanlikKayitlari.AnyAsync(k => k.AliskanlikId == evet.Id && k.Miktar > 0, Ct));
        }

        var metin = Duz(await HamAsync(tarayici, "/"));
        Assert.Contains("Su 1 / 8", metin);
        Assert.Contains("Egzersiz tamam", metin);
        // A done habit's ring is full and says so.
        Assert.Contains("is-tam", await HamAsync(tarayici, "/"));
    }
}
