using System.ComponentModel.DataAnnotations;
using Kafamdakiler.Beyin;
using Kafamdakiler.Bildirimler;
using Kafamdakiler.Claude;
using Kafamdakiler.Data;
using Kafamdakiler.Eylemler;
using Kafamdakiler.Gmail;
using Kafamdakiler.Ozet;
using Kafamdakiler.Takvim;
using Kafamdakiler.Yonetim;
using Microsoft.AspNetCore.Identity;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;
using Microsoft.EntityFrameworkCore;

namespace Kafamdakiler.Pages.Yonetim;

// The Sahip's panel (T08): the Asistan's permissions, its sessions, the brain and the Google Calendar connection (K2.3c). The rules live
// in YonetimIslemleri and GoogleBaglanti, shared with /api/yonetim and /api/google.
public class IndexModel(
    AppDbContext db, UserManager<IdentityUser<Guid>> kullanicilar, BeyinIstemcisi beyin, BeyinAyari ayar, EylemServisi eylemler,
    GoogleBaglanti googleBaglanti, TakvimEsitleyici esitleyici, ClaudeIstemcisi claude, GmailTaramaYonetimi gmail, HaftalikOzetYazici haftalikOzet,
    BildirimServisi bildirimler, PushDurumu pushDurumu) : PageModel
{
    public record GrupKarti(IzinGruplari.Grup Grup, GrupKipi Kip);

    // The cards (Kapalı / Okur / Okur ve yazar); the raw list below stays for "Gelişmiş".
    public List<GrupKarti> GrupKartlari { get; private set; } = [];


    public List<IzinDto> IzinListesi { get; private set; } = [];

    // Every kind of suggestion and whether it is made at all (K-0044/m03).
    public List<EylemKipiDto> EylemKipleri { get; private set; } = [];

    public BeyinDurumDto BeyinDurumu { get; private set; } = new(false, null, 0);

    // Today's Claude calls per model against their caps.
    public IReadOnlyList<ClaudeKullanimi> ClaudeKullanimi { get; private set; } = [];

    // The mail scan: interval, state and what the last round did with the mail it met.
    public GmailTaramaDto Gmail { get; private set; } = new(0, GmailTaramaYonetimi.Secenekler, false, null, null, 0, [], false);

    // The last weekly summary note written to the brain (null: none yet).
    public HaftalikOzetKaydi? SonOzet { get; private set; }

    // Push to the phones (FCM): on or off, how many devices are registered, and how the last send went.
    public PushDurumDto PushBilgisi { get; private set; } = new(false, 0, null);

    public GoogleDurumDto GoogleDurumu { get; private set; } = new(false, "kapali", null, [], null, 0);

    // How the Google callback went, from its redirect (?google=bagli, or ?google=hata&neden=...). Only fixed texts reach the page.
    public string? GoogleSonucu { get; private set; }

    public bool GoogleSonucuHata { get; private set; }

    // Short success message, shown once as a toast by the layout.
    [TempData]
    public string? Bildirim { get; set; }

    [TempData]
    public string? Hata { get; set; }

    // The "Asistan'ın şifresi" form. Only OnPostAsistanSifre looks at it; the other handlers ignore it.
    [BindProperty]
    public AsistanSifreGirdisi Sifre { get; set; } = new();

    public class AsistanSifreGirdisi
    {
        [Required(ErrorMessage = "Yeni şifre zorunlu.")]
        [DataType(DataType.Password)]
        [Display(Name = "Yeni şifre")]
        public string YeniSifre { get; set; } = "";

        [Required(ErrorMessage = "Şifreyi tekrar yaz.")]
        [Compare(nameof(YeniSifre), ErrorMessage = "Şifreler aynı değil.")]
        [DataType(DataType.Password)]
        [Display(Name = "Yeni şifre (tekrar)")]
        public string YeniSifreTekrar { get; set; } = "";
    }

    public async Task OnGetAsync(string? google, string? neden, CancellationToken ct)
    {
        (GoogleSonucu, GoogleSonucuHata) = google switch
        {
            "bagli" => ("Google Takvim bağlandı.", false),
            "hata" => (GoogleHatasi(neden), true),
            _ => (null, false),
        };
        await YukleAsync(ct);
    }

    private static string GoogleHatasi(string? neden) => neden switch
    {
        "kapali" => "Google ayarları yapılmamış.",
        "state" or "sureDoldu" => "Bağlantı isteğinin süresi doldu ya da geçersiz. Bağla düğmesine yeniden bas.",
        "kullanici" => "Bu bağlantı isteği başka bir oturuma ait. Bağla düğmesine yeniden bas.",
        "reddedildi" => "Google'da izin verilmedi.",
        "eksikIzin" => "Google gereken izinlerin hepsini vermedi. Bağlanırken takvim izinlerini işaretli bırak.",
        _ => "Google bağlantıyı tamamlayamadı. Bağla düğmesine yeniden bas.",
    };

    private async Task YukleAsync(CancellationToken ct)
    {
        IzinListesi = await YonetimIslemleri.IzinleriGetirAsync(kullanicilar);
        var acik = IzinListesi.Where(i => i.Acik).Select(i => i.Izin).ToHashSet();
        GrupKartlari = IzinGruplari.Tumu.Select(g => new GrupKarti(g, IzinGruplari.KipBul(g, acik))).ToList();
        EylemKipleri = await eylemler.KipleriGetirAsync(ct);
        BeyinDurumu = await YonetimIslemleri.BeyinDurumuAsync(db, beyin, ayar, ct);
        GoogleDurumu = await googleBaglanti.DurumAsync(ct);
        ClaudeKullanimi = claude.Kullanim();
        Gmail = await gmail.DurumAsync(ct);
        SonOzet = await haftalikOzet.SonKayitAsync(ct);
        PushBilgisi = new(bildirimler.PushAcik, await bildirimler.CihazSayisiAsync(ct), pushDurumu.Son);
    }

    public async Task<IActionResult> OnPostIzinAsync(string izin, bool acik)
    {
        if (!Izinler.Gecerli(izin))
            return BadRequest();

        try
        {
            await YonetimIslemleri.IzinAyarlaAsync(kullanicilar, izin, acik);
            Bildirim = acik ? "İzin açıldı" : "İzin kapatıldı";
        }
        catch (EszamanliDegisiklikException hata)
        {
            Hata = hata.Message;
        }

        return RedirectToPage();
    }

    // One card's choice. `kip` is read as text like the action modes below; `Ozel` is a reading, not a choice.
    public async Task<IActionResult> OnPostGrupAsync(string grup, string kip)
    {
        if (IzinGruplari.Bul(grup) is not { } bulunan || string.IsNullOrEmpty(kip) || !char.IsLetter(kip[0])
            || !Enum.TryParse<GrupKipi>(kip, ignoreCase: true, out var yeniKip) || yeniKip == GrupKipi.Ozel || !Enum.IsDefined(yeniKip))
            return BadRequest();

        try
        {
            await YonetimIslemleri.GrupAyarlaAsync(kullanicilar, bulunan, yeniKip);
            Bildirim = "İzinler kaydedildi";
        }
        catch (EszamanliDegisiklikException hata)
        {
            Hata = hata.Message;
        }

        return RedirectToPage();
    }

    // `kip` is read as text: a value that is not a mode name must not silently become the default mode.
    public async Task<IActionResult> OnPostEylemKipiAsync(string tur, string kip, CancellationToken ct)
    {
        if (string.IsNullOrEmpty(kip) || !char.IsLetter(kip[0]) || !Enum.TryParse<EylemKipi>(kip, ignoreCase: true, out var yeniKip) || !Enum.IsDefined(yeniKip))
            return BadRequest();

        if (await eylemler.KipAyarlaAsync(tur, yeniKip, EylemEndpoints.KullaniciId(User), ct) is null)
            return NotFound();

        Bildirim = "Kaydedildi";
        return RedirectToPage();
    }

    public async Task<IActionResult> OnPostGmailAralikAsync(int? aralikDakika, CancellationToken ct)
    {
        if (!await gmail.AralikAyarlaAsync(aralikDakika, ct))
            return BadRequest();

        Bildirim = "Kaydedildi";
        return RedirectToPage();
    }

    public async Task<IActionResult> OnPostGmailTaraAsync(CancellationToken ct)
    {
        var (basladi, eksikler) = await gmail.SimdiTaraAsync(ct);
        if (eksikler.Count > 0)
            Hata = string.Join(" ", eksikler);
        else
            Bildirim = basladi ? "Tarama başladı" : "Tarama zaten sürüyor";
        return RedirectToPage();
    }

    public async Task<IActionResult> OnPostOturumlariKapatAsync()
    {
        await YonetimIslemleri.AsistaninOturumlariniKapatAsync(kullanicilar);
        Bildirim = "Asistan'ın oturumları kapatıldı";
        return RedirectToPage();
    }

    public async Task<IActionResult> OnPostAsistanSifreAsync(CancellationToken ct)
    {
        // Only this form's fields count; the other handlers' posts carry none of them.
        if (!ModelState.IsValid)
        {
            await YukleAsync(ct);
            return Page();
        }

        var sonuc = await YonetimIslemleri.AsistaninSifresiniYenileAsync(kullanicilar, Sifre.YeniSifre);
        if (!sonuc.Succeeded)
        {
            foreach (var hata in sonuc.Errors)
                ModelState.AddModelError($"{nameof(Sifre)}.{nameof(Sifre.YeniSifre)}", hata.Description);

            await YukleAsync(ct);
            return Page();
        }

        Bildirim = "Asistan'ın şifresi değişti, oturumları kapatıldı";
        return RedirectToPage();
    }

    // Writes this week's summary note now, for trying it out. A week already written is left as it is.
    public async Task<IActionResult> OnPostOzetYazAsync(CancellationToken ct)
    {
        var sonuc = await haftalikOzet.SimdiYazAsync(ct);
        switch (sonuc.Durum)
        {
            case OzetDurumu.Yazildi:
                Bildirim = $"Haftalık özet beyne yazıldı ({HaftalikOzetOlusturucu.Kimlik(sonuc.Hafta)})";
                break;
            case OzetDurumu.ZatenVardi:
                Bildirim = $"Bu haftanın özeti zaten yazılmış ({HaftalikOzetOlusturucu.Kimlik(sonuc.Hafta)}); üstüne yazılmaz";
                break;
            case OzetDurumu.BeyinYok:
                Hata = "Beyin bağlı değil; haftalık özet yazılamadı.";
                break;
            default:
                Hata = "Beyin haftalık özeti almadı; sonra yeniden dene.";
                break;
        }

        return RedirectToPage();
    }

    // Sends a test notification to the Sahip's own phones, the same way as POST /api/bildirim/test.
    public async Task<IActionResult> OnPostPushTestAsync(CancellationToken ct)
    {
        if (EylemEndpoints.KullaniciId(User) is not { } id)
            return Forbid();

        if (!bildirimler.PushAcik)
        {
            Hata = "Push kapalı: Firebase:AnahtarDosyasi ayarlı değil.";
            return RedirectToPage();
        }

        var bildirim = await bildirimler.OlusturAsync(id, "Test bildirimi", "Sunucudan telefona anlık bildirim çalışıyor.", "test", rota: null, hedefKimligi: null, ct);
        var sonuc = (await bildirimler.GonderAsync(bildirim, ct))!;
        if (sonuc.Hedef == 0)
            Hata = "Bu hesapta kayıtlı cihaz yok; uygulamayı açıp giriş yap.";
        else if (sonuc.Giden == 0)
            Hata = $"Bildirim gitmedi ({sonuc.Hedef} cihaz denendi); ayrıntı sunucu günlüğünde.";
        else
            Bildirim = $"Test bildirimi {sonuc.Giden} cihaza gönderildi";

        return RedirectToPage();
    }

    // To Google's consent screen; Google sends the browser back to /google/donus, which ends at this page.
    public async Task<IActionResult> OnPostGoogleBaglaAsync(CancellationToken ct)
    {
        if (EylemEndpoints.KullaniciId(User) is not { } id)
            return Forbid();

        if (await googleBaglanti.BaslatAsync(id, ct) is not { } adres)
        {
            Hata = "Google ayarları yapılmamış.";
            return RedirectToPage();
        }

        return Redirect(adres.AbsoluteUri);
    }

    public async Task<IActionResult> OnPostGoogleKesAsync(CancellationToken ct)
    {
        var sonuc = await googleBaglanti.KesAsync(ct);
        if (!sonuc.BaglantiVardi)
            Bildirim = "Zaten bağlı değildi";
        else if (sonuc.GoogleIptal)
            Bildirim = "Google Takvim bağlantısı kesildi";
        else
            Hata = "Bağlantı bu uygulamada kesildi ama Google'da izin iptal edilemedi. Google hesabının güvenlik sayfasından da kaldır.";

        return RedirectToPage();
    }

    // The same sync as POST /api/google/esitle, run now instead of waiting for the next round.
    public async Task<IActionResult> OnPostGoogleEsitleAsync(CancellationToken ct)
    {
        var ozet = await esitleyici.TurAsync(ct);
        if (ozet.ErisimSorunu is { } sorun)
            Hata = sorun == ErisimDurumu.Kapali ? "Google ayarları yapılmamış." : new ErisimSonucu(sorun).Mesaj;
        else
            Bildirim = $"Takvim eşitlendi: {ozet.Eklenen} yeni, {ozet.Guncellenen} güncellenen, {ozet.Silinen} silinen";

        return RedirectToPage();
    }
}
