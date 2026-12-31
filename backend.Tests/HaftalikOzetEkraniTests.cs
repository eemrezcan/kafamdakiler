using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Text.Json;
using System.Text.RegularExpressions;
using Kafamdakiler.Aliskanliklar;
using Kafamdakiler.Bildirimler;
using Kafamdakiler.Data;
using Kafamdakiler.Gizlilik;
using Kafamdakiler.Hatirlaticilar;
using Kafamdakiler.Kilo;
using Kafamdakiler.Ozet;
using Kafamdakiler.Spor;
using Kafamdakiler.Yapilacaklar;
using Microsoft.AspNetCore.Identity;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.AspNetCore.TestHost;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;

namespace Kafamdakiler.Tests;

// The numbers and the timing of the weekly summary screen (K-0049), on a real database and a clock the test sets. The note text has its
// own tests (HaftalikOzetTests); both read HaftalikHesap.
public class HaftalikOzetGorunumuTests : IAsyncLifetime
{
    // 2026-W45: Monday 2 to Sunday 8 November.
    private static readonly DateOnly Hafta = new(2026, 11, 2);

    private readonly TestVeritabani _vt = new();
    private readonly ElleSaat _saat = new(Ist(2026, 11, 8, 21, 0));
    private readonly SahtePushGondericisi _push = new();
    private readonly string _anahtar = Path.Combine(Path.GetTempPath(), "kd-test-anahtar-" + Guid.NewGuid().ToString("N") + ".json");

    public ValueTask InitializeAsync() => _vt.InitializeAsync();

    public async ValueTask DisposeAsync()
    {
        await _vt.DisposeAsync();
        if (File.Exists(_anahtar))
            File.Delete(_anahtar);
    }

    private static CancellationToken Ct => TestContext.Current.CancellationToken;

    private static DateTimeOffset Ist(int yil, int ay, int gun, int saat, int dakika) =>
        new DateTimeOffset(yil, ay, gun, saat, dakika, 0, TimeSpan.FromHours(3)).ToUniversalTime();

    private HaftalikOzetGorunumu Gorunum() => new(_vt.Db, _saat);

    private async Task<HaftalikOzetDto> OzetAsync(DateOnly pazartesi) => (await Gorunum().GetirAsync(pazartesi, null, Ct))!;

    private Yapilacak Is(string baslik, DateOnly gun, bool yapildi = false, string? proje = null) =>
        _vt.Db.Yapilacaklar.Add(new Yapilacak
        {
            Baslik = baslik, Gun = gun, Proje = proje, Durum = yapildi ? YapilacakDurumu.Yapildi : YapilacakDurumu.Acik,
        }).Entity;

    private Aliskanlik Aliskanligi(string ad, DateTimeOffset an, Siklik siklik = Siklik.HerGun, int? haftalikSayi = null, AliskanlikTuru tur = AliskanlikTuru.Sayac) =>
        _vt.Db.Aliskanliklar.Add(new Aliskanlik
        {
            Ad = ad, Tur = tur, Ikon = "x", Renk = "y", Olcu = Olcu.EvetHayir, HedefYonu = HedefYonu.EnAz, Siklik = siklik,
            HaftalikSayi = haftalikSayi, CreatedAt = an,
        }).Entity;

    [Fact]
    public async Task AnEmptyWeek_OfANewAccount_ShowsNoNumberNoRowAndNoCard()
    {
        var ozet = await OzetAsync(Hafta);

        Assert.True(ozet.Bos);
        Assert.True(ozet.Hazir);
        Assert.Equal(new HaftaSayilariDto(null, null, null, null, null), ozet.Sayilar);
        Assert.True(ozet.Yapilmayanlar.Bos);
        Assert.True(ozet.Yapilanlar.Bos);
        Assert.Equal(("2026-W45", "2026-W44", (string?)null), (ozet.Hafta, ozet.OncekiHafta, ozet.SonrakiHafta));
        Assert.Null(await Gorunum().KartAsync(null, Ct));
        // There is no looking ahead.
        Assert.Null(await Gorunum().GetirAsync(Hafta.AddDays(7), null, Ct));
    }

