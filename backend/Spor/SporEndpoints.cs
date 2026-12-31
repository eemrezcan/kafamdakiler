using Kafamdakiler.Aliskanliklar;
using Kafamdakiler.Data;
using Kafamdakiler.Olcum;
using Microsoft.EntityFrameworkCore;

namespace Kafamdakiler.Spor;

// The workout API (K-0048). Ids may come from the client (K-0013): the same id posted again returns the existing record.
public static class SporEndpoints
{
    public static void MapSporEndpoints(this IEndpointRouteBuilder app)
    {
        var oku = app.MapGroup("/api/spor").WithTags("Spor").RequireAuthorization(SporPolicies.Oku);
        var yaz = app.MapGroup("/api/spor").WithTags("Spor").RequireAuthorization(SporPolicies.Yaz);

        // Exercises. `arsiv=true` lists the archived ones instead.
        oku.MapGet("/hareketler", async (AppDbContext db, CancellationToken ct, bool arsiv = false) =>
            Results.Ok(await SporIslemleri.HareketlerAsync(db, arsiv, ct)));

        oku.MapGet("/hareketler/{id:guid}", async (Guid id, AppDbContext db, CancellationToken ct) =>
            await db.Hareketler.FindAsync([id], ct) is { } h ? Results.Ok(SporIslemleri.DtoYap(h)) : Results.NotFound());

        yaz.MapPost("/hareketler", async (HareketYazDto dto, AppDbContext db, CancellationToken ct) =>
        {
            var (sonuc, hareket, mevcut, yeni) = await SporIslemleri.HareketEkleAsync(db, dto, ct);
            if (!sonuc.Basarili)
                return HareketYaniti(sonuc, mevcut);

            var kayit = SporIslemleri.DtoYap(hareket!);
            return yeni ? Results.Created($"/api/spor/hareketler/{kayit.Id}", kayit) : Results.Ok(kayit);
        });

        yaz.MapPost("/hareketler/ornekler", async (AppDbContext db, CancellationToken ct) =>
            Results.Ok(new { eklenen = await SporIslemleri.OrnekleriEkleAsync(db, ct) }));

        yaz.MapPut("/hareketler/{id:guid}", async (Guid id, HareketYazDto dto, AppDbContext db, CancellationToken ct) =>
        {
            var h = await db.Hareketler.FindAsync([id], ct);
            if (h is null)
                return Results.NotFound();

            var (sonuc, mevcut) = await SporIslemleri.HareketGuncelleAsync(db, h, dto, ct);
            return sonuc.Basarili ? Results.Ok(SporIslemleri.DtoYap(h)) : HareketYaniti(sonuc, mevcut);
        });

        yaz.MapDelete("/hareketler/{id:guid}", async (Guid id, AppDbContext db, CancellationToken ct) =>
        {
            var h = await db.Hareketler.FindAsync([id], ct);
            if (h is null)
                return Results.NotFound();

            var sonuc = await SporIslemleri.HareketSilAsync(db, h, ct);
            return sonuc.Basarili ? Results.NoContent() : AliskanlikEndpoints.Yanit(sonuc);
        });

        // What was done with the exercise, newest first.
        oku.MapGet("/hareketler/{id:guid}/gecmis", async (Guid id, AppDbContext db, CancellationToken ct, int adet = 20) =>
            await db.Hareketler.AnyAsync(h => h.Id == id, ct)
                ? Results.Ok(await SporRaporu.HareketGecmisiAsync(db, id, Math.Clamp(adet, 1, 200), ct))
                : Results.NotFound());

        GunUclari(oku, yaz);
        AntrenmanUclari(oku, yaz);

        // Chart: `aralik` 1a (default), 3a, 6a or 1y; `hareket` narrows it to one exercise.
        oku.MapGet("/grafik", async (AppDbContext db, TimeProvider time, CancellationToken ct, string? aralik = null, Guid? hareket = null) =>
        {
            if (Aralik.Coz(aralik, AntrenmanIslemleri.Bugun(time)) is not { } donem)
                return AliskanlikEndpoints.Sorun("aralik", Aralik.Hata);
            if (hareket is { } id && !await db.Hareketler.AnyAsync(h => h.Id == id, ct))
                return Results.NotFound();

            return Results.Ok(await SporRaporu.GrafikAsync(db, donem, hareket, ct));
        });

        // The open workout, whose turn it is, the last one and this week's count.
        oku.MapGet("/durum", async (AppDbContext db, TimeProvider time, CancellationToken ct) =>
            Results.Ok(await SporRaporu.DurumAsync(db, time, ct)));
    }

