using Kafamdakiler.Beyin;
using Kafamdakiler.Data;
using Kafamdakiler.Yapilacaklar;
using Microsoft.EntityFrameworkCore;

namespace Kafamdakiler.Hatirlaticilar;

// What a chain step did: the ids of what closed along the way ("h:<guid>", "m:<id>", "g:<slug>") and, when a step did not go through, a
// fixed sentence for the person (the log has the rest).
public record ZincirSonucu(List<string> Kimlikler, string? Hata)
{
    public static ZincirSonucu Bos => new([], null);
}

// The chain between a task (or a to-do of the app) and the reminder tied to it (K-0037/m01, K-0040/m05), in both directions. It lives here, apart
// from the endpoints, so every way of finishing an item goes through the same rules: "yaptım" of the day view, "yaptım" of a reminder (the
// app, the notification button) and the approval queue's task closing.
//
// Item or task done -> the reminder tied to it is done too. A task finished (by any route) closes every reminder tied to it for good
// (`Tamam`, a repeating one too: nothing is left to remind of). A to-do ticked counts the turn of the reminders tied to it (a one-off
// closes, a repeating one moves to its next turn: the same progress as its own "yaptım"). Reminder done -> the to-do is ticked, and the task
// finished when the to-do (or the reminder itself) is tied to one. A repeating reminder only ticks the to-do of its own day and never
// finishes the task. A failed brain step never undoes the reminder's side.
public static class HatirlaticiZinciri
{
    // Items -> reminders. Changes (in the context; the caller saves) every open reminder tied to what was done. `gorevKimligi` is a task that
    // is finished: its reminders close for good. `maddeId` is the Guid text of a to-do that was ticked: its reminders count the turn.
    // `haric` is the reminder that started the chain, which is already done.
    public static async Task<List<string>> YapildiAsync(
        AppDbContext db, string? maddeId, string? gorevKimligi, TimeOnly varsayilan, DateTimeOffset simdi, CancellationToken ct, Guid? haric = null)
    {
        if (maddeId is null && gorevKimligi is null)
            return [];

        var haricId = haric ?? Guid.Empty;
        var adaylar = await db.Hatirlaticilar
            .Where(h => h.Durum == HatirlaticiDurumu.Acik && h.Id != haricId
                && ((maddeId != null && h.MaddeId == maddeId) || (gorevKimligi != null && h.GorevKimligi == gorevKimligi)))
            .OrderBy(h => h.Id).ToListAsync(ct);

        var kapanan = new List<string>();
        foreach (var h in adaylar)
        {
            // The finished task wins: a reminder tied to it ends, even when it is also tied to the to-do that was ticked.
            var gorevBitti = gorevKimligi is not null && h.GorevKimligi == gorevKimligi;
            var sonuc = gorevBitti ? HatirlaticiIslemleri.Kapat(db, h, simdi) : HatirlaticiIslemleri.Yaptim(db, h, varsayilan, simdi);
            if (sonuc.Basarili)
                kapanan.Add($"h:{h.Id}");
        }

        return kapanan;
    }

    // A to-do was ticked (the caller has marked it): the reminders tied to it count the turn and, when the brain finished its task
    // (`gorevKapandi`), the task's reminders close for good. Returns the ids that closed, the task's included.
    public static async Task<ZincirSonucu> YapilacakYapildiAsync(
        AppDbContext db, Yapilacak y, bool gorevKapandi, TimeOnly varsayilan, DateTimeOffset simdi, ILogger log, CancellationToken ct, Guid? haric = null)
    {
        try
        {
            var gorev = gorevKapandi ? y.GorevKimligi : null;
            var kimlikler = await YapildiAsync(db, y.Id.ToString(), gorev, varsayilan, simdi, ct, haric);
            if (gorev is not null)
                kimlikler.Insert(0, $"g:{gorev}");
            await db.SaveChangesAsync(ct);
            return new ZincirSonucu(kimlikler, null);
        }
        catch (Exception e) when (e is not OperationCanceledException)
        {
            log.LogError(e, "Closing the reminders of a ticked to-do failed (to-do {Id})", y.Id);
            return new ZincirSonucu([], "Bağlı hatırlatıcı kapatılamadı.");
        }
    }

