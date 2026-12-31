using System.ComponentModel.DataAnnotations;
using System.Security.Claims;
using Kafamdakiler.Aliskanliklar;
using Kafamdakiler.Beyin;
using Kafamdakiler.Data;
using Kafamdakiler.Yakalamalar;
using Microsoft.AspNetCore.Identity;
using Microsoft.EntityFrameworkCore;

namespace Kafamdakiler.Yonetim;

public static class YonetimPolicies
{
    // Only the Sahip role, with a bearer token (the mobile app and curl).
    public const string Sahip = "yonetim";
}

public record IzinDto(string Izin, string Aciklama, bool Acik);

public class IzinYazDto
{
    [Required(ErrorMessage = "Acik zorunlu (true ya da false).")]
    public bool? Acik { get; set; }
}

public class AsistanSifreYazDto
{
    [Required(ErrorMessage = "Yeni şifre zorunlu.")]
    public string? YeniSifre { get; set; }
}

// What the management screens do. The /api/yonetim endpoints and the Razor page both call these, so a rule lives in one place.
public static class YonetimIslemleri
{
    // Permissions

    // The Asistan is the one account in the Asistan role (seeded at startup).
    private static async Task<IdentityUser<Guid>> AsistanAsync(UserManager<IdentityUser<Guid>> kullanicilar) =>
        (await kullanicilar.GetUsersInRoleAsync(SeedData.AssistantRole)).FirstOrDefault()
        ?? throw new InvalidOperationException("There is no account in the Asistan role.");

    public static async Task<List<IzinDto>> IzinleriGetirAsync(UserManager<IdentityUser<Guid>> kullanicilar)
    {
        var acik = (await kullanicilar.GetClaimsAsync(await AsistanAsync(kullanicilar)))
            .Where(c => c.Type == AliskanlikPolicies.IzinClaim).Select(c => c.Value).ToHashSet();
        return Izinler.Tumu.Select(i => new IzinDto(i.Ad, i.Aciklama, acik.Contains(i.Ad))).ToList();
    }

    // No security stamp change here: the API reads the claims from the database on every request, so the
    // very next request of the Asistan sees the change, and the Asistan stays signed in.
    public static async Task IzinAyarlaAsync(UserManager<IdentityUser<Guid>> kullanicilar, string izin, bool acik)
    {
        if (!Izinler.Gecerli(izin))
            throw new ArgumentException("Unknown permission.", nameof(izin));

        var asistan = await AsistanAsync(kullanicilar);
        var claim = new Claim(AliskanlikPolicies.IzinClaim, izin);
        var zatenVar = (await kullanicilar.GetClaimsAsync(asistan)).Any(c => c.Type == claim.Type && c.Value == claim.Value);

        // Add only when missing, so the table never holds the same permission twice.
        if (acik && !zatenVar)
            Kaydedildi(await kullanicilar.AddClaimAsync(asistan, claim));
        else if (!acik && zatenVar)
            Kaydedildi(await kullanicilar.RemoveClaimAsync(asistan, claim));
    }

    // One choice of a card (Kapalı / Okur / Okur ve yazar) sets every permission of the group: those it needs open, the rest closed.
    // `Ozel` is only a reading of the current state and cannot be chosen.
    public static async Task GrupAyarlaAsync(UserManager<IdentityUser<Guid>> kullanicilar, IzinGruplari.Grup grup, GrupKipi kip)
    {
        if (kip == GrupKipi.Ozel)
            throw new ArgumentException("Ozel cannot be set.", nameof(kip));

        var acilacak = IzinGruplari.AcilacakIzinler(grup, kip);
        foreach (var izin in grup.Hepsi)
            await IzinAyarlaAsync(kullanicilar, izin, acilacak.Contains(izin));
    }

    // The new stamp makes /api/hesap/refresh refuse the Asistan's refresh token. The access token already issued
    // keeps working until it expires (at most 1 hour); permissions are cut at once by IzinAyarlaAsync instead.
    public static async Task AsistaninOturumlariniKapatAsync(UserManager<IdentityUser<Guid>> kullanicilar) =>
        Basarili(await kullanicilar.UpdateSecurityStampAsync(await AsistanAsync(kullanicilar)));

    // Sets a new password for the Asistan (the Sahip does not need the old one) under Identity's password rules.
    // A refused password changes nothing: the reset validates before it writes. On success the Asistan's sessions
    // are closed the same way as the button above, so a phone that still holds the old password is signed out.
    public static async Task<IdentityResult> AsistaninSifresiniYenileAsync(UserManager<IdentityUser<Guid>> kullanicilar, string yeniSifre)
    {
        var asistan = await AsistanAsync(kullanicilar);
        var sonuc = await kullanicilar.ResetPasswordAsync(asistan, await kullanicilar.GeneratePasswordResetTokenAsync(asistan), yeniSifre);
        if (sonuc.Succeeded)
            await AsistaninOturumlariniKapatAsync(kullanicilar);

        return sonuc;
    }

    // Two changes at the same moment (two tabs): Identity refuses the second one. The caller says so instead of failing.
    private static void Kaydedildi(IdentityResult sonuc)
    {
        if (sonuc.Errors.Any(e => e.Code == nameof(IdentityErrorDescriber.ConcurrencyFailure)))
            throw new EszamanliDegisiklikException();
        Basarili(sonuc);
    }

    private static void Basarili(IdentityResult sonuc)
    {
        if (!sonuc.Succeeded)
            throw new InvalidOperationException(string.Join("; ", sonuc.Errors.Select(e => e.Description)));
    }

    // Brain

    public static async Task<BeyinDurumDto> BeyinDurumuAsync(AppDbContext db, BeyinIstemcisi beyin, BeyinAyari ayar, CancellationToken ct)
    {
        var bekleyen = await db.Yakalamalar.CountAsync(y => y.Durum == YakalamaDurumu.Bekliyor, ct);
        return new BeyinDurumDto(beyin.Bagli, BeyinOkuma.VaultAdi(beyin, ayar), bekleyen);
    }
}

/// <summary>The Asistan's account was changed by another request at the same moment; this permission was not written.</summary>
public sealed class EszamanliDegisiklikException() : Exception(Ileti)
{
    public const string Ileti = "Aynı anda başka bir değişiklik yapıldı. Şimdiki duruma bakıp yeniden dene.";
}
