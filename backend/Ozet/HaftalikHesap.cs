using Kafamdakiler.Aliskanliklar;
using Kafamdakiler.Beyin;
using Kafamdakiler.Data;
using Kafamdakiler.Hatirlaticilar;
using Kafamdakiler.Kilo;
using Kafamdakiler.Spor;
using Kafamdakiler.Yapilacaklar;
using Microsoft.EntityFrameworkCore;
using static Kafamdakiler.Aliskanliklar.AliskanlikEndpoints;

namespace Kafamdakiler.Ozet;

// A counting habit of the week. `Tutmadi`: it had a goal and fell short ("N times a week" is judged only once the week is over).
// `Toplam` only for a habit that counts amounts.
public record AliskanlikHaftasi(Guid Id, string Ad, string? Birim, int Yapilan, int Hedef, int Seri, bool Haftada, decimal? Toplam, bool Tutmadi);

// A shelf habit of the week: how far it got and which items were finished.
public record KitapHaftasi(Guid Id, string Ad, string Birim, decimal Okunan, List<string> Bitenler);

public record SporHaftasi(int Antrenman, int Set, decimal Hacim);

// The weighings of the week: of the weight screen (`AliskanlikId` null) or of a counting habit in kg.
public record TartiHaftasi(Guid? AliskanlikId, string Ad, string Birim, int Adet, DateOnly IlkGun, decimal Ilk, DateOnly SonGun, decimal Son)
{
    public decimal Fark => Son - Ilk;
}

public record KacanHatirlatici(Guid Id, string Baslik, DateTimeOffset An);

public record HatirlaticiHaftasi(int Zamaninda, int Gec, int Ertelenen, List<KacanHatirlatici> Kacanlar)
{
    public bool Bos => Zamaninda == 0 && Gec == 0 && Ertelenen == 0 && Kacanlar.Count == 0;
}

// A to-do of the week; `ErtelemeSayisi` is how many times it was carried to a later day.
public record HaftaIsi(Guid Id, string Baslik, DateOnly Gun, bool Yapildi, int ErtelemeSayisi);

public record HaftaVerisi(
    DateOnly Pazartesi, DateOnly Pazar, DateOnly Son,
    List<AliskanlikHaftasi> Aliskanliklar,
    List<KitapHaftasi> Kitaplar, int KitapGunu,
    SporHaftasi? Spor,
    List<TartiHaftasi> Tartilar, decimal? KiloDegisimi,
    HatirlaticiHaftasi Hatirlaticilar,
    List<HaftaIsi> Isler);

// What a week (Monday to Sunday of the app's days, 05:00 turn) holds, counted from the database: the one place the note in the brain,
// the /Ozet page and /api/ozet take their numbers from (K-0049). No model is asked.
public class HaftalikHesap(AppDbContext db)
{
    // A reminder done within this long after it was due still counts as on time.
    public static readonly TimeSpan ZamanindaPayi = TimeSpan.FromHours(1);

    // `kullaniciId`: whose dropped to-dos ("Bırak") are left out; null leaves none out.
    public async Task<HaftaVerisi> HesaplaAsync(DateOnly pazartesi, DateTimeOffset simdi, Guid? kullaniciId, CancellationToken ct)
    {
        var pazar = pazartesi.AddDays(6);
        // A day that has not come yet counts for nothing (a "no more than" habit would otherwise score on it).
        var son = new[] { pazar, GunSiniri.Bugun(simdi) }.Min();

        var sayacLar = await db.Aliskanliklar.AsNoTracking()
            .Where(a => a.Tur == AliskanlikTuru.Sayac && !a.Arsivlendi).OrderBy(a => a.Sira).ThenBy(a => a.Ad).ToListAsync(ct);
        var toplamlar = await AliskanlikEndpoints.GunToplamlariAsync(db, sayacLar.Select(a => a.Id).ToList(), ct);

        // The weighings of the weight screen (with the week before, for the change of the average), then any counting habit in kg
        // that is still in use.
        var oncesi = pazartesi.AddDays(-7);
        var olcumler = (await db.KiloOlcumleri.AsNoTracking().Where(o => o.Gun >= oncesi && o.Gun <= son).OrderBy(o => o.Gun)
            .Select(o => new { o.Gun, o.Kg }).ToListAsync(ct)).Select(o => (o.Gun, o.Kg)).ToList();
        var buHafta = olcumler.Where(o => o.Gun >= pazartesi).ToList();
        var tartilar = new List<TartiHaftasi>();
        if (buHafta.Count > 0)
            tartilar.Add(Tarti(null, "Tartı", "kg", buHafta));
        tartilar.AddRange(KiloSayaclari(sayacLar.Where(KiloSayaci), toplamlar, pazartesi, son));

        var (kitaplar, kitapGunu) = await KitapAsync(pazartesi, son, ct);
        return new HaftaVerisi(
            pazartesi, pazar, son,
            Aliskanliklar(sayacLar.Where(a => !KiloSayaci(a)), toplamlar, pazartesi, son),
            kitaplar, kitapGunu,
            await SporAsync(pazartesi, son, ct),
            tartilar, KiloDegisimi(olcumler, pazar),
            await HatirlaticiAsync(pazartesi, simdi, ct),
            await IslerAsync(pazartesi, son, kullaniciId, ct));
    }

