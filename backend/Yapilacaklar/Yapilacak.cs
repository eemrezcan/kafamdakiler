namespace Kafamdakiler.Yapilacaklar;

// Who gave the estimate of a to-do (K-0040/m01): the person, or Claude (the last step of the Bugün plan; nothing writes it yet).
public enum TahminKimden { Kisi, Claude }

// A to-do of the app (K-0040/m01, m05): what the person does on a day. It lives in the app's database, not in the brain's day plan (the new
// brain has none). It may be tied to a brain task (`GorevKimligi`); finishing it then finishes that task too (K-0037/m01).
public class Yapilacak
{
    public Guid Id { get; set; } = Guid.CreateVersion7();
    public string Baslik { get; set; } = "";
    // The day it belongs to, by the 05:00 day turn (GunSiniri).
    public DateOnly Gun { get; set; }
    // An hour of the day, when it has one (Europe/Istanbul wall time).
    public TimeOnly? Saat { get; set; }
    public int? TahminDk { get; set; }
    // Set only together with TahminDk.
    public TahminKimden? TahminKimden { get; set; }
    // How long it really took, entered by the person when it is done.
    public int? GercekSureDk { get; set; }
    public YapilacakDurumu Durum { get; set; } = YapilacakDurumu.Acik;
    public DateTimeOffset? YapilmaAni { get; set; }
    // The order inside a day (the order they were added in, unless the person moves one).
    public int Sira { get; set; }
    // The permanent id (slug) of the brain task it is tied to.
    public string? GorevKimligi { get; set; }
    public string? Proje { get; set; }
    public DateTimeOffset CreatedAt { get; set; } = DateTimeOffset.UtcNow;
    public DateTimeOffset UpdatedAt { get; set; } = DateTimeOffset.UtcNow;
}
