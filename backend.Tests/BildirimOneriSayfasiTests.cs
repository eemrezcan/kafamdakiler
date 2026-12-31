using System.Text.Json;
using Kafamdakiler.Eylemler;
using Kafamdakiler.Pages;
using Kafamdakiler.Yakalamalar;
using Microsoft.EntityFrameworkCore;

namespace Kafamdakiler.Tests;

// The suggestions on the notification center (K-0044/m02), without JavaScript.
public sealed class BildirimOneriSayfasiTests(UygulamaFabrikasi uygulama) : OneriSayfaTestTabani(uygulama), IClassFixture<UygulamaFabrikasi>
{
    private const string Yol = "/Bildirimler";

    [Fact]
    public async Task TheSection_IsOnTop_WithWhereEachCameFrom_AndTheBellCountsThem()
    {
        await HazirlaAsync();
        Assert.Contains("Öneriler (0) Bekleyen öneri yok.", Duz(Ana(await SayfaAsync(Yol))));
        var y = await YakalamaEkleAsync("cuma <i>dişçiyi</i> ara");
        await OneriEkleAsync("Dişçiyi ara", yakalama: y.Id);
        await OneriEkleAsync("Faturayı öde", kaynak: "gmail");

        var sayfa = await SayfaAsync(Yol);
        var ana = Ana(sayfa);

        Assert.Contains("Öneriler (2)", Duz(ana));
        Assert.Contains("«cuma <i>dişçiyi</i> ara»", Duz(ana));
        Assert.DoesNotContain("<i>", ana);
        Assert.Contains("Gmail", Duz(ana));
        Assert.Contains("#lucide-bell", ana);
        Assert.Contains("aria-label=\"Bildirimler, 2 &#xF6;neri\"", sayfa);
        Assert.Matches("data-kd-zil-sayi>2<", sayfa);
        Assert.True(Duz(ana).IndexOf("Öneriler (2)", StringComparison.Ordinal) < Duz(ana).IndexOf("Henüz bildirim yok", StringComparison.Ordinal));
    }

    [Fact]
    public async Task Duzelt_ChangesTitleDayAndTime_BeforeKur()
    {
        await HazirlaAsync();
        var id = await OneriEkleAsync("Ara");
        var sayfa = Ana(await SayfaAsync(Yol));
        Assert.Contains("name=\"baslik\" value=\"Ara\"", sayfa);
        Assert.Contains("name=\"gun\" value=\"2026-11-08\"", sayfa);
        Assert.Contains("name=\"saat\" value=\"10:00\"", sayfa);

        var (_, sonra) = await IzleAsync(await PostAsync(Yol, "Kur",
            new() { ["oneri"] = id.ToString(), ["baslik"] = "Dişçiyi ara", ["gun"] = "2026-11-10", ["saat"] = "14:30" }));

        // The banner and the list say what was set up, not what was suggested.
        Assert.Contains("Kuruldu: Dişçiyi ara (10 Kas 2026 14:30)", Duz(Ana(sonra)));
        Assert.Contains("Son kurulanlar (1) Dişçiyi ara (10 Kas 2026 14:30)", Duz(Ana(sonra)));
        await using var db = YeniDb();
        var h = await db.Hatirlaticilar.SingleAsync(Ct);
        Assert.Equal(("Dişçiyi ara", new DateOnly(2026, 11, 10), (TimeOnly?)new TimeOnly(14, 30)), (h.Baslik, h.Gun, h.Saat));
    }

    [Fact]
    public async Task ARefusedCorrection_SaysWhy_StaysWaiting_AndKeepsWhatWasTyped()
    {
        await HazirlaAsync();
        var id = await OneriEkleAsync("Ara");

        var (_, sonra) = await IzleAsync(await PostAsync(Yol, "Kur",
            new() { ["oneri"] = id.ToString(), ["baslik"] = "Uzun başlık", ["gun"] = "", ["saat"] = "10:00" }));

        Assert.Contains("kd-alert", sonra);
        Assert.Contains("name=\"baslik\" value=\"Uzun ba&#x15F;l&#x131;k\"", sonra);
        Assert.Matches("<details class=\"kd-oneri-duzelt\"[^>]* open", sonra);
        Assert.Equal(EylemDurumu.Bekliyor, (await EylemAsync(id)).Durum);
    }

