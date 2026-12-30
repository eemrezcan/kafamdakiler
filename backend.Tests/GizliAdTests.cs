using System.Text.Json;
using Kafamdakiler.Bildirimler;
using Kafamdakiler.Eylemler;
using Kafamdakiler.Gizlilik;
using Microsoft.EntityFrameworkCore;

namespace Kafamdakiler.Tests;

// How a hidden project's name is found (K-0046/m04), in the two places that hide, on the same examples: the brain's answer masks it, a
// stored text that has it is not read back.
public sealed class GizliAdTests(UygulamaFabrikasi uygulama) : GunTestTabani(uygulama), IClassFixture<UygulamaFabrikasi>
{
    // The hidden name, a text, and the text as a visible task would show it. The same text back: the name is not in it.
    public static TheoryData<string, string, string> Ornekler => new()
    {
        { "Ev", "Ev işleri", "••• işleri" },
        { "Ev", "Evdeki boya", "••• boya" },
        { "Ev", "görev listesi", "görev listesi" },
        { "Ev", "ilk satır\nEv planı", "ilk satır\n••• planı" },
        { "Beyin", "Beyin'de bir not", "••• bir not" },
        { "Beyin", "Beyin’de bir not", "••• bir not" },
        { "Beyin", "(Beyindeki) iş", "(•••) iş" },
        { "Beyin", "İkincibeyin kurulumu", "İkincibeyin kurulumu" },
        { "Vitrin", "Vitrinde fiyat listesi", "••• fiyat listesi" },
        { "İmalat", "imalat planı", "••• planı" },
        { "İmalat", "İMALATTA duruş", "••• duruş" },
        { "Imalat", "imalat planı", "••• planı" },
        { "Işık", "ışık ölçümü", "••• ölçümü" },
        { "Işık", "IŞIKLAR yandı", "••• yandı" },
        { "Kır", "kira ödemesi", "kira ödemesi" },
        { "AI", "ai kursu", "••• kursu" },
        { "C++ (yeni)", "c++ (yeni) sürümü", "••• sürümü" },
        { "A.B", "aXb raporu", "aXb raporu" },
        { "Mutfak", "mutfağa raf", "••• raf" },
        { "Mutfak", "Mutfak dolabı", "••• dolabı" },
        { "Kitap Kulübü", "kitap kulübünde sunum", "••• sunum" },
        // One syllable does not soften: "At" is not in "adana".
        { "At", "adana yolu", "adana yolu" },
    };

    private static GizliProje Gizli(string ad) => new() { Kimlik = "gizli-proje-kimligi", Ad = ad, GizlenmeAni = Pazartesi.ToUniversalTime() };

    [Theory]
    [MemberData(nameof(Ornekler))]
    public void TheBrainsAnswer_MasksTheName(string ad, string metin, string beklenen)
    {
        var veri = JsonSerializer.SerializeToElement(new { gorevler = new[] { new { kimlik = "bir-gorev", baslik = metin } } });

        var sonuc = new GizliBeyinSuzgeci([Gizli(ad)]).Suz(["gorev", "liste"], veri, out _);

        Assert.Equal(beklenen, sonuc!.Value.GetProperty("gorevler")[0].GetProperty("baslik").GetString());
    }

    [Theory]
    [MemberData(nameof(Ornekler))]
    public async Task AStoredTextWithTheName_IsNotReadBack(string ad, string metin, string beklenen)
    {
        await using var db = YeniDb();
        await db.GizliProjeler.ExecuteDeleteAsync(Ct);
        await db.Bildirimler.IgnoreQueryFilters().ExecuteDeleteAsync(Ct);
        await db.Eylemler.IgnoreQueryFilters().ExecuteDeleteAsync(Ct);
        db.Bildirimler.Add(new Bildirim
        {
            KullaniciId = await db.Users.Select(u => u.Id).FirstAsync(Ct), Baslik = metin, Metin = "-", KaynakTuru = "sistem",
            Anahtar = Guid.NewGuid().ToString("N"), OlusmaAni = Pazartesi.ToUniversalTime(),
        });
        // The same text inside a JSON column, where a line break is written as two characters.
        db.Eylemler.Add(new Eylem
        {
            Tur = "gorev-ekle", Yuk = JsonSerializer.Serialize(new { baslik = metin }), Ozet = "-", Kaynak = "ses", CreatedAt = Pazartesi.ToUniversalTime(),
        });
        db.GizliProjeler.Add(Gizli(ad));
        await db.SaveChangesAsync(Ct);

        var kalan = (await db.Bildirimler.CountAsync(Ct), await db.Eylemler.CountAsync(Ct));

        Assert.Equal(metin == beklenen ? (1, 1) : (0, 0), kalan);
        await db.GizliProjeler.ExecuteDeleteAsync(Ct);
    }
}
