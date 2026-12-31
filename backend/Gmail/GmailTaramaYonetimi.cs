using Kafamdakiler.Claude;
using Kafamdakiler.Data;
using Kafamdakiler.Takvim;
using Microsoft.EntityFrameworkCore;

namespace Kafamdakiler.Gmail;

// How often the mail is scanned, as the Sahip chose it on the management page (K-0044/m04). One row, always row 1; without a row
// the `Gmail:AralikDakika` setting decides. 0 means the clock never starts a round ("kapalı"); "Şimdi tara" still works.
public class GmailTaramaAyari
{
    public int Id { get; set; } = 1;
    public int AralikDakika { get; set; }
}

public class GmailTaramaAyariYazDto
{
    public int? AralikDakika { get; set; }
}

// What the management screens show about the scan. `Eksikler` says in fixed sentences what has to be set up before a round can
// read mail; empty when nothing is missing. `SonTarama` and `SonSayilar` are held in memory: empty after a restart until the
// next round.
public record GmailTaramaDto(
    int AralikDakika, IReadOnlyList<int> Secenekler, bool Suruyor, DateTimeOffset? SonTarama, GmailTaramaSayilari? SonSayilar,
    int OkunanMail, IReadOnlyList<string> Eksikler, bool YenidenBaglanmali);

// Runs scan rounds, one at a time, whether the clock or the Sahip asked: a second request while a round runs starts nothing.
public class GmailTaramaKosucusu(
    IServiceScopeFactory kapsamlar, IHostApplicationLifetime omur, TimeProvider saat, ILogger<GmailTaramaKosucusu> log)
{
    private readonly object _kilit = new();
    private Task _tur = Task.CompletedTask;
    // The clock's first round comes one interval after start-up: a restart does not fire a burst of Claude calls.
    private DateTimeOffset _sonBaslama = saat.GetUtcNow();

    public bool Suruyor
    {
        get
        {
            lock (_kilit)
                return !_tur.IsCompleted;
        }
    }

    // The round that runs, or the last one; it never faults.
    public Task Tur
    {
        get
        {
            lock (_kilit)
                return _tur;
        }
    }

    // False when a round is already running.
    public bool Baslat()
    {
        lock (_kilit)
        {
            if (!_tur.IsCompleted)
                return false;

            _sonBaslama = saat.GetUtcNow();
            _tur = Task.Run(KosAsync);
            return true;
        }
    }

    // The clock's question: has a full interval passed since the last round started (by anyone)?
    public bool VaktiGeldiyseBaslat(TimeSpan aralik)
    {
        DateTimeOffset son;
        lock (_kilit)
            son = _sonBaslama;
        return aralik > TimeSpan.Zero && saat.GetUtcNow() - son >= aralik && Baslat();
    }

    private async Task KosAsync()
    {
        try
        {
            using var kapsam = kapsamlar.CreateScope();
            var ozet = await kapsam.ServiceProvider.GetRequiredService<GmailTarayici>().TurAsync(omur.ApplicationStopping);
            if (ozet.ErisimSorunu is { } sorun)
                log.LogInformation("Gmail scan waits: {Sorun}.", sorun);
            else if (ozet.SinirDoldu)
                log.LogInformation("Gmail scan stopped: a model's daily calls are nearly used up.");

            if (ozet.Islenen + ozet.Atlanan + ozet.Basarisiz > 0)
                log.LogInformation("Gmail scan: {Read} read ({Suggested} suggestions), {Skipped} skipped, {Failed} failed (will retry).", ozet.Islenen, ozet.Onerilen, ozet.Atlanan, ozet.Basarisiz);
        }
        catch (OperationCanceledException) when (omur.ApplicationStopping.IsCancellationRequested)
        {
        }
        catch (Exception e)
        {
            log.LogError(e, "The Gmail scan round failed.");
        }
    }
}

// The management side of the scan: the chosen interval, its state and "scan now".
public class GmailTaramaYonetimi(
    AppDbContext db, GmailAyari ayar, TakvimAyari takvimAyari, ClaudeIstemcisi claude, GmailTaramaKosucusu kosucu, GmailTaramaDurumu durum)
{
    public static readonly IReadOnlyList<int> Secenekler = [15, 30, 60, 180, 0];

    public static async Task<TimeSpan> AralikAsync(AppDbContext db, GmailAyari ayar, CancellationToken ct) =>
        await db.GmailTaramaAyarlari.AsNoTracking().FirstOrDefaultAsync(ct) is { } satir ? TimeSpan.FromMinutes(satir.AralikDakika) : ayar.Aralik;

    public async Task<GmailTaramaDto> DurumAsync(CancellationToken ct)
    {
        var (eksikler, yenidenBaglan) = await EksiklerAsync(ct);
        var aralik = await AralikAsync(db, ayar, ct);
        var okunan = await db.GmailMesajlari.CountAsync(m => m.Sonuc != GmailSonucu.Hata, ct);
        return new GmailTaramaDto((int)Math.Ceiling(aralik.TotalMinutes), Secenekler, kosucu.Suruyor, durum.SonTarama, durum.SonSayilar, okunan, eksikler, yenidenBaglan);
    }

    // False when the number is not one of the choices.
    public async Task<bool> AralikAyarlaAsync(int? dakika, CancellationToken ct)
    {
        if (dakika is not { } dk || !Secenekler.Contains(dk))
            return false;

        var satir = await db.GmailTaramaAyarlari.FirstOrDefaultAsync(ct);
        if (satir is null)
        {
            satir = new GmailTaramaAyari();
            db.GmailTaramaAyarlari.Add(satir);
        }

        satir.AralikDakika = dk;
        await db.SaveChangesAsync(ct);
        return true;
    }

    // Starts a round unless something is missing (then `Eksikler` says what) or one is already running.
    public async Task<(bool Basladi, IReadOnlyList<string> Eksikler)> SimdiTaraAsync(CancellationToken ct)
    {
        var (eksikler, _) = await EksiklerAsync(ct);
        return eksikler.Count > 0 ? (false, eksikler) : (kosucu.Baslat(), eksikler);
    }

    private async Task<(IReadOnlyList<string> Eksikler, bool YenidenBaglan)> EksiklerAsync(CancellationToken ct)
    {
        var eksikler = new List<string>();
        var yenidenBaglan = false;
        if (!ayar.Acik)
            eksikler.Add("Gmail taraması sunucu ayarında kapalı (Gmail:Acik).");

        if (!takvimAyari.Acik)
        {
            eksikler.Add("Google ayarları yapılmamış.");
        }
        else
        {
            var baglanti = await db.GoogleBaglantilari.AsNoTracking().FirstOrDefaultAsync(ct);
            if (baglanti is null)
            {
                eksikler.Add("Google hesabı bağlı değil.");
            }
            else if (baglanti.Durum != GoogleBaglantiDurumu.Bagli || !baglanti.KapsamVar(TakvimAyari.GmailKapsami))
            {
                yenidenBaglan = true;
                eksikler.Add(baglanti.Durum != GoogleBaglantiDurumu.Bagli ? "Google bağlantısı koptu." : "Gmail'i okuma izni verilmemiş.");
            }
        }

        if (!claude.Bagli)
            eksikler.Add("Claude bağlı değil.");

        return (eksikler, yenidenBaglan);
    }
}
