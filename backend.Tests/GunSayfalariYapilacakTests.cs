using System.Net;
using System.Net.Http.Json;
using System.Text.Json;
using System.Text.RegularExpressions;
using Kafamdakiler.Data;
using Kafamdakiler.Hatirlaticilar;
using Kafamdakiler.Yapilacaklar;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.EntityFrameworkCore;
using Kafamdakiler.Takvim;

namespace Kafamdakiler.Tests;

// Bugün and Takvim on the app's own to-dos (K-0040): the page opens, the form checks what it is given, a to-do is done, carried over, edited,
// deleted, ordered and moved on the hour-by-hour view, and the priority decides the order. The same helpers and clock as GunSayfalariTests.
public sealed partial class GunSayfalariTests
{
    private async Task<Yapilacak> OncelikliAsync(string baslik, Oncelik oncelik, int sira = 0, TimeOnly? saat = null, int? tahmin = null, DateOnly? gun = null)
    {
        var y = new Yapilacak { Baslik = baslik, Gun = gun ?? BugunGunu, Oncelik = oncelik, Sira = sira, Saat = saat, TahminDk = tahmin, TahminKimden = tahmin is null ? null : TahminKimden.Kisi };
        await using var db = YeniDb();
        db.Yapilacaklar.Add(y);
        await db.SaveChangesAsync(Ct);
        return y;
    }

    // What the drag sends: a JSON body with the antiforgery token in the header (the token is on any page that has a form).
    private async Task<(HttpStatusCode Durum, JsonElement Govde)> JsonPostAsync(HttpClient tarayici, string sayfa, string adres, object govde)
    {
        var token = TokenDeseni().Match(await tarayici.GetStringAsync(sayfa, Ct)).Groups[1].Value;
        Assert.NotEmpty(token);
        using var istek = new HttpRequestMessage(HttpMethod.Post, adres) { Content = JsonContent.Create(govde) };
        istek.Headers.Add("RequestVerificationToken", token);
        var yanit = await tarayici.SendAsync(istek, Ct);
        var metin = await yanit.Content.ReadAsStringAsync(Ct);
        return (yanit.StatusCode, metin.StartsWith('{') ? JsonDocument.Parse(metin).RootElement : default);
    }

    // Where a title first stands on the page, as the person reads it (the markup encodes the letters).
    // The opening tag of a row (its classes come before the id).
    private static string SatirEtiketi(string ham, string kimlik)
    {
        var yer = ham.IndexOf($"data-kd-oge=\"{kimlik}\"", StringComparison.Ordinal);
        Assert.True(yer >= 0, $"row {kimlik} is not on the page");
        var bas = ham.LastIndexOf("<article", yer, StringComparison.Ordinal);
        return ham[bas..(ham.IndexOf('>', yer) + 1)];
    }

    private static int Yeri(string ham, string baslik) => Metin(ham).IndexOf(baslik, StringComparison.Ordinal);

    [Fact]
    public async Task Bugun_Opens_WithTheSummaryCard_TheDaysWeight_AndTheNewItemFormsFields()
    {
        var (_, tarayici) = await HazirlaAsync();
        await YapilacakEkleAsync("Rapor yaz", tahmin: 45);

        var ham = await HamAsync(tarayici, "/");
        var metin = Duz(ham);

        Assert.Contains("Günün özeti", metin);
        Assert.DoesNotContain("Asistanın özeti", metin);
        Assert.DoesNotContain("plan okunamadı", metin);
        Assert.Contains("Rapor yaz", metin);
        // 45 dk of 360 dk: little work, said in one word, and the way to tomorrow is offered.
        Assert.Contains("Bugün az iş var, 5 sa 15 dk boşluk.", metin);
        Assert.Contains("Yarına bak", metin);
        Assert.Contains("45 dk / 6 sa", metin);
        Assert.Contains("Yapılacaklar · 1", metin);
        Assert.Contains("gun=2026-11-10", ham);
        // Today has no day navigator: another day is reached from Takvim.
        Assert.DoesNotContain("aria-label=\"Gün gezinmesi\"", ham);
        Assert.Contains("aria-label=\"Gün gezinmesi\"", await HamAsync(tarayici, "/2026-11-12"));
        // The form: the four quick durations, the priority, the brain's open tasks to tie to, the reminder.
        foreach (var sure in new[] { "15 dk", "30 dk", "1 sa", "2 sa" })
            Assert.Contains(sure, metin);
        Assert.Contains("aria-label=\"Yeni yapılacak\"", ham);
        Assert.Contains("name=\"yeni.Gun\"", ham);
        Assert.Contains("name=\"yeni.Oncelik\"", ham);
        Assert.Contains("name=\"yeni.GorevKimligi\"", ham);
        Assert.Contains("value=\"uye-girisi\"", ham);
        // A task to tie to is named with its project's title, not its id.
        Assert.Contains("Üye girişi · Kitap Kulübü", metin);
        Assert.Contains("name=\"h.Var\"", ham);
        // The drag libraries are the vendored ones, not a CDN.
        Assert.Contains("/lib/fullcalendar-6.1.22/index.global.min.js", ham);
        Assert.Contains("/lib/sortablejs-1.15.7/Sortable.min.js", ham);
        Assert.DoesNotContain("cdn", ham, StringComparison.OrdinalIgnoreCase);
    }