    [Fact]
    public async Task TheWeekThatSpansTheNewYear_IsOneWeek_AndItsNeighboursAreFound()
    {
        Assert.True(HaftalikOzetGorunumu.HaftaCoz("2026-W53", out var pazartesi));
        Assert.Equal(new DateOnly(2026, 12, 28), pazartesi);
        foreach (var yanlis in new[] { "2027-W53", "2026-W54", "2026-W00", "2026-W5", "26-W05", "abc", null })
            Assert.False(HaftalikOzetGorunumu.HaftaCoz(yanlis, out _), yanlis);

        Is("Eski yıl", new DateOnly(2026, 12, 31), yapildi: true);
        Is("Yeni yıl", new DateOnly(2027, 1, 2));
        Is("Önceki hafta", new DateOnly(2026, 12, 27));
        await _vt.Db.SaveChangesAsync(Ct);
        _saat.Simdi = Ist(2027, 1, 6, 12, 0);

        var ozet = await OzetAsync(pazartesi);
        Assert.Equal(("2026-W53", "2026-W52", "2027-W01"), (ozet.Hafta, ozet.OncekiHafta, ozet.SonrakiHafta));
        Assert.Equal((1, 2), (ozet.Sayilar.BitenIs, ozet.Sayilar.ToplamIs));
        Assert.Equal(["Yeni yıl"], ozet.Yapilmayanlar.Isler.Select(i => i.Baslik));
        Assert.Equal("2026-W53", (await OzetAsync(new DateOnly(2027, 1, 4))).OncekiHafta);
    }

    [Fact]
    public async Task TheWeek_IsReadyOnSundayAt21_AndItsCardLastsUntilTheMondayAfterEndsAtFive()
    {
        Is("Bir iş", new DateOnly(2026, 11, 4));
        await _vt.Db.SaveChangesAsync(Ct);

        _saat.Simdi = Ist(2026, 11, 8, 20, 59);
        Assert.Equal(Hafta.AddDays(-7), Gorunum().Varsayilan());
        Assert.False((await OzetAsync(Hafta)).Hazir);
        Assert.Null(await Gorunum().KartAsync(null, Ct));

        foreach (var an in new[] { Ist(2026, 11, 8, 21, 0), Ist(2026, 11, 9, 4, 59), Ist(2026, 11, 9, 12, 0), Ist(2026, 11, 10, 4, 59) })
        {
            _saat.Simdi = an;
            Assert.Equal(Hafta, Gorunum().Varsayilan());
            Assert.Equal("2026-W45", (await Gorunum().KartAsync(null, Ct))?.Hafta);
        }

        _saat.Simdi = Ist(2026, 11, 10, 5, 0);
        Assert.Null(await Gorunum().KartAsync(null, Ct));
    }

    [Fact]
    public async Task TheCard_GoesWhenItsWeekIsOpened_NotWhenAnotherOneOrAnUnfinishedOneIs()
    {
        Is("Bir iş", new DateOnly(2026, 11, 4));
        await _vt.Db.SaveChangesAsync(Ct);

        // Looked at before it was ready: the card still comes.
        _saat.Simdi = Ist(2026, 11, 8, 12, 0);
        await Gorunum().AcildiAsync(Hafta, Ct);
        _saat.Simdi = Ist(2026, 11, 9, 9, 0);
        await Gorunum().AcildiAsync(Hafta.AddDays(-7), Ct);
        Assert.NotNull(await Gorunum().KartAsync(null, Ct));

        await Gorunum().AcildiAsync(Hafta, Ct);
        await Gorunum().AcildiAsync(Hafta, Ct);
        Assert.Null(await Gorunum().KartAsync(null, Ct));
        Assert.Equal(Hafta, (await _vt.Db.HaftalikOzetAyarlari.AsNoTracking().SingleAsync(Ct)).SonAcilanHafta);
    }

