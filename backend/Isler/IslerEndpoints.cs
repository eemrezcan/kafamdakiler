using Kafamdakiler.Beyin;
using Kafamdakiler.Gizlilik;
using Kafamdakiler.Yonetim;

namespace Kafamdakiler.Isler;

// /api/isler (K-0046). Reading needs `beyin.oku`; hiding a project, unhiding it and the list of hidden ones are the Sahip's alone (the
// Asistan never sees a hidden project's name). "Bugüne al" and adding a task use the calls that were there: /api/gun/{tarih}/bugune-cek,
// .../bugunden-cikar and /api/beyin/gorevler.
public static class IslerEndpoints
{
    public static void MapIslerEndpoints(this IEndpointRouteBuilder app)
    {
        app.MapGroup("/api/isler").WithTags("İşler").RequireAuthorization(BeyinPolicies.Oku)
            .MapGet("/", async (IslerServisi servis, CancellationToken ct) => (await servis.GetirAsync(ct)).Sonuc());

        var sahip = app.MapGroup("/api/isler/gizlenenler").WithTags("İşler").RequireAuthorization(YonetimPolicies.Sahip);

        sahip.MapGet("/", async (GizliProjeIslemleri islemler, CancellationToken ct) => Results.Ok(await islemler.ListeAsync(ct)));

        // Hiding twice and unhiding what is not hidden change nothing.
        sahip.MapPut("/{kimlik}", async (string kimlik, GizliProjeIslemleri islemler, CancellationToken ct) =>
            (await islemler.GizleAsync(kimlik, ct)).Sonuc());

        sahip.MapDelete("/{kimlik}", async (string kimlik, GizliProjeIslemleri islemler, CancellationToken ct) =>
        {
            await islemler.GosterAsync(kimlik, ct);
            return Results.NoContent();
        });
    }
}
