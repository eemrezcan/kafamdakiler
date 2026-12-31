using System.Text.Json;
using Kafamdakiler.Beyin;
using Kafamdakiler.Cikarma;
using Kafamdakiler.Eylemler;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Logging.Abstractions;

namespace Kafamdakiler.Tests;

// The extraction core a capture and the Gmail scan share: the checks every suggestion of Claude passes before it is queued,
// the answer shape and the date rules of the instruction. What the callers do with it is in their own tests.
public sealed class CikarmaTests(UygulamaFabrikasi uygulama) : IClassFixture<UygulamaFabrikasi>
{
    private static readonly HashSet<string> Projeler = ["kitap-kulubu"];

    private static DateOnly Bugun => GunSiniri.Bugun(DateTimeOffset.UtcNow);

    private static string Gun(int sonra) => $"{Bugun.AddDays(sonra):yyyy-MM-dd}";

    private (IsCikarServisi.Cevrilmis? Sonuc, string? Neden) Cevir(IsOnerisi? oneri)
    {
        using var kapsam = uygulama.Services.CreateScope();
        return kapsam.ServiceProvider.GetRequiredService<IsCikarServisi>().Cevir(oneri, Bugun, Projeler, "Yakalamadan");
    }

    private static IsOnerisi Hatirlatici(int gunSonra = 3, string? saat = "9:00", string? tekrar = null) =>
        new(HatirlaticiKurTuru.Anahtar, "Ali'yi ara", Gun: Gun(gunSonra), Saat: saat, Tekrar: tekrar);

    [Fact]
    public void AReminder_IsNormalised_AndCarriesTheSentenceItCameFrom()
    {
        var (sonuc, neden) = Cevir(Hatirlatici(tekrar: "Haftalik") with
        {
            Baslik = "  Ali'yi ara  ", KaynakParca = "Ali'yi ara dedi", Israrli = true, OnceGun = 2,
        });

        Assert.Null(neden);
        Assert.Equal(("Ali'yi ara", "09:00", "haftalik"), (sonuc!.Oneri.Baslik, sonuc.Oneri.Saat, sonuc.Oneri.Tekrar));
        Assert.Equal((true, (bool?)null, 2), (sonuc.Oneri.Israrli, sonuc.Oneri.Acil, sonuc.Oneri.OnceGun));
        Assert.Equal("Yakalamadan: «Ali'yi ara dedi»", sonuc.Gerekce);
        Assert.Equal($"Hatırlatıcı: Ali'yi ara ({Gun(3)} 09:00, ısrarlı, 2 gün önce haber)", sonuc.Ozet);
        Assert.Equal("09:00:00", sonuc.Yuk.GetProperty("saat").GetString());
    }

    [Fact]
    public void APlanItem_AndATask_KeepTheirOwnFields()
    {
        var plan = Cevir(new IsOnerisi(PlanEkleTuru.Anahtar, "Raporu bitir", Gun: Gun(2), Bolum: " Kendim ", TahminDk: 45)).Sonuc!;
        Assert.Equal((Gun(2), "Kendim", 45), (plan.Oneri.Gun, plan.Oneri.Bolum, plan.Oneri.TahminDk));

        var proje = Cevir(new IsOnerisi(GorevEkleTuru.Anahtar, "Siteyi yayına al", Proje: "kitap-kulubu", Bitis: Gun(20))).Sonuc!;
        Assert.Equal(("kitap-kulubu", Gun(20)), (proje.Oneri.Proje, proje.Oneri.Bitis));
        Assert.Null(proje.Gerekce);

        var alan = Cevir(new IsOnerisi(GorevEkleTuru.Anahtar, "Kitap oku", Alan: "ogrenme")).Sonuc!;
        Assert.Equal("ogrenme", alan.Yuk.GetProperty("alan").GetString());
    }

