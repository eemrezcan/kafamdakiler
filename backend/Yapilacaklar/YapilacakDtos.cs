using System.ComponentModel.DataAnnotations;
using Kafamdakiler.Aliskanliklar;
using Kafamdakiler.Hatirlaticilar;

namespace Kafamdakiler.Yapilacaklar;

// The day and calendar views of K-0024 (API sözleşmesi §1-§4): one list of what a day holds, whatever it is made of. The names and shapes
// are the contract's; enums travel as camelCase text ("plan", "yapildi").

// `Plan` is the app's own to-do (K-0040/m05: what used to be an item of the brain's day plan); the name stays so the phone's model keeps working.
public enum YapilacakTuru { Plan, Gorev, Hatirlatici, Etkinlik }

public enum YapilacakDurumu { Acik, Yapildi }

// "2 günden 1." Known only when the item's title says so ("(1/3)", which splitting a task over days writes).
public record BolunmusDto(int Sira, int Toplam);

// The reminder tied to an item. `Gunler` is set only for a weekly reminder that names days.
public record HatirlaticiOzetDto(Guid Id, string? Saat, Tekrar Tekrar, List<Gunler>? Gunler, bool Acil, bool Israrli, int OnceGun);

// `Kimlik` is typed and unique: "m:<yapilacakGuid>" (a to-do of the app; `MaddeId` is that Guid), "g:<gorevKimligi>", "h:<hatirlaticiGuid>",
// "e:<etkinlikGuid>". `SureDk` is the real time of a to-do that is done (the length of an event for an event). `TahminKimden` is "kisi" or
// "claude" for a to-do that has an estimate. `Oncelik` is "yuksek", "normal" or "dusuk" (a to-do's own; a task row has the brain's task priority). `Bolum` and `Bolunmus` are not filled any more (the brain's plan sections and the split of a
// task over days are gone); the fields stay so the phone's model reads the same body.
// `ProjeAdi` is the project's title as the brain names it (null when there is no project, or the brain cannot name it).
// `Tarih` is the day of the item (E1): the day of the list for a plan item and an event, the moment's day for a reminder, the due day
// for a task (a late one keeps its old day: `GecikmeGun` says how late), and the day it is coming on for a row of `yaklasan`.
public record YapilacakDto(
    string Kimlik, YapilacakTuru Tur, string Baslik, string? Saat, string? BitisSaati, bool TumGun, int? TahminDk, int? SureDk,
    YapilacakDurumu Durum, string? Proje, string? Bolum, int? GecikmeGun, BolunmusDto? Bolunmus, HatirlaticiOzetDto? Hatirlatici,
    string? MaddeId, string? GorevKimligi, Guid? HatirlaticiId, Guid? EtkinlikId, string? Yer, DateOnly Tarih, string? TahminKimden = null, string? Oncelik = null,
    string? ProjeAdi = null);

public record GunYukuDto(int AcikTahminDk, int EtkinlikDk, int KapasiteDk, int AsimDk, int BosDk, int TahminsizSayi);

// What an earlier day left open (the last week's open to-dos): `MaddeId` is the to-do's Guid, `Gun` the day it was on.
public record DundenKalanDto(string MaddeId, string Baslik, int? TahminDk, string? Proje, DateOnly? Gun = null, string? ProjeAdi = null);

// `Plan` now says how the brain's tasks were read for the day (the plan itself is the app's, K-0040/m05): yok (no brain here), tamam or
// okunamadi (the tasks could not be read: the to-dos are still all there). `Google`: kapali, bagliDegil, bagli or yenidenBaglan.
public record GunKaynaklariDto(string Plan, string Google, DateTimeOffset? SonEsitleme);

public record GunGorunumuDto(
    DateOnly Tarih, bool Bugun, bool Kapandi, string? Ozet, GunYukuDto Yuk, List<DundenKalanDto> DundenKalanlar,
    List<YapilacakDto> Ogeler, GunKaynaklariDto Kaynaklar);

