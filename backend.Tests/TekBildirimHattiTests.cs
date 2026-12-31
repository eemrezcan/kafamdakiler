using System.Text.Json;
using Kafamdakiler.Aliskanliklar;
using Kafamdakiler.Beyin;
using Kafamdakiler.Bildirimler;
using Kafamdakiler.Data;
using Kafamdakiler.Eylemler;
using Kafamdakiler.Hatirlaticilar;
using Kafamdakiler.Ozet;
using Microsoft.AspNetCore.Identity;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Logging.Abstractions;

namespace Kafamdakiler.Tests;

// The one notification line (reminders and the brain's tasks) end to end on real PostgreSQL: the fake FCM sender, a fake beyin.py as a
// child process, a clock moved by hand. What must not pass silently: a reminder sent twice or never, a stale one that still arrives,
// a task closed by the line, a task silenced by an old question, a notification for someone who may not read it.
public sealed class TekBildirimHattiTests : IAsyncLifetime
{
    private const string Proje = "kitap-kulubu";
    private const string GorevYolu = "projects/kitap-kulubu/gorevler/mobil-gorunum-duzeltmeleri.md";
    private const string Kimlik = "mobil-gorunum-duzeltmeleri";
    private const string Baslik = "Mobil görünüm düzeltmeleri";

    private readonly TestVeritabani _vt = new();
    private readonly SahteBeyin _beyin = new("ok");
    private readonly SahtePushGondericisi _push = new();
    private readonly ElleSaat _saat = new(Ist(2026, 11, 9, 10, 0));
    private readonly string _anahtar = Path.Combine(Path.GetTempPath(), "kd-test-anahtar-" + Guid.NewGuid().ToString("N") + ".json");
    private readonly BildirimHattiAyari _ayar = new();
    private Guid _sahip;

    public async ValueTask InitializeAsync()
    {
        await _vt.InitializeAsync();
        await File.WriteAllTextAsync(_anahtar, "{}", Ct);
        _sahip = await KullaniciEkleAsync("sahip", "tok-sahip", sahip: true);
    }

    public async ValueTask DisposeAsync()
    {
        await _vt.DisposeAsync();
        _beyin.Dispose();
        if (File.Exists(_anahtar))
            File.Delete(_anahtar);
    }

    private static CancellationToken Ct => TestContext.Current.CancellationToken;

    private static DateTimeOffset Ist(int yil, int ay, int gun, int saat, int dakika) =>
        new DateTimeOffset(yil, ay, gun, saat, dakika, 0, TimeSpan.FromHours(3)).ToUniversalTime();

    // Setup

    private PushAyari PushAcik(bool acik = true) => new() { AnahtarDosyasi = acik ? _anahtar : "" };

    private BildirimServisi Servis(AppDbContext db, bool pushAcik = true) => new(db, PushAcik(pushAcik), _push, new PushDurumu(), _saat);

    private async Task<Guid> KullaniciEkleAsync(string ad, string token, bool sahip = false, params string[] izinler)
    {
        var kullanici = new IdentityUser<Guid> { Id = Guid.NewGuid(), UserName = ad, NormalizedUserName = ad.ToUpperInvariant() };
        _vt.Db.Users.Add(kullanici);
        if (sahip)
        {
            var rol = await _vt.Db.Roles.FirstOrDefaultAsync(r => r.Name == SeedData.OwnerRole, Ct);
            if (rol is null)
            {
                rol = new IdentityRole<Guid> { Id = Guid.NewGuid(), Name = SeedData.OwnerRole, NormalizedName = SeedData.OwnerRole.ToUpperInvariant() };
                _vt.Db.Roles.Add(rol);
            }

            _vt.Db.UserRoles.Add(new IdentityUserRole<Guid> { UserId = kullanici.Id, RoleId = rol.Id });
        }

        foreach (var izin in izinler)
            _vt.Db.UserClaims.Add(new IdentityUserClaim<Guid> { UserId = kullanici.Id, ClaimType = AliskanlikPolicies.IzinClaim, ClaimValue = izin });

        _vt.Db.BildirimCihazlari.Add(new BildirimCihazi { KullaniciId = kullanici.Id, Token = token, KayitAni = _saat.Simdi, GuncellemeAni = _saat.Simdi });
        await _vt.Db.SaveChangesAsync(Ct);
        return kullanici.Id;
    }

