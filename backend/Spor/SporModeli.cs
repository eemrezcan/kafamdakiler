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
    }
}