    [Fact]
    public async Task WorkDoneAfterItsWeek_CountsForTheWeek_AndADroppedOneIsLeftOut()
    {
        var sonradan = Is("Sonradan", new DateOnly(2026, 11, 6), yapildi: true);
        sonradan.YapilmaAni = Ist(2026, 11, 11, 10, 0);
        var birakilan = Is("Bırakılan", new DateOnly(2026, 11, 5));
        Is("Açık", new DateOnly(2026, 11, 5));
        var kullanici = Guid.NewGuid();
        _vt.Db.BirakilanMaddeler.Add(new BirakilanMadde { Tarih = new DateOnly(2026, 11, 6), MaddeId = birakilan.Id.ToString(), KullaniciId = kullanici });
        await _vt.Db.SaveChangesAsync(Ct);
        _saat.Simdi = Ist(2026, 11, 12, 10, 0);

        var ozet = (await Gorunum().GetirAsync(Hafta, kullanici, Ct))!;

        Assert.Equal((1, 2), (ozet.Sayilar.BitenIs, ozet.Sayilar.ToplamIs));
        Assert.Equal(["Sonradan"], ozet.Yapilanlar.Isler.Select(i => i.Baslik));
        Assert.Equal(["Açık"], ozet.Yapilmayanlar.Isler.Select(i => i.Baslik));
    }

    [Fact]
    public async Task TheNumbersAndRows_ComeFromHabitsBooksWorkoutsWeightAndReminders()
    {
        var bas = Ist(2026, 11, 2, 8, 0);
        var tutan = Aliskanligi("Yürüyüş", bas, Siklik.HaftadaN, 1);
        var tutmayan = Aliskanligi("Su", bas);
        _vt.Db.AliskanlikKayitlari.Add(new AliskanlikKaydi { AliskanlikId = tutan.Id, Tarih = new DateOnly(2026, 11, 3), Miktar = 1 });
        _vt.Db.AliskanlikKayitlari.Add(new AliskanlikKaydi { AliskanlikId = tutmayan.Id, Tarih = new DateOnly(2026, 11, 3), Miktar = 1 });

        var raf = Aliskanligi("Okuma", bas, tur: AliskanlikTuru.Raf);
        var kitap = _vt.Db.Ogeler.Add(new Oge { AliskanlikId = raf.Id, Ad = "Küçük Prens", Durum = OgeDurumu.Devam }).Entity;
        foreach (var (gun, bitis) in new[] { (3, 10), (3, 25), (5, 40) })
            _vt.Db.Oturumlar.Add(new Oturum { OgeId = kitap.Id, Tarih = new DateOnly(2026, 11, gun), BaslangicKonum = bitis - 10, BitisKonum = bitis });

        _vt.Db.Antrenmanlar.Add(new Antrenman { Gun = new DateOnly(2026, 11, 4), Bitti = true });
        _vt.Db.Antrenmanlar.Add(new Antrenman { Gun = new DateOnly(2026, 11, 6), Bitti = false });
        _vt.Db.KiloOlcumleri.AddRange(
            new KiloOlcumu { Gun = new DateOnly(2026, 10, 30), Kg = 84 },
            new KiloOlcumu { Gun = new DateOnly(2026, 11, 2), Kg = 83 },
            new KiloOlcumu { Gun = new DateOnly(2026, 11, 7), Kg = 82 });

        var an = Ist(2026, 11, 6, 10, 0);
        _vt.Db.Hatirlaticilar.Add(new Hatirlatici { Baslik = "Fatura", Gun = new DateOnly(2026, 11, 6), Tekrar = Tekrar.Yok, SonrakiAn = an });
        _vt.Db.HatirlaticiOlaylari.Add(new HatirlaticiOlayi { HatirlaticiId = Guid.NewGuid(), Tur = HatirlaticiOlayTuru.Yapildi, HedefAn = an, Zaman = an });
        await _vt.Db.SaveChangesAsync(Ct);

        var ozet = await OzetAsync(Hafta);

        Assert.Equal(new HaftaSayilariDto(null, null, 2, 1, -1.5m), ozet.Sayilar);
        Assert.Equal(["Su"], ozet.Yapilmayanlar.Aliskanliklar.Select(a => a.Ad));
        Assert.Equal((1, 7), (ozet.Yapilmayanlar.Aliskanliklar[0].Yapilan, ozet.Yapilmayanlar.Aliskanliklar[0].Hedef));
        Assert.Equal(["Fatura"], ozet.Yapilmayanlar.Hatirlaticilar.Select(h => h.Baslik));
        Assert.Equal(["Yürüyüş"], ozet.Yapilanlar.Aliskanliklar.Select(a => a.Ad));
        Assert.Equal(30, Assert.Single(ozet.Yapilanlar.Kitaplar).Okunan);
        Assert.Equal(1, ozet.Yapilanlar.Spor?.Antrenman);
        Assert.Equal((83m, 82m), (Assert.Single(ozet.Yapilanlar.Kilo).Ilk, ozet.Yapilanlar.Kilo[0].Son));
        Assert.Equal(new HatirlaticiSayilariDto(1, 0, 0), ozet.Yapilanlar.Hatirlaticilar);
    }