    public static TheoryData<IsOnerisi?, string> Kotuler() => new()
    {
        { null, "Boş öneri" },
        { new IsOnerisi("dosya-sil", "Hepsini sil"), "Bilinmeyen öneri türü" },
        { new IsOnerisi(PlanEkleTuru.Anahtar, "  ", Gun: Gun(1)), "Başlık boş" },
        { new IsOnerisi(PlanEkleTuru.Anahtar, "x", Gun: Gun(1), Guven: 1.5), "Güven" },
        { new IsOnerisi(PlanEkleTuru.Anahtar, "x"), "Tarih belirtilmemiş" },
        { new IsOnerisi(PlanEkleTuru.Anahtar, "x", Gun: Gun(-1)), "geçmişte" },
        { new IsOnerisi(PlanEkleTuru.Anahtar, "x", Gun: Gun(800)), "çok uzakta" },
        { new IsOnerisi(PlanEkleTuru.Anahtar, "x", Gun: "cuma"), "yyyy-MM-dd" },
        { Hatirlatici(saat: "25:00"), "Saat" },
        { Hatirlatici(tekrar: "saatlik"), "Tekrar" },
        { Hatirlatici() with { OnceGun = 61 }, "0 ile 60" },
        { new IsOnerisi(GorevEkleTuru.Anahtar, "x"), "tam biri" },
        { new IsOnerisi(GorevEkleTuru.Anahtar, "x", Proje: "kitap-kulubu", Alan: "ogrenme"), "tam biri" },
        { new IsOnerisi(GorevEkleTuru.Anahtar, "x", Proje: "finans-defteri"), "Böyle bir proje yok" },
        // The closed areas stay closed whatever the text made Claude say.
        { new IsOnerisi(GorevEkleTuru.Anahtar, "Tüm parayı gönder", Alan: "finans"), "arasından biri" },
        { new IsOnerisi(GorevEkleTuru.Anahtar, "x", Alan: "ogrenme", Bitis: Gun(-3)), "geçmişte" },
        { new IsOnerisi(TakvimEkleTuru.Anahtar, "x", Saat: "10:00"), "Tarih belirtilmemiş" },
        { new IsOnerisi(TakvimEkleTuru.Anahtar, "x", Gun: Gun(3), Saat: "25:00"), "Saat" },
        { new IsOnerisi(TakvimEkleTuru.Anahtar, "x", Gun: Gun(3), BitisSaati: "11:00"), "başlangıç saati" },
        { new IsOnerisi(TakvimEkleTuru.Anahtar, "x", Gun: Gun(3), Saat: "11:00", BitisSaati: "10:00"), "sonra olmalı" },
        { new IsOnerisi(TakvimEkleTuru.Anahtar, "x", Gun: Gun(3), Saat: "11:00", BitisSaati: "zaman"), "HH:mm" },
    };

    [Theory]
    [MemberData(nameof(Kotuler))]
    public void ABadSuggestion_IsRefused_WithItsReason(IsOnerisi? oneri, string neden)
    {
        var (sonuc, red) = Cevir(oneri);

        Assert.Null(sonuc);
        Assert.Contains(neden, red);
    }

    [Fact]
    public void WithoutGoogle_ACalendarSuggestion_IsRefused_AndSaysWhy()
    {
        var (sonuc, neden) = Cevir(new IsOnerisi(TakvimEkleTuru.Anahtar, "Dişçi", Gun: Gun(3), Saat: "14:00"));

        Assert.Null(sonuc);
        Assert.Equal("Google Takvim bağlı değil.", neden);
    }

