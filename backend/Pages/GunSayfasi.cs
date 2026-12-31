using System.ComponentModel.DataAnnotations;
using System.Globalization;
using Kafamdakiler.Aliskanliklar;
using Kafamdakiler.Beyin;
using Kafamdakiler.Bildirimler;
using Kafamdakiler.Data;
using Kafamdakiler.Hatirlaticilar;
using Kafamdakiler.Yapilacaklar;
using Microsoft.AspNetCore.Http.HttpResults;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;

namespace Kafamdakiler.Pages;

// The reminder part of the forms (K-0024): the same words as the reminder itself. Bound from `h.*` fields.
public class HatirlaticiFormu
{
    // The checkbox of "Hatırlatıcı kur" on the new-item form.
    public bool Var { get; set; }

    public string? Saat { get; set; }

    public string? Tekrar { get; set; }

    public List<string>? Gunler { get; set; }

    public int OnceGun { get; set; }

    public bool Acil { get; set; }

    public bool Israrli { get; set; }
}

// The question a tick asks on a task's item (_TikSorusu): the id of the popover and the item's title.
public record TikSorusuModeli(string Kimlik, string Baslik);

// The new-item form (K-0024, §4). Bound from `yeni.*` fields. `Oncelik` is yuksek, normal or dusuk (empty: the tied task's, else normal);
// `GorevKimligi` is the brain task it is tied to (empty: none).
public class YeniOgeFormu
{
    public string? Baslik { get; set; }

    // The day it goes to (yyyy-MM-dd); empty: the day of the page.
    public string? Gun { get; set; }

    public string? Saat { get; set; }

    public int? TahminDk { get; set; }

    public string? Oncelik { get; set; }

    public string? GorevKimligi { get; set; }
}

// The edit form of one to-do. Bound from `d.*` fields; every field is replaced as given (an empty hour or estimate clears it).
public class DuzenleFormu
{
    public string? Baslik { get; set; }

    public string? Saat { get; set; }

    public int? TahminDk { get; set; }

    public int? SureDk { get; set; }

    public string? Oncelik { get; set; }

    public string? Proje { get; set; }

    // The day it moves to (yyyy-MM-dd); empty: it stays.
    public string? Gun { get; set; }
}

// What the drag of a block on the hour-by-hour view sends: the to-do, its new hour (HH:mm) and/or its new estimate in minutes.
public class SaatGirdisi
{
    public string? Kimlik { get; set; }

    public string? Saat { get; set; }

    public int? TahminDk { get; set; }
}

