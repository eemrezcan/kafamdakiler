using Kafamdakiler.Beyin;
using Kafamdakiler.Data;
using Kafamdakiler.Hatirlaticilar;
using Microsoft.EntityFrameworkCore;
using static Kafamdakiler.Aliskanliklar.AliskanlikEndpoints;
using static Kafamdakiler.Yapilacaklar.GunEndpoints;

namespace Kafamdakiler.Yapilacaklar;

// The writes of the day view (K-0024, §1.1, §2, §4; K-0040/m05). A to-do is a row of the app's own database; only a to-do that is tied to a
// brain task reaches the brain, and only to finish that task (K-0037/m01). The reminder rules (HatirlaticiIslemleri) and the chain between
// reminders and what they are tied to (HatirlaticiZinciri) are the ones the rest of the app uses. The endpoint has checked the permissions already.
public partial class GunIslemleri(
    AppDbContext db, BeyinIstemcisi beyin, GunGorunumuServisi gunServisi, HatirlaticiZinciriServisi zincir, HatirlaticiAyari ayar,
    TimeProvider saat, ILogger<GunIslemleri> log)
{
    public const int EnUzunBaslik = 200;

    // "Yaptım" on any item of the list. `onek` is m (a to-do), g (a task) or h (a reminder). A refusal is a YazmaYaniti (400/404/409) that is
    // not kept under an Idempotency-Key; what was written is a 200.
    //
    // A to-do is marked done first and kept so: when the task it is tied to cannot be finished in the brain (no brain, a refusal, no answer),
    // the answer says so in `ZincirHatasi` and nothing is undone.
    public async Task<YazmaYaniti> YaptimAsync(
        DateOnly gun, char onek, string deger, string kimlik, bool geri, Guid? kullaniciId, CancellationToken ct, int? sureDk = null, TikSecimi? secim = null)
    {
        var simdi = saat.GetUtcNow();
        // "Bugünlük" only changes something for an item that hangs on a task; for any other it is a plain tick.
        if (secim == TikSecimi.Bugunluk && !geri && await BugunlukKapatAsync(gun, onek, deger, sureDk, ct) is { } bugunluk)
            return bugunluk;

        switch (onek)
        {
            case 'm':
            {
                if (await YapilacakBulAsync(deger, ct) is not { } y)
                    return YapilacakYok;

                if (geri && y.GunlukKapanis is not null)
                    return await BugunlukGeriAlAsync(y, ct);

                if (geri)
                {
                    // Taking it back opens the to-do again. A task that the tick finished stays finished (the brain has no way back here),
                    // and the reminders are left as they are.
                    if (y.Durum == YapilacakDurumu.Yapildi)
                    {
                        y.Durum = YapilacakDurumu.Acik;
                        y.YapilmaAni = null;
                        y.UpdatedAt = simdi;
                        await db.SaveChangesAsync(ct);
                    }

                    return YazmaYaniti.Tamam(new YaptimYanitiDto(await OgeAsync(y, ct), [], null));
                }

                if (y.Durum == YapilacakDurumu.Yapildi)
                {
                    // Ticking twice changes nothing, but a real time given now is kept.
                    if (sureDk is not null)
                    {
                        y.GercekSureDk = sureDk;
                        y.UpdatedAt = simdi;
                        await db.SaveChangesAsync(ct);
                    }

                    return YazmaYaniti.Tamam(new YaptimYanitiDto(await OgeAsync(y, ct), [], null));
                }

                y.Durum = YapilacakDurumu.Yapildi;
                y.YapilmaAni = simdi;
                y.UpdatedAt = simdi;
                if (sureDk is not null)
                    y.GercekSureDk = sureDk;
                await db.SaveChangesAsync(ct);

                var gorevKapandi = false;
                string? gorevHatasi = null;
                if (y.GorevKimligi is { } gorev)
                {
                    var bitti = await BeyinYazma.GorevBitir(gorev, beyin, log, saat, ct);
                    gorevKapandi = bitti.Basarili;
                    if (!bitti.Basarili)
                        gorevHatasi = HatirlaticiZinciriServisi.BeyinHatasi(bitti, "Bağlı görev bitirilemedi");
                }

                // The reminders tied to the to-do go quiet; the ones tied to the task too, when the task is finished.
                var zincirSonucu = await HatirlaticiZinciri.YapilacakYapildiAsync(db, y, gorevKapandi, ayar.VarsayilanSaat, simdi, log, ct);
                return YazmaYaniti.Tamam(new YaptimYanitiDto(await OgeAsync(y, ct), zincirSonucu.Kimlikler, gorevHatasi ?? zincirSonucu.Hata));
            }

            case 'g':
            {
                // The task leaves the open list once it is finished, so what the person saw is read first and marked done.
                var onceki = await OgeAlAsync(gun, kimlik, kullaniciId, () => null, ct);
                var yanit = await BeyinYazma.GorevBitir(deger, beyin, log, saat, ct);
                if (!yanit.Basarili)
                    return yanit;

                // The to-dos tied to the task are done with it.
                var bagli = await db.Yapilacaklar.Where(y => y.GorevKimligi == deger && y.Durum == YapilacakDurumu.Acik).ToListAsync(ct);
                foreach (var y in bagli)
                {
                    y.Durum = YapilacakDurumu.Yapildi;
                    y.YapilmaAni = simdi;
                    y.UpdatedAt = simdi;
                }

                var zincirSonucu = await HatirlaticiZinciri.GorevBitirildiAsync(db, deger, ayar.VarsayilanSaat, simdi, log, ct);
                var oge = (onceki ?? GorevOgesi(kimlik, deger, gun)) with { Durum = YapilacakDurumu.Yapildi };
                return YazmaYaniti.Tamam(new YaptimYanitiDto(oge, zincirSonucu.Kimlikler, zincirSonucu.Hata));
            }

            default:
            {
                var h = await db.Hatirlaticilar.FindAsync([Guid.Parse(deger)], ct);
                if (h is null)
                    return YazmaYaniti.Red(StatusCodes.Status404NotFound, "Bulunamadı", "Hatırlatıcı bulunamadı.");

                if (geri)
                {
                    // Only a closed one-off can be opened again: a repeating reminder has already moved on to its next turn.
                    if (h is not { Durum: HatirlaticiDurumu.Tamam, Tekrar: Tekrar.Yok })
                        return YazmaYaniti.Red(StatusCodes.Status409Conflict, "Hatırlatıcı geri alınamaz", "Yalnız tamamlanmış tek seferlik hatırlatıcı yeniden açılır.");

                    h.Durum = HatirlaticiDurumu.Acik;
                    // The weekly summary counted that "yaptım"; it no longer stands.
                    var olay = await db.HatirlaticiOlaylari.Where(o => o.HatirlaticiId == h.Id && o.Tur == HatirlaticiOlayTuru.Yapildi)
                        .OrderByDescending(o => o.Zaman).FirstOrDefaultAsync(ct);
                    if (olay is not null)
                        db.HatirlaticiOlaylari.Remove(olay);
                    await db.SaveChangesAsync(ct);
                    return YazmaYaniti.Tamam(new YaptimYanitiDto(
                        await OgeAlAsync(gun, kimlik, kullaniciId, () => HatirlaticidanOge(h, YapilacakDurumu.Acik, gun), ct), [], null));
                }

                // The turn that is being done, read before the reminder moves on to the next one.
                var hedefAn = h.EtkinAn;
                var sonuc = HatirlaticiIslemleri.Yaptim(db, h, ayar.VarsayilanSaat, simdi);
                if (!sonuc.Basarili)
                    return sonuc.Alan is null
                        ? YazmaYaniti.Red(StatusCodes.Status409Conflict, "Çakışma", sonuc.Mesaj!)
                        : YazmaYaniti.Sorun(sonuc.Alan, sonuc.Mesaj!);

                // The reminder is saved first: a failed step of the chain does not undo it.
                await db.SaveChangesAsync(ct);
                var zincirSonucu = await zincir.HatirlaticiYapildiAsync(h, hedefAn, ct);
                var oge = await OgeAlAsync(gun, kimlik, kullaniciId, () => HatirlaticidanOge(h, YapilacakDurumu.Yapildi, gun), ct);
                return YazmaYaniti.Tamam(new YaptimYanitiDto(oge, zincirSonucu.Kimlikler, zincirSonucu.Hata));
            }
        }
    }

    // Carry an item to another day (E2), the next one unless `hedefGun` says otherwise. A to-do moves to the day (it keeps its id, its
    // reminder and its task link); a task that has no to-do gets one on that day (as "bugüne çek" does); a reminder is snoozed to tomorrow
    // (its own "yarin"). The answer is the item as it is on its new day.
    public async Task<YazmaYaniti> DevretAsync(
        DateOnly gun, char onek, string deger, string kimlik, Guid? kullaniciId, CancellationToken ct, DateOnly? hedefGun = null)
    {
        var simdi = saat.GetUtcNow();
        switch (onek)
        {
            case 'm':
            {
                if (await YapilacakBulAsync(deger, ct) is not { } y)
                    return YapilacakYok;
                if (y.Durum == YapilacakDurumu.Yapildi)
                    return YazmaYaniti.Red(StatusCodes.Status409Conflict, "Devredilemez", "Biten yapılacak başka güne devredilmez.");

                var hedef = hedefGun ?? gun.AddDays(1);
                if (HedefGunDenetle(hedef) is { } hata)
                    return hata;
                if (hedef == y.Gun)
                    return YazmaYaniti.Sorun("gun", "Yapılacak zaten o günde.");

                await GuneTasiAsync(y, hedef, simdi, ct);
                return YazmaYaniti.Tamam(new DevretYanitiDto(await OgeAsync(y, ct)));
            }

            case 'g':
            {
                var hedef = hedefGun ?? gun.AddDays(1);
                if (HedefGunDenetle(hedef) is { } hata)
                    return hata;

                var yanit = await GorevdenYapilacakAsync(deger, hedef, null, null, null, ct);
                return yanit.Basarili ? YazmaYaniti.Tamam(new DevretYanitiDto((YapilacakDto)yanit.Veri!)) : yanit;
            }

            default:
            {
                var h = await db.Hatirlaticilar.FindAsync([Guid.Parse(deger)], ct);
                if (h is null)
                    return YazmaYaniti.Red(StatusCodes.Status404NotFound, "Bulunamadı", "Hatırlatıcı bulunamadı.");

                var sonuc = HatirlaticiIslemleri.Ertele(db, h, "yarin", ayar.VarsayilanSaat, simdi);
                if (!sonuc.Basarili)
                    return sonuc.Alan is null
                        ? YazmaYaniti.Red(StatusCodes.Status409Conflict, "Çakışma", sonuc.Mesaj!)
                        : YazmaYaniti.Sorun(sonuc.Alan, sonuc.Mesaj!);

                await db.SaveChangesAsync(ct);
                var yeniGun = GunSiniri.Bugun(h.EtkinAn);
                var oge = await OgeAlAsync(yeniGun, kimlik, kullaniciId, () => HatirlaticidanOge(h, YapilacakDurumu.Acik, yeniGun), ct);
                return YazmaYaniti.Tamam(new DevretYanitiDto(oge));
            }
        }
    }

    // "Bugüne al" on a leftover of an earlier day: the to-do moves to `bugun` (the day of the list that shows it).
    public async Task<YazmaYaniti> DundenAlAsync(DateOnly bugun, string yapilacakId, CancellationToken ct)
    {
        if (await YapilacakBulAsync(yapilacakId, ct) is not { } y)
            return YapilacakYok;
        if (y.Durum == YapilacakDurumu.Yapildi)
            return YazmaYaniti.Red(StatusCodes.Status409Conflict, "Devredilemez", "Biten yapılacak başka güne devredilmez.");

        if (y.Gun != bugun)
            await GuneTasiAsync(y, bugun, saat.GetUtcNow(), ct);
        return YazmaYaniti.Tamam(new DevretYanitiDto(await OgeAsync(y, ct)));
    }

    // A new to-do (§4) on `gun`, and the reminder when the body has one, tied to it. Both are written together or not at all.
    public async Task<YazmaYaniti> OgeEkleAsync(DateOnly gun, YeniOgeGirdisi girdi, Guid? kullaniciId, CancellationToken ct)
    {
        if (BaslikDenetle(girdi.Baslik, out var baslik) is { } baslikHatasi)
            return baslikHatasi;
        if (girdi.TahminKimden is not null && girdi.TahminDk is null)
            return YazmaYaniti.Sorun("tahminKimden", "Tahmin verilmeden kimin verdiği yazılamaz.");

        var proje = string.IsNullOrWhiteSpace(girdi.Proje) ? null : girdi.Proje.Trim();
        var gorevKimligi = string.IsNullOrWhiteSpace(girdi.GorevKimligi) ? null : girdi.GorevKimligi.Trim();
        AcikGorevDto? gorev = null;
        if (gorevKimligi is not null)
        {
            var bulunan = await GorevBulAsync(gorevKimligi, ct);
            if (bulunan.Hata is not null)
                return bulunan.Hata;

            gorev = bulunan.Gorev;
            proje ??= gorev!.Proje ?? gorev.Alan;
        }

        var simdi = saat.GetUtcNow();
        var y = YeniYapilacak(
            gun, baslik!, girdi.Saat, girdi.TahminDk, girdi.TahminKimden, proje, gorevKimligi, await SiradakiSiraAsync(gun, ct), simdi,
            girdi.Oncelik ?? (gorev is null ? Oncelik.Normal : OncelikYardimcisi.Beyinden(gorev.Oncelik)));
        db.Yapilacaklar.Add(y);
        if (girdi.Hatirlatici is { } hatirlatici)
        {
            var yaz = new HatirlaticiYazDto
            {
                Baslik = baslik!,
                Tur = HatirlaticiTuru.Gorev,
                Gun = gun,
                // The hour of the form is the reminder's when the reminder has none of its own.
                Saat = hatirlatici.Saat ?? girdi.Saat,
                Tekrar = hatirlatici.Tekrar,
                Gunler = hatirlatici.Gunler,
                Acil = hatirlatici.Acil,
                Israrli = hatirlatici.Israrli,
                OnceGun = hatirlatici.OnceGun,
                MaddeId = y.Id.ToString(),
                MaddeTarihi = gun,
                GorevKimligi = gorevKimligi,
            };
            var h = new Hatirlatici();
            HatirlaticiIslemleri.Uygula(h, yaz, ayar.VarsayilanSaat, simdi);
            db.Hatirlaticilar.Add(h);
        }

        await db.SaveChangesAsync(ct);
        return YazmaYaniti.Tamam(await OgeAsync(y, ct));
    }

    // Editing a to-do (PUT): the title, the hour, the estimate, the project and the real time are replaced as given.
    public async Task<YazmaYaniti> DuzenleAsync(string yapilacakId, DuzenleGirdisi girdi, CancellationToken ct)
    {
        if (await YapilacakBulAsync(yapilacakId, ct) is not { } y)
            return YapilacakYok;
        if (BaslikDenetle(girdi.Baslik, out var baslik) is { } baslikHatasi)
            return baslikHatasi;

        if (girdi.TahminDk != y.TahminDk)
        {
            // The estimate is the person's own once they change it.
            y.TahminDk = girdi.TahminDk;
            y.TahminKimden = girdi.TahminDk is null ? null : TahminKimden.Kisi;
        }

        y.Baslik = baslik!;
        if (girdi.Oncelik is { } oncelik)
            y.Oncelik = oncelik;
        y.Saat = girdi.Saat;
        y.GercekSureDk = girdi.SureDk;
        y.Proje = string.IsNullOrWhiteSpace(girdi.Proje) ? null : girdi.Proje.Trim();
        y.UpdatedAt = saat.GetUtcNow();
        await db.SaveChangesAsync(ct);
        return YazmaYaniti.Tamam(await OgeAsync(y, ct));
    }

    // The order of the day's to-dos in one call (drag to reorder). Every id must be a to-do of `gun`; the ones named take the places 0..n-1 in
    // the order given and the day's others follow in their old order. Nothing is written when one id is wrong. The answer is the day's to-dos
    // as the list shows them.
    public async Task<YazmaYaniti> SiralaAsync(DateOnly gun, SiraGirdisi girdi, Guid? kullaniciId, CancellationToken ct)
    {
        var idler = new List<Guid>();
        foreach (var kimlik in girdi.Kimlikler!)
        {
            if (YapilacakKimligi(kimlik) is not { } parca)
                return YazmaYaniti.Sorun("kimlikler", $"'{kimlik}' m:<yapılacak> biçiminde olmalı.");
            idler.Add(Guid.Parse(parca.Deger));
        }

        if (idler.Distinct().Count() != idler.Count)
            return YazmaYaniti.Sorun("kimlikler", "Bir kimlik iki kez verilemez.");

        var gununkiler = await db.Yapilacaklar.Where(y => y.Gun == gun).OrderBy(y => y.Sira).ThenBy(y => y.CreatedAt).ThenBy(y => y.Id).ToListAsync(ct);
        var bilinen = gununkiler.ToDictionary(y => y.Id);
        if (idler.FirstOrDefault(id => !bilinen.ContainsKey(id)) is { } yok && yok != Guid.Empty)
            return YazmaYaniti.Red(StatusCodes.Status404NotFound, "Bulunamadı", $"Yapılacak o günün listesinde yok ({yok}).");

        var simdi = saat.GetUtcNow();
        var sira = 0;
        foreach (var id in idler)
            Yerlestir(bilinen[id]);
        foreach (var y in gununkiler.Where(y => !idler.Contains(y.Id)))
            Yerlestir(y);

        void Yerlestir(Yapilacak y)
        {
            if (y.Sira != sira)
            {
                y.Sira = sira;
                y.UpdatedAt = simdi;
            }

            sira++;
        }

        await db.SaveChangesAsync(ct);
        var gorunum = await gunServisi.GetirAsync(gun, kullaniciId, ct);
        return YazmaYaniti.Tamam(gorunum.Ogeler.Where(o => o.Tur == YapilacakTuru.Plan).ToList());
    }

    private static GunEndpoints.KimlikParcasi? YapilacakKimligi(string kimlik) => GunEndpoints.YapilacakKimligi(kimlik);

    // Deleting a to-do: its reminders go with it (a reminder is a property of the item it is about, K-0037). The brain task it was tied to is left alone.
    public async Task<YazmaYaniti> SilAsync(string yapilacakId, CancellationToken ct)
    {
        if (await YapilacakBulAsync(yapilacakId, ct) is not { } y)
            return YapilacakYok;

        var maddeId = y.Id.ToString();
        db.Hatirlaticilar.RemoveRange(await db.Hatirlaticilar.Where(h => h.MaddeId == maddeId).ToListAsync(ct));
        db.Yapilacaklar.Remove(y);
        await db.SaveChangesAsync(ct);
        return YazmaYaniti.Tamam(new SilindiDto(y.Id.ToString()));
    }

    // "Bugüne çek": the task becomes a to-do of `gun`, tied to it, titled like the task. When it already has an open to-do on that day, that
    // one is the answer (tapping twice makes one).
    public Task<YazmaYaniti> BugunCekAsync(DateOnly gun, BugunCekGirdisi girdi, CancellationToken ct) =>
        GorevdenYapilacakAsync(girdi.GorevKimligi!.Trim(), gun, girdi.Saat, girdi.TahminDk, girdi.Oncelik, ct);

    // "Görev ekle", and with `BugunAl` the new task goes on that day too. A task whose day has come is on the list by itself, so nothing is
    // added for it. The task stays written when the day cannot take it: the answer then says so in `BugunHatasi`.
    public async Task<YazmaYaniti> GorevEkleAsync(GorevEkleGirdi girdi, CancellationToken ct)
    {
        var yanit = await BeyinYazma.GorevEkle(girdi, beyin, log, ct);
        if (!yanit.Basarili || yanit.Veri is not GorevEklendiDto eklenen || string.IsNullOrWhiteSpace(girdi.BugunAl))
            return yanit;

        _ = BeyinYazma.TarihDenetle(girdi.BugunAl.Trim(), out var gun);
        if (!string.IsNullOrWhiteSpace(girdi.Bitis) && BeyinYazma.TarihDenetle(girdi.Bitis.Trim(), out var bitis) is null && bitis <= gun)
            return yanit;

        try
        {
            var cekilen = await BugunCekAsync(gun, new BugunCekGirdisi { GorevKimligi = eklenen.Kimlik }, ct);
            if (cekilen.Basarili)
                return yanit;
        }
        catch (Exception e) when (e is DbUpdateException or InvalidOperationException)
        {
            log.LogWarning(e, "A new task could not be put on its day");
        }

        return YazmaYaniti.Tamam(eklenen with { BugunHatasi = "Görev eklendi ama Bugün'e alınamadı. İşler ekranından “Bugüne al” ile tekrar dene." });
    }

    private async Task<YazmaYaniti> GorevdenYapilacakAsync(string gorevKimligi, DateOnly gun, TimeOnly? yapilacakSaati, int? tahminDk, Oncelik? oncelik, CancellationToken ct)
    {
        var bulunan = await GorevBulAsync(gorevKimligi, ct);
        if (bulunan.Hata is not null)
            return bulunan.Hata;

        var mevcut = await db.Yapilacaklar.FirstOrDefaultAsync(y => y.Gun == gun && y.GorevKimligi == gorevKimligi && y.Durum == YapilacakDurumu.Acik, ct);
        if (mevcut is not null)
            return YazmaYaniti.Tamam(await OgeAsync(mevcut, ct));

        var gorev = bulunan.Gorev!;
        var y = YeniYapilacak(
            gun, Kisalt(gorev.Baslik, EnUzunBaslik), yapilacakSaati, tahminDk, tahminDk is null ? null : TahminKimden.Kisi, gorev.Proje ?? gorev.Alan,
            gorevKimligi, await SiradakiSiraAsync(gun, ct), saat.GetUtcNow(), oncelik ?? OncelikYardimcisi.Beyinden(gorev.Oncelik));
        db.Yapilacaklar.Add(y);
        await db.SaveChangesAsync(ct);
        return YazmaYaniti.Tamam(await OgeAsync(y, ct));
    }

    // The reminder of an item (§2): POST sets it up.
    public async Task<IResult> HatirlaticiKurAsync(DateOnly gun, string kimlik, KimlikParcasi parca, OgeHatirlaticiDto dto, Guid? kullaniciId, CancellationToken ct)
    {
        var bulunan = await OgeBulAsync(gun, kimlik, parca, kullaniciId, ct);
        if (bulunan.Hata is not null)
            return bulunan.Hata;

        if (await Hatirlaticilari(parca).AnyAsync(h => h.Durum == HatirlaticiDurumu.Acik, ct))
            return Cakisma("Bu öğenin zaten bir hatırlatıcısı var; değiştirmek için PUT, kaldırmak için DELETE kullan.");

        var oge = bulunan.Oge!;
        var yapilacak = parca.Onek == 'm';
        var yaz = new HatirlaticiYazDto
        {
            Baslik = Kisalt(oge.Baslik, 200),
            Tur = HatirlaticiTuru.Gorev,
            Gun = gun,
            Saat = dto.Saat,
            Tekrar = dto.Tekrar,
            Gunler = dto.Gunler,
            Acil = dto.Acil,
            Israrli = dto.Israrli,
            OnceGun = dto.OnceGun,
            // A to-do is named by its Guid; a task by its slug (a to-do that is tied to a task carries both).
            MaddeId = yapilacak ? parca.Deger : null,
            MaddeTarihi = yapilacak ? oge.Tarih : null,
            GorevKimligi = yapilacak ? oge.GorevKimligi : parca.Deger,
        };
        var simdi = saat.GetUtcNow();
        var h = new Hatirlatici();
        HatirlaticiIslemleri.Uygula(h, yaz, ayar.VarsayilanSaat, simdi);
        db.Hatirlaticilar.Add(h);
        await db.SaveChangesAsync(ct);
        return Results.Created($"/api/hatirlaticilar/{h.Id}", HatirlaticiIslemleri.DtoYap(h, simdi));
    }

    // PUT: the open reminder of the item gets the new rule (its title and its link stay; a snooze is cleared, as when a reminder is edited).
    public async Task<IResult> HatirlaticiDegistirAsync(DateOnly gun, KimlikParcasi parca, OgeHatirlaticiDto dto, CancellationToken ct)
    {
        var h = await Hatirlaticilari(parca).Where(x => x.Durum == HatirlaticiDurumu.Acik).OrderBy(x => x.SonrakiAn).FirstOrDefaultAsync(ct);
        if (h is null)
            return Results.NotFound();

        var yaz = new HatirlaticiYazDto
        {
            Baslik = h.Baslik,
            Not = h.Not,
            Tur = h.Tur,
            Kime = h.Kime,
            Gun = h.Gun,
            Saat = dto.Saat,
            Tekrar = dto.Tekrar,
            Gunler = dto.Gunler,
            Acil = dto.Acil,
            Israrli = dto.Israrli,
            IsrarAraligiDakika = h.IsrarAraligiDakika,
            IsrarEnCok = h.IsrarEnCok,
            OnceGun = dto.OnceGun,
            Durum = HatirlaticiDurumu.Acik,
            MaddeId = h.MaddeId,
            MaddeTarihi = h.MaddeTarihi,
            GorevKimligi = h.GorevKimligi,
        };
        var simdi = saat.GetUtcNow();
        HatirlaticiIslemleri.Uygula(h, yaz, ayar.VarsayilanSaat, simdi);
        await db.SaveChangesAsync(ct);
        return Results.Ok(HatirlaticiIslemleri.DtoYap(h, simdi));
    }

    // DELETE: every reminder tied to the item goes (the closed ones too: they would otherwise come back as "the item's reminder").
    public async Task<IResult> HatirlaticiKaldirAsync(DateOnly gun, KimlikParcasi parca, CancellationToken ct)
    {
        var liste = await Hatirlaticilari(parca).ToListAsync(ct);
        if (liste.Count == 0)
            return Results.NotFound();

        db.Hatirlaticilar.RemoveRange(liste);
        await db.SaveChangesAsync(ct);
        return Results.NoContent();
    }

    // The reminders tied to an item, as the day view ties them: a to-do by its Guid, a task by its slug.
    private IQueryable<Hatirlatici> Hatirlaticilari(KimlikParcasi parca)
    {
        var deger = parca.Deger;
        return parca.Onek == 'm'
            ? db.Hatirlaticilar.Where(h => h.Durum != HatirlaticiDurumu.Arsiv && h.MaddeId == deger)
            : db.Hatirlaticilar.Where(h => h.Durum != HatirlaticiDurumu.Arsiv && h.GorevKimligi == deger && h.MaddeId == null);
    }

    private static readonly YazmaYaniti YapilacakYok = YazmaYaniti.Red(StatusCodes.Status404NotFound, "Bulunamadı", "Yapılacak bulunamadı.");

    // The to-do named by a Guid text; null when the text is not a Guid or no such to-do exists (tracked: the caller changes it).
    private async Task<Yapilacak?> YapilacakBulAsync(string kimlik, CancellationToken ct) =>
        Guid.TryParse(kimlik, out var id) ? await db.Yapilacaklar.FirstOrDefaultAsync(y => y.Id == id, ct) : null;

    private async Task<int> SiradakiSiraAsync(DateOnly gun, CancellationToken ct) =>
        (await db.Yapilacaklar.Where(y => y.Gun == gun).MaxAsync(y => (int?)y.Sira, ct) ?? -1) + 1;

    private async Task GuneTasiAsync(Yapilacak y, DateOnly hedef, DateTimeOffset simdi, CancellationToken ct)
    {
        if (hedef > y.Gun)
            y.ErtelemeSayisi++;
        y.Gun = hedef;
        y.Sira = await SiradakiSiraAsync(hedef, ct);
        y.UpdatedAt = simdi;
        await db.SaveChangesAsync(ct);
    }

    internal static Yapilacak YeniYapilacak(
        DateOnly gun, string baslik, TimeOnly? yapilacakSaati, int? tahminDk, TahminKimden? tahminKimden, string? proje, string? gorevKimligi, int sira,
        DateTimeOffset simdi, Oncelik oncelik = Oncelik.Normal) => new()
    {
        Oncelik = oncelik,
        Baslik = baslik,
        Gun = gun,
        Saat = yapilacakSaati,
        TahminDk = tahminDk,
        TahminKimden = tahminDk is null ? null : tahminKimden ?? TahminKimden.Kisi,
        Proje = proje,
        GorevKimligi = gorevKimligi,
        Sira = sira,
        CreatedAt = simdi,
        UpdatedAt = simdi,
    };

    // The title is a line: no control characters, no line breaks.
    private static YazmaYaniti? BaslikDenetle(string? girdi, out string? baslik)
    {
        baslik = girdi?.Trim();
        if (string.IsNullOrEmpty(baslik))
            return YazmaYaniti.Sorun("baslik", "Başlık zorunlu.");
        if (baslik.Length > EnUzunBaslik)
            return YazmaYaniti.Sorun("baslik", $"Başlık en çok {EnUzunBaslik} karakter olabilir.");
        return baslik.Any(c => char.IsControl(c) || c is '\u2028' or '\u2029')
            ? YazmaYaniti.Sorun("baslik", "Başlıkta denetim karakteri ya da satır sonu olamaz.")
            : null;
    }

    private static YazmaYaniti? HedefGunDenetle(DateOnly hedef) =>
        hedef.Year is >= 2000 and <= 2100 ? null : YazmaYaniti.Sorun("gun", "Gün makul bir aralıkta olmalı.");

    // The task, if the API may show it (open, not hidden, not in a closed folder): 404 otherwise, 503 / 502 / 504 when the brain cannot be read.
    private async Task<(YazmaYaniti? Hata, AcikGorevDto? Gorev)> GorevBulAsync(string gorevKimligi, CancellationToken ct)
    {
        var liste = await BeyinOkuma.AcikGorevlerAl(beyin, log, ct);
        if (!liste.Basarili)
            return (YazmaYaniti.Red(liste.Durum, liste.Baslik ?? "Beyin okunamadı", liste.Ayrinti ?? "Görevler beyinden okunamadı."), null);

        return liste.Veri!.FirstOrDefault(g => g.Kimlik == gorevKimligi) is { } gorev
            ? (null, gorev)
            : (YazmaYaniti.Red(StatusCodes.Status404NotFound, "Bulunamadı", "İstenen görev bulunamadı."), null);
    }

    // The item of a task or a reminder as the day shows it, or the answer to give when it cannot be found. A to-do is found by its id.
    private async Task<(YapilacakDto? Oge, IResult? Hata)> OgeBulAsync(DateOnly gun, string kimlik, KimlikParcasi parca, Guid? kullaniciId, CancellationToken ct)
    {
        if (parca.Onek == 'm')
        {
            return await YapilacakBulAsync(parca.Deger, ct) is { } y
                ? (await OgeAsync(y, ct), null)
                : (null, Results.Problem(title: "Bulunamadı", detail: "Yapılacak bulunamadı.", statusCode: StatusCodes.Status404NotFound));
        }

        var gorunum = await gunServisi.GetirAsync(gun, kullaniciId, ct);
        if (gorunum.Ogeler.FirstOrDefault(o => o.Kimlik == kimlik) is { } oge)
            return (oge, null);

        return gorunum.Kaynaklar.Plan switch
        {
            "yok" => (null, Results.Problem(title: "Beyin bağlı değil", detail: "Bu makinede beyin ayarlı değil ya da komutu bulunamadı.", statusCode: StatusCodes.Status503ServiceUnavailable)),
            "okunamadi" => (null, Results.Problem(title: "Beyin cevabı anlaşılamadı", detail: "Görevler okunamadı, biraz sonra tekrar dene.", statusCode: StatusCodes.Status502BadGateway)),
            _ => (null, Results.Problem(title: "Bulunamadı", detail: "Öğe o günün listesinde yok.", statusCode: StatusCodes.Status404NotFound)),
        };
    }

    // The row of a to-do with the reminder that is tied to it (an open one first), as the day shows it.
    private async Task<YapilacakDto> OgeAsync(Yapilacak y, CancellationToken ct)
    {
        var oge = YapilacakYardimcisi.Oge(y);
        var maddeId = y.Id.ToString();
        var gorev = y.GorevKimligi;
        var h = await db.Hatirlaticilar.AsNoTracking()
            .Where(x => x.Durum != HatirlaticiDurumu.Arsiv && (x.MaddeId == maddeId || (gorev != null && x.GorevKimligi == gorev)))
            .OrderBy(x => x.MaddeId == maddeId ? 0 : 1).ThenBy(x => x.Durum == HatirlaticiDurumu.Acik ? 0 : 1).ThenBy(x => x.SonrakiAn)
            .FirstOrDefaultAsync(ct);
        return h is null ? oge : oge with { Saat = oge.Saat ?? YapilacakYardimcisi.HatirlaticiSaati(h), Hatirlatici = YapilacakYardimcisi.Ozet(h) };
    }

    // The item as the day shows it after the write; `yedek` builds it from what the write answered when the day cannot be read or no longer lists it.
    private async Task<YapilacakDto> OgeAlAsync(DateOnly gun, string kimlik, Guid? kullaniciId, Func<YapilacakDto?> yedek, CancellationToken ct)
    {
        try
        {
            var gorunum = await gunServisi.GetirAsync(gun, kullaniciId, ct);
            if (gorunum.Ogeler.FirstOrDefault(o => o.Kimlik == kimlik) is { } oge)
                return oge;
        }
        catch (Exception e) when (e is not OperationCanceledException)
        {
            // The write has happened: a view that cannot be built must not turn it into an error.
            log.LogWarning(e, "The day view could not be read after a write ({Kimlik})", kimlik);
        }

        return yedek()!;
    }

    private static YapilacakDto GorevOgesi(string kimlik, string slug, DateOnly tarih) => new(
        kimlik, YapilacakTuru.Gorev, slug, null, null, false, null, null, YapilacakDurumu.Acik, null, null, null, null, null,
        null, slug, null, null, null, tarih);

    private static YapilacakDto HatirlaticidanOge(Hatirlatici h, YapilacakDurumu durum, DateOnly tarih) => new(
        $"h:{h.Id}", YapilacakTuru.Hatirlatici, h.Baslik, YapilacakYardimcisi.HatirlaticiSaati(h), null, false, null, null, durum, null, null, null, null,
        YapilacakYardimcisi.Ozet(h), h.MaddeId, h.GorevKimligi, h.Id, null, null, tarih);

    private static string Kisalt(string metin, int enUzun) => metin.Length <= enUzun ? metin : metin[..enUzun].TrimEnd();
}