    [Fact]
    public async Task OneThatFailed_IsListed_AndYoksay_ClearsIt_WithoutCountingAgainstItsKind()
    {
        await HazirlaAsync();
        const string Ozet = "Hatırlatıcı: Faturayı öde (2026-11-08 10:00)";
        var id = await OneriEkleAsync(Ozet, Hatirlatici("Faturayı öde"), kaynak: "gmail");
        await KurulamadiYapAsync(id, "Uygulanırken beklenmeyen bir hata oluştu.");

        var ana = Duz(Ana(await SayfaAsync(Yol)));
        Assert.Contains("Öneriler (0)", ana);
        Assert.Contains("Kurulamadı: Hatırlatıcı: Faturayı öde (8 Kas 2026 10:00) Uygulanırken beklenmeyen bir hata oluştu. Gmail Yeniden dene Yoksay", ana);

        var (_, sonra) = await IzleAsync(await PostAsync(Yol, "Yoksay", new() { ["oneri"] = id.ToString() }));

        Assert.DoesNotContain("Kurulamadı", Duz(Ana(sonra)));
        Assert.Equal(EylemDurumu.Reddedildi, (await EylemAsync(id)).Durum);
        await using var db = YeniDb();
        Assert.Equal(0, await db.EylemIzinleri.Where(i => i.Tur == HatirlaticiKurTuru.Anahtar).Select(i => i.ArdArdaRed).SingleAsync(Ct));
    }

    [Fact]
    public async Task OneThatMayHaveLeftARecordOutside_IsNotTriedAgain()
    {
        await HazirlaAsync();
        var id = await OneriEkleAsync("Koş", new { baslik = "Koş", alan = "spor" }, tur: GorevEkleTuru.Anahtar);
        await KurulamadiYapAsync(id);

        var ana = Duz(Ana(await SayfaAsync(Yol)));
        Assert.Contains("Kurulamadı: Koş", ana);
        Assert.DoesNotContain("Yeniden dene", ana);

        var (_, sonra) = await IzleAsync(await PostAsync(Yol, "Kur", new() { ["oneri"] = id.ToString() }));
        Assert.Contains("yeniden denenemez", Duz(Ana(sonra)));
        Assert.Equal(EylemDurumu.Hatali, (await EylemAsync(id)).Durum);
    }

    [Fact]
    public async Task KurTwice_FromTwoTabs_SetsItUpOnce_AndSaysSo()
    {
        await HazirlaAsync();
        var id = await OneriEkleAsync("Bir kere");

        await IzleAsync(await PostAsync(Yol, "Kur", new() { ["oneri"] = id.ToString() }));
        var (_, ikinci) = await IzleAsync(await PostAsync(Yol, "Kur", new() { ["oneri"] = id.ToString() }));
        var (_, yoksay) = await IzleAsync(await PostAsync(Yol, "Yoksay", new() { ["oneri"] = id.ToString() }));

        Assert.Contains("Bu öneri zaten karara bağlanmış.", Duz(Ana(ikinci)));
        Assert.Contains("Bu öneri zaten karara bağlanmış.", Duz(Ana(yoksay)));
        await using var db = YeniDb();
        Assert.Single(await db.Hatirlaticilar.ToListAsync(Ct));
        var (_, yok) = await IzleAsync(await PostAsync(Yol, "Kur", new() { ["oneri"] = Guid.CreateVersion7().ToString() }));
        Assert.Contains("Bu öneri artık yok.", Duz(Ana(yok)));
    }

    [Fact]
    public async Task BirDahaOnerme_AsksFirst_AndForbidsTheKind()
    {
        await HazirlaAsync();
        var id = await OneriEkleAsync("İstemiyorum");
        var sayfa = Ana(await SayfaAsync(Yol));
        Assert.Contains($"popovertarget=\"onerme-{id:N}\"", sayfa);
        Assert.Contains($"id=\"onerme-{id:N}\" popover", sayfa);

        await IzleAsync(await PostAsync(Yol, "Yoksay", new() { ["oneri"] = id.ToString(), ["birDaha"] = "true" }));

        Assert.Equal(EylemDurumu.Reddedildi, (await EylemAsync(id)).Durum);
        await using var db = YeniDb();
        Assert.Equal(EylemKipi.Yasak, (await db.EylemIzinleri.SingleAsync(Ct)).Kip);
    }

    [Fact]
    public async Task TheLastSetUp_CanBeTakenBack_WhenTheKindAllows()
    {
        await HazirlaAsync();
        var hatirlatici = await OneriEkleAsync("Geri alınır");
        var plan = await OneriEkleAsync("Güne eklenir", new { gun = "2026-11-08", metin = "Güne eklenir" }, tur: PlanEkleTuru.Anahtar);
        await IzleAsync(await PostAsync(Yol, "Kur", new() { ["oneri"] = hatirlatici.ToString() }));
        var (_, planKuruldu) = await IzleAsync(await PostAsync(Yol, "Kur", new() { ["oneri"] = plan.ToString() }));
        // A to-do cannot be taken back from the queue: no button for it.
        Assert.DoesNotContain("handler=GeriAl", planKuruldu.Split("kd-oneriler")[0]);

        var sayfa = Ana(await SayfaAsync(Yol));
        Assert.Contains("Son kurulanlar (2)", Duz(sayfa));
        Assert.Contains("aria-label=\"Geri al: Geri al&#x131;n&#x131;r (8 Kas 2026 10:00)\"", sayfa);
        Assert.DoesNotContain("aria-label=\"Geri al: G&#xFC;ne", sayfa);

        var (_, sonra) = await IzleAsync(await PostAsync(Yol, "GeriAl", new() { ["oneri"] = hatirlatici.ToString() }));
        Assert.Contains("Son kurulanlar (1)", Duz(Ana(sonra)));
        Assert.Equal(EylemDurumu.GeriAlindi, (await EylemAsync(hatirlatici)).Durum);
    }

