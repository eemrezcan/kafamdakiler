using Kafamdakiler.Olcum;

namespace Kafamdakiler.Spor;

// Where a workout stands in time. Two workouts of one day are told apart by when they started (or, without a start, when they were written).
public readonly record struct AntrenmanAni(DateOnly Gun, DateTimeOffset An, DateTimeOffset Olusturulma, Guid Id) : IComparable<AntrenmanAni>
{
    public static AntrenmanAni Of(Antrenman a) => new(a.Gun, a.Baslangic ?? a.CreatedAt, a.CreatedAt, a.Id);

    public int CompareTo(AntrenmanAni diger)
    {
        var sonuc = Gun.CompareTo(diger.Gun);
        if (sonuc == 0)
            sonuc = An.CompareTo(diger.An);
        if (sonuc == 0)
            sonuc = Olusturulma.CompareTo(diger.Olusturulma);
        return sonuc != 0 ? sonuc : Id.CompareTo(diger.Id);
    }
}

// One confirmed set of a finished workout, with what it needs from that workout. The only shape history comes in.
// `SatirNo` tells the rows of an exercise done twice in one workout apart (5 heavy, then 12 light): 0 for its first row, 1 for the second.
public record SetKaydi(
    AntrenmanAni Antrenman, Guid? GunId, Guid HareketId, int? HedefSet, int Sira, bool Isinma, decimal? Kilo, int? Tekrar, int? Saniye,
    int SatirNo = 0);

// The values a set starts with.
public record SetDegeri(bool Isinma, decimal? Kilo, int? Tekrar, int? Saniye);

// "62,5 kg dene": a weight to try, above (`Artir`) or below the last one.
public record Oneri(decimal Kilo, bool Artir);

// The calculations of the workout screens: no database, so each rule can be checked by hand.
public static class SporHesap
{
    // Names are compared without case. The dotted and dotless i fold into one, so "INCLINE" and "Incline" are one exercise.
    public static string AdAnahtari(string ad) =>
        string.Join(' ', ad.Split((char[]?)null, StringSplitOptions.RemoveEmptyEntries))
            .Replace('İ', 'i').Replace('I', 'i').Replace('ı', 'i')
            .ToLowerInvariant();

    // The workout "geçen sefer" and the prefill come from: among those before `once` that did this exercise,
    // the latest one of the same planned day, else the latest one of all. Empty when it was never done.
    // Each row of a repeated exercise reads the same row of the past; a row that is new reads the first one.
    public static List<SetKaydi> Kaynak(IEnumerable<SetKaydi> gecmis, Guid hareketId, Guid? gunId, AntrenmanAni? once, int satirNo = 0)
    {
        var onceki = Onceki(gecmis, hareketId, once);
        if (onceki.Count == 0)
            return [];

        var ayniGun = gunId is null ? [] : onceki.Where(s => s.GunId == gunId).ToList();
        var adaylar = Satirinki(ayniGun.Count > 0 ? ayniGun : onceki, satirNo);
        var son = adaylar.Max(s => s.Antrenman);
        return adaylar.Where(s => s.Antrenman == son).OrderByDescending(s => s.Isinma).ThenBy(s => s.Sira).ToList();
    }

    private static List<SetKaydi> Satirinki(List<SetKaydi> setler, int satirNo) =>
        setler.Where(s => s.SatirNo == satirNo).ToList() is { Count: > 0 } kendi ? kendi : setler.Where(s => s.SatirNo == 0).ToList();

    private static List<SetKaydi> Onceki(IEnumerable<SetKaydi> gecmis, Guid hareketId, AntrenmanAni? once) =>
        gecmis.Where(s => s.HareketId == hareketId && (once is null || s.Antrenman.CompareTo(once.Value) < 0)).ToList();

