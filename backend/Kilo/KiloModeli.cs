using Microsoft.EntityFrameworkCore;

namespace Kafamdakiler.Kilo;

// One weighing. A day has at most one; writing the same day again replaces the number.
public class KiloOlcumu
{
    public Guid Id { get; set; } = Guid.CreateVersion7();
    public DateOnly Gun { get; set; }
    public decimal Kg { get; set; }
    public DateTimeOffset CreatedAt { get; set; } = DateTimeOffset.UtcNow;
}

// The weight settings: one row, always id 1. `HedefKg` empty: no target.
public class KiloAyari
{
    public const int TekId = 1;

    public int Id { get; set; } = TekId;
    public decimal? HedefKg { get; set; }
}

public static class KiloModeli
{
    public static void Kur(ModelBuilder builder)
    {
        builder.Entity<KiloOlcumu>(e =>
        {
            e.Property(x => x.Kg).HasPrecision(5, 2);
            e.HasIndex(x => x.Gun).IsUnique();
            e.ToTable(t => t.HasCheckConstraint("CK_KiloOlcumleri_Kg", "\"Kg\" BETWEEN 20 AND 400"));
        });

        builder.Entity<KiloAyari>(e =>
        {
            e.Property(x => x.Id).ValueGeneratedNever();
            e.Property(x => x.HedefKg).HasPrecision(5, 2);
        });
    }
}
