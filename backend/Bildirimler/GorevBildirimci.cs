using Kafamdakiler.Beyin;
using Kafamdakiler.Data;
using Kafamdakiler.Hatirlaticilar;
using Microsoft.EntityFrameworkCore;

namespace Kafamdakiler.Bildirimler;

// A task of the brain that is due, as the line sees it.
public record BildirimGorevi(string Yol, string Kimlik, string Baslik, string? Proje, string? Oncelik, DateOnly? Bitis);

public record GorevTuruOzeti(bool Okundu, int Aday = 0, int Hatirlatilan = 0);

// One round of the brain-task side of the line, run at a few hours of the day. Due tasks already reach the morning briefing, so
// only a high-priority one (`oncelik: yuksek`) is a candidate for a notification in the middle of the day, and at most one a day.
// The task is only reminded (K-0045/m04), and a tap opens Bugün, where due tasks are listed with "Yaptım".
//
// Not a candidate yet: a task whose `tetik` (a free sentence such as "when the calendar page is done") has come true. The brain keeps
// no field that says so, and deciding it from the words would take Claude; so today only the priority picks.
public class GorevBildirimci(
    BeyinIstemcisi beyin, AppDbContext db, BildirimServisi bildirimler, TimeProvider saat, ILogger<GorevBildirimci> log)
{
    public static bool Aday(BildirimGorevi g) => g.Oncelik == "yuksek";

    public static string Anahtar(BildirimGorevi g, DateOnly gun) => $"gorev:{g.Yol}:{gun:yyyy-MM-dd}";

    public async Task<GorevTuruOzeti> TurAsync(CancellationToken ct)
    {
        if (!bildirimler.PushAcik || !beyin.Bagli)
            return new GorevTuruOzeti(false);

        var gorevler = await GorevleriOkuAsync(ct);
        if (gorevler is null)
            return new GorevTuruOzeti(false);

        var adaylar = gorevler.Where(Aday).ToList();
        if (adaylar.Count == 0)
            return new GorevTuruOzeti(true);

        var bugun = HatirlaticiHesap.IstanbulGunu(saat.GetUtcNow());
        var okuyanlar = await bildirimler.AlicilarAsync([BeyinPolicies.Oku], ct);

        var hatirlatilan = 0;
        foreach (var g in adaylar)
        {
            var anahtar = Anahtar(g, bugun);
            // At most one a day per task and person: when everyone who would be told has been, there is nothing to do.
            var bugunSoylenen = await db.Bildirimler.Where(b => b.Anahtar == anahtar).Select(b => b.KullaniciId).ToListAsync(ct);
            if (okuyanlar.All(bugunSoylenen.Contains))
                continue;

            var metin = g.Proje is null ? "Görevin vakti geldi" : $"Görevin vakti geldi · {g.Proje}";
            foreach (var kullanici in okuyanlar)
            {
                if (await bildirimler.BirKezOlusturVeGonderAsync(kullanici, Kisalt(g.Baslik), metin, "gorev",
                        "/", g.Proje, anahtar, ct))
                    hatirlatilan++;
            }
        }

        return new GorevTuruOzeti(true, adaylar.Count, hatirlatilan);
    }

    // `gorev liste --tarihi-gelen`: open tasks whose date has come. Hidden tasks and the closed folders are left out by the brain
    // and again here. Null when the brain did not answer (the round is tried again later).
    private async Task<List<BildirimGorevi>?> GorevleriOkuAsync(CancellationToken ct)
    {
        var yanit = await beyin.CalistirAsync(["gorev", "liste", "--tarihi-gelen"], ct);
        if (!yanit.Basarili)
        {
            log.LogWarning("Reading the due tasks did not succeed ({Durum}, {Kod}): {Mesaj}", yanit.Durum, yanit.HataKodu, yanit.Mesaj);
            return null;
        }

        try
        {
            return BeyinOkuma.GorevDizisi(yanit.Veri!.Value).Where(BeyinOkuma.Gorunur).Where(BeyinOkuma.AcikYol)
                .Select(g => new BildirimGorevi(
                    BeyinOkuma.Gerekli(g, "yol"), BeyinOkuma.Gerekli(g, "kimlik"), BeyinOkuma.Gerekli(g, "baslik"),
                    BeyinOkuma.Metin(g, "proje"), BeyinOkuma.Metin(g, "oncelik"), BeyinOkuma.Tarih(g, "bitis")))
                .ToList();
        }
        catch (InvalidDataException e)
        {
            log.LogWarning("The due task list was not in the known shape: {Mesaj}", e.Message);
            return null;
        }
    }

    private static string Kisalt(string metin, int enUzun = 200) => metin.Length <= enUzun ? metin : metin[..(enUzun - 1)] + "…";
}
