using Kafamdakiler.Aliskanliklar;
using Kafamdakiler.Data;
using Microsoft.EntityFrameworkCore;

namespace Kafamdakiler.Spor;

// The rules of workouts and their sets, shared by the API and the pages.
public static class AntrenmanIslemleri
{
    // How many working sets an exercise added by hand starts with when it was never done.
    private const int VarsayilanSet = 3;

    public static DateOnly Bugun(TimeProvider time) => Beyin.GunSiniri.Bugun(time.GetUtcNow());

    // Five minutes of slack for a client whose clock runs ahead.
    private static bool Gelecekte(TimeProvider time, DateTimeOffset? an) => an > time.GetUtcNow().AddMinutes(5);

    // The confirmed sets of finished workouts for the given exercises: the only history there is.
    public static async Task<List<SetKaydi>> GecmisAsync(AppDbContext db, IReadOnlyCollection<Guid> hareketler, CancellationToken ct)
    {
        var satirlar = await (
            from a in db.Antrenmanlar.AsNoTracking()
            where a.Bitti
            join h in db.AntrenmanHareketleri.AsNoTracking() on a.Id equals h.AntrenmanId
            where hareketler.Contains(h.HareketId)
            join s in db.AntrenmanSetleri.AsNoTracking() on h.Id equals s.AntrenmanHareketiId
            where s.OnayAni != null
            select new { a.Id, a.Gun, a.Baslangic, a.CreatedAt, a.GunId, h.HareketId, h.HedefSet, s.Sira, s.Isinma, s.Kilo, s.Tekrar, s.Saniye, SatirId = h.Id, SatirSirasi = h.Sira })
            .ToListAsync(ct);
        // Which row of the exercise it is in its workout, for one done twice.
        var satirNo = satirlar.Select(s => (s.Id, s.HareketId, s.SatirSirasi, s.SatirId)).Distinct()
            .GroupBy(s => (s.Id, s.HareketId))
            .SelectMany(g => g.OrderBy(s => s.SatirSirasi).ThenBy(s => s.SatirId).Select((s, i) => (s.SatirId, No: i)))
            .ToDictionary(s => s.SatirId, s => s.No);

        return satirlar.Select(s => new SetKaydi(
            new AntrenmanAni(s.Gun, s.Baslangic ?? s.CreatedAt, s.CreatedAt, s.Id),
            s.GunId, s.HareketId, s.HedefSet, s.Sira, s.Isinma, s.Kilo, s.Tekrar, s.Saniye, satirNo[s.SatirId])).ToList();
    }

    // The how-manieth row of its exercise a row is in the workout, from 0.
    public static int SatirNo(IEnumerable<AntrenmanHareketi> satirlar, AntrenmanHareketi satir) =>
        satirlar.Count(h => h.HareketId == satir.HareketId && h.Id != satir.Id && h.Sira < satir.Sira);

    // The workout with its exercises and sets, tracked.
    public static Task<Antrenman?> BulAsync(AppDbContext db, Guid id, CancellationToken ct) =>
        db.Antrenmanlar
            .Include(a => a.Hareketler).ThenInclude(h => h.Hareket)
            .Include(a => a.Hareketler).ThenInclude(h => h.Setler)
            .AsSplitQuery()
            .FirstOrDefaultAsync(a => a.Id == id, ct);

    public static Task<Guid?> AcikAsync(AppDbContext db, CancellationToken ct) =>
        db.Antrenmanlar.Where(a => !a.Bitti).Select(a => (Guid?)a.Id).FirstOrDefaultAsync(ct);

    public static IEnumerable<AntrenmanSeti> Sirali(IEnumerable<AntrenmanSeti> setler) =>
        setler.OrderByDescending(s => s.Isinma).ThenBy(s => s.Sira).ThenBy(s => s.CreatedAt);

    // Starting

    // `Acik`: another workout is open, so this one was refused. `Yeni` false: the same client id was sent before.
    public static async Task<(Sonuc Sonuc, Guid Id, Guid? Acik, bool Yeni)> BaslatAsync(
        AppDbContext db, TimeProvider time, AntrenmanBaslatDto dto, CancellationToken ct)
    {
        if (dto.Hareketler is { } gelen && KimlikHatasi(gelen) is { } kimlik)
            return (kimlik, default, null, false);
        if (dto.Bitti)
            return await BitmisYazAsync(db, time, dto, ct);

        if (dto.Id is { } istenen && await db.Antrenmanlar.AnyAsync(a => a.Id == istenen, ct))
            return (Sonuc.Tamam, istenen, null, false);

        if (await AcikAsync(db, ct) is { } acik)
            return (Sonuc.Catisma("Açık bir antrenman var; önce onu bitir ya da sil."), acik, acik, false);

        var bugun = Bugun(time);
        var gun = dto.Gun ?? bugun;
        // A past workout has no times unless they are given.
        var baslangic = dto.Baslangic?.ToUniversalTime() ?? (gun == bugun ? time.GetUtcNow() : null);
        var (kurulus, antrenman) = await KurAsync(db, time, dto, gun, baslangic, null, ct);
        if (!kurulus.Basarili)
            return (kurulus, default, null, false);

        db.Antrenmanlar.Add(antrenman!);
        try
        {
            await db.SaveChangesAsync(ct);
        }
        catch (DbUpdateException e) when (SporIslemleri.Cakisti(e))
        {
            // Two starts at once: the same one again, another open workout, or a client id that is already taken.
            db.ChangeTracker.Clear();
            if (await db.Antrenmanlar.AnyAsync(a => a.Id == antrenman!.Id, ct))
                return (Sonuc.Tamam, antrenman!.Id, null, false);
            if (await AcikAsync(db, ct) is { } diger)
                return (Sonuc.Catisma("Açık bir antrenman var; önce onu bitir ya da sil."), diger, diger, false);
            return (Sonuc.Catisma(KimlikDolu), default, null, false);
        }

        return (Sonuc.Tamam, antrenman!.Id, null, true);
    }

