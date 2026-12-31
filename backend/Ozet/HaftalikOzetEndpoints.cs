using System.Security.Claims;
using Kafamdakiler.Bildirimler;
using Kafamdakiler.Data;
using Kafamdakiler.Yonetim;
using static Kafamdakiler.Aliskanliklar.AliskanlikEndpoints;

namespace Kafamdakiler.Ozet;

// The weekly summary (K-0049). The Sahip's only: it gathers habits, books, workouts, weight, reminders and to-dos in one place.
// Reading changes nothing; "opened" is its own call.
public static class HaftalikOzetEndpoints
{
    public static void MapHaftalikOzetEndpoints(this IEndpointRouteBuilder app)
    {
        var ozet = app.MapGroup("/api/ozet").WithTags("Özet").RequireAuthorization(YonetimPolicies.Sahip);

        // The latest week whose summary is ready.
        ozet.MapGet("/", async (ClaimsPrincipal kullanici, HaftalikOzetGorunumu gorunum, CancellationToken ct) =>
            Results.Ok(await gorunum.GetirAsync(gorunum.Varsayilan(), BildirimEndpoints.KullaniciId(kullanici), ct)));

        // The "Hafta bitti" card; 204 when there is none.
        ozet.MapGet("/kart", async (ClaimsPrincipal kullanici, HaftalikOzetGorunumu gorunum, CancellationToken ct) =>
            await gorunum.KartAsync(BildirimEndpoints.KullaniciId(kullanici), ct) is { } kart ? Results.Ok(kart) : Results.NoContent());

        ozet.MapGet("/{hafta}", async (string hafta, ClaimsPrincipal kullanici, HaftalikOzetGorunumu gorunum, CancellationToken ct) =>
        {
            if (!HaftalikOzetGorunumu.HaftaCoz(hafta, out var pazartesi))
                return HaftaHatasi;

            return await gorunum.GetirAsync(pazartesi, BildirimEndpoints.KullaniciId(kullanici), ct) is { } dto
                ? Results.Ok(dto)
                : Bulunamadi;
        });

        ozet.MapPost("/{hafta}/acildi", async (string hafta, HaftalikOzetGorunumu gorunum, CancellationToken ct) =>
        {
            if (!HaftalikOzetGorunumu.HaftaCoz(hafta, out var pazartesi))
                return HaftaHatasi;

            await gorunum.AcildiAsync(pazartesi, ct);
            return Results.NoContent();
        });

        var tercih = app.MapGroup("/api/ayarlar/haftalik-ozet").WithTags("Ayarlar").RequireAuthorization(YonetimPolicies.Sahip);

        tercih.MapGet("/", async (AppDbContext db, CancellationToken ct) =>
            Results.Ok(new HaftalikOzetAyarlariDto((await HaftalikOzetTercihi.OkuAsync(db, ct)).Bildirim)));

        tercih.MapPut("/", async (HaftalikOzetAyarlariYazDto dto, AppDbContext db, CancellationToken ct) =>
        {
            if (dto.Bildirim is not { } bildirim)
                return Sorun("bildirim", "Açık mı kapalı mı: bildirim zorunlu.");

            await HaftalikOzetTercihi.BildirimAyarlaAsync(db, bildirim, ct);
            return Results.Ok(new HaftalikOzetAyarlariDto(bildirim));
        });
    }

    private static readonly IResult HaftaHatasi = Sorun("hafta", "Hafta yyyy-Www biçiminde olmalı (ör. 2026-W45).");

    private static readonly IResult Bulunamadi =
        Results.Problem(title: "Bulunamadı", detail: "Henüz başlamamış bir haftanın özeti olmaz.", statusCode: StatusCodes.Status404NotFound);
}
