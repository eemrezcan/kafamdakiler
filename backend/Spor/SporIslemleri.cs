using Kafamdakiler.Aliskanliklar;
using Kafamdakiler.Data;
using Microsoft.EntityFrameworkCore;
using Npgsql;

namespace Kafamdakiler.Spor;

// The read and write rules of exercises. The /api endpoints and the Razor pages both call these, so a rule lives in one place.
public static class SporIslemleri
{
    // The starting list, added only when the person asks for it.
    public static readonly IReadOnlyList<(string Ad, KasGrubu KasGrubu)> Ornekler =
    [
        ("Bench press", KasGrubu.Gogus),
        ("Incline dumbbell press", KasGrubu.Gogus),
        ("Squat", KasGrubu.Bacak),
        ("Leg press", KasGrubu.Bacak),
        ("Deadlift", KasGrubu.Sirt),
        ("Barfiks", KasGrubu.Sirt),
        ("Plank", KasGrubu.Karin),
        ("Barbell row", KasGrubu.Sirt),
        ("Lat pulldown", KasGrubu.Sirt),
        ("Omuz press", KasGrubu.Omuz),
        ("Yana açış", KasGrubu.Omuz),
        ("Biceps curl", KasGrubu.Biceps),
        ("Triceps pushdown", KasGrubu.Triceps),
        ("Hip thrust", KasGrubu.Kalca),
        ("Mekik", KasGrubu.Karin),
    ];

    // A second request that raced the first one (the same client id, the same name): the unique index refused it.
    internal static bool Cakisti(DbUpdateException e) => e.InnerException is PostgresException { SqlState: PostgresErrorCodes.UniqueViolation };

    public static HareketDto DtoYap(Hareket h) => new(
        h.Id, h.Ad, h.KasGrubu, h.Tur, h.TekDambil, AliskanlikIslemleri.Sade(h.ArtisAdimi), h.Not, h.Arsivlendi, h.CreatedAt);

    // `arsiv` null: both.
    public static async Task<List<HareketDto>> HareketlerAsync(AppDbContext db, bool? arsiv, CancellationToken ct)
    {
        var liste = await db.Hareketler.AsNoTracking().Where(h => arsiv == null || h.Arsivlendi == arsiv).ToListAsync(ct);

        // By muscle group in the order of the enum, then by name as Turkish reads it (not as the server's collation does).
        var turkce = StringComparer.Create(System.Globalization.CultureInfo.GetCultureInfo("tr-TR"), ignoreCase: true);
        return liste.OrderBy(h => h.KasGrubu).ThenBy(h => h.Ad, turkce).Select(DtoYap).ToList();
    }

    // `Mevcut` is the exercise that already holds the name, when the write was refused for that.
    public static async Task<(Sonuc Sonuc, Hareket? Hareket, Guid? Mevcut, bool Yeni)> HareketEkleAsync(
        AppDbContext db, HareketYazDto dto, CancellationToken ct)
    {
        // The same client id twice (an offline retry) returns the existing record.
        if (dto.Id is { } istenen && await db.Hareketler.FirstOrDefaultAsync(h => h.Id == istenen, ct) is { } varOlan)
            return (Sonuc.Tamam, varOlan, null, false);

        var hareket = new Hareket();
        if (dto.Id is { } yeniId)
            hareket.Id = yeniId;
        var (sonuc, mevcut) = await HareketUygulaAsync(db, hareket, dto, ct);
        if (!sonuc.Basarili)
            return (sonuc, null, mevcut, false);

        db.Hareketler.Add(hareket);
        try
        {
            await db.SaveChangesAsync(ct);
        }
        catch (DbUpdateException e) when (Cakisti(e))
        {
            db.ChangeTracker.Clear();
            return await HareketEkleAsync(db, dto, ct);
        }

        return (Sonuc.Tamam, hareket, null, true);
    }

    public static async Task<(Sonuc Sonuc, Guid? Mevcut)> HareketGuncelleAsync(AppDbContext db, Hareket hareket, HareketYazDto dto, CancellationToken ct)
    {
        var (sonuc, mevcut) = await HareketUygulaAsync(db, hareket, dto, ct);
        if (!sonuc.Basarili)
            return (sonuc, mevcut);

        try
        {
            await db.SaveChangesAsync(ct);
        }
        catch (DbUpdateException e) when (Cakisti(e))
        {
            return (Sonuc.Catisma("Bu adda bir hareket zaten var."), null);
        }

        return (Sonuc.Tamam, null);
    }