    // Planned days
    private static void GunUclari(RouteGroupBuilder oku, RouteGroupBuilder yaz)
    {
        oku.MapGet("/gunler", async (AppDbContext db, CancellationToken ct, bool arsiv = false) =>
            Results.Ok(await AntrenmanGunuIslemleri.GunlerAsync(db, arsiv, ct)));

        oku.MapGet("/gunler/{id:guid}", async (Guid id, AppDbContext db, CancellationToken ct) =>
            await AntrenmanGunuIslemleri.GunAsync(db, id, ct) is { } gun ? Results.Ok(gun) : Results.NotFound());

        oku.MapGet("/gunler/{id:guid}/hazirlik", async (Guid id, AppDbContext db, TimeProvider time, CancellationToken ct) =>
            await SporRaporu.HazirlikAsync(db, time, id, ct) is { } hazir ? Results.Ok(hazir) : Results.NotFound());

        yaz.MapPost("/gunler", async (GunYazDto dto, AppDbContext db, CancellationToken ct) =>
        {
            var (sonuc, id, yeni) = await AntrenmanGunuIslemleri.EkleAsync(db, dto, ct);
            if (!sonuc.Basarili)
                return AliskanlikEndpoints.Yanit(sonuc);

            var kayit = await AntrenmanGunuIslemleri.GunAsync(db, id, ct);
            return yeni ? Results.Created($"/api/spor/gunler/{id}", kayit) : Results.Ok(kayit);
        });

        yaz.MapPut("/gunler/sira", async (SporSiraDto dto, AppDbContext db, CancellationToken ct) =>
        {
            var sonuc = await AntrenmanGunuIslemleri.SiralaAsync(db, dto.Idler ?? [], ct);
            return sonuc.Basarili ? Results.NoContent() : AliskanlikEndpoints.Yanit(sonuc);
        });

        yaz.MapPut("/gunler/{id:guid}", async (Guid id, GunYazDto dto, AppDbContext db, CancellationToken ct) =>
        {
            var gun = await db.AntrenmanGunleri.Include(g => g.Hareketler).FirstOrDefaultAsync(g => g.Id == id, ct);
            if (gun is null)
                return Results.NotFound();

            var sonuc = await AntrenmanGunuIslemleri.GuncelleAsync(db, gun, dto, ct);
            return sonuc.Basarili ? Results.Ok(await AntrenmanGunuIslemleri.GunAsync(db, id, ct)) : AliskanlikEndpoints.Yanit(sonuc);
        });

        yaz.MapDelete("/gunler/{id:guid}", async (Guid id, AppDbContext db, CancellationToken ct) =>
        {
            var gun = await db.AntrenmanGunleri.FindAsync([id], ct);
            if (gun is null)
                return Results.NotFound();

            var sonuc = await AntrenmanGunuIslemleri.SilAsync(db, gun, ct);
            return sonuc.Basarili ? Results.NoContent() : AliskanlikEndpoints.Yanit(sonuc);
        });
    }

