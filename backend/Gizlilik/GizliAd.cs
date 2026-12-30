using System.Text.RegularExpressions;

namespace Kafamdakiler.Gizlilik;

// How a hidden project's name is found in a text (K-0046/m04): at the start of a word, with whatever follows it ("Beyin'de",
// "Beyindeki"), the letter I read the Turkish way (I-ı, İ-i) or the plain way (I-i). A name of two or more syllables that ends in
// k, p, t or ç is also found with its softened end before a vowel ("Mutfak": "mutfağa"). GizliKayit's query says the same in SQL, and
// GizliAdTests runs both on the same examples: change them together.
public static partial class GizliAd
{
    // The text with every hidden name, its suffix included, and every hidden id as a word of its own replaced.
    public static Func<string, string> Ortucu(IEnumerable<GizliProje> projeler, string maske)
    {
        var desenler = new List<(Regex Desen, bool Turkce)>();
        foreach (var p in projeler)
        {
            if (p.Ad.Trim() is { Length: > 0 } ad)
            {
                foreach (var turkce in new[] { true, false })
                    desenler.Add((Kalip($@"{Govde(Katla(ad, turkce))}[\p{{L}}\p{{N}}]*(?:['’]\p{{L}}+)?"), turkce));
            }

            if (p.Kimlik.Length > 0)
                desenler.Add((Kalip($@"{Regex.Escape(p.Kimlik)}(?![\p{{L}}\p{{N}}])"), false));
        }

        return metin =>
        {
            var duz = Katla(metin, false);
            var turkce = Katla(metin, true);
            var yerler = desenler.SelectMany(d => d.Desen.Matches(d.Turkce ? turkce : duz)).OrderBy(m => m.Index).ToList();
            var sonuc = new System.Text.StringBuilder();
            var son = 0;
            foreach (var yer in yerler)
            {
                // Matches of two readings or two names may overlap: one mask for the stretch.
                if (yer.Index >= son)
                    sonuc.Append(metin, son, yer.Index - son).Append(maske);
                son = Math.Max(son, yer.Index + yer.Length);
            }

            return sonuc.Append(metin, son, metin.Length - son).ToString();
        };
    }

    // Small letters, the same length as given, so a place in the result is the same place in the text.
    private static string Katla(string metin, bool turkce) => (turkce ? metin.Replace('I', 'ı') : metin).Replace('İ', 'i').ToLowerInvariant();

    private static Regex Kalip(string govde) => new($@"(?<![\p{{L}}\p{{N}}]){govde}", RegexOptions.CultureInvariant);

    private static string Govde(string ad) => Yumusayan().IsMatch(ad)
        ? $"{Regex.Escape(ad[..^1])}(?:{ad[^1]}|{"ğbdc"["kptç".IndexOf(ad[^1])]}[aeıioöuü])"
        : Regex.Escape(ad);

    [GeneratedRegex("[aeıioöuü][^ ]*[aeıioöuü][^ aeıioöuü]*[kptç]$")]
    private static partial Regex Yumusayan();
}
