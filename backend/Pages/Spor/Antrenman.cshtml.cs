using System.Globalization;
using Kafamdakiler.Aliskanliklar;
using Kafamdakiler.Data;
using Kafamdakiler.Hatirlaticilar;
using Kafamdakiler.Olcum;
using Kafamdakiler.Spor;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;

namespace Kafamdakiler.Pages.Spor;

// One workout: confirm set by set while it is open, correct it afterwards. Each set is its own small form and every button
// works without JavaScript; the address after a write points at what comes next. The rules are AntrenmanIslemleri's.
public class AntrenmanModel(AppDbContext db, TimeProvider saat) : PageModel
{
    public DateOnly Bugun { get; private set; }

    public AntrenmanDto A { get; private set; } = null!;

    public List<HareketDto> Hareketler { get; private set; } = [];

    public string? Hata { get; private set; }

    // A refused set: which one, and what was typed.
    public Guid? HataliSet { get; private set; }

    public string? YazilanKg { get; private set; }

    public string? YazilanSayi { get; private set; }

    // "Bitir" was pressed and there is something to say first.
    public bool BitirSorusu { get; private set; }

    [TempData]
    public string? Bildirim { get; set; }

    public async Task<IActionResult> OnGetAsync(Guid id, CancellationToken ct) => await YukleAsync(id, ct) ? Page() : NotFound();

    // The first set still to do, from the given exercise on; else the end of the page.
    private static string Siradaki(AntrenmanDto a, Guid? satirId)
    {
        var bas = Math.Max(0, a.Hareketler.FindIndex(h => h.Id == satirId));
        var set = a.Hareketler.Skip(bas).Concat(a.Hareketler.Take(bas))
            .Where(h => !h.Atlandi)
            .SelectMany(h => h.Setler)
            .FirstOrDefault(s => !s.Onaylandi);
        return set is null ? "bitir" : $"s-{set.Id}";
    }

    private IActionResult Don(Guid id, string? yer = null) => RedirectToPage(null, null, new { id }, yer);

    private async Task<IActionResult> ReddetAsync(Guid id, string hata, CancellationToken ct)
    {
        db.ChangeTracker.Clear();
        if (!await YukleAsync(id, ct))
            return NotFound();
        Hata = hata;
        return Page();
    }

    private static string? Tam(string? metin, string ad, out int? sayi)
    {
        sayi = null;
        if (string.IsNullOrWhiteSpace(metin))
            return null;
        if (!int.TryParse(metin.Trim(), NumberStyles.None, CultureInfo.InvariantCulture, out var okunan))
            return $"{ad} tam sayı olmalı.";
        sayi = okunan;
        return null;
    }

    private static string? Kilo(string? metin, out decimal? kilo)
    {
        kilo = null;
        if (string.IsNullOrWhiteSpace(metin))
            return null;
        var hata = Ondalik.Oku(metin, "Kilo", 0, SporSinirlari.EnCokKilo, out var okunan);
        kilo = hata is null ? okunan : null;
        return hata;
    }