    [Fact]
    public async Task Bugun_TheWeightWord_FollowsTheCapacity_AndAFullDayOffersToCarrySomeOver()
    {
        var (_, tarayici) = await HazirlaAsync(kapasiteSaat: "2");
        await YapilacakEkleAsync("Az önemli", tahmin: 90);
        await YapilacakEkleAsync("Önemli", tahmin: 60);

        var metin = Duz(await HamAsync(tarayici, "/"));

        // 150 dk against 120 dk: 30 fazla.
        Assert.Contains("30 dk fazla.", metin);
        Assert.Contains("Bir kısmını devret", metin);
        // One action: an overfull day offers only to carry some over.
        Assert.DoesNotContain("Yarına bak", metin);

        await using (var db = YeniDb())
            await db.Yapilacaklar.ExecuteDeleteAsync(Ct);
        await YapilacakEkleAsync("Tek iş", tahmin: 100);
        var sigan = Duz(await HamAsync(tarayici, "/"));
        Assert.Contains("Sığıyor. 20 dk boşluk kaldı.", sigan);
        Assert.DoesNotContain("Yarına bak", sigan);
    }

    [Fact]
    public async Task Bugun_TheNewItemForm_AddsWithTheEstimateThePriorityAndTheTaskItIsTiedTo()
    {
        var (_, tarayici) = await HazirlaAsync();

        var sonraki = await SonrakiAsync(tarayici, await PostAsync(tarayici, "/", "Ekle", new()
        {
            ["yeni.Baslik"] = "  Rapor yaz ", ["yeni.Saat"] = "14:30", ["yeni.TahminDk"] = "45", ["yeni.Oncelik"] = "yuksek", ["yeni.GorevKimligi"] = "uye-girisi",
        }));

        Assert.Contains("Eklendi", sonraki);
        await using var db = YeniDb();
        var y = await db.Yapilacaklar.SingleAsync(Ct);
        Assert.Equal("Rapor yaz", y.Baslik);
        Assert.Equal(new TimeOnly(14, 30), y.Saat);
        Assert.Equal(45, y.TahminDk);
        Assert.Equal(TahminKimden.Kisi, y.TahminKimden);
        Assert.Equal(Oncelik.Yuksek, y.Oncelik);
        Assert.Equal("uye-girisi", y.GorevKimligi);
        Assert.Equal(BugunGunu, y.Gun);
    }

    [Fact]
    public async Task Bugun_TheNewItemForm_WithoutAPriority_TakesTheTasksOwn_AndWithoutATaskIsNormal()
    {
        var (_, tarayici) = await HazirlaAsync();
        Beyin.Cikti("gorev liste", """{"gorevler": [{"kimlik": "uye-girisi", "baslik": "Üye girişi", "durum": "aktif", "proje": "kitap-kulubu", "yol": "projects/kitap-kulubu/gorevler/uye-girisi.md", "gizli": false, "bitis": "2026-11-12", "oncelik": "yuksek"}]}""");

        await SonrakiAsync(tarayici, await PostAsync(tarayici, "/", "Ekle", new() { ["yeni.Baslik"] = "Bağlı iş", ["yeni.Oncelik"] = "", ["yeni.GorevKimligi"] = "uye-girisi" }));
        await SonrakiAsync(tarayici, await PostAsync(tarayici, "/", "Ekle", new() { ["yeni.Baslik"] = "Bağsız iş", ["yeni.Oncelik"] = "" }));

        await using var db = YeniDb();
        Assert.Equal(Oncelik.Yuksek, (await db.Yapilacaklar.SingleAsync(y => y.Baslik == "Bağlı iş", Ct)).Oncelik);
        Assert.Equal(Oncelik.Normal, (await db.Yapilacaklar.SingleAsync(y => y.Baslik == "Bağsız iş", Ct)).Oncelik);
    }

