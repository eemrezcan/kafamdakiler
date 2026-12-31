using System.Net;
using System.Text.Json;
using System.Text.RegularExpressions;
using Kafamdakiler.Eylemler;
using Kafamdakiler.Gizlilik;
using Kafamdakiler.Yakalamalar;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;

namespace Kafamdakiler.Tests;

// What the tests of the two screens with suggestions share: a browser's shoes (cookies, antiforgery tokens, no automatic redirects, no
// JavaScript) over the whole app, and captures and suggestions put there the way the app puts them.
public abstract partial class OneriSayfaTestTabani(UygulamaFabrikasi uygulama) : TakvimTestTabani(uygulama)
{
    [GeneratedRegex("name=\"__RequestVerificationToken\"[^>]*value=\"([^\"]+)\"")]
    private static partial Regex TokenDeseni();

    protected WebApplicationFactory<Program> Fabrikam { get; private set; } = null!;

    protected HttpClient Tarayici { get; private set; } = null!;

    protected async Task HazirlaAsync()
    {
        await TemizleAsync();
        await using (var db = YeniDb())
        {
            await db.Yakalamalar.ExecuteDeleteAsync(Ct);
            await db.Dosyalar.ExecuteDeleteAsync(Ct);
            await db.Bildirimler.ExecuteDeleteAsync(Ct);
        }

        Fabrikam = Fabrika(google: false);
        Tarayici = await WebOturumu.GirisliAsync(Fabrikam, UygulamaFabrikasi.SahipEposta, Ct);
    }

    protected async Task<string> SayfaAsync(string yol)
    {
        var yanit = await Tarayici.GetAsync(yol, Ct);
        Assert.Equal(HttpStatusCode.OK, yanit.StatusCode);
        return await WebOturumu.HamAsync(yanit, Ct);
    }

    protected static string Duz(string html) => Regex.Replace(WebUtility.HtmlDecode(Regex.Replace(html, "<[^>]+>", " ")), "\\s+", " ").Trim();

    protected static string Ana(string html) => html[html.IndexOf("<main", StringComparison.Ordinal)..html.IndexOf("</main>", StringComparison.Ordinal)];

    protected async Task<string> TokenAsync() => TokenDeseni().Match(await Tarayici.GetStringAsync("/", Ct)).Groups[1].Value;

    protected async Task<HttpResponseMessage> PostAsync(string sayfa, string islem, Dictionary<string, string> alanlar)
    {
        var govde = new Dictionary<string, string>(alanlar) { ["__RequestVerificationToken"] = await TokenAsync() };
        return await Tarayici.PostAsync($"{sayfa}?handler={islem}", new FormUrlEncodedContent(govde), Ct);
    }

    // The redirect of a write, followed once: where it went and what the page says there.
    protected async Task<(string Adres, string Sayfa)> IzleAsync(HttpResponseMessage yanit)
    {
        Assert.Equal(HttpStatusCode.Redirect, yanit.StatusCode);
        var adres = yanit.Headers.Location!.OriginalString;
        return (adres, await SayfaAsync(adres.Split('#')[0]));
    }

    protected async Task<Yakalama> YakalamaEkleAsync(
        string? metin, YakalamaOkumasi okuma = YakalamaOkumasi.Okundu, int dakikaOnce = 0, Guid? fotograf = null)
    {
        var y = new Yakalama
        {
            Metin = metin, Okuma = okuma, ClaudeBaksin = okuma != YakalamaOkumasi.Kapali, FotografId = fotograf,
            YakalandiAt = Saat.Simdi.AddMinutes(-dakikaOnce),
        };
        await using var db = YeniDb();
        db.Yakalamalar.Add(y);
        await db.SaveChangesAsync(Ct);
        return y;
    }

    protected static object Hatirlatici(string baslik, string gun = "2026-11-08", string saat = "10:00:00") =>
        new { baslik, gun, saat, tekrar = "yok" };

    // Through the queue, as the reader or the mail scan would.
    protected async Task<Guid> OneriEkleAsync(
        string ozet, object? yuk = null, Guid? yakalama = null, string kaynak = "yakala", string tur = HatirlaticiKurTuru.Anahtar)
    {
        using var kapsam = Fabrikam.Services.CreateScope();
        var sonuc = await kapsam.ServiceProvider.GetRequiredService<EylemServisi>().OnerAsync(
            new EylemOnerisi(tur, JsonSerializer.SerializeToElement(yuk ?? Hatirlatici(ozet)), ozet, kaynak, DisKaynak: true, YakalamaId: yakalama), Ct);
        Assert.True(sonuc.Basarili, sonuc.Mesaj);
        return sonuc.Eylem!.Id;
    }

    // As the queue leaves one whose effect failed.
    protected async Task KurulamadiYapAsync(Guid id, string neden = "Beyin cevap vermedi.")
    {
        await using var db = YeniDb();
        await db.Eylemler.Where(e => e.Id == id).ExecuteUpdateAsync(
            s => s.SetProperty(e => e.Durum, EylemDurumu.Hatali).SetProperty(e => e.HataMesaji, neden), Ct);
    }

    protected async Task GizleAsync(string ad)
    {
        await using var db = YeniDb();
        db.GizliProjeler.Add(new GizliProje { Kimlik = "gizli-proje", Ad = ad, Gorevler = [], GizlenmeAni = Saat.Simdi });
        await db.SaveChangesAsync(Ct);
    }

    protected async Task<Eylem> EylemAsync(Guid id)
    {
        await using var db = YeniDb();
        return await db.Eylemler.IgnoreQueryFilters().AsNoTracking().SingleAsync(e => e.Id == id, Ct);
    }

    protected async Task<Yakalama> SatirAsync(Guid id)
    {
        await using var db = YeniDb();
        return await db.Yakalamalar.AsNoTracking().SingleAsync(y => y.Id == id, Ct);
    }
}
