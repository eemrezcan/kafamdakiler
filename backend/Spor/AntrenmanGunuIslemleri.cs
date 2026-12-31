using Kafamdakiler.Aliskanliklar;
using Kafamdakiler.Data;
using Microsoft.EntityFrameworkCore;

namespace Kafamdakiler.Spor;

// The rules of planned days ("Push 1"), shared by the API and the pages.
public static class AntrenmanGunuIslemleri
{
    // Every day in order, archived ones too (`arsiv` null), or one of the two kinds.
    public static async Task<List<GunDto>> GunlerAsync(AppDbContext db, bool? arsiv, CancellationToken ct)
    {
        var gunler = await db.AntrenmanGunleri.AsNoTracking()
            .Include(g => g.Hareketler).ThenInclude(h => h.Hareket)
            .Where(g => arsiv == null || g.Arsivlendi == arsiv)
            .OrderBy(g => g.Sira).ThenBy(g => g.CreatedAt)
            .ToListAsync(ct);
        var kullanilan = (await db.Antrenmanlar.Where(a => a.GunId != null).Select(a => a.GunId!.Value).Distinct().ToListAsync(ct)).ToHashSet();
        return gunler.Select(g => DtoYap(g, kullanilan.Contains(g.Id))).ToList();
    }

    public static async Task<GunDto?> GunAsync(AppDbContext db, Guid id, CancellationToken ct)
    {
        var gun = await db.AntrenmanGunleri.AsNoTracking()
            .Include(g => g.Hareketler).ThenInclude(h => h.Hareket)
            .FirstOrDefaultAsync(g => g.Id == id, ct);
        return gun is null ? null : DtoYap(gun, await db.Antrenmanlar.AnyAsync(a => a.GunId == id, ct));
    }

    private static GunDto DtoYap(AntrenmanGunu g, bool kullanildi) => new(
        g.Id, g.Ad, g.Sira, g.Arsivlendi, kullanildi,
        g.Hareketler.OrderBy(h => h.Sira)
            .Select(h => new GunHareketiDto(
                h.Id, h.HareketId, h.Hareket!.Ad, h.Hareket.Tur, h.Hareket.Arsivlendi, h.SetSayisi, h.TekrarAlt, h.TekrarUst, h.IsinmaSayisi))
            .ToList());

    // The same client id twice returns the existing day (`Yeni` false).
    public static async Task<(Sonuc Sonuc, Guid Id, bool Yeni)> EkleAsync(AppDbContext db, GunYazDto dto, CancellationToken ct)
    {
        if (dto.Id is { } istenen && await db.AntrenmanGunleri.AnyAsync(g => g.Id == istenen, ct))
            return (Sonuc.Tamam, istenen, false);

        var gun = new AntrenmanGunu { Sira = 1 + (await db.AntrenmanGunleri.MaxAsync(g => (int?)g.Sira, ct) ?? 0) };
        if (dto.Id is { } yeniId)
            gun.Id = yeniId;
        var sonuc = await UygulaAsync(db, gun, dto, ct);
        if (!sonuc.Basarili)
            return (sonuc, gun.Id, false);

        db.AntrenmanGunleri.Add(gun);
        try
        {
            await db.SaveChangesAsync(ct);
        }
        catch (DbUpdateException e) when (SporIslemleri.Cakisti(e))
        {
            db.ChangeTracker.Clear();
            return await db.AntrenmanGunleri.AnyAsync(g => g.Id == gun.Id, ct)
                ? (Sonuc.Tamam, gun.Id, false)
                : (Sonuc.Catisma("Bu kimlik başka bir kayıtta kullanılmış."), gun.Id, false);
        }

        return (Sonuc.Tamam, gun.Id, true);
    }

    // `gun` comes with its exercises, tracked.
    public static async Task<Sonuc> GuncelleAsync(AppDbContext db, AntrenmanGunu gun, GunYazDto dto, CancellationToken ct)
    {
        var sonuc = await UygulaAsync(db, gun, dto, ct);
        if (!sonuc.Basarili)
            return sonuc;

        try
        {
            await db.SaveChangesAsync(ct);
        }
        catch (DbUpdateException e) when (SporIslemleri.Cakisti(e))
        {
            return Sonuc.Catisma("Bu kimlik başka bir kayıtta kullanılmış.");
        }

        return Sonuc.Tamam;
    }