    [Theory]
    [InlineData("", "", "", "", "Başlık zorunlu")]
    [InlineData("   ", "", "", "", "Başlık zorunlu")]
    [InlineData("İş", "", "0", "", "Tahmin 1 ile 720")]
    [InlineData("İş", "", "900", "", "Tahmin 1 ile 720")]
    [InlineData("İş", "25:99", "", "", "Saat SS:DD")]
    [InlineData("İş", "", "", "acil", "Öncelik yüksek, normal ya da düşük")]
    public async Task Bugun_TheNewItemForm_SaysWhatIsWrong_AndWritesNothing(string baslik, string saat, string tahmin, string oncelik, string beklenen)
    {
        var (_, tarayici) = await HazirlaAsync();

        var sonraki = await SonrakiAsync(tarayici, await PostAsync(tarayici, "/", "Ekle", new()
        {
            ["yeni.Baslik"] = baslik, ["yeni.Saat"] = saat, ["yeni.TahminDk"] = tahmin, ["yeni.Oncelik"] = oncelik,
        }));

        Assert.Contains(beklenen, sonraki);
        Assert.Equal(0, YapilacakSayisi());
    }

    [Fact]
    public async Task Bugun_TheForms_CarryTheMarksTheBrowserAndTheScriptCheckWith()
    {
        var (_, tarayici) = await HazirlaAsync();
        await YapilacakEkleAsync("Rapor yaz", tahmin: 30);

        var ham = await HamAsync(tarayici, "/");

        // Without JavaScript the browser's own checks hold; gun.js says the same in Turkish.
        Assert.Matches(new Regex("name=\"yeni.Baslik\"[^>]*maxlength=\"200\"[^>]*required"), ham);
        Assert.Matches(new Regex("name=\"yeni.TahminDk\"[^>]*min=\"1\" max=\"720\""), ham);
        Assert.Contains("data-kd-hata", ham);
        Assert.Contains("/js/gun.js", ham);
    }

    [Fact]
    public async Task Bugun_Yaptim_OnAToDo_KeepsTheRealTime_AndUndoOpensItAgain()
    {
        var (_, tarayici) = await HazirlaAsync();
        var y = await YapilacakEkleAsync("Rapor yaz", tahmin: 30);

        var sonraki = await SonrakiAsync(tarayici, await PostAsync(tarayici, "/", "Yaptim", new() { ["kimlik"] = $"m:{y.Id}", ["geri"] = "false", ["sureDk"] = "25" }));

        var bitmis = await YapilacakOkuAsync(y.Id);
        Assert.Equal(YapilacakDurumu.Yapildi, bitmis.Durum);
        Assert.Equal(25, bitmis.GercekSureDk);
        Assert.Contains("Yapıldı", sonraki);

        var geri = await SonrakiAsync(tarayici, await PostAsync(tarayici, "/", "Yaptim", new() { ["kimlik"] = $"m:{y.Id}", ["geri"] = "true" }));
        Assert.Equal(YapilacakDurumu.Acik, (await YapilacakOkuAsync(y.Id)).Durum);
        Assert.Contains("Yeniden açıldı", geri);
    }

    [Fact]
    public async Task Bugun_Yaptim_WithANonsenseRealTime_IsRefused()
    {
        var (_, tarayici) = await HazirlaAsync();
        var y = await YapilacakEkleAsync("Rapor yaz", tahmin: 30);

        var sonraki = await SonrakiAsync(tarayici, await PostAsync(tarayici, "/", "Yaptim", new() { ["kimlik"] = $"m:{y.Id}", ["geri"] = "false", ["sureDk"] = "0" }));

        Assert.Contains("Gerçek süre 1 ile 1440", sonraki);
        Assert.Equal(YapilacakDurumu.Acik, (await YapilacakOkuAsync(y.Id)).Durum);
    }

    [Fact]
    public async Task Bugun_Devret_MovesTheToDoToTomorrow()
    {
        var (_, tarayici) = await HazirlaAsync();
        var y = await YapilacakEkleAsync("Rapor yaz", tahmin: 30);

        var sonraki = await SonrakiAsync(tarayici, await PostAsync(tarayici, "/", "Devret", new() { ["kimlik"] = $"m:{y.Id}" }));

        Assert.Equal(BugunGunu.AddDays(1), (await YapilacakOkuAsync(y.Id)).Gun);
        Assert.Contains("Ertesi güne devredildi", sonraki);
        Assert.DoesNotContain("Rapor yaz", Duz(await HamAsync(tarayici, "/")));
        Assert.Contains("Rapor yaz", Duz(await HamAsync(tarayici, "/" + BugunGunu.AddDays(1).ToString("yyyy-MM-dd"))));
    }

