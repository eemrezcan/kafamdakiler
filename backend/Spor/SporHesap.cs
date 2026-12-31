namespace Kafamdakiler.Spor;

// The calculations of the workout screens: no database, so each rule can be checked by hand.
public static class SporHesap
{
    // Names are compared without case. The dotted and dotless i fold into one, so "INCLINE" and "Incline" are one exercise.
    public static string AdAnahtari(string ad) =>
        string.Join(' ', ad.Split((char[]?)null, StringSplitOptions.RemoveEmptyEntries))
            .Replace('İ', 'i').Replace('I', 'i').Replace('ı', 'i')
            .ToLowerInvariant();
}
