using System.Text.Json;
using System.Text.Json.Serialization;
using Kafamdakiler.Aliskanliklar;
using Kafamdakiler.Beyin;
using Kafamdakiler.Yapilacaklar;
using Microsoft.EntityFrameworkCore;

namespace Kafamdakiler.Eylemler;

// The payload of "plan-ekle": one to-do for one day. `Gun` is yyyy-MM-dd. `TahminDk` is its estimate in minutes (1-720). `Gorev` links the item to an open task; `GorevAc` opens a new task (titled `Metin`) first and links to that.
// At most one of the two. Old payloads (the voice path never sends them) still parse.
public record PlanEkleYuku(string Gun, string Metin, string? Bolum = null, int? TahminDk = null, string? Gorev = null, PlanGorevAcYuku? GorevAc = null);

// Where a new task goes: exactly one of Proje and Alan (the same rule as "gorev-ekle").
public record PlanGorevAcYuku(string? Proje = null, string? Alan = null);

// "plan-ekle": adds a to-do to a day (K-0040/m05: the day's list is the app's own, not the brain's plan). The to-do is a row of the app's
// database; it is changed in the context and the queue saves it with the action. `Gorev` ties it to an open task (its priority and project
// come from the task); `GorevAc` opens a new task first (the only part that reaches the brain). It is not undone from the queue and so it is
// never applied by itself either (EylemServisi): "Kendin yap" promises an undo. `Bolum` is read and ignored (the plan's sections are gone).
public class PlanEkleTuru(BeyinIstemcisi beyin, ILogger<PlanEkleTuru> gunluk) : IEylemTuru
{
    public const string Anahtar = "plan-ekle";

    public const int EnCokTahminDk = 720;

    private const int EnUzunBaslik = 200;

    private static readonly JsonSerializerOptions Secenekler = new(JsonSerializerDefaults.Web)
    {
        UnmappedMemberHandling = JsonUnmappedMemberHandling.Disallow,
    };

    public string Ad => Anahtar;

    public string GorunenAd => "Güne yapılacak ekle";

    public bool GeriAlinabilir => false;

    // The to-do is saved with the action's state; a task it opens first is not.
    public bool YenidenDenenir(JsonElement yuk) => Coz(yuk, out var y, out _).Basarili && y!.GorevAc is null;

    public Sonuc Dogrula(JsonElement yuk) => Coz(yuk, out _, out _);

    public async Task<JsonElement> UygulaAsync(JsonElement yuk, EylemBaglami baglam, CancellationToken ct)
    {
        var sonuc = Coz(yuk, out var y, out var gun);
        if (!sonuc.Basarili)
            throw new InvalidOperationException(sonuc.Mesaj);

        // A new task first (titled like the item), then the to-do linked to it.
        var gorev = y!.Gorev?.Trim();
        var gorevAcildi = false;
        if (y.GorevAc is { } ac)
        {
            var gorevYaniti = await BeyinYazma.GorevEkle(new GorevEkleGirdi(y.Metin, ac.Proje, ac.Alan, null, null, null), beyin, gunluk, ct);
            if (!gorevYaniti.Basarili)
            {
                gunluk.LogWarning("Opening a task for a to-do did not succeed ({Tur}): {Baslik} {Ayrinti}", gorevYaniti.Tur, gorevYaniti.Baslik, gorevYaniti.Ayrinti);
                throw new InvalidOperationException($"Beyin görevi açmadı ({gorevYaniti.Tur}).");
            }

            gorev = ((GorevEklendiDto)gorevYaniti.Veri!).Kimlik;
            gorevAcildi = true;
        }

        // A task the API may not show looks like one that does not exist; its priority and project start the to-do's.
        AcikGorevDto? bagli = null;
        if (gorev is not null)
        {
            var liste = await BeyinOkuma.AcikGorevlerAl(beyin, gunluk, ct);
            bagli = liste.Basarili ? liste.Veri!.FirstOrDefault(g => g.Kimlik == gorev) : null;
            if (bagli is null && (!liste.Basarili || !gorevAcildi))
            {
                gunluk.LogWarning("The task of a to-do could not be found ({Durum}): {Gorev}", liste.Durum, gorev);
                throw new InvalidOperationException(gorevAcildi
                    ? $"Görev açıldı ({gorev}) ama yapılacak yazılmadı."
                    : "Bağlanacak görev bulunamadı ya da açık değil.");
            }
        }

        var db = baglam.Db;
        var sira = (await db.Yapilacaklar.Where(x => x.Gun == gun).MaxAsync(x => (int?)x.Sira, ct) ?? -1) + 1;
        var yapilacak = new Yapilacak
        {
            Baslik = y.Metin.Trim(),
            Gun = gun,
            TahminDk = y.TahminDk,
            TahminKimden = y.TahminDk is null ? null : TahminKimden.Kisi,
            GorevKimligi = gorev,
            Proje = bagli?.Proje ?? bagli?.Alan,
            Oncelik = OncelikYardimcisi.Beyinden(bagli?.Oncelik),
            Sira = sira,
            CreatedAt = baglam.Simdi,
            UpdatedAt = baglam.Simdi,
        };
        db.Yapilacaklar.Add(yapilacak);
        return JsonSerializer.SerializeToElement(
            new { tarih = $"{gun:yyyy-MM-dd}", madde = yapilacak.Id.ToString(), gorev }, JsonSerializerOptions.Web);
    }

    public Task GeriAlAsync(JsonElement geriAlmaBilgisi, EylemBaglami baglam, CancellationToken ct) =>
        throw new NotSupportedException("Güne eklenen yapılacak buradan geri alınamaz.");

    private static Sonuc Coz(JsonElement yuk, out PlanEkleYuku? y, out DateOnly gun)
    {
        gun = default;
        try
        {
            y = yuk.Deserialize<PlanEkleYuku>(Secenekler);
        }
        catch (JsonException e)
        {
            y = null;
            return Sonuc.Gecersiz("yuk", $"Yük plan maddesi biçimine uymuyor ({e.Path}).");
        }

        if (y is null || y.Gun is null || y.Metin is null)
            return Sonuc.Gecersiz("yuk", "Yük gun ve metin içermeli.");
        if (y.TahminDk is < 1 or > EnCokTahminDk)
            return Sonuc.Gecersiz("tahminDk", $"Tahmin 1 ile {EnCokTahminDk} dakika arasında olmalı.");

        // The checks of a to-do: a title that is a line, a day that is a date.
        if (EylemDogrulama.Sonuca(BeyinYazma.TarihDenetle(y.Gun, out gun)) is { } tarihHatasi)
            return tarihHatasi;
        if (EylemDogrulama.Sonuca(BeyinYazma.MetinDenetle(y.Metin, "metin", EnUzunBaslik, out _)) is { } metinHatasi)
            return metinHatasi;

        if (y.Gorev is not null && y.GorevAc is not null)
            return Sonuc.Gecersiz("gorev", "Görev ya da yeni görev, ikisi birden değil.");
        if (y.Gorev is not null && !BeyinYazma.GorevKimligiGecerli(y.Gorev.Trim()))
            return Sonuc.Gecersiz("gorev", "Görev kimliği küçük harf, rakam ve tire olmalı.");
        if (y.GorevAc is { } ac
            && EylemDogrulama.Sonuca(BeyinYazma.GorevEkleKomutu(new GorevEkleGirdi(y.Metin, ac.Proje, ac.Alan, null, null, null), out _)) is { } acHatasi)
            return acHatasi;

        return Sonuc.Tamam;
    }
}
