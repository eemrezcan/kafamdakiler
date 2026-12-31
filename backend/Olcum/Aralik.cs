namespace Kafamdakiler.Olcum;

// The period of a chart ("1 ay / 3 ay / 6 ay / 1 yıl"), ending today. `Kod` is what travels in addresses and the API.
public sealed record Aralik(string Kod, DateOnly Ilk, DateOnly Son)
{
    public const string Varsayilan = "1a";

    public const string Hata = "Aralık 1a, 3a, 6a ya da 1y olmalı.";

    public static readonly IReadOnlyList<(string Kod, string Ad, int Ay)> Secenekler =
        [("1a", "1 ay", 1), ("3a", "3 ay", 3), ("6a", "6 ay", 6), ("1y", "1 yıl", 12)];

    // Nothing given: one month. An unknown code: null, so the caller can refuse it.
    // The first day is the day after the same day N months ago: on 31 December "1 ay" starts on 1 December.
    public static Aralik? Coz(string? kod, DateOnly bugun)
    {
        var secilen = string.IsNullOrEmpty(kod) ? Varsayilan : kod;
        foreach (var s in Secenekler)
        {
            if (s.Kod == secilen)
                return new Aralik(s.Kod, bugun.AddMonths(-s.Ay).AddDays(1), bugun);
        }

        return null;
    }

    public static DateOnly Pazartesi(DateOnly gun) => gun.AddDays(-(((int)gun.DayOfWeek + 6) % 7));

    // The weeks (Monday to Sunday) that touch the period, oldest first, cut to the period at both ends.
    public List<Dilim> Haftalar() => Dilimle(Pazartesi(Ilk), g => g.AddDays(7));

    // The same with calendar months.
    public List<Dilim> Aylar() => Dilimle(new DateOnly(Ilk.Year, Ilk.Month, 1), g => g.AddMonths(1));

    private List<Dilim> Dilimle(DateOnly basi, Func<DateOnly, DateOnly> sonraki)
    {
        var dilimler = new List<Dilim>();
        for (var gun = basi; gun <= Son; gun = sonraki(gun))
        {
            var bitis = sonraki(gun).AddDays(-1);
            dilimler.Add(new Dilim(gun < Ilk ? Ilk : gun, bitis > Son ? Son : bitis));
        }

        return dilimler;
    }
}

public readonly record struct Dilim(DateOnly Ilk, DateOnly Son)
{
    public bool Icinde(DateOnly gun) => gun >= Ilk && gun <= Son;
}