    private async Task<Hatirlatici> HatirlaticiEkleAsync(
        DateTimeOffset an, string baslik = "İlaç al", HatirlaticiDurumu durum = HatirlaticiDurumu.Acik, DateTimeOffset? erteleAn = null)
    {
        var h = new Hatirlatici
        {
            Baslik = baslik, Gun = DateOnly.FromDateTime(an.UtcDateTime), Tekrar = Tekrar.Yok, Durum = durum, SonrakiAn = an, ErteleAn = erteleAn,
        };
        _vt.Db.Hatirlaticilar.Add(h);
        await _vt.Db.SaveChangesAsync(Ct);
        return h;
    }

    private HatirlaticiBildirimci HatirlaticiTuru(bool pushAcik = true) => new(_vt.Db, Servis(_vt.Db, pushAcik), _saat, _ayar);

    private Task<List<Bildirim>> BildirimlerAsync(string? kaynak = null) =>
        _vt.Db.Bildirimler.AsNoTracking().Where(b => kaynak == null || b.KaynakTuru == kaynak).OrderBy(b => b.OlusmaAni).ToListAsync(Ct);

    // Reminders

    [Fact]
    public async Task ADueReminder_IsSentOnce_AndASecondRoundDoesNotSendTheSameOccurrenceAgain()
    {
        var h = await HatirlaticiEkleAsync(_saat.Simdi.AddMinutes(-1));

        Assert.Equal(1, await HatirlaticiTuru().TurAsync(Ct));
        Assert.Equal(0, await HatirlaticiTuru().TurAsync(Ct));

        var b = Assert.Single(await BildirimlerAsync());
        Assert.Equal(("hatirlatici", "İlaç al", h.Id.ToString(), HatirlaticiBildirimci.Rota), (b.KaynakTuru, b.Baslik, b.HedefKimligi, b.Rota));
        Assert.Equal(HatirlaticiBildirimci.Anahtar(h), b.Anahtar);
        var gonderilen = Assert.Single(_push.Gonderilenler);
        Assert.Equal(("tok-sahip", b.Id), (gonderilen.Token, gonderilen.BildirimId));
    }

    [Fact]
    public async Task AReminderMissedByMoreThanTheDelay_IsSkipped_AndOneMissedByLessIsSent()
    {
        await HatirlaticiEkleAsync(_saat.Simdi.AddMinutes(-16), "Çok eski");
        await HatirlaticiEkleAsync(_saat.Simdi.AddMinutes(-14), "Az eski");

        await HatirlaticiTuru().TurAsync(Ct);

        Assert.Equal(["Az eski"], (await BildirimlerAsync()).Select(b => b.Baslik));
    }

    [Fact]
    public async Task AFutureReminder_ADoneOne_AndAnArchivedOne_AreNotSent()
    {
        await HatirlaticiEkleAsync(_saat.Simdi.AddMinutes(5), "Gelecek");
        await HatirlaticiEkleAsync(_saat.Simdi.AddMinutes(-1), "Yapıldı", HatirlaticiDurumu.Tamam);
        await HatirlaticiEkleAsync(_saat.Simdi.AddMinutes(-1), "Arşiv", HatirlaticiDurumu.Arsiv);

        Assert.Equal(0, await HatirlaticiTuru().TurAsync(Ct));

        Assert.Empty(await BildirimlerAsync());
        Assert.Empty(_push.Gonderilenler);
    }

    [Fact]
    public async Task ASnoozedReminder_IsANewOccurrence_AtTheSnoozeMoment_AndNotBefore()
    {
        var h = await HatirlaticiEkleAsync(_saat.Simdi.AddMinutes(-1));
        await HatirlaticiTuru().TurAsync(Ct);

        // The person snoozes it for an hour: the old moment is no longer the one that counts.
        var kayit = await _vt.Db.Hatirlaticilar.FirstAsync(x => x.Id == h.Id, Ct);
        kayit.ErteleAn = _saat.Simdi.AddHours(1);
        await _vt.Db.SaveChangesAsync(Ct);
        Assert.Equal(0, await HatirlaticiTuru().TurAsync(Ct));

        _saat.Simdi = _saat.Simdi.AddHours(1).AddMinutes(1);
        Assert.Equal(1, await HatirlaticiTuru().TurAsync(Ct));

        var anahtarlar = (await BildirimlerAsync()).Select(b => b.Anahtar).ToList();
        Assert.Equal(2, anahtarlar.Distinct().Count());
    }

