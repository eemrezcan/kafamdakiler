using System.Security.Claims;
using Kafamdakiler.Data;
using Kafamdakiler.Hatirlaticilar;
using Microsoft.AspNetCore.Mvc;

namespace Kafamdakiler.Beyin;

// The writes to the brain's tasks (K2.3a, K-0040/m02). Every one can carry an `Idempotency-Key` header (TekrarGuvenligi): the phone's
// offline queue sends the same request twice now and then, and the second one must not write again. The day plan is not the brain's
// any more (K-0040/m05): to-dos are written through /api/gun.
public static class BeyinYazmaEndpoints
{
    public static void MapBeyinYazmaEndpoints(this IEndpointRouteBuilder app)
    {
        const string Anahtar = TekrarGuvenligi.Baslik;

        var gorev = app.MapGroup("/api/beyin/gorevler").WithTags("Beyin")
            .RequireAuthorization(BeyinPolicies.GorevYaz);

        gorev.MapPost("/", (GorevEkleGirdi girdi, [FromHeader(Name = Anahtar)] string? anahtar, ClaimsPrincipal kullanici,
                TekrarGuvenligi tekrar, BeyinIstemcisi b, ILogger<BeyinIstemcisi> log) =>
            tekrar.CalistirAsync(kullanici, anahtar, "gorev-ekle", new { girdi }, () => BeyinYazma.GorevEkle(girdi, b, log, CancellationToken.None), CancellationToken.None));

        gorev.MapPost("/{kimlik}/bitir", (string kimlik, [FromHeader(Name = Anahtar)] string? anahtar, ClaimsPrincipal kullanici,
                TekrarGuvenligi tekrar, BeyinIstemcisi b, AppDbContext db, HatirlaticiAyari hatirlaticiAyari, TimeProvider saat, ILogger<BeyinIstemcisi> log) =>
            tekrar.CalistirAsync(kullanici, anahtar, "gorev-bitir", new { kimlik }, async () =>
            {
                var yanit = await BeyinYazma.GorevBitir(kimlik, b, log, saat, CancellationToken.None);
                if (yanit.Basarili)
                    await HatirlaticiZinciri.GorevBitirildiAsync(db, kimlik, hatirlaticiAyari.VarsayilanSaat, saat.GetUtcNow(), log, CancellationToken.None);
                return yanit;
            }, CancellationToken.None));
    }
}
