using Kafamdakiler.Claude;

namespace Kafamdakiler.Yakalamalar;

// The "Yakalama" settings. `ArkaPlandaOku` false stops the background reader (the tests run its rounds by hand); the interval is how
// often it looks on its own, for retries, the next day after the daily cap and captures saved without waking it.
public record YakalamaAyari(bool ArkaPlandaOku, TimeSpan Aralik)
{
    public static YakalamaAyari Oku(IConfiguration config) => new(
        config.GetValue("Yakalama:ArkaPlandaOku", true),
        TimeSpan.FromSeconds(Math.Max(1, config.GetValue("Yakalama:OkumaAraligiSaniye", 60))));
}

// Wakes the reader when a capture is saved, so it is read right away without the request waiting for it.
public class YakalamaSinyali
{
    private readonly SemaphoreSlim _uyari = new(0, 1);

    public void Uyar()
    {
        try
        {
            _uyari.Release();
        }
        catch (SemaphoreFullException)
        {
            // Already woken: one round reads everything that waits.
        }
    }

    public Task BekleAsync(TimeSpan enCok, CancellationToken ct) => _uyari.WaitAsync(enCok, ct);
}

// Reads at start-up (what a restart left waiting), then whenever it is woken or the interval passes. Without Claude it does nothing.
public class YakalamaOkumaServisi(
    IServiceScopeFactory kapsamlar, ClaudeAyari claudeAyari, YakalamaAyari ayar, YakalamaSinyali sinyal, ILogger<YakalamaOkumaServisi> log)
    : BackgroundService
{
    protected override async Task ExecuteAsync(CancellationToken ct)
    {
        if (!ayar.ArkaPlandaOku || !claudeAyari.Acik)
            return;

        while (!ct.IsCancellationRequested)
        {
            try
            {
                using var kapsam = kapsamlar.CreateScope();
                var ozet = await kapsam.ServiceProvider.GetRequiredService<YakalamaOkuyucu>().TurAsync(ct);
                if (ozet.Okunan + ozet.Basarisiz > 0)
                    log.LogInformation("Captures: {Read} read ({Suggested} suggestions), {Failed} failed.", ozet.Okunan, ozet.Onerilen, ozet.Basarisiz);
            }
            catch (Exception e) when (e is not OperationCanceledException)
            {
                log.LogError(e, "The capture reading round failed.");
            }

            await sinyal.BekleAsync(ayar.Aralik, ct);
        }
    }
}

public static class YakalamaServisleri
{
    public static IServiceCollection AddYakalamaOkuma(this IServiceCollection services, IConfiguration config)
    {
        services.AddSingleton(YakalamaAyari.Oku(config));
        services.AddSingleton<YakalamaSinyali>();
        services.AddScoped<YakalamaOkuyucu>();
        services.AddHostedService<YakalamaOkumaServisi>();
        return services;
    }
}
