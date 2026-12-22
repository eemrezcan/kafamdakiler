using Kafamdakiler.Aliskanliklar;
using Kafamdakiler.Data;
using Kafamdakiler.Dosyalar;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;
using Microsoft.EntityFrameworkCore;

namespace Kafamdakiler.Pages.Aliskanliklar;

public class DuzenleModel(AppDbContext db, DosyaDeposu depo) : PageModel
{
    [BindProperty]
    public AliskanlikYazDto Input { get; set; } = new();

    public Guid? AliskanlikId { get; private set; }

    public bool Yeni => AliskanlikId is null;

    // Set by the window on the habit's own page, so saving comes back there.
    [BindProperty]
    public string? Donus { get; set; }

    public AliskanlikFormModeli Form => new(Input, AliskanlikId, EvetEnCok, Donus);

    // A yes/no habit saved with a limit before the form stopped offering it: its direction is left as it is.
    private bool EvetEnCok { get; set; }

    // Short success message, shown once as a toast by the layout.
    [TempData]
    public string? Bildirim { get; set; }

    public async Task<IActionResult> OnGetAsync(Guid? id, AliskanlikTuru? tur, CancellationToken ct)
    {
        AliskanlikId = id;
        if (id is null)
        {
            Input = Varsayilan(tur ?? AliskanlikTuru.Sayac);
            return Page();
        }

        var a = await db.Aliskanliklar.FindAsync([id.Value], ct);
        if (a is null)
            return NotFound();

        Input = Girdi(a);
        EvetEnCok = a.Olcu == Olcu.EvetHayir && a.HedefYonu == HedefYonu.EnCok;
        return Page();
    }

    public async Task<IActionResult> OnPostAsync(Guid? id, CancellationToken ct)
    {
        AliskanlikId = id;
        var mevcut = id is null ? null : await db.Aliskanliklar.FindAsync([id.Value], ct);
        if (id is not null && mevcut is null)
            return NotFound();
        EvetEnCok = mevcut is { Olcu: Olcu.EvetHayir, HedefYonu: HedefYonu.EnCok };
        if (!ModelState.IsValid)
            return Page();

        // Yes/no is "at least" (the form hides the direction); only a habit that already is a limit stays one.
        if (Input.Olcu == Olcu.EvetHayir && !EvetEnCok)
            Input.HedefYonu = HedefYonu.EnAz;

        if (mevcut is null)
        {
            var a = new Aliskanlik();
            Input.Sira = null; // the form has no order field: a new habit goes to the end
            await AliskanlikIslemleri.AliskanlikEkleAsync(db, a, Input, ct);
            Bildirim = "Alışkanlık eklendi";

            // A new shelf habit starts with an empty shelf: go and fill it.
            return a.Tur == AliskanlikTuru.Raf
                ? Git("Detay", new { id = a.Id }, "raf")
                : Git("Index", null, "h-" + a.Id);
        }

        if (AliskanlikIslemleri.AliskanlikKontrol(mevcut, Input) is { Basarili: false } sonuc)
        {
            ModelState.AddModelError(string.Empty, sonuc.Mesaj!);
            return Page();
        }

        Input.Sira = null; // keeps its place
        Input.Arsivlendi = mevcut.Arsivlendi;
        AliskanlikIslemleri.AliskanlikUygula(mevcut, Input);
        await db.SaveChangesAsync(ct);
        Bildirim = "Kaydedildi";
        return Donus == "detay" ? Git("Detay", new { id = mevcut.Id }, null) : Git("Index", null, "h-" + mevcut.Id);
    }

    // After a save: a redirect, or the address to go to when the window's script sent the form.
    private IActionResult Git(string sayfa, object? degerler, string? parca) =>
        Request.Headers.ContainsKey(Yerinde.Baslik)
            ? new JsonResult(new { git = Url.Page(sayfa, null, degerler, null, null, parca) })
            : RedirectToPage(sayfa, null, degerler, parca);

    public async Task<IActionResult> OnPostArsivleAsync(Guid id, CancellationToken ct)
    {
        var a = await db.Aliskanliklar.FindAsync([id], ct);
        if (a is null)
            return NotFound();

        a.Arsivlendi = !a.Arsivlendi;
        await db.SaveChangesAsync(ct);
        Bildirim = a.Arsivlendi ? "Arşivlendi" : "Arşivden çıkarıldı";
        return a.Arsivlendi ? RedirectToPage("Index") : RedirectToPage("Index", null, null, "h-" + a.Id);
    }

    public async Task<IActionResult> OnPostSilAsync(Guid id, CancellationToken ct)
    {
        var a = await db.Aliskanliklar.FindAsync([id], ct);
        if (a is null)
            return NotFound();

        await AliskanlikIslemleri.AliskanlikSilAsync(db, depo, a, ct);
        Bildirim = "Alışkanlık silindi";
        return RedirectToPage("Index");
    }

    public static AliskanlikYazDto Girdi(Aliskanlik a) => new()
    {
        Ad = a.Ad, Tur = a.Tur, Ikon = a.Ikon, Renk = a.Renk, Olcu = a.Olcu, HedefYonu = a.HedefYonu,
        GunlukHedef = AliskanlikIslemleri.Sade(a.GunlukHedef), Birim = a.Birim, OgeEtiketi = a.OgeEtiketi,
        AltBaslikEtiketi = a.AltBaslikEtiketi, Siklik = a.Siklik, HaftalikSayi = a.HaftalikSayi,
        Gunler = Gorunum.Haftanin.Where(g => a.Gunler is { } secili && secili.HasFlag(g)).ToList(),
        Sira = a.Sira, Arsivlendi = a.Arsivlendi,
    };

    // Suggested starting values, so a new habit is one name away from being saved.
    public static AliskanlikYazDto Varsayilan(AliskanlikTuru tur) => tur == AliskanlikTuru.Raf
        ? new AliskanlikYazDto
        {
            Tur = tur, Ikon = "book-open", Renk = "violet", Olcu = Olcu.Sayili, HedefYonu = HedefYonu.EnAz,
            GunlukHedef = 30, Birim = "sayfa", OgeEtiketi = "Kitap", AltBaslikEtiketi = "Yazar",
        }
        : new AliskanlikYazDto
        {
            Tur = tur, Ikon = "glass-water", Renk = "blue", Olcu = Olcu.Sayili, HedefYonu = HedefYonu.EnAz,
            GunlukHedef = 8, Birim = "bardak", OgeEtiketi = "Kitap", AltBaslikEtiketi = "Yazar",
        };
}

// What the habit form is drawn from, on its own page and inside the windows.
public record AliskanlikFormModeli(AliskanlikYazDto Input, Guid? Id, bool EvetEnCok = false, string? Donus = null)
{
    public static AliskanlikFormModeli YeniSayac() => new(DuzenleModel.Varsayilan(AliskanlikTuru.Sayac), null);
}
