using System.Globalization;
using System.Text.Json;
using System.Text.RegularExpressions;
using Kafamdakiler.Data;
using Kafamdakiler.Yakalamalar;
using Microsoft.EntityFrameworkCore;

namespace Kafamdakiler.Beyin;

// The read side of the brain (K-0023, narrowed to tasks and project names by K-0045): it calls beyin.py through
// BeyinIstemcisi and turns the answer into a DTO. `--gizli-dahil` is never passed: hidden records stay out of every answer.
public static partial class BeyinOkuma
{
    // How a failure of the brain becomes an HTTP status. One table: the brain's own error code (`hata.kod`) decides.
    // `gizli` is a 404 on purpose: a hidden record must look the same as one that does not exist.
    private static readonly Dictionary<string, int> KodDurumlari = new()
    {
        ["gecersiz-arguman"] = StatusCodes.Status400BadRequest,
        ["yasak-yol"] = StatusCodes.Status400BadRequest,
        ["bulunamadi"] = StatusCodes.Status404NotFound,
        ["gizli"] = StatusCodes.Status404NotFound,
    };

    // The status for a result that is not a success. Unknown brain codes, unreadable output: 502; no answer in time: 504.
    public static int DurumKodu(BeyinSonucu sonuc) => sonuc.Durum switch
    {
        BeyinDurumu.BagliDegil => StatusCodes.Status503ServiceUnavailable,
        BeyinDurumu.BeyinHatasi when KodDurumlari.TryGetValue(sonuc.HataKodu ?? "", out var kod) => kod,
        BeyinDurumu.ZamanAsimi => StatusCodes.Status504GatewayTimeout,
        _ => StatusCodes.Status502BadGateway,
    };

    // Fixed texts: the brain's own message can contain paths, so it goes to the log, not to the client.
    internal static BeyinYaniti<T> Hata<T>(BeyinSonucu sonuc, ILogger log)
    {
        var durum = DurumKodu(sonuc);
        if (durum >= 500 && sonuc.Durum != BeyinDurumu.BagliDegil)
            log.LogWarning("Brain answered badly ({Durum}, {Kod}): {Mesaj}", sonuc.Durum, sonuc.HataKodu, sonuc.Mesaj);

        var (baslik, ayrinti) = durum switch
        {
            StatusCodes.Status400BadRequest => ("Geçersiz istek", "Beyin isteği kabul etmedi."),
            StatusCodes.Status404NotFound => ("Bulunamadı", "İstenen kayıt bulunamadı."),
            StatusCodes.Status503ServiceUnavailable => ("Beyin bağlı değil", "Bu makinede beyin ayarlı değil ya da komutu bulunamadı."),
            StatusCodes.Status504GatewayTimeout => ("Beyin zamanında cevap vermedi", "Biraz sonra tekrar dene."),
            _ => ("Beyin cevabı anlaşılamadı", "Beyin hata verdi ya da beklenmeyen bir cevap döndü."),
        };
        return new BeyinYaniti<T>(durum, Baslik: baslik, Ayrinti: ayrinti);
    }

    private static async Task<BeyinYaniti<T>> CalistirAsync<T>(
        BeyinIstemcisi beyin, ILogger log, IEnumerable<string> komut, Func<JsonElement, T> donustur, CancellationToken ct)
    {
        var sonuc = await beyin.CalistirAsync(komut, ct);
        if (!sonuc.Basarili)
            return Hata<T>(sonuc, log);

        try
        {
            return new BeyinYaniti<T>(StatusCodes.Status200OK, donustur(sonuc.Veri!.Value));
        }
        catch (Exception e) when (e is InvalidDataException or InvalidOperationException or FormatException or KeyNotFoundException)
        {
            return Hata<T>(new BeyinSonucu(BeyinDurumu.BozukCikti, Mesaj: "Beklenmeyen biçim: " + e.Message), log);
        }
    }

    // Handlers