    [Fact]
    public async Task Bugun_Duzenle_ReplacesTheFieldsAsGiven_AndSilTakesTheToDoAway()
    {
        var (_, tarayici) = await HazirlaAsync();
        var y = await YapilacakEkleAsync("Rapor yaz", tahmin: 30, saat: new TimeOnly(9, 0));

        await SonrakiAsync(tarayici, await PostAsync(tarayici, "/", "Duzenle", new()
        {
            ["kimlik"] = $"m:{y.Id}", ["d.Baslik"] = "Raporu bitir", ["d.Saat"] = "", ["d.TahminDk"] = "50", ["d.Oncelik"] = "dusuk", ["d.SureDk"] = "", ["d.Proje"] = "",
        }));

        var degisen = await YapilacakOkuAsync(y.Id);
        Assert.Equal("Raporu bitir", degisen.Baslik);
        Assert.Null(degisen.Saat);
        Assert.Equal(50, degisen.TahminDk);
        Assert.Equal(Oncelik.Dusuk, degisen.Oncelik);

        var bos = await SonrakiAsync(tarayici, await PostAsync(tarayici, "/", "Duzenle", new() { ["kimlik"] = $"m:{y.Id}", ["d.Baslik"] = "  ", ["d.Oncelik"] = "normal" }));
        Assert.Contains("Başlık zorunlu", bos);
        Assert.Equal("Raporu bitir", (await YapilacakOkuAsync(y.Id)).Baslik);

        await SonrakiAsync(tarayici, await PostAsync(tarayici, "/", "Sil", new() { ["kimlik"] = $"m:{y.Id}" }));
        Assert.Equal(0, YapilacakSayisi());
    }

    [Fact]
    public async Task Bugun_TheForms_CanChooseTheDay_NewAndEdited()
    {
        var (_, tarayici) = await HazirlaAsync();

        await SonrakiAsync(tarayici, await PostAsync(tarayici, "/", "Ekle", new() { ["yeni.Baslik"] = "Perşembeye", ["yeni.Gun"] = "2026-11-12" }));
        await using var db = YeniDb();
        var y = await db.Yapilacaklar.SingleAsync(Ct);
        Assert.Equal(new DateOnly(2026, 11, 12), y.Gun);

        var tasi = await SonrakiAsync(tarayici, await PostAsync(tarayici, "/?tarih=2026-11-12", "Duzenle", new()
        {
            ["kimlik"] = $"m:{y.Id}", ["d.Baslik"] = "Cumaya", ["d.Gun"] = "2026-11-13",
        }));
        Assert.Contains("Kaydedildi", tasi);
        var tasinan = await YapilacakOkuAsync(y.Id);
        Assert.Equal(new DateOnly(2026, 11, 13), tasinan.Gun);
        Assert.Equal("Cumaya", tasinan.Baslik);

        // A day that is none leaves the to-do as it was.
        var bozuk = await SonrakiAsync(tarayici, await PostAsync(tarayici, "/?tarih=2026-11-13", "Duzenle", new()
        {
            ["kimlik"] = $"m:{y.Id}", ["d.Baslik"] = "Bozuk", ["d.Gun"] = "yarın",
        }));
        Assert.Contains("yyyy-MM-dd", bozuk);
        Assert.Equal("Cumaya", (await YapilacakOkuAsync(y.Id)).Baslik);
    }

    [Fact]
    public async Task Bugun_EveryRowOpensItsSheet_WithTheActionsItsKindHas()
    {
        var (_, tarayici) = await HazirlaAsync();
        var y = await YapilacakEkleAsync("Rapor yaz", tahmin: 60);
        var etkinlik = await EtkinlikEkleAsync("Dişçi", IstAn(2026, 11, 9, 13), IstAn(2026, 11, 9, 14));

        var ham = await HamAsync(tarayici, "/");

        var plan = Pencere(ham, $"m:{y.Id}");
        foreach (var eylem in new[] { "Hatırlatıcı", "Yarına devret", "Düzenle", "Gerçek süre", "Sil" })
            Assert.Contains(eylem, Duz(plan));
        Assert.DoesNotContain("Bugüne çek", Duz(plan));
        Assert.Contains("9 Kasım · tahmin 1 sa · öncelik normal", Duz(plan));
        Assert.Contains("handler=HatirlaticiKur", plan);
        Assert.Contains($"data-bs-target=\"#oge-m-{y.Id}\"", Satir(ham, $"m:{y.Id}"));
        var salt = Pencere(ham, $"e:{etkinlik.Id}");
        Assert.Contains("buradan yalnız görülür", Duz(salt));
        Assert.DoesNotContain("<form", salt);
        Assert.Contains("13:00–14:00", Metin(Satir(ham, $"e:{etkinlik.Id}")));
    }

    // The sheet of one row: from its own start to the next sheet, or to the + button.
    private static string Pencere(string ham, string kimlik)
    {
        var bas = ham.IndexOf($"data-kd-sayfa=\"{kimlik}\"", StringComparison.Ordinal);
        Assert.True(bas >= 0, $"the sheet of {kimlik} is not on the page");
        var sonraki = ham.IndexOf("data-kd-sayfa=\"", bas + 10, StringComparison.Ordinal);
        var son = sonraki >= 0 ? sonraki : ham.IndexOf("class=\"kd-fab\"", bas, StringComparison.Ordinal);
        return ham[bas..son];
    }

