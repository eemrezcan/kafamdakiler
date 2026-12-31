using System.Globalization;

namespace Kafamdakiler.Olcum;

// The numbers of the measuring screens (weights). A form field arrives as text and is read here: the app's forms run in en-US, where
// "82,5" bound straight to a decimal would silently become 825.
public static class Ondalik
{
    public static bool EnCokIkiHane(decimal deger) => decimal.Round(deger, 2) == deger;

    // "82,4": up to two decimals, no trailing zeros, with a Turkish comma.
    public static string Yaz(decimal deger) => deger.ToString("0.##", CultureInfo.InvariantCulture).Replace('.', ',');

    // Reads what a person typed ("82,5" or "82.5", no thousands separator). Null when it is a number in range; otherwise the sentence to show.
    public static string? Oku(string? metin, string ad, decimal enAz, decimal enCok, out decimal deger)
    {
        deger = 0;
        var duz = (metin ?? "").Trim().Replace(',', '.');
        if (duz.Length == 0)
            return $"{ad} zorunlu.";
        if (!decimal.TryParse(duz, NumberStyles.AllowDecimalPoint | NumberStyles.AllowLeadingSign, CultureInfo.InvariantCulture, out var okunan))
            return $"{ad} bir sayı olmalı (ör. 82,5).";
        // Counted on the text too: "1.000" is one thousand to a person, not 1.
        var nokta = duz.IndexOf('.');
        if (nokta >= 0 && duz.Length - nokta - 1 > 2)
            return $"{ad} en çok iki ondalıklı olabilir.";
        if (okunan < enAz || okunan > enCok)
            return $"{ad} {Yaz(enAz)} ile {Yaz(enCok)} arasında olmalı.";

        deger = okunan;
        return null;
    }
}