    // The values of the sets a workout starts with, warm-ups first. Each set takes the same set of the same day's last workout;
    // without one, the exercise's last set of the same kind in any workout; without one, no weight and the lower target.
    // A set prefilled this way is not done until it is confirmed.
    public static List<SetDegeri> Doldur(
        IReadOnlyCollection<SetKaydi> gecmis, Guid hareketId, Guid? gunId, HareketTuru tur,
        int isinmaSayisi, int setSayisi, int? tekrarAlt, AntrenmanAni? once, int satirNo = 0)
    {
        var onceki = Onceki(gecmis, hareketId, once);
        var ayniGun = new List<SetKaydi>();
        if (gunId is not null && Satirinki(onceki.Where(s => s.GunId == gunId).ToList(), satirNo) is { Count: > 0 } gunun)
        {
            var son = gunun.Max(s => s.Antrenman);
            ayniGun = gunun.Where(s => s.Antrenman == son).ToList();
        }

        var sonuc = new List<SetDegeri>();
        foreach (var (isinma, adet) in new[] { (true, isinmaSayisi), (false, setSayisi) })
        {
            var ayni = ayniGun.Where(s => s.Isinma == isinma).OrderBy(s => s.Sira).ToList();
            var sonSet = Satirinki(onceki.Where(s => s.Isinma == isinma).ToList(), satirNo).OrderBy(s => s.Antrenman).ThenBy(s => s.Sira).LastOrDefault();
            for (var i = 0; i < adet; i++)
            {
                var kaynak = i < ayni.Count ? ayni[i] : sonSet;
                sonuc.Add(Deger(isinma, tur, kaynak?.Kilo, kaynak?.Tekrar, kaynak?.Saniye, tekrarAlt));
            }
        }

        return sonuc;
    }

    // A set of the given type: a timed set holds seconds, the others hold reps.
    public static SetDegeri Deger(bool isinma, HareketTuru tur, decimal? kilo, int? tekrar, int? saniye, int? hedef) =>
        tur == HareketTuru.Sure
            ? new(isinma, kilo, null, saniye ?? hedef)
            : new(isinma, kilo, tekrar ?? hedef, null);

    // The weight to try in the workout that stands at `once` (null: now).
    // Up: the last time (the source of "geçen sefer") every planned working set was done at one weight and reached the upper target.
    // Down: the last three workouts of this day, at one top weight, each had a working set under the lower target.
    public static Oneri? OneriBul(
        IReadOnlyCollection<SetKaydi> gecmis, Guid hareketId, Guid? gunId, HareketTuru tur, decimal adim,
        int? tekrarAlt, int? tekrarUst, AntrenmanAni? once, int satirNo = 0)
    {
        if (tur == HareketTuru.Sure)
            return null;

        var son = Kaynak(gecmis, hareketId, gunId, once, satirNo).Where(s => !s.Isinma).ToList();
        if (son.Count == 0)
            return null;

        if (tekrarUst is { } ust
            && son.Count >= (son[0].HedefSet ?? 1)
            && son[0].Kilo is { } tekKilo && son.All(s => s.Kilo == tekKilo)
            && son.All(s => s.Tekrar >= ust)
            && tekKilo + adim <= SporSinirlari.EnCokKilo)
            return new(tekKilo + adim, true);

        if (tekrarAlt is not { } alt)
            return null;

        var sonUc = Onceki(gecmis, hareketId, once)
            .Where(s => !s.Isinma && s.SatirNo == son[0].SatirNo && (gunId is null || s.GunId == gunId))
            .GroupBy(s => s.Antrenman)
            .OrderByDescending(g => g.Key)
            .Take(3)
            .ToList();
        if (sonUc.Count < 3 || sonUc.Any(g => g.All(s => s.Tekrar >= alt)))
            return null;

        var agir = sonUc[0].Max(s => s.Kilo);
        if (agir is not { } kilo || sonUc.Any(g => g.Max(s => s.Kilo) != kilo) || kilo - adim <= 0)
            return null;

        return new(kilo - adim, false);
    }

    // The days take turns: the first active day after the one of the last finished workout, going back to the start.
    // `gunler` holds every day in order, archived ones too, so the place of an archived day is still known.
    public static Guid? SiradakiGun(IReadOnlyList<(Guid Id, bool Arsivlendi)> gunler, Guid? sonBitenGunId)
    {
        var son = -1;
        for (var i = 0; i < gunler.Count; i++)
        {
            if (gunler[i].Id == sonBitenGunId)
                son = i;
        }

        for (var k = 1; k <= gunler.Count; k++)
        {
            var aday = gunler[(son + k) % gunler.Count];
            if (!aday.Arsivlendi)
                return aday.Id;
        }

        return null;
    }