// What the two day pages (Bugün and Takvim) share: the writes of one list row (done, carry over, note, split, the reminder of an item)
// and the new-item form. Every write goes to the same code as the API (GunIslemleri, BeyinYazma, HatirlaticiIslemleri), so the chain between
// a task and its reminder (HatirlaticiZinciri) runs from the web as it does from the phone. Writes are not tied to the request: a closed
// tab must not leave one half done. A form says where it came from (`donus`, a local address) and the write goes back there.
public abstract class GunSayfasi(
    BeyinIstemcisi beyin, ILogger<BeyinIstemcisi> gunluk, GunGorunumuServisi gunServisi, GunIslemleri islemler, AppDbContext db,
    HatirlaticiAyari hatirlaticiAyari, TimeProvider saat)
    : BeyinSayfasi(beyin, gunluk)
{
    protected GunIslemleri Islemler => islemler;

    private static readonly string[] SaatBicimleri = ["HH:mm", "H:mm", "HH:mm:ss"];

    // Today by the brain's day-turn rule (05:00), not by the calendar.
    public DateOnly Bugun { get; } = GunSiniri.Bugun(saat.GetUtcNow());

    [BindProperty(Name = "donus")]
    public string? Donus { get; set; }

    [BindProperty(Name = "h")]
    public HatirlaticiFormu H { get; set; } = new();

    [BindProperty(Name = "yeni")]
    public YeniOgeFormu Yeni { get; set; } = new();

    [BindProperty(Name = "d")]
    public DuzenleFormu D { get; set; } = new();

    // The brain's open tasks the new-item form may tie a to-do to (empty when the brain is off or unreadable).
    public List<AcikGorevDto> AcikGorevler { get; protected set; } = [];

    // Nothing here may stop the page.
    protected async Task BeyinListeleriniYukleAsync(GunGorunumuDto? gorunum, CancellationToken ct)
    {
        if (gorunum?.Kaynaklar.Plan != "tamam")
            return;

        try
        {
            var gorevler = (await BeyinOkuma.AcikGorevlerAl(Istemci, Gunluk, ct)).Veri ?? [];
            // The list shows the project's title, not its id.
            var adlar = await YapilacakYardimcisi.ProjeAdlariAsync(Istemci, Gunluk, gorevler.Select(g => g.Proje), ct);
            AcikGorevler = gorevler.Select(g => g.Proje is not null && adlar.TryGetValue(g.Proje, out var ad) ? g with { Proje = ad } : g).ToList();
        }
        catch (Exception e) when (e is not OperationCanceledException)
        {
            Gunluk.LogError(e, "The brain lists of the day page failed.");
        }
    }

    protected Guid? KullaniciId => BildirimEndpoints.KullaniciId(User);

    protected GunGorunumuServisi GunServisi => gunServisi;

    protected AppDbContext Db => db;

    protected HatirlaticiAyari HatirlaticiAyari => hatirlaticiAyari;

    protected TimeProvider Saat => saat;

    protected override IActionResult DonusSonucu() =>
        Donus is { Length: > 0 } adres && Url.IsLocalUrl(adres) ? LocalRedirect(adres) : RedirectToPage();

    // The day a form names (`bugun` or an empty value is today). Null with the message set when it is not a date.
    protected DateOnly? GunBul(string? tarih)
    {
        if (GunEndpoints.GunCoz(string.IsNullOrWhiteSpace(tarih) ? "bugun" : tarih.Trim(), saat) is { } gun)
            return gun;

        YazmaHatasi = "Tarih yyyy-MM-dd biçiminde olmalı.";
        return null;
    }

    protected IActionResult Reddet(string mesaj)
    {
        YazmaHatasi = mesaj;
        return DonusSonucu();
    }

    // "Yaptım" on any row (m:, g:, h:); the same call as POST /api/gun/{tarih}/yaptim, chain included.
    public async Task<IActionResult> OnPostYaptimAsync(string? tarih, string? kimlik, bool geri, int? sureDk, TikSecimi? secim = null)
    {
        if (GunBul(tarih) is not { } gun)
            return DonusSonucu();
        if (GunEndpoints.Ayir(kimlik?.Trim() ?? "") is not { } parca || parca.Onek == 'e')
            return Reddet("Bu öğe için yaptım yok.");
        if (parca.Onek == 'g' && geri)
            return Reddet("Biten görev buradan yeniden açılamaz.");
        if (parca.Onek == 'h' && !Guid.TryParse(parca.Deger, out _))
            return Reddet("Hatırlatıcı kimliği geçerli değil.");

        if (sureDk is < 1 or > 1440)
            return Reddet("Gerçek süre 1 ile 1440 dakika arasında olmalı.");

        var yanit = await islemler.YaptimAsync(gun, parca.Onek, parca.Deger, kimlik!.Trim(), geri, KullaniciId, CancellationToken.None, geri ? null : sureDk, secim);
        var sonuc = Don(yanit, geri ? "Yeniden açıldı" : secim == TikSecimi.Bugunluk ? "Bugünlük kapandı; görev açık" : "Yapıldı");
        if (yanit.Basarili && yanit.Veri is YaptimYanitiDto { } dto)
        {
            // What was done stays done; a step of the chain that did not go through is said, never hidden.
            if (dto.ZincirHatasi is { } hata)
                YazmaHatasi = hata;
            else if (dto.Zincir.Count > 0)
                Bildirim = $"Yapıldı; bağlı {dto.Zincir.Count} iş de kapandı";
        }

        return sonuc;
    }


    private static bool OncelikCoz(string? metin, out Oncelik oncelik)
    {
        oncelik = Oncelik.Normal;
        return metin?.Trim().ToLowerInvariant() switch
        {
            "yuksek" => (oncelik = Oncelik.Yuksek) == Oncelik.Yuksek,
            "normal" => true,
            "dusuk" => (oncelik = Oncelik.Dusuk) == Oncelik.Dusuk,
            _ => false,
        };
    }

    private bool SaatCoz(string? metin, string alan, out TimeOnly? saatDegeri)
    {
        saatDegeri = null;
        if (string.IsNullOrWhiteSpace(metin))
            return true;
        if (TimeOnly.TryParseExact(metin.Trim(), SaatBicimleri, CultureInfo.InvariantCulture, DateTimeStyles.None, out var s))
        {
            saatDegeri = s;
            return true;
        }

        YazmaHatasi = $"{alan} SS:DD biçiminde olmalı.";
        return false;
    }

    // "Düzenle" on a to-do (`m:<guid>`): the same call as PUT /api/gun/{tarih}/ogeler/{kimlik}.
    public async Task<IActionResult> OnPostDuzenleAsync(string? tarih, string? kimlik)
    {
        if (GunBul(tarih) is not { } gun)
            return DonusSonucu();
        if (GunEndpoints.YapilacakKimligi(kimlik?.Trim() ?? "") is not { } parca)
            return Reddet("Yalnız yapılacak düzenlenir.");
        if (!SaatCoz(D.Saat, "Saat", out var saatDegeri))
            return DonusSonucu();

        var girdi = new DuzenleGirdisi { Baslik = D.Baslik, Saat = saatDegeri, TahminDk = D.TahminDk, SureDk = D.SureDk, Proje = D.Proje };
        if (!string.IsNullOrWhiteSpace(D.Oncelik))
        {
            if (!OncelikCoz(D.Oncelik, out var oncelik))
                return Reddet("Öncelik yüksek, normal ya da düşük olmalı.");
            girdi.Oncelik = oncelik;
        }

        if (Dogrula(girdi) is { } hata)
            return Reddet(hata);

        // The day is read before anything is written, so a bad one leaves the to-do as it was.
        if (!GunSec(D.Gun, gun, out var hedef))
            return DonusSonucu();

        var yanit = await islemler.DuzenleAsync(parca.Deger, girdi, CancellationToken.None);
        // Another day is the same move as "devret", to the chosen one.
        if (yanit.Basarili && hedef != gun)
            yanit = await islemler.DevretAsync(gun, parca.Onek, parca.Deger, kimlik!.Trim(), KullaniciId, CancellationToken.None, hedef);
        return Don(yanit, "Kaydedildi");
    }

    public async Task<IActionResult> OnPostSilAsync(string? tarih, string? kimlik)
    {
        if (GunBul(tarih) is null)
            return DonusSonucu();
        if (GunEndpoints.YapilacakKimligi(kimlik?.Trim() ?? "") is not { } parca)
            return Reddet("Yalnız yapılacak silinir.");

        return Don(await islemler.SilAsync(parca.Deger, CancellationToken.None), "Silindi");
    }

    // The day a form chose; `varsayilan` when it chose none. False with the message set when it is not a date.
    private bool GunSec(string? metin, DateOnly varsayilan, out DateOnly secilen)
    {
        secilen = varsayilan;
        if (string.IsNullOrWhiteSpace(metin))
            return true;
        if (GunBul(metin) is not { } okunan)
            return false;

        secilen = okunan;
        return true;
    }

    // "Bugüne çek" on a late task: it becomes a to-do of the day, tied to the task (POST /api/gun/{tarih}/bugune-cek).
    public async Task<IActionResult> OnPostBugunCekAsync(string? tarih, string? gorev)
    {
        if (GunBul(tarih) is not { } gun)
            return DonusSonucu();

        var girdi = new BugunCekGirdisi { GorevKimligi = gorev?.Trim() };
        if (Dogrula(girdi) is { } hata)
            return Reddet(hata);

        return Don(await islemler.BugunCekAsync(gun, girdi, CancellationToken.None), "Bugüne çekildi");
    }

    // The two calls the drag makes (fetch with the antiforgery header, a JSON body); they answer JSON, never a redirect.
    // "Sira": the order of the day's hourless to-dos. Same call as PUT /api/gun/{tarih}/sira.
    public async Task<IActionResult> OnPostSiraAsync(string? tarih, [FromBody] SiraGirdisi? girdi)
    {
        if (GunBul(tarih) is not { } gun)
            return JsonHata(YazmaHatasi!);
        if (girdi is null)
            return JsonHata("Kimlikler zorunlu.");
        if (Dogrula(girdi) is { } hata)
            return JsonHata(hata);

        return JsonYanit(await islemler.SiralaAsync(gun, girdi, KullaniciId, CancellationToken.None));
    }

    // "Saat": a block moved to another hour (`saat`) or pulled to another length (`tahminDk`), or an hourless to-do dropped on the grid (both).
    public async Task<IActionResult> OnPostSaatAsync(string? tarih, [FromBody] SaatGirdisi? girdi)
    {
        if (GunBul(tarih) is null)
            return JsonHata(YazmaHatasi!);
        if (girdi is null || GunEndpoints.YapilacakKimligi(girdi.Kimlik?.Trim() ?? "") is not { } parca)
            return JsonHata("Yalnız yapılacak taşınır.");
        if (girdi.Saat is null && girdi.TahminDk is null)
            return JsonHata("Saat ya da süre verilmeli.");
        if (!SaatCoz(girdi.Saat, "Saat", out var yeniSaat))
            return JsonHata(YazmaHatasi!);
        if (girdi.TahminDk is < 1 or > 720)
            return JsonHata("Tahmin 1 ile 720 dakika arasında olmalı.");

        var y = await Db.Yapilacaklar.AsNoTracking().FirstOrDefaultAsync(x => x.Id == Guid.Parse(parca.Deger));
        if (y is null)
            return JsonHata("Yapılacak bulunamadı.", StatusCodes.Status404NotFound);
        if (y.Durum == YapilacakDurumu.Yapildi)
            return JsonHata("Biten iş taşınmaz.", StatusCodes.Status409Conflict);

        // The edit call replaces what it is given, so the other fields go back as they are.
        var duzenle = new DuzenleGirdisi
        {
            Baslik = y.Baslik, Saat = yeniSaat ?? y.Saat, TahminDk = girdi.TahminDk ?? y.TahminDk, SureDk = y.GercekSureDk, Proje = y.Proje, Oncelik = y.Oncelik,
        };
        return JsonYanit(await islemler.DuzenleAsync(parca.Deger, duzenle, CancellationToken.None));
    }

    private JsonResult JsonHata(string mesaj, int durum = StatusCodes.Status400BadRequest) =>
        new(new { tamam = false, mesaj }) { StatusCode = durum };

    private JsonResult JsonYanit(YazmaYaniti yanit)
    {
        if (yanit.Basarili)
            return new JsonResult(new { tamam = true });

        var mesaj = yanit.Alanlar is not null
            ? string.Join(" ", yanit.Alanlar.Values.SelectMany(m => m))
            : yanit.Ayrinti ?? yanit.Baslik ?? "İşlem yapılamadı.";
        return JsonHata(mesaj, yanit.Durum);
    }

    // "Devret": a plan item goes to the next day, a task becomes an item of the next day, a reminder is snoozed to tomorrow.
    public async Task<IActionResult> OnPostDevretAsync(string? tarih, string? kimlik)
    {
        if (GunBul(tarih) is not { } gun)
            return DonusSonucu();
        if (GunEndpoints.Ayir(kimlik?.Trim() ?? "") is not { } parca || parca.Onek == 'e')
            return Reddet("Bu öğe devredilemez.");

        if (parca.Onek == 'h' && !Guid.TryParse(parca.Deger, out _))
            return Reddet("Hatırlatıcı kimliği geçerli değil.");

        // One rule for the three kinds (m:, g:, h:), the same call as POST /api/gun/{tarih}/devret.
        var yanit = await islemler.DevretAsync(gun, parca.Onek, parca.Deger, kimlik!.Trim(), KullaniciId, CancellationToken.None);
        return Don(yanit, parca.Onek == 'h' ? "Yarına ertelendi" : "Ertesi güne devredildi");
    }


    public async Task<IActionResult> OnPostHatirlaticiKurAsync(string? tarih, string? kimlik)
    {
        if (GunBul(tarih) is not { } gun)
            return DonusSonucu();
        if (GunEndpoints.OgeKimligi(kimlik?.Trim() ?? "") is not { } parca)
            return Reddet("Hatırlatıcı yalnız plan maddesine ya da göreve kurulur.");
        if (HatirlaticiDto() is not { } dto)
            return DonusSonucu();

        return Sonuc(await islemler.HatirlaticiKurAsync(gun, kimlik!.Trim(), parca, dto, KullaniciId, CancellationToken.None), "Hatırlatıcı kuruldu");
    }

    public async Task<IActionResult> OnPostHatirlaticiDegistirAsync(string? tarih, string? kimlik)
    {
        if (GunBul(tarih) is not { } gun)
            return DonusSonucu();
        if (GunEndpoints.OgeKimligi(kimlik?.Trim() ?? "") is not { } parca)
            return Reddet("Hatırlatıcı yalnız plan maddesine ya da göreve kurulur.");
        if (HatirlaticiDto() is not { } dto)
            return DonusSonucu();

        return Sonuc(await islemler.HatirlaticiDegistirAsync(gun, parca, dto, CancellationToken.None), "Hatırlatıcı güncellendi");
    }

    public async Task<IActionResult> OnPostHatirlaticiKaldirAsync(string? tarih, string? kimlik)
    {
        if (GunBul(tarih) is not { } gun)
            return DonusSonucu();
        if (GunEndpoints.OgeKimligi(kimlik?.Trim() ?? "") is not { } parca)
            return Reddet("Hatırlatıcı yalnız plan maddesine ya da göreve kurulur.");

        return Sonuc(await islemler.HatirlaticiKaldirAsync(gun, parca, CancellationToken.None), "Hatırlatıcı kaldırıldı");
    }

    // The new-item form: a line on the day's plan and, when asked, its reminder.
    public async Task<IActionResult> OnPostEkleAsync(string? tarih)
    {
        if (GunBul(tarih) is not { } sayfaGunu || !GunSec(Yeni.Gun, sayfaGunu, out var gun))
            return DonusSonucu();

        TimeOnly? saatDegeri = null;
        if (!string.IsNullOrWhiteSpace(Yeni.Saat))
        {
            if (!TimeOnly.TryParseExact(Yeni.Saat.Trim(), SaatBicimleri, CultureInfo.InvariantCulture, DateTimeStyles.None, out var s))
                return Reddet("Saat SS:DD biçiminde olmalı.");
            saatDegeri = s;
        }

        var girdi = new YeniOgeGirdisi
        {
            Baslik = Yeni.Baslik,
            Saat = saatDegeri,
            TahminDk = Yeni.TahminDk,
            GorevKimligi = string.IsNullOrWhiteSpace(Yeni.GorevKimligi) ? null : Yeni.GorevKimligi.Trim(),
        };
        if (!string.IsNullOrWhiteSpace(Yeni.Oncelik))
        {
            if (!OncelikCoz(Yeni.Oncelik, out var oncelik))
                return Reddet("Öncelik yüksek, normal ya da düşük olmalı.");
            girdi.Oncelik = oncelik;
        }

        if (H.Var)
        {
            if (HatirlaticiDto() is not { } dto)
                return DonusSonucu();
            girdi.Hatirlatici = dto;
        }

        if (Dogrula(girdi) is { } hata)
            return Reddet(hata);

        return Don(await islemler.OgeEkleAsync(gun, girdi, KullaniciId, CancellationToken.None), "Eklendi");
    }

    // The reminder fields as the API's own body, checked by the same rules. Null with the message set when they do not hold.
    private OgeHatirlaticiDto? HatirlaticiDto()
    {
        TimeOnly? saatDegeri = null;
        if (!string.IsNullOrWhiteSpace(H.Saat))
        {
            if (!TimeOnly.TryParseExact(H.Saat.Trim(), SaatBicimleri, CultureInfo.InvariantCulture, DateTimeStyles.None, out var s))
            {
                YazmaHatasi = "Hatırlatıcı saati SS:DD biçiminde olmalı.";
                return null;
            }

            saatDegeri = s;
        }

        var tekrar = Tekrar.Yok;
        if (!string.IsNullOrWhiteSpace(H.Tekrar) && (!Enum.TryParse(H.Tekrar, true, out tekrar) || !Enum.IsDefined(tekrar)))
        {
            YazmaHatasi = "Tekrar yok, gunluk, haftalik, aylik ya da yillik olmalı.";
            return null;
        }

        List<Gunler>? gunler = null;
        if (tekrar == Tekrar.Haftalik && H.Gunler is { Count: > 0 } secilen)
        {
            gunler = [];
            foreach (var ad in secilen)
            {
                if (!Enum.TryParse<Gunler>(ad, true, out var gun) || gun == Gunler.Yok || !Enum.IsDefined(gun))
                {
                    YazmaHatasi = "Gün listesi yalnız pzt, sal, car, per, cum, cmt, paz içerebilir.";
                    return null;
                }

                if (!gunler.Contains(gun))
                    gunler.Add(gun);
            }
        }

        var dto = new OgeHatirlaticiDto
        {
            Saat = saatDegeri, Tekrar = tekrar, Gunler = gunler, Acil = H.Acil, Israrli = H.Israrli, OnceGun = H.OnceGun,
        };
        if (Dogrula(dto) is { } hata)
        {
            YazmaHatasi = hata;
            return null;
        }

        return dto;
    }

    private static string? Dogrula(object nesne)
    {
        var sonuclar = new List<ValidationResult>();
        return Validator.TryValidateObject(nesne, new ValidationContext(nesne), sonuclar, validateAllProperties: true)
            ? null
            : string.Join(" ", sonuclar.Select(s => s.ErrorMessage));
    }

    // What the reminder shortcuts of the day service answer (they are minimal-API results), as a message and a redirect.
    private IActionResult Sonuc(IResult sonuc, string basari)
    {
        if (sonuc is IStatusCodeHttpResult { StatusCode: >= 200 and < 300 })
        {
            Bildirim = basari;
            return DonusSonucu();
        }

        YazmaHatasi = sonuc switch
        {
            ProblemHttpResult { ProblemDetails: HttpValidationProblemDetails dogrulama } => string.Join(" ", dogrulama.Errors.Values.SelectMany(m => m)),
            ProblemHttpResult sorun => sorun.ProblemDetails.Detail ?? sorun.ProblemDetails.Title ?? "İşlem yapılamadı.",
            IStatusCodeHttpResult { StatusCode: StatusCodes.Status404NotFound } => "Bu öğenin açık bir hatırlatıcısı yok.",
            _ => "İşlem yapılamadı.",
        };
        return DonusSonucu();
    }
}