    [Fact]
    public async Task Bugun_BugunCek_TurnsALateTaskIntoAToDoOfTheDay_AndTheRowChangesKind()
    {
        var (_, tarayici) = await HazirlaAsync();
        Beyin.Cikti("gorev liste", """{"gorevler": [{"kimlik": "uye-girisi", "baslik": "Üye girişi", "durum": "aktif", "proje": "kitap-kulubu", "yol": "projects/kitap-kulubu/gorevler/uye-girisi.md", "gizli": false, "bitis": "2026-11-07", "oncelik": "yuksek"}]}""");

        var once = await HamAsync(tarayici, "/");
        Assert.Contains("data-kd-oge=\"g:uye-girisi\"", once);
        Assert.Contains("2 gün gecikti", Metin(once));
        Assert.Contains("Bugüne çek", Metin(once));
        Assert.Equal(0, YapilacakSayisi());

        await SonrakiAsync(tarayici, await PostAsync(tarayici, "/", "BugunCek", new() { ["gorev"] = "uye-girisi" }));

        await using var db = YeniDb();
        var y = await db.Yapilacaklar.SingleAsync(Ct);
        Assert.Equal("uye-girisi", y.GorevKimligi);
        Assert.Equal(BugunGunu, y.Gun);
        Assert.Equal(Oncelik.Yuksek, y.Oncelik);
        var sonra = await HamAsync(tarayici, "/");
        Assert.Contains($"data-kd-oge=\"m:{y.Id}\"", sonra);
        Assert.DoesNotContain("data-kd-oge=\"g:uye-girisi\"", sonra);
    }

    [Fact]
    public async Task Bugun_WhatYesterdayLeft_CanBeTakenToday_OrLetGo()
    {
        var (_, tarayici) = await HazirlaAsync();
        var al = await YapilacakEkleAsync("Dünden al", DunGunu, tahmin: 20);
        var birak = await YapilacakEkleAsync("Dünden bırak", DunGunu, tahmin: 10);

        var ham = await HamAsync(tarayici, "/");
        Assert.Contains("Dünden kaldı: Dünden al · 20 dk", Duz(ham));
        Assert.Contains("Bugüne al", Duz(ham));

        await SonrakiAsync(tarayici, await PostAsync(tarayici, "/", "DundenAl", new() { ["madde"] = al.Id.ToString() }));
        await SonrakiAsync(tarayici, await PostAsync(tarayici, "/", "DundenBirak", new() { ["madde"] = birak.Id.ToString() }));

        Assert.Equal(BugunGunu, (await YapilacakOkuAsync(al.Id)).Gun);
        Assert.Equal(DunGunu, (await YapilacakOkuAsync(birak.Id)).Gun);
        var sonra = Duz(await HamAsync(tarayici, "/"));
        Assert.DoesNotContain("Dünden kaldı", sonra);
        Assert.Contains("Dünden al", sonra);
    }

    private static readonly DateOnly DunGunu = new(2026, 11, 8);

    [Fact]
    public async Task Bugun_Priority_ShowsTheHighOnesFirst_AndTheRowStripeIsThePriority()
    {
        var (_, tarayici) = await HazirlaAsync();
        var dusuk = await OncelikliAsync("Düşük iş", Oncelik.Dusuk, sira: 0);
        var normal = await OncelikliAsync("Normal iş", Oncelik.Normal, sira: 1);
        var yuksek = await OncelikliAsync("Yüksek iş", Oncelik.Yuksek, sira: 2);

        var ham = await HamAsync(tarayici, "/");

        Assert.True(Yeri(ham, "Yüksek iş") < Yeri(ham, "Normal iş"));
        Assert.True(Yeri(ham, "Normal iş") < Yeri(ham, "Düşük iş"));
        Assert.Contains("kd-oncelik-yuksek", SatirEtiketi(ham, $"m:{yuksek.Id}"));
        Assert.Contains("kd-oncelik-dusuk", SatirEtiketi(ham, $"m:{dusuk.Id}"));
        Assert.Contains("kd-oncelik-normal", SatirEtiketi(ham, $"m:{normal.Id}"));
        // The colour is not the only sign: the row says it to a screen reader.
        Assert.Contains("Öncelik: yüksek", Metin(Satir(ham, $"m:{yuksek.Id}")));
    }