    // "N times a week" is not judged while the week still runs.
    [Fact]
    public async Task AWeeklyHabit_IsNotMissedBeforeItsWeekEnds()
    {
        Aliskanligi("Yürüyüş", Ist(2026, 11, 2, 8, 0), Siklik.HaftadaN, 3);
        await _vt.Db.SaveChangesAsync(Ct);

        _saat.Simdi = Ist(2026, 11, 5, 12, 0);
        Assert.Empty((await OzetAsync(Hafta)).Yapilmayanlar.Aliskanliklar);
        _saat.Simdi = Ist(2026, 11, 8, 21, 0);
        Assert.Single((await OzetAsync(Hafta)).Yapilmayanlar.Aliskanliklar);
    }

    [Fact]
    public async Task AHiddenProjectsWork_IsNeitherListedNorCounted()
    {
        _vt.Db.GizliProjeler.Add(new GizliProje { Kimlik = "gizli-proje", Ad = "Saklı", GizlenmeAni = _saat.Simdi });
        Is("Gizli açık", new DateOnly(2026, 11, 4), proje: "gizli-proje");
        Is("Gizli biten", new DateOnly(2026, 11, 4), yapildi: true, proje: "gizli-proje");
        Is("Görünen", new DateOnly(2026, 11, 4), yapildi: true);
        await _vt.Db.SaveChangesAsync(Ct);

        var ozet = await OzetAsync(Hafta);

        Assert.Equal((1, 1), (ozet.Sayilar.BitenIs, ozet.Sayilar.ToplamIs));
        Assert.Empty(ozet.Yapilmayanlar.Isler);
        Assert.DoesNotContain("Gizli", JsonSerializer.Serialize(ozet));
    }

    // The phone notification

    private BildirimServisi Servis() => new(_vt.Db, new PushAyari { AnahtarDosyasi = _anahtar }, _push, new PushDurumu(), _saat);

    private HaftalikOzetBildirimci Bildirimci() => new(_vt.Db, Gorunum(), Servis());

    private async Task<Guid> CihazliKullaniciAsync(string ad, string rolAdi)
    {
        var kullanici = new IdentityUser<Guid> { Id = Guid.NewGuid(), UserName = ad, NormalizedUserName = ad.ToUpperInvariant() };
        var rol = new IdentityRole<Guid> { Id = Guid.NewGuid(), Name = rolAdi, NormalizedName = rolAdi.ToUpperInvariant() };
        _vt.Db.Users.Add(kullanici);
        _vt.Db.Roles.Add(rol);
        _vt.Db.UserRoles.Add(new IdentityUserRole<Guid> { UserId = kullanici.Id, RoleId = rol.Id });
        _vt.Db.BildirimCihazlari.Add(new BildirimCihazi { KullaniciId = kullanici.Id, Token = "tok-" + ad, KayitAni = _saat.Simdi, GuncellemeAni = _saat.Simdi });
        await _vt.Db.SaveChangesAsync(Ct);
        return kullanici.Id;
    }

