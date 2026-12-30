using Kafamdakiler.Ayarlar;
using Kafamdakiler.Beyin;
using Kafamdakiler.Brifing;
using Kafamdakiler.Data;
using Kafamdakiler.Hatirlaticilar;
using Kafamdakiler.Takvim;
using Microsoft.EntityFrameworkCore;

namespace Kafamdakiler.Yapilacaklar;

// How the pieces of a day become the one list of K-0024 (API sözleşmesi §1): the app's to-dos, brain tasks, reminders and calendar events
// as `YapilacakDto`. Pure helpers, so the rules are unit tested without a database or a brain.
public static class YapilacakYardimcisi
{
    // The row of a to-do of the app (K-0040/m05). The id is the Guid's text: `m:<guid>` names it in the list, `MaddeId` is the Guid alone.
    public static YapilacakDto Oge(Yapilacak y) => new(
        $"m:{y.Id}", YapilacakTuru.Plan, y.Baslik, y.Saat is { } saat ? $"{saat:HH:mm}" : null, null, false, y.TahminDk, y.GercekSureDk, y.Durum, y.Proje,
        null, null, null, null, y.Id.ToString(), y.GorevKimligi, null, null, null, y.Gun, y.TahminKimden?.ToString().ToLowerInvariant(), OncelikYardimcisi.Metin(y.Oncelik));

    // Whether a task's day has come on the list of `tarih`: it is due that day, or (on today) it is late.
    public static bool VaktiGeldi(DateOnly? bitis, DateOnly tarih, DateOnly bugunGunu) =>
        bitis is { } b && (b == tarih || (tarih == bugunGunu && b < tarih));

    // When a brain task gets a row of its own on the list of a day (K-0024), asked by the day view and by İşler so that the two cannot
    // disagree (K-0046/m05): its day has come, no to-do of that day stands for it, done or open, and no open to-do of today or a later day
    // has it (it is being handled).
    public static bool GorevSatiriOlur(DateOnly? bitis, DateOnly tarih, DateOnly bugunGunu, bool gununYapilacagiVar, bool ustlenildi) =>
        VaktiGeldi(bitis, tarih, bugunGunu) && !gununYapilacagiVar && !ustlenildi;

    // The row of a brain task that is due or late. `gecikmeGun` is null for a task due on the day itself.
    public static YapilacakDto GorevOgesi(AcikGorevDto g, int? gecikmeGun) => new(
        $"g:{g.Kimlik}", YapilacakTuru.Gorev, g.Baslik, null, null, false, null, null, YapilacakDurumu.Acik, g.Proje, null, gecikmeGun, null, null, null,
        g.Kimlik, null, null, null, g.Bitis ?? default, null, g.Oncelik is null ? null : OncelikYardimcisi.Metin(OncelikYardimcisi.Beyinden(g.Oncelik)));

    // The hour a reminder shows on a row: a snooze is an hour of its own, else the reminder's own hour; none when it has neither.
    public static string? HatirlaticiSaati(Hatirlatici h) =>
        h is { Durum: HatirlaticiDurumu.Acik, ErteleAn: { } erte } ? TakvimZamani.SaatMetni(erte)
        : h.Saat is { } saat ? $"{saat:HH:mm}"
        : null;

    public static HatirlaticiOzetDto Ozet(Hatirlatici h) => new(
        h.Id, h.Saat is { } saat ? $"{saat:HH:mm}" : null, h.Tekrar,
        HatirlaticiHesap.CokGunlu(h.Tekrar, h.Gunler) ? HatirlaticiIslemleri.GunListesi(h) : null,
        h.Acil, h.Israrli, h.OnceGun);

    // Whether `gun` is one of the days of the reminder's rule (not counting snoozes or progress).
    public static bool KuralGunu(Hatirlatici h, DateOnly gun)
    {
        if (gun < h.Gun)
            return false;

        return h.Tekrar switch
        {
            Tekrar.Yok => gun == h.Gun,
            Tekrar.Gunluk => true,
            Tekrar.Haftalik => HatirlaticiHesap.CokGunlu(h.Tekrar, h.Gunler)
                ? h.Gunler.HasFlag(HatirlaticiHesap.HaftaGunu(gun))
                : (gun.DayNumber - h.Gun.DayNumber) % 7 == 0,
            Tekrar.Aylik => HatirlaticiHesap.Olusum(Tekrar.Aylik, h.Gun, (gun.Year - h.Gun.Year) * 12 + gun.Month - h.Gun.Month) == gun,
            Tekrar.Yillik => HatirlaticiHesap.Olusum(Tekrar.Yillik, h.Gun, gun.Year - h.Gun.Year) == gun,
            _ => false,
        };
    }