    [Fact]
    public async Task Bugun_Sira_WritesTheDragOrder_AndAHigherPriorityStillShowsFirst()
    {
        var (_, tarayici) = await HazirlaAsync();
        var a = await OncelikliAsync("Birinci", Oncelik.Normal, sira: 0);
        var b = await OncelikliAsync("İkinci", Oncelik.Normal, sira: 1);
        var c = await OncelikliAsync("Üçüncü", Oncelik.Normal, sira: 2);
        var ust = await OncelikliAsync("Acil iş", Oncelik.Yuksek, sira: 3);

        var ham = await HamAsync(tarayici, "/");
        // The rows that can be dragged are marked; the sortable list says which day it is.
        Assert.Contains("data-kd-siralama=\"true\"", ham);
        Assert.Contains("data-kd-surukle=\"true\"", Satir(ham, $"m:{a.Id}"));

        var (durum, govde) = await JsonPostAsync(tarayici, "/", $"/?handler=Sira&tarih={BugunMetni}", new { kimlikler = new[] { $"m:{c.Id}", $"m:{b.Id}", $"m:{a.Id}", $"m:{ust.Id}" } });

        Assert.Equal(HttpStatusCode.OK, durum);
        Assert.True(govde.GetProperty("tamam").GetBoolean());
        Assert.Equal(0, (await YapilacakOkuAsync(c.Id)).Sira);
        Assert.Equal(2, (await YapilacakOkuAsync(a.Id)).Sira);
        var sonra = await HamAsync(tarayici, "/");
        Assert.True(Yeri(sonra, "Acil iş") < Yeri(sonra, "Üçüncü"));
        Assert.True(Yeri(sonra, "Üçüncü") < Yeri(sonra, "İkinci"));
        Assert.True(Yeri(sonra, "İkinci") < Yeri(sonra, "Birinci"));
    }

    [Fact]
    public async Task Bugun_Sira_RefusesAWrongBody_AndAForeignToken()
    {
        var (_, tarayici) = await HazirlaAsync();
        var a = await OncelikliAsync("Birinci", Oncelik.Normal);

        var (yanlis, govde) = await JsonPostAsync(tarayici, "/", $"/?handler=Sira&tarih={BugunMetni}", new { kimlikler = new[] { "x:1" } });
        Assert.Equal(HttpStatusCode.BadRequest, yanlis);
        Assert.False(govde.GetProperty("tamam").GetBoolean());

        var (yok, _) = await JsonPostAsync(tarayici, "/", $"/?handler=Sira&tarih={BugunMetni}", new { kimlikler = new[] { $"m:{Guid.NewGuid()}" } });
        Assert.Equal(HttpStatusCode.NotFound, yok);

        // No antiforgery header: the page answers 400 and nothing is written.
        var tokensiz = await tarayici.PostAsJsonAsync($"/?handler=Sira&tarih={BugunMetni}", new { kimlikler = new[] { $"m:{a.Id}" } }, Ct);
        Assert.Equal(HttpStatusCode.BadRequest, tokensiz.StatusCode);
    }

    [Fact]
    public async Task Bugun_Saat_MovesTheBlock_StretchesIt_AndGivesAnHourlessToDoItsHour()
    {
        var (_, tarayici) = await HazirlaAsync();
        var y = await OncelikliAsync("Rapor yaz", Oncelik.Yuksek, saat: new TimeOnly(10, 0), tahmin: 30);
        var saatsiz = await OncelikliAsync("Saatsiz iş", Oncelik.Normal);

        // Dragged to another hour: the hour changes, the estimate and the rest stay.
        var (tasi, _) = await JsonPostAsync(tarayici, "/", $"/?handler=Saat&tarih={BugunMetni}", new { kimlik = $"m:{y.Id}", saat = "14:15" });
        Assert.Equal(HttpStatusCode.OK, tasi);
        var tasinan = await YapilacakOkuAsync(y.Id);
        Assert.Equal(new TimeOnly(14, 15), tasinan.Saat);
        Assert.Equal(30, tasinan.TahminDk);
        Assert.Equal(Oncelik.Yuksek, tasinan.Oncelik);

        // The bottom edge pulled: the estimate (the person's) changes.
        var (uzat, _) = await JsonPostAsync(tarayici, "/", $"/?handler=Saat&tarih={BugunMetni}", new { kimlik = $"m:{y.Id}", saat = "14:15", tahminDk = 90 });
        Assert.Equal(HttpStatusCode.OK, uzat);
        var uzayan = await YapilacakOkuAsync(y.Id);
        Assert.Equal(90, uzayan.TahminDk);
        Assert.Equal(TahminKimden.Kisi, uzayan.TahminKimden);

        // An hourless to-do dropped on the grid takes the hour it lands on, and keeps having no estimate.
        var (birak, _) = await JsonPostAsync(tarayici, "/", $"/?handler=Saat&tarih={BugunMetni}", new { kimlik = $"m:{saatsiz.Id}", saat = "16:00" });
        Assert.Equal(HttpStatusCode.OK, birak);
        var alan = await YapilacakOkuAsync(saatsiz.Id);
        Assert.Equal(new TimeOnly(16, 0), alan.Saat);
        Assert.Null(alan.TahminDk);
    }

