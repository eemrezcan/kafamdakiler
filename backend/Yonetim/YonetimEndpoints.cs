using System.Security.Claims;
using Kafamdakiler.Beyin;
using Kafamdakiler.Data;
using Kafamdakiler.Eylemler;
using Kafamdakiler.Gmail;
using Microsoft.AspNetCore.Identity;
using static Kafamdakiler.Aliskanliklar.AliskanlikEndpoints;

namespace Kafamdakiler.Yonetim;

// /api/yonetim: what the Sahip manages from the phone (T08, M07). Sahip role only; the Asistan gets 403 whatever its permissions.
public static class YonetimEndpoints
{
    public static void MapYonetimEndpoints(this IEndpointRouteBuilder app)
    {
        var yonetim = app.MapGroup("/api/yonetim").WithTags("Yönetim")
            .RequireAuthorization(YonetimPolicies.Sahip);

        yonetim.MapGet("/izinler", async (UserManager<IdentityUser<Guid>> kullanicilar) =>
            Results.Ok(await YonetimIslemleri.IzinleriGetirAsync(kullanicilar)));

        yonetim.MapPut("/izinler/{izin}", async (string izin, IzinYazDto dto, UserManager<IdentityUser<Guid>> kullanicilar) =>
        {
            if (!Izinler.Gecerli(izin))
                return Results.NotFound();

            try
            {
                await YonetimIslemleri.IzinAyarlaAsync(kullanicilar, izin, dto.Acik!.Value);
            }
            catch (EszamanliDegisiklikException hata)
            {
                return Results.Problem(title: "İzin değişmedi", detail: hata.Message, statusCode: StatusCodes.Status409Conflict);
            }

            return Results.Ok((await YonetimIslemleri.IzinleriGetirAsync(kullanicilar)).Single(i => i.Izin == izin));
        });

        // 400 when the new password breaks Identity's rules (Turkish messages under `yeniSifre`); on success the Asistan's sessions are closed too.
        yonetim.MapPut("/asistan/sifre", async (AsistanSifreYazDto dto, UserManager<IdentityUser<Guid>> kullanicilar) =>
        {
            var sonuc = await YonetimIslemleri.AsistaninSifresiniYenileAsync(kullanicilar, dto.YeniSifre!);
            return sonuc.Succeeded
                ? Results.NoContent()
                : Results.ValidationProblem(new Dictionary<string, string[]> { ["yeniSifre"] = sonuc.Errors.Select(e => e.Description).ToArray() });
        });

        // The mail scan: how often it runs, what the last round did, and "scan now" (202 started, 200 already running, 409 when
        // something is missing; the sentences are in `eksikler`).
        yonetim.MapGet("/gmail", async (GmailTaramaYonetimi gmail, CancellationToken ct) => Results.Ok(await gmail.DurumAsync(ct)));

        yonetim.MapPut("/gmail", async (GmailTaramaAyariYazDto dto, GmailTaramaYonetimi gmail, CancellationToken ct) =>
            await gmail.AralikAyarlaAsync(dto.AralikDakika, ct)
                ? Results.Ok(await gmail.DurumAsync(ct))
                : Sorun("aralikDakika", "Aralık 15, 30, 60 ya da 180 dakika olmalı; kapatmak için 0."));

        yonetim.MapPost("/gmail/tara", async (GmailTaramaYonetimi gmail, CancellationToken ct) =>
        {
            var (basladi, eksikler) = await gmail.SimdiTaraAsync(ct);
            if (eksikler.Count > 0)
                return Results.Problem(title: "Tarama başlatılamadı", detail: string.Join(" ", eksikler), statusCode: StatusCodes.Status409Conflict);

            return Results.Json(await gmail.DurumAsync(ct), statusCode: basladi ? StatusCodes.Status202Accepted : StatusCodes.Status200OK);
        });

        // The mode of every action kind: sor (suggest it, the person decides; the default) or yasak (never suggest).
        yonetim.MapGet("/eylem-izinleri", async (EylemServisi servis, CancellationToken ct) =>
            Results.Ok(await servis.KipleriGetirAsync(ct)));

        yonetim.MapPut("/eylem-izinleri/{tur}", async (string tur, EylemKipYazDto dto, EylemServisi servis, ClaimsPrincipal kullanici, CancellationToken ct) =>
        {
            if (!Enum.IsDefined(dto.Kip!.Value))
                return Sorun("kip", "Kip sor ya da yasak olmalı.");

            return await servis.KipAyarlaAsync(tur, dto.Kip.Value, EylemEndpoints.KullaniciId(kullanici), ct) is { } kip
                ? Results.Ok(kip)
                : Results.NotFound();
        });

        yonetim.MapGet("/beyin", async (AppDbContext db, BeyinIstemcisi beyin, BeyinAyari ayar, CancellationToken ct) =>
            Results.Ok(await YonetimIslemleri.BeyinDurumuAsync(db, beyin, ayar, ct)));
    }
}