    // The moments of a reminder in the brain's day `gun` (05:00 to 05:00), and whether each was done:
    // - open: its pending moment (a snooze included) when it falls in the day, and the later turns of a repeating rule that fall in it;
    // - done: the turns that were marked done (the weekly summary's events), and a closed one-off at its own moment.
    public static List<(DateTimeOffset An, bool Yapildi)> Anlar(
        Hatirlatici h, DateOnly gun, TimeOnly varsayilanSaat, ILookup<Guid, DateTimeOffset> yapilanlar)
    {
        var (bas, son) = TakvimZamani.GunAraligi(gun);
        bool Icinde(DateTimeOffset an) => an >= bas && an < son;

        var anlar = new List<(DateTimeOffset, bool)>();
        var yapilan = yapilanlar[h.Id].Where(Icinde).ToList();
        if (h.Durum == HatirlaticiDurumu.Acik)
        {
            if (Icinde(h.EtkinAn))
                anlar.Add((h.EtkinAn, false));

            if (h.Tekrar != Tekrar.Yok)
            {
                // 00:00-05:00 of the next calendar day still belongs to this brain day.
                foreach (var aday in new[] { gun, gun.AddDays(1) })
                {
                    if (!KuralGunu(h, aday))
                        continue;

                    var an = HatirlaticiHesap.An(aday, h.Saat ?? varsayilanSaat);
                    if (Icinde(an) && an > h.SonrakiAn)
                        anlar.Add((an, false));
                }
            }
        }

        anlar.AddRange(yapilan.Select(an => (an, true)));
        if (h.Durum == HatirlaticiDurumu.Tamam && h.Tekrar == Tekrar.Yok && yapilan.Count == 0 && Icinde(h.SonrakiAn))
            anlar.Add((h.SonrakiAn, true));

        return anlar;
    }

    // The one count of a day (the section heading and the summary sentence say the same number): what is still open, calendar events apart.
    public static int AcikSayisi(IEnumerable<YapilacakDto> ogeler) =>
        ogeler.Count(o => o.Durum == YapilacakDurumu.Acik && o.Tur != YapilacakTuru.Etkinlik);

    // The titles of the brain's projects, by id. Empty without a brain or when it cannot be read: a row then has no project name, nothing else.
    public static async Task<Dictionary<string, string>> ProjeAdlariAsync(BeyinIstemcisi beyin, ILogger log, IEnumerable<string?> projeler, CancellationToken ct)
    {
        if (!beyin.Bagli || projeler.All(p => p is null))
            return [];

        var yanit = await BeyinOkuma.ProjelerAl(beyin, log, ct);
        if (!yanit.Basarili)
            log.LogWarning("The project names could not be read ({Durum})", yanit.Durum);
        return yanit.Veri?.DistinctBy(p => p.Kimlik).ToDictionary(p => p.Kimlik, p => p.Baslik) ?? [];
    }

    public static YapilacakDto Adli(YapilacakDto o, IReadOnlyDictionary<string, string> adlar) =>
        o.Proje is not null && adlar.TryGetValue(o.Proje, out var ad) ? o with { ProjeAdi = ad } : o;

    // The day's weight (§1 `yuk`): open to-dos and tasks count with their estimate, an item without one counts as zero and is counted apart.
    public static GunYukuDto Yuk(IEnumerable<YapilacakDto> ogeler, int etkinlikDk, int kapasiteDk)
    {
        var acik = ogeler.Where(o => o is { Durum: YapilacakDurumu.Acik, Tur: YapilacakTuru.Plan or YapilacakTuru.Gorev }).ToList();
        var tahmin = acik.Sum(o => o.TahminDk ?? 0);
        var toplam = tahmin + etkinlikDk;
        return new GunYukuDto(tahmin, etkinlikDk, kapasiteDk, Math.Max(0, toplam - kapasiteDk), Math.Max(0, kapasiteDk - toplam), acik.Count(o => o.TahminDk is null));
    }
}

