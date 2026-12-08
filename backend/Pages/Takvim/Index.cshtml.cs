using System.Globalization;
using Kafamdakiler.Beyin;
using Kafamdakiler.Data;
using Kafamdakiler.Hatirlaticilar;
using Kafamdakiler.Yapilacaklar;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;

namespace Kafamdakiler.Pages.Takvim;

// "Takvim" (K-0024): a month grid or one week with what each day holds, the list of the chosen day (the same rows, weight and writes as Bugün,
// and its hour-by-hour view) and what is coming. The grid and the coming list are the range view of GET /api/takvim (TakvimAraligiServisi), the
// day is the day view. The new-item form lives here, with its reminder options. Reminders have no tab of their own any more: a reminder shows
// on its day, and the old reminder pages stay reachable from here.
public class IndexModel(
    BeyinIstemcisi beyin, ILogger<BeyinIstemcisi> gunluk, GunGorunumuServisi gunServisi, GunIslemleri islemler, AppDbContext db,
    HatirlaticiAyari hatirlaticiAyari, TimeProvider saat, TakvimAraligiServisi araliklar)
    : GunSayfasi(beyin, gunluk, gunServisi, islemler, db, hatirlaticiAyari, saat)
{
    // "ay" (the month the chosen day is in, whole weeks) or "hafta" (the week the chosen day is in).
    public string Mod { get; private set; } = "ay";

    public bool Haftalik => Mod == "hafta";

    // The first day of the month on show, and the chosen day.
    public DateOnly AyBasi { get; private set; }

    public DateOnly Secili { get; private set; }

    // The grid's days (whole weeks, Monday first) and the counts the range view gave for them; null when it could not be built.
    public DateOnly IlkGun { get; private set; }

    public int GunSayisi { get; private set; }

    public List<TakvimGunuDto> Gunler { get; private set; } = [];

    public bool AralikVar { get; private set; }

    public List<YapilacakDto> Yaklasan { get; private set; } = [];

    public GunGorunumuDto? SeciliGun { get; private set; }

    public string Adres(DateOnly ay, DateOnly gun, string? mod = null)
    {
        var m = mod ?? Mod;
        return $"/Takvim?ay={ay:yyyy-MM}&gun={gun:yyyy-MM-dd}" + (m == "hafta" ? "&mod=hafta" : "");
    }

    public string SeciliAdres => Adres(AyBasi, Secili);

    public string GunAdresi(DateOnly gun) => Adres(new DateOnly(gun.Year, gun.Month, 1), gun);

    public async Task<IActionResult> OnGetAsync(string? ay, string? gun, string? mod, CancellationToken ct)
    {
        Mod = mod == "hafta" ? "hafta" : "ay";

        // A day names its month; an unreadable month or day falls back to today's, never an error page.
        DateOnly? istenenGun = DateOnly.TryParseExact(gun, "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, out var g) && g.Year is >= 2000 and <= 2100 ? g : null;
        DateOnly? istenenAy = DateOnly.TryParseExact(ay + "-01", "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, out var a) && a.Year is >= 2000 and <= 2100 ? a : null;

        AyBasi = istenenAy ?? (istenenGun is { } ig ? new DateOnly(ig.Year, ig.Month, 1) : new DateOnly(Bugun.Year, Bugun.Month, 1));
        Secili = istenenGun is { } sg && sg.Year == AyBasi.Year && sg.Month == AyBasi.Month ? sg
            : Bugun.Year == AyBasi.Year && Bugun.Month == AyBasi.Month ? Bugun
            : AyBasi;

        if (Haftalik)
        {
            IlkGun = Secili.AddDays(-(((int)Secili.DayOfWeek + 6) % 7));
            GunSayisi = 7;
        }
        else
        {
            var kayma = ((int)AyBasi.DayOfWeek + 6) % 7;
            IlkGun = AyBasi.AddDays(-kayma);
            GunSayisi = (int)Math.Ceiling((kayma + DateTime.DaysInMonth(AyBasi.Year, AyBasi.Month)) / 7.0) * 7;
        }

        var sonGun = IlkGun.AddDays(GunSayisi - 1);

        try
        {
            var aralik = await araliklar.GetirAsync(IlkGun, sonGun, ct);
            Gunler = aralik.Gunler;
            Yaklasan = aralik.Yaklasan;
            AralikVar = true;
        }
        catch (Exception e) when (e is not OperationCanceledException)
        {
            Gunluk.LogError(e, "The range view of the calendar page failed.");
        }

        try
        {
            SeciliGun = await GunServisi.GetirAsync(Secili, KullaniciId, ct);
        }
        catch (Exception e) when (e is not OperationCanceledException)
        {
            Gunluk.LogError(e, "The day view of the calendar page failed.");
        }

        await BeyinListeleriniYukleAsync(SeciliGun, ct);
        return Page();
    }

    // A form's way back: the month (or week) and the day it was on.
    protected override IActionResult DonusSonucu() =>
        Donus is { Length: > 0 } adres && Url.IsLocalUrl(adres) ? LocalRedirect(adres) : RedirectToPage(null, new { ay = $"{Bugun:yyyy-MM}", gun = $"{Bugun:yyyy-MM-dd}" });
}
