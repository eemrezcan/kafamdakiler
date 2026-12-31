namespace Kafamdakiler.Yakalamalar;

// Bekliyor -> BeyneGitti -> Islendi. Stored as text; only Bekliyor is produced for now.
public enum YakalamaDurumu { Bekliyor, BeyneGitti, Islendi }

// What Claude has done with a capture (K-0047). Stored as text. Bekliyor: to be read. Kapali: the person switched Claude off (or the
// capture is older than the reading), nothing of it goes to Claude. Okunamadi: every try failed, the person may ask again.
public enum YakalamaOkumasi { Bekliyor, Okundu, Kapali, Okunamadi }

// A quick capture: a thought or a photo that the brain sorts out later.
public class Yakalama
{
    public Guid Id { get; set; } = Guid.CreateVersion7();
    public string? Metin { get; set; }
    public Guid? FotografId { get; set; }
    // Optional hint for the brain, e.g. "projects/kitap-kulubu".
    public string? Hedef { get; set; }
    public YakalamaDurumu Durum { get; set; } = YakalamaDurumu.Bekliyor;
    // The client's clock (when the thought came), not the server's.
    public DateTimeOffset YakalandiAt { get; set; }
    public DateTimeOffset CreatedAt { get; set; } = DateTimeOffset.UtcNow;
    // Last edit by the user.
    public DateTimeOffset GuncellendiAt { get; set; } = DateTimeOffset.UtcNow;

    // What the sender to the brain kept. Captures are no longer sent (K-0042); the columns stay with their old values.
    public DateTimeOffset? GonderimBasladiAt { get; set; }
    public int DenemeSayisi { get; set; }
    public DateTimeOffset? SonDenemeAt { get; set; }
    public string? SonHata { get; set; }

    // "Claude baksın" (K-0047/m03).
    public bool ClaudeBaksin { get; set; } = true;
    public YakalamaOkumasi Okuma { get; set; } = YakalamaOkumasi.Bekliyor;
    // Failed tries of the reading, and when the next one may start (null: now).
    public int OkumaDenemesi { get; set; }
    public DateTimeOffset? SonrakiOkumaAni { get; set; }
    // When it moved to "İşlenenler" (Durum = Islendi).
    public DateTimeOffset? IslendiAt { get; set; }

    public Dosyalar.Dosya? Fotograf { get; set; }
}
