using Kafamdakiler.Claude;
using Kafamdakiler.Data;
using Kafamdakiler.Takvim;

namespace Kafamdakiler.Gmail;

// What the last round did with the mail it met: how many came, how many the rules dropped before any model, how many went to the cheap
// model, how many it found important, how many went on to the extraction model. `Uyari` is a fixed sentence when the round stopped
// because a model's daily cap is reached (the mail waits for the next day); null otherwise.
public record GmailTaramaSayilari(int Gelen, int Elenen, int SecmeyeGiden, int Onemli, int CikarmayaGiden, string? Uyari = null);

// When the last scan round got as far as asking Gmail, and its numbers. Held in memory: after a restart it is empty until the next round.
public class GmailTaramaDurumu
{
    private long _sonTarama;
    private volatile GmailTaramaSayilari? _sonSayilar;

    public GmailTaramaSayilari? SonSayilar
    {
        get => _sonSayilar;
        set => _sonSayilar = value;
    }

    public DateTimeOffset? SonTarama
    {
        get => Volatile.Read(ref _sonTarama) is var tik and > 0 ? new DateTimeOffset(tik, TimeSpan.Zero) : null;
        set => Volatile.Write(ref _sonTarama, value?.UtcTicks ?? 0);
    }
}

// Starts a scan round of the primary inbox when the chosen interval has passed (GmailTaramaAyari). With Gmail switched off in the
// settings, or Google or Claude not set up, it does nothing at all, quietly.
public class GmailTaramaServisi(
    IServiceScopeFactory kapsamlar, GmailAyari ayar, TakvimAyari takvimAyari, ClaudeAyari claudeAyari, GmailTaramaKosucusu kosucu,
    ILogger<GmailTaramaServisi> log) : BackgroundService
{
    protected override async Task ExecuteAsync(CancellationToken ct)
    {
        if (!ayar.Acik || !takvimAyari.Acik || !claudeAyari.Acik)
        {
            log.LogInformation("Gmail scan is off (Gmail:Acik, the Google settings and Claude:Komut must all be set).");
            return;
        }

        // How often the clock is looked at. The interval itself is read from the database every time, so a change needs no restart.
        using var zamanlayici = new PeriodicTimer(TimeSpan.FromTicks(Math.Clamp(ayar.Aralik.Ticks, TimeSpan.TicksPerSecond, TimeSpan.TicksPerMinute)));
        while (await zamanlayici.WaitForNextTickAsync(ct))
        {
            try
            {
                using var kapsam = kapsamlar.CreateScope();
                var db = kapsam.ServiceProvider.GetRequiredService<AppDbContext>();
                kosucu.VaktiGeldiyseBaslat(await GmailTaramaYonetimi.AralikAsync(db, ayar, ct));
            }
            catch (Exception e) when (e is not OperationCanceledException)
            {
                log.LogError(e, "The Gmail scan interval could not be read.");
            }
        }
    }

    // A round that runs is cancelled with the application; wait for it to leave the database alone.
    public override async Task StopAsync(CancellationToken ct)
    {
        await base.StopAsync(ct);
        await kosucu.Tur.WaitAsync(ct);
    }
}

public static class GmailServisleri
{
    public static IServiceCollection AddGmail(this IServiceCollection services, IConfiguration config)
    {
        services.AddSingleton(GmailAyari.Oku(config));
        services.AddSingleton<IGmailIstemcisi, GmailIstemcisi>();
        services.AddSingleton<GmailTaramaDurumu>();
        services.AddSingleton<GmailTaramaKosucusu>();
        services.AddScoped<GmailTaramaYonetimi>();
        services.AddScoped<GmailTarayici>();
        services.AddHostedService<GmailTaramaServisi>();
        return services;
    }
}
