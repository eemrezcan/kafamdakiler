using Kafamdakiler.Olcum;
using Kafamdakiler.Spor;

namespace Kafamdakiler.Tests;

// The workout calculations on hand-checked examples: prefill, "geçen sefer", the suggestion, the rotation, the end of a forgotten
// workout, the changed structure, volume and the charts.
public sealed class SporHesapTests
{
    private static readonly Guid Bench = Guid.Parse("00000000-0000-0000-0000-0000000000b1");
    private static readonly Guid Push1 = Guid.Parse("00000000-0000-0000-0000-0000000000a1");
    private static readonly Guid Push2 = Guid.Parse("00000000-0000-0000-0000-0000000000a2");

    private static DateOnly Gun(int ay, int gun) => new(2026, ay, gun);

    // A workout on a day of December, at `saat` o'clock.
    private static AntrenmanAni An(int gun, int saat = 18)
    {
        var an = new DateTimeOffset(2026, 12, gun, saat, 0, 0, TimeSpan.Zero);
        return new(Gun(12, gun), an, an, Guid.Parse($"00000000-0000-0000-0000-00000{gun:00}{saat:00}000"));
    }

    // The working sets of one workout: "60x8 60x7".
    private static IEnumerable<SetKaydi> Calisma(AntrenmanAni an, Guid? gun, string setler, int hedefSet = 3, bool isinma = false) =>
        setler.Split(' ').Select((s, i) =>
        {
            var parca = s.Split('x');
            return new SetKaydi(
                an, gun, Bench, hedefSet, i + 1, isinma,
                decimal.Parse(parca[0], System.Globalization.CultureInfo.InvariantCulture), int.Parse(parca[1]), null);
        });

    private static List<SetDegeri> Doldur(IReadOnlyCollection<SetKaydi> gecmis, Guid? gun, int set = 3, int isinma = 0, AntrenmanAni? once = null) =>
        SporHesap.Doldur(gecmis, Bench, gun, HareketTuru.Agirlik, isinma, set, 8, once);

    private static string Yaz(IEnumerable<SetDegeri> setler) =>
        string.Join(' ', setler.Select(s => FormattableString.Invariant($"{s.Kilo}x{s.Tekrar}")));

    [Fact]
    public void WithoutHistory_WeightIsEmpty_AndRepsAreTheLowerTarget()
    {
        Assert.Equal("x8 x8 x8", Yaz(Doldur([], Push1)));
        Assert.Empty(SporHesap.Kaynak([], Bench, Push1, null));
    }

    [Fact]
    public void TheSameDaysLastWorkout_ComesFirst_SetBySet()
    {
        // Push 1 on the 1st, then a heavier Push 2 on the 8th: Push 1 takes its own numbers.
        List<SetKaydi> gecmis = [.. Calisma(An(1), Push1, "60x10 60x9 55x8"), .. Calisma(An(8), Push2, "70x5 70x5 70x5")];

        Assert.Equal("60x10 60x9 55x8", Yaz(Doldur(gecmis, Push1)));
        Assert.Equal(Gun(12, 1), SporHesap.Kaynak(gecmis, Bench, Push1, null)[0].Antrenman.Gun);
    }

    [Fact]
    public void ASetTheSameDayDidNotHave_TakesTheLastSetOfAnyWorkout()
    {
        List<SetKaydi> gecmis = [.. Calisma(An(1), Push1, "60x10 60x9"), .. Calisma(An(8), Push2, "70x5 72.5x4")];

        // The third set was not there on Push 1: it is the last set of all, from the 8th.
        Assert.Equal("60x10 60x9 72.5x4", Yaz(Doldur(gecmis, Push1)));
    }

    [Fact]
    public void ADayNeverDone_TakesTheExercisesLastSet_AndShowsTheLatestWorkout()
    {
        List<SetKaydi> gecmis = [.. Calisma(An(1), Push1, "60x10 55x8"), .. Calisma(An(8), Push1, "65x8 62.5x7")];

        Assert.Equal("62.5x7 62.5x7 62.5x7", Yaz(Doldur(gecmis, Push2)));
        Assert.Equal("62.5x7 62.5x7 62.5x7", Yaz(Doldur(gecmis, null)));
        Assert.Equal(Gun(12, 8), SporHesap.Kaynak(gecmis, Bench, Push2, null)[0].Antrenman.Gun);
    }

