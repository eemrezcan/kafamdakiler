using Kafamdakiler.Aliskanliklar;
using Kafamdakiler.Data;
using Kafamdakiler.Dosyalar;
using Microsoft.EntityFrameworkCore;

namespace Kafamdakiler.Yakalamalar;

// The write rules of captures. The /api endpoints and the Razor pages both call these, so a rule lives in one place.
public static class YakalamaIslemleri
{
    public static async Task<(Sonuc Sonuc, Yakalama? Yakalama)> OlusturAsync(AppDbContext db, YakalamaYazDto dto, CancellationToken ct)
    {
        if (await FotografHatasi(db, dto.FotografId, null, ct) is { } hata)
            return (hata, null);

        var y = new Yakalama();
        if (dto.Id is { } id)
            y.Id = id;
        Uygula(y, dto);
        OkumayiSifirla(y);
        db.Yakalamalar.Add(y);
        await db.SaveChangesAsync(ct);
        return (Sonuc.Tamam, y);
    }

    public static async Task<Sonuc> GuncelleAsync(AppDbContext db, DosyaDeposu depo, Yakalama y, YakalamaYazDto dto, CancellationToken ct)
    {
        if (y.Durum != YakalamaDurumu.Bekliyor)
            return Sonuc.Catisma("Yalnız bekleyen yakalama değiştirilebilir.");
        if (dto.FotografId != y.FotografId && await FotografHatasi(db, dto.FotografId, y.Id, ct) is { } hata)
            return hata;

        var eskiFotograf = y.FotografId;
        var eski = Icerik(y);
        try
        {
            await using var islem = await db.Database.BeginTransactionAsync(ct);
            await YakalamaGecisleri.KilitleAsync(db, y.Id, ct);
            Uygula(y, dto);
            // What Claude read changed: what it suggested from the old one goes, and the new one is read (unless it is switched off).
            if (Icerik(y) != eski)
            {
                await YakalamaGecisleri.OnerileriKaldirAsync(db, y.Id, ct);
                OkumayiSifirla(y);
            }

            await db.SaveChangesAsync(ct);
            await islem.CommitAsync(ct);
        }
        catch (DbUpdateConcurrencyException)
        {
            // Somebody else changed the capture (or one of its suggestions) between our read and our save.
            return Sonuc.Catisma(DegistiMesaji);
        }

        // A replaced or removed photo is no longer used by anything: remove it from the disk too.
        if (eskiFotograf is { } kalkan && kalkan != y.FotografId)
            await depo.SilAsync([kalkan], ct);

        return Sonuc.Tamam;
    }

    public static async Task<Sonuc> SilAsync(AppDbContext db, DosyaDeposu depo, Yakalama y, CancellationToken ct)
    {
        if (y.Durum == YakalamaDurumu.BeyneGitti)
            return Sonuc.Catisma("Beyne gitmiş yakalama silinemez.");

        var fotograf = y.FotografId;
        try
        {
            await using var islem = await db.Database.BeginTransactionAsync(ct);
            await YakalamaGecisleri.KilitleAsync(db, y.Id, ct);
            // The suggestions that wait go with it; what was already set up stays (its link to the capture is emptied).
            await YakalamaGecisleri.OnerileriKaldirAsync(db, y.Id, ct);
            db.Yakalamalar.Remove(y);
            await db.SaveChangesAsync(ct);
            await islem.CommitAsync(ct);
        }
        catch (DbUpdateConcurrencyException)
        {
            return Sonuc.Catisma(DegistiMesaji);
        }

        if (fotograf is { } f)
            await depo.SilAsync([f], ct);

        return Sonuc.Tamam;
    }

    // "The Claude on the computer handled it" (K-0042/m03). Saying it again changes nothing.
    public static Task<(Sonuc Sonuc, Yakalama? Yakalama)> IslendiAsync(AppDbContext db, Guid id, DateTimeOffset simdi, CancellationToken ct) =>
        SiraylaAsync(db, id, y =>
        {
            if (y.Durum != YakalamaDurumu.Islendi)
                YakalamaGecisleri.Isle(y, simdi);
            return Sonuc.Tamam;
        }, ct);