// Calendar range (§3)
public record TakvimSayilariDto(int Plan, int Gorev, int Hatirlatici, int Etkinlik);

public record TakvimGunuDto(DateOnly Tarih, TakvimSayilariDto Sayilar, bool YukAsimi);

public record TakvimAraligiDto(List<TakvimGunuDto> Gunler, List<YapilacakDto> Yaklasan);

// "Yaptım" (§1.1). `Zincir` lists the other ids that closed along the way; `ZincirHatasi` is set when a step of the chain did not go through
// (what was done is not undone).
// The answer to "Tamamen mi, bugünlük mü?" (K-0046/m03), for an item that hangs on a task: finish the task in the brain, or close only
// this day's work and leave the task open.
public enum TikSecimi { Tamamen, Bugunluk }

public class YaptimGirdisi
{
    // Left out: what a tick did before the question (the task is finished). Ignored for an item that hangs on no task.
    public TikSecimi? Secim { get; set; }

    [Required(ErrorMessage = "Kimlik zorunlu.")]
    [StringLength(140, ErrorMessage = "Kimlik en çok 140 karakter olabilir.")]
    public string? Kimlik { get; set; }

    public bool Geri { get; set; }

    // The real time of the to-do, entered when it is ticked (optional).
    [Range(1, 1440, ErrorMessage = "Gerçek süre 1 ile 1440 dakika arasında olmalı.")]
    public int? SureDk { get; set; }
}

public class DevretGirdisi
{
    [Required(ErrorMessage = "Kimlik zorunlu.")]
    [StringLength(140, ErrorMessage = "Kimlik en çok 140 karakter olabilir.")]
    public string? Kimlik { get; set; }

    // The day it goes to; the next day when it is left out.
    public DateOnly? Gun { get; set; }
}

public record YaptimYanitiDto(YapilacakDto Oge, List<string> Zincir, string? ZincirHatasi);

// Carrying an item to another day (E2): the item as it is on its new day.
public record DevretYanitiDto(YapilacakDto Oge);

// A deleted to-do: its id (the reminders tied to it went with it).
public record SilindiDto(string MaddeId);

// The reminder part of a new item and of the "set a reminder on this item" shortcut (§2, §4). Same words as the reminder itself.
public class OgeHatirlaticiDto : IValidatableObject
{
    public TimeOnly? Saat { get; set; }

    public Tekrar Tekrar { get; set; } = Tekrar.Yok;

    public List<Gunler>? Gunler { get; set; }

    public bool Acil { get; set; }

    public bool Israrli { get; set; }

    [Range(0, 60, ErrorMessage = "Kaç gün önce uyarılacağı 0 ile 60 arasında olmalı.")]
    public int OnceGun { get; set; }

    public IEnumerable<ValidationResult> Validate(ValidationContext validationContext)
    {
        if (Gunler is not null && Gunler.Any(g => g == Aliskanliklar.Gunler.Yok || !Enum.IsDefined(g)))
            yield return new("Gün listesi yalnız pzt, sal, car, per, cum, cmt, paz içerebilir.", ["gunler"]);
    }
}

// "Bugünde" pressed again (K-0046/m05): the day's open to-dos of the task go.
public class BugundenCikarGirdisi
{
    [Required(ErrorMessage = "Görev kimliği zorunlu.")]
    [StringLength(100, ErrorMessage = "Görev kimliği en çok 100 karakter olabilir.")]
    [RegularExpression(YapilacakDogrulama.GorevKimligiKalibi, ErrorMessage = "Görev kimliği küçük harf, rakam ve tire olmalı.")]
    public string? GorevKimligi { get; set; }
}

public record BugundenCikarYanitiDto(string GorevKimligi, int Silinen);

// The permanent id of a brain task: lower case, digits and dashes.
public static class YapilacakDogrulama
{
    public const string GorevKimligiKalibi = @"^[a-z0-9]+(-[a-z0-9]+)*$";
}