    [Fact]
    public void TwoWorkoutsOfOneDay_TheLaterOneWins()
    {
        List<SetKaydi> gecmis = [.. Calisma(An(8, 9), Push1, "60x8"), .. Calisma(An(8, 18), Push1, "62.5x8")];

        Assert.Equal("62.5x8", Yaz(Doldur(gecmis, Push1, set: 1)));
    }

    [Fact]
    public void OnlyWorkoutsBeforeTheOne_AreRead()
    {
        List<SetKaydi> gecmis = [.. Calisma(An(1), Push1, "60x8"), .. Calisma(An(15), Push1, "70x8")];

        // Standing on the 8th (a workout written down afterwards): the 15th does not exist yet.
        Assert.Equal("60x8", Yaz(Doldur(gecmis, Push1, set: 1, once: An(8))));
        Assert.Equal(Gun(12, 1), SporHesap.Kaynak(gecmis, Bench, Push1, An(8))[0].Antrenman.Gun);
        Assert.Empty(SporHesap.Kaynak(gecmis, Bench, Push1, An(1)));
    }

    [Fact]
    public void ADeletedWorkout_HandsItsPlaceToTheOneBefore()
    {
        List<SetKaydi> gecmis = [.. Calisma(An(1), Push1, "60x8"), .. Calisma(An(8), Push1, "62.5x8")];

        gecmis.RemoveAll(s => s.Antrenman == An(8));

        Assert.Equal("60x8", Yaz(Doldur(gecmis, Push1, set: 1)));
    }

    [Fact]
    public void AnExerciseDoneTwiceInOneWorkout_KeepsItsTwoRowsApart()
    {
        // Heavy first, light after; the light row is the second one.
        List<SetKaydi> gecmis =
            [.. Calisma(An(1), Push1, "100x10 100x10 100x10"), .. Calisma(An(1), Push1, "70x12 70x12 70x11").Select(s => s with { SatirNo = 1 })];

        Assert.Equal("100x10 100x10 100x10", Yaz(Doldur(gecmis, Push1)));
        Assert.Equal("70x12 70x12 70x11", Yaz(SporHesap.Doldur(gecmis, Bench, Push1, HareketTuru.Agirlik, 0, 3, 12, null, satirNo: 1)));
        Assert.All(SporHesap.Kaynak(gecmis, Bench, Push1, null, 1), s => Assert.Equal(70, s.Kilo));
        Assert.Equal(new Oneri(102.5m, true), SporHesap.OneriBul(gecmis, Bench, Push1, HareketTuru.Agirlik, 2.5m, 8, 10, null));
        Assert.Null(SporHesap.OneriBul(gecmis, Bench, Push1, HareketTuru.Agirlik, 2.5m, 8, 12, null, 1));
        // A third row was never there: it starts from the first one.
        Assert.Equal("100x10", Yaz(SporHesap.Doldur(gecmis, Bench, Push1, HareketTuru.Agirlik, 0, 1, 8, null, satirNo: 2)));
    }

    [Fact]
    public void WarmupsAndWorkingSets_AreFilledSeparately()
    {
        List<SetKaydi> gecmis =
            [.. Calisma(An(1), Push1, "20x12", isinma: true), .. Calisma(An(1), Push1, "60x8 60x8")];

        var setler = Doldur(gecmis, Push1, set: 2, isinma: 2);

        Assert.Equal([true, true, false, false], setler.Select(s => s.Isinma));
        Assert.Equal("20x12 20x12 60x8 60x8", Yaz(setler));
    }

    [Fact]
    public void ATimedSet_HoldsSeconds_AndTheTargetIsSeconds()
    {
        var sure = Assert.Single(SporHesap.Doldur([], Bench, null, HareketTuru.Sure, 0, 1, 45, null));

        Assert.Equal(45, sure.Saniye);
        Assert.Null(sure.Tekrar);
        Assert.Null(sure.Kilo);
    }

    // The suggestion: target 8-10 reps, 3 sets, step 2.5.
    private static Oneri? Oner(IReadOnlyCollection<SetKaydi> gecmis, HareketTuru tur = HareketTuru.Agirlik) =>
        SporHesap.OneriBul(gecmis, Bench, Push1, tur, 2.5m, 8, 10, null);

    [Fact]
    public void AllSetsAtTheUpperTarget_WithOneWeight_SuggestsOneStepUp()
    {
        var oneri = Oner([.. Calisma(An(1), Push1, "60x10 60x10 60x11")]);

        Assert.Equal(new Oneri(62.5m, true), oneri);
    }

