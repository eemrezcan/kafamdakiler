using Kafamdakiler.Aliskanliklar;
using Kafamdakiler.Data;
using Kafamdakiler.Kilo;
using Kafamdakiler.Olcum;
using Kafamdakiler.Spor;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;
using Microsoft.EntityFrameworkCore;

namespace Kafamdakiler.Pages.Aliskanliklar;

// The habit panel: today's habits as cards, and the archive. (The briefing and the timeline are on the home page.)
public class IndexModel(AppDbContext db, TimeProvider saat) : PageModel
{
    // The "Ölçüm" section under the habits (K-0048).
    public OlcumModeli Olcum { get; private set; } = null!;

    // What was typed into the quick weight entry when it was refused.
    [TempData]
    public string? KiloHatasi { get; set; }

    [TempData]
    public string? YazilanKilo { get; set; }

    // The number looked wrong and nothing was written yet: the question, with the number to confirm in `YazilanKilo`.
    [TempData]
    public string? KiloSorusu { get; set; }

    // Habits planned for today first; the rest are shown dimmed below.
    public List<AliskanlikDto> Planli { get; private set; } = [];
    public List<AliskanlikDto> Diger { get; private set; } = [];
    public DateOnly BugunTarihi { get; private set; }

    // Today's summary: how many of today's planned habits reached their goal (or stayed under the limit).
    public int BugunTamam => Planli.Count(a => a.Bugun.Deger >= 1);

    [TempData]
    public string? Hata { get; set; }

    // Short success message, shown once as a toast by the layout.
    [TempData]
    public string? Bildirim { get; set; }

    // /Aliskanliklar?arsiv=true lists the archived habits instead.
    [BindProperty(SupportsGet = true)]
    public bool Arsiv { get; set; }

    public async Task OnGetAsync(CancellationToken ct)
    {
        var liste = await db.Aliskanliklar.Where(a => a.Arsivlendi == Arsiv)
            .OrderBy(a => a.Sira).ThenBy(a => a.CreatedAt).ToListAsync(ct);
        var dtolar = await AliskanlikEndpoints.DtoYapAsync(db, liste, ct);

        BugunTarihi = AliskanlikIslemleri.Bugun();
        Planli = dtolar.Where(a => a.Bugun.Planli).ToList();
        Diger = dtolar.Where(a => !a.Bugun.Planli).ToList();

        if (!Arsiv)
        {
            var bugun = KiloIslemleri.Bugun(saat.GetUtcNow());
            var sonKilo = (await KiloIslemleri.ListeAsync(db, null, null, 1, ct)).FirstOrDefault();
            var spor = await SporRaporu.DurumAsync(db, saat, ct);
            var siradaki = spor.SiradakiGunId is { } gunId ? await AntrenmanGunuIslemleri.GunAsync(db, gunId, ct) : null;
            Olcum = new OlcumModeli(bugun, spor, siradaki, sonKilo, KiloHatasi, YazilanKilo, KiloSorusu);
        }
    }

    // The quick entry of today's weight on the "Ölçüm" card. The same rules as the weight page.
    public async Task<IActionResult> OnPostKiloAsync(string? kg, bool onay, CancellationToken ct)
    {
        var simdi = saat.GetUtcNow();
        var bugun = KiloIslemleri.Bugun(simdi);
        var hata = Ondalik.Oku(kg, "Kilo", KiloYazDto.EnAzKg, KiloYazDto.EnCokKg, out var deger);
        if (hata is null && !onay && await KiloIslemleri.SapanOncekiAsync(db, bugun, deger, ct) is { } onceki)
        {
            (KiloSorusu, YazilanKilo) = ($"{Ondalik.Yaz(onceki)} yerine {Ondalik.Yaz(deger)} yazdın, doğru mu?", kg);
        }
        else if (hata is null)
        {
            var yazma = await KiloIslemleri.YazAsync(db, new KiloYazDto { Kg = deger }, simdi, ct);
            if (yazma.Sonuc.Basarili)
                Bildirim = OlcumMetinleri.KiloYazildi(yazma, bugun);
            else
                (KiloHatasi, YazilanKilo) = (yazma.Sonuc.Mesaj, kg);
        }
        else
        {
            (KiloHatasi, YazilanKilo) = (hata, kg);
        }

        return RedirectToPage("/Aliskanliklar/Index", null, null, "olcum");
    }

    public record SiraIstegi(List<Guid>? Kimlikler);

