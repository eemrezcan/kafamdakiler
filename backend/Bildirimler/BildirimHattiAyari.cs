using System.Globalization;

namespace Kafamdakiler.Bildirimler;

// The "BildirimHatti" settings: the one server-side timer behind the reminders and the brain's tasks.
public class BildirimHattiAyari
{
    // How often the reminders are looked at, and how long after start-up the first look comes.
    public TimeSpan KontrolAraligi { get; init; } = TimeSpan.FromMinutes(1);

    public TimeSpan IlkGecikme { get; init; } = TimeSpan.FromSeconds(30);

    // A reminder whose moment passed while the server was down is still sent if it is this late at most; an older one is skipped
    // (a "call Ali" at 09:00 that arrives at 15:00 would only confuse).
    public TimeSpan EnGecGecikme { get; init; } = TimeSpan.FromMinutes(15);

    // The hours (Istanbul) the brain's tasks are looked at, and how long after the hour a late round still counts as that hour's.
    public IReadOnlyList<TimeOnly> GorevSaatleri { get; init; } = [new(9, 0), new(14, 0), new(19, 0)];

    public TimeSpan GorevPenceresi { get; init; } = TimeSpan.FromMinutes(30);

    public static BildirimHattiAyari Oku(IConfiguration config)
    {
        var bolum = config.GetSection("BildirimHatti");
        var saatler = (bolum["GorevSaatleri"] ?? "")
            .Split(',', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries)
            .Select(s => TimeOnly.TryParseExact(s, "HH:mm", CultureInfo.InvariantCulture, DateTimeStyles.None, out var t) ? t : (TimeOnly?)null)
            .OfType<TimeOnly>().Distinct().Order().ToList();

        var varsayilan = new BildirimHattiAyari();
        return new BildirimHattiAyari
        {
            KontrolAraligi = TimeSpan.FromMinutes(Math.Max(0.05, bolum.GetValue("KontrolDakika", 1.0))),
            IlkGecikme = TimeSpan.FromSeconds(Math.Max(0, bolum.GetValue("IlkGecikmeSaniye", 30.0))),
            EnGecGecikme = TimeSpan.FromMinutes(Math.Max(1, bolum.GetValue("EnGecGecikmeDakika", 15.0))),
            GorevSaatleri = saatler.Count > 0 ? saatler : varsayilan.GorevSaatleri,
            GorevPenceresi = TimeSpan.FromMinutes(Math.Max(1, bolum.GetValue("GorevPenceresiDakika", 30.0))),
        };
    }
}