    [Fact]
    public async Task TheNotification_GoesOnceToTheSahip_WhenTheWeekIsReady()
    {
        await File.WriteAllTextAsync(_anahtar, "{}", Ct);
        var sahip = await CihazliKullaniciAsync("sahip", SeedData.OwnerRole);
        await CihazliKullaniciAsync("yardimci", "Asistan");

        // An empty week is not announced.
        Assert.Equal(0, await Bildirimci().TurAsync(Ct));
        Is("Bir iş", new DateOnly(2026, 11, 4));
        await _vt.Db.SaveChangesAsync(Ct);

        _saat.Simdi = Ist(2026, 11, 8, 20, 59);
        Assert.Equal(0, await Bildirimci().TurAsync(Ct));
        _saat.Simdi = Ist(2026, 11, 8, 21, 0);
        Assert.Equal(1, await Bildirimci().TurAsync(Ct));
        Assert.Equal(0, await Bildirimci().TurAsync(Ct));

        var bildirim = await _vt.Db.Bildirimler.AsNoTracking().SingleAsync(Ct);
        Assert.Equal((sahip, "ozet", "/ozet", "2026-W45"), (bildirim.KullaniciId, bildirim.KaynakTuru, bildirim.Rota, bildirim.HedefKimligi));
        Assert.Equal("tok-sahip", Assert.Single(_push.Gonderilenler).Token);
        Assert.Equal("Haftalık özet", BildirimGorunum.KaynakAdi(bildirim.KaynakTuru));
    }

    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public async Task TheNotification_IsNotSent_WhenTurnedOffOrAlreadyOpened(bool kapali)
    {
        await File.WriteAllTextAsync(_anahtar, "{}", Ct);
        await CihazliKullaniciAsync("sahip", SeedData.OwnerRole);
        Is("Bir iş", new DateOnly(2026, 11, 4));
        await _vt.Db.SaveChangesAsync(Ct);
        if (kapali)
            await HaftalikOzetTercihi.BildirimAyarlaAsync(_vt.Db, false, Ct);
        else
            await Gorunum().AcildiAsync(Hafta, Ct);

        Assert.Equal(0, await Bildirimci().TurAsync(Ct));
        Assert.Empty(_push.Gonderilenler);
    }
}

// The summary over HTTP: the /Ozet page, the card on Bugün and /api/ozet.
public sealed partial class HaftalikOzetSayfasiTests(UygulamaFabrikasi uygulama) : IClassFixture<UygulamaFabrikasi>, IDisposable
{
    // Monday 9 November 2026, 10:00: the week 2026-W45 has just ended.
    private static readonly DateTimeOffset Pazartesi = new(2026, 11, 9, 10, 0, 0, TimeSpan.FromHours(3));

    private readonly List<WebApplicationFactory<Program>> _fabrikalar = [];
    private readonly ElleSaat _saat = new(Pazartesi.ToUniversalTime());

    public void Dispose()
    {
        foreach (var f in _fabrikalar)
            f.Dispose();
    }

    private static CancellationToken Ct => TestContext.Current.CancellationToken;

    private async Task<(WebApplicationFactory<Program> Fabrika, Guid IsId)> HazirlaAsync()
    {
        Guid isId;
        await using (var db = uygulama.YeniDb())
        {
            await db.HaftalikOzetAyarlari.ExecuteDeleteAsync(Ct);
            await db.Yapilacaklar.ExecuteDeleteAsync(Ct);
            var y = db.Yapilacaklar.Add(new Yapilacak { Baslik = "Raporu gönder", Gun = new DateOnly(2026, 11, 4) }).Entity;
            await db.SaveChangesAsync(Ct);
            isId = y.Id;
        }

        var fabrika = uygulama.WithWebHostBuilder(b => b.ConfigureTestServices(s => s.AddSingleton<TimeProvider>(_saat)));
        _fabrikalar.Add(fabrika);
        return (fabrika, isId);
    }

    private static async Task<HttpResponseMessage> GonderAsync(
        WebApplicationFactory<Program> fabrika, HttpMethod yontem, string yol, string? eposta, object? govde = null)
    {
        using var istek = new HttpRequestMessage(yontem, yol);
        if (eposta is not null)
        {
            var giris = await fabrika.CreateClient().PostAsJsonAsync("/api/hesap/login", new { email = eposta, password = UygulamaFabrikasi.Parola }, Ct);
            using var json = JsonDocument.Parse(await giris.Content.ReadAsStringAsync(Ct));
            istek.Headers.Authorization = new AuthenticationHeaderValue("Bearer", json.RootElement.GetProperty("accessToken").GetString());
        }

        if (govde is not null)
            istek.Content = JsonContent.Create(govde);
        return await fabrika.CreateClient().SendAsync(istek, Ct);
    }