    [Fact]
    public async Task Bugun_Saat_RefusesWhatCannotMove()
    {
        var (_, tarayici) = await HazirlaAsync();
        var bitmis = await YapilacakEkleAsync("Bitmiş", tahmin: 30, durum: YapilacakDurumu.Yapildi);
        var acik = await YapilacakEkleAsync("Açık", tahmin: 30);
        var adres = $"/?handler=Saat&tarih={BugunMetni}";

        Assert.Equal(HttpStatusCode.Conflict, (await JsonPostAsync(tarayici, "/", adres, new { kimlik = $"m:{bitmis.Id}", saat = "10:00" })).Durum);
        Assert.Equal(HttpStatusCode.BadRequest, (await JsonPostAsync(tarayici, "/", adres, new { kimlik = $"m:{acik.Id}", saat = "25:99" })).Durum);
        Assert.Equal(HttpStatusCode.BadRequest, (await JsonPostAsync(tarayici, "/", adres, new { kimlik = $"m:{acik.Id}", tahminDk = 0 })).Durum);
        Assert.Equal(HttpStatusCode.BadRequest, (await JsonPostAsync(tarayici, "/", adres, new { kimlik = $"m:{acik.Id}" })).Durum);
        Assert.Equal(HttpStatusCode.BadRequest, (await JsonPostAsync(tarayici, "/", adres, new { kimlik = "g:uye-girisi", saat = "10:00" })).Durum);
        Assert.Equal(HttpStatusCode.NotFound, (await JsonPostAsync(tarayici, "/", adres, new { kimlik = $"m:{Guid.NewGuid()}", saat = "10:00" })).Durum);
        Assert.Null((await YapilacakOkuAsync(acik.Id)).Saat);
    }

    // The data the hour-by-hour view is drawn from: the timed to-dos as long as their estimates, events as long as they are (and fixed).
    private static JsonElement CizelgeVerisi(string ham)
    {
        var eslesme = Regex.Match(ham, "data-kd-fc-veri=\"([^\"]*)\"");
        Assert.True(eslesme.Success, "the hour-by-hour data is not on the page");
        return JsonDocument.Parse(WebUtility.HtmlDecode(eslesme.Groups[1].Value)).RootElement;
    }

    [Fact]
    public async Task Bugun_HourByHour_HasTheTimedToDosAsBlocks_TheEventsFixed_AndTheHourlessInTheTray()
    {
        var (_, tarayici) = await HazirlaAsync();
        var plan = await OncelikliAsync("Rapor yaz", Oncelik.Normal, saat: new TimeOnly(10, 0), tahmin: 90);
        var saatsiz = await OncelikliAsync("Saatsiz iş", Oncelik.Normal, tahmin: 20);
        await EtkinlikEkleAsync("Dişçi", IstAn(2026, 11, 9, 13), IstAn(2026, 11, 9, 14));

        var ham = await HamAsync(tarayici, "/");
        var olaylar = CizelgeVerisi(ham).GetProperty("olaylar").EnumerateArray().ToList();

        var blok = olaylar.Single(o => o.GetProperty("id").GetString() == $"m:{plan.Id}");
        Assert.Equal("2026-11-09T10:00:00", blok.GetProperty("start").GetString());
        Assert.Equal("2026-11-09T11:30:00", blok.GetProperty("end").GetString());
        Assert.True(blok.GetProperty("editable").GetBoolean());
        var etkinlik = olaylar.Single(o => o.GetProperty("title").GetString() == "Dişçi");
        Assert.Equal("2026-11-09T13:00:00", etkinlik.GetProperty("start").GetString());
        Assert.Equal("2026-11-09T14:00:00", etkinlik.GetProperty("end").GetString());
        Assert.False(etkinlik.GetProperty("editable").GetBoolean());
        // An hourless to-do is no block; it waits in the tray with its length.
        Assert.DoesNotContain(olaylar, o => o.GetProperty("id").GetString() == $"m:{saatsiz.Id}");
        Assert.Contains($"data-kd-cip=\"m:{saatsiz.Id}\"", ham);
        Assert.Contains("data-sure=\"20\"", ham);
        Assert.Contains("data-kd-yazilabilir=\"true\"", ham);
    }

