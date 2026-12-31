using System.Text.Json;
using Kafamdakiler.Eylemler;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;

namespace Kafamdakiler.Pages;

// What was typed into "Düzelt" when Kur was refused, so the fields come back filled.
public record DuzeltmeDenemesi(Guid Id, string? Baslik, string? Gun, string? Saat);

// One waiting (or failed) suggestion as its card shows it. `Kaynak` is where it came from; null on the capture's own row.
public record OneriKarti(Eylem Eylem, string TurAdi, string? Kaynak, string? Ac, DuzeltmeDenemesi? Deneme)
{
    public static string Simge(string tur) => tur switch
    {
        HatirlaticiKurTuru.Anahtar => "lucide-bell",
        PlanEkleTuru.Anahtar => "lucide-list-todo",
        GorevEkleTuru.Anahtar or GorevKapatTuru.Anahtar => "lucide-check",
        TakvimEkleTuru.Anahtar => "lucide-calendar-plus",
        TakvimTasiTuru.Anahtar => "lucide-calendar",
        _ => "lucide-sparkles",
    };

    // The fields of "Düzelt": the suggestion's own, or what was typed if Kur was just refused.
    public OneriDuzeltme.Alanlar Alanlar()
    {
        var a = OneriDuzeltme.Oku(Eylem);
        if (Deneme?.Id != Eylem.Id)
            return a;
        return a with
        {
            Baslik = a.Baslik is null ? null : Deneme.Baslik ?? a.Baslik,
            Gun = a.Gun is null ? null : Deneme.Gun ?? a.Gun,
            Saat = a.Saat is null ? null : Deneme.Saat ?? a.Saat,
        };
    }
}

// One suggestion that could not be set up, with why. `YenidenDenenir`: a second try is offered.
public record KurulamayanOneri(Eylem Eylem, bool YenidenDenenir, string? Kaynak, string? Ac);

// The decisions on a suggestion from a page (K-0044/m02): the same EylemServisi as the API, so the rules live there. Shared by the
// notification center and the capture screen; every write comes back to the page (post-redirect-get), so it works without JavaScript.
public abstract class OneriSayfasi(EylemServisi eylemler, EylemTurleri turler) : PageModel
{
    protected EylemServisi Eylemler => eylemler;

    public string TurAdi(string tur) => turler.Bul(tur)?.GorunenAd ?? tur;

    public bool GeriAlinabilir(string tur) => turler.Bul(tur)?.GeriAlinabilir ?? false;

    public bool YenidenDenenir(Eylem e) => eylemler.YenidenDenenir(e);

    [TempData]
    public string? Hata { get; set; }

    // Short success message, shown once as a toast by the layout.
    [TempData]
    public string? Bildirim { get; set; }

    // What was just set up: shown once above the page, with its "Geri al".
    [TempData]
    public string? Kurulan { get; set; }

    // A Guid, not its text: the cookie's serializer reads a text that looks like one back as a Guid.
    [TempData]
    public Guid? KurulanId { get; set; }

    [TempData]
    public bool KurulanGeriAlinir { get; set; }

    [TempData]
    public string? DenemeMetni { get; set; }

    public DuzeltmeDenemesi? Deneme { get; private set; }

    protected Guid? KullaniciId => EylemEndpoints.KullaniciId(User);

    // Called by the page's OnGet: reads the one-time values.
    protected void OneriIletileriniOku() =>
        Deneme = DenemeMetni is { } m ? JsonSerializer.Deserialize<DuzeltmeDenemesi>(m) : null;

    // Where a decision goes back to. `yakalama` is the capture it was taken on, if the page shows one row open.
    protected abstract IActionResult DonusSonucu(Guid? yakalama);

    public async Task<IActionResult> OnPostKurAsync(Guid oneri, Guid? ac, CancellationToken ct)
    {
        if (await eylemler.GetirAsync(oneri, ct) is not { } eylem)
            return Reddet("Bu öneri artık yok.", ac);
        if (eylem.Durum is not (EylemDurumu.Bekliyor or EylemDurumu.Hatali))
            return Reddet(KararVerilmis, ac);

        var baslik = Alan(OneriDuzeltme.BaslikAlani);
        var gun = Alan(OneriDuzeltme.GunAlani);
        var saat = Alan(OneriDuzeltme.SaatAlani);
        var sonuc = await eylemler.UygulaAsync(oneri, OneriDuzeltme.Uygula(eylem, baslik, gun, saat), KullaniciId, CancellationToken.None);
        if (sonuc.Basarili)
        {
            var kurulan = sonuc.Eylem!;
            Kurulan = OneriDuzeltme.KurulanMetni(kurulan);
            KurulanId = oneri;
            KurulanGeriAlinir = GeriAlinabilir(kurulan.Tur);
            return DonusSonucu(ac);
        }

        if (sonuc.Tur == EylemSonucuTuru.Gecersiz)
            DenemeMetni = JsonSerializer.Serialize(new DuzeltmeDenemesi(oneri, baslik, gun, saat));
        return await ReddetAsync(sonuc, oneri, ac, ct);
    }

    public async Task<IActionResult> OnPostYoksayAsync(Guid oneri, Guid? ac, bool birDaha, CancellationToken ct)
    {
        var sonuc = await eylemler.ReddetAsync(oneri, birDaha, KullaniciId, CancellationToken.None);
        if (!sonuc.Basarili)
            return await ReddetAsync(sonuc, oneri, ac, ct);

        Bildirim = birDaha ? "Yoksayıldı; bu tür bir daha önerilmeyecek" : "Yoksayıldı";
        return DonusSonucu(ac);
    }

    public async Task<IActionResult> OnPostGeriAlAsync(Guid oneri, Guid? ac, CancellationToken ct)
    {
        var sonuc = await eylemler.GeriAlAsync(oneri, KullaniciId, CancellationToken.None);
        if (!sonuc.Basarili)
            return Reddet(sonuc.Mesaj ?? "Bu öneri artık yok.", ac);

        Bildirim = "Geri alındı";
        return DonusSonucu(ac);
    }

    private const string KararVerilmis = "Bu öneri zaten karara bağlanmış.";

    private string? Alan(string ad) => Request.Form.TryGetValue(ad, out var d) ? d.ToString() : null;

    private async Task<IActionResult> ReddetAsync(EylemSonucu sonuc, Guid oneri, Guid? ac, CancellationToken ct) => sonuc.Tur switch
    {
        EylemSonucuTuru.Bulunamadi => Reddet("Bu öneri artık yok.", ac),
        // Two tabs, or the phone at the same moment: say it in the person's words, not the queue's.
        EylemSonucuTuru.Catisma when await eylemler.GetirAsync(oneri, ct) is not { Durum: EylemDurumu.Bekliyor or EylemDurumu.Hatali } => Reddet(KararVerilmis, ac),
        _ => Reddet(sonuc.Mesaj ?? "İşlem yapılamadı.", ac),
    };

    protected IActionResult Reddet(string mesaj, Guid? ac)
    {
        Hata = mesaj;
        return DonusSonucu(ac);
    }
}
