using System.Globalization;
using System.Text.Json;
using System.Text.Json.Nodes;
using System.Text.RegularExpressions;
using Kafamdakiler.Eylemler;

namespace Kafamdakiler.Pages;

// "Düzelt" before Kur: the title, the day and the time of a suggestion, read from and written back into its payload. Which of the three a
// kind has, and under which names, is all this knows; the corrected payload is checked by the kind itself when it is applied.
public static partial class OneriDuzeltme
{
    private static readonly CultureInfo Tr = CultureInfo.GetCultureInfo("tr-TR");

    [GeneratedRegex(@"\b\d{4}-\d{2}-\d{2}\b")]
    private static partial Regex GunDeseni();

    public const string BaslikAlani = "baslik";
    public const string GunAlani = "gun";
    public const string SaatAlani = "saat";

    // Null: the kind has no such field. An empty string: it has one and nothing is in it.
    public record Alanlar(string? Baslik, string? Gun, string? Saat, string GunEtiketi = "Gün")
    {
        public bool Var => Baslik is not null || Gun is not null || Saat is not null;
    }

    public static Alanlar Oku(Eylem e)
    {
        var y = Coz(e.Yuk);
        switch (e.Tur)
        {
            case HatirlaticiKurTuru.Anahtar:
                return new(Metin(y, "baslik"), Metin(y, "gun"), SaatMetni(Metin(y, "saat")));
            case PlanEkleTuru.Anahtar:
                return new(Metin(y, "metin"), Metin(y, "gun"), null);
            case GorevEkleTuru.Anahtar:
                return new(Metin(y, "baslik"), Metin(y, "bitis"), null, "Bitiş");
            case TakvimEkleTuru.Anahtar or TakvimTasiTuru.Anahtar:
            {
                var baslik = e.Tur == TakvimEkleTuru.Anahtar ? Metin(y, "baslik") : null;
                if (TumGun(y))
                    return new(baslik, Metin(y, "gun"), null);
                return An(Metin(y, "baslangic")) is { } an
                    ? new(baslik, an.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture), an.ToString("HH:mm", CultureInfo.InvariantCulture))
                    : new(baslik, "", "");
            }
            default:
                return new(null, null, null);
        }
    }

    // What was set up, in one line. The queue's summary is written when the suggestion arrives, so after a correction it still says the old
    // thing: when it no longer holds what the payload says, the line is made from the payload.
    public static string KurulanMetni(Eylem e)
    {
        var a = Oku(e);
        string[] parcalar = [a.Baslik ?? "", a.Gun ?? "", a.Saat ?? ""];
        if (parcalar.All(p => e.Ozet.Contains(p, StringComparison.Ordinal)))
            return Okunur(e.Ozet);

        var zaman = $"{a.Gun} {a.Saat}".Trim();
        var baslik = string.IsNullOrEmpty(a.Baslik) ? e.Ozet : a.Baslik;
        return Okunur(zaman.Length == 0 ? baslik : $"{baslik} ({zaman})");
    }

    // A stored text with its days as a person reads them: "2027-01-12 10:00" becomes "12 Oca 2027 10:00".
    public static string Okunur(string metin) => GunDeseni().Replace(metin, m =>
        DateOnly.TryParseExact(m.Value, "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, out var gun)
            ? gun.ToString("d MMM yyyy", Tr)
            : m.Value);

    // The payload with what the person changed; null when nothing differs, so the stored one is applied. A value left out (null) is not a
    // change; an emptied one is, and the kind's own check says whether it may be empty.
    public static JsonElement? Uygula(Eylem e, string? baslik, string? gun, string? saat)
    {
        var eski = Oku(e);
        baslik = eski.Baslik is null || baslik?.Trim() == eski.Baslik ? null : baslik?.Trim();
        gun = eski.Gun is null || gun?.Trim() == eski.Gun ? null : gun?.Trim();
        saat = eski.Saat is null || saat?.Trim() == eski.Saat ? null : saat?.Trim();
        if (baslik is null && gun is null && saat is null)
            return null;

        var y = Coz(e.Yuk);
        if (baslik is not null)
            y[e.Tur == PlanEkleTuru.Anahtar ? "metin" : "baslik"] = baslik;

        switch (e.Tur)
        {
            case HatirlaticiKurTuru.Anahtar:
                Yaz(y, "gun", gun);
                Yaz(y, "saat", saat is null or "" ? saat : saat + ":00");
                break;
            case PlanEkleTuru.Anahtar:
                Yaz(y, "gun", gun);
                break;
            case GorevEkleTuru.Anahtar:
                Yaz(y, "bitis", gun);
                break;
            case TakvimEkleTuru.Anahtar or TakvimTasiTuru.Anahtar:
                EtkinlikZamani(y, gun, saat);
                break;
        }

        return JsonSerializer.SerializeToElement(y);
    }

    // A moved start takes the end with it, so the event keeps its length (and its offset).
    private static void EtkinlikZamani(JsonObject y, string? gun, string? saat)
    {
        if (gun is null && saat is null)
            return;

        if (TumGun(y))
        {
            if (Gun(Metin(y, "gun")) is { } eskiGun && Gun(gun) is { } yeniGun && Gun(Metin(y, "bitisGunu")) is { } son)
                y["bitisGunu"] = $"{son.AddDays(yeniGun.DayNumber - eskiGun.DayNumber):yyyy-MM-dd}";
            Yaz(y, "gun", gun);
            return;
        }

        if (An(Metin(y, "baslangic")) is not { } bas)
            return;

        var tarih = gun ?? bas.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture);
        var saatMetni = saat ?? bas.ToString("HH:mm", CultureInfo.InvariantCulture);
        if (Gun(tarih) is not { } yeniTarih || !TimeOnly.TryParseExact(saatMetni, "HH:mm", CultureInfo.InvariantCulture, DateTimeStyles.None, out var yeniSaat))
        {
            // Written as it is, so the kind refuses it with its own sentence.
            y["baslangic"] = $"{tarih}T{saatMetni}";
            return;
        }

        var yeni = new DateTimeOffset(yeniTarih.ToDateTime(yeniSaat), bas.Offset);
        y["baslangic"] = AnMetni(yeni);
        if (An(Metin(y, "bitis")) is { } bitis)
            y["bitis"] = AnMetni(yeni + (bitis - bas));
    }

    private static void Yaz(JsonObject y, string ad, string? deger)
    {
        if (deger is null)
            return;
        if (deger.Length == 0)
            y.Remove(ad);
        else
            y[ad] = deger;
    }

    private static JsonObject Coz(string yuk) => JsonNode.Parse(yuk) as JsonObject ?? [];

    private static string Metin(JsonObject y, string ad) => y[ad] is JsonValue v && v.TryGetValue<string>(out var s) ? s : "";

    private static bool TumGun(JsonObject y) => y["tumGun"] is JsonValue v && v.TryGetValue<bool>(out var t) && t;

    // "10:00:00" as a time field shows it.
    private static string SaatMetni(string saat) => saat.Length >= 5 ? saat[..5] : saat;

    private static DateOnly? Gun(string? metin) =>
        DateOnly.TryParseExact(metin, "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, out var g) ? g : null;

    private static DateTimeOffset? An(string metin) =>
        DateTimeOffset.TryParse(metin, CultureInfo.InvariantCulture, DateTimeStyles.None, out var an) ? an : null;

    private static string AnMetni(DateTimeOffset an) => an.ToString("yyyy-MM-dd'T'HH:mm:sszzz", CultureInfo.InvariantCulture);
}