    public static readonly TimeSpan UnutmaSuresi = TimeSpan.FromMinutes(60);

    // A workout left open: more than an hour after the last confirmed set, that set's time is when it ended.
    public static DateTimeOffset BitisAni(DateTimeOffset basildi, DateTimeOffset sonOnay) =>
        basildi - sonOnay > UnutmaSuresi ? sonOnay : basildi;

    // Whether the workout has other exercises or set counts than its planned day. Order does not count, and neither does an
    // exercise of the day that was skipped (`atlanan`).
    public static bool YapiDegisti(
        IEnumerable<(Guid HareketId, int SetSayisi, int IsinmaSayisi)> gun,
        IEnumerable<(Guid HareketId, int SetSayisi, int IsinmaSayisi)> antrenman,
        IEnumerable<Guid>? atlanan = null)
    {
        var beklenen = gun.ToList();
        var yapilan = antrenman.ToList();
        foreach (var id in atlanan ?? [])
        {
            var i = beklenen.FindIndex(g => g.HareketId == id);
            if (i >= 0 && beklenen.Count(g => g.HareketId == id) > yapilan.Count(a => a.HareketId == id))
                beklenen.RemoveAt(i);
        }

        return !beklenen.Order().SequenceEqual(yapilan.Order());
    }

    // Weight times reps over the sets that have both; a single dumbbell's weight counts twice.
    public static decimal Hacim(IEnumerable<(decimal? Kilo, int? Tekrar, bool TekDambil)> setler) =>
        setler.Sum(s => s is { Kilo: { } kilo, Tekrar: { } tekrar } ? kilo * tekrar * (s.TekDambil ? 2 : 1) : 0m);
}

// One bar of the workout chart: a week or a month. Without a workout the counts are zero and there is no heaviest set.
public record SporDilimi(DateOnly Baslangic, DateOnly Bitis, int AntrenmanSayisi, int SetSayisi, decimal Hacim, decimal? EnAgir);

// Working sets per muscle group: the weekly average over the period, and this week.
public record KasGrubuSetleri(KasGrubu KasGrubu, decimal HaftalikOrtalama, int BuHafta);

// One confirmed working set of a finished workout, as the charts read it.
public record GrafikSeti(Guid AntrenmanId, DateOnly Gun, Guid HareketId, KasGrubu KasGrubu, bool TekDambil, decimal? Kilo, int? Tekrar);

public static class SporGrafigi
{
    // Weeks up to six months, months for a year. A period without a workout is there with zeros.
    public static List<SporDilimi> Dilimler(Aralik aralik, IReadOnlyCollection<GrafikSeti> setler) =>
        (aralik.Kod == "1y" ? aralik.Aylar() : aralik.Haftalar())
            .Select(d =>
            {
                var icinde = setler.Where(s => d.Icinde(s.Gun)).ToList();
                return new SporDilimi(
                    d.Ilk, d.Son, icinde.Select(s => s.AntrenmanId).Distinct().Count(), icinde.Count,
                    SporHesap.Hacim(icinde.Select(s => (s.Kilo, s.Tekrar, s.TekDambil))), icinde.Max(s => s.Kilo));
            })
            .ToList();

    public static List<KasGrubuSetleri> KasGruplari(Aralik aralik, IReadOnlyCollection<GrafikSeti> setler)
    {
        var hafta = (aralik.Son.DayNumber - aralik.Ilk.DayNumber + 1) / 7m;
        var buHafta = Aralik.Pazartesi(aralik.Son);
        return setler.Where(s => s.Gun >= aralik.Ilk && s.Gun <= aralik.Son)
            .GroupBy(s => s.KasGrubu)
            .OrderBy(g => g.Key)
            .Select(g => new KasGrubuSetleri(
                g.Key, Math.Round(g.Count() / hafta, 1, MidpointRounding.AwayFromZero), g.Count(s => s.Gun >= buHafta)))
            .ToList();
    }
}