    [Theory]
    [InlineData("60x10 60x10 60x9")] // one set under the upper target
    [InlineData("60x10 60x10 57.5x10")] // two weights
    [InlineData("60x10 60x10")] // two of the three planned sets
    public void NoSuggestionUp_WhenTheLastTimeWasNotComplete(string setler)
    {
        Assert.Null(Oner([.. Calisma(An(1), Push1, setler)]));
    }

    [Fact]
    public void NoSuggestion_WithoutHistory_ForTimedExercises_OrWithoutWeight()
    {
        Assert.Null(Oner([]));
        Assert.Null(Oner([.. Calisma(An(1), Push1, "60x10 60x10 60x10")], HareketTuru.Sure));
        Assert.Null(Oner([new SetKaydi(An(1), Push1, Bench, 1, 1, false, null, 12, null)], HareketTuru.VucutAgirligi));
    }

    [Fact]
    public void Warmups_AreNotJudged()
    {
        var oneri = Oner([.. Calisma(An(1), Push1, "20x3", isinma: true), .. Calisma(An(1), Push1, "60x10 60x10 60x10")]);

        Assert.Equal(62.5m, oneri!.Kilo);
    }

    [Fact]
    public void ThreeWorkoutsInARowUnderTheLowerTarget_SuggestOneStepDown()
    {
        List<SetKaydi> gecmis =
        [
            .. Calisma(An(1), Push1, "60x8 60x7 60x6"),
            .. Calisma(An(8), Push1, "60x7 60x7 60x7"),
            .. Calisma(An(15), Push1, "60x8 60x8 60x7"),
        ];

        Assert.Equal(new Oneri(57.5m, false), Oner(gecmis));
    }

    [Fact]
    public void NoSuggestionDown_AfterTwo_OrWhenOneOfTheThreeHeld_OrTheWeightMoved()
    {
        List<SetKaydi> iki = [.. Calisma(An(1), Push1, "60x7"), .. Calisma(An(8), Push1, "60x7")];
        Assert.Null(Oner(iki));
        // The third one of another day does not count.
        Assert.Null(Oner([.. iki, .. Calisma(An(15), Push2, "60x7")]));
        Assert.Null(Oner([.. iki, .. Calisma(An(15), Push1, "60x8")]));
        // After a step down the count starts again.
        Assert.Null(Oner([.. iki, .. Calisma(An(15), Push1, "57.5x7")]));
    }

    [Fact]
    public void TheDaysTakeTurns()
    {
        var a = Guid.NewGuid();
        var b = Guid.NewGuid();
        var c = Guid.NewGuid();
        List<(Guid, bool)> gunler = [(a, false), (b, false), (c, false)];

        Assert.Equal(a, SporHesap.SiradakiGun(gunler, null));
        Assert.Equal(b, SporHesap.SiradakiGun(gunler, a));
        Assert.Equal(a, SporHesap.SiradakiGun(gunler, c));
        // An archived day is skipped, also when it was the last one done.
        Assert.Equal(c, SporHesap.SiradakiGun([(a, false), (b, true), (c, false)], a));
        Assert.Equal(c, SporHesap.SiradakiGun([(a, false), (b, true), (c, false)], b));
        // One day follows itself; no day, no turn.
        Assert.Equal(a, SporHesap.SiradakiGun([(a, false)], a));
        Assert.Null(SporHesap.SiradakiGun([(a, true)], a));
        Assert.Null(SporHesap.SiradakiGun([], null));
    }

    [Theory]
    [InlineData(5, 5)] // five minutes after the last set: when the button was pressed
    [InlineData(60, 60)]
    [InlineData(61, 0)] // forgotten open: the last set
    [InlineData(600, 0)]
    public void AForgottenWorkout_EndsAtItsLastSet(int dakikaSonra, int beklenen)
    {
        var sonSet = new DateTimeOffset(2026, 12, 1, 19, 0, 0, TimeSpan.Zero);

        Assert.Equal(sonSet.AddMinutes(beklenen), SporHesap.BitisAni(sonSet.AddMinutes(dakikaSonra), sonSet));
    }

