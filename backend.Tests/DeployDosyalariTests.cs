using System.Text.RegularExpressions;

namespace Kafamdakiler.Tests;

// K-0020: the deploy files of the repo. Like the secrets tests, these read the repo's own files (no database, no app).
public sealed class DeployDosyalariTests
{
    private static string Oku(params string[] yol)
    {
        var klasor = new DirectoryInfo(AppContext.BaseDirectory);
        while (klasor is not null && !File.Exists(Path.Combine(klasor.FullName, "Kafamdakiler.slnx")))
            klasor = klasor.Parent;
        var kok = klasor?.FullName ?? throw new InvalidOperationException("The repository root (Kafamdakiler.slnx) was not found.");
        return File.ReadAllText(Path.Combine([kok, .. yol]));
    }

    // The top-level service names of a compose file (two-space indent under `services:`).
    private static string[] Servisler(string compose)
    {
        var bolum = Regex.Match(compose, @"^services:\s*\n(?<g>(?:[ \t].*\n|\s*\n)+)", RegexOptions.Multiline).Groups["g"].Value;
        return Regex.Matches(bolum, @"^  (?<ad>[a-z][a-z0-9-]*):\s*$", RegexOptions.Multiline).Select(m => m.Groups["ad"].Value).ToArray();
    }

    // The server runs the app and Postgres in one compose file (the proxy is not there for now: access is Tailscale only).
    [Fact]
    public void TheServerCompose_RunsTheAppAndPostgres_AsServicesOfOneFile()
    {
        var servisler = Servisler(Oku("deploy", "compose.yaml"));

        Assert.Contains("api", servisler);
        Assert.Contains("db", servisler);
        Assert.Matches(@"image:\s*postgres:", Oku("deploy", "compose.yaml"));
    }

    // Access is only through Tailscale: the app answers on the loopback address, the database has no published port.
    [Fact]
    public void TheServerCompose_PublishesTheAppOnLoopbackOnly_AndTheDatabaseNotAtAll()
    {
        var compose = Oku("deploy", "compose.yaml");

        var yayimlananlar = Regex.Matches(compose, @"^\s*-\s*""?(?<p>[0-9.:]+:\d+:\d+|\d+:\d+)""?\s*$", RegexOptions.Multiline)
            .Select(m => m.Groups["p"].Value).ToArray();
        Assert.Equal(["127.0.0.1:8080:8080"], yayimlananlar);
        var db = compose[compose.IndexOf("\n  db:", StringComparison.Ordinal)..compose.IndexOf("\n  api:", StringComparison.Ordinal)];
        Assert.DoesNotMatch(@"^\s+ports:", db);
    }

    // Development: only Postgres runs in Compose; the app runs from the IDE.
    [Fact]
    public void TheDevelopmentCompose_HasOnlyPostgres()
    {
        Assert.Equal(["db"], Servisler(Oku("compose.yaml")));
    }

    // The backup: a pg_dump of the database plus the data folder, encrypted by restic and sent to Backblaze B2, every day.
    [Fact]
    public void TheBackup_DumpsTheDatabase_AndSendsTheFolderEncryptedToB2_EveryDay()
    {
        var betik = Oku("deploy", "yedek", "yedek.sh");
        var zamanlayici = Oku("deploy", "yedek", "kafamdakiler-yedek.timer");
        var ornek = Oku("deploy", "yedek", "restic.env.example");

        Assert.Matches(@"pg_dump\b.*--format=custom", betik.Replace("\\\n", " "));
        Assert.Matches(@"restic backup ""\$PROJE""", betik);
        Assert.Matches(@"OnCalendar=\*-\*-\* \d\d:\d\d", zamanlayici);
        Assert.Matches(@"(?m)^RESTIC_REPOSITORY=s3:https://<endpoint>/", ornek);
        Assert.Contains("RESTIC_PASSWORD=", ornek);
    }
}
