using Kafamdakiler.Ayarlar;
using Kafamdakiler.Beyin;
using Kafamdakiler.Data;
using Kafamdakiler.Eylemler;
using Kafamdakiler.Hatirlaticilar;
using Kafamdakiler.Takvim;
using Kafamdakiler.Yapilacaklar;
using Microsoft.EntityFrameworkCore;

namespace Kafamdakiler.Brifing;

// Either the input of a briefing or the reason it could not be read.
public record GirdiSonucu(BrifingGirdisi? Girdi, string? Mesaj = null);

// Reads what the briefing is made from: the day's to-dos and the leftovers, the reminders and the approval queue, all from the database. Everything is worked out here (counts, days, the capacity excess), so Claude never has to.
// With the brain not set up on this machine its parts are simply empty. With the brain set up but unreadable the whole read fails:
// a briefing that says nothing about the plan because the plan could not be read would look like an empty day.
public class BrifingGirdiOkuyucu(AppDbContext db, GunAyari gunAyari)
{
    // Only the briefing's own day: a reminder of tomorrow or later read as "today" in the morning (2026-11-11 feedback).
    public const int HatirlaticiGunSayisi = 0;

    // The most things one list holds; the rest is left out of the input.
    public const int EnCokMadde = 15;
    public const int EnCokHatirlatici = 15;
    public const int EnCokOnay = 5;
    public const int EnCokTakvim = 15;

    // How far back "kalan" looks: the last week, as the day view's leftovers do.
    public const int GunguvenligiGeriGun = GunGorunumuServisi.KalanGeriGun;

    private static BrifingMaddesi Madde(Yapilacak y) => new($"m:{y.Id}", y.Baslik, null, y.TahminDk, y.Proje);

    public async Task<GirdiSonucu> OkuAsync(DateOnly gun, CancellationToken ct)
    {
        List<BrifingMaddesi> plan, kalan;
        BrifingKapasitesi? kapasite;

        // The day's to-dos and what the days before left open (the app's own rows, K-0040/m05): no brain is read.
        var bugunkuler = await db.Yapilacaklar.AsNoTracking().Where(y => y.Gun == gun).OrderBy(y => y.Sira).ThenBy(y => y.CreatedAt).ToListAsync(ct);
        var toplam = bugunkuler.Count;
        var yapildi = bugunkuler.Count(y => y.Durum == YapilacakDurumu.Yapildi);
        var acikBugun = bugunkuler.Where(y => y.Durum == YapilacakDurumu.Acik).ToList();
        plan = acikBugun.Take(EnCokMadde).Select(Madde).ToList();
        var kapasiteDk = await GunKapasitesi.DkAsync(db, gunAyari, gun, ct);
        var acikTahmin = acikBugun.Sum(y => y.TahminDk ?? 0);
        kapasite = acikTahmin > kapasiteDk ? new BrifingKapasitesi(acikTahmin, kapasiteDk, acikTahmin - kapasiteDk) : null;

        var ilk = gun.AddDays(-GunguvenligiGeriGun);
        var birakilan = await SahibinBiraktiklariAsync(ct);
        kalan = (await db.Yapilacaklar.AsNoTracking().Where(y => y.Durum == YapilacakDurumu.Acik && y.Gun < gun && y.Gun >= ilk)
                .OrderBy(y => y.Gun).ThenBy(y => y.Sira).ToListAsync(ct))
            .Where(y => !birakilan.Contains(y.Id.ToString())).Take(EnCokMadde).Select(Madde).ToList();

        return new GirdiSonucu(new BrifingGirdisi(
            gun, toplam, yapildi, plan, kalan, await HatirlaticilariAlAsync(gun, ct), await BekleyenSayisiAsync(ct),
            await OnaylariAlAsync(ct), kapasite, await TakvimiAlAsync(gun, ct)));
    }

    // What the Sahip let go of ("Bırak"): the day view does not show it any more, so the briefing must not count it. The briefing is the Sahip's.
    private async Task<HashSet<string>> SahibinBiraktiklariAsync(CancellationToken ct) =>
        (await (from b in db.BirakilanMaddeler
                join ur in db.UserRoles on b.KullaniciId equals ur.UserId
                join r in db.Roles on ur.RoleId equals r.Id
                where r.Name == SeedData.OwnerRole
                select b.MaddeId).ToListAsync(ct)).ToHashSet();

    // The briefing's day's events from the synced calendar (K2.3c): all-day ones first, then by the clock. With Google not connected
    // the table is empty and so is this. The id is the event's own, which the card links to.
    private async Task<List<BrifingTakvimi>> TakvimiAlAsync(DateOnly gun, CancellationToken ct)
    {
        var satirlar = await db.TakvimEtkinlikleri.AsNoTracking().GununEtkinlikleri(gun).Take(EnCokTakvim).ToListAsync(ct);
        return satirlar.Select(e => new BrifingTakvimi(
            e.Id.ToString(), e.Baslik,
            e.TumGun ? "Tüm gün" : $"{TakvimZamani.SaatMetni(e.Baslangic)}–{TakvimZamani.SaatMetni(e.Bitis)}")).ToList();
    }

    // Open reminders that fire from the start of the briefing's day to the end of the third day after it (the days turn at 05:00).
    // A snoozed reminder counts by the moment it was snoozed to.
    private async Task<List<BrifingHatirlaticisi>> HatirlaticilariAlAsync(DateOnly gun, CancellationToken ct)
    {
        var donus = new TimeOnly(GunSiniri.DonusSaati, 0);
        var bas = HatirlaticiHesap.An(gun, donus);
        var son = HatirlaticiHesap.An(gun.AddDays(HatirlaticiGunSayisi + 1), donus);
        var satirlar = await db.Hatirlaticilar.AsNoTracking()
            .Where(h => h.Durum == HatirlaticiDurumu.Acik && (h.ErteleAn ?? h.SonrakiAn) >= bas && (h.ErteleAn ?? h.SonrakiAn) < son)
            .OrderBy(h => h.ErteleAn ?? h.SonrakiAn).ThenBy(h => h.Id)
            .Take(EnCokHatirlatici).ToListAsync(ct);

        return satirlar.Select(h =>
        {
            var an = h.EtkinAn;
            var hGun = GunSiniri.Bugun(an);
            return new BrifingHatirlaticisi(h.Id.ToString(), h.Baslik, hGun, $"{HatirlaticiHesap.IstanbulSaati(an):HH:mm}", hGun.DayNumber - gun.DayNumber);
        }).ToList();
    }

    private async Task<int> BekleyenSayisiAsync(CancellationToken ct) =>
        await db.Eylemler.CountAsync(e => e.Durum == EylemDurumu.Bekliyor, ct);

    // "The most important": the ones that have waited longest. They are the ones a person is least likely to remember.
    private async Task<List<BrifingOnayi>> OnaylariAlAsync(CancellationToken ct)
    {
        var satirlar = await db.Eylemler.AsNoTracking().Where(e => e.Durum == EylemDurumu.Bekliyor)
            .OrderBy(e => e.CreatedAt).ThenBy(e => e.Id).Take(EnCokOnay)
            .Select(e => new { e.Id, e.Tur, e.Ozet }).ToListAsync(ct);
        return satirlar.Select(e => new BrifingOnayi(e.Id.ToString(), e.Tur, e.Ozet)).ToList();
    }
}
