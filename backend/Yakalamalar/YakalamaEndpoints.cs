using Kafamdakiler.Aliskanliklar;
using Kafamdakiler.Data;
using Kafamdakiler.Dosyalar;
using Kafamdakiler.Eylemler;
using Microsoft.EntityFrameworkCore;
using static Kafamdakiler.Aliskanliklar.AliskanlikEndpoints;
using static Kafamdakiler.Yakalamalar.YakalamaIslemleri;

namespace Kafamdakiler.Yakalamalar;

public static class YakalamaEndpoints
{
    public static void MapYakalamaEndpoints(this IEndpointRouteBuilder app)
    {
        var oku = app.MapGroup("/api/yakalamalar").WithTags("Yakalamalar")
            .RequireAuthorization(YakalamaPolicies.Oku);
        var yaz = app.MapGroup("/api/yakalamalar").WithTags("Yakalamalar")
            .RequireAuthorization(YakalamaPolicies.Yaz);

        oku.MapGet("/", async (AppDbContext db, CancellationToken ct, string? durum = null) =>
        {
            // The query takes the same camelCase text as the JSON ("beyneGitti"); enum binding would only take "BeyneGitti".
            YakalamaDurumu? filtre = null;
            if (!string.IsNullOrEmpty(durum))
            {
                if (!Enum.TryParse<YakalamaDurumu>(durum, ignoreCase: true, out var d) || !Enum.IsDefined(d))
                    return Sorun("durum", "Durum bekliyor, beyneGitti ya da islendi olmalı.");
                filtre = d;
            }

            var liste = await db.Yakalamalar.Where(y => filtre == null || y.Durum == filtre)
                .OrderByDescending(y => y.YakalandiAt).ThenByDescending(y => y.Id).ToListAsync(ct);
            var sayilar = await BekleyenSayilariAsync(db, liste.Select(y => y.Id).ToList(), ct);
            return Results.Ok(liste.Select(y => DtoYap(y, sayilar.GetValueOrDefault(y.Id))).ToList());
        });

        oku.MapGet("/{id:guid}", async (Guid id, AppDbContext db, CancellationToken ct) =>
        {
            var y = await db.Yakalamalar.FindAsync([id], ct);
            return y is null ? Results.NotFound() : Results.Ok(await YanitDtoAsync(db, y, ct));
        });

        // Saving never waits for Claude: the reader is only woken (YakalamaOkumaServisi).
        yaz.MapPost("/", async (YakalamaYazDto dto, AppDbContext db, YakalamaSinyali sinyal, CancellationToken ct) =>
        {
            // The same client id twice (an offline retry) returns the existing record.
            if (dto.Id is { } id && await db.Yakalamalar.FindAsync([id], ct) is { } mevcut)
                return Results.Ok(await YanitDtoAsync(db, mevcut, ct));

            var (sonuc, y) = await OlusturAsync(db, dto, ct);
            if (!sonuc.Basarili)
                return Yanit(sonuc);

            sinyal.Uyar();
            return Results.Created($"/api/yakalamalar/{y!.Id}", DtoYap(y));
        });

        yaz.MapPut("/{id:guid}", async (Guid id, YakalamaYazDto dto, AppDbContext db, DosyaDeposu depo, YakalamaSinyali sinyal, CancellationToken ct) =>
        {
            var y = await db.Yakalamalar.FindAsync([id], ct);
            if (y is null)
                return Results.NotFound();

            var sonuc = await GuncelleAsync(db, depo, y, dto, ct);
            if (!sonuc.Basarili)
                return Yanit(sonuc);

            sinyal.Uyar();
            return Results.Ok(await YanitDtoAsync(db, y, ct));
        });

        yaz.MapDelete("/{id:guid}", async (Guid id, AppDbContext db, DosyaDeposu depo, CancellationToken ct) =>
        {
            var y = await db.Yakalamalar.FindAsync([id], ct);
            if (y is null)
                return Results.NotFound();

            var sonuc = await SilAsync(db, depo, y, ct);
            return sonuc.Basarili ? Results.NoContent() : Yanit(sonuc);
        });

        yaz.MapPost("/{id:guid}/islendi", async (Guid id, AppDbContext db, TimeProvider saat, CancellationToken ct) =>
            await DurumYanitiAsync(db, await IslendiAsync(db, id, saat.GetUtcNow(), ct), ct));

        yaz.MapPost("/{id:guid}/geri-koy", async (Guid id, AppDbContext db, CancellationToken ct) =>
            await DurumYanitiAsync(db, await GeriKoyAsync(db, id, ct), ct));

        yaz.MapPost("/{id:guid}/yeniden-oku", async (Guid id, AppDbContext db, YakalamaSinyali sinyal, CancellationToken ct) =>
        {
            var sonuc = await YenidenOkuAsync(db, id, ct);
            sinyal.Uyar();
            return await DurumYanitiAsync(db, sonuc, ct);
        });
    }

    private static async Task<IResult> DurumYanitiAsync(AppDbContext db, (Sonuc Sonuc, Yakalama? Yakalama) r, CancellationToken ct)
    {
        if (r.Yakalama is null)
            return Results.NotFound();
        return r.Sonuc.Basarili ? Results.Ok(await YanitDtoAsync(db, r.Yakalama, ct)) : Yanit(r.Sonuc);
    }

    private static async Task<YakalamaDto> YanitDtoAsync(AppDbContext db, Yakalama y, CancellationToken ct) =>
        DtoYap(y, (await BekleyenSayilariAsync(db, [y.Id], ct)).GetValueOrDefault(y.Id));

    // How many suggestions of each capture wait, the ones of a hidden project left out (K-0046/m04).
    private static Task<Dictionary<Guid, int>> BekleyenSayilariAsync(AppDbContext db, List<Guid> idler, CancellationToken ct) =>
        db.Eylemler.Where(e => e.Durum == EylemDurumu.Bekliyor && e.YakalamaId != null && idler.Contains(e.YakalamaId.Value))
            .GroupBy(e => e.YakalamaId!.Value).Select(g => new { g.Key, Sayi = g.Count() })
            .ToDictionaryAsync(g => g.Key, g => g.Sayi, ct);

    internal static YakalamaDto DtoYap(Yakalama y, int bekleyenOneri = 0) =>
        new(y.Id, y.Metin, y.FotografId, OgeEndpoints.FotografUrl(y.FotografId), y.Hedef, y.Durum, y.YakalandiAt, y.CreatedAt, y.DenemeSayisi, y.SonHata,
            y.ClaudeBaksin, y.Okuma, bekleyenOneri, y.IslendiAt);
}