    // `islem`: "onayla", "kaydet" (a finished workout), "geri" or "sil".
    public async Task<IActionResult> OnPostSetAsync(
        Guid id, Guid setId, string? kg, string? tekrar, string? saniye, string? islem, CancellationToken ct)
    {
        var a = await AntrenmanIslemleri.BulAsync(db, id, ct);
        var satir = a?.Hareketler.FirstOrDefault(h => h.Setler.Any(s => s.Id == setId));
        // Deleted already (the button pressed twice): what was asked has happened.
        if (a is not null && satir is null && islem == "sil")
            return Don(id);
        if (a is null || satir is null)
            return NotFound();

        var set = satir.Setler.First(s => s.Id == setId);
        if (islem == "sil")
        {
            await AntrenmanIslemleri.SetSilAsync(db, set, ct);
            return Don(id, $"h-{satir.Id}");
        }

        SetYazDto dto;
        string? hata = null;
        if (islem == "geri")
        {
            dto = new() { Kilo = set.Kilo, Tekrar = set.Tekrar, Saniye = set.Saniye, Onaylandi = false };
        }
        else
        {
            hata = Kilo(kg, out var kilo) ?? Tam(tekrar, "Tekrar", out _) ?? Tam(saniye, "Süre", out _);
            Tam(tekrar, "Tekrar", out var t);
            Tam(saniye, "Süre", out var s);
            dto = new() { Kilo = kilo, Tekrar = t, Saniye = s, Onaylandi = islem == "onayla" ? true : null };
        }

        if (hata is null)
        {
            var sonuc = await AntrenmanIslemleri.SetGuncelleAsync(db, saat, a, satir, set, dto, ct);
            hata = sonuc.Basarili ? null : sonuc.Mesaj;
        }

        if (hata is not null)
        {
            var yanit = await ReddetAsync(id, hata, ct);
            (HataliSet, YazilanKg, YazilanSayi) = (setId, kg, tekrar ?? saniye);
            return yanit;
        }

        if (islem == "onayla")
        {
            var son = await SporRaporu.AntrenmanAsync(db, id, ct);
            return Don(id, Siradaki(son!, satir.Id));
        }

        if (islem == "kaydet")
            Bildirim = "Kaydedildi";
        return Don(id, $"s-{setId}");
    }

    private async Task<(Antrenman? A, AntrenmanHareketi? Satir)> SatirAsync(Guid id, Guid satirId, CancellationToken ct)
    {
        var a = await AntrenmanIslemleri.BulAsync(db, id, ct);
        return (a, a?.Hareketler.FirstOrDefault(h => h.Id == satirId));
    }

    public async Task<IActionResult> OnPostSetEkleAsync(Guid id, Guid satirId, bool isinma, CancellationToken ct)
    {
        var (a, satir) = await SatirAsync(id, satirId, ct);
        if (a is null || satir is null)
            return NotFound();

        var (sonuc, set, _) = await AntrenmanIslemleri.SetEkleAsync(db, saat, a, satir, new SetYazDto { Isinma = isinma }, ct);
        return sonuc.Basarili ? Don(id, $"s-{set!.Id}") : await ReddetAsync(id, sonuc.Mesaj!, ct);
    }

    // What a suggestion applies.
    public async Task<IActionResult> OnPostKalanAsync(Guid id, Guid satirId, string? kilo, CancellationToken ct)
    {
        var (_, satir) = await SatirAsync(id, satirId, ct);
        if (satir is null)
            return NotFound();
        if (Ondalik.Oku(kilo, "Kilo", 0, SporSinirlari.EnCokKilo, out var deger) is { } hata)
            return await ReddetAsync(id, hata, ct);

        await AntrenmanIslemleri.KalanKiloAsync(db, satir, deger, ct);
        return Don(id, $"h-{satirId}");
    }

    public async Task<IActionResult> OnPostDegistirAsync(Guid id, Guid satirId, Guid hareketId, CancellationToken ct) =>
        await SatirGuncelleAsync(id, satirId, new AntrenmanHareketiGuncelleDto { HareketId = hareketId }, ct);

    public async Task<IActionResult> OnPostAtlaAsync(Guid id, Guid satirId, bool atlandi, CancellationToken ct) =>
        await SatirGuncelleAsync(id, satirId, new AntrenmanHareketiGuncelleDto { Atlandi = atlandi }, ct);

    private async Task<IActionResult> SatirGuncelleAsync(Guid id, Guid satirId, AntrenmanHareketiGuncelleDto dto, CancellationToken ct)
    {
        var (a, satir) = await SatirAsync(id, satirId, ct);
        if (a is null || satir is null)
            return NotFound();

        var sonuc = await AntrenmanIslemleri.HareketGuncelleAsync(db, saat, a, satir, dto, ct);
        return sonuc.Basarili ? Don(id, $"h-{satirId}") : await ReddetAsync(id, sonuc.Mesaj!, ct);
    }