// A new to-do (§4). `Saat` is the to-do's own hour; the reminder part has an hour of its own and takes the to-do's when it has none.
// `TahminKimden` is "kisi" when left out; it is only meant with a `TahminDk`. `GorevKimligi` ties it to a task of the brain (the task must
// exist and be one the API may show). `Bolum` is read and ignored: the brain's plan sections are gone.
public class YeniOgeGirdisi
{
    [Required(ErrorMessage = "Başlık zorunlu.")]
    [StringLength(200, ErrorMessage = "Başlık en çok 200 karakter olabilir.")]
    public string? Baslik { get; set; }

    public TimeOnly? Saat { get; set; }

    [Range(1, 720, ErrorMessage = "Tahmin 1 ile 720 dakika arasında olmalı.")]
    public int? TahminDk { get; set; }

    public TahminKimden? TahminKimden { get; set; }

    [StringLength(100, ErrorMessage = "Proje en çok 100 karakter olabilir.")]
    public string? Proje { get; set; }

    // Left out: the tied task's priority, else normal.
    public Oncelik? Oncelik { get; set; }

    [StringLength(100, ErrorMessage = "Görev kimliği en çok 100 karakter olabilir.")]
    [RegularExpression(YapilacakDogrulama.GorevKimligiKalibi, ErrorMessage = "Görev kimliği küçük harf, rakam ve tire olmalı.")]
    public string? GorevKimligi { get; set; }

    [StringLength(60, ErrorMessage = "Bölüm en çok 60 karakter olabilir.")]
    public string? Bolum { get; set; }

    public OgeHatirlaticiDto? Hatirlatici { get; set; }
}

// Editing a to-do (PUT): the fields below are replaced as given, so a null clears the hour, the estimate, the project or the real time.
// The estimate's giver becomes the person when the estimate changes; the day, the task link and the reminder have their own calls.
public class DuzenleGirdisi
{
    [Required(ErrorMessage = "Başlık zorunlu.")]
    [StringLength(200, ErrorMessage = "Başlık en çok 200 karakter olabilir.")]
    public string? Baslik { get; set; }

    public TimeOnly? Saat { get; set; }

    [Range(1, 720, ErrorMessage = "Tahmin 1 ile 720 dakika arasında olmalı.")]
    public int? TahminDk { get; set; }

    [Range(1, 1440, ErrorMessage = "Gerçek süre 1 ile 1440 dakika arasında olmalı.")]
    public int? SureDk { get; set; }

    [StringLength(100, ErrorMessage = "Proje en çok 100 karakter olabilir.")]
    public string? Proje { get; set; }

    // Left out: the priority stays as it is.
    public Oncelik? Oncelik { get; set; }
}

// "Bugüne çek": an overdue (or due) task of the brain becomes a to-do of the day in the path, tied to the task.
public class BugunCekGirdisi
{
    [Required(ErrorMessage = "Görev kimliği zorunlu.")]
    [StringLength(100, ErrorMessage = "Görev kimliği en çok 100 karakter olabilir.")]
    [RegularExpression(YapilacakDogrulama.GorevKimligiKalibi, ErrorMessage = "Görev kimliği küçük harf, rakam ve tire olmalı.")]
    public string? GorevKimligi { get; set; }

    public TimeOnly? Saat { get; set; }

    [Range(1, 720, ErrorMessage = "Tahmin 1 ile 720 dakika arasında olmalı.")]
    public int? TahminDk { get; set; }

    // Left out: the task's own priority.
    public Oncelik? Oncelik { get; set; }
}

// The order of the day's to-dos that have no hour, written in one call (drag to reorder): the ids from first to last (`m:<guid>`). The ones
// named get the places 0..n-1; the day's other to-dos keep their relative order after them. A higher priority still shows first: the order
// counts within a priority.
public class SiraGirdisi
{
    [Required(ErrorMessage = "Kimlikler zorunlu.")]
    [MinLength(1, ErrorMessage = "En az bir kimlik verilmeli.")]
    [MaxLength(500, ErrorMessage = "En çok 500 kimlik verilebilir.")]
    public List<string>? Kimlikler { get; set; }
}