    // Workouts, their exercises and sets. Every change answers with the whole workout as it is now.
    private static void AntrenmanUclari(RouteGroupBuilder oku, RouteGroupBuilder yaz)
    {
        oku.MapGet("/antrenmanlar", async (
            AppDbContext db, CancellationToken ct, DateOnly? baslangic = null, DateOnly? bitis = null, int adet = 50) =>
            Results.Ok(await SporRaporu.OzetlerAsync(db, baslangic, bitis, null, Math.Clamp(adet, 1, 500), ct)));

        oku.MapGet("/antrenmanlar/{id:guid}", async (Guid id, AppDbContext db, CancellationToken ct) =>
            await SporRaporu.AntrenmanAsync(db, id, ct) is { } a ? Results.Ok(a) : Results.NotFound());

        yaz.MapPost("/antrenmanlar", async (AntrenmanBaslatDto dto, AppDbContext db, TimeProvider time, CancellationToken ct) =>
        {
            var (sonuc, id, acik, yeni) = await AntrenmanIslemleri.BaslatAsync(db, time, dto, ct);
            if (!sonuc.Basarili)
            {
                return acik is { } acikId
                    ? Results.Problem(title: "Çakışma", detail: sonuc.Mesaj, statusCode: StatusCodes.Status409Conflict,
                        extensions: new Dictionary<string, object?> { ["acikId"] = acikId })
                    : AliskanlikEndpoints.Yanit(sonuc);
            }

            var kayit = await SporRaporu.AntrenmanAsync(db, id, ct);
            return yeni ? Results.Created($"/api/spor/antrenmanlar/{id}", kayit) : Results.Ok(kayit);
        });

        yaz.MapPut("/antrenmanlar/{id:guid}", async (
            Guid id, AntrenmanGuncelleDto dto, AppDbContext db, TimeProvider time, CancellationToken ct) =>
            await AntrenmanIslemleri.BulAsync(db, id, ct) is { } a
                ? await YanitAsync(db, await AntrenmanIslemleri.GuncelleAsync(db, time, a, dto, ct), id, ct)
                : Results.NotFound());

        yaz.MapDelete("/antrenmanlar/{id:guid}", async (Guid id, AppDbContext db, CancellationToken ct) =>
        {
            var a = await db.Antrenmanlar.FindAsync([id], ct);
            if (a is null)
                return Results.NotFound();

            await AntrenmanIslemleri.SilAsync(db, a, ct);
            return Results.NoContent();
        });

        yaz.MapPost("/antrenmanlar/{id:guid}/bitir", async (
            Guid id, BitirDto dto, AppDbContext db, TimeProvider time, CancellationToken ct) =>
        {
            var a = await AntrenmanIslemleri.BulAsync(db, id, ct);
            if (a is null)
                return Results.NotFound();

            var (sonuc, kaydedildi, atilan, guncellendi) = await AntrenmanIslemleri.BitirAsync(db, time, a, dto, ct);
            if (!sonuc.Basarili)
                return AliskanlikEndpoints.Yanit(sonuc);

            return Results.Ok(new BitirSonucuDto(
                kaydedildi, atilan, guncellendi, kaydedildi ? await SporRaporu.AntrenmanAsync(db, id, ct) : null));
        });

        yaz.MapPost("/antrenmanlar/{id:guid}/gun-olarak-kaydet", async (
            Guid id, GunOlarakKaydetDto dto, AppDbContext db, CancellationToken ct) =>
        {
            var a = await AntrenmanIslemleri.BulAsync(db, id, ct);
            if (a is null)
                return Results.NotFound();

            var (sonuc, gunId) = await AntrenmanIslemleri.GunOlarakKaydetAsync(db, a, dto.Ad, ct);
            return sonuc.Basarili
                ? Results.Created($"/api/spor/gunler/{gunId}", await AntrenmanGunuIslemleri.GunAsync(db, gunId, ct))
                : AliskanlikEndpoints.Yanit(sonuc);
        });

        yaz.MapPost("/antrenmanlar/{id:guid}/hareketler", async (
            Guid id, AntrenmanHareketiYazDto dto, AppDbContext db, TimeProvider time, CancellationToken ct) =>
        {
            var a = await AntrenmanIslemleri.BulAsync(db, id, ct);
            if (a is null)
                return Results.NotFound();

            var (sonuc, _, yeni) = await AntrenmanIslemleri.HareketEkleAsync(db, time, a, dto, ct);
            return await YanitAsync(db, sonuc, id, ct, yeni);
        });

        yaz.MapPut("/antrenmanlar/{id:guid}/hareketler/sira", async (Guid id, SporSiraDto dto, AppDbContext db, CancellationToken ct) =>
            await AntrenmanIslemleri.BulAsync(db, id, ct) is { } a
                ? await YanitAsync(db, await AntrenmanIslemleri.HareketSiralaAsync(db, a, dto.Idler ?? [], ct), id, ct)
                : Results.NotFound());

        yaz.MapPut("/antrenmanlar/{id:guid}/hareketler/{satirId:guid}", async (
            Guid id, Guid satirId, AntrenmanHareketiGuncelleDto dto, AppDbContext db, TimeProvider time, CancellationToken ct) =>
        {
            var a = await AntrenmanIslemleri.BulAsync(db, id, ct);
            return a?.Hareketler.FirstOrDefault(h => h.Id == satirId) is { } satir
                ? await YanitAsync(db, await AntrenmanIslemleri.HareketGuncelleAsync(db, time, a, satir, dto, ct), id, ct)
                : Results.NotFound();
        });

        yaz.MapDelete("/antrenmanlar/{id:guid}/hareketler/{satirId:guid}", async (
            Guid id, Guid satirId, AppDbContext db, CancellationToken ct) =>
        {
            var satir = await db.AntrenmanHareketleri.FirstOrDefaultAsync(h => h.Id == satirId && h.AntrenmanId == id, ct);
            if (satir is null)
                return Results.NotFound();

            await AntrenmanIslemleri.HareketSilAsync(db, satir, ct);
            return Results.NoContent();
        });

        yaz.MapPut("/antrenmanlar/{id:guid}/hareketler/{satirId:guid}/kilo", async (
            Guid id, Guid satirId, KalanKiloDto dto, AppDbContext db, CancellationToken ct) =>
        {
            var a = await AntrenmanIslemleri.BulAsync(db, id, ct);
            return a?.Hareketler.FirstOrDefault(h => h.Id == satirId) is { } satir
                ? await YanitAsync(db, await AntrenmanIslemleri.KalanKiloAsync(db, satir, dto.Kilo!.Value, ct), id, ct)
                : Results.NotFound();
        });

        yaz.MapPost("/antrenmanlar/{id:guid}/hareketler/{satirId:guid}/setler", async (
            Guid id, Guid satirId, SetYazDto dto, AppDbContext db, TimeProvider time, CancellationToken ct) =>
        {
            var a = await AntrenmanIslemleri.BulAsync(db, id, ct);
            if (a?.Hareketler.FirstOrDefault(h => h.Id == satirId) is not { } satir)
                return Results.NotFound();

            var (sonuc, _, yeni) = await AntrenmanIslemleri.SetEkleAsync(db, time, a, satir, dto, ct);
            return await YanitAsync(db, sonuc, id, ct, yeni);
        });

        yaz.MapPut("/setler/{setId:guid}", async (Guid setId, SetYazDto dto, AppDbContext db, TimeProvider time, CancellationToken ct) =>
        {
            if (await SetinAntrenmaniAsync(db, setId, ct) is not { } id || await AntrenmanIslemleri.BulAsync(db, id, ct) is not { } a)
                return Results.NotFound();

            var satir = a.Hareketler.First(h => h.Setler.Any(s => s.Id == setId));
            var set = satir.Setler.First(s => s.Id == setId);
            return await YanitAsync(db, await AntrenmanIslemleri.SetGuncelleAsync(db, time, a, satir, set, dto, ct), id, ct);
        });

        yaz.MapDelete("/setler/{setId:guid}", async (Guid setId, AppDbContext db, CancellationToken ct) =>
        {
            var set = await db.AntrenmanSetleri.FindAsync([setId], ct);
            if (set is null)
                return Results.NotFound();

            await AntrenmanIslemleri.SetSilAsync(db, set, ct);
            return Results.NoContent();
        });
    }

