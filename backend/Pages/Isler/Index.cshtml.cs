using System.Globalization;
using Kafamdakiler.Beyin;
using Kafamdakiler.Gizlilik;
using Kafamdakiler.Isler;
using Kafamdakiler.Yapilacaklar;
using Microsoft.AspNetCore.Mvc;

namespace Kafamdakiler.Pages.Isler;

// `Gun` is what the row says about the task's day; null when it has none.
public record GorevSatiriModeli(IslerGorevDto Gorev, string Anahtar, string? Gun, bool Gecikti);

// The tasks screen (K-0046). The same reads and writes as the API: IslerServisi, GizliProjeIslemleri, GunIslemleri and the brain's "gorev
// ekle". Every write comes back to the page with the project it was made in open (`ac`), so it works the same without JavaScript.
public class IndexModel(
    BeyinIstemcisi beyin, ILogger<BeyinIstemcisi> gunluk, IslerServisi isler, GizliProjeIslemleri gizli, GunIslemleri islemler, TimeProvider saat)
    : BeyinSayfasi(beyin, gunluk)
{
    // The key of "Diğer" (tasks without a project) in addresses and element ids; no project id has an underscore.
    public const string DigerAnahtari = "_diger";

    private static readonly CultureInfo Turkce = CultureInfo.GetCultureInfo("tr-TR");

    public DateOnly Bugun { get; } = GunSiniri.Bugun(saat.GetUtcNow());

    // Null when the brain is off or cannot be read; then `Sorun` says which.
    public IslerDto? Isler { get; private set; }

    public bool BagliDegil { get; private set; }

    public string? Sorun { get; private set; }

    public List<GizliProjeDto> Gizlenenler { get; private set; } = [];

    // The project to show open.
    [BindProperty(Name = "ac", SupportsGet = true)]
    public string? Ac { get; set; }

    // What was typed into "Görev ekle" when the task could not be added, so it is not lost.
    [TempData]
    public string? EklenemeyenBaslik { get; set; }

    [TempData]
    public string? EklenemeyenBitis { get; set; }

    [TempData]
    public string? EklenemeyenAdim { get; set; }

    [TempData]
    public bool EklenemeyenBugun { get; set; }

    [TempData]
    public bool EklenemeyenYuksek { get; set; }

    public static string Anahtar(IslerProjeDto p) => p.Kimlik ?? DigerAnahtari;

    // A task as its row shows it: its day in the grey line under the title, red when late.
    public GorevSatiriModeli Satir(IslerGorevDto g, string anahtar) => new(
        g, anahtar,
        g.GecikmeGun is { } gun ? $"{gun} gün gecikti"
        : g.Bitis is not { } bitis ? null
        : bitis == Bugun ? "Bugün bitiyor"
        : bitis.ToString(bitis.Year == Bugun.Year ? "d MMMM" : "d MMMM yyyy", Turkce),
        g.GecikmeGun is not null);

    public async Task OnGetAsync(CancellationToken ct)
    {
        Gizlenenler = await gizli.ListeAsync(ct);
        var yanit = await isler.GetirAsync(ct);
        if (yanit.Basarili)
            Isler = yanit.Veri;
        else if (yanit.BagliDegil)
            BagliDegil = true;
        else
            Sorun = yanit.Ayrinti ?? yanit.Baslik ?? "Beyin cevap vermedi.";
    }

    public async Task<IActionResult> OnPostBugunAlAsync(string? gorev)
    {
        var girdi = new BugunCekGirdisi { GorevKimligi = gorev?.Trim() };
        if (!GorevGecerli(girdi.GorevKimligi))
            return Reddet("Görev kimliği geçerli değil.");

        return Don(await islemler.BugunCekAsync(Bugun, girdi, CancellationToken.None), "Bugüne alındı");
    }

    public async Task<IActionResult> OnPostBugundenCikarAsync(string? gorev)
    {
        if (!GorevGecerli(gorev?.Trim()))
            return Reddet("Görev kimliği geçerli değil.");

        return Don(await islemler.BugundenCikarAsync(Bugun, gorev!.Trim(), CancellationToken.None), "Bugün'den çıkarıldı");
    }

    public async Task<IActionResult> OnPostGorevEkleAsync(string? baslik, string? bitis, string? adim, bool bugun, bool yuksek)
    {
        var girdi = new GorevEkleGirdi(baslik, Ac, null, bitis, adim, null, yuksek ? "yuksek" : null, bugun ? Bugun.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture) : null);
        var yanit = await islemler.GorevEkleAsync(girdi, CancellationToken.None);
        // "Belirsiz" may have written it: nothing is put back into the form, so it is not sent twice.
        if (yanit.Tur is not (YazmaTuru.Tamam or YazmaTuru.Belirsiz))
            (EklenemeyenBaslik, EklenemeyenBitis, EklenemeyenAdim, EklenemeyenBugun, EklenemeyenYuksek) = (baslik, bitis, adim, bugun, yuksek);

        if (yanit.Veri is GorevEklendiDto { BugunHatasi: { } bugunHatasi })
            return Reddet(bugunHatasi);

        return Don(yanit, bugun ? "Görev eklendi, Bugün'de" : "Görev eklendi");
    }

    public async Task<IActionResult> OnPostGizleAsync(string? proje)
    {
        var yanit = await gizli.GizleAsync(proje?.Trim() ?? "", CancellationToken.None);
        if (yanit.Basarili)
        {
            Bildirim = "Proje gizlendi";
            Ac = null;
        }
        else
        {
            YazmaHatasi = yanit.Ayrinti ?? yanit.Baslik ?? "Proje gizlenemedi.";
        }

        return DonusSonucu();
    }

    public async Task<IActionResult> OnPostGosterAsync(string? proje)
    {
        await gizli.GosterAsync(proje?.Trim() ?? "", CancellationToken.None);
        Bildirim = "Proje geri açıldı";
        return DonusSonucu();
    }

    protected override IActionResult DonusSonucu() =>
        string.IsNullOrEmpty(Ac) ? RedirectToPage() : RedirectToPage(null, null, new { ac = Ac }, "p-" + Ac);

    private static bool GorevGecerli(string? kimlik) => kimlik is not null && BeyinYazma.GorevKimligiGecerli(kimlik);

    private IActionResult Reddet(string mesaj)
    {
        YazmaHatasi = mesaj;
        return DonusSonucu();
    }
}
