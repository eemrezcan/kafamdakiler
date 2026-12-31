using Kafamdakiler.Kilo;
using Kafamdakiler.Olcum;
using Kafamdakiler.Spor;

namespace Kafamdakiler.Tests;

// The calculations of the measuring screens, each on numbers worked out by hand: chart periods, the four-week weight trend,
// the weight chart, and reading a typed number.
public class OlcumHesapTests
{
    private static DateOnly Gun(int yil, int ay, int gun) => new(yil, ay, gun);

    private static DateOnly Aralik2026(int gun) => new(2026, 12, gun);

    // Periods

    [Theory]
    [InlineData("1a", "2026-12-31", "2026-12-01")]
    [InlineData("3a", "2026-12-31", "2026-10-01")]
    [InlineData("6a", "2026-12-31", "2026-07-01")]
    [InlineData("1y", "2026-12-31", "2026-01-01")]
    // The month before is shorter: 31 March minus a month is 28 February, so the period starts on 1 March.
    [InlineData("1a", "2027-03-31", "2027-03-01")]
    // Across the year.
    [InlineData("1a", "2027-01-15", "2026-12-16")]
    [InlineData("3a", "2027-02-28", "2026-11-29")]
    // A leap day.
    [InlineData("1y", "2028-02-29", "2027-03-01")]
    public void Period_StartsTheDayAfterTheSameDayMonthsAgo(string kod, string bugun, string ilk)
    {
        var aralik = Aralik.Coz(kod, DateOnly.Parse(bugun))!;

        Assert.Equal(DateOnly.Parse(ilk), aralik.Ilk);
        Assert.Equal(DateOnly.Parse(bugun), aralik.Son);
    }

    [Fact]
    public void Period_WithoutACode_IsOneMonth_AndAnUnknownCodeIsRefused()
    {
        Assert.Equal("1a", Aralik.Coz(null, Aralik2026(31))!.Kod);
        Assert.Equal("1a", Aralik.Coz("", Aralik2026(31))!.Kod);
        foreach (var yanlis in new[] { "2a", "1A", "1", "hepsi", " 1a" })
            Assert.Null(Aralik.Coz(yanlis, Aralik2026(31)));
    }

    [Fact]
    public void Weeks_AndMonths_AreCutToThePeriodAtBothEnds()
    {
        // 1 December 2026 is a Tuesday, 31 December a Thursday.
        var haftalar = Aralik.Coz("1a", Aralik2026(31))!.Haftalar();
        Assert.Equal(5, haftalar.Count);
        Assert.Equal(new Dilim(Aralik2026(1), Aralik2026(6)), haftalar[0]);
        Assert.Equal(new Dilim(Aralik2026(7), Aralik2026(13)), haftalar[1]);
        Assert.Equal(new Dilim(Aralik2026(28), Aralik2026(31)), haftalar[4]);

        var aylar = Aralik.Coz("1y", Gun(2027, 1, 15))!.Aylar();
        Assert.Equal(13, aylar.Count);
        Assert.Equal(new Dilim(Gun(2026, 1, 16), Gun(2026, 1, 31)), aylar[0]);
        Assert.Equal(new Dilim(Gun(2026, 2, 1), Gun(2026, 2, 28)), aylar[1]);
        Assert.Equal(new Dilim(Gun(2027, 1, 1), Gun(2027, 1, 15)), aylar[12]);
    }

    // The four-week trend. Today is 31 December: the windows are 4-10, 11-17, 18-24 and 25-31.

    [Fact]
    public void Trend_OfAWeeklyWeighing_IsTheMeanOfTheFourWeeks_AndTheirDifference()
    {
        var egilim = KiloHesap.Egilim([(Aralik2026(8), 84m), (Aralik2026(15), 83.5m), (Aralik2026(22), 83m), (Aralik2026(29), 82.5m)], Aralik2026(31));

        Assert.True(egilim.Yeterli);
        Assert.Equal([84m, 83.5m, 83m, 82.5m], egilim.Haftalar.Select(h => h.Ortalama!.Value));
        Assert.Equal(83.25m, egilim.Ortalama);
        Assert.Equal(-1.5m, egilim.Fark);
    }

    [Fact]
    public void Trend_AveragesAWeekOfTwo_AndCountsADayOnlyInItsWindow()
    {
        // 3 December is older than the four weeks; 4 December is their first day.
        var egilim = KiloHesap.Egilim([(Aralik2026(3), 200m), (Aralik2026(4), 80m), (Aralik2026(26), 82m), (Aralik2026(30), 83m)], Aralik2026(31));

        Assert.Equal(Aralik2026(4), egilim.Haftalar[0].Baslangic);
        Assert.Equal(1, egilim.Haftalar[0].OlcumSayisi);
        Assert.Equal(2, egilim.Haftalar[3].OlcumSayisi);
        Assert.Equal(82.5m, egilim.Haftalar[3].Ortalama);
        Assert.Equal(81.25m, egilim.Ortalama);
        Assert.Equal(2.5m, egilim.Fark);
    }