    [Fact]
    public async Task WhenEveryDeviceFails_TheOccurrenceIsTriedAgainOnTheNextRound_AndOnlyThenIsItDone()
    {
        await HatirlaticiEkleAsync(_saat.Simdi.AddMinutes(-1));
        _push.Sonuclar["tok-sahip"] = PushSonucu.Hata;

        Assert.Equal(0, await HatirlaticiTuru().TurAsync(Ct));
        Assert.Empty(await BildirimlerAsync());

        _push.Sonuclar["tok-sahip"] = PushSonucu.Gitti;
        Assert.Equal(1, await HatirlaticiTuru().TurAsync(Ct));
        Assert.Equal(0, await HatirlaticiTuru().TurAsync(Ct));

        Assert.Single(await BildirimlerAsync());
        Assert.Equal(2, _push.Gonderilenler.Count);
    }

    [Fact]
    public async Task OnlyTheSahipAndTheHoldersOfTheReadPermission_AreTold()
    {
        await KullaniciEkleAsync("okuyan", "tok-okuyan", sahip: false, HatirlaticiPolicies.Oku);
        await KullaniciEkleAsync("baska-izin", "tok-baska", sahip: false, AliskanlikPolicies.Oku);
        await KullaniciEkleAsync("izinsiz", "tok-izinsiz");
        await HatirlaticiEkleAsync(_saat.Simdi.AddMinutes(-1));

        await HatirlaticiTuru().TurAsync(Ct);

        Assert.Equal(["tok-okuyan", "tok-sahip"], _push.Gonderilenler.Select(g => g.Token).Order());
    }

    [Fact]
    public async Task WithPushOff_NothingIsRecordedAsSent_SoSwitchingItOnStillSendsAReminderThatIsNotTooLate()
    {
        await HatirlaticiEkleAsync(_saat.Simdi.AddMinutes(-2));

        Assert.Equal(0, await HatirlaticiTuru(pushAcik: false).TurAsync(Ct));
        Assert.Empty(await BildirimlerAsync());

        Assert.Equal(1, await HatirlaticiTuru().TurAsync(Ct));
    }

    // The brain's tasks

    private static object Gorev(string oncelik = "yuksek", string yol = GorevYolu, string kimlik = Kimlik, string baslik = Baslik, string? proje = Proje) => new
    {
        yol, kimlik, baslik, durum = "aktif", bitis = "2026-11-08", oncelik, proje, alan = (string?)null, tetik = (string?)null,
        tarihi_gelen = true, gizli = false, kanit = Array.Empty<string>(),
    };

    private void GorevListesi(params object[] gorevler) => _beyin.Cikti("gorev liste", JsonSerializer.Serialize(gorevler));

    private GorevBildirimci GorevTuru() =>
        new(_beyin.Istemci(), _vt.Db, Servis(_vt.Db), _saat, NullLogger<GorevBildirimci>.Instance);

    private EylemServisi Eylemler() => new(
        _vt.Db, new EylemTurleri([new GorevKapatTuru(_beyin.Istemci(), NullLogger<GorevKapatTuru>.Instance)]), _saat, NullLogger<EylemServisi>.Instance);

    private List<string[]> Cagrilar(string ilk, string ikinci) =>
        _beyin.Cagrilar().Select(SahteBeyin.Argumanlar).Where(a => a[0] == ilk && a[1] == ikinci).ToList();

    // The line only reads the list of due tasks (K-0045/m04): no other command of the brain is run, and nothing waits in the queue.
    private async Task YalnizGorevListesiSoruldu()
    {
        Assert.All(_beyin.Cagrilar().Select(SahteBeyin.Argumanlar), a => Assert.Equal(("gorev", "liste"), (a[0], a[1])));
        Assert.Empty(await _vt.Db.Eylemler.AsNoTracking().ToListAsync(Ct));
    }

