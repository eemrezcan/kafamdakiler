using Kafamdakiler.Data;
using Kafamdakiler.Olcum;
using Microsoft.EntityFrameworkCore;

namespace Kafamdakiler.Spor;

// What the screens and the API read: one workout, the history, the state of the day and the charts.
public static class SporRaporu
{
    // A workout with "geçen sefer" and the suggestion per exercise.
    public static async Task<AntrenmanDto?> AntrenmanAsync(AppDbContext db, Guid id, CancellationToken ct)
    {
        var a = await db.Antrenmanlar.AsNoTracking()
            .Include(a => a.Hareketler).ThenInclude(h => h.Hareket)
            .Include(a => a.Hareketler).ThenInclude(h => h.Setler)
            .AsSplitQuery()
            .FirstOrDefaultAsync(a => a.Id == id, ct);
        if (a is null)
            return null;

        var sablon = a.Bitti || a.GunId is null
            ? null
            : await db.AntrenmanGunleri.AsNoTracking().Include(g => g.Hareketler).ThenInclude(h => h.Hareket)
                .FirstOrDefaultAsync(g => g.Id == a.GunId, ct);
        var gecmis = await AntrenmanIslemleri.GecmisAsync(db, a.Hareketler.Select(h => h.HareketId).ToList(), ct);
        return DtoYap(a, gecmis, sablon);
    }

    // The preview of a workout of a planned day, not saved: what an offline client keeps to start with.
    public static async Task<AntrenmanDto?> HazirlikAsync(AppDbContext db, TimeProvider time, Guid gunId, CancellationToken ct)
    {
        var sablon = await db.AntrenmanGunleri.AsNoTracking().Include(g => g.Hareketler).ThenInclude(h => h.Hareket)
            .FirstOrDefaultAsync(g => g.Id == gunId, ct);
        if (sablon is null)
            return null;

        var antrenman = new Antrenman
        {
            Gun = AntrenmanIslemleri.Bugun(time), GunId = sablon.Id, GunAdi = sablon.Ad,
            Baslangic = time.GetUtcNow(), CreatedAt = time.GetUtcNow(),
        };
        antrenman.Hareketler = await AntrenmanIslemleri.SablondanAsync(db, sablon, antrenman, ct);
        foreach (var h in antrenman.Hareketler)
            h.Hareket = sablon.Hareketler.First(g => g.HareketId == h.HareketId).Hareket;

        var gecmis = await AntrenmanIslemleri.GecmisAsync(db, antrenman.Hareketler.Select(h => h.HareketId).ToList(), ct);
        return DtoYap(antrenman, gecmis, sablon);
    }

    private static AntrenmanDto DtoYap(Antrenman a, List<SetKaydi> gecmis, AntrenmanGunu? sablon)
    {
        var once = AntrenmanAni.Of(a);
        var hareketler = a.Hareketler.OrderBy(h => h.Sira).Select(h =>
        {
            var hareket = h.Hareket!;
            var satirNo = AntrenmanIslemleri.SatirNo(a.Hareketler, h);
            var kaynak = SporHesap.Kaynak(gecmis, h.HareketId, a.GunId, once, satirNo);
            var gecen = kaynak.Count == 0
                ? null
                : new GecenSeferDto(
                    kaynak[0].Antrenman.Id, kaynak[0].Antrenman.Gun,
                    kaynak.Where(s => !s.Isinma).Select(s => new GecenSetDto(false, Sade(s.Kilo), s.Tekrar, s.Saniye)).ToList());

            // Offered only while there is a set it would change.
            Oneri? oneri = null;
            if (!a.Bitti && !h.Atlandi
                && SporHesap.OneriBul(gecmis, h.HareketId, a.GunId, hareket.Tur, hareket.ArtisAdimi, h.TekrarAlt, h.TekrarUst, once, satirNo) is { } o
                && h.Setler.Any(s => !s.Isinma && s.OnayAni is null && s.Kilo != o.Kilo))
                oneri = o with { Kilo = Sade(o.Kilo)!.Value };

            return new AntrenmanHareketiDto(
                h.Id, h.HareketId, hareket.Ad, hareket.KasGrubu, hareket.Tur, hareket.TekDambil, Sade(hareket.ArtisAdimi)!.Value,
                hareket.Not, h.Sira, h.HedefSet, h.TekrarAlt, h.TekrarUst, h.Atlandi,
                gecen is { Setler.Count: > 0 } ? gecen : null, oneri,
                AntrenmanIslemleri.Sirali(h.Setler)
                    .Select(s => new SetDto(s.Id, s.Sira, s.Isinma, Sade(s.Kilo), s.Tekrar, s.Saniye, s.OnayAni is not null, s.OnayAni))
                    .ToList());
        }).ToList();

        var sayilan = a.Hareketler
            .SelectMany(h => h.Setler.Where(s => !s.Isinma && s.OnayAni is not null).Select(s => (s.Kilo, s.Tekrar, h.Hareket!.TekDambil)))
            .ToList();
        return new AntrenmanDto(
            a.Id, a.Gun, a.GunId, a.GunAdi, a.Baslangic, a.Bitis, a.Bitti, a.Not, a.CreatedAt,
            sayilan.Count, Sade(SporHesap.Hacim(sayilan))!.Value,
            a.Hareketler.Where(h => !h.Atlandi).Sum(h => h.Setler.Count(s => s.OnayAni is null)),
            sablon is not null && AntrenmanIslemleri.YapiDegisti(a, sablon),
            hareketler);
    }

