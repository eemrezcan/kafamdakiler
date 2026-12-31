using Kafamdakiler.Aliskanliklar;
using Kafamdakiler.Data;
using Kafamdakiler.Olcum;
using Microsoft.EntityFrameworkCore;
using Npgsql;

namespace Kafamdakiler.Kilo;

// The read and write rules of the weight. The /api endpoints, the Razor pages and the weekly summary call these.
public static class KiloIslemleri
{
    public static DateOnly Bugun(DateTimeOffset simdi) => Beyin.GunSiniri.Bugun(simdi);

    public static KiloDto DtoYap(KiloOlcumu o) => new(o.Id, o.Gun, Sade(o.Kg), o.CreatedAt);

    private static decimal Sade(decimal deger) => AliskanlikIslemleri.Sade(deger);

    private static bool Cakisti(DbUpdateException e) => e.InnerException is PostgresException { SqlState: PostgresErrorCodes.UniqueViolation };

    private static Sonuc Kontrol(DateOnly gun, decimal? kg, DateTimeOffset simdi)
    {
        if (gun > Bugun(simdi))
            return Sonuc.Gecersiz("gun", "Gelecek bir güne ölçüm yazılamaz.");
        if (kg is not ({ } deger and >= KiloYazDto.EnAzKg and <= KiloYazDto.EnCokKg))
            return Sonuc.Gecersiz("kg", "Kilo 20 ile 400 arasında olmalı.");
        if (!Ondalik.EnCokIkiHane(deger))
            return Sonuc.Gecersiz("kg", "Kilo en çok iki ondalıklı olabilir.");

        return Sonuc.Tamam;
    }

    public record Yazma(Sonuc Sonuc, KiloOlcumu? Olcum = null, bool Yeni = false, bool UzerineYazildi = false, decimal? OncekiKg = null,
        decimal? SapanOnceki = null);

    // The measurement a new number of `gun` is compared with: the latest of an earlier day, or what the day already holds.
    public static async Task<decimal?> SapanOncekiAsync(AppDbContext db, DateOnly gun, decimal kg, CancellationToken ct)
    {
        var onceki = await db.KiloOlcumleri.AsNoTracking().Where(o => o.Gun <= gun)
            .OrderBy(o => o.Gun == gun).ThenByDescending(o => o.Gun).Select(o => (decimal?)o.Kg).FirstOrDefaultAsync(ct);
        return onceki is { } o && KiloHesap.Sapiyor(o, kg) ? Sade(o) : null;
    }

    public static async Task<decimal?> HedefAsync(AppDbContext db, CancellationToken ct) =>
        await db.KiloAyarlari.AsNoTracking().Select(a => a.HedefKg).FirstOrDefaultAsync(ct) is { } h ? Sade(h) : null;

    public static async Task<Sonuc> HedefYazAsync(AppDbContext db, decimal? kg, CancellationToken ct)
    {
        if (kg is { } deger && (deger is < KiloYazDto.EnAzKg or > KiloYazDto.EnCokKg || !Ondalik.EnCokIkiHane(deger)))
            return Sonuc.Gecersiz("kg", "Hedef 20 ile 400 arasında, en çok iki ondalıklı olmalı.");

        var ayar = await db.KiloAyarlari.FirstOrDefaultAsync(ct);
        if (ayar is null)
            db.KiloAyarlari.Add(ayar = new KiloAyari());
        ayar.HedefKg = kg;
        try
        {
            await db.SaveChangesAsync(ct);
        }
        catch (DbUpdateException e) when (Cakisti(e))
        {
            db.ChangeTracker.Clear();
            return await HedefYazAsync(db, kg, ct);
        }

        return Sonuc.Tamam;
    }