    [Fact]
    public async Task ALowPriorityTask_IsNeverNotified()
    {
        GorevListesi(Gorev("dusuk"), Gorev("orta", yol: "projects/kitap-kulubu/gorevler/b.md", kimlik: "b", baslik: "B işi"));

        var ozet = await GorevTuru().TurAsync(Ct);

        Assert.Equal(new GorevTuruOzeti(true), ozet);
        Assert.Empty(await BildirimlerAsync());
        Assert.Empty(_push.Gonderilenler);
        await YalnizGorevListesiSoruldu();
    }

    [Fact]
    public async Task AHighPriorityTask_IsOnlyRemindedOnce_AndNotAgainTheSameDay()
    {
        GorevListesi(Gorev());

        var ilk = await GorevTuru().TurAsync(Ct);
        _saat.Simdi = _saat.Simdi.AddHours(5);
        var ikinci = await GorevTuru().TurAsync(Ct);

        Assert.Equal(1, ilk.Hatirlatilan);
        Assert.Equal(0, ikinci.Hatirlatilan);
        var b = Assert.Single(await BildirimlerAsync());
        Assert.Equal(("gorev", Baslik, "/", Proje), (b.KaynakTuru, b.Baslik, b.Rota, b.HedefKimligi));
        await YalnizGorevListesiSoruldu();
    }

    [Fact]
    public async Task TheNextDay_TheTaskIsRemindedAgain()
    {
        GorevListesi(Gorev());

        await GorevTuru().TurAsync(Ct);
        _saat.Simdi = _saat.Simdi.AddDays(1);
        await GorevTuru().TurAsync(Ct);

        Assert.Equal(2, (await BildirimlerAsync("gorev")).Count);
    }

    [Fact]
    public async Task ATaskWithoutAProject_IsRemindedToo()
    {
        GorevListesi(Gorev(yol: "spor/gorevler/kosu.md", kimlik: "kosu-programi-hazirla", baslik: "Koşu programı hazırla", proje: null));

        var ozet = await GorevTuru().TurAsync(Ct);

        Assert.Equal(1, ozet.Hatirlatilan);
        var b = Assert.Single(await BildirimlerAsync("gorev"));
        Assert.Equal("/", b.Rota);
    }

    [Fact]
    public async Task HiddenTasksAndTheClosedFolders_AreNeverNotified()
    {
        GorevListesi(
            new { yol = GorevYolu, kimlik = Kimlik, baslik = "Gizli", oncelik = "yuksek", gizli = true },
            Gorev(yol: "kisisel/gorevler/a.md", kimlik: "a", baslik: "Kişisel"),
            Gorev(yol: "finans/gorevler/b.md", kimlik: "b", baslik: "Finans"));

        var ozet = await GorevTuru().TurAsync(Ct);

        Assert.Equal(new GorevTuruOzeti(true), ozet);
        Assert.Empty(_push.Gonderilenler);
    }

    [Fact]
    public async Task AGorevKapatSuggestionLeftFromBefore_DoesNotSilenceTheTask()
    {
        var oneri = await Eylemler().OnerAsync(new EylemOnerisi(
            GorevKapatTuru.Anahtar, JsonSerializer.SerializeToElement(new GorevKapatYuku(GorevYolu, "onay:dogrulama-2026-11-08"), JsonSerializerOptions.Web),
            $"Görevi kapat: {Baslik}", "dogrulama", DisKaynak: true, Gerekce: "eski", Guven: 0.5), Ct);
        Assert.True(oneri.Basarili, oneri.Mesaj);
        GorevListesi(Gorev());

        var ozet = await GorevTuru().TurAsync(Ct);

        Assert.Equal(1, ozet.Hatirlatilan);
        Assert.Single(await BildirimlerAsync("gorev"));
        Assert.Equal(EylemDurumu.Bekliyor, (await _vt.Db.Eylemler.AsNoTracking().SingleAsync(Ct)).Durum);
    }