    // Without trailing zeros: 60, not 60.00.
    private static decimal? Sade(decimal? sayi) => sayi is { } x ? Aliskanliklar.AliskanlikIslemleri.Sade(x) : null;

    // Newest first. Counts and volume are of the confirmed working sets.
    public static async Task<List<AntrenmanOzetDto>> OzetlerAsync(
        AppDbContext db, DateOnly? baslangic, DateOnly? bitis, bool? bitti, int? adet, CancellationToken ct)
    {
        var sorgu = db.Antrenmanlar.AsNoTracking()
            .Where(a => (baslangic == null || a.Gun >= baslangic) && (bitis == null || a.Gun <= bitis) && (bitti == null || a.Bitti == bitti))
            .OrderByDescending(a => a.Gun).ThenByDescending(a => a.Baslangic ?? a.CreatedAt).ThenByDescending(a => a.CreatedAt)
            .AsQueryable();
        if (adet is > 0)
            sorgu = sorgu.Take(adet.Value);

        var liste = await sorgu
            .Include(a => a.Hareketler).ThenInclude(h => h.Hareket)
            .Include(a => a.Hareketler).ThenInclude(h => h.Setler)
            .AsSplitQuery()
            .ToListAsync(ct);
        return liste.Select(a =>
        {
            var setler = a.Hareketler
                .SelectMany(h => h.Setler.Where(s => !s.Isinma && s.OnayAni is not null)
                    .Select(s => (s.Kilo, s.Tekrar, h.Hareket!.TekDambil)))
                .ToList();
            return new AntrenmanOzetDto(
                a.Id, a.Gun, a.GunAdi, a.Baslangic, a.Bitis, a.Bitti, a.Hareketler.Count(h => !h.Atlandi),
                setler.Count, Sade(SporHesap.Hacim(setler))!.Value);
        }).ToList();
    }

    // The planned day whose turn it is: after the day of the last finished workout that had one.
    public static async Task<Guid?> SiradakiGunAsync(AppDbContext db, CancellationToken ct)
    {
        var gunler = await db.AntrenmanGunleri.AsNoTracking().OrderBy(g => g.Sira).ThenBy(g => g.CreatedAt)
            .Select(g => new { g.Id, g.Arsivlendi }).ToListAsync(ct);
        var son = await db.Antrenmanlar.AsNoTracking().Where(a => a.Bitti && a.GunId != null)
            .OrderByDescending(a => a.Gun).ThenByDescending(a => a.Baslangic ?? a.CreatedAt).ThenByDescending(a => a.CreatedAt)
            .Select(a => a.GunId).FirstOrDefaultAsync(ct);
        return SporHesap.SiradakiGun(gunler.Select(g => (g.Id, g.Arsivlendi)).ToList(), son);
    }