    // One measurement a day: a second one replaces the number and says which was there.
    public static async Task<Yazma> YazAsync(AppDbContext db, KiloYazDto dto, DateTimeOffset simdi, CancellationToken ct)
    {
        // The same client id twice (an offline retry) returns the existing record.
        if (dto.Id is { } istenen && await db.KiloOlcumleri.FirstOrDefaultAsync(o => o.Id == istenen, ct) is { } mevcut)
            return new Yazma(Sonuc.Tamam, mevcut);

        var gun = dto.Gun ?? Bugun(simdi);
        if (Kontrol(gun, dto.Kg, simdi) is { Basarili: false } sonuc)
            return new Yazma(sonuc);

        var sapan = await SapanOncekiAsync(db, gun, dto.Kg!.Value, ct);
        var olcum = await db.KiloOlcumleri.FirstOrDefaultAsync(o => o.Gun == gun, ct);
        var yeni = olcum is null;
        var onceki = olcum?.Kg;
        if (olcum is null)
        {
            olcum = new KiloOlcumu { Gun = gun };
            if (dto.Id is { } yeniId)
                olcum.Id = yeniId;
            db.KiloOlcumleri.Add(olcum);
        }

        olcum.Kg = dto.Kg!.Value;
        try
        {
            await db.SaveChangesAsync(ct);
        }
        catch (DbUpdateException e) when (Cakisti(e))
        {
            db.ChangeTracker.Clear();
            return await YazAsync(db, dto, simdi, ct);
        }

        return new Yazma(Sonuc.Tamam, olcum, yeni, !yeni, onceki is { } o ? Sade(o) : null, sapan);
    }

    public static async Task<Sonuc> GuncelleAsync(AppDbContext db, KiloOlcumu olcum, DateOnly gun, decimal? kg, DateTimeOffset simdi, CancellationToken ct)
    {
        const string Dolu = "O günde başka bir ölçüm var; onu düzenle ya da sil.";
        if (Kontrol(gun, kg, simdi) is { Basarili: false } sonuc)
            return sonuc;
        if (await db.KiloOlcumleri.AnyAsync(o => o.Gun == gun && o.Id != olcum.Id, ct))
            return Sonuc.Catisma(Dolu);

        olcum.Gun = gun;
        olcum.Kg = kg!.Value;
        try
        {
            await db.SaveChangesAsync(ct);
        }
        catch (DbUpdateException e) when (Cakisti(e))
        {
            return Sonuc.Catisma(Dolu);
        }

        return Sonuc.Tamam;
    }

    // Newest first.
    public static async Task<List<KiloDto>> ListeAsync(AppDbContext db, DateOnly? baslangic, DateOnly? bitis, int? adet, CancellationToken ct)
    {
        IQueryable<KiloOlcumu> sorgu = db.KiloOlcumleri.AsNoTracking()
            .Where(o => (baslangic == null || o.Gun >= baslangic) && (bitis == null || o.Gun <= bitis))
            .OrderByDescending(o => o.Gun);
        if (adet is { } n)
            sorgu = sorgu.Take(n);
        return (await sorgu.ToListAsync(ct)).Select(DtoYap).ToList();
    }

    private static async Task<List<(DateOnly, decimal)>> OlcumlerAsync(AppDbContext db, DateOnly ilk, DateOnly son, CancellationToken ct) =>
        (await db.KiloOlcumleri.AsNoTracking().Where(o => o.Gun >= ilk && o.Gun <= son).OrderBy(o => o.Gun)
            .Select(o => new { o.Gun, o.Kg }).ToListAsync(ct))
        .Select(o => (o.Gun, Sade(o.Kg))).ToList();

    public static async Task<KiloEgilimDto> EgilimAsync(AppDbContext db, DateOnly bugun, CancellationToken ct) =>
        // Six days more than the four weeks: the seven-day average of their first day counts them.
        KiloHesap.Egilim(await OlcumlerAsync(db, bugun.AddDays(-7 * KiloHesap.EgilimHaftasi - 6), bugun, ct), bugun);

    public static async Task<KiloGrafikDto> GrafikAsync(AppDbContext db, Aralik aralik, CancellationToken ct) =>
        KiloHesap.Grafik(await OlcumlerAsync(db, aralik.Ilk.AddDays(-6), aralik.Son, ct), aralik, await HedefAsync(db, ct));
}