    public static async Task<ZincirSonucu> GorevBitirildiAsync(
        AppDbContext db, string kimlik, TimeOnly varsayilan, DateTimeOffset simdi, ILogger log, CancellationToken ct, Guid? haric = null)
    {
        try
        {
            var kimlikler = await YapildiAsync(db, null, kimlik, varsayilan, simdi, ct, haric);
            await db.SaveChangesAsync(ct);
            return new ZincirSonucu(kimlikler, null);
        }
        catch (Exception e) when (e is not OperationCanceledException)
        {
            log.LogError(e, "Closing the reminders of a finished task failed (task {Kimlik})", kimlik);
            return new ZincirSonucu([], "Bağlı hatırlatıcı kapatılamadı.");
        }
    }
}

// Reminders -> items. The reminder has already been marked done by the caller. The to-do is ticked in the database; only its task needs the brain.
public class HatirlaticiZinciriServisi(
    AppDbContext db, BeyinIstemcisi beyin, HatirlaticiAyari ayar, TimeProvider saat, ILogger<HatirlaticiZinciriServisi> log)
{
    // `hedefAn` is the moment of the turn that was done (read before the reminder moved on): it names the day of a repeating reminder's turn.
    public async Task<ZincirSonucu> HatirlaticiYapildiAsync(Hatirlatici h, DateTimeOffset hedefAn, CancellationToken ct)
    {
        if (h.MaddeId is null && h.GorevKimligi is null)
            return ZincirSonucu.Bos;

        try
        {
            var simdi = saat.GetUtcNow();
            var tekrarli = h.Tekrar != Tekrar.Yok;
            var yapilacak = h.MaddeId is not null && Guid.TryParse(h.MaddeId, out var yapilacakId)
                ? await db.Yapilacaklar.FirstOrDefaultAsync(y => y.Id == yapilacakId, ct)
                : null;

            if (yapilacak is not null)
            {
                // A repeating reminder ticks the to-do only on the day the to-do belongs to, and never finishes the task.
                if (tekrarli && GunSiniri.Bugun(hedefAn) != yapilacak.Gun)
                    return ZincirSonucu.Bos;

                if (yapilacak.Durum == YapilacakDurumu.Acik)
                {
                    yapilacak.Durum = YapilacakDurumu.Yapildi;
                    yapilacak.YapilmaAni = simdi;
                    yapilacak.UpdatedAt = simdi;
                    await db.SaveChangesAsync(ct);
                }

                string? hata = null;
                var gorevKapandi = false;
                if (!tekrarli && yapilacak.GorevKimligi is { } gorev)
                {
                    var bitti = await BeyinYazma.GorevBitir(gorev, beyin, log, saat, ct);
                    gorevKapandi = bitti.Basarili;
                    if (!bitti.Basarili)
                        hata = BeyinHatasi(bitti, "Bağlı görev bitirilemedi");
                }

                var zincir = await HatirlaticiZinciri.YapilacakYapildiAsync(db, yapilacak, gorevKapandi, ayar.VarsayilanSaat, simdi, log, ct, haric: h.Id);
                zincir.Kimlikler.Insert(0, $"m:{yapilacak.Id}");
                return hata is null ? zincir : zincir with { Hata = hata };
            }

            // A reminder tied to a task only (or to a to-do that is gone): a repeating one never finishes the task.
            if (h.GorevKimligi is null || tekrarli)
                return ZincirSonucu.Bos;

            var gorevBitti = await BeyinYazma.GorevBitir(h.GorevKimligi, beyin, log, saat, ct);
            if (!gorevBitti.Basarili)
                return new ZincirSonucu([], BeyinHatasi(gorevBitti, "Bağlı görev bitirilemedi"));

            var digerleri = await HatirlaticiZinciri.GorevBitirildiAsync(db, h.GorevKimligi, ayar.VarsayilanSaat, simdi, log, ct, haric: h.Id);
            digerleri.Kimlikler.Insert(0, $"g:{h.GorevKimligi}");
            return digerleri;
        }
        catch (Exception e) when (e is not OperationCanceledException)
        {
            log.LogError(e, "The chain step after a reminder was done failed ({Id})", h.Id);
            return new ZincirSonucu([], "Bağlı iş işaretlenirken beklenmeyen bir hata oldu.");
        }
    }

    // A fixed sentence: the brain's own message can hold paths and went to the log already. An uncertain answer says so.
    internal static string BeyinHatasi(YazmaYaniti yanit, string baslangic) => yanit.Tur == YazmaTuru.Belirsiz
        ? $"{baslangic}: beyin zamanında cevap vermedi, yazılmış olabilir. İşler sekmesinden görevi kontrol et."
        : $"{baslangic}: {yanit.Baslik ?? "beyin kabul etmedi"}.";
}