    [Fact]
    public async Task AHiddenProject_HasNoSuggestionAnywhere_AndItsIdDecidesNothing()
    {
        await HazirlaAsync();
        var id = await OneriEkleAsync("Gizli Bahçe fidanı");
        await GizleAsync("Gizli Bahçe");

        var sayfa = await SayfaAsync(Yol);
        Assert.DoesNotContain("fidan", Duz(sayfa));
        Assert.Contains("Öneriler (0)", Duz(Ana(sayfa)));
        Assert.DoesNotContain("data-kd-zil-sayi", sayfa);

        var (_, sonra) = await IzleAsync(await PostAsync(Yol, "Kur", new() { ["oneri"] = id.ToString() }));
        Assert.Contains("Bu öneri artık yok.", Duz(Ana(sonra)));
        Assert.Equal(EylemDurumu.Bekliyor, (await EylemAsync(id)).Durum);
    }

    // What "Düzelt" writes into each kind's payload.

    private static Eylem Eylem(string tur, object yuk) => new() { Tur = tur, Yuk = JsonSerializer.Serialize(yuk) };

    private static string? Deger(JsonElement? y, string ad) => y!.Value.TryGetProperty(ad, out var v) ? v.GetString() : null;

    [Fact]
    public void NothingChanged_LeavesTheStoredPayload()
    {
        var e = Eylem(HatirlaticiKurTuru.Anahtar, Hatirlatici("Ara"));

        Assert.Null(OneriDuzeltme.Uygula(e, "Ara", "2026-11-08", "10:00"));
        Assert.Null(OneriDuzeltme.Uygula(e, null, null, null));
        Assert.Null(Deger(OneriDuzeltme.Uygula(e, null, null, ""), "saat"));
    }

    [Fact]
    public void EachKind_GetsTheFieldUnderItsOwnName()
    {
        var plan = OneriDuzeltme.Uygula(Eylem(PlanEkleTuru.Anahtar, new { gun = "2026-11-08", metin = "al" }), "süt al", "2026-11-09", null);
        Assert.Equal(("süt al", "2026-11-09"), (Deger(plan, "metin"), Deger(plan, "gun")));

        var gorev = OneriDuzeltme.Uygula(Eylem(GorevEkleTuru.Anahtar, new { baslik = "al", alan = "ev" }), "boya al", "2026-11-12", null);
        Assert.Equal(("boya al", "2026-11-12", "ev"), (Deger(gorev, "baslik"), Deger(gorev, "bitis"), Deger(gorev, "alan")));

        Assert.False(OneriDuzeltme.Oku(Eylem(GorevKapatTuru.Anahtar, new { yol = "a", kanit = "b" })).Var);
    }

    [Fact]
    public void AMovedEvent_KeepsItsLengthAndItsOffset()
    {
        var saatli = Eylem(TakvimEkleTuru.Anahtar,
            new { baslik = "Toplantı", baslangic = "2026-11-09T23:00:00+03:00", bitis = "2026-11-10T00:30:00+03:00" });
        Assert.Equal(("2026-11-09", "23:00"), (OneriDuzeltme.Oku(saatli).Gun, OneriDuzeltme.Oku(saatli).Saat));

        var yeni = OneriDuzeltme.Uygula(saatli, null, "2026-11-11", "09:15");
        Assert.Equal(("2026-11-11T09:15:00+03:00", "2026-11-11T10:45:00+03:00"), (Deger(yeni, "baslangic"), Deger(yeni, "bitis")));

        var gunlerce = Eylem(TakvimTasiTuru.Anahtar, new { kimlik = "x", tumGun = true, gun = "2026-11-09", bitisGunu = "2026-11-11" });
        Assert.Null(OneriDuzeltme.Oku(gunlerce).Baslik);
        Assert.Null(OneriDuzeltme.Oku(gunlerce).Saat);
        var kaydi = OneriDuzeltme.Uygula(gunlerce, null, "2026-11-20", null);
        Assert.Equal(("2026-11-20", "2026-11-22"), (Deger(kaydi, "gun"), Deger(kaydi, "bitisGunu")));
    }
}
