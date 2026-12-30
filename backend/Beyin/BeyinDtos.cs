namespace Kafamdakiler.Beyin;

// What the read endpoints return. Each one is built field by field from beyin.py's output (BeyinDonusumleri);
// the raw JSON is never passed through, so a field the screens do not need cannot leak.
// The names carry a "Beyin" prefix where the habit module already has the same name (OpenAPI schema names must differ).

public record BeyinDurumDto(bool Bagli, string? Vault, int BekleyenYakalama);

public record ProjeOzetDto(string Kimlik, string Baslik);

// An open task the screens may offer (not hidden, not from a closed folder): for the pick lists of the day page.
public record AcikGorevDto(string Kimlik, string Baslik, string? Proje, string? Alan, DateOnly? Bitis, string? SonrakiAdim = null, string? Oncelik = null);

// A task in any state, as the tasks screen reads it. `Durum` is the brain's word (gelen, aktif, bekliyor, engelli, bitti, iptal),
// `Tetik` the condition it waits for, `Bekleyen` the unfinished tasks it waits on (an empty id for one that may not be named).
public record GorevKaydiDto(
    string Kimlik, string Baslik, string? Proje, string Durum, DateOnly? Bitis, string? Oncelik, string? SonrakiAdim, string? Tetik, List<string> Bekleyen);

// One row of GET /api/gorevler/acik: an open task to tie a to-do to. `Proje` is the project id, `ProjeAdi` its title (null when the
// brain cannot name it), `Oncelik` the app's words (yuksek, normal, dusuk) or null.
public record GorevSecenegiDto(string Kimlik, string Baslik, string? Proje, string? ProjeAdi, DateOnly? Bitis, string? Oncelik);

// The outcome of a read before it becomes an HTTP answer. `Durum` is the HTTP status (200 = `Veri` is set).
// A failure carries fixed Turkish texts (`Baslik`, `Ayrinti`) or, for a bad input, the field messages (`Alanlar`).
// The API turns it into a response (Sonuc); the web pages read it directly.
public record BeyinYaniti<T>(int Durum, T? Veri = default, string? Baslik = null, string? Ayrinti = null, Dictionary<string, string[]>? Alanlar = null)
{
    public bool Basarili => Durum == StatusCodes.Status200OK;

    // The brain is not set up on this machine: the pages say so instead of failing.
    public bool BagliDegil => Durum == StatusCodes.Status503ServiceUnavailable;

    public IResult Sonuc() =>
        Basarili ? Results.Ok(Veri)
        : Alanlar is not null ? Results.ValidationProblem(Alanlar)
        : Results.Problem(title: Baslik, detail: Ayrinti, statusCode: Durum);
}
