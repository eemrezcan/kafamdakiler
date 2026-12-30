using System.Text.Json;
using System.Text.Json.Nodes;
using System.Text.RegularExpressions;

namespace Kafamdakiler.Gizlilik;

// The brain's side of hiding (K-0046/m04), used by BeyinIstemcisi only: what a hidden project may not be asked to do, and what is taken
// out of `proje liste` and `gorev liste` before anything in the app sees the answer. The brain itself is not changed.
public class GizliBeyinSuzgeci
{
    private const string Maske = "•••";

    private readonly HashSet<string> _kimlikler;
    private readonly HashSet<string> _gorevler;
    private readonly Regex _adlar;

    public GizliBeyinSuzgeci(List<GizliProje> projeler)
    {
        _kimlikler = projeler.Select(p => p.Kimlik).ToHashSet(StringComparer.Ordinal);
        _gorevler = projeler.SelectMany(p => p.Gorevler).ToHashSet(StringComparer.Ordinal);
        // A name or an id as a word of its own, longest first.
        var sozler = projeler.SelectMany(p => new[] { p.Ad, p.Kimlik }).Where(s => s.Length > 0)
            .OrderByDescending(s => s.Length).Select(Regex.Escape);
        _adlar = new Regex($@"(?<![\p{{L}}\p{{N}}])({string.Join('|', sozler)})(?![\p{{L}}\p{{N}}])", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant);
    }

    // A command that would reach into a hidden project: a new task in it, or a change to one of its tasks (by id or by path).
    public bool Yasak(IReadOnlyList<string> komut, IReadOnlyList<string>? konumsal) =>
        komut.Any(a => a.StartsWith("--proje=", StringComparison.Ordinal) && _kimlikler.Contains(a["--proje=".Length..]))
        || (konumsal?.Any(d => _gorevler.Contains(d) || _kimlikler.Any(k => d.StartsWith($"projects/{k}/", StringComparison.OrdinalIgnoreCase))) ?? false);

    // The answer without the hidden projects. Null when the answer is not in the shape that can be checked: it is then not given at all.
    // `yeniGorevler`: tasks of a hidden project that were not known yet, by project.
    public JsonElement? Suz(IReadOnlyList<string> komut, JsonElement veri, out ILookup<string, string> yeniGorevler)
    {
        var yeni = new List<(string Proje, string Gorev)>();
        yeniGorevler = Gruplu(yeni);
        if (komut is not [_, "liste", ..])
            return veri;

        var kok = JsonNode.Parse(veri.GetRawText());
        var liste = komut[0] == "proje" ? kok as JsonArray : (kok as JsonObject)?["gorevler"] as JsonArray;
        if (liste is null)
            return null;

        for (var i = liste.Count - 1; i >= 0; i--)
        {
            if (liste[i] is not JsonObject kayit)
                return null;

            var kimlik = Metin(kayit, "kimlik");
            if (komut[0] == "proje")
            {
                if (kimlik is null || _kimlikler.Contains(kimlik))
                    liste.RemoveAt(i);
                continue;
            }

            var proje = Metin(kayit, "proje");
            var gizliProjede = proje is not null && _kimlikler.Contains(proje);
            if (gizliProjede && kimlik is not null && !_gorevler.Contains(kimlik))
                yeni.Add((proje!, kimlik));
            // An id that a hidden task carries is not given out, whoever else carries it: what hangs on the id could not be told apart.
            if (gizliProjede || kimlik is null || _gorevler.Contains(kimlik))
                liste.RemoveAt(i);
        }

        foreach (var (_, gorev) in yeni)
            _gorevler.Add(gorev);

        if (komut[0] == "gorev")
        {
            for (var i = liste.Count - 1; i >= 0; i--)
            {
                var kayit = (JsonObject)liste[i]!;
                if (_gorevler.Contains(Metin(kayit, "kimlik")!))
                {
                    liste.RemoveAt(i);
                    continue;
                }

                Maskele(kayit);
            }
        }

        yeniGorevler = Gruplu(yeni);
        return JsonSerializer.SerializeToElement(kok);
    }

    private static ILookup<string, string> Gruplu(List<(string Proje, string Gorev)> yeni) => yeni.ToLookup(y => y.Proje, y => y.Gorev);

    // A visible task may name a hidden project in its own words, or wait on a hidden task.
    private void Maskele(JsonObject gorev)
    {
        foreach (var alan in new[] { "baslik", "sonraki_adim", "tetik" })
        {
            if (Metin(gorev, alan) is { } metin)
                gorev[alan] = _adlar.Replace(metin, Maske);
        }

        // Still waiting, without saying on which hidden task.
        foreach (var alan in new[] { "bekler", "bekleyen" })
        {
            if (gorev[alan] is not JsonArray kimlikler)
                continue;

            for (var i = 0; i < kimlikler.Count; i++)
            {
                if (kimlikler[i] is JsonValue d && d.TryGetValue<string>(out var k) && _gorevler.Contains(k))
                    kimlikler[i] = "";
            }
        }
    }

    private static string? Metin(JsonObject nesne, string ad) =>
        nesne[ad] is JsonValue d && d.TryGetValue<string>(out var metin) ? metin : null;
}
