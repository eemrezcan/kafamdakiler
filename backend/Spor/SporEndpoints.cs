using Kafamdakiler.Aliskanliklar;
using Kafamdakiler.Data;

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

            await SporIslemleri.HareketSilAsync(db, h, ct);
            return Results.NoContent();
        });
    }

    // A name taken by another exercise says which one, so an offline client can use that one instead.
    private static IResult HareketYaniti(Sonuc sonuc, Guid? mevcut) => mevcut is { } id
        ? Results.Problem(title: "Çakışma", detail: sonuc.Mesaj, statusCode: StatusCodes.Status409Conflict,
            extensions: new Dictionary<string, object?> { ["mevcutId"] = id })
        : AliskanlikEndpoints.Yanit(sonuc);
}
