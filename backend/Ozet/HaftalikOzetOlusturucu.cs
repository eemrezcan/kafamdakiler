using System.Globalization;
using System.Text;
using Kafamdakiler.Data;
using Kafamdakiler.Hatirlaticilar;

namespace Kafamdakiler.Ozet;

// The note text of a week (Monday to Sunday of the app's days, 05:00 turn). The numbers come from HaftalikHesap, the same as the
// /Ozet page. A part with nothing to count says "kayıt yok" instead of being left out, so a quiet week reads differently from a broken one.
public class HaftalikOzetOlusturucu(AppDbContext db)
{
    public const string KayitYok = "kayıt yok";

    private static readonly string[] Aylar =
        ["Ocak", "Şubat", "Mart", "Nisan", "Mayıs", "Haziran", "Temmuz", "Ağustos", "Eylül", "Ekim", "Kasım", "Aralık"];

    public static DateOnly Pazartesi(DateOnly gun) => gun.AddDays(-(((int)gun.DayOfWeek + 6) % 7));

    // "2026-W45", the ISO week of that Monday.
    public static string Kimlik(DateOnly pazartesi) =>
        $"{ISOWeek.GetYear(pazartesi.ToDateTime(TimeOnly.MinValue)):0000}-W{ISOWeek.GetWeekOfYear(pazartesi.ToDateTime(TimeOnly.MinValue)):00}";

    public static string Baslik(DateOnly pazartesi) => $"Haftalık ölçüm özeti {Kimlik(pazartesi)}";

    public static string Yol(DateOnly pazartesi) => $"aliskanliklar/haftalik/{Kimlik(pazartesi)}.md";

    // The summary is due on the Sunday at 21:00 Istanbul time.
    public static DateTimeOffset HazirlikAni(DateOnly pazartesi) => HatirlaticiHesap.An(pazartesi.AddDays(6), new TimeOnly(21, 0));

    public async Task<string> OlusturAsync(DateOnly pazartesi, DateTimeOffset simdi, CancellationToken ct)
    {
        var h = await new HaftalikHesap(db).HesaplaAsync(pazartesi, simdi, null, ct);

        var metin = new StringBuilder();
        metin.AppendLine($"Hafta: {Tarih(pazartesi)} Pazartesi – {Tarih(h.Pazar)} Pazar. Sayılar uygulamanın veritabanından hesaplandı.");
        metin.AppendLine();

        Bolum(metin, "Alışkanlıklar", h.Aliskanliklar.Select(AliskanlikSatiri).ToList());
        Bolum(metin, "Kitap", h.Kitaplar.SelectMany(KitapSatirlari).ToList());
        Bolum(metin, "Spor", h.Spor is { } s ? [$"Antrenman: {s.Antrenman}", $"Set: {s.Set}", $"Toplam hacim: {Sayi(s.Hacim)} kg"] : []);
        Bolum(metin, "Kilo", h.Tartilar.Select(KiloSatiri).ToList());
        var t = h.Hatirlaticilar;
        Bolum(metin, "Hatırlatıcılar", t.Bos
            ? []
            : [$"Zamanında yapılan: {t.Zamaninda}", $"Geç yapılan: {t.Gec}", $"Ertelenen: {t.Ertelenen}", $"Kaçan: {t.Kacanlar.Count}"]);
        return metin.ToString().TrimEnd() + "\n";
    }

    private static void Bolum(StringBuilder metin, string baslik, List<string> satirlar)
    {
        metin.AppendLine($"## {baslik}");
        metin.AppendLine();
        if (satirlar.Count == 0)
            metin.AppendLine(KayitYok);
        foreach (var satir in satirlar)
            metin.AppendLine($"- {satir}");
        metin.AppendLine();
    }

    private static string AliskanlikSatiri(AliskanlikHaftasi a)
    {
        var satir = $"{a.Ad}: {a.Yapilan}/{a.Hedef} gün · seri {a.Seri} {(a.Haftada ? "hafta" : "gün")}";
        if (a.Toplam is { } toplam)
            satir += $" · toplam {Sayi(toplam)}{(string.IsNullOrWhiteSpace(a.Birim) ? "" : " " + a.Birim.Trim())}";
        return satir;
    }

    private static string[] KitapSatirlari(KitapHaftasi k) =>
    [
        $"{k.Ad}: okunan {Sayi(k.Okunan)} {k.Birim}",
        k.Bitenler.Count == 0 ? $"{k.Ad}: biten yok" : $"{k.Ad}: biten {k.Bitenler.Count} ({string.Join(", ", k.Bitenler)})",
    ];

    private static string KiloSatiri(TartiHaftasi t)
    {
        if (t.Adet == 1)
            return $"{t.Ad}: tek ölçüm {Sayi(t.Ilk)} {t.Birim} ({Gun(t.IlkGun)})";

        return $"{t.Ad}: ilk {Sayi(t.Ilk)} {t.Birim} ({Gun(t.IlkGun)}) · son {Sayi(t.Son)} {t.Birim} ({Gun(t.SonGun)}) · fark {(t.Fark > 0 ? "+" : "")}{Sayi(t.Fark)} {t.Birim}";
    }

    private static string Tarih(DateOnly gun) => $"{gun.Day} {Aylar[gun.Month - 1]} {gun.Year}";

    private static string Gun(DateOnly gun) => $"{gun.Day} {Aylar[gun.Month - 1]}";

    // 82.40 -> "82,4"; the number the person typed, with a Turkish comma.
    private static string Sayi(decimal deger) => deger.ToString("0.##", CultureInfo.InvariantCulture).Replace('.', ',');
}
