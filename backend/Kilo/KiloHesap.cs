using Kafamdakiler.Olcum;

namespace Kafamdakiler.Kilo;

// The calculations of the weight screens: no database, so each rule can be checked by hand. A measurement is (day, kg).
public static class KiloHesap
{
    public const int EgilimHaftasi = 4;

    private static decimal Yuvarla(decimal deger) => Math.Round(deger, 2, MidpointRounding.AwayFromZero);

    // Four windows of seven days ending today, so a weekly weighing falls in each, whatever the weekday.
    // The average and the difference come from the weekly averages as they are shown.
    public static KiloEgilimDto Egilim(IEnumerable<(DateOnly Gun, decimal Kg)> olcumler, DateOnly bugun)
    {
        var liste = olcumler.ToList();
        var haftalar = Enumerable.Range(0, EgilimHaftasi)
            .Select(i => bugun.AddDays(-7 * (EgilimHaftasi - 1 - i)))
            .Select(bitis =>
            {
                var baslangic = bitis.AddDays(-6);
                var icinde = liste.Where(o => o.Gun >= baslangic && o.Gun <= bitis).Select(o => o.Kg).ToList();
                return new KiloHaftaDto(baslangic, bitis, icinde.Count, icinde.Count == 0 ? null : Yuvarla(icinde.Average()));
            })
            .ToList();

        var dolu = haftalar.Select((h, i) => (Hafta: i, h.Ortalama)).Where(h => h.Ortalama is not null).ToList();
        var icindekiler = liste.Where(o => o.Gun >= haftalar[0].Baslangic && o.Gun <= bugun).ToList();
        DateOnly? sonGun = icindekiler.Count == 0 ? null : icindekiler.Max(o => o.Gun);
        decimal? guncel = sonGun is { } g ? YediGun(liste, g) : null;
        if (dolu.Count < 2)
            return new KiloEgilimDto(false, null, null, guncel, sonGun, null, haftalar);

        var fark = dolu[^1].Ortalama!.Value - dolu[0].Ortalama!.Value;
        return new KiloEgilimDto(
            true, Yuvarla(dolu.Average(h => h.Ortalama!.Value)), fark, guncel, sonGun,
            Yuvarla(fark / (dolu[^1].Hafta - dolu[0].Hafta)), haftalar);
    }

    // The average of the seven days ending on `gun`. With one weighing a week it is that weighing.
    private static decimal YediGun(List<(DateOnly Gun, decimal Kg)> liste, DateOnly gun) =>
        Yuvarla(liste.Where(o => o.Gun > gun.AddDays(-7) && o.Gun <= gun).Average(o => o.Kg));

    // More than 5% away from the number before it.
    public static bool Sapiyor(decimal onceki, decimal yeni) => Math.Abs(yeni - onceki) > onceki * 0.05m;

    // `olcumler` may hold the six days before the period too: the seven-day average of its first days counts them.
    public static KiloGrafikDto Grafik(IEnumerable<(DateOnly Gun, decimal Kg)> olcumler, Aralik aralik, decimal? hedefKg = null)
    {
        var hepsi = olcumler.ToList();
        var liste = hepsi.Where(o => o.Gun >= aralik.Ilk && o.Gun <= aralik.Son).OrderBy(o => o.Gun).ToList();
        var haftalik = aralik.Kod is "6a" or "1y";

        var noktalar = new List<KiloNoktaDto>();
        foreach (var hafta in aralik.Haftalar())
        {
            var icinde = liste.Where(o => hafta.Icinde(o.Gun)).ToList();
            if (icinde.Count == 0)
                noktalar.Add(new KiloNoktaDto(hafta.Ilk, hafta.Son, null, null, 0));
            else if (haftalik)
                noktalar.Add(new KiloNoktaDto(hafta.Ilk, hafta.Son, null, Yuvarla(icinde.Average(o => o.Kg)), icinde.Count));
            else
                noktalar.AddRange(icinde.Select(o => new KiloNoktaDto(o.Gun, o.Gun, o.Kg, YediGun(hepsi, o.Gun), 1)));
        }

        var bos = liste.Count == 0;
        return new KiloGrafikDto(
            aralik.Kod, aralik.Ilk, aralik.Son, haftalik ? "hafta" : "olcum", liste.Count,
            bos ? null : liste[0].Kg, bos ? null : liste[^1].Kg,
            liste.Count < 2 ? null : liste[^1].Kg - liste[0].Kg,
            bos ? null : liste.Min(o => o.Kg), bos ? null : liste.Max(o => o.Kg),
            hedefKg, noktalar);
    }
}