    private static Task<Guid?> SetinAntrenmaniAsync(AppDbContext db, Guid setId, CancellationToken ct) => (
        from s in db.AntrenmanSetleri
        join h in db.AntrenmanHareketleri on s.AntrenmanHareketiId equals h.Id
        where s.Id == setId
        select (Guid?)h.AntrenmanId).FirstOrDefaultAsync(ct);

    // 201 for something new inside the workout, 200 otherwise; a refusal keeps its own status.
    private static async Task<IResult> YanitAsync(AppDbContext db, Sonuc sonuc, Guid id, CancellationToken ct, bool yeni = false)
    {
        if (!sonuc.Basarili)
            return AliskanlikEndpoints.Yanit(sonuc);

        var kayit = await SporRaporu.AntrenmanAsync(db, id, ct);
        return yeni ? Results.Created($"/api/spor/antrenmanlar/{id}", kayit) : Results.Ok(kayit);
    }

    // A name taken by another exercise says which one, so an offline client can use that one instead.
    private static IResult HareketYaniti(Sonuc sonuc, Guid? mevcut) => mevcut is { } id
        ? Results.Problem(title: "Çakışma", detail: sonuc.Mesaj, statusCode: StatusCodes.Status409Conflict,
            extensions: new Dictionary<string, object?> { ["mevcutId"] = id })
        : AliskanlikEndpoints.Yanit(sonuc);
}