    private static async Task<(Sonuc Sonuc, Guid? Mevcut)> HareketUygulaAsync(AppDbContext db, Hareket hareket, HareketYazDto dto, CancellationToken ct)
    {
        var ad = string.Join(' ', (dto.Ad ?? "").Split((char[]?)null, StringSplitOptions.RemoveEmptyEntries));
        if (ad.Length == 0)
            return (Sonuc.Gecersiz("ad", "Ad zorunlu."), null);
        if (ad.Length > 100)
            return (Sonuc.Gecersiz("ad", "Ad en çok 100 karakter olabilir."), null);
        if (dto.KasGrubu is not { } kas || !Enum.IsDefined(kas))
            return (Sonuc.Gecersiz("kasGrubu", "Kas grubu seç."), null);

        if (!Enum.IsDefined(dto.Tur))
            return (Sonuc.Gecersiz("tur", "Tür seç."), null);
        if (dto.ArtisAdimi is < 0.5m or > 20 || !Olcum.Ondalik.EnCokIkiHane(dto.ArtisAdimi))
            return (Sonuc.Gecersiz("artisAdimi", "Artış adımı 0,5 ile 20 arasında olmalı."), null);
        if (dto.Not is { Length: > 500 })
            return (Sonuc.Gecersiz("not", "Not en çok 500 karakter olabilir."), null);

        var anahtar = SporHesap.AdAnahtari(ad);
        var ayni = await db.Hareketler.AsNoTracking().FirstOrDefaultAsync(h => h.AdAnahtari == anahtar && h.Id != hareket.Id, ct);
        if (ayni is not null)
        {
            return (Sonuc.Catisma(ayni.Arsivlendi
                ? $"“{ayni.Ad}” adında arşivde bir hareket var; onu arşivden çıkar."
                : $"“{ayni.Ad}” adında bir hareket zaten var."), ayni.Id);
        }

        // The sets written so far are read by the type: reps, added weight or seconds.
        if (hareket.Tur != dto.Tur
            && await db.AntrenmanHareketleri.AnyAsync(a => a.HareketId == hareket.Id && a.Setler.Count > 0, ct))
            return (Sonuc.Catisma("Seti olan hareketin türü değiştirilemez."), null);

        hareket.Ad = ad;
        hareket.AdAnahtari = anahtar;
        hareket.KasGrubu = kas;
        hareket.Tur = dto.Tur;
        hareket.TekDambil = dto.TekDambil;
        hareket.ArtisAdimi = dto.ArtisAdimi;
        hareket.Not = string.IsNullOrWhiteSpace(dto.Not) ? null : dto.Not.Trim();
        hareket.Arsivlendi = dto.Arsivlendi;
        return (Sonuc.Tamam, null);
    }

    // An exercise a workout or a planned day names is kept: it can be archived instead.
    public static async Task<Sonuc> HareketSilAsync(AppDbContext db, Hareket hareket, CancellationToken ct)
    {
        if (await db.AntrenmanHareketleri.AnyAsync(a => a.HareketId == hareket.Id, ct))
            return Sonuc.Catisma("Antrenmanda kullanılan hareket silinmez; arşivleyebilirsin.");

        var gun = await db.AntrenmanGunleri.Where(g => g.Hareketler.Any(h => h.HareketId == hareket.Id))
            .OrderBy(g => g.Sira).Select(g => g.Ad).FirstOrDefaultAsync(ct);
        if (gun is not null)
            return Sonuc.Catisma($"Bu hareket “{gun}” gününde; önce günden çıkar ya da arşivle.");

        db.Hareketler.Remove(hareket);
        await db.SaveChangesAsync(ct);
        return Sonuc.Tamam;
    }

    // Adds the sample exercises whose names are not taken yet; returns how many were added.
    public static async Task<int> OrnekleriEkleAsync(AppDbContext db, CancellationToken ct)
    {
        var varOlan = (await db.Hareketler.Select(h => h.AdAnahtari).ToListAsync(ct)).ToHashSet();
        var eklenecek = Ornekler.Where(o => !varOlan.Contains(SporHesap.AdAnahtari(o.Ad)))
            .Select(o => new Hareket
            {
                Ad = o.Ad, AdAnahtari = SporHesap.AdAnahtari(o.Ad), KasGrubu = o.KasGrubu,
                Tur = o.Ad == "Plank" ? HareketTuru.Sure : o.Ad is "Barfiks" or "Mekik" ? HareketTuru.VucutAgirligi : HareketTuru.Agirlik,
                TekDambil = o.Ad is "Incline dumbbell press" or "Yana açış",
            })
            .ToList();
        db.Hareketler.AddRange(eklenecek);
        try
        {
            await db.SaveChangesAsync(ct);
        }
        catch (DbUpdateException e) when (Cakisti(e))
        {
            // The button was pressed twice at once.
            db.ChangeTracker.Clear();
            return await OrnekleriEkleAsync(db, ct);
        }

        return eklenecek.Count;
    }
}