    // A workout done and finished without a connection, written in one request. It does not touch another open workout; sent
    // again it changes nothing, and if the same id is still open here (the start arrived, the rest did not) it takes its place.
    private static async Task<(Sonuc Sonuc, Guid Id, Guid? Acik, bool Yeni)> BitmisYazAsync(
        AppDbContext db, TimeProvider time, AntrenmanBaslatDto dto, CancellationToken ct)
    {
        if (dto.Id is { } istenen && await db.Antrenmanlar.AnyAsync(a => a.Id == istenen && a.Bitti, ct))
            return (Sonuc.Tamam, istenen, null, false);

        var simdi = time.GetUtcNow();
        var an = dto.Bitis?.ToUniversalTime() ?? simdi;
        if (Gelecekte(time, an))
            return (Sonuc.Gecersiz("bitis", "Bitiş anı gelecekte olamaz."), default, null, false);

        var gun = dto.Gun ?? (dto.Baslangic is { } b ? Beyin.GunSiniri.Bugun(b) : Bugun(time));
        // A set confirmed without a time was done by the time "finish" was pressed.
        var (kurulus, antrenman) = await KurAsync(db, time, dto, gun, dto.Baslangic?.ToUniversalTime(), an, ct);
        if (!kurulus.Basarili)
            return (kurulus, default, null, false);
        if (!antrenman!.Hareketler.Any(h => h.Setler.Any(s => s.OnayAni is not null)))
            return (Sonuc.Gecersiz("hareketler", "Onaylanmış set yok; antrenman kaydedilmez."), default, null, false);

        var id = antrenman.Id;
        antrenman.Bitti = true;
        await using var islem = await db.Database.BeginTransactionAsync(ct);
        var acikti = await db.Antrenmanlar.Where(a => a.Id == id && !a.Bitti).ExecuteDeleteAsync(ct);
        db.Antrenmanlar.Add(antrenman);
        try
        {
            await db.SaveChangesAsync(ct);
        }
        catch (DbUpdateException e) when (SporIslemleri.Cakisti(e))
        {
            await islem.RollbackAsync(ct);
            db.ChangeTracker.Clear();
            return await db.Antrenmanlar.AnyAsync(a => a.Id == id && a.Bitti, ct)
                ? (Sonuc.Tamam, id, null, false)
                : (Sonuc.Catisma(KimlikDolu), default, null, false);
        }

        // Read back with its exercises and closed the same way as "finish" does it.
        db.ChangeTracker.Clear();
        await KapatAsync(db, (await BulAsync(db, id, ct))!, an, dto.GunuGuncelle, ct);
        await db.SaveChangesAsync(ct);
        await islem.CommitAsync(ct);
        return (Sonuc.Tamam, id, null, acikti == 0);
    }

    private const string KimlikDolu = "Gönderilen kimliklerden biri kullanılmış.";

    // An empty row, or the same id twice in one body, could not be written: said instead of failing.
    private static Sonuc? KimlikHatasi(IReadOnlyCollection<AntrenmanHareketiYazDto> hareketler)
    {
        if (hareketler.Any(h => h is null || h.Setler?.Any(s => s is null) == true))
            return Sonuc.Gecersiz("hareketler", "Listede boş bir satır var.");

        var satirlar = hareketler.Where(h => h.Id is not null).Select(h => h.Id!.Value).ToList();
        var setler = hareketler.SelectMany(h => h.Setler ?? []).Where(s => s.Id is not null).Select(s => s.Id!.Value).ToList();
        return satirlar.Distinct().Count() == satirlar.Count && setler.Distinct().Count() == setler.Count
            ? null
            : Sonuc.Gecersiz("hareketler", "Aynı kimlik iki kez gönderilmiş.");
    }