    public static async Task<IResult> Durum(BeyinIstemcisi beyin, BeyinAyari ayar, AppDbContext db, CancellationToken ct)
    {
        var bekleyen = await db.Yakalamalar.CountAsync(y => y.Durum == YakalamaDurumu.Bekliyor, ct);
        return Results.Ok(new BeyinDurumDto(beyin.Bagli, VaultAdi(beyin, ayar), bekleyen));
    }

    // The folder name only: the full path is the server's business.
    internal static string? VaultAdi(BeyinIstemcisi beyin, BeyinAyari ayar) =>
        beyin.Bagli ? Path.GetFileName(Path.TrimEndingDirectorySeparator(ayar.Vault)) : null;

    // The /api handlers: the typed reads below, turned into an HTTP answer.

    public static async Task<IResult> Projeler(BeyinIstemcisi beyin, ILogger log, CancellationToken ct) =>
        (await ProjelerAl(beyin, log, ct)).Sonuc();

    // The typed reads: the API handler above and the web pages both go through these, so the error table and the
    // hidden-record locks are the same for both and the web cannot go around them.

    public static Task<BeyinYaniti<List<ProjeOzetDto>>> ProjelerAl(BeyinIstemcisi beyin, ILogger log, CancellationToken ct) =>
        CalistirAsync(beyin, log, ["proje", "liste"], ProjeListesi, ct);

    public static Task<BeyinYaniti<List<AcikGorevDto>>> AcikGorevlerAl(BeyinIstemcisi beyin, ILogger log, CancellationToken ct) =>
        CalistirAsync(beyin, log, ["gorev", "liste"], veri => GorevDizisi(veri).Where(Gorunur).Where(AcikYol).Select(g => new AcikGorevDto(
            Gerekli(g, "kimlik"), Gerekli(g, "baslik"), Metin(g, "proje"), Metin(g, "alan"), Tarih(g, "bitis"), Metin(g, "sonraki_adim"), Metin(g, "oncelik"))).ToList(), ct);

    // Every task, the finished and cancelled ones too, with what the tasks screen shows of it (K-0046).
    public static Task<BeyinYaniti<List<GorevKaydiDto>>> TumGorevlerAl(BeyinIstemcisi beyin, ILogger log, CancellationToken ct) =>
        CalistirAsync(beyin, log, ["gorev", "liste", "--durum=hepsi"], veri => GorevDizisi(veri).Where(Gorunur).Where(AcikYol).Select(g => new GorevKaydiDto(
            Gerekli(g, "kimlik"), Gerekli(g, "baslik"), Metin(g, "proje"), Gerekli(g, "durum"), Tarih(g, "bitis"), Metin(g, "oncelik"), Metin(g, "sonraki_adim"),
            Metin(g, "tetik"), DiziAlani(g, "bekleyen").Select(b => b.GetString() ?? "").ToList())).ToList(), ct);

    // Conversions: beyin.py's JSON -> our DTOs. A missing required field is an InvalidDataException (a 502).

    private static List<ProjeOzetDto> ProjeListesi(JsonElement veri) =>
        Dizi(veri).Where(Gorunur).Where(AcikYol).Select(p => new ProjeOzetDto(Gerekli(p, "kimlik"), Gerekli(p, "baslik"))).ToList();

    // The tasks the API may show, by their ids: not hidden, not in a closed folder. Read with `gorev liste --durum=hepsi` (the brain leaves hidden ones
    // out itself, and never gets `--gizli-dahil` from here), so a finished task is in it too. An id that two tasks share counts only when both
    // may be shown. When the brain cannot be read the set is empty: what cannot be checked is not shown.
    public static async Task<HashSet<string>> IzinliGorevlerAl(BeyinIstemcisi beyin, ILogger log, CancellationToken ct)
    {
        var sonuc = await beyin.CalistirAsync(["gorev", "liste", "--durum=hepsi"], ct);
        if (!sonuc.Basarili)
        {
            log.LogWarning("The list of tasks the API may show could not be read ({Durum}); plan items linked to a task are left out", sonuc.Durum);
            return [];
        }

        try
        {
            var gorevler = GorevDizisi(sonuc.Veri!.Value).Select(g => (Kimlik: Metin(g, "kimlik"), Izinli: Gorunur(g) && AcikYol(g))).Where(g => g.Kimlik is not null).ToList();
            var yasak = gorevler.Where(g => !g.Izinli).Select(g => g.Kimlik!).ToHashSet(StringComparer.Ordinal);
            return gorevler.Where(g => g.Izinli && !yasak.Contains(g.Kimlik!)).Select(g => g.Kimlik!).ToHashSet(StringComparer.Ordinal);
        }
        catch (InvalidDataException e)
        {
            log.LogWarning("The list of tasks the API may show was not in the known shape: {Mesaj}", e.Message);
            return [];
        }
    }