    [GeneratedRegex("name=\"__RequestVerificationToken\"[^>]*value=\"([^\"]+)\"")]
    private static partial Regex TokenDeseni();

    [Fact]
    public async Task BuguneAl_MovesTheToDoOnce_HoweverOftenItIsPressed()
    {
        var (fabrika, isId) = await HazirlaAsync();
        var tarayici = await WebOturumu.GirisliAsync(fabrika, UygulamaFabrikasi.SahipEposta, Ct);
        var sayfa = await tarayici.GetStringAsync("/Ozet", Ct);
        Assert.Contains("aria-label=\"Bugüne al: Raporu gönder\"", WebUtility.HtmlDecode(sayfa));

        var token = TokenDeseni().Match(sayfa).Groups[1].Value;
        for (var i = 0; i < 2; i++)
        {
            var yanit = await tarayici.PostAsync("/Ozet?handler=BuguneAl&hafta=2026-W45", new FormUrlEncodedContent(
                new Dictionary<string, string> { ["__RequestVerificationToken"] = token, ["id"] = isId.ToString() }), Ct);
            Assert.Equal(HttpStatusCode.Redirect, yanit.StatusCode);
            Assert.Contains("hafta=2026-W45", yanit.Headers.Location!.OriginalString);
        }

        await using var db = uygulama.YeniDb();
        var tek = await db.Yapilacaklar.AsNoTracking().SingleAsync(Ct);
        Assert.Equal((isId, new DateOnly(2026, 11, 9), 1), (tek.Id, tek.Gun, tek.ErtelemeSayisi));
        var buHafta = await WebOturumu.MetinAsync(await tarayici.GetAsync("/Ozet?hafta=2026-W46", Ct), Ct);
        Assert.Contains("1 kez ertelendi", buHafta);
        Assert.DoesNotContain("aria-label=\"Bugüne al", buHafta);
    }

    [Fact]
    public async Task Bugun_ShowsTheWeekIsOverCard_UntilTheSummaryIsOpened()
    {
        var (fabrika, _) = await HazirlaAsync();
        var tarayici = await WebOturumu.GirisliAsync(fabrika, UygulamaFabrikasi.SahipEposta, Ct);

        var bugun = await WebOturumu.MetinAsync(await tarayici.GetAsync("/", Ct), Ct);
        Assert.Contains("Hafta bitti", bugun);
        Assert.Contains("2 Kasım – 8 Kasım özeti hazır", bugun);

        var ozet = await WebOturumu.MetinAsync(await tarayici.GetAsync("/Ozet", Ct), Ct);
        Assert.Contains("Yapılmayanlar", ozet);
        Assert.Contains("0 / 1", ozet);
        // Nothing was done: there is no empty "done" part.
        Assert.DoesNotContain("Yapılanlar", ozet);
        Assert.DoesNotContain("Hafta bitti", await WebOturumu.MetinAsync(await tarayici.GetAsync("/", Ct), Ct));

        Assert.Equal(HttpStatusCode.NotFound, (await tarayici.GetAsync("/Ozet?hafta=2026-W47", Ct)).StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, (await tarayici.GetAsync("/Ozet?hafta=yanlis", Ct)).StatusCode);
        Assert.Contains("Bu hafta için kayıt yok.", await WebOturumu.MetinAsync(await tarayici.GetAsync("/Ozet?hafta=2025-W10", Ct), Ct));
    }