    // The workout as the request describes it, not saved: with the sets the client sent, else those of the planned day.
    private static async Task<(Sonuc Sonuc, Antrenman? Antrenman)> KurAsync(
        AppDbContext db, TimeProvider time, AntrenmanBaslatDto dto, DateOnly gun, DateTimeOffset? baslangic,
        DateTimeOffset? onayVarsayilan, CancellationToken ct)
    {
        if (gun > Bugun(time))
            return (Sonuc.Gecersiz("gun", "Gelecek bir güne antrenman yazılamaz."), null);
        if (Gelecekte(time, baslangic))
            return (Sonuc.Gecersiz("baslangic", "Başlangıç anı gelecekte olamaz."), null);
        if (dto.Not is { Length: > 500 })
            return (Sonuc.Gecersiz("not", "Not en çok 500 karakter olabilir."), null);

        AntrenmanGunu? sablon = null;
        if (dto.GunId is { } gunId)
        {
            sablon = await db.AntrenmanGunleri.AsNoTracking()
                .Include(g => g.Hareketler).ThenInclude(h => h.Hareket)
                .FirstOrDefaultAsync(g => g.Id == gunId, ct);
            // A workout that is already done is not lost because its day was deleted meanwhile: it is kept as a free one.
            if (sablon is null && !dto.Bitti)
                return (Sonuc.Gecersiz("gunId", "Gün bulunamadı."), null);
        }

        var antrenman = new Antrenman
        {
            Gun = gun,
            GunId = sablon?.Id,
            GunAdi = sablon?.Ad,
            Baslangic = baslangic,
            Not = string.IsNullOrWhiteSpace(dto.Not) ? null : dto.Not.Trim(),
            CreatedAt = time.GetUtcNow(),
        };
        if (dto.Id is { } yeniId)
            antrenman.Id = yeniId;

        if (dto.Hareketler is { } verilen)
        {
            var sira = 0;
            foreach (var h in verilen)
            {
                var (sonuc, satir) = await VerilenHareketAsync(db, time, antrenman, h, ++sira, onayVarsayilan, ct);
                if (!sonuc.Basarili)
                    return (sonuc, null);
                antrenman.Hareketler.Add(satir!);
            }
        }
        else if (sablon is not null)
        {
            antrenman.Hareketler = await SablondanAsync(db, sablon, antrenman, ct);
        }

        return (Sonuc.Tamam, antrenman);
    }

    // The exercises and sets a workout of the planned day starts with, filled from the history. Archived exercises are left out.
    // Nothing is saved: the preview of a day uses the same.
    public static async Task<List<AntrenmanHareketi>> SablondanAsync(
        AppDbContext db, AntrenmanGunu sablon, Antrenman antrenman, CancellationToken ct)
    {
        var satirlar = sablon.Hareketler.Where(h => !h.Hareket!.Arsivlendi).OrderBy(h => h.Sira).ToList();
        var gecmis = await GecmisAsync(db, satirlar.Select(h => h.HareketId).ToList(), ct);
        var once = AntrenmanAni.Of(antrenman);
        return satirlar.Select((g, i) =>
        {
            var satir = new AntrenmanHareketi
            {
                AntrenmanId = antrenman.Id, HareketId = g.HareketId, Sira = i + 1,
                HedefSet = g.SetSayisi, TekrarAlt = g.TekrarAlt, TekrarUst = g.TekrarUst,
            };
            var degerler = SporHesap.Doldur(
                gecmis, g.HareketId, sablon.Id, g.Hareket!.Tur, g.IsinmaSayisi, g.SetSayisi, g.TekrarAlt, once,
                satirlar.Take(i).Count(o => o.HareketId == g.HareketId));
            SetleriEkle(satir, degerler, antrenman.CreatedAt);
            return satir;
        }).ToList();
    }

    private static void SetleriEkle(AntrenmanHareketi satir, IEnumerable<SetDegeri> degerler, DateTimeOffset an)
    {
        var sira = 0;
        foreach (var d in degerler)
        {
            satir.Setler.Add(new AntrenmanSeti
            {
                AntrenmanHareketiId = satir.Id, Sira = ++sira, Isinma = d.Isinma, Kilo = d.Kilo, Tekrar = d.Tekrar, Saniye = d.Saniye,
                CreatedAt = an,
            });
        }
    }

    // An exercise a client prepared itself, with its sets.
    private static async Task<(Sonuc, AntrenmanHareketi?)> VerilenHareketAsync(
        AppDbContext db, TimeProvider time, Antrenman antrenman, AntrenmanHareketiYazDto dto, int sira,
        DateTimeOffset? onayVarsayilan, CancellationToken ct)
    {
        if (await db.Hareketler.AsNoTracking().FirstOrDefaultAsync(h => h.Id == dto.HareketId, ct) is not { } hareket)
            return (Sonuc.Gecersiz("hareketler", "Listede olmayan bir hareket var."), null);

        var satir = new AntrenmanHareketi
        {
            AntrenmanId = antrenman.Id, HareketId = hareket.Id, Sira = sira,
            HedefSet = dto.HedefSet, TekrarAlt = dto.TekrarAlt, TekrarUst = dto.TekrarUst, Atlandi = dto.Atlandi,
        };
        if (dto.Id is { } id)
            satir.Id = id;

        var setler = dto.Setler ?? [];
        if (setler.Count(s => s.Isinma != true) > SporSinirlari.EnCokSet || setler.Count(s => s.Isinma == true) > SporSinirlari.EnCokIsinma)
            return (Sonuc.Gecersiz("setler", SetSiniri), null);

        var setSirasi = 0;
        foreach (var s in setler)
        {
            var set = new AntrenmanSeti
            {
                AntrenmanHareketiId = satir.Id, Sira = ++setSirasi, Isinma = s.Isinma == true, Kilo = s.Kilo,
                Tekrar = hareket.Tur == HareketTuru.Sure ? null : s.Tekrar,
                Saniye = hareket.Tur == HareketTuru.Sure ? s.Saniye : null,
                OnayAni = s.Onaylandi == true ? s.OnayAni?.ToUniversalTime() ?? onayVarsayilan ?? time.GetUtcNow() : null,
                CreatedAt = time.GetUtcNow(),
            };
            if (s.Id is { } setId)
                set.Id = setId;
            if (DegerHatasi(hareket.Tur, set, set.OnayAni is not null) is { } hata)
                return (hata, null);
            satir.Setler.Add(set);
        }

        return (Sonuc.Tamam, satir);
    }

    private const string SetSiniri = "Bir harekette en çok 20 set ve 10 ısınma seti olur.";

