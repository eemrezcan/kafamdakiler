using System.Text.Json;
using Kafamdakiler.Beyin;
using Kafamdakiler.Hatirlaticilar;
using Kafamdakiler.Takvim;
using Microsoft.EntityFrameworkCore;
using Npgsql;

namespace Kafamdakiler.Yapilacaklar;

// "Bugünlük" (K-0046/m03) and taking a to-do of the task off the day again (K-0046/m05). Nothing here writes to the brain: the day's work
// is a to-do of the app that is done, and the task stays open. Because that to-do is done, the day does not list the task again; the next
// day it does, when it is due. The reminders of the item that would still speak today are moved on, and what was moved is kept on the
// to-do so that taking the tick back puts it all as it was.
public partial class GunIslemleri
{
    // `Yeni`: the to-do was made by the tick (a task or a reminder row had none), so taking it back removes it. Written camelCase: the unique
    // index of one such to-do per day and task reads `yeni`.
    private record GunlukKapanisKaydi(bool Yeni, List<HatirlaticiIzi> Hatirlaticilar, List<Guid> Olaylar);

    private record HatirlaticiIzi(Guid Id, DateTimeOffset SonrakiAn, DateTimeOffset? ErteleAn);

    // Null when the item hangs on no task (or is a repeating reminder, which never finishes one): the caller ticks it as usual.
    private async Task<YazmaYaniti?> BugunlukKapatAsync(DateOnly gun, char onek, string deger, int? sureDk, CancellationToken ct)
    {
        var simdi = saat.GetUtcNow();
        Yapilacak? y;
        string gorev;
        var yeni = false;
        await using var islem = await db.Database.BeginTransactionAsync(ct);

        if (onek == 'm')
        {
            y = await YapilacakBulAsync(deger, ct);
            if (y is null)
                return YapilacakYok;
            if (y.GorevKimligi is null)
                return null;

            gorev = y.GorevKimligi;
        }
        else
        {
            Hatirlatici? h = null;
            if (onek == 'h')
            {
                h = await db.Hatirlaticilar.FindAsync([Guid.Parse(deger)], ct);
                if (h is not { Tekrar: Tekrar.Yok, Durum: HatirlaticiDurumu.Acik, GorevKimligi: not null })
                    return null;
            }

            gorev = h?.GorevKimligi ?? deger;
            // An open to-do first: the task may have been taken on again after it was closed for today.
            y = await db.Yapilacaklar.FirstOrDefaultAsync(x => x.Gun == gun && x.GorevKimligi == gorev && x.Durum == YapilacakDurumu.Acik, ct);
            if (y is null)
            {
                // Closed for today already: the same answer. A reminder set since then is quieted too, so its tick does not do nothing.
                if (await db.Yapilacaklar.FirstOrDefaultAsync(x => x.Gun == gun && x.GorevKimligi == gorev && x.GunlukKapanis != null, ct) is { } kapali)
                {
                    await SonradanKurulanlariSusturAsync(kapali, gorev, simdi, ct);
                    await islem.CommitAsync(ct);
                    return YazmaYaniti.Tamam(new YaptimYanitiDto(await OgeAsync(kapali, ct), [], null));
                }

                var bulunan = await GorevBulAsync(gorev, ct);
                // A reminder has its own title: it closes for today also when the brain cannot be read.
                if (bulunan.Hata is not null && h is null)
                    return bulunan.Hata;

                yeni = true;
                y = YeniYapilacak(
                    gun, Kisalt(h?.Baslik ?? bulunan.Gorev!.Baslik, EnUzunBaslik), null, null, null, bulunan.Gorev?.Proje ?? bulunan.Gorev?.Alan, gorev,
                    await SiradakiSiraAsync(gun, ct), simdi, OncelikYardimcisi.Beyinden(bulunan.Gorev?.Oncelik));
                db.Yapilacaklar.Add(y);
            }
        }

        if (!yeni)
        {
            if (y.Durum == YapilacakDurumu.Yapildi)
                return YazmaYaniti.Tamam(new YaptimYanitiDto(await OgeAsync(y, ct), [], null));

            // Takes the row's lock, so that of two requests at once only one moves the reminders.
            var id = y.Id;
            if (await db.Yapilacaklar.Where(x => x.Id == id && x.Durum == YapilacakDurumu.Acik)
                    .ExecuteUpdateAsync(s => s.SetProperty(x => x.UpdatedAt, simdi), ct) == 0)
            {
                await db.Entry(y).ReloadAsync(ct);
                return YazmaYaniti.Tamam(new YaptimYanitiDto(await OgeAsync(y, ct), [], null));
            }
        }

        var kayit = await HatirlaticilariSusturAsync(y.Id.ToString(), gorev, yeni, simdi, ct);
        y.Durum = YapilacakDurumu.Yapildi;
        y.YapilmaAni = simdi;
        y.UpdatedAt = simdi;
        y.GercekSureDk = sureDk ?? y.GercekSureDk;
        y.GunlukKapanis = JsonSerializer.Serialize(kayit, JsonSerializerOptions.Web);
        try
        {
            await db.SaveChangesAsync(ct);
            await islem.CommitAsync(ct);
        }
        catch (DbUpdateException e) when (e.InnerException is PostgresException { SqlState: PostgresErrorCodes.UniqueViolation })
        {
            // Two ticks at once on a task with no to-do: the other one made it.
            await islem.RollbackAsync(ct);
            db.ChangeTracker.Clear();
            y = await db.Yapilacaklar.FirstAsync(x => x.Gun == gun && x.GorevKimligi == gorev && x.GunlukKapanis != null, ct);
        }

        return YazmaYaniti.Tamam(new YaptimYanitiDto(await OgeAsync(y, ct), [], null));
    }