// The one view of a day (K-0024, §1): what the Bugün screen and the calendar's day show. Built on what exists: the app's to-dos (K-0040/m05),
// the brain's tasks that are due or late (BeyinOkuma), the database's reminders and synced events, the stored briefing. It writes nothing.
public class GunGorunumuServisi(
    AppDbContext db, BeyinIstemcisi beyin, GunAyari gunAyari, HatirlaticiAyari hatirlaticiAyari, ZamanCizelgesiServisi cizelge,
    BrifingHazirlayici brifing, TimeProvider saat, ILogger<GunGorunumuServisi> log)
{
    public const int OzetEnUzun = 300;

    // How far back "dünden kalanlar" looks: the open to-dos of the last week, so a day the app was not opened does not strand them.
    public const int KalanGeriGun = 7;

    public async Task<GunGorunumuDto> GetirAsync(DateOnly tarih, Guid? kullaniciId, CancellationToken ct)
    {
        var simdi = saat.GetUtcNow();
        var bugunGunu = GunSiniri.Bugun(simdi);
        var bugun = tarih == bugunGunu;
        var (bas, son) = TakvimZamani.GunAraligi(tarih);
        var kapasiteDk = await GunKapasitesi.DkAsync(db, gunAyari, tarih, ct);

        // The to-dos of the day, in the order they were added in.
        var yapilacaklar = await db.Yapilacaklar.AsNoTracking().Where(y => y.Gun == tarih).OrderBy(y => y.Sira).ThenBy(y => y.CreatedAt).ThenBy(y => y.Id).ToListAsync(ct);
        var ogeler = yapilacaklar.Select(YapilacakYardimcisi.Oge).ToList();

        // The brain's tasks: due on this day, and (for today) the ones that are late. A brain that is not set up gives none; one that is set up
        // but cannot be read says so, so a day is never shown without its tasks only because the read failed (the to-dos are still there).
        var gorevDurumu = "yok";
        if (beyin.Bagli)
        {
            var yanit = await BeyinOkuma.AcikGorevlerAl(beyin, log, ct);
            gorevDurumu = yanit.Basarili ? "tamam" : "okunamadi";
            if (!yanit.Basarili)
                log.LogWarning("The day view could not read the tasks ({Durum})", yanit.Durum);
            else
                await GorevSatirlariniEkleAsync(ogeler, yanit.Veri!, tarih, bugunGunu, ct);
        }

        // Calendar events (database): all-day first in the list, timed ones with their hours.
        var etkinlikler = await db.TakvimEtkinlikleri.AsNoTracking().GununEtkinlikleri(tarih).ToListAsync(ct);
        var etkinlikDk = 0;
        var etkinlikSatirlari = new List<YapilacakDto>();
        foreach (var e in etkinlikler)
        {
            var sure = e.TumGun ? (int?)null : Math.Max(0, (int)Math.Round((e.Bitis - e.Baslangic).TotalMinutes));
            etkinlikDk += sure ?? 0;
            etkinlikSatirlari.Add(new YapilacakDto(
                $"e:{e.Id}", YapilacakTuru.Etkinlik, e.Baslik, e.TumGun ? null : TakvimZamani.SaatMetni(e.Baslangic),
                e.TumGun ? null : TakvimZamani.SaatMetni(e.Bitis), e.TumGun, null, sure, YapilacakDurumu.Acik, null, null, null, null, null,
                null, null, null, e.Id, string.IsNullOrWhiteSpace(e.Yer) ? null : e.Yer, tarih));
        }

        // Reminders: the ones tied to an item of this list join it; the rest are rows of their own when one of their moments is in the day
        // (open overdue ones too, on today: the reminders tab is gone, so a late reminder must show here).
        var maddeIdleri = yapilacaklar.Select(y => y.Id.ToString()).ToList();
        var adaylar = await db.Hatirlaticilar.AsNoTracking()
            .Where(h => h.Durum != HatirlaticiDurumu.Arsiv
                && (h.Tekrar != Tekrar.Yok
                    || (h.SonrakiAn >= bas && h.SonrakiAn < son)
                    || (h.ErteleAn != null && h.ErteleAn >= bas && h.ErteleAn < son)
                    || (h.MaddeId != null && maddeIdleri.Contains(h.MaddeId))
                    || (h.Durum == HatirlaticiDurumu.Acik && (h.GorevKimligi != null || (bugun && (h.ErteleAn ?? h.SonrakiAn) < bas)))))
            .OrderBy(h => h.ErteleAn ?? h.SonrakiAn).ThenBy(h => h.Id).ToListAsync(ct);
        var yapilanlar = (await db.HatirlaticiOlaylari.AsNoTracking()
            .Where(o => o.Tur == HatirlaticiOlayTuru.Yapildi && o.HedefAn >= bas && o.HedefAn < son)
            .Select(o => new { o.HatirlaticiId, o.HedefAn }).ToListAsync(ct)).ToLookup(o => o.HatirlaticiId, o => o.HedefAn);

        var kullanilan = new HashSet<Guid>();
        for (var i = 0; i < ogeler.Count; i++)
        {
            var oge = ogeler[i];
            var h = adaylar
                .Where(a => !kullanilan.Contains(a.Id)
                    && ((oge.MaddeId is not null && a.MaddeId == oge.MaddeId)
                        || (oge.GorevKimligi is not null && a.GorevKimligi == oge.GorevKimligi)))
                // The one that matches the item itself first, then an open one before a closed one, then the earlier moment.
                .OrderBy(a => oge.MaddeId is not null && a.MaddeId == oge.MaddeId ? 0 : 1)
                .ThenBy(a => a.Durum == HatirlaticiDurumu.Acik ? 0 : 1).ThenBy(a => a.EtkinAn).FirstOrDefault();
            if (h is null)
                continue;

            kullanilan.Add(h.Id);
            // An item without an hour takes the reminder's.
            ogeler[i] = oge with { Saat = oge.Saat ?? YapilacakYardimcisi.HatirlaticiSaati(h), Hatirlatici = YapilacakYardimcisi.Ozet(h) };
        }

        foreach (var h in adaylar.Where(a => !kullanilan.Contains(a.Id)))
        {
            var anlar = YapilacakYardimcisi.Anlar(h, tarih, hatirlaticiAyari.VarsayilanSaat, yapilanlar);
            var gecikmeGun = (int?)null;
            if (bugun && anlar.Count == 0 && h.Durum == HatirlaticiDurumu.Acik && h.EtkinAn < bas)
            {
                anlar.Add((h.EtkinAn, false));
                gecikmeGun = Math.Max(1, tarih.DayNumber - GunSiniri.Bugun(h.EtkinAn).DayNumber);
            }

            // One row per reminder and day: the open moment is the one that matters.
            if (anlar.Count == 0)
                continue;

            var (an, yapildi) = anlar.OrderBy(a => a.Yapildi).ThenBy(a => a.An).First();
            // A late one shows how late it is, not its old hour.
            var saatli = (h.Saat is not null || h.ErteleAn is not null) && gecikmeGun is null;
            ogeler.Add(new YapilacakDto(
                $"h:{h.Id}", YapilacakTuru.Hatirlatici, h.Baslik, saatli ? TakvimZamani.SaatMetni(an) : null, null, false, null, null,
                yapildi ? YapilacakDurumu.Yapildi : YapilacakDurumu.Acik, null, null, gecikmeGun, null, YapilacakYardimcisi.Ozet(h),
                h.MaddeId, h.GorevKimligi, h.Id, null, null, GunSiniri.Bugun(an)));
        }

        ogeler.AddRange(etkinlikSatirlari);

        // Order: what has an hour by the clock (an event before a reminder at the same minute), then what has none: late items first (the
        // later, the earlier in the list), all-day events, the to-dos by priority and then the order they were put in, and the reminders without an hour last.
        var sirali = ogeler
            .Select((o, i) => (Oge: o, Sira: i))
            .OrderBy(x => SiraGrubu(x.Oge))
            .ThenBy(x => SiraGrubu(x.Oge) == 0 ? x.Oge.Saat : "", StringComparer.Ordinal)
            .ThenBy(x => x.Oge.Tur == YapilacakTuru.Etkinlik ? 0 : 1)
            .ThenByDescending(x => x.Oge.GecikmeGun ?? 0)
            // The ones without an hour: a higher priority first, then the order they were put in.
            .ThenBy(x => SiraGrubu(x.Oge) == 3 ? OncelikYardimcisi.Sira(x.Oge.Oncelik) : 0)
            .ThenBy(x => x.Sira)
            .Select(x => x.Oge).ToList();

        var yuk = YapilacakYardimcisi.Yuk(sirali, etkinlikDk, kapasiteDk);
        var dundenKalanlar = bugun ? await DundenKalanlarAsync(tarih, kullaniciId, ct) : [];

        var adlar = await YapilacakYardimcisi.ProjeAdlariAsync(beyin, log, sirali.Select(o => o.Proje).Concat(dundenKalanlar.Select(d => d.Proje)), ct);
        sirali = sirali.Select(o => YapilacakYardimcisi.Adli(o, adlar)).ToList();
        dundenKalanlar = dundenKalanlar.Select(d => d.Proje is not null && adlar.TryGetValue(d.Proje, out var ad) ? d with { ProjeAdi = ad } : d).ToList();

        return new GunGorunumuDto(
            tarih, bugun, false, bugun ? await OzetAsync(tarih, sirali, yuk, ct) : null, yuk, dundenKalanlar, sirali,
            new GunKaynaklariDto(gorevDurumu, await cizelge.GoogleDurumuAsync(ct), await db.TakvimEsitlemeleri.AsNoTracking().MaxAsync(e => e.SonEsitleme, ct)));
    }

    // The brain's tasks of the day (GorevSatiriOlur). A task that already has an item on the list shows its lateness on that item.
    private async Task GorevSatirlariniEkleAsync(
        List<YapilacakDto> ogeler, List<AcikGorevDto> gorevler, DateOnly tarih, DateOnly bugunGunu, CancellationToken ct)
    {
        var adaylar = gorevler.Where(g => YapilacakYardimcisi.VaktiGeldi(g.Bitis, tarih, bugunGunu)).ToList();
        if (adaylar.Count == 0)
            return;

        var kimlikler = adaylar.Select(g => g.Kimlik).ToList();
        var ustlenilen = (await db.Yapilacaklar.AsNoTracking()
            .Where(y => y.Durum == YapilacakDurumu.Acik && y.Gun >= bugunGunu && y.GorevKimligi != null && kimlikler.Contains(y.GorevKimligi))
            .Select(y => y.GorevKimligi!).ToListAsync(ct)).ToHashSet(StringComparer.Ordinal);

        foreach (var g in adaylar)
        {
            var gecikme = g.Bitis!.Value < tarih ? tarih.DayNumber - g.Bitis.Value.DayNumber : (int?)null;
            var mevcut = ogeler.FindIndex(o => o.GorevKimligi == g.Kimlik);
            if (mevcut >= 0)
                ogeler[mevcut] = ogeler[mevcut] with { GecikmeGun = gecikme };
            else if (YapilacakYardimcisi.GorevSatiriOlur(g.Bitis, tarih, bugunGunu, gununYapilacagiVar: false, ustlenilen.Contains(g.Kimlik)))
                ogeler.Add(YapilacakYardimcisi.GorevOgesi(g, gecikme));
        }
    }

    private static int SiraGrubu(YapilacakDto o) =>
        o.Saat is not null && !o.TumGun ? 0
        : o.GecikmeGun is not null ? 1
        : o.TumGun ? 2
        : o.Tur == YapilacakTuru.Hatirlatici ? 4
        : 3;

    // What the days before left open (the last week), without what the person dropped (BirakilanMadde: a drop is for good, the to-do's id is
    // unique). A to-do that was carried over has moved to a later day, so it is not here any more.
    private async Task<List<DundenKalanDto>> DundenKalanlarAsync(DateOnly bugun, Guid? kullaniciId, CancellationToken ct)
    {
        var birakilan = kullaniciId is { } id
            ? (await db.BirakilanMaddeler.AsNoTracking().Where(b => b.KullaniciId == id).Select(b => b.MaddeId).ToListAsync(ct)).ToHashSet()
            : [];
        var ilk = bugun.AddDays(-KalanGeriGun);
        var kalanlar = await db.Yapilacaklar.AsNoTracking()
            .Where(y => y.Durum == YapilacakDurumu.Acik && y.Gun < bugun && y.Gun >= ilk)
            .OrderBy(y => y.Gun).ThenBy(y => y.Sira).ThenBy(y => y.CreatedAt).ToListAsync(ct);

        return kalanlar.Where(y => !birakilan.Contains(y.Id.ToString()))
            .Select(y => new DundenKalanDto(y.Id.ToString(), y.Baslik, y.TahminDk, y.Proje, y.Gun)).ToList();
    }

    // Today's one or two sentences: the first card of the stored briefing, else a line from the numbers. Null when there is nothing to say.
    // A briefing is never made here (that may call Claude): only a stored one is read.
    private async Task<string?> OzetAsync(DateOnly tarih, List<YapilacakDto> ogeler, GunYukuDto yuk, CancellationToken ct)
    {
        var kayit = await brifing.GetirAsync(tarih, ct);
        if (kayit is not null && BrifingHazirlayici.KartlariOku(kayit).FirstOrDefault() is { } kart && !string.IsNullOrWhiteSpace(kart.Metin))
            return kart.Metin.Length <= OzetEnUzun ? kart.Metin : kart.Metin[..OzetEnUzun].TrimEnd();

        var acik = YapilacakYardimcisi.AcikSayisi(ogeler);
        if (acik == 0)
            return null;

        var cumle = $"Bugün {acik} açık iş var" + (yuk.AcikTahminDk > 0 ? $", tahmini {BeyinGorunum.Dakika(yuk.AcikTahminDk)}." : ".");
        return yuk.AsimDk > 0 ? $"{cumle} Gün {BeyinGorunum.Dakika(yuk.AsimDk)} taşıyor." : cumle;
    }
}
