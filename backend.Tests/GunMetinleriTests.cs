using Kafamdakiler.Hatirlaticilar;
using Kafamdakiler.Pages;
using Kafamdakiler.Yapilacaklar;

namespace Kafamdakiler.Tests;

// The words of Bugün and Takvim (sözleşme "Bugün ve Takvim"), the same as the phone's.
public sealed class GunMetinleriTests
{
    private static YapilacakDto Oge(YapilacakTuru tur = YapilacakTuru.Plan) => new(
        "m:1", tur, "İş", null, null, false, null, null, YapilacakDurumu.Acik, null, null, null, null, null, null, null, null, null, null, new DateOnly(2026, 12, 22));

    [Theory]
    [InlineData(450, 360, "1 sa 30 dk fazla.", "is-asim")]
    [InlineData(180, 360, "Bugün az iş var, 3 sa boşluk.", "is-az")]
    [InlineData(300, 360, "Sığıyor. 1 sa boşluk kaldı.", "is-sigiyor")]
    public void TheLoadSentence_FollowsTheFreeHalfOfTheCapacity(int toplam, int kapasite, string mesaj, string sinif)
    {
        var yuk = new GunYukuDto(toplam, 0, kapasite, Math.Max(0, toplam - kapasite), Math.Max(0, kapasite - toplam), 0);

        Assert.Equal((mesaj, sinif), GunMetinleri.YukMesaji(yuk, bugunSayfasi: true));
    }

    [Fact]
    public void TheDetailLine_KeepsTheContractsOrder_WithTheProjectNameAndTheLateMarkInRed()
    {
        var oge = Oge() with
        {
            Yer = "Ofis", Proje = "kitap-kulubu", ProjeAdi = "Kitap Kulübü", GecikmeGun = 16, TahminDk = 30, SureDk = 25, Durum = YapilacakDurumu.Yapildi,
            Hatirlatici = new HatirlaticiOzetDto(Guid.NewGuid(), "09:00", Tekrar.Aylik, null, false, false, 0),
        };

        var parcalar = GunMetinleri.SatirAyrintisi(oge);

        Assert.Equal(["Ofis", "Kitap Kulübü", "16 gün gecikti", "her ay", "30 dk", "gerçek 25 dk"], parcalar.Select(p => p.Metin));
        Assert.Equal("16 gün gecikti", Assert.Single(parcalar, p => p.Gecikme).Metin);
        Assert.Equal("15:30–17:15", Assert.Single(GunMetinleri.SatirAyrintisi(Oge(YapilacakTuru.Etkinlik) with { Saat = "15:30", BitisSaati = "17:15" })).Metin);
    }

    [Fact]
    public void TheStripe_IsOnlyForOpenToDosAndTasksThatHaveAPriority()
    {
        Assert.Equal("kd-oncelik-yuksek", GunMetinleri.SeritSinifi(Oge() with { Oncelik = "yuksek" }));
        Assert.Null(GunMetinleri.SeritSinifi(Oge(YapilacakTuru.Gorev)));
        Assert.Null(GunMetinleri.SeritSinifi(Oge(YapilacakTuru.Hatirlatici) with { Oncelik = "yuksek" }));
        Assert.Null(GunMetinleri.SeritSinifi(Oge() with { Oncelik = "yuksek", Durum = YapilacakDurumu.Yapildi }));
    }

    [Fact]
    public void TheWeekAndTheHeadings_AreWrittenAsOnThePhone()
    {
        Assert.Equal("21 – 27 Aralık", GunMetinleri.HaftaAraligi(new DateOnly(2026, 12, 21)));
        Assert.Equal("28 Aralık – 3 Ocak", GunMetinleri.HaftaAraligi(new DateOnly(2026, 12, 28)));
        Assert.Equal("Salı, 22 Aralık", GunMetinleri.UstTarih(new DateOnly(2026, 12, 22)));
        Assert.Equal("Salı 22 Aralık", GunMetinleri.TakvimGunBasligi(new DateOnly(2026, 12, 22)));
    }
}