    // What was quieted now joins what the to-do already keeps, so one "geri al" puts all of it back.
    private async Task SonradanKurulanlariSusturAsync(Yapilacak kapali, string gorev, DateTimeOffset simdi, CancellationToken ct)
    {
        var kayit = JsonSerializer.Deserialize<GunlukKapanisKaydi>(kapali.GunlukKapanis!, JsonSerializerOptions.Web)!;
        var sonra = await HatirlaticilariSusturAsync(kapali.Id.ToString(), gorev, kayit.Yeni, simdi, ct);
        if (sonra.Hatirlaticilar.Count == 0)
            return;

        kapali.GunlukKapanis = JsonSerializer.Serialize(
            kayit with { Hatirlaticilar = [.. kayit.Hatirlaticilar, .. sonra.Hatirlaticilar], Olaylar = [.. kayit.Olaylar, .. sonra.Olaylar] },
            JsonSerializerOptions.Web);
        await db.SaveChangesAsync(ct);
    }

    // The open reminders of the to-do and of the task whose moment is today or has passed: a one-off waits until tomorrow, a repeating one
    // counts today's turn and goes on. The changes are in the context; the caller saves.
    private async Task<GunlukKapanisKaydi> HatirlaticilariSusturAsync(string yapilacakId, string gorev, bool yeni, DateTimeOffset simdi, CancellationToken ct)
    {
        var bugun = GunSiniri.Bugun(simdi);
        var bugunSonu = TakvimZamani.GunAraligi(bugun).Son;
        var adaylar = await db.Hatirlaticilar
            .Where(h => h.Durum == HatirlaticiDurumu.Acik && (h.GorevKimligi == gorev || h.MaddeId == yapilacakId)
                && (h.ErteleAn ?? h.SonrakiAn) < bugunSonu)
            .ToListAsync(ct);

        var izler = new List<HatirlaticiIzi>();
        foreach (var h in adaylar)
        {
            izler.Add(new HatirlaticiIzi(h.Id, h.SonrakiAn, h.ErteleAn));
            if (h.Tekrar == Tekrar.Yok)
            {
                var yarin = HatirlaticiHesap.An(bugun.AddDays(1), h.Saat ?? ayar.VarsayilanSaat);
                h.ErteleAn = yarin < bugunSonu ? yarin.AddDays(1) : yarin;
            }
            else
            {
                HatirlaticiIslemleri.Yaptim(db, h, ayar.VarsayilanSaat, simdi);
            }
        }

        var olaylar = db.ChangeTracker.Entries<HatirlaticiOlayi>().Where(e => e.State == EntityState.Added).Select(e => e.Entity.Id).ToList();
        return new GunlukKapanisKaydi(yeni, izler, olaylar);
    }

    // Taking a "bugünlük" tick back: the reminders that are still open go where they were, and the to-do is open again, or gone when the
    // tick made it (the task's own row is then back on the day).
    private async Task<YazmaYaniti> BugunlukGeriAlAsync(Yapilacak y, CancellationToken ct)
    {
        var kayit = JsonSerializer.Deserialize<GunlukKapanisKaydi>(y.GunlukKapanis!, JsonSerializerOptions.Web)!;
        var idler = kayit.Hatirlaticilar.Select(i => i.Id).ToList();
        var hatirlaticilar = await db.Hatirlaticilar.Where(h => idler.Contains(h.Id) && h.Durum == HatirlaticiDurumu.Acik).ToListAsync(ct);
        foreach (var h in hatirlaticilar)
        {
            var iz = kayit.Hatirlaticilar.First(i => i.Id == h.Id);
            h.SonrakiAn = iz.SonrakiAn;
            h.ErteleAn = iz.ErteleAn;
        }

        db.HatirlaticiOlaylari.RemoveRange(await db.HatirlaticiOlaylari.Where(o => kayit.Olaylar.Contains(o.Id)).ToListAsync(ct));
        y.Durum = YapilacakDurumu.Acik;
        y.YapilmaAni = null;
        y.GunlukKapanis = null;
        y.UpdatedAt = saat.GetUtcNow();
        var oge = await OgeAsync(y, ct);
        if (kayit.Yeni)
            db.Yapilacaklar.Remove(y);
        await db.SaveChangesAsync(ct);
        return YazmaYaniti.Tamam(new YaptimYanitiDto(oge, [], null));
    }

    // "Bugünde" pressed again: the day's open to-dos of the task go. The reminders set on them are the person's: they stay on the task
    // and ring at their time (unlike deleting a to-do, which takes its reminders with it). Nothing there is nothing to do.
    public async Task<YazmaYaniti> BugundenCikarAsync(DateOnly gun, string gorevKimligi, CancellationToken ct)
    {
        var yapilacaklar = await db.Yapilacaklar.Where(y => y.Gun == gun && y.GorevKimligi == gorevKimligi && y.Durum == YapilacakDurumu.Acik)
            .ToListAsync(ct);
        var maddeIdleri = yapilacaklar.Select(y => y.Id.ToString()).ToList();
        foreach (var h in await db.Hatirlaticilar.Where(h => maddeIdleri.Contains(h.MaddeId!)).ToListAsync(ct))
            (h.MaddeId, h.MaddeTarihi, h.GorevKimligi) = (null, null, gorevKimligi);

        db.Yapilacaklar.RemoveRange(yapilacaklar);
        await db.SaveChangesAsync(ct);
        return YazmaYaniti.Tamam(new BugundenCikarYanitiDto(gorevKimligi, yapilacaklar.Count));
    }
}
