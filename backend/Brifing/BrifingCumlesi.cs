namespace Kafamdakiler.Brifing;

// The one sentence of the closed card (K-0049), built from the cards on the server, so it is there with or without Claude and is
// the same on the web and on the phone. Null when there is nothing to say (the empty-day card alone).
public static class BrifingCumlesi
{
    public static string? Kur(IReadOnlyList<BrifingKarti> kartlar)
    {
        // A count the server stored with the card wins over the ids, which are capped per card.
        int Say(string tur) => kartlar.Where(k => k.Tur == tur).ToList() switch
        {
            [] => 0,
            var bulunan => bulunan.Max(k => k.Adet) ?? Math.Max(1, bulunan.SelectMany(k => k.BagliKimlikler).Distinct().Count()),
        };

        var parcalar = new List<string>();
        void Ekle(string tur, Func<int, string> metin)
        {
            if (Say(tur) is var n and > 0)
                parcalar.Add(metin(n));
        }

        Ekle(BrifingTurleri.Plan, n => $"planda {n} açık iş");
        Ekle(BrifingTurleri.Takvim, n => $"{n} etkinlik");
        Ekle(BrifingTurleri.Hatirlatici, n => $"{n} yaklaşan hatırlatıcı");
        Ekle(BrifingTurleri.Kalan, n => $"dünden kalan {n} iş");
        Ekle(BrifingTurleri.Onay, n => $"onay bekleyen {n} öneri");
        var tasiyor = kartlar.Any(k => k.Tur == BrifingTurleri.Kapasite);

        if (parcalar.Count == 0)
            return tasiyor ? "Bugün gün yükü kapasiteyi aşıyor." : null;

        var liste = parcalar.Count == 1 ? parcalar[0] : string.Join(", ", parcalar.Take(parcalar.Count - 1)) + " ve " + parcalar[^1];
        return $"Bugün {liste} var{(tasiyor ? "; gün yükü kapasiteyi aşıyor" : "")}.";
    }
}