    [Fact]
    public async Task TheApi_GivesTheSameSummary_AndOnlyToTheSahip()
    {
        var (fabrika, isId) = await HazirlaAsync();
        const string sahip = UygulamaFabrikasi.SahipEposta;

        var yanit = await GonderAsync(fabrika, HttpMethod.Get, "/api/ozet", sahip);
        Assert.Equal(HttpStatusCode.OK, yanit.StatusCode);
        using (var json = JsonDocument.Parse(await yanit.Content.ReadAsStringAsync(Ct)))
        {
            var o = json.RootElement;
            Assert.Equal("2026-W45", o.GetProperty("hafta").GetString());
            Assert.Equal(1, o.GetProperty("sayilar").GetProperty("toplamIs").GetInt32());
            Assert.Equal(isId.ToString(), o.GetProperty("yapilmayanlar").GetProperty("isler")[0].GetProperty("id").GetString());
        }

        Assert.Equal(HttpStatusCode.OK, (await GonderAsync(fabrika, HttpMethod.Get, "/api/ozet/2026-W44", sahip)).StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, (await GonderAsync(fabrika, HttpMethod.Get, "/api/ozet/2026-W47", sahip)).StatusCode);
        Assert.Equal(HttpStatusCode.BadRequest, (await GonderAsync(fabrika, HttpMethod.Get, "/api/ozet/kasim", sahip)).StatusCode);

        // Reading opens nothing; saying it was opened does.
        Assert.Equal(HttpStatusCode.OK, (await GonderAsync(fabrika, HttpMethod.Get, "/api/ozet/kart", sahip)).StatusCode);
        Assert.Equal(HttpStatusCode.NoContent, (await GonderAsync(fabrika, HttpMethod.Post, "/api/ozet/2026-W45/acildi", sahip)).StatusCode);
        Assert.Equal(HttpStatusCode.NoContent, (await GonderAsync(fabrika, HttpMethod.Get, "/api/ozet/kart", sahip)).StatusCode);

        Assert.Equal(HttpStatusCode.BadRequest, (await GonderAsync(fabrika, HttpMethod.Put, "/api/ayarlar/haftalik-ozet", sahip, new { })).StatusCode);
        Assert.Equal(HttpStatusCode.OK, (await GonderAsync(fabrika, HttpMethod.Put, "/api/ayarlar/haftalik-ozet", sahip, new { bildirim = false })).StatusCode);
        Assert.Contains("false", await (await GonderAsync(fabrika, HttpMethod.Get, "/api/ayarlar/haftalik-ozet", sahip)).Content.ReadAsStringAsync(Ct));

        foreach (var (yontem, yol, govde) in new (HttpMethod, string, object?)[]
        {
            (HttpMethod.Get, "/api/ozet", null), (HttpMethod.Get, "/api/ozet/2026-W45", null), (HttpMethod.Get, "/api/ozet/kart", null),
            (HttpMethod.Post, "/api/ozet/2026-W45/acildi", null), (HttpMethod.Get, "/api/ayarlar/haftalik-ozet", null),
            (HttpMethod.Put, "/api/ayarlar/haftalik-ozet", new { bildirim = true }),
        })
        {
            Assert.Equal(HttpStatusCode.Forbidden, (await GonderAsync(fabrika, yontem, yol, UygulamaFabrikasi.AsistanEposta, govde)).StatusCode);
            Assert.Equal(HttpStatusCode.Unauthorized, (await GonderAsync(fabrika, yontem, yol, null, govde)).StatusCode);
        }
    }

    [Fact]
    public async Task TheSettingsPage_TurnsTheNotificationOffAndOn()
    {
        var (fabrika, _) = await HazirlaAsync();
        var tarayici = await WebOturumu.GirisliAsync(fabrika, UygulamaFabrikasi.SahipEposta, Ct);
        var token = TokenDeseni().Match(await tarayici.GetStringAsync("/Ayarlar/Brifing", Ct)).Groups[1].Value;

        foreach (var deger in new[] { false, true })
        {
            var yanit = await tarayici.PostAsync("/Ayarlar/Brifing?handler=Ozet", new FormUrlEncodedContent(new Dictionary<string, string>
            {
                ["__RequestVerificationToken"] = token, ["OzetBildirimi"] = deger ? "true" : "false",
            }), Ct);
            Assert.Equal(HttpStatusCode.Redirect, yanit.StatusCode);
            await using var db = uygulama.YeniDb();
            Assert.Equal(deger, (await db.HaftalikOzetAyarlari.AsNoTracking().SingleAsync(Ct)).Bildirim);
        }
    }
}
