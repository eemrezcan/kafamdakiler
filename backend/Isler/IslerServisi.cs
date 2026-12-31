using System.Globalization;
using Kafamdakiler.Beyin;
using Kafamdakiler.Data;
using Kafamdakiler.Yapilacaklar;
using Microsoft.EntityFrameworkCore;

namespace Kafamdakiler.Isler;

// The tasks screen (K-0046): the brain's projects and tasks, grouped and ordered, with what today's list already holds. Both reads go
// through BeyinOkuma, so a hidden project is not there. It writes nothing.
public class IslerServisi(AppDbContext db, BeyinIstemcisi beyin, TimeProvider saat, ILogger<IslerServisi> log)
{
    public const string Diger = "Diğer";

    private static readonly CompareInfo Turkce = CultureInfo.GetCultureInfo("tr-TR").CompareInfo;

    public async Task<BeyinYaniti<IslerDto>> GetirAsync(CancellationToken ct)
    {
        var projeler = await BeyinOkuma.ProjelerAl(beyin, log, ct);
        if (!projeler.Basarili)
            return new BeyinYaniti<IslerDto>(projeler.Durum, Baslik: projeler.Baslik, Ayrinti: projeler.Ayrinti);
        var gorevler = await BeyinOkuma.TumGorevlerAl(beyin, log, ct);
        if (!gorevler.Basarili)
            return new BeyinYaniti<IslerDto>(gorevler.Durum, Baslik: gorevler.Baslik, Ayrinti: gorevler.Ayrinti);

        var bugun = GunSiniri.Bugun(saat.GetUtcNow());
        var yapilacaklar = await db.Yapilacaklar.AsNoTracking()
            .Where(y => y.Gun >= bugun && y.GorevKimligi != null)
            .Select(y => new { Gorev = y.GorevKimligi!, y.Gun, y.Durum }).ToListAsync(ct);
        var gununkiler = yapilacaklar.Where(y => y.Gun == bugun).Select(y => y.Gorev).ToHashSet(StringComparer.Ordinal);
        var gununAciklari = yapilacaklar.Where(y => y.Gun == bugun && y.Durum == YapilacakDurumu.Acik).Select(y => y.Gorev).ToHashSet(StringComparer.Ordinal);
        var ustlenilen = yapilacaklar.Where(y => y.Durum == YapilacakDurumu.Acik).Select(y => y.Gorev).ToHashSet(StringComparer.Ordinal);

        BugundeHali Bugunde(GorevKaydiDto g) =>
            g.Durum == "bitti" ? BugundeHali.Yok
            : gununAciklari.Contains(g.Kimlik) ? BugundeHali.Yapilacak
            : YapilacakYardimcisi.GorevSatiriOlur(g.Bitis, bugun, bugun, gununkiler.Contains(g.Kimlik), ustlenilen.Contains(g.Kimlik)) ? BugundeHali.Vakti
            : BugundeHali.Yok;

        return new BeyinYaniti<IslerDto>(StatusCodes.Status200OK, new IslerDto(bugun, Grupla(projeler.Veri!, gorevler.Veri!, bugun, Bugunde)));
    }

    // Projects with a late task first, then by how much is open; "Diğer" after the projects that tie with it. A project with no task
    // stays (a task can be added to it). The tasks keep the brain's order: by day, then by priority.
    public static List<IslerProjeDto> Grupla(
        List<ProjeOzetDto> projeler, List<GorevKaydiDto> gorevler, DateOnly bugun, Func<GorevKaydiDto, BugundeHali> bugunde)
    {
        var basliklar = gorevler.Where(g => g.Durum != "bitti").DistinctBy(g => g.Kimlik).ToDictionary(g => g.Kimlik, g => g.Baslik, StringComparer.Ordinal);
        var bilinen = projeler.Select(p => p.Kimlik).ToHashSet(StringComparer.Ordinal);
        var gruplar = gorevler.Where(g => g.Durum != "iptal")
            .ToLookup(g => g.Proje is not null && bilinen.Contains(g.Proje) ? g.Proje : "", StringComparer.Ordinal);

        IslerGorevDto Satir(GorevKaydiDto g) => new(
            g.Kimlik, g.Baslik, g.Durum, g.Oncelik is null ? null : OncelikYardimcisi.Metin(OncelikYardimcisi.Beyinden(g.Oncelik)), g.Bitis,
            g.Durum != "bitti" && g.Bitis is { } b && b < bugun ? bugun.DayNumber - b.DayNumber : null, g.SonrakiAdim, g.Tetik,
            g.Bekleyen.Where(basliklar.ContainsKey).Select(k => basliklar[k]).ToList(), bugunde(g));

        IslerProjeDto Proje(string? kimlik, string ad)
        {
            var hepsi = gruplar[kimlik ?? ""].ToList();
            var bitmemis = hepsi.Where(g => g.Durum != "bitti").ToList();
            var bekleyen = bitmemis.Where(Bekliyor).ToList();
            var satirlar = bitmemis.Except(bekleyen).Select(Satir).ToList();
            var bekleyenSatirlar = bekleyen.Select(Satir).ToList();
            return new IslerProjeDto(
                kimlik, ad, bitmemis.Count, satirlar.Concat(bekleyenSatirlar).Count(s => s.GecikmeGun is not null), satirlar, bekleyenSatirlar,
                hepsi.Where(g => g.Durum == "bitti").Select(Satir).ToList());
        }

        var sonuc = projeler.DistinctBy(p => p.Kimlik).Select(p => Proje(p.Kimlik, p.Baslik)).ToList();
        if (gruplar.Contains(""))
            sonuc.Add(Proje(null, Diger));

        return sonuc.OrderByDescending(p => p.GecikenSayisi > 0)
            .ThenByDescending(p => p.AcikSayisi)
            .ThenBy(p => p.Kimlik is null)
            .ThenBy(p => p.Ad, Comparer<string>.Create((a, b) => Turkce.Compare(a, b, CompareOptions.IgnoreCase)))
            .ToList();
    }

    private static bool Bekliyor(GorevKaydiDto g) =>
        !string.IsNullOrWhiteSpace(g.Tetik) || g.Bekleyen.Count > 0 || g.Durum is "bekliyor" or "engelli";
}