    // `yon`: -1 earlier, 1 later.
    public async Task<IActionResult> OnPostTasiAsync(Guid id, Guid satirId, int yon, CancellationToken ct)
    {
        var (a, satir) = await SatirAsync(id, satirId, ct);
        if (a is null || satir is null)
            return NotFound();

        var idler = a.Hareketler.OrderBy(h => h.Sira).Select(h => h.Id).ToList();
        var i = idler.IndexOf(satirId);
        var j = i + Math.Sign(yon);
        if (j >= 0 && j < idler.Count)
        {
            (idler[i], idler[j]) = (idler[j], idler[i]);
            await AntrenmanIslemleri.HareketSiralaAsync(db, a, idler, ct);
        }

        return Don(id, $"h-{satirId}");
    }

    // The lasting note of the exercise, shown in every workout.
    public async Task<IActionResult> OnPostNotAsync(Guid id, Guid satirId, string? not, CancellationToken ct)
    {
        var (_, satir) = await SatirAsync(id, satirId, ct);
        if (satir is null)
            return NotFound();
        if (not is { Length: > 500 })
            return await ReddetAsync(id, "Not en çok 500 karakter olabilir.", ct);

        satir.Hareket!.Not = string.IsNullOrWhiteSpace(not) ? null : not.Trim();
        await db.SaveChangesAsync(ct);
        return Don(id, $"h-{satirId}");
    }

    public async Task<IActionResult> OnPostCikarAsync(Guid id, Guid satirId, CancellationToken ct)
    {
        var (a, satir) = await SatirAsync(id, satirId, ct);
        if (a is null)
            return NotFound();
        if (satir is null)
            return Don(id);

        await AntrenmanIslemleri.HareketSilAsync(db, satir, ct);
        Bildirim = "Hareket çıkarıldı";
        return Don(id);
    }

    public async Task<IActionResult> OnPostHareketEkleAsync(Guid id, Guid hareketId, CancellationToken ct)
    {
        var a = await AntrenmanIslemleri.BulAsync(db, id, ct);
        if (a is null)
            return NotFound();
        if (hareketId == Guid.Empty)
            return await ReddetAsync(id, "Eklenecek hareketi seç.", ct);

        var (sonuc, satir, _) = await AntrenmanIslemleri.HareketEkleAsync(
            db, saat, a, new AntrenmanHareketiYazDto { HareketId = hareketId }, ct);
        return sonuc.Basarili ? Don(id, $"h-{satir!.Id}") : await ReddetAsync(id, sonuc.Mesaj!, ct);
    }

    // `onay`: the person has seen what will be left out and chose about the planned day.
    public async Task<IActionResult> OnPostBitirAsync(Guid id, bool onay, bool gunuGuncelle, CancellationToken ct)
    {
        // Gone: finished without a done set by the first of two presses, or deleted.
        if (!await YukleAsync(id, ct))
            return RedirectToPage("Index");
        if (A.Bitti)
            return Don(id);
        if (!onay && (A.OnaysizSet > 0 || A.YapiDegisti || !A.Hareketler.Any(h => h.Setler.Any(s => s.Onaylandi))))
        {
            BitirSorusu = true;
            return Page();
        }

        if (await AntrenmanIslemleri.BulAsync(db, id, ct) is not { } a)
            return RedirectToPage("Index");
        var (sonuc, kaydedildi, atilan, guncellendi) =
            await AntrenmanIslemleri.BitirAsync(db, saat, a, new BitirDto { GunuGuncelle = gunuGuncelle }, ct);
        if (!sonuc.Basarili)
            return await ReddetAsync(id, sonuc.Mesaj!, ct);
        if (!kaydedildi)
        {
            Bildirim = "Onaylanan set olmadığı için antrenman kaydedilmedi";
            return RedirectToPage("Index");
        }

        Bildirim = "Antrenman bitti"
            + (atilan > 0 ? $"; {atilan} onaylanmamış set kaydedilmedi" : "")
            + (guncellendi ? "; gün güncellendi" : "");
        return Don(id);
    }