    [Fact]
    public async Task OnlyTheSahipAndTheHoldersOfTheBrainReadPermission_AreRemindedOfATask()
    {
        await KullaniciEkleAsync("okuyan", "tok-okuyan", sahip: false, BeyinPolicies.Oku);
        await KullaniciEkleAsync("izinsiz", "tok-izinsiz");
        GorevListesi(Gorev());

        var ozet = await GorevTuru().TurAsync(Ct);

        Assert.Equal(2, ozet.Hatirlatilan);
        Assert.Equal(["tok-okuyan", "tok-sahip"], _push.Gonderilenler.Select(g => g.Token).Order());
    }

    [Fact]
    public async Task WhenTheBrainDoesNotAnswer_TheRoundSaysItDidNotRead()
    {
        _beyin.Mod = "hata";

        Assert.False((await GorevTuru().TurAsync(Ct)).Okundu);
        Assert.Empty(await BildirimlerAsync());
    }

    // The "gorev-kapat" kind: nothing on the server makes one any more, one from before is still applied and undone.

    private async Task<EylemSonucu> KapatAsync(EylemServisi eylemler)
    {
        var oneri = await eylemler.OnerAsync(new EylemOnerisi(GorevKapatTuru.Anahtar,
            JsonSerializer.SerializeToElement(new GorevKapatYuku(GorevYolu, "commit:a1b2c3d4e5f6"), JsonSerializerOptions.Web),
            $"Görev kapatıldı: {Baslik}", "dogrulama", DisKaynak: false, Gerekce: "test", Guven: 1.0), Ct);
        return await eylemler.UygulaAsync(oneri.Eylem!.Id, null, kullanici: null, Ct);
    }

    private void BitmisGorev(string kanit) => _beyin.Cikti("gorev liste", JsonSerializer.Serialize(new[]
    {
        new { yol = GorevYolu, kimlik = Kimlik, baslik = Baslik, durum = "bitti", kanit = new[] { kanit } },
    }));

    private void BeyinKomutlari()
    {
        const string Cevap = """{"yol": "projects/kitap-kulubu/gorevler/mobil-gorunum-duzeltmeleri.md", "kimlik": "mobil-gorunum-duzeltmeleri", "degisen": ["durum"]}""";
        _beyin.Cikti("gorev bitir", Cevap);
        _beyin.Cikti("gorev guncelle", Cevap);
    }

    [Fact]
    public async Task GorevKapat_ClosesTheTaskWithItsProof_AndTheCloseCanBeUndone()
    {
        BeyinKomutlari();
        var eylemler = Eylemler();

        var sonuc = await KapatAsync(eylemler);

        Assert.True(sonuc.Basarili, sonuc.Mesaj);
        var bitir = Assert.Single(Cagrilar("gorev", "bitir"));
        Assert.Contains("--kanit=commit:a1b2c3d4e5f6", bitir);
        Assert.Equal(GorevYolu, bitir[^1]);

        BitmisGorev("commit:a1b2c3d4e5f6");
        var geriAlma = await eylemler.GeriAlAsync(sonuc.Eylem!.Id, kullanici: null, Ct);

        Assert.True(geriAlma.Basarili, geriAlma.Mesaj);
        var guncelle = Assert.Single(Cagrilar("gorev", "guncelle"));
        Assert.Contains("--durum=aktif", guncelle);
        Assert.Equal(GorevYolu, guncelle[^1]);
    }

    [Fact]
    public async Task GorevKapat_AnUndoDoesNotReopenATaskThatIsNoLongerClosedByThatProof()
    {
        BeyinKomutlari();
        var eylemler = Eylemler();
        var sonuc = await KapatAsync(eylemler);

        // The person has reopened it and closed it again with a proof of their own.
        BitmisGorev("https://example.test/pr/1");
        await eylemler.GeriAlAsync(sonuc.Eylem!.Id, kullanici: null, Ct);

        Assert.Empty(Cagrilar("gorev", "guncelle"));
    }

    // The timer

    [Theory]
    [InlineData(8, 59, null)]
    [InlineData(9, 0, 9)]
    [InlineData(9, 29, 9)]
    [InlineData(9, 30, null)]
    [InlineData(14, 10, 14)]
    [InlineData(19, 5, 19)]
    [InlineData(23, 0, null)]
    public void TheTaskRound_RunsOnlyInsideTheWindowOfTheSetHours(int saat, int dakika, int? beklenen)
    {
        var vakit = BildirimZamanlayici.GorevSaati(new BildirimHattiAyari(), Ist(2026, 11, 9, saat, dakika));

        Assert.Equal(beklenen, vakit?.Saat.Hour);
    }

