using Kafamdakiler.Data;
using Kafamdakiler.Kilo;
using Kafamdakiler.Olcum;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;

namespace Kafamdakiler.Pages.Kilo;

// The weight screen: today's entry, the chart of a chosen period, the four weeks and the measurements. The same rules as the API
// (KiloIslemleri). Every write works without JavaScript; a refused form keeps what was typed.
public class IndexModel(AppDbContext db, TimeProvider saat) : PageModel
{
    // Older measurements wait behind "Tümünü göster".
    private const int ListeBoyu = 30;

    // The chosen period stays in the address. An unknown one falls back to a month.
    [BindProperty(Name = "aralik", SupportsGet = true)]
    public string? AralikKodu { get; set; }

    [BindProperty(SupportsGet = true)]
    public bool Hepsi { get; set; }

    public DateOnly Bugun { get; private set; }

    public Aralik Donem { get; private set; } = null!;

    public KiloGrafikDto Grafik { get; private set; } = null!;

    public KiloEgilimDto Egilim { get; private set; } = null!;

    public List<KiloDto> Olcumler { get; private set; } = [];

    public bool DahaVar { get; private set; }

    // A refused form: the sentence, what was typed, and which record it was (null: the new entry).
    public string? Hata { get; private set; }

    public string? YazilanKg { get; private set; }

    public string? YazilanGun { get; private set; }

    public Guid? HataliOlcum { get; private set; }

    // "78,4 yerine 87,4 yazdın, doğru mu?": the number is more than 5% off, nothing is written yet. `Yazilan*` holds it.
    public string? Soru { get; private set; }

    public decimal? HedefKg { get; private set; }

    public string? HedefHatasi { get; private set; }

    public string? YazilanHedef { get; private set; }

    [TempData]
    public string? Bildirim { get; set; }

    public async Task OnGetAsync(CancellationToken ct) => await YukleAsync(ct);

    // `onay`: the person was asked about an unusual number and said it is right.
    public async Task<IActionResult> OnPostEkleAsync(string? kg, string? gun, bool onay, CancellationToken ct)
    {
        var simdi = saat.GetUtcNow();
        var bugun = KiloIslemleri.Bugun(simdi);
        var hata = Ondalik.Oku(kg, "Kilo", KiloYazDto.EnAzKg, KiloYazDto.EnCokKg, out var deger) ?? GunOku(gun, bugun, out _);
        if (hata is null)
        {
            GunOku(gun, bugun, out var secilen);
            if (!onay && secilen <= bugun && await KiloIslemleri.SapanOncekiAsync(db, secilen, deger, ct) is { } onceki)
            {
                (Soru, YazilanKg, YazilanGun) = ($"{Ondalik.Yaz(onceki)} yerine {Ondalik.Yaz(deger)} yazdın, doğru mu?", kg, gun);
                await YukleAsync(ct);
                return Page();
            }

            var yazma = await KiloIslemleri.YazAsync(db, new KiloYazDto { Gun = secilen, Kg = deger }, simdi, ct);
            if (yazma.Sonuc.Basarili)
            {
                Bildirim = OlcumMetinleri.KiloYazildi(yazma, bugun);
                return Don();
            }

            hata = yazma.Sonuc.Mesaj;
        }

        return await ReddetAsync(hata!, null, kg, gun, ct);
    }

    public async Task<IActionResult> OnPostDuzenleAsync(Guid id, string? kg, string? gun, CancellationToken ct)
    {
        var olcum = await db.KiloOlcumleri.FindAsync([id], ct);
        if (olcum is null)
            return NotFound();

        var simdi = saat.GetUtcNow();
        var hata = Ondalik.Oku(kg, "Kilo", KiloYazDto.EnAzKg, KiloYazDto.EnCokKg, out var deger)
            ?? GunOku(gun, olcum.Gun, out _);
        if (hata is null)
        {
            GunOku(gun, olcum.Gun, out var secilen);
            var sonuc = await KiloIslemleri.GuncelleAsync(db, olcum, secilen, deger, simdi, ct);
            if (sonuc.Basarili)
            {
                Bildirim = "Ölçüm güncellendi";
                return Don();
            }

            hata = sonuc.Mesaj;
            // The refused values are still on the tracked record; the list must show what is stored.
            db.ChangeTracker.Clear();
        }

        return await ReddetAsync(hata!, id, kg, gun, ct);
    }

    // Sets the optional target weight; empty takes it away.
    public async Task<IActionResult> OnPostHedefAsync(string? hedef, CancellationToken ct)
    {
        decimal? deger = null;
        if (!string.IsNullOrWhiteSpace(hedef))
        {
            if (Ondalik.Oku(hedef, "Hedef", KiloYazDto.EnAzKg, KiloYazDto.EnCokKg, out var okunan) is { } hata)
            {
                (HedefHatasi, YazilanHedef) = (hata, hedef);
                await YukleAsync(ct);
                return Page();
            }

            deger = okunan;
        }

        await KiloIslemleri.HedefYazAsync(db, deger, ct);
        Bildirim = deger is null ? "Hedef kaldırıldı" : "Hedef kaydedildi";
        return Don();
    }

    public async Task<IActionResult> OnPostSilAsync(Guid id, CancellationToken ct)
    {
        var olcum = await db.KiloOlcumleri.FindAsync([id], ct);
        if (olcum is null)
            return NotFound();

        db.KiloOlcumleri.Remove(olcum);
        await db.SaveChangesAsync(ct);
        Bildirim = "Ölçüm silindi";
        return Don();
    }

    private static string? GunOku(string? metin, DateOnly yoksa, out DateOnly gun)
    {
        gun = yoksa;
        if (string.IsNullOrWhiteSpace(metin))
            return null;

        return DateOnly.TryParseExact(metin, "yyyy-MM-dd", System.Globalization.CultureInfo.InvariantCulture,
            System.Globalization.DateTimeStyles.None, out gun)
            ? null
            : "Geçerli bir tarih yaz.";
    }

    private IActionResult Don() => RedirectToPage(null, null, new { aralik = AralikKodu, hepsi = Hepsi ? true : (bool?)null });

    private async Task<IActionResult> ReddetAsync(string hata, Guid? id, string? kg, string? gun, CancellationToken ct)
    {
        (Hata, HataliOlcum, YazilanKg, YazilanGun) = (hata, id, kg, gun);
        await YukleAsync(ct);
        return Page();
    }

    private async Task YukleAsync(CancellationToken ct)
    {
        Bugun = KiloIslemleri.Bugun(saat.GetUtcNow());
        Donem = Aralik.Coz(AralikKodu, Bugun) ?? Aralik.Coz(null, Bugun)!;
        AralikKodu = Donem.Kod;
        Grafik = await KiloIslemleri.GrafikAsync(db, Donem, ct);
        Egilim = await KiloIslemleri.EgilimAsync(db, Bugun, ct);
        HedefKg = Grafik.HedefKg;
        var liste = await KiloIslemleri.ListeAsync(db, null, null, Hepsi ? null : ListeBoyu + 1, ct);
        DahaVar = !Hepsi && liste.Count > ListeBoyu;
        Olcumler = DahaVar ? liste.Take(ListeBoyu).ToList() : liste;
    }
}