    [Fact]
    public void TheStructure_IsTheExercisesAndTheirSetCounts_NotTheOrder()
    {
        var squat = Guid.NewGuid();
        List<(Guid, int, int)> gun = [(Bench, 3, 1), (squat, 4, 0)];

        Assert.False(SporHesap.YapiDegisti(gun, [(squat, 4, 0), (Bench, 3, 1)]));
        Assert.True(SporHesap.YapiDegisti(gun, [(Bench, 4, 1), (squat, 4, 0)]));
        Assert.True(SporHesap.YapiDegisti(gun, [(Bench, 3, 1)]));
        Assert.True(SporHesap.YapiDegisti(gun, [(Bench, 3, 1), (squat, 4, 0), (Guid.NewGuid(), 1, 0)]));
        // Skipping is not a change; skipping and adding another one is.
        Assert.False(SporHesap.YapiDegisti(gun, [(Bench, 3, 1)], [squat]));
        Assert.True(SporHesap.YapiDegisti(gun, [(Bench, 3, 1), (Guid.NewGuid(), 1, 0)], [squat]));
    }

    [Fact]
    public void Volume_IsWeightTimesReps_TwiceForOneDumbbell()
    {
        // 60×10 = 600; a 20 kg dumbbell, 8 reps = 320; a set without weight or without reps adds nothing.
        Assert.Equal(920m, SporHesap.Hacim([(60m, 10, false), (20m, 8, true), (null, 12, false), (30m, null, false)]));
    }

    private static GrafikSeti GSet(int ay, int gun, decimal kilo, int tekrar, Guid antrenman, KasGrubu kas = KasGrubu.Gogus) =>
        new(antrenman, Gun(ay, gun), Bench, kas, false, kilo, tekrar);

    [Fact]
    public void TheChart_AddsUpWeeks_AndAWeekWithoutAWorkoutIsZero()
    {
        // 31 December 2026 (Thursday): "1 ay" is 1 to 31 December. Its weeks start on 1, 7, 14, 21 and 28 December.
        var aralik = Aralik.Coz("1a", Gun(12, 31))!;
        var a = Guid.NewGuid();
        var b = Guid.NewGuid();

        var dilimler = SporGrafigi.Dilimler(aralik,
            [GSet(12, 1, 60, 10, a), GSet(12, 1, 60, 8, a), GSet(12, 3, 65, 5, b)]);

        Assert.Equal([Gun(12, 1), Gun(12, 7), Gun(12, 14), Gun(12, 21), Gun(12, 28)], dilimler.Select(d => d.Baslangic));
        Assert.Equal(Gun(12, 31), dilimler[^1].Bitis);
        // Two workouts, three sets, 600 + 480 + 325, heaviest 65.
        Assert.Equal(new SporDilimi(Gun(12, 1), Gun(12, 6), 2, 3, 1405m, 65m), dilimler[0]);
        Assert.Equal(new SporDilimi(Gun(12, 7), Gun(12, 13), 0, 0, 0m, null), dilimler[1]);
    }

    [Fact]
    public void AYear_IsAddedUpByMonth_AcrossTheTurnOfTheYear()
    {
        var aralik = Aralik.Coz("1y", new DateOnly(2027, 1, 15))!;

        var dilimler = SporGrafigi.Dilimler(aralik, [GSet(12, 31, 60, 10, Guid.NewGuid())]);

        Assert.Equal(13, dilimler.Count);
        Assert.Equal(new DateOnly(2026, 1, 16), dilimler[0].Baslangic);
        Assert.Equal(1, dilimler[^2].AntrenmanSayisi);
        Assert.Equal(new DateOnly(2027, 1, 1), dilimler[^1].Baslangic);
        Assert.Equal(0, dilimler[^1].AntrenmanSayisi);
    }

    [Fact]
    public void MuscleGroups_GetTheirWeeklyAverage_AndThisWeek()
    {
        var aralik = Aralik.Coz("1a", Gun(12, 31))!;
        var id = Guid.NewGuid();
        List<GrafikSeti> setler =
        [
            .. Enumerable.Range(0, 9).Select(_ => GSet(12, 2, 60, 10, id)),
            .. Enumerable.Range(0, 3).Select(_ => GSet(12, 29, 60, 10, id)),
            GSet(12, 29, 40, 10, id, KasGrubu.Sirt),
        ];

        var gruplar = SporGrafigi.KasGruplari(aralik, setler);

        // 12 sets in 31 days: 12 × 7 / 31 = 2.7 a week; 3 of them since Monday the 28th.
        Assert.Equal([new KasGrubuSetleri(KasGrubu.Gogus, 2.7m, 3), new KasGrubuSetleri(KasGrubu.Sirt, 0.2m, 1)], gruplar);
    }
}
