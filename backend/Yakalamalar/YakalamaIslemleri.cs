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
        Uygula(y, dto);
        try
        {
            await db.SaveChangesAsync(ct);
        }
        catch (DbUpdateConcurrencyException)
        {
            // Somebody else changed the capture between our read and our save.
            return Sonuc.Catisma(DegistiMesaji);
        }

        // A replaced or removed photo is no longer used by anything: remove it from the disk too.
        if (eskiFotograf is { } eski && eski != y.FotografId)
            await depo.SilAsync([eski], ct);

        return Sonuc.Tamam;
    }

    public static async Task<Sonuc> SilAsync(AppDbContext db, DosyaDeposu depo, Yakalama y, CancellationToken ct)
    {
        if (y.Durum != YakalamaDurumu.Bekliyor)
            return Sonuc.Catisma("Yalnız bekleyen yakalama silinebilir.");

        var fotograf = y.FotografId;
        db.Yakalamalar.Remove(y);
        try
        {
            await db.SaveChangesAsync(ct);
        }
        catch (DbUpdateConcurrencyException)
        {
            return Sonuc.Catisma(DegistiMesaji);
        }

        if (fotograf is { } f)
            await depo.SilAsync([f], ct);

        return Sonuc.Tamam;
    }

    private static void Uygula(Yakalama y, YakalamaYazDto dto)
    {
        y.Metin = string.IsNullOrWhiteSpace(dto.Metin) ? null : dto.Metin.Trim();
        y.FotografId = dto.FotografId;
        y.Hedef = string.IsNullOrWhiteSpace(dto.Hedef) ? null : dto.Hedef;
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
