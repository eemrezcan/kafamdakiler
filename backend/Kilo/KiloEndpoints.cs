using Kafamdakiler.Aliskanliklar;
using Kafamdakiler.Data;
using Kafamdakiler.Olcum;
using Microsoft.EntityFrameworkCore;

namespace Kafamdakiler.Kilo;

// The weight API (K-0048).
public static class KiloEndpoints
{
    public static void MapKiloEndpoints(this IEndpointRouteBuilder app)
    {
        var oku = app.MapGroup("/api/kilo").WithTags("Kilo").RequireAuthorization(KiloPolicies.Oku);
        var yaz = app.MapGroup("/api/kilo").WithTags("Kilo").RequireAuthorization(KiloPolicies.Yaz);

        // Newest first; without dates, everything.
        oku.MapGet("/", async (AppDbContext db, CancellationToken ct, DateOnly? baslangic = null, DateOnly? bitis = null) =>
            Results.Ok(await KiloIslemleri.ListeAsync(db, baslangic, bitis, null, ct)));

        oku.MapGet("/{id:guid}", async (Guid id, AppDbContext db, CancellationToken ct) =>
            await db.KiloOlcumleri.FindAsync([id], ct) is { } o ? Results.Ok(KiloIslemleri.DtoYap(o)) : Results.NotFound());

        yaz.MapPost("/", async (KiloYazDto dto, AppDbContext db, TimeProvider saat, CancellationToken ct) =>
        {
            var y = await KiloIslemleri.YazAsync(db, dto, saat.GetUtcNow(), ct);
            if (!y.Sonuc.Basarili)
                return AliskanlikEndpoints.Yanit(y.Sonuc);

            var k = KiloIslemleri.DtoYap(y.Olcum!);
            var govde = new KiloYazildiDto(k.Id, k.Gun, k.Kg, k.Olusturulma, y.UzerineYazildi, y.OncekiKg, y.SapanOnceki);
            return y.Yeni ? Results.Created($"/api/kilo/{k.Id}", govde) : Results.Ok(govde);
        });

        yaz.MapPut("/{id:guid}", async (Guid id, KiloYazDto dto, AppDbContext db, TimeProvider saat, CancellationToken ct) =>
        {
            var o = await db.KiloOlcumleri.FindAsync([id], ct);
            if (o is null)
                return Results.NotFound();

            var sonuc = await KiloIslemleri.GuncelleAsync(db, o, dto.Gun ?? o.Gun, dto.Kg, saat.GetUtcNow(), ct);
            return sonuc.Basarili ? Results.Ok(KiloIslemleri.DtoYap(o)) : AliskanlikEndpoints.Yanit(sonuc);
        });

        yaz.MapDelete("/{id:guid}", async (Guid id, AppDbContext db, CancellationToken ct) =>
            await db.KiloOlcumleri.Where(o => o.Id == id).ExecuteDeleteAsync(ct) > 0 ? Results.NoContent() : Results.NotFound());

        // The optional target weight, drawn on the chart. A PUT without `kg` takes it away.
        oku.MapGet("/hedef", async (AppDbContext db, CancellationToken ct) =>
            Results.Ok(new { kg = await KiloIslemleri.HedefAsync(db, ct) }));

        yaz.MapPut("/hedef", async (KiloHedefDto dto, AppDbContext db, CancellationToken ct) =>
        {
            var sonuc = await KiloIslemleri.HedefYazAsync(db, dto.Kg, ct);
            return sonuc.Basarili ? Results.Ok(new { kg = await KiloIslemleri.HedefAsync(db, ct) }) : AliskanlikEndpoints.Yanit(sonuc);
        });

        // The last four weeks' averages and their difference.
        oku.MapGet("/egilim", async (AppDbContext db, TimeProvider saat, CancellationToken ct) =>
            Results.Ok(await KiloIslemleri.EgilimAsync(db, KiloIslemleri.Bugun(saat.GetUtcNow()), ct)));

        // Chart: `aralik` 1a (default), 3a, 6a or 1y.
        oku.MapGet("/grafik", async (AppDbContext db, TimeProvider saat, CancellationToken ct, string? aralik = null) =>
            Aralik.Coz(aralik, KiloIslemleri.Bugun(saat.GetUtcNow())) is { } donem
                ? Results.Ok(await KiloIslemleri.GrafikAsync(db, donem, ct))
                : AliskanlikEndpoints.Sorun("aralik", Aralik.Hata));
    }
}