    // The times are Istanbul's; a time before 05:00 belongs to the night after the day (the day turns at 05:00).
    public async Task<IActionResult> OnPostDuzenleAsync(
        Guid id, string? gun, string? basla, string? bitis, string? not, CancellationToken ct)
    {
        var a = await AntrenmanIslemleri.BulAsync(db, id, ct);
        if (a is null)
            return NotFound();

        if (!DateOnly.TryParseExact(gun, "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, out var tarih))
            return await ReddetAsync(id, "Gün okunamadı.", ct);
        if (!SaatOku(basla, out var baslaSaati) || !SaatOku(bitis, out var bitisSaati))
            return await ReddetAsync(id, "Saat 18:30 biçiminde olmalı.", ct);

        var sonuc = await AntrenmanIslemleri.GuncelleAsync(db, saat, a, new AntrenmanGuncelleDto
        {
            Gun = tarih, Not = not,
            Baslangic = An(tarih, baslaSaati),
            // An open workout has no end yet.
            Bitis = a.Bitti ? BitisAni(tarih, baslaSaati, bitisSaati) : null,
        }, ct);
        if (!sonuc.Basarili)
            return await ReddetAsync(id, sonuc.Mesaj!, ct);

        Bildirim = "Kaydedildi";
        return Don(id);
    }

    private static bool SaatOku(string? metin, out TimeOnly? okunan)
    {
        okunan = null;
        if (string.IsNullOrWhiteSpace(metin))
            return true;
        if (!TimeOnly.TryParseExact(metin, ["HH:mm", "HH:mm:ss"], CultureInfo.InvariantCulture, DateTimeStyles.None, out var saati))
            return false;
        okunan = saati;
        return true;
    }

    private static DateTimeOffset? An(DateOnly gun, TimeOnly? saati) => saati is { } s
        ? HatirlaticiHesap.An(s.Hour < Beyin.GunSiniri.DonusSaati ? gun.AddDays(1) : gun, s)
        : null;

    // Started before 05:00 and ended after it: the end is on the same calendar day as the start, not on the one before.
    private static DateTimeOffset? BitisAni(DateOnly gun, TimeOnly? basla, TimeOnly? bitis) =>
        basla is { } b && b.Hour < Beyin.GunSiniri.DonusSaati && bitis is { } s && s.Hour >= Beyin.GunSiniri.DonusSaati
            ? HatirlaticiHesap.An(gun.AddDays(1), s)
            : An(gun, bitis);

    public async Task<IActionResult> OnPostGunOlarakAsync(Guid id, string? ad, CancellationToken ct)
    {
        var a = await AntrenmanIslemleri.BulAsync(db, id, ct);
        if (a is null)
            return NotFound();

        var (sonuc, gunId) = await AntrenmanIslemleri.GunOlarakKaydetAsync(db, a, ad ?? "", ct);
        if (!sonuc.Basarili)
            return await ReddetAsync(id, sonuc.Mesaj!, ct);

        Bildirim = "Gün olarak kaydedildi";
        return RedirectToPage("Gun", new { id = gunId });
    }

    public async Task<IActionResult> OnPostSilAsync(Guid id, CancellationToken ct)
    {
        var a = await db.Antrenmanlar.FindAsync([id], ct);
        if (a is null)
            return RedirectToPage("Index");

        await AntrenmanIslemleri.SilAsync(db, a, ct);
        Bildirim = "Antrenman silindi";
        return RedirectToPage("Index");
    }

    private async Task<bool> YukleAsync(Guid id, CancellationToken ct)
    {
        if (await SporRaporu.AntrenmanAsync(db, id, ct) is not { } a)
            return false;

        Bugun = AntrenmanIslemleri.Bugun(saat);
        A = a;
        Hareketler = await SporIslemleri.HareketlerAsync(db, false, ct);
        return true;
    }
}