    // The limits of the values; a confirmed set also needs what its type is about.
    public static Sonuc? DegerHatasi(HareketTuru tur, AntrenmanSeti set, bool onayli)
    {
        if (set.Kilo is { } kilo && (kilo < 0 || kilo > SporSinirlari.EnCokKilo || !Olcum.Ondalik.EnCokIkiHane(kilo)))
            return Sonuc.Gecersiz("kilo", "Kilo 0 ile 1000 arasında, en çok iki ondalıklı olmalı.");
        if (set.Tekrar is < 1 or > SporSinirlari.EnCokTekrar)
            return Sonuc.Gecersiz("tekrar", "Tekrar 1 ile 1000 arasında olmalı.");
        if (set.Saniye is < 1 or > SporSinirlari.EnCokSaniye)
            return Sonuc.Gecersiz("saniye", "Süre 1 ile 3600 saniye arasında olmalı.");
        if (!onayli)
            return null;

        if (tur == HareketTuru.Sure)
            return set.Saniye is null ? Sonuc.Gecersiz("saniye", "Süreyi yaz.") : null;
        if (tur == HareketTuru.Agirlik && set.Kilo is null)
            return Sonuc.Gecersiz("kilo", "Kiloyu yaz.");
        return set.Tekrar is null ? Sonuc.Gecersiz("tekrar", "Tekrar sayısını yaz.") : null;
    }

    // Exercises of a workout

    // The targets and the number of sets of an exercise added by hand come from the last time it was done.
    public static async Task<(Sonuc Sonuc, AntrenmanHareketi? Satir, bool Yeni)> HareketEkleAsync(
        AppDbContext db, TimeProvider time, Antrenman antrenman, AntrenmanHareketiYazDto dto, CancellationToken ct)
    {
        if (dto.Id is { } istenen && antrenman.Hareketler.FirstOrDefault(h => h.Id == istenen) is { } varOlan)
            return (Sonuc.Tamam, varOlan, false);

        var sira = 1 + antrenman.Hareketler.Select(h => h.Sira).DefaultIfEmpty(0).Max();
        AntrenmanHareketi satir;
        if (dto.Setler is not null)
        {
            if (KimlikHatasi([dto]) is { } kimlik)
                return (kimlik, null, false);
            var mevcut = antrenman.Hareketler.SelectMany(h => h.Setler).Select(s => s.Id).ToHashSet();
            if (dto.Setler.Any(s => s.Id is { } setId && mevcut.Contains(setId)))
                return (Sonuc.Catisma(KimlikDolu), null, false);
            var (sonuc, verilen) = await VerilenHareketAsync(db, time, antrenman, dto, sira, null, ct);
            if (!sonuc.Basarili)
                return (sonuc, null, false);
            satir = verilen!;
            if (antrenman.Bitti)
            {
                var tur = (await db.Hareketler.AsNoTracking().FirstAsync(h => h.Id == satir.HareketId, ct)).Tur;
                foreach (var s in satir.Setler)
                {
                    s.OnayAni ??= antrenman.Baslangic ?? antrenman.CreatedAt;
                    if (DegerHatasi(tur, s, true) is { } eksik)
                        return (eksik, null, false);
                }
            }
        }
        else
        {
            if (await db.Hareketler.FirstOrDefaultAsync(h => h.Id == dto.HareketId, ct) is not { } hareket)
                return (Sonuc.Gecersiz("hareketId", "Hareket bulunamadı."), null, false);

            var gecmis = await GecmisAsync(db, [hareket.Id], ct);
            var once = AntrenmanAni.Of(antrenman);
            var satirNo = antrenman.Hareketler.Count(h => h.HareketId == hareket.Id);
            var kaynak = SporHesap.Kaynak(gecmis, hareket.Id, antrenman.GunId, once, satirNo);
            var hedefler = kaynak.Count == 0
                ? []
                : await db.AntrenmanHareketleri.AsNoTracking()
                    .Where(h => h.AntrenmanId == kaynak[0].Antrenman.Id && h.HareketId == hareket.Id)
                    .OrderBy(h => h.Sira).ThenBy(h => h.Id)
                    .Select(h => new { h.TekrarAlt, h.TekrarUst })
                    .ToListAsync(ct);
            var sonHedef = kaynak.Count == 0 ? null : hedefler.ElementAtOrDefault(kaynak[0].SatirNo) ?? hedefler.FirstOrDefault();

            satir = new AntrenmanHareketi
            {
                AntrenmanId = antrenman.Id, HareketId = hareket.Id, Sira = sira,
                HedefSet = dto.HedefSet ?? (kaynak.Count(s => !s.Isinma) is > 0 and var n ? n : VarsayilanSet),
                TekrarAlt = dto.TekrarAlt ?? sonHedef?.TekrarAlt,
                TekrarUst = dto.TekrarUst ?? sonHedef?.TekrarUst,
            };
            if (dto.Id is { } id)
                satir.Id = id;

            // A finished workout holds done sets only, so nothing is prefilled into it: its sets are added one by one.
            if (!antrenman.Bitti)
            {
                var degerler = SporHesap.Doldur(
                    gecmis, hareket.Id, antrenman.GunId, hareket.Tur,
                    kaynak.Count(s => s.Isinma), satir.HedefSet.Value, satir.TekrarAlt, once, satirNo);
                SetleriEkle(satir, degerler, time.GetUtcNow());
            }
        }

        db.AntrenmanHareketleri.Add(satir);
        if (await KaydetAsync(db, ct) is { } hata)
            return (hata, null, false);

        return (Sonuc.Tamam, satir, true);
    }