    [Fact]
    public void Trend_WithAnEmptyWeek_SkipsIt()
    {
        var egilim = KiloHesap.Egilim([(Aralik2026(8), 84m), (Aralik2026(22), 83m), (Aralik2026(29), 82.5m)], Aralik2026(31));

        Assert.Null(egilim.Haftalar[1].Ortalama);
        Assert.Equal(0, egilim.Haftalar[1].OlcumSayisi);
        // (84 + 83 + 82,5) / 3 = 83,1666...
        Assert.Equal(83.17m, egilim.Ortalama);
        Assert.Equal(-1.5m, egilim.Fark);
    }

    [Fact]
    public void Trend_WithLessThanTwoWeeks_IsNotEnough()
    {
        foreach (var olcumler in new (DateOnly, decimal)[][] { [], [(Aralik2026(29), 82m)], [(Aralik2026(27), 82m), (Aralik2026(29), 83m)] })
        {
            var egilim = KiloHesap.Egilim(olcumler, Aralik2026(31));
            Assert.False(egilim.Yeterli);
            Assert.Null(egilim.Ortalama);
            Assert.Null(egilim.Fark);
            Assert.Equal(4, egilim.Haftalar.Count);
        }
    }

    // The seven-day average, the speed per week and the question about a number that jumps

    [Fact]
    public void Trend_OfAWeeklyWeighing_GivesItsLastWeighingAndTheSpeed()
    {
        var egilim = KiloHesap.Egilim([(Aralik2026(8), 84m), (Aralik2026(15), 83.5m), (Aralik2026(22), 83m), (Aralik2026(29), 82.5m)], Aralik2026(31));

        Assert.Equal((82.5m, Aralik2026(29)), (egilim.GuncelOrtalama!.Value, egilim.GuncelGun!.Value));
        // -1,5 kg over three weeks.
        Assert.Equal(-0.5m, egilim.HaftalikHiz);
    }

    [Fact]
    public void Trend_OfADailyWeighing_AveragesTheSevenDaysEndingWithTheLatest_AndAGapStretchesTheSpeed()
    {
        // Week 1 (4-10): 84. Week 4 (25-31): 82 and 83, the latest on 30 December; 23 December is outside its seven days.
        var egilim = KiloHesap.Egilim([(Aralik2026(9), 84m), (Aralik2026(23), 90m), (Aralik2026(26), 82m), (Aralik2026(30), 83m)], Aralik2026(31));

        Assert.Equal(82.5m, egilim.GuncelOrtalama);
        // Weeks 1, 3, 4 have data: (82,5 - 84) over three weeks.
        Assert.Equal(-0.5m, egilim.HaftalikHiz);

        var bos = KiloHesap.Egilim([], Aralik2026(31));
        Assert.Null(bos.GuncelOrtalama);
        Assert.Null(bos.HaftalikHiz);
    }

    [Theory]
    [InlineData(78.4, 87.4, true)]
    [InlineData(80, 84.01, true)]
    [InlineData(80, 75.99, true)]
    [InlineData(80, 84, false)]
    [InlineData(80, 76, false)]
    [InlineData(80, 80, false)]
    public void ANumberMoreThanFivePercentAway_IsAskedAbout(double onceki, double yeni, bool sorulur) =>
        Assert.Equal(sorulur, KiloHesap.Sapiyor((decimal)onceki, (decimal)yeni));

    // The weight chart

    [Fact]
    public void Chart_OfAMonth_GivesEveryMeasurement_AndAGapForAWeekWithout()
    {
        // Measured on 2, 4 (week of 1-6), and 23 December (week of 21-27).
        var grafik = KiloHesap.Grafik([(Aralik2026(4), 83m), (Aralik2026(2), 84m), (Aralik2026(23), 82.5m)], Aralik.Coz("1a", Aralik2026(31))!);

        Assert.Equal("olcum", grafik.Adim);
        Assert.Equal(
            ["2:84", "4:83", "7:", "14:", "23:82.5", "28:"],
            grafik.Noktalar.Select(n => $"{n.Tarih.Day}:{n.Kg?.ToString(System.Globalization.CultureInfo.InvariantCulture)}"));
        // The line: the seven-day average at each weighing (4 December holds 2 and 4 December).
        Assert.Equal([84m, 83.5m, 82.5m], grafik.Noktalar.Where(n => n.Kg is not null).Select(n => n.Ortalama!.Value));
        Assert.Equal(3, grafik.OlcumSayisi);
        Assert.Equal(84m, grafik.Ilk);
        Assert.Equal(82.5m, grafik.Son);
        Assert.Equal(-1.5m, grafik.Fark);
        Assert.Equal(82.5m, grafik.EnDusuk);
        Assert.Equal(84m, grafik.EnYuksek);
    }