    [Fact]
    public async Task Takvim_ShowsTheWeekOrTheMonth_WithTheDaysMarksAndTheOverfullDay()
    {
        var (_, tarayici) = await HazirlaAsync(kapasiteSaat: "2");
        await OncelikliAsync("Salı işi", Oncelik.Normal, tahmin: 150, gun: new DateOnly(2026, 11, 10));
        await YapilacakEkleAsync("Bugünkü iş", tahmin: 30);

        var hafta = await HamAsync(tarayici, "/Takvim?ay=2026-11&gun=2026-11-09&mod=hafta");
        var ay = await HamAsync(tarayici, "/Takvim?ay=2026-11&gun=2026-11-09");

        // Week: seven days, the week's own range in the heading, the days with what they hold and the one that does not fit.
        Assert.Equal(7, Regex.Matches(hafta, "class=\"kd-ay-gun[ \"]").Count);
        Assert.Contains("kd-hafta", hafta);
        Assert.Contains("9 – 15 Kasım", Metin(hafta));
        Assert.Contains("1 yapılacak", Metin(hafta));
        Assert.Contains("gün sığmıyor", Metin(hafta));
        // Month: whole weeks of November, the switch in the head, and the same day list, summary and hour-by-hour view under it.
        Assert.True(Regex.Matches(ay, "class=\"kd-ay-gun[ \"]").Count % 7 == 0);
        Assert.DoesNotContain("kd-ay kd-hafta", ay);
        foreach (var sayfa in new[] { hafta, ay })
        {
            Assert.Contains("Hafta", Duz(sayfa));
            // No summary card and no form in the page: the day's load sits by its heading, the + button adds.
            Assert.DoesNotContain("Günün özeti", Duz(sayfa));
            Assert.Contains("Pazartesi 9 Kasım", Duz(sayfa));
            Assert.Contains("30 dk / 2 sa", Duz(sayfa));
            Assert.Contains("data-kd-saatsaat", sayfa);
            Assert.Contains("Bugünkü iş", Duz(sayfa));
            Assert.Contains("aria-label=\"Yeni yapılacak\"", sayfa);
            Assert.Contains("Yaklaşan", Duz(sayfa));
        }

        // The navigator goes by the week in the week view and by the month in the month view.
        Assert.Contains("gun=2026-11-16&amp;mod=hafta", hafta);
        Assert.Contains("ay=2026-12&amp;gun=2026-12-01", ay);
    }

    [Fact]
    public async Task Takvim_AddsAToDoToTheChosenDay_AndComesBackToThatDay()
    {
        var (_, tarayici) = await HazirlaAsync();

        var token = TokenDeseni().Match(await tarayici.GetStringAsync("/Takvim?ay=2026-11&gun=2026-11-12", Ct)).Groups[1].Value;
        var gercek = await tarayici.PostAsync("/Takvim?handler=Ekle&tarih=2026-11-12", new FormUrlEncodedContent(new Dictionary<string, string>
        {
            ["yeni.Baslik"] = "Perşembe işi", ["yeni.TahminDk"] = "30", ["donus"] = "/Takvim?ay=2026-11&gun=2026-11-12", ["__RequestVerificationToken"] = token,
        }), Ct);

        Assert.Equal(HttpStatusCode.Redirect, gercek.StatusCode);
        Assert.Contains("gun=2026-11-12", gercek.Headers.Location!.OriginalString);
        await using var db = YeniDb();
        Assert.Equal(new DateOnly(2026, 11, 12), (await db.Yapilacaklar.Where(y => y.Baslik == "Perşembe işi").SingleAsync(Ct)).Gun);
    }

    [Fact]
    public async Task Takvim_WhenGoogleIsDisconnected_SaysSoPlainly_AndOffersToReconnect()
    {
        await GunTemizleAsync();
        var fabrika = Fabrika(Pazartesi, google: true, ek: b => b.UseSetting("Beyin:Komut", Beyin.Komut).UseSetting("Beyin:Vault", Beyin.Vault));
        var tarayici = await WebOturumu.GirisliAsync(fabrika, UygulamaFabrikasi.SahipEposta, Ct);

        var bagsiz = await HamAsync(tarayici, "/Takvim");
        Assert.Contains("Google Takvim bağlı değil", Metin(bagsiz));
        Assert.Contains("Google'a bağlan", Metin(bagsiz));

        await BaglaAsync(fabrika);
        var bagli = await HamAsync(tarayici, "/Takvim");
        Assert.DoesNotContain("kd-google-uyari", bagli);

        await using (var db = YeniDb())
            await db.GoogleBaglantilari.ExecuteUpdateAsync(s => s.SetProperty(b => b.Durum, GoogleBaglantiDurumu.YenidenBaglan), Ct);
        var koptu = await HamAsync(tarayici, "/Takvim");
        Assert.Contains("Google Takvim bağlantısı koptu", Metin(koptu));
        Assert.Contains("Yeniden bağlan", Metin(koptu));
        Assert.Contains("handler=GoogleBagla", koptu);
    }
}
