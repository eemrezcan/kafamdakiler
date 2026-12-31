using Microsoft.EntityFrameworkCore;

namespace Kafamdakiler.Spor;

public enum KasGrubu
{
    Gogus,
    Sirt,
    Omuz,
    Biceps,
    Triceps,
    Bacak,
    Kalca,
    Karin,
    Diger,
}

// What a set of the exercise holds: weight and reps; reps, with added weight if wanted (bodyweight); seconds, with weight if wanted.
public enum HareketTuru
{
    Agirlik,
    VucutAgirligi,
    Sure,
}

// An exercise ("Bench press"). The name is unique whatever its case.
public class Hareket
{
    public Guid Id { get; set; } = Guid.CreateVersion7();
    public string Ad { get; set; } = "";
    // The name as it is compared (SporHesap.AdAnahtari); the unique index is on this.
    public string AdAnahtari { get; set; } = "";
    public KasGrubu KasGrubu { get; set; }
    public HareketTuru Tur { get; set; }
    // The entered weight is one dumbbell's: the field says "kg (tek)" and the volume counts it twice.
    public bool TekDambil { get; set; }
    // How much a suggestion moves the weight.
    public decimal ArtisAdimi { get; set; } = VarsayilanArtisAdimi;
    public const decimal VarsayilanArtisAdimi = 2.5m;
    // A lasting note ("bench at the third hole"), shown under the exercise in every workout.
    public string? Not { get; set; }
    public bool Arsivlendi { get; set; }
    public DateTimeOffset CreatedAt { get; set; } = DateTimeOffset.UtcNow;
}

// A planned day ("Push 1"): what a workout of that day starts with. The days take turns in `Sira` order.
public class AntrenmanGunu
{
    public Guid Id { get; set; } = Guid.CreateVersion7();
    public string Ad { get; set; } = "";
    public int Sira { get; set; }
    public bool Arsivlendi { get; set; }
    public DateTimeOffset CreatedAt { get; set; } = DateTimeOffset.UtcNow;
    public List<GunHareketi> Hareketler { get; set; } = [];
}

// One exercise of a planned day. For a timed exercise the reps targets are seconds.
public class GunHareketi
{
    public Guid Id { get; set; } = Guid.CreateVersion7();
    public Guid GunId { get; set; }
    public Guid HareketId { get; set; }
    public Hareket? Hareket { get; set; }
    public int Sira { get; set; }
    public int SetSayisi { get; set; }
    public int TekrarAlt { get; set; }
    public int TekrarUst { get; set; }
    public int IsinmaSayisi { get; set; }
}

// A workout. Until it is finished it is the one open workout, and nothing of it counts as history.
public class Antrenman
{
    public Guid Id { get; set; } = Guid.CreateVersion7();
    // The day it belongs to (the day turns at 05:00).
    public DateOnly Gun { get; set; }
    // The planned day it was started from; null for a free workout.
    public Guid? GunId { get; set; }
    // The name the planned day had then: renaming the day later does not rewrite the past.
    public string? GunAdi { get; set; }
    // Both null for a workout written down afterwards without times.
    public DateTimeOffset? Baslangic { get; set; }
    public DateTimeOffset? Bitis { get; set; }
    public bool Bitti { get; set; }
    public string? Not { get; set; }
    public DateTimeOffset CreatedAt { get; set; } = DateTimeOffset.UtcNow;
    public List<AntrenmanHareketi> Hareketler { get; set; } = [];
}

public class AntrenmanHareketi
{
    public Guid Id { get; set; } = Guid.CreateVersion7();
    public Guid AntrenmanId { get; set; }
    public Guid HareketId { get; set; }
    public Hareket? Hareket { get; set; }
    public int Sira { get; set; }
    // The targets this workout was started with (null: an exercise added by hand with no history).
    public int? HedefSet { get; set; }
    public int? TekrarAlt { get; set; }
    public int? TekrarUst { get; set; }
    public bool Atlandi { get; set; }
    public List<AntrenmanSeti> Setler { get; set; } = [];
}

// One set. It was done only when it is confirmed (`OnayAni`): a prefilled set counts nowhere.
public class AntrenmanSeti
{
    public Guid Id { get; set; } = Guid.CreateVersion7();
    public Guid AntrenmanHareketiId { get; set; }
    public int Sira { get; set; }
    public bool Isinma { get; set; }
    public decimal? Kilo { get; set; }
    public int? Tekrar { get; set; }
    public int? Saniye { get; set; }
    public DateTimeOffset? OnayAni { get; set; }
    public DateTimeOffset CreatedAt { get; set; } = DateTimeOffset.UtcNow;
}

public static class SporSinirlari
{
    public const int EnCokSet = 20;
    public const int EnCokIsinma = 10;
    public const int EnCokHedefTekrar = 100;
    public const int EnCokTekrar = 1000;
    public const int EnCokSaniye = 3600;
    public const decimal EnCokKilo = 1000;
}

public static class SporModeli
{
    public static void Kur(ModelBuilder builder)
    {
        builder.Entity<Hareket>(e =>
        {
            e.Property(x => x.Ad).HasMaxLength(100);
            e.Property(x => x.AdAnahtari).HasMaxLength(100);
            e.Property(x => x.KasGrubu).HasConversion<string>().HasMaxLength(20);
            e.Property(x => x.Tur).HasConversion<string>().HasMaxLength(20);
            e.Property(x => x.ArtisAdimi).HasPrecision(4, 2);
            e.Property(x => x.Not).HasMaxLength(500);
            e.HasIndex(x => x.AdAnahtari).IsUnique();
        });

        builder.Entity<AntrenmanGunu>(e =>
        {
            e.Property(x => x.Ad).HasMaxLength(60);
            e.HasMany(x => x.Hareketler).WithOne().HasForeignKey(x => x.GunId).OnDelete(DeleteBehavior.Cascade);
        });
        builder.Entity<GunHareketi>(e =>
        {
            e.HasOne(x => x.Hareket).WithMany().HasForeignKey(x => x.HareketId).OnDelete(DeleteBehavior.Restrict);
        });
        builder.Entity<Antrenman>(e =>
        {
            e.Property(x => x.GunAdi).HasMaxLength(60);
            e.Property(x => x.Not).HasMaxLength(500);
            // A used day is archived, not deleted.
            e.HasOne<AntrenmanGunu>().WithMany().HasForeignKey(x => x.GunId).OnDelete(DeleteBehavior.Restrict);
            e.HasMany(x => x.Hareketler).WithOne().HasForeignKey(x => x.AntrenmanId).OnDelete(DeleteBehavior.Cascade);
            e.HasIndex(x => x.Gun);
            // At most one open workout at a time.
            e.HasIndex(x => x.Bitti).IsUnique().HasFilter("\"Bitti\" = false");
        });
        builder.Entity<AntrenmanHareketi>(e =>
        {
            e.HasOne(x => x.Hareket).WithMany().HasForeignKey(x => x.HareketId).OnDelete(DeleteBehavior.Restrict);
            e.HasMany(x => x.Setler).WithOne().HasForeignKey(x => x.AntrenmanHareketiId).OnDelete(DeleteBehavior.Cascade);
        });
        builder.Entity<AntrenmanSeti>(e =>
        {
            e.Property(x => x.Kilo).HasPrecision(6, 2);
        });
    }
}