    public static async Task<SporDurumDto> DurumAsync(AppDbContext db, TimeProvider time, CancellationToken ct)
    {
        var bugun = AntrenmanIslemleri.Bugun(time);
        var pazartesi = Aralik.Pazartesi(bugun);
        var acik = (await OzetlerAsync(db, null, null, false, 1, ct)).FirstOrDefault();
        var son = (await OzetlerAsync(db, null, null, true, 1, ct)).FirstOrDefault();
        var buHafta = await db.Antrenmanlar.CountAsync(a => a.Bitti && a.Gun >= pazartesi && a.Gun <= bugun, ct);
        return new SporDurumDto(acik, await SiradakiGunAsync(db, ct), son, buHafta);
    }

    // What was done with one exercise, newest first.
    public static async Task<List<HareketGecmisiDto>> HareketGecmisiAsync(AppDbContext db, Guid hareketId, int adet, CancellationToken ct)
    {
        var gecmis = await AntrenmanIslemleri.GecmisAsync(db, [hareketId], ct);
        var secilen = gecmis.GroupBy(s => s.Antrenman).OrderByDescending(g => g.Key).Take(adet).ToList();
        var idler = secilen.Select(g => g.Key.Id).ToList();
        var adlar = await db.Antrenmanlar.AsNoTracking().Where(a => idler.Contains(a.Id)).ToDictionaryAsync(a => a.Id, a => a.GunAdi, ct);
        return secilen.Select(g => new HareketGecmisiDto(
            g.Key.Id, g.Key.Gun, adlar.GetValueOrDefault(g.Key.Id),
            g.OrderByDescending(s => s.Isinma).ThenBy(s => s.Sira)
                .Select(s => new GecenSetDto(s.Isinma, Sade(s.Kilo), s.Tekrar, s.Saniye)).ToList())).ToList();
    }

    // Confirmed working sets of finished workouts in the period: what every chart and the weekly summary count.
    public static async Task<List<GrafikSeti>> SetlerAsync(AppDbContext db, DateOnly ilk, DateOnly son, CancellationToken ct) =>
        await (
            from a in db.Antrenmanlar.AsNoTracking()
            where a.Bitti && a.Gun >= ilk && a.Gun <= son
            join h in db.AntrenmanHareketleri.AsNoTracking() on a.Id equals h.AntrenmanId
            join e in db.Hareketler.AsNoTracking() on h.HareketId equals e.Id
            join s in db.AntrenmanSetleri.AsNoTracking() on h.Id equals s.AntrenmanHareketiId
            where s.OnayAni != null && !s.Isinma
            select new GrafikSeti(a.Id, a.Gun, e.Id, e.KasGrubu, e.TekDambil, s.Kilo, s.Tekrar))
        .ToListAsync(ct);

    // With `hareketId` the numbers are of that exercise alone; without it they are of everything, with the muscle groups.
    public static async Task<SporGrafikDto> GrafikAsync(AppDbContext db, Aralik aralik, Guid? hareketId, CancellationToken ct)
    {
        var hepsi = await SetlerAsync(db, aralik.Ilk, aralik.Son, ct);
        var setler = hareketId is null ? hepsi : hepsi.Where(s => s.HareketId == hareketId).ToList();
        return new SporGrafikDto(
            aralik.Kod, aralik.Ilk, aralik.Son, aralik.Kod == "1y" ? "ay" : "hafta", hareketId,
            setler.Select(s => s.AntrenmanId).Distinct().Count(), setler.Count,
            Sade(SporHesap.Hacim(setler.Select(s => (s.Kilo, s.Tekrar, s.TekDambil))))!.Value,
            hareketId is null ? null : Sade(setler.Max(s => s.Kilo)),
            SporGrafigi.Dilimler(aralik, setler)
                .Select(d => d with { Hacim = Sade(d.Hacim)!.Value, EnAgir = hareketId is null ? null : Sade(d.EnAgir) })
                .ToList(),
            hareketId is null ? SporGrafigi.KasGruplari(aralik, hepsi) : []);
    }
}