    // A counting habit measured in kg: how the weight was kept before it had a screen of its own.
    private static bool KiloSayaci(Aliskanlik a) => string.Equals(a.Birim?.Trim(), "kg", StringComparison.OrdinalIgnoreCase);

    private static List<AliskanlikHaftasi> Aliskanliklar(
        IEnumerable<Aliskanlik> liste, Dictionary<Guid, Dictionary<DateOnly, GunToplami>> toplamlar, DateOnly pazartesi, DateOnly son)
    {
        var sonuc = new List<AliskanlikHaftasi>();
        foreach (var a in liste)
        {
            var gunler = toplamlar.GetValueOrDefault(a.Id) ?? [];
            var miktarlar = gunler.ToDictionary(x => x.Key, x => x.Value.Miktar);
            var baslangic = AliskanlikHesap.AliskanlikGunu(a.CreatedAt);
            if (miktarlar.Count > 0)
                baslangic = DateOnly.FromDayNumber(Math.Min(baslangic.DayNumber, miktarlar.Keys.Min(k => k.DayNumber)));

            var ilk = baslangic > pazartesi ? baslangic : pazartesi;
            if (ilk > son)
                continue;

            var planli = 0;
            var yapilan = 0;
            decimal toplam = 0;
            for (var gun = ilk; gun <= son; gun = gun.AddDays(1))
            {
                if (!AliskanlikHesap.Planli(a, gun))
                    continue;

                planli++;
                var miktar = miktarlar.GetValueOrDefault(gun);
                toplam += miktar;
                if (AliskanlikHesap.GununDegeri(a, miktar) >= 1)
                    yapilan++;
            }

            var haftadaN = a.Siklik == Siklik.HaftadaN && a.HaftalikSayi is > 0;
            var hedef = haftadaN ? a.HaftalikSayi!.Value : planli;
            var seri = AliskanlikHesap.Seri(a, miktarlar, AliskanlikHesap.AliskanlikGunu(a.CreatedAt), son);
            var tutmadi = yapilan < hedef && !(haftadaN && son < pazartesi.AddDays(6));

            sonuc.Add(new AliskanlikHaftasi(
                a.Id, a.Ad, a.Birim, yapilan, hedef, seri, haftadaN, a.Olcu == Olcu.Sayili && toplam > 0 ? toplam : null, tutmadi));
        }

        return sonuc;
    }

    // What was read per shelf, and on how many days something was read at all.
    private async Task<(List<KitapHaftasi> Kitaplar, int Gun)> KitapAsync(DateOnly pazartesi, DateOnly son, CancellationToken ct)
    {
        var rafLar = await db.Aliskanliklar.AsNoTracking().Where(a => a.Tur == AliskanlikTuru.Raf).OrderBy(a => a.Sira).ThenBy(a => a.Ad).ToListAsync(ct);
        var oturumlar = await db.Oturumlar.AsNoTracking()
            .Where(o => o.Tarih >= pazartesi && o.Tarih <= son && o.Oge!.Aliskanlik!.Tur == AliskanlikTuru.Raf)
            .Select(o => new { o.Oge!.AliskanlikId, o.Tarih, Miktar = o.BitisKonum - o.BaslangicKonum }).ToListAsync(ct);
        var okunan = oturumlar.GroupBy(o => o.AliskanlikId).ToDictionary(g => g.Key, g => g.Sum(o => o.Miktar));
        var biten = (await db.Ogeler.AsNoTracking()
                .Where(o => o.Durum == OgeDurumu.Bitti && o.BitisTarihi >= pazartesi && o.BitisTarihi <= son && o.Aliskanlik!.Tur == AliskanlikTuru.Raf)
                .OrderBy(o => o.BitisTarihi).ThenBy(o => o.Ad).Select(o => new { o.AliskanlikId, o.Ad }).ToListAsync(ct))
            .ToLookup(o => o.AliskanlikId, o => o.Ad);

        var kitaplar = new List<KitapHaftasi>();
        foreach (var raf in rafLar)
        {
            var miktar = okunan.GetValueOrDefault(raf.Id);
            var bitenler = biten[raf.Id].ToList();
            if (miktar <= 0 && bitenler.Count == 0)
                continue;

            var birim = string.IsNullOrWhiteSpace(raf.Birim) ? "sayfa" : raf.Birim.Trim();
            kitaplar.Add(new KitapHaftasi(raf.Id, raf.Ad, birim, miktar, bitenler));
        }

        return (kitaplar, oturumlar.Where(o => o.Miktar > 0).Select(o => o.Tarih).Distinct().Count());
    }