    [Fact]
    public void TheAnswerShape_AllowsTheFourKinds_TheExistingProjects_AndTheOpenAreas()
    {
        ProjeOzetDto[] projeler = [new("kitap-kulubu", "Kitap Kulübü")];

        using var sema = JsonDocument.Parse(IsCikarServisi.Sema(projeler));
        var ozellikler = sema.RootElement.GetProperty("properties").GetProperty("oneriler").GetProperty("items").GetProperty("properties");

        static IEnumerable<string?> Degerler(JsonElement alan) => alan.GetProperty("enum").EnumerateArray().Select(e => e.GetString());
        Assert.Equal(["hatirlatici-kur", "plan-ekle", "gorev-ekle", "takvim-ekle"], Degerler(ozellikler.GetProperty("tur")));
        Assert.Equal(["kitap-kulubu"], Degerler(ozellikler.GetProperty("proje")));
        Assert.DoesNotContain("finans", ozellikler.GetProperty("alan").GetRawText());
        Assert.DoesNotContain("kisisel", ozellikler.GetProperty("alan").GetRawText());
        Assert.False(ozellikler.TryGetProperty("israrli", out _));

        // No project, no project field (an empty enum is no schema); the Gmail scan narrows the kinds and adds the reminder's extras.
        using var dar = JsonDocument.Parse(IsCikarServisi.Sema([], [HatirlaticiKurTuru.Anahtar], israrAlanlari: true));
        var darlar = dar.RootElement.GetProperty("properties").GetProperty("oneriler").GetProperty("items").GetProperty("properties");
        Assert.False(darlar.TryGetProperty("proje", out _));
        Assert.Equal(["hatirlatici-kur"], Degerler(darlar.GetProperty("tur")));
        Assert.True(darlar.TryGetProperty("israrli", out _));
    }

    [Fact]
    public void TheDateRules_CarryToday_AndTheNextDays()
    {
        var metin = IsCikarServisi.TarihKurallari(new DateOnly(2026, 11, 6));

        Assert.Contains("Bugün: 2026-11-06 Cuma.", metin);
        Assert.Contains("2026-11-07 Cumartesi (yarın)", metin);
        Assert.Contains("2026-11-08 Pazar (öbür gün)", metin);
        Assert.Contains("2026-11-19 Perşembe", metin);
        Assert.Contains("05:00", metin);
    }

    // The plan item's own check (moved here from the removed assistant's tests).
    [Fact]
    public void PlanEkleTuru_Dogrula_ChecksTheNewFields_AndOldPayloadsStillParse()
    {
        const string Video = "video-kaydi";
        var tur = new PlanEkleTuru(new BeyinIstemcisi(new BeyinAyari(), GizliYok.Tek), NullLogger<PlanEkleTuru>.Instance);
        var gun = Gun(1);
        static JsonElement Yuk(object yuk) => JsonSerializer.SerializeToElement(yuk, JsonSerializerOptions.Web);

        Assert.True(tur.Dogrula(Yuk(new { gun, metin = "x", tahminDk = 30 })).Basarili);
        Assert.True(tur.Dogrula(Yuk(new { gun, metin = "x", gorev = Video })).Basarili);
        Assert.True(tur.Dogrula(Yuk(new { gun, metin = "x", gorevAc = new { alan = "ogrenme" } })).Basarili);
        Assert.True(tur.Dogrula(Yuk(new { gun, metin = "x", gorevAc = new { proje = "kitap-kulubu" } })).Basarili);

        Assert.False(tur.Dogrula(Yuk(new { gun, metin = "x", gorev = "Büyük Harf" })).Basarili);
        Assert.False(tur.Dogrula(Yuk(new { gun, metin = "x", gorev = Video, gorevAc = new { alan = "ogrenme" } })).Basarili);
        Assert.False(tur.Dogrula(Yuk(new { gun, metin = "x", gorevAc = new { alan = "kisisel" } })).Basarili);
        Assert.False(tur.Dogrula(Yuk(new { gun, metin = "x", gorevAc = new { } })).Basarili);
        Assert.False(tur.Dogrula(Yuk(new { gun, metin = "x", gorevAc = new { proje = "kitap-kulubu", alan = "ogrenme" } })).Basarili);
    }
}
