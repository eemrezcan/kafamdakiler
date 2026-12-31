using System.Net;
using Kafamdakiler.Eylemler;
using Kafamdakiler.Yakalamalar;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.EntityFrameworkCore;

namespace Kafamdakiler.Tests;

// The capture screen (K-0047) without JavaScript: the box on top, the list under it, and the suggestions of a capture on its row.
public sealed class YakalaSayfasiTests(UygulamaFabrikasi uygulama) : OneriSayfaTestTabani(uygulama), IClassFixture<UygulamaFabrikasi>
{
    private const string Yol = "/Yakala";

    private static readonly byte[] Png = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 1, 2, 3, 4];

    // The box and "Düzenle" post files, so they are multipart.
    private async Task<HttpResponseMessage> FormAsync(
        string islem, string? metin, bool claude = true, byte[]? foto = null, Guid? id = null, bool fotografKaldir = false)
    {
        var form = new MultipartFormDataContent
        {
            { new StringContent(await TokenAsync()), "__RequestVerificationToken" },
            { new StringContent((id ?? Guid.CreateVersion7()).ToString()), "id" },
        };
        if (metin is not null)
            form.Add(new StringContent(metin), "metin");
        // An unchecked box sends nothing.
        if (claude)
            form.Add(new StringContent("true"), "claudeBaksin");
        if (fotografKaldir)
            form.Add(new StringContent("true"), "fotografKaldir");
        if (foto is not null)
            form.Add(new ByteArrayContent(foto), "foto", "fis.png");
        return await Tarayici.PostAsync($"{Yol}?handler={islem}", form, Ct);
    }

    private async Task<List<Yakalama>> YakalamalarAsync()
    {
        await using var db = YeniDb();
        return await db.Yakalamalar.AsNoTracking().OrderBy(y => y.CreatedAt).ToListAsync(Ct);
    }

    private async Task<int> DosyaSayisiAsync()
    {
        await using var db = YeniDb();
        return await db.Dosyalar.CountAsync(Ct);
    }

    [Fact]
    public async Task TheScreen_HasTheBoxFirst_WithTheCursorInIt_AndSaysWhenThereIsNothing()
    {
        await HazirlaAsync();

        var sayfa = Ana(await SayfaAsync(Yol));

        Assert.Matches("<textarea[^>]*name=\"metin\"[^>]*autofocus", sayfa);
        Assert.Matches("<input[^>]*name=\"claudeBaksin\"[^>]*checked", sayfa);
        Assert.Contains("type=\"file\"", sayfa);
        Assert.True(sayfa.IndexOf("data-kd-kutu", StringComparison.Ordinal) < sayfa.IndexOf("data-kd-liste", StringComparison.Ordinal));
        Assert.Contains("Burada bekleyen yakalama yok.", Duz(sayfa));
        Assert.DoesNotContain("data-kd-okunuyor", sayfa);
        Assert.DoesNotContain("İşlenenler", Duz(sayfa));
    }

    [Fact]
    public async Task Save_PutsItAtTheTop_AndSaysWhetherClaudeGetsIt()
    {
        await HazirlaAsync();
        await YakalamaEkleAsync("eski yakalama", dakikaOnce: 60);

        var (adres, sonra) = await IzleAsync(await FormAsync("Kaydet", "süt al\r\nekmek al"));
        Assert.Equal(Yol, adres);
        var (_, kapali) = await IzleAsync(await FormAsync("Kaydet", "bu bende kalsın", claude: false));

        Assert.Contains("Claude okuyor", Duz(Ana(sonra)));
        Assert.Contains("data-kd-kaydedildi", sonra);
        // Only right after a save: otherwise the script would drop the draft of a session that ran out.
        Assert.DoesNotContain("data-kd-kaydedildi", await SayfaAsync(Yol));
        var metin = Duz(Ana(kapali));
        Assert.True(metin.IndexOf("bu bende kalsın", StringComparison.Ordinal) < metin.IndexOf("süt al", StringComparison.Ordinal));
        Assert.True(metin.IndexOf("süt al", StringComparison.Ordinal) < metin.IndexOf("eski yakalama", StringComparison.Ordinal));
        Assert.Contains("Claude'a gitmedi", metin);

        var hepsi = await YakalamalarAsync();
        var sut = hepsi.Single(y => y.Metin == "süt al\nekmek al");
        Assert.True(sut.ClaudeBaksin);
        Assert.Equal(YakalamaOkumasi.Bekliyor, sut.Okuma);
        var bende = hepsi.Single(y => y.Metin == "bu bende kalsın");
        Assert.False(bende.ClaudeBaksin);
        Assert.Equal(YakalamaOkumasi.Kapali, bende.Okuma);
    }

    [Fact]
    public async Task ARefusedSave_SaysWhy_AndKeepsWhatWasTyped()
    {
        await HazirlaAsync();

        var bos = await FormAsync("Kaydet", "   ");
        Assert.Equal(HttpStatusCode.OK, bos.StatusCode);
        Assert.Contains("Metin ya da fotoğraftan en az biri dolu olmalı.", await WebOturumu.MetinAsync(bos, Ct));

        var uzun = await FormAsync("Kaydet", new string('a', 5001), claude: false);
        var uzunSayfa = await WebOturumu.MetinAsync(uzun, Ct);
        Assert.Contains("Metin en çok 5000 karakter olabilir.", uzunSayfa);
        Assert.Contains(new string('a', 5001), uzunSayfa);
        Assert.DoesNotMatch("<input[^>]*name=\"claudeBaksin\"[^>]*checked", uzunSayfa);

        var bozuk = await FormAsync("Kaydet", "faturayı öde", foto: [1, 2, 3, 4, 5]);
        var bozukSayfa = await WebOturumu.MetinAsync(bozuk, Ct);
        Assert.Contains("Yalnız jpg, png ve webp kabul edilir.", bozukSayfa);
        Assert.Contains("faturayı öde</textarea>", bozukSayfa);

        Assert.Empty(await YakalamalarAsync());
        Assert.Equal(0, await DosyaSayisiAsync());

        // 5000 characters as the box counts them: a line break is one, although the form sends two.
        await IzleAsync(await FormAsync("Kaydet", string.Join("\r\n", Enumerable.Repeat(new string('b', 99), 50)) + "b"));
        Assert.Equal(5000, Assert.Single(await YakalamalarAsync()).Metin!.Length);
    }

    [Fact]
    public async Task TheSameBoxSentTwice_IsOneCapture()
    {
        await HazirlaAsync();
        var id = Guid.CreateVersion7();

        await IzleAsync(await FormAsync("Kaydet", "bir kere", id: id));
        await IzleAsync(await FormAsync("Kaydet", "bir kere", id: id));

        Assert.Equal(id, Assert.Single(await YakalamalarAsync()).Id);
    }

    [Fact]
    public async Task APhoto_ShowsSmallAndBig_AndCanBeTakenOff()
    {
        await HazirlaAsync();

        var (_, sayfa) = await IzleAsync(await FormAsync("Kaydet", null, foto: Png));
        var y = Assert.Single(await YakalamalarAsync());
        var adres = $"/api/dosyalar/{y.FotografId}";

        Assert.Contains($"<img src=\"{adres}\"", sayfa);
        Assert.Contains($"popovertarget=\"foto-{y.Id:N}\"", sayfa);
        Assert.Equal("image/png", (await Tarayici.GetAsync(adres, Ct)).Content.Headers.ContentType!.MediaType);

        // Text added, photo taken off: the file goes too.
        await IzleAsync(await FormAsync("Duzenle", "fiş atıldı", id: y.Id, fotografKaldir: true));
        Assert.Null((await SatirAsync(y.Id)).FotografId);
        Assert.Equal(0, await DosyaSayisiAsync());
    }

    [Fact]
    public async Task WhatIsInACapture_IsText_AndALongOneIsFolded()
    {
        await HazirlaAsync();
        await YakalamaEkleAsync("<script>alert(1)</script> <b>kalın</b>");
        await YakalamaEkleAsync(new string('u', 4000));

        var sayfa = Ana(await SayfaAsync(Yol));

        Assert.Contains("&lt;script&gt;", sayfa);
        Assert.DoesNotContain("<script>alert", sayfa);
        Assert.DoesNotContain("<b>", sayfa);
        Assert.Single(System.Text.RegularExpressions.Regex.Matches(sayfa, "class=\"kd-uzun\""));
        Assert.Contains("Tümünü gör", Duz(sayfa));
    }

    [Fact]
    public async Task Edit_KeepsTheSwitchAsSent_AndARefusedOneStaysOpenWithWhatWasTyped()
    {
        await HazirlaAsync();
        var y = await YakalamaEkleAsync("ilk hali");
        var oneri = await OneriEkleAsync("eskiden çıkan", yakalama: y.Id);

        var red = await FormAsync("Duzenle", "  ", claude: false, id: y.Id);
        Assert.Equal(HttpStatusCode.OK, red.StatusCode);
        var redSayfa = await WebOturumu.MetinAsync(red, Ct);
        Assert.Contains("Metin ya da fotoğraftan en az biri dolu olmalı.", redSayfa);
        Assert.Matches("<details class=\"kd-duzenle\" open", redSayfa);
        Assert.Equal("ilk hali", (await SatirAsync(y.Id)).Metin);

        var (adres, _) = await IzleAsync(await FormAsync("Duzenle", "yeni hali", claude: false, id: y.Id));
        Assert.Equal($"/Yakala?ac={y.Id}#y-{y.Id:N}", adres);
        var sonra = await SatirAsync(y.Id);
        Assert.Equal(("yeni hali", false, YakalamaOkumasi.Kapali), (sonra.Metin!, sonra.ClaudeBaksin, sonra.Okuma));
        // What was suggested from the old text went with it.
        await using var db = YeniDb();
        Assert.False(await db.Eylemler.AnyAsync(e => e.Id == oneri, Ct));
    }

    [Fact]
    public async Task Delete_AsksFirst_AndTakesTheWaitingSuggestionsWithIt()
    {
        await HazirlaAsync();
        var y = await YakalamaEkleAsync("silinecek");
        var oneri = await OneriEkleAsync("silinecek öneri", yakalama: y.Id);

        var sayfa = await SayfaAsync(Yol);
        Assert.Contains($"popovertarget=\"sil-{y.Id:N}\"", sayfa);
        Assert.Contains($"id=\"sil-{y.Id:N}\" popover", sayfa);

        var (_, sonra) = await IzleAsync(await PostAsync(Yol, "Sil", new() { ["id"] = y.Id.ToString() }));
        Assert.DoesNotContain("silinecek", Duz(Ana(sonra)));
        Assert.Empty(await YakalamalarAsync());
        await using var db = YeniDb();
        Assert.False(await db.Eylemler.AnyAsync(e => e.Id == oneri, Ct));
        // Pressed again in another tab: nothing to say.
        await IzleAsync(await PostAsync(Yol, "Sil", new() { ["id"] = y.Id.ToString() }));
    }

    [Fact]
    public async Task AnUnreadableOne_CanBeTriedAgain()
    {
        await HazirlaAsync();
        var y = await YakalamaEkleAsync("okunamayan", YakalamaOkumasi.Okunamadi);

        var sayfa = Ana(await SayfaAsync(Yol));
        Assert.Contains("Okunamadı", Duz(sayfa));
        Assert.Contains("handler=YenidenOku", sayfa);

        var (_, sonra) = await IzleAsync(await PostAsync(Yol, "YenidenOku", new() { ["id"] = y.Id.ToString() }));
        Assert.Contains("Claude okuyor", Duz(Ana(sonra)));
        Assert.Equal(YakalamaOkumasi.Bekliyor, (await SatirAsync(y.Id)).Okuma);
    }

    [Fact]
    public async Task Kur_OnTheRow_MovesTheCaptureToIslenenler_AndItComesBack()
    {
        await HazirlaAsync();
        var y = await YakalamaEkleAsync("yarın ara ve yaz");
        var ara = await OneriEkleAsync("ara", yakalama: y.Id);
        var yaz = await OneriEkleAsync("yaz", yakalama: y.Id);
        var sayfa = Ana(await SayfaAsync(Yol));
        Assert.Contains("2 öneri", Duz(sayfa));
        Assert.DoesNotMatch("<details class=\"kd-oneri-ac\"[^>]* open", sayfa);

        // Yoksay one, then Kur the other: the row opens where the decision was made.
        var (adres, sonra) = await IzleAsync(await PostAsync(Yol, "Yoksay", new() { ["oneri"] = yaz.ToString(), ["ac"] = y.Id.ToString() }));
        Assert.Equal($"/Yakala?ac={y.Id}#y-{y.Id:N}", adres);
        Assert.Matches("<details class=\"kd-oneri-ac\"[^>]* open", Ana(sonra));
        Assert.Contains("1 öneri", Duz(Ana(sonra)));

        var (_, kuruldu) = await IzleAsync(await PostAsync(Yol, "Kur", new() { ["oneri"] = ara.ToString(), ["ac"] = y.Id.ToString() }));
        Assert.Contains("Kuruldu: ara", Duz(Ana(kuruldu)));
        Assert.Contains("handler=GeriAl", kuruldu);
        Assert.Contains("İşlenenler (1)", Duz(Ana(kuruldu)));
        Assert.Equal(YakalamaDurumu.Islendi, (await SatirAsync(y.Id)).Durum);
        await using (var db = YeniDb())
            Assert.Equal("ara", (await db.Hatirlaticilar.SingleAsync(Ct)).Baslik);

        // "Geri koy" brings the capture back and keeps what was set up; "Geri al" then takes that back.
        var (_, geriKondu) = await IzleAsync(await PostAsync(Yol, "GeriKoy", new() { ["id"] = y.Id.ToString() }));
        Assert.DoesNotContain("İşlenenler", Duz(Ana(geriKondu)));
        Assert.Contains("yarın ara ve yaz", Duz(Ana(geriKondu)));
        await IzleAsync(await PostAsync(Yol, "GeriAl", new() { ["oneri"] = ara.ToString() }));
        Assert.Equal(EylemDurumu.GeriAlindi, (await EylemAsync(ara)).Durum);
    }

    [Fact]
    public async Task ASuggestionThatFailed_KeepsItsRow_WithTheReason()
    {
        await HazirlaAsync();
        var y = await YakalamaEkleAsync("görev aç");
        var id = await OneriEkleAsync("Hatırlatıcı: fidan al (2026-11-08 10:00)", Hatirlatici("fidan al"), y.Id);
        await KurulamadiYapAsync(id);

        var metin = Duz(Ana(await SayfaAsync(Yol)));

        Assert.Contains("Kurulamadı: Hatırlatıcı: fidan al (8 Kas 2026 10:00) Beyin cevap vermedi.", metin);
        Assert.Contains("Metni düzenlersen yeniden okunur.", metin);
    }

    [Fact]
    public async Task ACorrectedSuggestionThatFailed_ShowsTheCorrection_NotTheFirstSuggestion()
    {
        await HazirlaAsync();
        var y = await YakalamaEkleAsync("pazar ara");
        // The summary is the first suggestion's; the payload is what the person corrected before it failed.
        var id = await OneriEkleAsync("Hatırlatıcı: ara (2026-11-08 10:00)", Hatirlatici("ara", "2026-11-12"), y.Id);
        await KurulamadiYapAsync(id);

        var metin = Duz(Ana(await SayfaAsync(Yol)));

        Assert.Contains("Kurulamadı: ara (12 Kas 2026 10:00)", metin);
        Assert.DoesNotContain("8 Kas 2026", metin);
    }

    [Fact]
    public async Task ASuggestionThatFailed_CanBeTriedAgain_AndTheCaptureIsThenDone()
    {
        await HazirlaAsync();
        var y = await YakalamaEkleAsync("cuma ara");
        var id = await OneriEkleAsync("Cuma ara", yakalama: y.Id);
        await KurulamadiYapAsync(id);
        Assert.Contains("Yeniden dene Yoksay", Duz(Ana(await SayfaAsync(Yol))));

        var (_, sonra) = await IzleAsync(await PostAsync(Yol, "Kur", new() { ["oneri"] = id.ToString(), ["ac"] = y.Id.ToString() }));

        Assert.Contains("Kuruldu: Cuma ara", Duz(Ana(sonra)));
        Assert.DoesNotContain("Kurulamadı", Duz(Ana(sonra)));
        var e = await EylemAsync(id);
        Assert.Equal((EylemDurumu.Uygulandi, (string?)null), (e.Durum, e.HataMesaji));
        Assert.Equal(YakalamaDurumu.Islendi, (await SatirAsync(y.Id)).Durum);
    }

    [Fact]
    public async Task EditingTheCapture_ClosesTheOneThatFailed()
    {
        await HazirlaAsync();
        var y = await YakalamaEkleAsync("cuma ara");
        var id = await OneriEkleAsync("Cuma ara", yakalama: y.Id);
        await KurulamadiYapAsync(id);

        await IzleAsync(await PostAsync(Yol, "Duzenle", new() { ["id"] = y.Id.ToString(), ["metin"] = "cumartesi ara", ["claudeBaksin"] = "true" }));

        Assert.DoesNotContain("Kurulamadı", Duz(Ana(await SayfaAsync(Yol))));
        Assert.DoesNotContain("Kurulamadı", Duz(Ana(await SayfaAsync("/Bildirimler"))));
        Assert.Equal(EylemDurumu.Reddedildi, (await EylemAsync(id)).Durum);
    }

    [Fact]
    public async Task ASuggestionOfAHiddenProject_ShowsNowhereOnTheScreen()
    {
        await HazirlaAsync();
        var y = await YakalamaEkleAsync("bahçe için bir iş");
        await OneriEkleAsync("Gizli Bahçe fidanı", yakalama: y.Id);
        await OneriEkleAsync("Açık iş", yakalama: y.Id);
        await GizleAsync("Gizli Bahçe");

        var sayfa = await SayfaAsync(Yol);

        Assert.DoesNotContain("fidan", Duz(sayfa));
        Assert.Contains("1 öneri", Duz(Ana(sayfa)));
        Assert.Contains("aria-label=\"Bildirimler, 1 &#xF6;neri\"", sayfa);
    }

    [Fact]
    public async Task TheListAlone_IsWhatTheRefreshGets_AndNothingIsMarkedOnceAllIsRead()
    {
        await HazirlaAsync();
        var y = await YakalamaEkleAsync("okunuyor", YakalamaOkumasi.Bekliyor);

        var parca = await SayfaAsync(Yol + "?handler=Liste");

        Assert.Contains("data-kd-okunuyor", parca);
        Assert.DoesNotContain("<html", parca);
        Assert.DoesNotContain("data-kd-kutu", parca);
        await using (var db = YeniDb())
            await db.Yakalamalar.Where(x => x.Id == y.Id).ExecuteUpdateAsync(s => s.SetProperty(x => x.Okuma, YakalamaOkumasi.Okundu), Ct);
        Assert.DoesNotContain("data-kd-okunuyor", await SayfaAsync(Yol + "?handler=Liste"));
    }

    [Fact]
    public async Task SignedOut_NothingIsReadOrWritten_AndSigningInComesBackToTheScreen()
    {
        await HazirlaAsync();
        var disarda = Fabrikam.CreateClient(new WebApplicationFactoryClientOptions { AllowAutoRedirect = false });

        var sayfa = await disarda.GetAsync(Yol + "?handler=Liste", Ct);
        Assert.Equal(HttpStatusCode.Redirect, sayfa.StatusCode);
        Assert.Contains("/Hesap/Giris", sayfa.Headers.Location!.OriginalString);
        var kayit = await disarda.PostAsync(Yol + "?handler=Kaydet", new FormUrlEncodedContent(new Dictionary<string, string> { ["metin"] = "x" }), Ct);
        Assert.Equal(HttpStatusCode.Redirect, kayit.StatusCode);
        Assert.Empty(await YakalamalarAsync());

        // Where the sign-in sends a save that found the session gone: the screen with its list.
        await YakalamaEkleAsync("duran kayıt");
        Assert.Contains("duran kayıt", Duz(Ana(await SayfaAsync(Yol + "?handler=Kaydet"))));
    }
}