    // Finished workouts; sets and volume are the confirmed working sets (the numbers of the workout report).
    private async Task<SporHaftasi?> SporAsync(DateOnly pazartesi, DateOnly son, CancellationToken ct)
    {
        var antrenman = await db.Antrenmanlar.CountAsync(a => a.Bitti && a.Gun >= pazartesi && a.Gun <= son, ct);
        if (antrenman == 0)
            return null;

        var setler = await SporRaporu.SetlerAsync(db, pazartesi, son, ct);
        return new SporHaftasi(antrenman, setler.Count, SporHesap.Hacim(setler.Select(s => (s.Kilo, s.Tekrar, s.TekDambil))));
    }

    private static List<TartiHaftasi> KiloSayaclari(
        IEnumerable<Aliskanlik> kilolar, Dictionary<Guid, Dictionary<DateOnly, GunToplami>> toplamlar, DateOnly pazartesi, DateOnly son)
    {
        var sonuc = new List<TartiHaftasi>();
        foreach (var kilo in kilolar)
        {
            var olcumler = (toplamlar.GetValueOrDefault(kilo.Id) ?? [])
                .Where(x => x.Key >= pazartesi && x.Key <= son).OrderBy(x => x.Key).Select(x => (x.Key, x.Value.Miktar)).ToList();
            if (olcumler.Count > 0)
                sonuc.Add(Tarti(kilo.Id, kilo.Ad, kilo.Birim!.Trim(), olcumler));
        }

        return sonuc;
    }

    // `olcumler` is not empty and in day order.
    private static TartiHaftasi Tarti(Guid? aliskanlikId, string ad, string birim, List<(DateOnly Gun, decimal Deger)> olcumler) =>
        new(aliskanlikId, ad, birim, olcumler.Count, olcumler[0].Gun, olcumler[0].Deger, olcumler[^1].Gun, olcumler[^1].Deger);

    // This week's average weight minus last week's (the windows of the weight screen's trend); null unless both weeks have a weighing.
    private static decimal? KiloDegisimi(List<(DateOnly Gun, decimal Kg)> olcumler, DateOnly pazar)
    {
        var haftalar = KiloHesap.Egilim(olcumler, pazar).Haftalar;
        return haftalar[^1].Ortalama - haftalar[^2].Ortalama;
    }

    private async Task<HatirlaticiHaftasi> HatirlaticiAsync(DateOnly pazartesi, DateTimeOffset simdi, CancellationToken ct)
    {
        var bas = HatirlaticiHesap.An(pazartesi, new TimeOnly(GunSiniri.DonusSaati, 0));
        var bit = HatirlaticiHesap.An(pazartesi.AddDays(7), new TimeOnly(GunSiniri.DonusSaati, 0));
        var olaylar = await db.HatirlaticiOlaylari.AsNoTracking().Where(o => o.Zaman >= bas && o.Zaman < bit).ToListAsync(ct);

        // Still open and past due inside the week: nobody did it and nobody snoozed it. (Judged from now; one done later is a late one.)
        var sinir = simdi < bit ? simdi : bit;
        var kacanlar = (await db.Hatirlaticilar.AsNoTracking()
                .Where(h => h.Durum == HatirlaticiDurumu.Acik && (h.ErteleAn ?? h.SonrakiAn) >= bas && (h.ErteleAn ?? h.SonrakiAn) < sinir)
                .Select(h => new { h.Id, h.Baslik, An = h.ErteleAn ?? h.SonrakiAn }).ToListAsync(ct))
            .OrderBy(h => h.An).Select(h => new KacanHatirlatici(h.Id, h.Baslik, h.An)).ToList();

        var yapilan = olaylar.Where(o => o.Tur == HatirlaticiOlayTuru.Yapildi).ToList();
        var zamaninda = yapilan.Count(o => o.Zaman <= o.HedefAn + ZamanindaPayi);
        var ertelenen = olaylar.Count(o => o.Tur == HatirlaticiOlayTuru.Ertelendi);
        return new HatirlaticiHaftasi(zamaninda, yapilan.Count - zamaninda, ertelenen, kacanlar);
    }

    // The to-dos of the week's days, without the ones the person let go of ("Bırak"). One finished later than its day still counts.
    private async Task<List<HaftaIsi>> IslerAsync(DateOnly pazartesi, DateOnly son, Guid? kullaniciId, CancellationToken ct)
    {
        var birakilan = kullaniciId is { } id
            ? (await db.BirakilanMaddeler.AsNoTracking().Where(b => b.KullaniciId == id).Select(b => b.MaddeId).ToListAsync(ct)).ToHashSet()
            : [];
        var isler = await db.Yapilacaklar.AsNoTracking().Where(y => y.Gun >= pazartesi && y.Gun <= son)
            .OrderBy(y => y.Gun).ThenBy(y => y.Sira).ThenBy(y => y.CreatedAt).ToListAsync(ct);

        return isler
            .Where(y => y.Durum == YapilacakDurumu.Yapildi || !birakilan.Contains(y.Id.ToString()))
            .Select(y => new HaftaIsi(y.Id, y.Baslik, y.Gun, y.Durum == YapilacakDurumu.Yapildi, y.ErtelemeSayisi))
            .ToList();
    }
}