    private BildirimZamanlayici Zamanlayici()
    {
        var servisler = new ServiceCollection();
        servisler.AddLogging();
        servisler.AddScoped(_ => _vt.YeniDb());
        servisler.AddSingleton(PushAcik());
        servisler.AddSingleton<IPushGondericisi>(_push);
        servisler.AddSingleton<PushDurumu>();
        servisler.AddSingleton<TimeProvider>(_saat);
        servisler.AddSingleton(_ayar);
        servisler.AddSingleton(_beyin.Istemci());
        servisler.AddSingleton<EylemTurleri>(sp => new EylemTurleri([new GorevKapatTuru(sp.GetRequiredService<BeyinIstemcisi>(), NullLogger<GorevKapatTuru>.Instance)]));
        servisler.AddScoped<EylemServisi>();
        servisler.AddScoped<BildirimServisi>();
        servisler.AddScoped<HatirlaticiBildirimci>();
        servisler.AddScoped<GorevBildirimci>();
        servisler.AddScoped<HaftalikOzetGorunumu>();
        servisler.AddScoped<HaftalikOzetBildirimci>();
        var saglayici = servisler.BuildServiceProvider();
        return new BildirimZamanlayici(saglayici.GetRequiredService<IServiceScopeFactory>(), _ayar, _saat, NullLogger<BildirimZamanlayici>.Instance);
    }

    [Fact]
    public async Task TheTimer_LooksAtTheTasksOnceForEachSetHour_AndAgainForTheNextHourAndDay()
    {
        GorevListesi();
        var zamanlayici = Zamanlayici();

        _saat.Simdi = Ist(2026, 11, 9, 9, 5);
        await zamanlayici.TurAsync(Ct);
        await zamanlayici.TurAsync(Ct);
        Assert.Single(Cagrilar("gorev", "liste"));

        _saat.Simdi = Ist(2026, 11, 9, 11, 0);
        await zamanlayici.TurAsync(Ct);
        Assert.Single(Cagrilar("gorev", "liste"));

        _saat.Simdi = Ist(2026, 11, 9, 14, 5);
        await zamanlayici.TurAsync(Ct);
        Assert.Equal(2, Cagrilar("gorev", "liste").Count);

        _saat.Simdi = Ist(2026, 11, 10, 9, 5);
        await zamanlayici.TurAsync(Ct);
        Assert.Equal(3, Cagrilar("gorev", "liste").Count);
    }

    [Fact]
    public async Task TheTimer_WhenTheBrainDoesNotAnswer_KeepsTheHourOpen_UntilItDoes()
    {
        var zamanlayici = Zamanlayici();
        _saat.Simdi = Ist(2026, 11, 9, 9, 1);

        _beyin.Mod = "hata";
        await zamanlayici.TurAsync(Ct);
        _saat.Simdi = Ist(2026, 11, 9, 9, 2);
        await zamanlayici.TurAsync(Ct);
        Assert.Equal(2, Cagrilar("gorev", "liste").Count);

        GorevListesi();
        _saat.Simdi = Ist(2026, 11, 9, 9, 3);
        await zamanlayici.TurAsync(Ct);
        await zamanlayici.TurAsync(Ct);
        Assert.Equal(3, Cagrilar("gorev", "liste").Count);
    }

    [Fact]
    public async Task TheTimer_SendsADueReminderOnItsMinuteRound_WithoutWaitingForATaskHour()
    {
        await HatirlaticiEkleAsync(Ist(2026, 11, 9, 11, 59));
        _saat.Simdi = Ist(2026, 11, 9, 12, 0);
        var zamanlayici = Zamanlayici();

        await zamanlayici.TurAsync(Ct);
        _saat.Simdi = Ist(2026, 11, 9, 12, 1);
        await zamanlayici.TurAsync(Ct);

        Assert.Single(_push.Gonderilenler);
        Assert.Empty(Cagrilar("gorev", "liste"));
    }
}
