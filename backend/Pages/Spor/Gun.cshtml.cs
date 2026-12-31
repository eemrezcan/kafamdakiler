using System.Globalization;
using Kafamdakiler.Data;
using Kafamdakiler.Spor;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;
using Microsoft.EntityFrameworkCore;

namespace Kafamdakiler.Pages.Spor;

// One row of the day form. The numbers are text so that a refused form shows what was typed.
public class GunSatirFormu
{
    public Guid? Id { get; set; }
    public Guid HareketId { get; set; }
    public string? Set { get; set; }
    public string? Alt { get; set; }
    public string? Ust { get; set; }
    public string? Isinma { get; set; }
}

// One planned day: its name, exercises, set counts and targets. One form, so that no typed number is lost: every button
// (save, add, move, remove) sends the whole day.
public class GunModel(AppDbContext db) : PageModel
{
    public Guid Id { get; private set; }

    public GunDto Gun { get; private set; } = null!;

    public List<HareketDto> Hareketler { get; private set; } = [];

    // What the form shows: the saved rows, or what was typed when the write was refused.
    public string Ad { get; private set; } = "";

    public List<GunSatirFormu> Satirlar { get; private set; } = [];

    public GunSatirFormu Yeni { get; private set; } = Bos();

    public string? Hata { get; private set; }

    [TempData]
    public string? Bildirim { get; set; }

    private static GunSatirFormu Bos() => new() { Set = "3", Alt = "8", Ust = "12", Isinma = "0" };

    public async Task<IActionResult> OnGetAsync(Guid id, CancellationToken ct) => await YukleAsync(id, ct) ? Page() : NotFound();

    // `islem`: "kaydet", "ekle", "yukari:2", "asagi:2" or "kaldir:2".
    public async Task<IActionResult> OnPostAsync(
        Guid id, string? ad, List<GunSatirFormu> satirlar, GunSatirFormu yeni, string? islem, CancellationToken ct)
    {
        var gun = await db.AntrenmanGunleri.Include(g => g.Hareketler).FirstOrDefaultAsync(g => g.Id == id, ct);
        if (gun is null)
            return NotFound();

        var parca = (islem ?? "kaydet").Split(':');
        var sira = parca.Length > 1 && int.TryParse(parca[1], CultureInfo.InvariantCulture, out var n) ? n : -1;
        var liste = satirlar.ToList();
        string? hata = null;
        switch (parca[0])
        {
            case "ekle" when yeni.HareketId == Guid.Empty:
                hata = "Eklenecek hareketi seç.";
                break;
            case "ekle":
                liste.Add(yeni);
                break;
            case "kaldir" when sira >= 0 && sira < liste.Count:
                liste.RemoveAt(sira);
                break;
            case "yukari" when sira > 0 && sira < liste.Count:
                (liste[sira - 1], liste[sira]) = (liste[sira], liste[sira - 1]);
                break;
            case "asagi" when sira >= 0 && sira < liste.Count - 1:
                (liste[sira + 1], liste[sira]) = (liste[sira], liste[sira + 1]);
                break;
        }

        var dto = new GunYazDto { Ad = ad ?? "", Arsivlendi = gun.Arsivlendi };
        if (hata is null)
        {
            var adlar = await db.Hareketler.AsNoTracking().ToDictionaryAsync(h => h.Id, h => h.Ad, ct);
            foreach (var s in liste)
            {
                var hareket = adlar.GetValueOrDefault(s.HareketId, "Hareket");
                if (!Tam(s.Set, out var set) || !Tam(s.Alt, out var alt) || !Tam(s.Ust, out var ust) || !Tam(s.Isinma, out var isinma))
                {
                    hata = $"{hareket}: sayıları tam sayı olarak yaz.";
                    break;
                }

                dto.Hareketler.Add(new GunHareketiYazDto
                {
                    Id = s.Id, HareketId = s.HareketId, SetSayisi = set, TekrarAlt = alt, TekrarUst = ust, IsinmaSayisi = isinma,
                });
            }
        }

        if (hata is null)
        {
            var sonuc = await AntrenmanGunuIslemleri.GuncelleAsync(db, gun, dto, ct);
            if (sonuc.Basarili)
            {
                Bildirim = parca[0] == "ekle" ? "Hareket eklendi" : parca[0] == "kaldir" ? "Hareket çıkarıldı" : "Kaydedildi";
                return RedirectToPage(new { id });
            }

            hata = sonuc.Mesaj;
        }

        db.ChangeTracker.Clear();
        await YukleAsync(id, ct);
        (Hata, Ad, Satirlar, Yeni) = (hata, ad ?? "", satirlar, yeni);
        return Page();
    }

    // An empty warm-up count means none.
    private static bool Tam(string? metin, out int sayi)
    {
        sayi = 0;
        return string.IsNullOrWhiteSpace(metin) || int.TryParse(metin.Trim(), NumberStyles.None, CultureInfo.InvariantCulture, out sayi);
    }

    public async Task<IActionResult> OnPostArsivAsync(Guid id, CancellationToken ct)
    {
        var gun = await db.AntrenmanGunleri.FindAsync([id], ct);
        if (gun is null)
            return NotFound();

        gun.Arsivlendi = !gun.Arsivlendi;
        await db.SaveChangesAsync(ct);
        Bildirim = gun.Arsivlendi ? "Arşivlendi" : "Arşivden çıkarıldı";
        return RedirectToPage("Gunler");
    }

    public async Task<IActionResult> OnPostSilAsync(Guid id, CancellationToken ct)
    {
        var gun = await db.AntrenmanGunleri.FindAsync([id], ct);
        if (gun is null)
            return NotFound();

        var sonuc = await AntrenmanGunuIslemleri.SilAsync(db, gun, ct);
        if (!sonuc.Basarili)
        {
            await YukleAsync(id, ct);
            Hata = sonuc.Mesaj;
            return Page();
        }

        Bildirim = "Gün silindi";
        return RedirectToPage("Gunler");
    }

    private async Task<bool> YukleAsync(Guid id, CancellationToken ct)
    {
        if (await AntrenmanGunuIslemleri.GunAsync(db, id, ct) is not { } gun)
            return false;

        Id = id;
        Gun = gun;
        Ad = gun.Ad;
        Hareketler = await SporIslemleri.HareketlerAsync(db, null, ct);
        Satirlar = gun.Hareketler.Select(h => new GunSatirFormu
        {
            Id = h.Id, HareketId = h.HareketId,
            Set = h.SetSayisi.ToString(CultureInfo.InvariantCulture), Alt = h.TekrarAlt.ToString(CultureInfo.InvariantCulture),
            Ust = h.TekrarUst.ToString(CultureInfo.InvariantCulture), Isinma = h.IsinmaSayisi.ToString(CultureInfo.InvariantCulture),
        }).ToList();
        return true;
    }
}