    private static async Task<Sonuc?> KaydetAsync(AppDbContext db, CancellationToken ct)
    {
        try
        {
            await db.SaveChangesAsync(ct);
            return null;
        }
        catch (DbUpdateException e) when (SporIslemleri.Cakisti(e))
        {
            db.ChangeTracker.Clear();
            return Sonuc.Catisma("Bu kimlik başka bir kayıtta kullanılmış.");
        }
    }

    // Skip the exercise today, or do another one in its place (only while none of its sets is confirmed).
    public static async Task<Sonuc> HareketGuncelleAsync(
        AppDbContext db, TimeProvider time, Antrenman antrenman, AntrenmanHareketi satir, AntrenmanHareketiGuncelleDto dto,
        CancellationToken ct)
    {
        if (dto.Atlandi is { } atlandi)
            satir.Atlandi = atlandi;

        if (dto.HareketId is { } yeniId && yeniId != satir.HareketId)
        {
            if (satir.Setler.Any(s => s.OnayAni is not null))
                return Sonuc.Catisma("Onaylanmış seti olan hareket değiştirilemez; yeni hareket ekleyebilirsin.");
            if (await db.Hareketler.FirstOrDefaultAsync(h => h.Id == yeniId, ct) is not { } yeni)
                return Sonuc.Gecersiz("hareketId", "Hareket bulunamadı.");

            // Reps and seconds are not the same target, so it does not carry over between them.
            if ((satir.Hareket!.Tur == HareketTuru.Sure) != (yeni.Tur == HareketTuru.Sure))
                (satir.TekrarAlt, satir.TekrarUst) = (null, null);

            var isinma = satir.Setler.Count(s => s.Isinma);
            var calisma = satir.Setler.Count(s => !s.Isinma);
            var gecmis = await GecmisAsync(db, [yeni.Id], ct);
            var degerler = SporHesap.Doldur(
                gecmis, yeni.Id, antrenman.GunId, yeni.Tur, isinma, calisma, satir.TekrarAlt, AntrenmanAni.Of(antrenman),
                antrenman.Hareketler.Count(h => h.HareketId == yeni.Id && h.Sira < satir.Sira));

            db.AntrenmanSetleri.RemoveRange(satir.Setler);
            satir.Setler.Clear();
            satir.HareketId = yeni.Id;
            satir.Hareket = yeni;
            var sira = 0;
            foreach (var d in degerler)
            {
                db.AntrenmanSetleri.Add(new AntrenmanSeti
                {
                    AntrenmanHareketiId = satir.Id, Sira = ++sira, Isinma = d.Isinma, Kilo = d.Kilo, Tekrar = d.Tekrar,
                    Saniye = d.Saniye, CreatedAt = time.GetUtcNow(),
                });
            }
        }

        return await KaydetAsync(db, ct) ?? Sonuc.Tamam;
    }

    public static async Task HareketSilAsync(AppDbContext db, AntrenmanHareketi satir, CancellationToken ct)
    {
        db.AntrenmanHareketleri.Remove(satir);
        await SilmeyiKaydetAsync(db, ct);
    }

    // Every exercise of the workout once, in the new order.
    public static async Task<Sonuc> HareketSiralaAsync(AppDbContext db, Antrenman antrenman, List<Guid> idler, CancellationToken ct)
    {
        var satirlar = antrenman.Hareketler.ToDictionary(h => h.Id);
        if (idler.Count != satirlar.Count || idler.Distinct().Count() != idler.Count || idler.Any(id => !satirlar.ContainsKey(id)))
            return Sonuc.Gecersiz("idler", "Liste değişmiş. Sayfayı yenileyip tekrar dene.");

        for (var i = 0; i < idler.Count; i++)
            satirlar[idler[i]].Sira = i + 1;
        await db.SaveChangesAsync(ct);
        return Sonuc.Tamam;
    }

    // Sets