    private static async Task<Sonuc> UygulaAsync(AppDbContext db, AntrenmanGunu gun, GunYazDto dto, CancellationToken ct)
    {
        var ad = (dto.Ad ?? "").Trim();
        if (ad.Length == 0)
            return Sonuc.Gecersiz("ad", "Ad zorunlu.");
        if (ad.Length > 60)
            return Sonuc.Gecersiz("ad", "Ad en çok 60 karakter olabilir.");

        var istenen = dto.Hareketler ?? [];
        if (istenen.Any(h => h is null))
            return Sonuc.Gecersiz("hareketler", "Listede boş bir satır var.");

        var idler = istenen.Select(h => h.HareketId ?? Guid.Empty).ToList();
        var hareketler = await db.Hareketler.AsNoTracking().Where(h => idler.Contains(h.Id)).ToDictionaryAsync(h => h.Id, ct);
        foreach (var h in istenen)
        {
            if (h.HareketId is not { } hid || !hareketler.TryGetValue(hid, out var hareket))
                return Sonuc.Gecersiz("hareketler", "Listede olmayan bir hareket var.");
            if (h.SetSayisi is < 1 or > SporSinirlari.EnCokSet)
                return Sonuc.Gecersiz("hareketler", $"{hareket.Ad}: set sayısı 1 ile {SporSinirlari.EnCokSet} arasında olmalı.");
            if (h.IsinmaSayisi is < 0 or > SporSinirlari.EnCokIsinma)
                return Sonuc.Gecersiz("hareketler", $"{hareket.Ad}: ısınma seti sayısı 0 ile {SporSinirlari.EnCokIsinma} arasında olmalı.");
            if (HedefHatasi(hareket, h.TekrarAlt, h.TekrarUst) is { } hata)
                return Sonuc.Gecersiz("hareketler", hata);
        }

        gun.Ad = ad;
        gun.Arsivlendi = dto.Arsivlendi;

        // Rows keep their id when the client sends it back; the rest is removed.
        var eskiler = gun.Hareketler.ToDictionary(h => h.Id);
        var yeniler = new List<GunHareketi>();
        for (var i = 0; i < istenen.Count; i++)
        {
            var h = istenen[i];
            var satir = h.Id is { } id && eskiler.Remove(id, out var eski) ? eski : null;
            if (satir is null)
            {
                satir = new GunHareketi { GunId = gun.Id };
                // An id another row of this request already has would be refused by the database.
                if (h.Id is { } yeni && yeniler.All(y => y.Id != yeni))
                    satir.Id = yeni;
                // Added through the set: a key that is already filled would pass for an existing row. EF puts it in the day's list.
                db.GunHareketleri.Add(satir);
            }

            satir.HareketId = h.HareketId!.Value;
            satir.Sira = i + 1;
            satir.SetSayisi = h.SetSayisi;
            satir.TekrarAlt = h.TekrarAlt;
            satir.TekrarUst = h.TekrarUst;
            satir.IsinmaSayisi = h.IsinmaSayisi;
            yeniler.Add(satir);
        }

        foreach (var silinen in eskiler.Values)
        {
            db.GunHareketleri.Remove(silinen);
            gun.Hareketler.Remove(silinen);
        }

        return Sonuc.Tamam;
    }

    // Reps go up to 100; a timed exercise counts seconds, up to an hour.
    public static string? HedefHatasi(Hareket hareket, int alt, int ust)
    {
        var sinir = hareket.Tur == HareketTuru.Sure ? SporSinirlari.EnCokSaniye : SporSinirlari.EnCokHedefTekrar;
        var ne = hareket.Tur == HareketTuru.Sure ? "hedef süre (saniye)" : "hedef tekrar";
        if (alt < 1 || ust < 1 || alt > sinir || ust > sinir)
            return $"{hareket.Ad}: {ne} 1 ile {sinir} arasında olmalı.";
        return alt > ust ? $"{hareket.Ad}: alt hedef üst hedeften büyük olamaz." : null;
    }

    // Every day that is not archived, once each. Archived days keep their places, so the rotation stays where it was.
    public static async Task<Sonuc> SiralaAsync(AppDbContext db, List<Guid> idler, CancellationToken ct)
    {
        var gunler = await db.AntrenmanGunleri.OrderBy(g => g.Sira).ThenBy(g => g.CreatedAt).ToListAsync(ct);
        var etkin = gunler.Where(g => !g.Arsivlendi).ToDictionary(g => g.Id);
        if (idler.Count != etkin.Count || idler.Distinct().Count() != idler.Count || idler.Any(id => !etkin.ContainsKey(id)))
            return Sonuc.Gecersiz("idler", "Liste değişmiş. Sayfayı yenileyip tekrar dene.");

        var sirada = new Queue<AntrenmanGunu>(idler.Select(id => etkin[id]));
        var yeniSira = gunler.Select(g => g.Arsivlendi ? g : sirada.Dequeue()).ToList();
        for (var i = 0; i < yeniSira.Count; i++)
            yeniSira[i].Sira = i + 1;
        await db.SaveChangesAsync(ct);
        return Sonuc.Tamam;
    }

    public static async Task<Sonuc> SilAsync(AppDbContext db, AntrenmanGunu gun, CancellationToken ct)
    {
        if (await db.Antrenmanlar.AnyAsync(a => a.GunId == gun.Id, ct))
            return Sonuc.Catisma("Bu günle antrenman yapılmış; silinemez, arşivlenebilir.");

        db.AntrenmanGunleri.Remove(gun);
        await db.SaveChangesAsync(ct);
        return Sonuc.Tamam;
    }
}