    // Fail closed: a record is shown only when it says it is not hidden or says nothing about it.
    // (`gizli` present and anything but false hides it; the brain already leaves hidden ones out.)
    internal static bool Gorunur(JsonElement kayit) =>
        !kayit.TryGetProperty("gizli", out var g) || g.ValueKind == JsonValueKind.False || g.ValueKind == JsonValueKind.Null;

    // Whatever lives in `finans/` or `kisisel/` never leaves through this API, wherever it shows up (a project,
    // an open task, an overdue task). A record that names no path is left alone: the day plan has none.
    internal static bool AcikYol(JsonElement kayit) => !NotYolu.Kapali(Metin(kayit, "yol"));

    internal static IEnumerable<JsonElement> Dizi(JsonElement e) =>
        e.ValueKind == JsonValueKind.Array ? e.EnumerateArray() : throw new InvalidDataException("liste bekleniyordu");

    // The answer of `gorev liste --json` (K-0040/m02): an object whose `gorevler` is the list of tasks (it also says how many are waiting:
    // `bekleyen_sayisi`). A bare list is not the shape any more.
    internal static IEnumerable<JsonElement> GorevDizisi(JsonElement veri) =>
        veri.ValueKind == JsonValueKind.Object && veri.TryGetProperty("gorevler", out var gorevler) && gorevler.ValueKind == JsonValueKind.Array
            ? gorevler.EnumerateArray()
            : throw new InvalidDataException("'gorevler' listesi bekleniyordu");

    internal static IEnumerable<JsonElement> DiziAlani(JsonElement e, string ad) =>
        e.TryGetProperty(ad, out var d) && d.ValueKind == JsonValueKind.Array ? d.EnumerateArray() : [];

    internal static string? Metin(JsonElement e, string ad) =>
        e.TryGetProperty(ad, out var d) && d.ValueKind == JsonValueKind.String ? d.GetString() : null;

    internal static string Gerekli(JsonElement e, string ad) =>
        Metin(e, ad) is { Length: > 0 } m ? m : throw new InvalidDataException($"'{ad}' alanı yok");

    internal static DateOnly? Tarih(JsonElement e, string ad) =>
        DateOnly.TryParseExact(Metin(e, ad), "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, out var t) ? t : null;

    [GeneratedRegex(@"^[a-z0-9]+(-[a-z0-9]+)*\z", RegexOptions.CultureInvariant)]
    internal static partial Regex KimlikKalibi();
}

// The vault path the app accepts (the brain checks again, this is the first lock): relative, ends in .md, no ".."
// and no dot-folders such as .beyin, and not in the closed folders (finance and personal notes stay in the brain).
public static partial class NotYolu
{
    public const int EnUzun = 300;

    // \z, not $: in .NET `$` also matches before a final newline.
    [GeneratedRegex(@"^[\p{L}\p{N}][\p{L}\p{N} _-]*(/[\p{L}\p{N}][\p{L}\p{N} _-]*)*\.md\z", RegexOptions.CultureInvariant)]
    private static partial Regex Kalip();

    private static readonly string[] KapaliKlasorler = ["finans/", "kisisel/"];

    public static bool Kapali(string? yol) =>
        yol is not null && KapaliKlasorler.Any(k => yol.StartsWith(k, StringComparison.OrdinalIgnoreCase));

    public static bool Gecerli(string? yol) =>
        yol is { Length: > 0 and <= EnUzun } && Kalip().IsMatch(yol) && !Kapali(yol);
}
