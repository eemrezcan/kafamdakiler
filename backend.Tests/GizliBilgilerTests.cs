using System.Diagnostics;
using System.Text.Json;
using System.Text.RegularExpressions;

namespace Kafamdakiler.Tests;

// K-0012: secrets stay out of the repo. These tests read the repo's own files (no database, no app).
public sealed partial class GizliBilgilerTests
{
    [GeneratedRegex(@"^[A-Z0-9_]*(PASSWORD|SECRET|TOKEN|KEY)[A-Z0-9_]*=(.*)$", RegexOptions.Multiline)]
    private static partial Regex GizliAnahtarSatiri();

    private static string Kok()
    {
        var klasor = new DirectoryInfo(AppContext.BaseDirectory);
        while (klasor is not null && !File.Exists(Path.Combine(klasor.FullName, "Kafamdakiler.slnx")))
            klasor = klasor.Parent;
        return klasor?.FullName ?? throw new InvalidOperationException("The repository root (Kafamdakiler.slnx) was not found.");
    }

    private static IEnumerable<(string Yol, string Deger)> Yapraklar(JsonElement oge, string yol = "")
    {
        if (oge.ValueKind == JsonValueKind.Object)
            foreach (var alan in oge.EnumerateObject())
                foreach (var y in Yapraklar(alan.Value, yol.Length == 0 ? alan.Name : $"{yol}:{alan.Name}"))
                    yield return y;
        else if (oge.ValueKind == JsonValueKind.String)
            yield return (yol, oge.GetString()!);
    }

    // The settings file that is committed holds the keys only: every connection string, seed value and secret is empty.
    [Fact]
    public void Appsettings_HoldsOnlyTheKeys_OfTheSecrets()
    {
        using var belge = JsonDocument.Parse(File.ReadAllText(Path.Combine(Kok(), "backend", "appsettings.json")));

        var dolu = Yapraklar(belge.RootElement)
            .Where(y => y.Yol.StartsWith("ConnectionStrings:") || y.Yol.StartsWith("Seed:") || Regex.IsMatch(y.Yol, "Password|Secret|Token|ApiKey", RegexOptions.IgnoreCase))
            .Where(y => y.Deger.Length > 0)
            .Select(y => y.Yol)
            .ToList();

        Assert.Empty(dolu);
    }

    // No source file reads the environment itself: the values come through IConfiguration, which the host fills from
    // user-secrets, environment variables and appsettings.
    [Fact]
    public void TheCode_ReadsValuesOnlyThroughIConfiguration()
    {
        var kaynaklar = Directory.EnumerateFiles(Path.Combine(Kok(), "backend"), "*.cs", SearchOption.AllDirectories)
            .Where(d => !d.Contains($"{Path.DirectorySeparatorChar}obj{Path.DirectorySeparatorChar}") && !d.Contains($"{Path.DirectorySeparatorChar}bin{Path.DirectorySeparatorChar}"))
            .Where(d => File.ReadAllText(d).Contains("GetEnvironmentVariable"))
            .ToList();

        Assert.Empty(kaynaklar);
    }

    // Development uses dotnet user-secrets: the project names its secrets store (the values live outside the repo).
    [Fact]
    public void TheProject_NamesItsUserSecretsStore()
    {
        var proje = File.ReadAllText(Path.Combine(Kok(), "backend", "Kafamdakiler.csproj"));

        Assert.Matches(@"<UserSecretsId>[0-9a-f-]{36}</UserSecretsId>", proje);
    }

    // A filled-in .env never enters git (the real file is ignored), and only the empty example is allowed in.
    [Theory]
    [InlineData("deploy/.env")]
    [InlineData(".env")]
    [InlineData("deploy/.env.production")]
    public void TheFilledInEnvFiles_AreIgnoredByGit(string yol)
    {
        Assert.True(GitIgnoreMi(yol), $"{yol} is not ignored by git");
        Assert.False(GitIgnoreMi("deploy/.env.example"), "the example must stay trackable");
    }

    [Fact]
    public void TheEnvExample_HasNoSecretValues()
    {
        var ornek = File.ReadAllText(Path.Combine(Kok(), "deploy", ".env.example"));

        var eslesmeler = GizliAnahtarSatiri().Matches(ornek);

        Assert.NotEmpty(eslesmeler);
        Assert.All(eslesmeler, m => Assert.True(string.IsNullOrWhiteSpace(m.Groups[2].Value), $"a secret value is filled in: {m.Value.Split('=')[0]}"));
    }

    // On the server the app gets the same keys as environment variables, from the .env file.
    [Fact]
    public void TheServerCompose_PassesTheSecretsAsEnvironmentVariables_FromTheEnvFile()
    {
        var compose = File.ReadAllText(Path.Combine(Kok(), "deploy", "compose.yaml"));

        Assert.Matches(@"ConnectionStrings__Default:.*Password=\$\{POSTGRES_PASSWORD\}", compose);
        Assert.Matches(@"Seed__SahipPassword:\s*\$\{SAHIP_PASSWORD\}", compose);
        Assert.Matches(@"Seed__AsistanPassword:\s*\$\{ASISTAN_PASSWORD\}", compose);
    }

    private static bool GitIgnoreMi(string yol)
    {
        var bilgi = new ProcessStartInfo("git", ["check-ignore", "-q", "--", yol]) { WorkingDirectory = Kok(), RedirectStandardError = true, RedirectStandardOutput = true };
        using var islem = Process.Start(bilgi) ?? throw new InvalidOperationException("git did not start.");
        islem.WaitForExit();
        return islem.ExitCode == 0;
    }
}
