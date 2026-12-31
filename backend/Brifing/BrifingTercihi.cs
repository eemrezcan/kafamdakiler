using System.Globalization;
using Kafamdakiler.Beyin;
using Kafamdakiler.Data;
using Microsoft.EntityFrameworkCore;

namespace Kafamdakiler.Brifing;

// What the person chose about the morning briefing (K-0049): on or off, and the hour (Istanbul). One row, always row 1; without
// a row the briefing is on and the `Brifing:Saat` setting decides the hour.
public class BrifingAyarlari
{
    public int Id { get; set; } = 1;
    public bool Acik { get; set; }
    public TimeOnly Saat { get; set; }
}

public record BrifingAyarlariDto(bool Acik, string Saat);

public class BrifingAyarlariYazDto
{
    public bool? Acik { get; set; }
    public string? Saat { get; set; }
}

public static class BrifingTercihi
{
    public static async Task<(bool Acik, TimeOnly Saat)> OkuAsync(AppDbContext db, BrifingAyari yedek, CancellationToken ct) =>
        await db.BrifingAyarlari.AsNoTracking().FirstOrDefaultAsync(ct) is { } satir ? (satir.Acik, satir.Saat) : (true, yedek.Saat);

    public static async Task<BrifingAyarlariDto> DtoAsync(AppDbContext db, BrifingAyari yedek, CancellationToken ct)
    {
        var (acik, saat) = await OkuAsync(db, yedek, ct);
        return new BrifingAyarlariDto(acik, saat.ToString("HH:mm", CultureInfo.InvariantCulture));
    }

    // Null when saved; else the field and what is wrong with it. An hour before the day turns (05:00) would make "today's"
    // briefing about yesterday.
    public static async Task<(string Alan, string Mesaj)?> YazAsync(AppDbContext db, bool? acik, string? saat, CancellationToken ct)
    {
        if (acik is not { } a)
            return ("acik", "Açık mı kapalı mı: acik zorunlu.");
        if (!TimeOnly.TryParseExact(saat?.Trim(), ["H:mm", "H:mm:ss"], CultureInfo.InvariantCulture, DateTimeStyles.None, out var s))
            return ("saat", "Saat HH:mm biçiminde olmalı.");
        if (s.Hour < GunSiniri.DonusSaati)
            return ("saat", "Saat 05:00 ya da sonrası olmalı: gün 05:00'te döner.");

        var satir = await db.BrifingAyarlari.FirstOrDefaultAsync(ct);
        if (satir is null)
        {
            satir = new BrifingAyarlari();
            db.BrifingAyarlari.Add(satir);
        }

        satir.Acik = a;
        satir.Saat = new TimeOnly(s.Hour, s.Minute);
        await db.SaveChangesAsync(ct);
        return null;
    }
}
