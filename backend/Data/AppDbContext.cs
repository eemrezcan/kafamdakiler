using Kafamdakiler.Aliskanliklar;
using Kafamdakiler.Asistan;
using Kafamdakiler.Ayarlar;
using Kafamdakiler.Beyin;
using Kafamdakiler.Bildirimler;
using Kafamdakiler.Brifing;
using Kafamdakiler.Dosyalar;
using Kafamdakiler.Eylemler;
using Kafamdakiler.Gizlilik;
using Kafamdakiler.Gmail;
using Kafamdakiler.Hatirlaticilar;
using Kafamdakiler.Kilo;
using Kafamdakiler.Ozet;
using Kafamdakiler.Spor;
using Kafamdakiler.Takvim;
using Kafamdakiler.Yapilacaklar;
using Kafamdakiler.Yakalamalar;
using Microsoft.AspNetCore.Identity;
using Microsoft.AspNetCore.Identity.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore;

namespace Kafamdakiler.Data;

public class AppDbContext(DbContextOptions<AppDbContext> options)
    : IdentityDbContext<IdentityUser<Guid>, IdentityRole<Guid>, Guid>(options)
{
    public DbSet<Aliskanlik> Aliskanliklar => Set<Aliskanlik>();
    public DbSet<AliskanlikKaydi> AliskanlikKayitlari => Set<AliskanlikKaydi>();
    public DbSet<Oge> Ogeler => Set<Oge>();
    public DbSet<Oturum> Oturumlar => Set<Oturum>();
    public DbSet<Dosya> Dosyalar => Set<Dosya>();
    public DbSet<Yakalama> Yakalamalar => Set<Yakalama>();
    public DbSet<Hatirlatici> Hatirlaticilar => Set<Hatirlatici>();
    public DbSet<HatirlaticiOlayi> HatirlaticiOlaylari => Set<HatirlaticiOlayi>();
    public DbSet<HaftalikOzetKaydi> HaftalikOzetler => Set<HaftalikOzetKaydi>();
    public DbSet<HaftalikOzetAyarlari> HaftalikOzetAyarlari => Set<HaftalikOzetAyarlari>();
    public DbSet<Eylem> Eylemler => Set<Eylem>();
    public DbSet<EylemIzni> EylemIzinleri => Set<EylemIzni>();
    public DbSet<EylemGunlugu> EylemGunlukleri => Set<EylemGunlugu>();
    public DbSet<BeyinIslemi> BeyinIslemleri => Set<BeyinIslemi>();
    public DbSet<GunlukBrifing> Brifingler => Set<GunlukBrifing>();
    public DbSet<BrifingOyu> BrifingOylari => Set<BrifingOyu>();
    public DbSet<GoogleBaglantisi> GoogleBaglantilari => Set<GoogleBaglantisi>();
    public DbSet<GoogleYetkilendirmesi> GoogleYetkilendirmeleri => Set<GoogleYetkilendirmesi>();
    public DbSet<TakvimEsitlemeDurumu> TakvimEsitlemeleri => Set<TakvimEsitlemeDurumu>();
    public DbSet<TakvimEtkinligi> TakvimEtkinlikleri => Set<TakvimEtkinligi>();
    public DbSet<GmailMesaji> GmailMesajlari => Set<GmailMesaji>();
    public DbSet<Bildirim> Bildirimler => Set<Bildirim>();
    public DbSet<BildirimCihazi> BildirimCihazlari => Set<BildirimCihazi>();
    public DbSet<BirakilanMadde> BirakilanMaddeler => Set<BirakilanMadde>();
    public DbSet<Yapilacak> Yapilacaklar => Set<Yapilacak>();
    public DbSet<GunAyarlari> GunAyarlari => Set<GunAyarlari>();
    public DbSet<GmailTaramaAyari> GmailTaramaAyarlari => Set<GmailTaramaAyari>();
    public DbSet<BrifingAyarlari> BrifingAyarlari => Set<BrifingAyarlari>();
    public DbSet<AsistanMesaji> AsistanMesajlari => Set<AsistanMesaji>();
    public DbSet<GizliProje> GizliProjeler => Set<GizliProje>();
    // The hidden rows of the other tables, worked out by one query (GizliKayitModeli).
    public DbSet<GizliKayit> GizliKayitlar => Set<GizliKayit>();
    public DbSet<Hareket> Hareketler => Set<Hareket>();
    public DbSet<AntrenmanGunu> AntrenmanGunleri => Set<AntrenmanGunu>();
    public DbSet<GunHareketi> GunHareketleri => Set<GunHareketi>();
    public DbSet<Antrenman> Antrenmanlar => Set<Antrenman>();
    public DbSet<AntrenmanHareketi> AntrenmanHareketleri => Set<AntrenmanHareketi>();
    public DbSet<AntrenmanSeti> AntrenmanSetleri => Set<AntrenmanSeti>();
    public DbSet<KiloOlcumu> KiloOlcumleri => Set<KiloOlcumu>();
    public DbSet<KiloAyari> KiloAyarlari => Set<KiloAyari>();

    protected override void OnModelCreating(ModelBuilder builder)
    {
        base.OnModelCreating(builder);

        builder.Entity<Aliskanlik>(e =>
        {
            e.Property(x => x.Ad).HasMaxLength(100);
            e.Property(x => x.Ikon).HasMaxLength(50);
            e.Property(x => x.Renk).HasMaxLength(30);
            e.Property(x => x.GunlukHedef).HasPrecision(10, 2);
            e.Property(x => x.Birim).HasMaxLength(30);
            e.Property(x => x.OgeEtiketi).HasMaxLength(30);
            e.Property(x => x.AltBaslikEtiketi).HasMaxLength(30);
            e.Property(x => x.Tur).HasConversion<string>().HasMaxLength(20);
            e.Property(x => x.Olcu).HasConversion<string>().HasMaxLength(20);
            e.Property(x => x.HedefYonu).HasConversion<string>().HasMaxLength(20);
            e.Property(x => x.Siklik).HasConversion<string>().HasMaxLength(20);
            // Gunler is a [Flags] enum; EF stores it as one int bit field.

            e.HasMany(x => x.Kayitlar).WithOne().HasForeignKey(x => x.AliskanlikId).OnDelete(DeleteBehavior.Cascade);
            e.HasMany(x => x.Ogeler).WithOne(x => x.Aliskanlik).HasForeignKey(x => x.AliskanlikId).OnDelete(DeleteBehavior.Cascade);
        });

        builder.Entity<AliskanlikKaydi>(e =>
        {
            e.Property(x => x.Miktar).HasPrecision(10, 2);
            e.HasIndex(x => new { x.AliskanlikId, x.Tarih }).IsUnique();
        });

        builder.Entity<Oge>(e =>
        {
            e.Property(x => x.Ad).HasMaxLength(200);
            e.Property(x => x.AltBaslik).HasMaxLength(200);
            e.Property(x => x.Not).HasMaxLength(2000);
            e.Property(x => x.Toplam).HasPrecision(10, 2);
            e.Property(x => x.BaslangicKonumu).HasPrecision(10, 2);
            e.Property(x => x.Durum).HasConversion<string>().HasMaxLength(20);

            e.HasOne(x => x.Fotograf).WithMany().HasForeignKey(x => x.FotografId).OnDelete(DeleteBehavior.SetNull);
            e.HasMany(x => x.Oturumlar).WithOne(x => x.Oge).HasForeignKey(x => x.OgeId).OnDelete(DeleteBehavior.Cascade);
        });

        builder.Entity<Oturum>(e =>
        {
            e.Property(x => x.BaslangicKonum).HasPrecision(10, 2);
            e.Property(x => x.BitisKonum).HasPrecision(10, 2);
            e.HasIndex(x => new { x.OgeId, x.BitisKonum });
        });

        builder.Entity<Yakalama>(e =>
        {
            e.Property(x => x.Metin).HasMaxLength(5000);
            e.Property(x => x.Hedef).HasMaxLength(100);
            e.Property(x => x.Durum).HasConversion<string>().HasMaxLength(20);
            e.Property(x => x.SonHata).HasMaxLength(2000);
            e.HasIndex(x => new { x.Durum, x.YakalandiAt });
            // PostgreSQL's row version: an edit loaded before the sender took the capture cannot overwrite it silently.
            e.Property<uint>("xmin").IsRowVersion();

            e.Property(x => x.Okuma).HasConversion<string>().HasMaxLength(20);
            // The reader looks for what is waiting to be read.
            e.HasIndex(x => new { x.Okuma, x.SonrakiOkumaAni });
            e.HasOne(x => x.Fotograf).WithMany().HasForeignKey(x => x.FotografId).OnDelete(DeleteBehavior.SetNull);
        });

        builder.Entity<Hatirlatici>(e =>
        {
            e.Property(x => x.Baslik).HasMaxLength(200);
            e.Property(x => x.Not).HasMaxLength(2000);
            e.Property(x => x.Kime).HasMaxLength(100);
            e.Property(x => x.Tur).HasConversion<string>().HasMaxLength(20);
            e.Property(x => x.Tekrar).HasConversion<string>().HasMaxLength(20);
            e.Property(x => x.Durum).HasConversion<string>().HasMaxLength(20);
            e.Property(x => x.IsrarAraligiDakika).HasDefaultValue(Hatirlatici.VarsayilanIsrarAraligi);
            e.Property(x => x.IsrarEnCok).HasDefaultValue(Hatirlatici.VarsayilanIsrarEnCok);
            e.Property(x => x.MaddeId).HasMaxLength(120);
            e.Property(x => x.GorevKimligi).HasMaxLength(100);
            // Gunler is a [Flags] enum; EF stores it as one int bit field.
            e.Ignore(x => x.EtkinAn);
            e.HasIndex(x => new { x.Durum, x.SonrakiAn });
            e.HasIndex(x => x.GorevKimligi);
            e.HasIndex(x => new { x.MaddeTarihi, x.MaddeId });
        });

        builder.Entity<HatirlaticiOlayi>(e =>
        {
            e.Property(x => x.Tur).HasConversion<string>().HasMaxLength(20);
            e.HasIndex(x => x.Zaman);
        });

        builder.Entity<HaftalikOzetKaydi>(e => e.HasKey(x => x.Hafta));
        builder.Entity<HaftalikOzetAyarlari>(e =>
        {
            e.HasKey(x => x.Id);
            e.Property(x => x.Id).ValueGeneratedNever();
        });

        builder.Entity<Eylem>(e =>
        {
            e.Property(x => x.Tur).HasMaxLength(50);
            e.Property(x => x.Yuk).HasColumnType("jsonb");
            e.Property(x => x.GeriAlmaBilgisi).HasColumnType("jsonb");
            e.Property(x => x.Ozet).HasMaxLength(200);
            e.Property(x => x.Kaynak).HasMaxLength(30);
            e.Property(x => x.Gerekce).HasMaxLength(1000);
            e.Property(x => x.HataMesaji).HasMaxLength(500);
            e.Property(x => x.Durum).HasConversion<string>().HasMaxLength(20);
            e.HasIndex(x => new { x.Durum, x.CreatedAt });
            e.HasOne(x => x.Yakalama).WithMany().HasForeignKey(x => x.YakalamaId).OnDelete(DeleteBehavior.SetNull);
            // PostgreSQL's row version: two approvals of the same action at once cannot both apply it.
            e.Property<uint>("xmin").IsRowVersion();
        });

        builder.Entity<EylemIzni>(e =>
        {
            e.HasKey(x => x.Tur);
            e.Property(x => x.Tur).HasMaxLength(50);
            e.Property(x => x.Kip).HasConversion<string>().HasMaxLength(20);
        });

        builder.Entity<EylemGunlugu>(e =>
        {
            e.Property(x => x.Tur).HasMaxLength(50);
            e.Property(x => x.Olay).HasConversion<string>().HasMaxLength(30);
            e.Property(x => x.Aciklama).HasMaxLength(500);
            e.HasIndex(x => x.Zaman);
        });

        builder.Entity<BeyinIslemi>(e =>
        {
            e.HasKey(x => new { x.KullaniciId, x.Anahtar });
            e.Property(x => x.Anahtar).HasMaxLength(100);
            e.Property(x => x.Parmakizi).HasMaxLength(64);
            e.Property(x => x.Durum).HasConversion<string>().HasMaxLength(20);
            e.HasIndex(x => x.CreatedAt);
        });

        builder.Entity<GunlukBrifing>(e =>
        {
            e.HasKey(x => x.Gun);
            e.Property(x => x.Kartlar).HasColumnType("jsonb");
            e.Property(x => x.Yontem).HasConversion<string>().HasMaxLength(10);
        });

        builder.Entity<BrifingOyu>(e =>
        {
            e.HasKey(x => new { x.Gun, x.Sira });
            e.Property(x => x.Tur).HasMaxLength(20);
        });

        builder.Entity<GoogleBaglantisi>(e =>
        {
            // One connection, always row 1.
            e.HasKey(x => x.Id);
            e.Property(x => x.Id).ValueGeneratedNever();
            e.Property(x => x.Durum).HasConversion<string>().HasMaxLength(20);
            e.Property(x => x.Kapsamlar).HasMaxLength(1000);
        });

        builder.Entity<GmailMesaji>(e =>
        {
            e.Property(x => x.GmailKimligi).HasMaxLength(64);
            e.HasIndex(x => x.GmailKimligi).IsUnique();
            e.Property(x => x.Sonuc).HasConversion<string>().HasMaxLength(20);
            e.Property(x => x.Neden).HasMaxLength(200);
            e.Property(x => x.Konu).HasMaxLength(200);
        });

        builder.Entity<GoogleYetkilendirmesi>(e =>
        {
            e.HasKey(x => x.StateOzeti);
            e.Property(x => x.StateOzeti).HasMaxLength(64);
            e.HasIndex(x => x.BitisAni);
        });

        builder.Entity<TakvimEsitlemeDurumu>(e =>
        {
            e.HasKey(x => x.TakvimKimligi);
            e.Property(x => x.TakvimKimligi).HasMaxLength(200);
        });

        builder.Entity<TakvimEtkinligi>(e =>
        {
            e.Property(x => x.TakvimKimligi).HasMaxLength(200);
            e.Property(x => x.GoogleKimligi).HasMaxLength(1024);
            e.Property(x => x.Baslik).HasMaxLength(500);
            e.Property(x => x.Yer).HasMaxLength(500);
            e.Property(x => x.Etag).HasMaxLength(200);
            // A synced event is one row per calendar and Google id: the sync updates it in place.
            e.HasIndex(x => new { x.TakvimKimligi, x.GoogleKimligi }).IsUnique();
            e.HasIndex(x => x.Baslangic);
        });

        builder.Entity<Bildirim>(e =>
        {
            e.Property(x => x.Baslik).HasMaxLength(200);
            e.Property(x => x.Metin).HasMaxLength(2000);
            e.Property(x => x.Rota).HasMaxLength(200);
            e.Property(x => x.HedefKimligi).HasMaxLength(100);
            e.Property(x => x.KaynakTuru).HasMaxLength(30);
            e.Property(x => x.Anahtar).HasMaxLength(400);
            e.HasIndex(x => x.OlusmaAni);
            // The center lists one person's rows newest first and counts the unread ones.
            e.HasIndex(x => new { x.KullaniciId, x.OlusmaAni });
            e.HasIndex(x => new { x.KullaniciId, x.Anahtar }).IsUnique().HasFilter("\"Anahtar\" IS NOT NULL");
        });

        builder.Entity<BildirimCihazi>(e =>
        {
            e.Property(x => x.Token).HasMaxLength(1024);
            e.Property(x => x.CihazAdi).HasMaxLength(100);
            e.HasIndex(x => x.Token).IsUnique();
            e.HasIndex(x => x.KullaniciId);
        });

        builder.Entity<Yapilacak>(e =>
        {
            e.Property(x => x.Baslik).HasMaxLength(200);
            e.Property(x => x.Proje).HasMaxLength(100);
            e.Property(x => x.GorevKimligi).HasMaxLength(100);
            e.Property(x => x.Durum).HasConversion<string>().HasMaxLength(20);
            e.Property(x => x.TahminKimden).HasConversion<string>().HasMaxLength(20);
            e.Property(x => x.Oncelik).HasConversion<string>().HasMaxLength(20);
            // A day's list in its order, and the lookups by task (the done chain and "bugüne çek").
            e.HasIndex(x => new { x.Gun, x.Durum, x.Sira });
            e.HasIndex(x => x.GorevKimligi);
            e.Property(x => x.GunlukKapanis).HasColumnType("jsonb");
            // A "bugünlük" tick on a task or a reminder makes one row a day, whatever arrives twice.
            e.HasIndex(x => new { x.Gun, x.GorevKimligi }).IsUnique().HasFilter("\"GunlukKapanis\" ->> 'yeni' = 'true'");
            // The estimate and the real time are minutes of one day at most; the estimate's giver is known only with an estimate.
            e.ToTable(t =>
            {
                t.HasCheckConstraint("CK_Yapilacaklar_TahminDk", "\"TahminDk\" IS NULL OR (\"TahminDk\" BETWEEN 1 AND 720)");
                t.HasCheckConstraint("CK_Yapilacaklar_GercekSureDk", "\"GercekSureDk\" IS NULL OR (\"GercekSureDk\" BETWEEN 1 AND 1440)");
                t.HasCheckConstraint("CK_Yapilacaklar_TahminKimden", "\"TahminKimden\" IS NULL OR \"TahminDk\" IS NOT NULL");
            });
        });

        builder.Entity<BirakilanMadde>(e =>
        {
            e.HasKey(x => new { x.Tarih, x.MaddeId, x.KullaniciId });
            e.Property(x => x.MaddeId).HasMaxLength(120);
        });

        builder.Entity<BrifingAyarlari>(e =>
        {
            e.HasKey(x => x.Id);
            e.Property(x => x.Id).ValueGeneratedNever();
        });

        builder.Entity<GmailTaramaAyari>(e =>
        {
            e.HasKey(x => x.Id);
            e.Property(x => x.Id).ValueGeneratedNever();
        });

        builder.Entity<GunAyarlari>(e =>
        {
            // One row for the whole app, always row 1.
            e.HasKey(x => x.Id);
            e.Property(x => x.Id).ValueGeneratedNever();
        });

        builder.Entity<AsistanMesaji>(e =>
        {
            e.Property(x => x.Tur).HasConversion<string>().HasMaxLength(20);
            e.Property(x => x.Metin).HasMaxLength(5000);
            e.Property(x => x.Kaynak).HasMaxLength(30);
            e.Property(x => x.SonuclarJson).HasColumnType("jsonb");
            e.Property(x => x.SoruJson).HasColumnType("jsonb");
            e.HasIndex(x => new { x.KullaniciId, x.Zaman });
            e.HasIndex(x => new { x.KullaniciId, x.GirdiId }).HasDatabaseName("IX_AsistanMesajlari_KullaniciId_GirdiId");
            // The first round of an input claims its client id: the same id again is a repeat, never a second run.
            e.HasIndex(x => new { x.KullaniciId, x.GirdiId }).IsUnique().HasFilter("\"Tur\" = 'Kullanici' AND \"Kaynak\" <> 'cevap'")
                .HasDatabaseName("IX_AsistanMesajlari_GirdiTalebi");
        });

        builder.Entity<Dosya>(e =>
        {
            e.Property(x => x.DiskAdi).HasMaxLength(100);
            e.Property(x => x.IcerikTuru).HasMaxLength(50);
        });

        // Workouts and weight (K-0048).
        SporModeli.Kur(builder);
        KiloModeli.Kur(builder);

        // Hidden projects (K-0046/m04): the query filters of every table that can hold something of one.
        GizliKayitModeli.Kur(builder, this);
    }
}
