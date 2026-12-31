using Kafamdakiler.Bildirimler;
using Kafamdakiler.Data;
using Microsoft.EntityFrameworkCore;

namespace Kafamdakiler.Ozet;

// "The week is over" on the phone (K-0049): once per week, from Sunday 21:00, to the Sahip. Nothing when it is turned off, when the
// summary was already opened or when the week has nothing recorded. Run by the notification timer.
public class HaftalikOzetBildirimci(AppDbContext db, HaftalikOzetGorunumu gorunum, BildirimServisi bildirimler)
{
    public const string KaynakTuru = "ozet";
    public const string Rota = "/ozet";

    public static string Anahtar(DateOnly pazartesi) => $"ozet:{HaftalikOzetOlusturucu.Kimlik(pazartesi)}";

    // How many were sent.
    public async Task<int> TurAsync(CancellationToken ct)
    {
        if (!bildirimler.PushAcik || await gorunum.BekleyenHaftaAsync(ct) is not { } hafta
            || !(await HaftalikOzetTercihi.OkuAsync(db, ct)).Bildirim)
            return 0;

        var anahtar = Anahtar(hafta);
        var soylenen = await db.Bildirimler.Where(b => b.Anahtar == anahtar).Select(b => b.KullaniciId).ToListAsync(ct);
        var bekleyen = (await bildirimler.SahipAlicilarAsync(ct)).Except(soylenen).ToList();
        if (bekleyen.Count == 0 || await gorunum.GetirAsync(hafta, null, ct) is not { Bos: false } ozet)
            return 0;

        var giden = 0;
        foreach (var kullanici in bekleyen)
        {
            if (await bildirimler.BirKezOlusturVeGonderAsync(
                    kullanici, "Hafta bitti", "Haftalık özetin hazır.", KaynakTuru, Rota, ozet.Hafta, anahtar, ct))
                giden++;
        }

        return giden;
    }
}
