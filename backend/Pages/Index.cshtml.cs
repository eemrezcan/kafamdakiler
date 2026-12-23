using Kafamdakiler.Aliskanliklar;
using Kafamdakiler.Beyin;
using Kafamdakiler.Data;
using Kafamdakiler.Hatirlaticilar;
using Kafamdakiler.Yapilacaklar;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using Npgsql;

namespace Kafamdakiler.Pages;

// The home page, "Bugün" (K-0024): the one view of a day (GunGorunumuServisi, the same as GET /api/gun/{tarih}) with its writes
// (GunSayfasi). On top the assistant's short summary and the weight of the day, then what yesterday left, the habits and the one list of
// plan items, tasks, reminders and calendar events with one "yaptım". It shows today by the brain's own day-turn rule
// (05:00); a dated address goes to that day on the calendar. The habits (a compact strip) do not depend on the plan, and a failing read only
// drops them.
public class IndexModel(
    BeyinIstemcisi beyin, ILogger<BeyinIstemcisi> gunluk, GunGorunumuServisi gunServisi, GunIslemleri islemler, AppDbContext db,
    HatirlaticiAyari hatirlaticiAyari, TimeProvider saat)
    : GunSayfasi(beyin, gunluk, gunServisi, islemler, db, hatirlaticiAyari, saat)
{
    // Today, by the brain's day-turn rule.
    public DateOnly Tarih => Bugun;

    // The day as the day view builds it; null when it could not be built (the page then says so).
    public GunGorunumuDto? Gorunum { get; private set; }

    // Why the brain's tasks are missing from the list, for the person (the to-dos of the app are there either way). Null when nothing is missing.
    public string? GorevUyarisi => Gorunum?.Kaynaklar.Plan == "okunamadi"
        ? "Beyindeki görevler şu an okunamadı; yapılacaklar ve etkinlikler burada, görev satırları eksik olabilir."
        : null;

    // The habits planned for today, as the same cards as the habits page (tick, −/+, "Nereye kadar geldin?" work here too).
    public List<AliskanlikDto> BugunkuAliskanliklar { get; private set; } = [];

    // Forms are offered for an open day only.
    public bool Yazilabilir => Gorunum is { Kapandi: false };

    public async Task<IActionResult> OnGetAsync(string? tarih, CancellationToken ct)
    {
        // A day opened by its address: the page for other days is gone, the calendar shows them (K-0042).
        if (!string.IsNullOrWhiteSpace(tarih))
            return LocalRedirect(EskiAdresler.GunAdresi(tarih, Bugun));

        try
        {
            Gorunum = await GunServisi.GetirAsync(Tarih, KullaniciId, ct);
        }
        catch (Exception e) when (e is not OperationCanceledException)
        {
            Gunluk.LogError(e, "The day view of the home page failed.");
        }

        await BeyinListeleriniYukleAsync(Gorunum, ct);
        await AliskanliklariYukleAsync(ct);
        return Page();
    }

    private async Task AliskanliklariYukleAsync(CancellationToken ct)
    {
        try
        {
            var liste = await Db.Aliskanliklar.Where(a => !a.Arsivlendi).OrderBy(a => a.Sira).ThenBy(a => a.CreatedAt).ToListAsync(ct);
            var dtolar = await AliskanlikEndpoints.DtoYapAsync(Db, liste, ct);
            BugunkuAliskanliklar.AddRange(dtolar.Where(a => a.Bugun.Planli));
        }
        catch (Exception e) when (e is not OperationCanceledException)
        {
            Gunluk.LogError(e, "The habits of the home page failed.");
        }
    }

    // "Bugüne al" on a leftover of an earlier day: the to-do moves to the day of the list (POST /api/gun/{tarih}/dunden/{id}/al).
    public async Task<IActionResult> OnPostDundenAlAsync(string? tarih, string? madde)
    {
        if (GunBul(tarih) is not { } gun)
            return DonusSonucu();

        return Guid.TryParse(madde, out var yapilacakId)
            ? Don(await Islemler.DundenAlAsync(gun, yapilacakId.ToString(), CancellationToken.None), "Bu güne alındı")
            : Reddet("Yapılacak kimliği geçerli bir Guid olmalı.");
    }

    // "Bırak" on a leftover: nothing is deleted, the item only leaves this day's list. Same rows as POST /api/gun/{tarih}/dunden/{id}/birak
    // (so the phone and the web let go of the same things); repeating it changes nothing.
    public async Task<IActionResult> OnPostDundenBirakAsync(string? tarih, string? madde)
    {
        if (GunBul(tarih) is not { } gun)
            return DonusSonucu();
        if (!Guid.TryParse(madde, out var yapilacakId))
            return Reddet("Yapılacak kimliği geçerli bir Guid olmalı.");
        if (KullaniciId is not { } kullaniciId)
            return Challenge();

        var temiz = yapilacakId.ToString();
        if (!await Db.BirakilanMaddeler.AnyAsync(b => b.Tarih == gun && b.MaddeId == temiz && b.KullaniciId == kullaniciId))
        {
            Db.BirakilanMaddeler.Add(new BirakilanMadde { Tarih = gun, MaddeId = temiz, KullaniciId = kullaniciId, BirakmaAni = Saat.GetUtcNow() });
            try
            {
                await Db.SaveChangesAsync();
            }
            catch (DbUpdateException e) when (e.InnerException is PostgresException { SqlState: PostgresErrorCodes.UniqueViolation })
            {
                // Two requests at once: the other one wrote it, which is what was asked.
            }
        }

        Bildirim = "Listeden çıkarıldı";
        return DonusSonucu();
    }
}
