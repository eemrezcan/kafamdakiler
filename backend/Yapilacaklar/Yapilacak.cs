namespace Kafamdakiler.Yapilacaklar;

// Who gave the estimate of a to-do (K-0040/m01): the person, or Claude (the last step of the Bugün plan; nothing writes it yet).
public enum TahminKimden { Kisi, Claude }

// How much a to-do matters (K-0040/m01): it orders the to-dos that have no hour (high ones first). A to-do tied to a brain task starts
// from the task's own `oncelik` (the brain says yuksek, orta or dusuk); the person can change it.
public enum Oncelik { Normal, Yuksek, Dusuk }

public static class OncelikYardimcisi
{
    // The brain's word for a task's priority; anything it does not know is a normal one.
    public static Oncelik Beyinden(string? kelime) => kelime?.Trim().ToLowerInvariant() switch
    {
        "yuksek" => Oncelik.Yuksek,
        "dusuk" => Oncelik.Dusuk,
        _ => Oncelik.Normal,
    };

    public static string Metin(Oncelik o) => o.ToString().ToLowerInvariant();

    // 0 for the first to show.
    public static int Sira(string? metin) => metin switch { "yuksek" => 0, "dusuk" => 2, _ => 1 };
}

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
    public Oncelik Oncelik { get; set; } = Oncelik.Normal;
    // The order inside a day (the order they were added in, unless the person moves one).
    public int Sira { get; set; }
    // The permanent id (slug) of the brain task it is tied to.
    public string? GorevKimligi { get; set; }
    public string? Proje { get; set; }
    // How many times it was carried to a later day (shown in the weekly summary, K-0049).
    public int ErtelemeSayisi { get; set; }
    // Set when it was ticked "bugünlük" (K-0046/m03), its task left open: what the tick changed, for taking it back (jsonb).
    public string? GunlukKapanis { get; set; }
    public DateTimeOffset CreatedAt { get; set; } = DateTimeOffset.UtcNow;
    public DateTimeOffset UpdatedAt { get; set; } = DateTimeOffset.UtcNow;
}