    // Cards of one section were dragged (or moved with the keyboard) into a new order.
    public async Task<IActionResult> OnPostSiraAsync([FromBody] SiraIstegi? istek, CancellationToken ct)
    {
        var sonuc = await AliskanlikIslemleri.BolumSiralaAsync(db, istek?.Kimlikler ?? [], ct);
        return new JsonResult(new { tamam = sonuc.Basarili, mesaj = sonuc.Basarili ? "Sıra kaydedildi" : sonuc.Mesaj });
    }

    // Yes/no habit: one tap ticks today, another tap takes it back.
    public async Task<IActionResult> OnPostTikAsync(Guid id, CancellationToken ct)
    {
        var a = await db.Aliskanliklar.FindAsync([id], ct);
        if (a is null)
            return NotFound();

        var bugun = AliskanlikIslemleri.Bugun();
        var yapildi = await db.AliskanlikKayitlari.AnyAsync(k => k.AliskanlikId == id && k.Tarih == bugun && k.Miktar > 0, ct);
        var sonuc = yapildi
            ? await AliskanlikIslemleri.KayitSilAsync(db, a, bugun, ct)
            : await AliskanlikIslemleri.KayitYazAsync(db, a, bugun, 1, null, ct);
        return Don(sonuc, id, yapildi ? "Geri alındı" : "İşaretlendi");
    }

    // Counter habit: −/+ changes today's total by one step.
    public async Task<IActionResult> OnPostSayiAsync(Guid id, decimal delta, CancellationToken ct)
    {
        var a = await db.Aliskanliklar.FindAsync([id], ct);
        if (a is null)
            return NotFound();

        var bugun = AliskanlikIslemleri.Bugun();
        var simdiki = await db.AliskanlikKayitlari.Where(k => k.AliskanlikId == id && k.Tarih == bugun)
            .Select(k => (decimal?)k.Miktar).FirstOrDefaultAsync(ct) ?? 0;
        var yeni = Math.Max(0, simdiki + delta);
        return Don(await AliskanlikIslemleri.KayitYazAsync(db, a, bugun, yeni, null, ct), id, "Kaydedildi");
    }

    // Counter habit: type today's total.
    public async Task<IActionResult> OnPostAyarlaAsync(Guid id, decimal? miktar, CancellationToken ct)
    {
        var a = await db.Aliskanliklar.FindAsync([id], ct);
        if (a is null)
            return NotFound();
        if (miktar is null or < 0)
        {
            return Don(Sonuc.Gecersiz("miktar", "Bugünkü miktarı 0 ya da daha büyük bir sayı olarak yaz."), id, null);
        }

        return Don(await AliskanlikIslemleri.KayitYazAsync(db, a, AliskanlikIslemleri.Bugun(), miktar.Value, null, ct), id, "Kaydedildi");
    }

    // Shelf habit: "I got to page 35".
    public async Task<IActionResult> OnPostIlerlemeAsync(Guid ogeId, decimal? bitisKonum, int? dakika, CancellationToken ct)
    {
        var oge = await AliskanlikIslemleri.OgeSorgu(db).FirstOrDefaultAsync(o => o.Id == ogeId, ct);
        if (oge is null)
            return NotFound();
        if (bitisKonum is null)
        {
            return Don(Sonuc.Gecersiz("bitisKonum", "Nereye kadar geldiğini yaz."), oge.AliskanlikId, null);
        }

        var (sonuc, _) = await AliskanlikIslemleri.OturumEkleAsync(db, oge,
            new OturumEkleDto { BitisKonum = bitisKonum.Value, Dakika = dakika }, ct);
        return Don(sonuc, oge.AliskanlikId, "Oturum kaydedildi");
    }

    // Post-redirect-get, back to the same card: on this page, or on Bugün when the card was used there (the form says
    // "donus=bugun"; nothing else is read from it, so it cannot send the browser anywhere else).
    private IActionResult Don(Sonuc sonuc, Guid aliskanlikId, string? bildirim)
    {
        // The script of the page sends the same form and updates the card in place: it gets the outcome, not a redirect.
        if (Request.Headers.ContainsKey(Yerinde.Baslik))
            return new JsonResult(new { tamam = sonuc.Basarili, mesaj = sonuc.Basarili ? bildirim : sonuc.Mesaj });

        if (!sonuc.Basarili)
            Hata = sonuc.Mesaj;
        else
            Bildirim = bildirim;

        if (Request.HasFormContentType && Request.Form["donus"] == "bugun")
        {
            // Bugün shows its own error line; the message goes there instead of waiting for the habits page.
            if (Hata is { } hata)
            {
                TempData["YazmaHatasi"] = hata;
                Hata = null;
            }

            return RedirectToPage("/Index", null, null, "h-" + aliskanlikId);
        }

        return RedirectToPage("/Aliskanliklar/Index", null, null, "h-" + aliskanlikId);
    }
}
