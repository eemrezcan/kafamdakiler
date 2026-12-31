using System.ComponentModel.DataAnnotations;
using Kafamdakiler.Data;
using Kafamdakiler.Dosyalar;
using Kafamdakiler.Eylemler;
using Kafamdakiler.Yakalamalar;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;

namespace Kafamdakiler.Pages.Yakala;

// One capture as its row shows it, with the suggestions that wait and the ones that could not be set up (hidden ones already left out).
public record YakalamaSatiri(Yakalama Yakalama, List<Eylem> Bekleyen, List<Eylem> Hatali)
{
    public bool Okunuyor =>
        Yakalama.Durum == YakalamaDurumu.Bekliyor && Yakalama.Okuma == YakalamaOkumasi.Bekliyor && Yakalama.ClaudeBaksin;
}

// What was typed into "Düzenle" when the change was refused.
public record DuzenlemeDenemesi(Guid Id, string Metin, bool ClaudeBaksin);

// The capture screen (K-0047): the box on top, the list under it. The writes are YakalamaIslemleri and EylemServisi, the same as the API.
public class IndexModel(
    AppDbContext db, DosyaDeposu depo, YakalamaSinyali sinyal, TimeProvider saat, EylemServisi eylemler, EylemTurleri turler)
    : OneriSayfasi(eylemler, turler)
{
    // How many of the finished captures are listed; the count says how many there are.
    public const int IslenenSiniri = 100;

    // Above this a text is folded in its row.
    public const int KisaMetin = 240;
    public const int KisaSatir = 5;

    public List<YakalamaSatiri> Satirlar { get; private set; } = [];

    public List<Yakalama> Islenenler { get; private set; } = [];

    public int IslenenSayisi { get; private set; }

    // The capture whose suggestions are shown open.
    [BindProperty(Name = "ac", SupportsGet = true)]
    public Guid? Ac { get; set; }

    // The box. A rejected save renders the page again with these, so nothing typed is lost.
    public string? Metin { get; private set; }

    public bool ClaudeBaksin { get; private set; } = true;

    // Sent with the box, so the same save posted twice (a double press, a reload) is one capture.
    public Guid YeniKimlik { get; private set; } = Guid.CreateVersion7();

    public string? KutuHatasi { get; private set; }

    public DuzenlemeDenemesi? Duzenlenen { get; private set; }

    public async Task<IActionResult> OnGetAsync(CancellationToken ct)
    {
        OneriIletileriniOku();
        await YukleAsync(ct);
        return Page();
    }

    // The list alone, for the page to refresh itself while Claude reads.
    public async Task<IActionResult> OnGetListeAsync(CancellationToken ct)
    {
        await YukleAsync(ct);
        return Partial("_Liste", this);
    }

    public async Task<IActionResult> OnPostKaydetAsync(Guid? id, string? metin, IFormFile? foto, bool claudeBaksin, CancellationToken ct)
    {
        if (id is { } kimlik && await db.Yakalamalar.AnyAsync(y => y.Id == kimlik, ct))
            return Kaydedildi();

        var dto = new YakalamaYazDto
        {
            Id = id, Metin = Satirlastir(metin), ClaudeBaksin = claudeBaksin, YakalandiAt = saat.GetUtcNow(),
            // Stands in for the photo while the box is checked; the real id comes from the upload below.
            FotografId = foto is { Length: > 0 } ? Guid.Empty : null,
        };
        var hata = Denetle(dto);
        if (hata is null && foto is { Length: > 0 })
        {
            var (dosya, fotografHatasi) = await depo.YukleAsync(foto, ct);
            hata = fotografHatasi;
            dto.FotografId = dosya?.Id;
        }

        if (hata is null)
        {
            var (sonuc, _) = await YakalamaIslemleri.OlusturAsync(db, dto, ct);
            if (sonuc.Basarili)
            {
                sinyal.Uyar();
                return Kaydedildi();
            }

            hata = sonuc.Mesaj;
            if (dto.FotografId is { } bosta)
                await depo.SilAsync([bosta], ct);
        }

        (Metin, ClaudeBaksin, KutuHatasi) = (metin, claudeBaksin, hata);
        YeniKimlik = id ?? YeniKimlik;
        await YukleAsync(ct);
        return Page();
    }

    public async Task<IActionResult> OnPostDuzenleAsync(Guid id, string? metin, IFormFile? foto, bool fotografKaldir, bool claudeBaksin, CancellationToken ct)
    {
        if (await db.Yakalamalar.FindAsync([id], ct) is not { } y)
            return Reddet("Bu yakalama artık yok.", null);

        var dto = new YakalamaYazDto
        {
            Metin = Satirlastir(metin), ClaudeBaksin = claudeBaksin, Hedef = y.Hedef, YakalandiAt = y.YakalandiAt,
            FotografId = foto is { Length: > 0 } ? Guid.Empty : fotografKaldir ? null : y.FotografId,
        };
        var hata = Denetle(dto);
        Guid? yuklenen = null;
        if (hata is null && foto is { Length: > 0 })
        {
            var (dosya, fotografHatasi) = await depo.YukleAsync(foto, ct);
            hata = fotografHatasi;
            yuklenen = dto.FotografId = dosya?.Id;
        }

        if (hata is null)
        {
            var sonuc = await YakalamaIslemleri.GuncelleAsync(db, depo, y, dto, ct);
            if (sonuc.Basarili)
            {
                sinyal.Uyar();
                Bildirim = "Kaydedildi";
                return DonusSonucu(id);
            }

            hata = sonuc.Mesaj;
            if (yuklenen is { } bosta)
                await depo.SilAsync([bosta], ct);
        }

        Hata = hata;
        Duzenlenen = new(id, metin ?? "", claudeBaksin);
        db.ChangeTracker.Clear();
        await YukleAsync(ct);
        return Page();
    }

    public async Task<IActionResult> OnPostSilAsync(Guid id, CancellationToken ct)
    {
        // Already gone (deleted on the phone, or pressed twice): what was asked has happened.
        if (await db.Yakalamalar.FindAsync([id], ct) is not { } y)
            return DonusSonucu(null);

        var sonuc = await YakalamaIslemleri.SilAsync(db, depo, y, ct);
        if (!sonuc.Basarili)
            return Reddet(sonuc.Mesaj!, null);

        Bildirim = "Silindi";
        return DonusSonucu(null);
    }

    public async Task<IActionResult> OnPostGeriKoyAsync(Guid id, CancellationToken ct)
    {
        var (sonuc, y) = await YakalamaIslemleri.GeriKoyAsync(db, id, ct);
        if (y is null || !sonuc.Basarili)
            return Reddet(sonuc.Basarili ? "Bu yakalama artık yok." : sonuc.Mesaj!, null);

        Bildirim = "Geri kondu";
        return DonusSonucu(null);
    }

    public async Task<IActionResult> OnPostYenidenOkuAsync(Guid id, CancellationToken ct)
    {
        var (sonuc, y) = await YakalamaIslemleri.YenidenOkuAsync(db, id, ct);
        if (y is null || !sonuc.Basarili)
            return Reddet(sonuc.Basarili ? "Bu yakalama artık yok." : sonuc.Mesaj!, null);

        sinyal.Uyar();
        return DonusSonucu(id);
    }

    protected override IActionResult DonusSonucu(Guid? yakalama) =>
        yakalama is { } id ? RedirectToPage("Index", null, new { ac = id }, "y-" + id.ToString("N")) : RedirectToPage("Index");

    private IActionResult Kaydedildi()
    {
        Bildirim = "Kaydedildi";
        TempData["YakalamaKaydedildi"] = true;
        return RedirectToPage("Index");
    }

    // The same rules the API checks the body with.
    private static string? Denetle(YakalamaYazDto dto)
    {
        var hatalar = new List<ValidationResult>();
        return Validator.TryValidateObject(dto, new ValidationContext(dto), hatalar, validateAllProperties: true)
            ? null
            : string.Join(" ", hatalar.Select(h => h.ErrorMessage));
    }

    // A form sends a line break as two characters; the box counts it as one (maxlength), and so must the check.
    private static string? Satirlastir(string? metin) => metin?.Replace("\r\n", "\n");

    private async Task YukleAsync(CancellationToken ct)
    {
        var yakalamalar = await db.Yakalamalar.AsNoTracking().Where(y => y.Durum != YakalamaDurumu.Islendi)
            .OrderByDescending(y => y.YakalandiAt).ThenByDescending(y => y.Id).ToListAsync(ct);
        var idler = yakalamalar.Select(y => y.Id).ToList();
        var oneriler = (await db.Eylemler.AsNoTracking()
                .Where(e => e.YakalamaId != null && idler.Contains(e.YakalamaId.Value)
                    && (e.Durum == EylemDurumu.Bekliyor || e.Durum == EylemDurumu.Hatali))
                .OrderBy(e => e.CreatedAt).ThenBy(e => e.Id).ToListAsync(ct))
            .ToLookup(e => e.YakalamaId!.Value);
        Satirlar = yakalamalar.Select(y => new YakalamaSatiri(
            y, oneriler[y.Id].Where(e => e.Durum == EylemDurumu.Bekliyor).ToList(),
            oneriler[y.Id].Where(e => e.Durum == EylemDurumu.Hatali).ToList())).ToList();

        var islenen = db.Yakalamalar.AsNoTracking().Where(y => y.Durum == YakalamaDurumu.Islendi);
        IslenenSayisi = await islenen.CountAsync(ct);
        Islenenler = await islenen.OrderByDescending(y => y.IslendiAt).ThenByDescending(y => y.Id).Take(IslenenSiniri).ToListAsync(ct);
    }
}