    // Back from İşlenenler to the list. What was set up stays, and the capture is not read again.
    public static Task<(Sonuc Sonuc, Yakalama? Yakalama)> GeriKoyAsync(AppDbContext db, Guid id, CancellationToken ct) =>
        SiraylaAsync(db, id, y =>
        {
            if (y.Durum == YakalamaDurumu.BeyneGitti)
                return Sonuc.Catisma("Beyne gitmiş yakalama geri konamaz.");
            if (y.Durum == YakalamaDurumu.Islendi)
                YakalamaGecisleri.GeriKoy(y);
            return Sonuc.Tamam;
        }, ct);

    // Asks for the reading once more after every try failed. A capture that already waits to be read is left as it is.
    public static Task<(Sonuc Sonuc, Yakalama? Yakalama)> YenidenOkuAsync(AppDbContext db, Guid id, CancellationToken ct) =>
        SiraylaAsync(db, id, y =>
        {
            if (y.Durum != YakalamaDurumu.Bekliyor)
                return Sonuc.Catisma("Yalnız bekleyen yakalama okutulabilir.");
            if (y.Okuma == YakalamaOkumasi.Bekliyor)
                return Sonuc.Tamam;
            if (y.Okuma != YakalamaOkumasi.Okunamadi)
                return Sonuc.Catisma("Yalnız okunamayan yakalama yeniden okutulur.");

            OkumayiSifirla(y);
            return Sonuc.Tamam;
        }, ct);

    // Reads the capture under its row lock, so a repeat or a second request sees what the first one wrote. Null capture: not found.
    private static async Task<(Sonuc, Yakalama?)> SiraylaAsync(AppDbContext db, Guid id, Func<Yakalama, Sonuc> degistir, CancellationToken ct)
    {
        await using var islem = await db.Database.BeginTransactionAsync(ct);
        await YakalamaGecisleri.KilitleAsync(db, id, ct);
        if (await db.Yakalamalar.FindAsync([id], ct) is not { } y)
            return (Sonuc.Tamam, null);

        var sonuc = degistir(y);
        if (sonuc.Basarili)
        {
            await db.SaveChangesAsync(ct);
            await islem.CommitAsync(ct);
        }

        return (sonuc, y);
    }

    // What a reading is made from: when any of it changes, the capture is read again.
    private static (string? Metin, Guid? FotografId, bool ClaudeBaksin) Icerik(Yakalama y) => (y.Metin, y.FotografId, y.ClaudeBaksin);

    private static void OkumayiSifirla(Yakalama y)
    {
        y.Okuma = y.ClaudeBaksin ? YakalamaOkumasi.Bekliyor : YakalamaOkumasi.Kapali;
        y.OkumaDenemesi = 0;
        y.SonrakiOkumaAni = null;
    }

    private static void Uygula(Yakalama y, YakalamaYazDto dto)
    {
        y.Metin = string.IsNullOrWhiteSpace(dto.Metin) ? null : dto.Metin.Trim();
        y.FotografId = dto.FotografId;
        y.Hedef = string.IsNullOrWhiteSpace(dto.Hedef) ? null : dto.Hedef;
        y.ClaudeBaksin = dto.ClaudeBaksin ?? y.ClaudeBaksin;
        y.YakalandiAt = dto.YakalandiAt!.Value.ToUniversalTime();
        y.GuncellendiAt = DateTimeOffset.UtcNow;
    }

    // Two writes at once: the second one is told to read again.
    // The phone's queue sends a 409 again when its text carries "İstek işleniyor" (esitleyici.dart) and gives up on any
    // other one, so keep those words: this conflict passes on the next try.
    private const string DegistiMesaji = "İstek işleniyor: yakalama bu arada değişti; biraz sonra tekrar dene.";

    private static Task<Sonuc?> FotografHatasi(AppDbContext db, Guid? fotografId, Guid? kendisi, CancellationToken ct) =>
        FotografKurali.HataAsync(db, fotografId, null, kendisi, ct);
}