    // `satir` comes with its exercise and sets. Values left out are those of the last set of the same kind, else of the history.
    public static async Task<(Sonuc Sonuc, AntrenmanSeti? Set, bool Yeni)> SetEkleAsync(
        AppDbContext db, TimeProvider time, Antrenman antrenman, AntrenmanHareketi satir, SetYazDto dto, CancellationToken ct)
    {
        if (dto.Id is { } istenen && satir.Setler.FirstOrDefault(s => s.Id == istenen) is { } varOlan)
            return (Sonuc.Tamam, varOlan, false);

        // The id of a set of another exercise of this workout.
        if (dto.Id is { } dolu && antrenman.Hareketler.Any(h => h.Setler.Any(s => s.Id == dolu)))
            return (Sonuc.Catisma(KimlikDolu), null, false);

        var isinma = dto.Isinma == true;
        if (Dolu(satir, isinma))
            return (Sonuc.Gecersiz("setler", SetSiniri), null, false);

        var tur = satir.Hareket!.Tur;
        var onceki = satir.Setler.Where(s => s.Isinma == isinma).OrderBy(s => s.Sira).LastOrDefault();
        SetDegeri degerler;
        if (onceki is not null)
        {
            degerler = new(isinma, onceki.Kilo, onceki.Tekrar, onceki.Saniye);
        }
        else
        {
            var gecmis = await GecmisAsync(db, [satir.HareketId], ct);
            degerler = SporHesap.Doldur(
                gecmis, satir.HareketId, antrenman.GunId, tur, isinma ? 1 : 0, isinma ? 0 : 1, satir.TekrarAlt,
                AntrenmanAni.Of(antrenman), SatirNo(antrenman.Hareketler, satir))[0];
        }

        var set = new AntrenmanSeti
        {
            AntrenmanHareketiId = satir.Id,
            Sira = 1 + satir.Setler.Select(s => s.Sira).DefaultIfEmpty(0).Max(),
            Isinma = isinma,
            Kilo = dto.Kilo ?? degerler.Kilo,
            Tekrar = tur == HareketTuru.Sure ? null : dto.Tekrar ?? degerler.Tekrar,
            Saniye = tur == HareketTuru.Sure ? dto.Saniye ?? degerler.Saniye : null,
            CreatedAt = time.GetUtcNow(),
        };
        if (dto.Id is { } id)
            set.Id = id;
        // A finished workout holds done sets only.
        set.OnayAni = antrenman.Bitti
            ? dto.OnayAni?.ToUniversalTime() ?? antrenman.Baslangic ?? antrenman.CreatedAt
            : dto.Onaylandi == true ? dto.OnayAni?.ToUniversalTime() ?? time.GetUtcNow() : null;
        if (DegerHatasi(tur, set, set.OnayAni is not null) is { } hata)
            return (hata, null, false);

        db.AntrenmanSetleri.Add(set);
        if (await KaydetAsync(db, ct) is { } cakisma)
            return (cakisma, null, false);

        return (Sonuc.Tamam, set, true);
    }

    private static bool Dolu(AntrenmanHareketi satir, bool isinma) =>
        satir.Setler.Count(s => s.Isinma == isinma) >= (isinma ? SporSinirlari.EnCokIsinma : SporSinirlari.EnCokSet);

    // The values as sent (the kind and the tick may be left out); a new weight also goes to the later sets of the exercise that are not confirmed yet.
    public static async Task<Sonuc> SetGuncelleAsync(
        AppDbContext db, TimeProvider time, Antrenman antrenman, AntrenmanHareketi satir, AntrenmanSeti set, SetYazDto dto,
        CancellationToken ct)
    {
        if (antrenman.Bitti && dto.Onaylandi == false)
            return Sonuc.Catisma("Bitmiş antrenmanda setin onayı geri alınmaz; seti silebilirsin.");

        var tur = satir.Hareket!.Tur;
        var onayAni = dto.Onaylandi switch
        {
            true => dto.OnayAni?.ToUniversalTime() ?? set.OnayAni ?? time.GetUtcNow(),
            false => null,
            null => set.OnayAni,
        };
        var yeni = new AntrenmanSeti
        {
            Kilo = dto.Kilo,
            Tekrar = tur == HareketTuru.Sure ? null : dto.Tekrar,
            Saniye = tur == HareketTuru.Sure ? dto.Saniye : null,
        };
        if (DegerHatasi(tur, yeni, onayAni is not null) is { } hata)
            return hata;

        var isinma = dto.Isinma ?? set.Isinma;
        if (isinma != set.Isinma && Dolu(satir, isinma))
            return Sonuc.Gecersiz("setler", SetSiniri);

        var kiloDegisti = set.Kilo != yeni.Kilo;
        (set.Isinma, set.Kilo, set.Tekrar, set.Saniye, set.OnayAni) = (isinma, yeni.Kilo, yeni.Tekrar, yeni.Saniye, onayAni);
        if (kiloDegisti && !antrenman.Bitti)
        {
            foreach (var sonraki in satir.Setler.Where(s => s.Isinma == set.Isinma && s.Sira > set.Sira && s.OnayAni is null))
                sonraki.Kilo = set.Kilo;
        }

        await db.SaveChangesAsync(ct);
        return Sonuc.Tamam;
    }

    public static async Task SetSilAsync(AppDbContext db, AntrenmanSeti set, CancellationToken ct)
    {
        db.AntrenmanSetleri.Remove(set);
        await SilmeyiKaydetAsync(db, ct);
    }

    // One weight for the working sets that are not confirmed yet: what a suggestion applies.
    public static async Task<Sonuc> KalanKiloAsync(AppDbContext db, AntrenmanHareketi satir, decimal kilo, CancellationToken ct)
    {
        if (kilo < 0 || kilo > SporSinirlari.EnCokKilo || !Olcum.Ondalik.EnCokIkiHane(kilo))
            return Sonuc.Gecersiz("kilo", "Kilo 0 ile 1000 arasında, en çok iki ondalıklı olmalı.");

        foreach (var s in satir.Setler.Where(s => !s.Isinma && s.OnayAni is null))
            s.Kilo = kilo;
        await db.SaveChangesAsync(ct);
        return Sonuc.Tamam;
    }

    // The workout itself