    [Fact]
    public void Chart_OfSixMonths_GivesWeeklyAverages()
    {
        var grafik = KiloHesap.Grafik([(Aralik2026(21), 82m), (Aralik2026(24), 83m), (Aralik2026(30), 81m)], Aralik.Coz("6a", Aralik2026(31))!);

        Assert.Equal("hafta", grafik.Adim);
        var dolu = grafik.Noktalar.Where(n => n.Ortalama is not null).ToList();
        Assert.Equal(2, dolu.Count);
        Assert.Equal((Aralik2026(21), 82.5m, 2), (dolu[0].Tarih, dolu[0].Ortalama!.Value, dolu[0].OlcumSayisi));
        Assert.Equal((Aralik2026(28), 81m, 1), (dolu[1].Tarih, dolu[1].Ortalama!.Value, dolu[1].OlcumSayisi));
        Assert.All(grafik.Noktalar, n => Assert.Null(n.Kg));
        // The five numbers are of the measurements, not of the averages.
        Assert.Equal((82m, 81m, -1m, 81m, 83m), (grafik.Ilk!.Value, grafik.Son!.Value, grafik.Fark!.Value, grafik.EnDusuk!.Value, grafik.EnYuksek!.Value));
    }

    [Fact]
    public void Chart_WithOneMeasurement_HasNoDifference_AndAnEmptyPeriodHasNoNumbers()
    {
        var aralik = Aralik.Coz("3a", Aralik2026(31))!;

        var tek = KiloHesap.Grafik([(Aralik2026(10), 80m)], aralik);
        Assert.Equal((1, 80m, 80m), (tek.OlcumSayisi, tek.Ilk!.Value, tek.Son!.Value));
        Assert.Null(tek.Fark);

        // A measurement before the period does not count.
        var bos = KiloHesap.Grafik([(Gun(2026, 9, 30), 90m)], aralik);
        Assert.Equal(0, bos.OlcumSayisi);
        Assert.Null(bos.Ilk);
        Assert.Null(bos.EnDusuk);
        Assert.Null(bos.Fark);
        Assert.All(bos.Noktalar, n => Assert.Null(n.Kg));
    }

    // Typed numbers

    [Theory]
    [InlineData("82,5", "82.5")]
    [InlineData("82.5", "82.5")]
    [InlineData(" 80 ", "80")]
    [InlineData("82,55", "82.55")]
    public void ATypedWeight_WithACommaOrADot_IsRead(string metin, string beklenen)
    {
        Assert.Null(Ondalik.Oku(metin, "Kilo", 20, 400, out var deger));
        Assert.Equal(decimal.Parse(beklenen, System.Globalization.CultureInfo.InvariantCulture), deger);
    }

    [Theory]
    [InlineData(null, "Kilo zorunlu.")]
    [InlineData("  ", "Kilo zorunlu.")]
    [InlineData("seksen", "Kilo bir sayı olmalı (ör. 82,5).")]
    [InlineData("1.082,5", "Kilo bir sayı olmalı (ör. 82,5).")]
    [InlineData("82,555", "Kilo en çok iki ondalıklı olabilir.")]
    [InlineData("1.000", "Kilo en çok iki ondalıklı olabilir.")]
    [InlineData("19,99", "Kilo 20 ile 400 arasında olmalı.")]
    [InlineData("400,01", "Kilo 20 ile 400 arasında olmalı.")]
    [InlineData("-5", "Kilo 20 ile 400 arasında olmalı.")]
    public void ATypedWeight_ThatCannotBeTaken_SaysWhyInTurkish(string? metin, string cumle) =>
        Assert.Equal(cumle, Ondalik.Oku(metin, "Kilo", 20, 400, out _));

    // Exercise names

    [Fact]
    public void ExerciseNames_AreComparedWithoutCaseAndSpacing()
    {
        Assert.Equal(SporHesap.AdAnahtari("Incline press"), SporHesap.AdAnahtari("  INCLINE   PRESS "));
        Assert.Equal(SporHesap.AdAnahtari("Göğüs İtiş"), SporHesap.AdAnahtari("göğüs itiş"));
        Assert.NotEqual(SporHesap.AdAnahtari("Squat"), SporHesap.AdAnahtari("Front squat"));
    }
}
