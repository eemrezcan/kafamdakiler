using System.Globalization;
using System.Text.RegularExpressions;
using Kafamdakiler.Beyin;
using Kafamdakiler.Data;

namespace Kafamdakiler.Ozet;

// The four numbers on top; a number with no record behind it is null and is not shown.
public record HaftaSayilariDto(int? BitenIs, int? ToplamIs, int? KitapGunu, int? Antrenman, decimal? OrtalamaKiloDegisimi);

public record HatirlaticiSayilariDto(int Zamaninda, int Gec, int Ertelenen);

public record YapilmayanlarDto(List<HaftaIsi> Isler, List<AliskanlikHaftasi> Aliskanliklar, List<KacanHatirlatici> Hatirlaticilar)
{
    public bool Bos => Isler.Count == 0 && Aliskanliklar.Count == 0 && Hatirlaticilar.Count == 0;
}

public record YapilanlarDto(
    List<AliskanlikHaftasi> Aliskanliklar, List<KitapHaftasi> Kitaplar, SporHaftasi? Spor, List<TartiHaftasi> Kilo,
    HatirlaticiSayilariDto? Hatirlaticilar, List<HaftaIsi> Isler)
{
    public bool Bos => Aliskanliklar.Count == 0 && Kitaplar.Count == 0 && Spor is null && Kilo.Count == 0 && Hatirlaticilar is null && Isler.Count == 0;
}

// The summary of a week as the page and the API show it. `Hazir`: its Sunday 21:00 has passed. `SonrakiHafta` is null on the running
// week: there is no looking ahead.
public record HaftalikOzetDto(
    string Hafta, DateOnly Baslangic, DateOnly Bitis, bool Hazir, bool Bos, string OncekiHafta, string? SonrakiHafta,
    HaftaSayilariDto Sayilar, YapilmayanlarDto Yapilmayanlar, YapilanlarDto Yapilanlar);

// The "Hafta bitti" card of Bugün.
public record HaftalikOzetKartiDto(string Hafta, DateOnly Baslangic, DateOnly Bitis);

// Which week is shown and how its numbers are laid out (K-0049). The numbers themselves are HaftalikHesap's.
public partial class HaftalikOzetGorunumu(AppDbContext db, TimeProvider saat)
{
    [GeneratedRegex(@"^(20\d\d)-W(\d\d)$", RegexOptions.CultureInvariant)]
    private static partial Regex HaftaDeseni();

    // "2026-W53" to its Monday; false for anything that is not a week.
    public static bool HaftaCoz(string? kimlik, out DateOnly pazartesi)
    {
        pazartesi = default;
        if (HaftaDeseni().Match(kimlik ?? "") is not { Success: true } m)
            return false;

        var yil = int.Parse(m.Groups[1].Value, CultureInfo.InvariantCulture);
        var hafta = int.Parse(m.Groups[2].Value, CultureInfo.InvariantCulture);
        if (hafta < 1 || hafta > ISOWeek.GetWeeksInYear(yil))
            return false;

        pazartesi = DateOnly.FromDateTime(ISOWeek.ToDateTime(yil, hafta, DayOfWeek.Monday));
        return true;
    }

    // The week opened when none is named: the latest one whose summary is ready.
    public DateOnly Varsayilan() => HaftalikOzetYazici.HedefHafta(saat.GetUtcNow());

    // Null for a week that has not started.
    public async Task<HaftalikOzetDto?> GetirAsync(DateOnly pazartesi, Guid? kullaniciId, CancellationToken ct)
    {
        var simdi = saat.GetUtcNow();
        var buHafta = HaftalikOzetOlusturucu.Pazartesi(GunSiniri.Bugun(simdi));
        if (pazartesi > buHafta)
            return null;

        var h = await new HaftalikHesap(db).HesaplaAsync(pazartesi, simdi, kullaniciId, ct);

        var yapilmayan = new YapilmayanlarDto(
            h.Isler.Where(i => !i.Yapildi).ToList(), h.Aliskanliklar.Where(a => a.Tutmadi).ToList(), h.Hatirlaticilar.Kacanlar);
        var t = h.Hatirlaticilar;
        var yapilan = new YapilanlarDto(
            h.Aliskanliklar.Where(a => !a.Tutmadi && a.Yapilan > 0).ToList(), h.Kitaplar, h.Spor, h.Tartilar,
            t.Zamaninda + t.Gec + t.Ertelenen == 0 ? null : new HatirlaticiSayilariDto(t.Zamaninda, t.Gec, t.Ertelenen),
            h.Isler.Where(i => i.Yapildi).ToList());
        var sayilar = new HaftaSayilariDto(
            h.Isler.Count == 0 ? null : yapilan.Isler.Count, h.Isler.Count == 0 ? null : h.Isler.Count,
            h.KitapGunu == 0 ? null : h.KitapGunu, h.Spor?.Antrenman, h.KiloDegisimi);

        return new HaftalikOzetDto(
            HaftalikOzetOlusturucu.Kimlik(pazartesi), pazartesi, h.Pazar, simdi >= HaftalikOzetOlusturucu.HazirlikAni(pazartesi),
            yapilmayan.Bos && yapilan.Bos,
            HaftalikOzetOlusturucu.Kimlik(pazartesi.AddDays(-7)),
            pazartesi < buHafta ? HaftalikOzetOlusturucu.Kimlik(pazartesi.AddDays(7)) : null,
            sayilar, yapilmayan, yapilan);
    }

    // The week the card and the notification are about: from its Sunday 21:00 until the Monday after it ends, unless it was opened.
    public async Task<DateOnly?> BekleyenHaftaAsync(CancellationToken ct)
    {
        var simdi = saat.GetUtcNow();
        var hafta = HaftalikOzetYazici.HedefHafta(simdi);
        if (GunSiniri.Bugun(simdi) > hafta.AddDays(7))
            return null;

        return (await HaftalikOzetTercihi.OkuAsync(db, ct)).SonAcilanHafta == hafta ? null : hafta;
    }

    // Null when there is no card: not the time, already opened, or nothing recorded in the week.
    public async Task<HaftalikOzetKartiDto?> KartAsync(Guid? kullaniciId, CancellationToken ct)
    {
        if (await BekleyenHaftaAsync(ct) is not { } hafta || await GetirAsync(hafta, kullaniciId, ct) is not { Bos: false } ozet)
            return null;

        return new HaftalikOzetKartiDto(ozet.Hafta, ozet.Baslangic, ozet.Bitis);
    }

    // The person looked at a week. Only the week the card is about matters: looking at it early (before Sunday 21:00) or at
    // another week leaves the card as it is.
    public async Task AcildiAsync(DateOnly pazartesi, CancellationToken ct)
    {
        if (pazartesi == HaftalikOzetYazici.HedefHafta(saat.GetUtcNow()))
            await HaftalikOzetTercihi.AcildiAsync(db, pazartesi, ct);
    }
}