    public static async Task<Sonuc> GuncelleAsync(
        AppDbContext db, TimeProvider time, Antrenman antrenman, AntrenmanGuncelleDto dto, CancellationToken ct)
    {
        if (dto.Gun is not { } gun)
            return Sonuc.Gecersiz("gun", "Gün zorunlu.");
        if (gun > Bugun(time))
            return Sonuc.Gecersiz("gun", "Gelecek bir güne antrenman yazılamaz.");
        if (dto.Baslangic is { } bas && dto.Bitis is { } son && son < bas)
            return Sonuc.Gecersiz("bitis", "Bitiş, başlangıçtan önce olamaz.");
        // A time ahead of now would drop the workout out of "last time" and the suggestion.
        if (Gelecekte(time, dto.Baslangic))
            return Sonuc.Gecersiz("baslangic", "Başlangıç anı gelecekte olamaz.");
        if (Gelecekte(time, dto.Bitis))
            return Sonuc.Gecersiz("bitis", "Bitiş anı gelecekte olamaz.");
        if (dto.Not is { Length: > 500 })
            return Sonuc.Gecersiz("not", "Not en çok 500 karakter olabilir.");

        antrenman.Gun = gun;
        antrenman.Baslangic = dto.Baslangic?.ToUniversalTime();
        antrenman.Bitis = antrenman.Bitti ? dto.Bitis?.ToUniversalTime() : null;
        antrenman.Not = string.IsNullOrWhiteSpace(dto.Not) ? null : dto.Not.Trim();
        await db.SaveChangesAsync(ct);
        return Sonuc.Tamam;
    }

    public static async Task SilAsync(AppDbContext db, Antrenman antrenman, CancellationToken ct)
    {
        db.Antrenmanlar.Remove(antrenman);
        await SilmeyiKaydetAsync(db, ct);
    }

    // The same button pressed twice: the other request deleted the row first, which is what was asked.
    private static async Task SilmeyiKaydetAsync(AppDbContext db, CancellationToken ct)
    {
        try
        {
            await db.SaveChangesAsync(ct);
        }
        catch (DbUpdateConcurrencyException)
        {
            db.ChangeTracker.Clear();
        }
    }

    // Whether the exercises or set counts differ from the planned day as it is now. Skipping one is not a change.
    public static bool YapiDegisti(Antrenman antrenman, AntrenmanGunu gun) => SporHesap.YapiDegisti(
        gun.Hareketler.Where(h => h.Hareket?.Arsivlendi != true).Select(h => (h.HareketId, h.SetSayisi, h.IsinmaSayisi)),
        antrenman.Hareketler.Where(h => !h.Atlandi)
            .Select(h => (h.HareketId, h.Setler.Count(s => !s.Isinma), h.Setler.Count(s => s.Isinma)))
            .Where(h => h.Item2 + h.Item3 > 0),
        antrenman.Hareketler.Where(h => h.Atlandi).Select(h => h.HareketId));

    public static Task<AntrenmanGunu?> SablonAsync(AppDbContext db, Guid? gunId, CancellationToken ct) =>
        gunId is null
            ? Task.FromResult<AntrenmanGunu?>(null)
            : db.AntrenmanGunleri
                .Include(g => g.Hareketler).ThenInclude(h => h.Hareket)
                .FirstOrDefaultAsync(g => g.Id == gunId, ct);

    // Keeps the confirmed sets and closes the workout; without one, nothing is kept. Finishing twice changes nothing.
    public static async Task<(Sonuc Sonuc, bool Kaydedildi, int AtilanSet, bool GunGuncellendi)> BitirAsync(
        AppDbContext db, TimeProvider time, Antrenman antrenman, BitirDto dto, CancellationToken ct)
    {
        if (antrenman.Bitti)
            return (Sonuc.Tamam, true, 0, false);

        var simdi = time.GetUtcNow();
        var an = dto.An?.ToUniversalTime() ?? simdi;
        if (Gelecekte(time, an))
            return (Sonuc.Gecersiz("an", "Bitiş anı gelecekte olamaz."), false, 0, false);

        var atilan = antrenman.Hareketler.Where(h => !h.Atlandi).Sum(h => h.Setler.Count(s => s.OnayAni is null));
        if (!antrenman.Hareketler.Any(h => h.Setler.Any(s => s.OnayAni is not null)))
        {
            await SilAsync(db, antrenman, ct);
            return (Sonuc.Tamam, false, atilan, false);
        }

        var id = antrenman.Id;
        var guncellendi = await KapatAsync(db, antrenman, an, dto.GunuGuncelle, ct);
        try
        {
            await db.SaveChangesAsync(ct);
        }
        catch (DbUpdateConcurrencyException)
        {
            // "Finish" pressed twice at once: the other request closed it (or a set went at the same moment, and it is still open).
            db.ChangeTracker.Clear();
            return await db.Antrenmanlar.AnyAsync(a => a.Id == id && !a.Bitti, ct)
                ? (Sonuc.Catisma("Antrenman bu sırada değişti; yeniden bitir."), false, 0, false)
                : (Sonuc.Tamam, await db.Antrenmanlar.AnyAsync(a => a.Id == id, ct), 0, false);
        }

        return (Sonuc.Tamam, true, atilan, guncellendi);
    }

    // Closes a tracked workout that has confirmed sets, without saving: the planned day is rewritten if asked (from the whole
    // plan, before the unconfirmed sets go), then only what was done stays. Returns whether the day changed.
    private static async Task<bool> KapatAsync(
        AppDbContext db, Antrenman antrenman, DateTimeOffset an, bool gunuGuncelle, CancellationToken ct)
    {
        var guncellendi = false;
        if (gunuGuncelle && await SablonAsync(db, antrenman.GunId, ct) is { } gun && YapiDegisti(antrenman, gun))
        {
            GunuYaz(db, gun, antrenman.Hareketler.OrderBy(h => h.Sira).ToList());
            guncellendi = true;
        }

        var setler = antrenman.Hareketler.SelectMany(h => h.Setler).ToList();
        var sonOnay = setler.Max(s => s.OnayAni)!.Value;
        db.AntrenmanSetleri.RemoveRange(setler.Where(s => s.OnayAni is null));
        db.AntrenmanHareketleri.RemoveRange(antrenman.Hareketler.Where(h => h.Setler.All(s => s.OnayAni is null)));

        antrenman.Bitti = true;
        // A past workout written down without a start gets no invented end.
        if (antrenman.Baslangic is { } basla)
        {
            var bitis = SporHesap.BitisAni(an, sonOnay);
            antrenman.Bitis = bitis < basla ? basla : bitis;
        }

        return guncellendi;
    }

