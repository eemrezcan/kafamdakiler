using Kafamdakiler.Ayarlar;
using Kafamdakiler.Beyin;
using Kafamdakiler.Data;
using Kafamdakiler.Hatirlaticilar;
using Kafamdakiler.Yapilacaklar;
using Microsoft.EntityFrameworkCore;

namespace Kafamdakiler.Takvim;

// One item of the timeline. `Tur`: etkinlik, hatirlatici or plan (a to-do of the app). Timed items have Baslangic and Saat (HH:mm, Istanbul); an event also
// has Bitis, BitisSaati, SureDk and Yer; a plan item has Durum, Bolum and TahminDk. `Kimlik` is what the item links to
// (the event's id here, the reminder's id, the to-do's `m:<guid>`).
public record ZamanCizelgesiOgesi(
    string Tur, string Kimlik, string Baslik, bool TumGun, DateTimeOffset? Baslangic, string? Saat, DateTimeOffset? Bitis, string? BitisSaati,
    int? SureDk, string? Yer, string? Durum, string? Bolum, int? TahminDk);

// "Bugün sığmıyor", counting the events too: the plan's open estimates plus the minutes of the day's timed events are more than a day holds.
public record ZamanCizelgesiKapasitesi(int PlanDk, int EtkinlikDk, int ToplamDk, int KapasiteDk, int AsimDk);

// `Google`: kapali, bagliDegil, bagli or yenidenBaglan. `Plan` is always "tamam" now: the to-dos are the app's own and are always read (the field stays for the old body).
public record ZamanCizelgesiDto(
    DateOnly Gun, string Google, string Plan, List<ZamanCizelgesiOgesi> Saatli, List<ZamanCizelgesiOgesi> Saatsiz,
    ZamanCizelgesiKapasitesi? Kapasite, DateTimeOffset? SonEsitleme);

public static class TakvimSorgulari
{
    // The events of the brain's day `gun` (05:00 to 05:00): timed ones that start in it, and the all-day ones that cover its date.
    // All-day ones first, then by the clock.
    public static IQueryable<TakvimEtkinligi> GununEtkinlikleri(this IQueryable<TakvimEtkinligi> kaynak, DateOnly gun)
    {
        var (bas, son) = TakvimZamani.GunAraligi(gun);
        return kaynak
            .Where(e => (e.TumGun && e.BaslangicGunu <= gun && e.BitisGunu > gun) || (!e.TumGun && e.Baslangic >= bas && e.Baslangic < son))
            .OrderByDescending(e => e.TumGun).ThenBy(e => e.Baslangic).ThenBy(e => e.Baslik).ThenBy(e => e.Id);
    }
}

