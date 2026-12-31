using Kafamdakiler.Data;
using Kafamdakiler.Olcum;
using Kafamdakiler.Spor;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;

namespace Kafamdakiler.Pages.Spor;

// What the exercise form holds; `Adim` is text so that "2,5" is read as typed.
public class HareketFormu
{
    public string? Ad { get; set; }
    public KasGrubu KasGrubu { get; set; }
    public HareketTuru Tur { get; set; }
    public bool TekDambil { get; set; }
    public string? Adim { get; set; }
    public string? Not { get; set; }
}

// The exercises: add, change, archive, delete (SporIslemleri, the same rules as the API). Works without JavaScript; a refused form keeps
// what was typed.
public class HareketlerModel(AppDbContext db) : PageModel
{
    public List<HareketDto> Hareketler { get; private set; } = [];

    public List<HareketDto> Arsiv { get; private set; } = [];

    // A refused form: the sentence, what was typed, and which exercise it was (null: the new one).
    public string? Hata { get; private set; }

    public HareketFormu? Yazilan { get; private set; }

    public Guid? HataliHareket { get; private set; }

    [TempData]
    public string? Bildirim { get; set; }

    public async Task OnGetAsync(CancellationToken ct) => await YukleAsync(ct);

    public async Task<IActionResult> OnPostEkleAsync(HareketFormu form, CancellationToken ct)
    {
        var (dto, hata) = Oku(form, arsivlendi: false);
        if (hata is null)
        {
            var sonuc = await SporIslemleri.HareketEkleAsync(db, dto!, ct);
            if (sonuc.Sonuc.Basarili)
            {
                Bildirim = "Hareket eklendi";
                return RedirectToPage();
            }

            hata = sonuc.Sonuc.Mesaj;
        }

        return await ReddetAsync(hata!, form, null, ct);
    }

    public async Task<IActionResult> OnPostDuzenleAsync(Guid id, HareketFormu form, CancellationToken ct)
    {
        var hareket = await db.Hareketler.FindAsync([id], ct);
        if (hareket is null)
            return NotFound();

        var (dto, hata) = Oku(form, hareket.Arsivlendi);
        if (hata is null)
        {
            var (sonuc, _) = await SporIslemleri.HareketGuncelleAsync(db, hareket, dto!, ct);
            if (sonuc.Basarili)
            {
                Bildirim = "Kaydedildi";
                return RedirectToPage();
            }

            hata = sonuc.Mesaj;
            db.ChangeTracker.Clear();
        }

        return await ReddetAsync(hata!, form, id, ct);
    }

    public async Task<IActionResult> OnPostArsivAsync(Guid id, CancellationToken ct)
    {
        var hareket = await db.Hareketler.FindAsync([id], ct);
        if (hareket is null)
            return NotFound();

        hareket.Arsivlendi = !hareket.Arsivlendi;
        await db.SaveChangesAsync(ct);
        Bildirim = hareket.Arsivlendi ? "Arşivlendi" : "Arşivden çıkarıldı";
        return RedirectToPage();
    }

    public async Task<IActionResult> OnPostSilAsync(Guid id, CancellationToken ct)
    {
        var hareket = await db.Hareketler.FindAsync([id], ct);
        if (hareket is null)
            return NotFound();

        var sonuc = await SporIslemleri.HareketSilAsync(db, hareket, ct);
        if (!sonuc.Basarili)
        {
            Hata = sonuc.Mesaj;
            await YukleAsync(ct);
            return Page();
        }

        Bildirim = "Hareket silindi";
        return RedirectToPage();
    }

    public async Task<IActionResult> OnPostOrneklerAsync(CancellationToken ct)
    {
        var eklenen = await SporIslemleri.OrnekleriEkleAsync(db, ct);
        Bildirim = $"{eklenen} hareket eklendi";
        return RedirectToPage();
    }

    private static (HareketYazDto? Dto, string? Hata) Oku(HareketFormu form, bool arsivlendi)
    {
        var adim = Hareket.VarsayilanArtisAdimi;
        if (!string.IsNullOrWhiteSpace(form.Adim) && Ondalik.Oku(form.Adim, "Artış adımı", 0.5m, 20, out adim) is { } hata)
            return (null, hata);

        return (new HareketYazDto
        {
            Ad = form.Ad ?? "", KasGrubu = form.KasGrubu, Tur = form.Tur, TekDambil = form.TekDambil, ArtisAdimi = adim, Not = form.Not,
            Arsivlendi = arsivlendi,
        }, null);
    }

    private async Task<IActionResult> ReddetAsync(string hata, HareketFormu form, Guid? id, CancellationToken ct)
    {
        (Hata, Yazilan, HataliHareket) = (hata, form, id);
        await YukleAsync(ct);
        return Page();
    }

    private async Task YukleAsync(CancellationToken ct)
    {
        var hepsi = await SporIslemleri.HareketlerAsync(db, null, ct);
        Hareketler = hepsi.Where(h => !h.Arsivlendi).ToList();
        Arsiv = hepsi.Where(h => h.Arsivlendi).ToList();
    }
}