    // The day takes the exercises and set counts of the workout; targets it already has for an exercise stay. What was only
    // left out today (skipped, or archived and so never started) stays in the day as it was, at its old place.
    private static void GunuYaz(AppDbContext db, AntrenmanGunu gun, List<AntrenmanHareketi> satirlar)
    {
        var eskiler = gun.Hareketler.OrderBy(h => h.Sira).ToList();
        var yeniler = GunSatirlari(gun.Id, satirlar, eskiler);
        var atlanan = satirlar.Where(h => h.Atlandi).Select(h => (h.HareketId, SatirNo(satirlar, h))).ToHashSet();
        for (var i = 0; i < eskiler.Count; i++)
        {
            var eski = eskiler[i];
            var kalir = eski.Hareket?.Arsivlendi == true || atlanan.Contains((eski.HareketId, eskiler.Take(i).Count(e => e.HareketId == eski.HareketId)));
            // Skipped and added again: the new row already stands for it.
            if (!kalir || yeniler.Count(y => y.HareketId == eski.HareketId) >= eskiler.Count(e => e.HareketId == eski.HareketId))
                continue;

            yeniler.Insert(Math.Min(i, yeniler.Count), new GunHareketi
            {
                GunId = gun.Id, HareketId = eski.HareketId, SetSayisi = eski.SetSayisi, TekrarAlt = eski.TekrarAlt,
                TekrarUst = eski.TekrarUst, IsinmaSayisi = eski.IsinmaSayisi,
            });
        }

        for (var i = 0; i < yeniler.Count; i++)
            yeniler[i].Sira = i + 1;
        db.GunHareketleri.RemoveRange(eskiler);
        db.GunHareketleri.AddRange(yeniler);
    }

    private static List<GunHareketi> GunSatirlari(Guid gunId, List<AntrenmanHareketi> satirlar, List<GunHareketi> eskiler)
    {
        var sonuc = new List<GunHareketi>();
        foreach (var h in satirlar.Where(h => !h.Atlandi))
        {
            var calisma = h.Setler.Count(s => !s.Isinma);
            if (calisma == 0)
                continue;

            var ayniHareket = eskiler.Where(e => e.HareketId == h.HareketId).ToList();
            var eski = ayniHareket.ElementAtOrDefault(SatirNo(satirlar, h)) ?? ayniHareket.FirstOrDefault();
            var sure = h.Hareket!.Tur == HareketTuru.Sure;
            var sinir = sure ? SporSinirlari.EnCokSaniye : SporSinirlari.EnCokHedefTekrar;
            // Without a target (an exercise added by hand) it is read off the sets.
            var yapilan = h.Setler.Where(s => !s.Isinma).Select(s => sure ? s.Saniye : s.Tekrar).Where(x => x is not null).ToList();
            var alt = Math.Clamp(eski?.TekrarAlt ?? h.TekrarAlt ?? yapilan.Min() ?? (sure ? 30 : 8), 1, sinir);
            var ust = Math.Clamp(eski?.TekrarUst ?? h.TekrarUst ?? yapilan.Max() ?? (sure ? 60 : 12), alt, sinir);
            sonuc.Add(new GunHareketi
            {
                GunId = gunId, HareketId = h.HareketId, Sira = sonuc.Count + 1,
                SetSayisi = Math.Min(calisma, SporSinirlari.EnCokSet),
                IsinmaSayisi = Math.Min(h.Setler.Count(s => s.Isinma), SporSinirlari.EnCokIsinma),
                TekrarAlt = alt, TekrarUst = ust,
            });
        }

        return sonuc;
    }

    // A new planned day made from a workout.
    public static async Task<(Sonuc Sonuc, Guid Id)> GunOlarakKaydetAsync(
        AppDbContext db, Antrenman antrenman, string ad, CancellationToken ct)
    {
        ad = (ad ?? "").Trim();
        if (ad.Length == 0)
            return (Sonuc.Gecersiz("ad", "Ad zorunlu."), default);
        if (ad.Length > 60)
            return (Sonuc.Gecersiz("ad", "Ad en çok 60 karakter olabilir."), default);

        var gun = new AntrenmanGunu { Ad = ad, Sira = 1 + (await db.AntrenmanGunleri.MaxAsync(g => (int?)g.Sira, ct) ?? 0) };
        gun.Hareketler = GunSatirlari(gun.Id, antrenman.Hareketler.OrderBy(h => h.Sira).ToList(), []);
        if (gun.Hareketler.Count == 0)
            return (Sonuc.Gecersiz("ad", "Antrenmanda güne yazılacak set yok."), default);

        db.AntrenmanGunleri.Add(gun);
        await db.SaveChangesAsync(ct);
        return (Sonuc.Tamam, gun.Id);
    }
}