// The one timeline of a day (K2.3c): what has a time, in the order of the clock, and what has none, apart. All of it comes from
// the database and the brain; nothing here calls Google.
public class ZamanCizelgesiServisi(
    AppDbContext db, GunAyari gunAyari, TakvimAyari ayar)
{
    public async Task<ZamanCizelgesiDto> GetirAsync(DateOnly gun, CancellationToken ct)
    {
        var (bas, son) = TakvimZamani.GunAraligi(gun);

        var etkinlikler = await db.TakvimEtkinlikleri.AsNoTracking().GununEtkinlikleri(gun).ToListAsync(ct);
        var hatirlaticilar = await db.Hatirlaticilar.AsNoTracking()
            .Where(h => h.Durum == HatirlaticiDurumu.Acik && (h.ErteleAn ?? h.SonrakiAn) >= bas && (h.ErteleAn ?? h.SonrakiAn) < son)
            .OrderBy(h => h.ErteleAn ?? h.SonrakiAn).ThenBy(h => h.Id).ToListAsync(ct);

        // The to-dos: the unhoured ones come first among the unhoured, then the all-day events, then the reminders without an hour.
        var (saatli, saatsiz, planAcikDk) = await PlanAlAsync(gun, ct);

        var etkinlikDk = 0;
        foreach (var e in etkinlikler)
        {
            if (e.TumGun)
            {
                saatsiz.Add(new ZamanCizelgesiOgesi("etkinlik", e.Id.ToString(), e.Baslik, true, null, null, null, null, null, e.Yer, null, null, null));
                continue;
            }

            var sure = Math.Max(0, (int)Math.Round((e.Bitis - e.Baslangic).TotalMinutes));
            etkinlikDk += sure;
            saatli.Add(new ZamanCizelgesiOgesi(
                "etkinlik", e.Id.ToString(), e.Baslik, false, e.Baslangic, TakvimZamani.SaatMetni(e.Baslangic), e.Bitis, TakvimZamani.SaatMetni(e.Bitis),
                sure, e.Yer, null, null, null));
        }

        foreach (var h in hatirlaticilar)
        {
            var an = h.EtkinAn;
            // A snooze is an hour of its own, whatever the reminder's rule says.
            var saatliMi = h.Saat is not null || h.ErteleAn is not null;
            var oge = new ZamanCizelgesiOgesi(
                "hatirlatici", h.Id.ToString(), h.Baslik, false, saatliMi ? an : null, saatliMi ? TakvimZamani.SaatMetni(an) : null, null, null, null, null, null, null, null);
            (saatliMi ? saatli : saatsiz).Add(oge);
        }

        // By the clock; at the same moment an event comes before a reminder, then by title.
        saatli = saatli.OrderBy(o => o.Baslangic).ThenBy(o => o.Tur == "etkinlik" ? 0 : 1).ThenBy(o => o.Baslik, StringComparer.Ordinal).ThenBy(o => o.Kimlik, StringComparer.Ordinal).ToList();

        var toplam = planAcikDk + etkinlikDk;
        var kapasiteDk = await GunKapasitesi.DkAsync(db, gunAyari, gun, ct);
        var kapasite = toplam > kapasiteDk ? new ZamanCizelgesiKapasitesi(planAcikDk, etkinlikDk, toplam, kapasiteDk, toplam - kapasiteDk) : null;

        return new ZamanCizelgesiDto(gun, await GoogleDurumuAsync(ct), "tamam", saatli, saatsiz, kapasite,
            await db.TakvimEsitlemeleri.AsNoTracking().MaxAsync(e => e.SonEsitleme, ct));
    }

    // The day's to-dos (the app's own rows, K-0040/m05). One with an hour is a block from that hour for its estimate (an hour with no estimate
    // is a point); one without an hour is an unhoured item. Only open ones count towards the day's weight, one without an estimate as zero.
    private async Task<(List<ZamanCizelgesiOgesi> Saatli, List<ZamanCizelgesiOgesi> Saatsiz, int AcikDk)> PlanAlAsync(DateOnly gun, CancellationToken ct)
    {
        var yapilacaklar = await db.Yapilacaklar.AsNoTracking().Where(y => y.Gun == gun).OrderBy(y => y.Sira).ThenBy(y => y.CreatedAt).ToListAsync(ct);
        var saatli = new List<ZamanCizelgesiOgesi>();
        var saatsiz = new List<ZamanCizelgesiOgesi>();
        foreach (var y in yapilacaklar)
        {
            var durum = y.Durum == YapilacakDurumu.Yapildi ? "yapildi" : "acik";
            if (y.Saat is { } saat)
            {
                var bas = HatirlaticiHesap.An(gun, saat);
                var bit = y.TahminDk is { } dk ? bas.AddMinutes(dk) : (DateTimeOffset?)null;
                saatli.Add(new ZamanCizelgesiOgesi(
                    "plan", $"m:{y.Id}", y.Baslik, false, bas, TakvimZamani.SaatMetni(bas), bit, bit is null ? null : TakvimZamani.SaatMetni(bit.Value), y.TahminDk, null, durum, null, y.TahminDk));
            }
            else
            {
                saatsiz.Add(new ZamanCizelgesiOgesi("plan", $"m:{y.Id}", y.Baslik, false, null, null, null, null, null, null, durum, null, y.TahminDk));
            }
        }

        return (saatli, saatsiz, yapilacaklar.Where(y => y.Durum == YapilacakDurumu.Acik).Sum(y => y.TahminDk ?? 0));
    }

    // kapali, bagliDegil, bagli or yenidenBaglan. The day view shows the same word.
    public async Task<string> GoogleDurumuAsync(CancellationToken ct)
    {
        if (!ayar.Acik)
            return "kapali";

        var baglanti = await db.GoogleBaglantilari.AsNoTracking().FirstOrDefaultAsync(ct);
        return baglanti is null ? "bagliDegil" : baglanti.Durum == GoogleBaglantiDurumu.Bagli ? "bagli" : "yenidenBaglan";
    }
}
