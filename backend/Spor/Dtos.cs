using System.ComponentModel.DataAnnotations;
using Kafamdakiler.Olcum;

namespace Kafamdakiler.Spor;

// Exercise

public class HareketYazDto : IValidatableObject
{
    public Guid? Id { get; set; }

    [Required(ErrorMessage = "Ad zorunlu.")]
    [StringLength(100, ErrorMessage = "Ad en çok 100 karakter olabilir.")]
    public string Ad { get; set; } = "";

    [Required(ErrorMessage = "Kas grubu zorunlu.")]
    [EnumDataType(typeof(KasGrubu), ErrorMessage = "Kas grubu geçerli değil.")]
    public KasGrubu? KasGrubu { get; set; }

    // Left out on a new exercise: weight and reps.
    [EnumDataType(typeof(HareketTuru), ErrorMessage = "Tür geçerli değil.")]
    public HareketTuru Tur { get; set; }

    public bool TekDambil { get; set; }

    [Range(typeof(decimal), "0.5", "20", ConvertValueInInvariantCulture = true, ErrorMessage = "Artış adımı 0,5 ile 20 arasında olmalı.")]
    public decimal ArtisAdimi { get; set; } = Hareket.VarsayilanArtisAdimi;

    [StringLength(500, ErrorMessage = "Not en çok 500 karakter olabilir.")]
    public string? Not { get; set; }

    public bool Arsivlendi { get; set; }

    public IEnumerable<ValidationResult> Validate(ValidationContext validationContext)
    {
        if (!Ondalik.EnCokIkiHane(ArtisAdimi))
            yield return new("Artış adımı en çok iki ondalıklı olabilir.", [nameof(ArtisAdimi)]);
    }
}

public record HareketDto(
    Guid Id, string Ad, KasGrubu KasGrubu, HareketTuru Tur, bool TekDambil, decimal ArtisAdimi, string? Not, bool Arsivlendi,
    DateTimeOffset Olusturulma);

// Planned day

public class GunYazDto
{
    public Guid? Id { get; set; }

    [Required(ErrorMessage = "Ad zorunlu.")]
    [StringLength(60, ErrorMessage = "Ad en çok 60 karakter olabilir.")]
    public string Ad { get; set; } = "";

    public bool Arsivlendi { get; set; }

    // The whole list, in order: what is left out is removed from the day.
    public List<GunHareketiYazDto> Hareketler { get; set; } = [];
}

public class GunHareketiYazDto
{
    public Guid? Id { get; set; }

    [Required(ErrorMessage = "Hareket zorunlu.")]
    public Guid? HareketId { get; set; }

    [Range(1, SporSinirlari.EnCokSet, ErrorMessage = "Set sayısı 1 ile 20 arasında olmalı.")]
    public int SetSayisi { get; set; }

    // Reps, or seconds for a timed exercise; the limit of each type is checked with the exercise.
    [Range(1, SporSinirlari.EnCokSaniye, ErrorMessage = "Hedef 1 ile 3600 arasında olmalı.")]
    public int TekrarAlt { get; set; }

    [Range(1, SporSinirlari.EnCokSaniye, ErrorMessage = "Hedef 1 ile 3600 arasında olmalı.")]
    public int TekrarUst { get; set; }

    [Range(0, SporSinirlari.EnCokIsinma, ErrorMessage = "Isınma seti sayısı 0 ile 10 arasında olmalı.")]
    public int IsinmaSayisi { get; set; }
}

public record GunHareketiDto(
    Guid Id, Guid HareketId, string HareketAdi, HareketTuru Tur, bool HareketArsivlendi, int SetSayisi, int TekrarAlt, int TekrarUst,
    int IsinmaSayisi);

// `Kullanildi`: a workout was started from the day, so it can be archived but not deleted.
public record GunDto(Guid Id, string Ad, int Sira, bool Arsivlendi, bool Kullanildi, List<GunHareketiDto> Hareketler);

public record SporSiraDto(List<Guid> Idler);

// Workout

public class SetYazDto : IValidatableObject
{
    public Guid? Id { get; set; }
    // Left out: a new set is a working set, an existing one stays what it is.
    public bool? Isinma { get; set; }

    [Range(typeof(decimal), "0", "1000", ConvertValueInInvariantCulture = true, ErrorMessage = "Kilo 0 ile 1000 arasında olmalı.")]
    public decimal? Kilo { get; set; }

    [Range(1, SporSinirlari.EnCokTekrar, ErrorMessage = "Tekrar 1 ile 1000 arasında olmalı.")]
    public int? Tekrar { get; set; }

    [Range(1, SporSinirlari.EnCokSaniye, ErrorMessage = "Süre 1 ile 3600 saniye arasında olmalı.")]
    public int? Saniye { get; set; }

    // Left out: a new set is not confirmed, an existing one keeps its state.
    public bool? Onaylandi { get; set; }

    // When it was done, for a client that writes later; left out: now.
    public DateTimeOffset? OnayAni { get; set; }

    public IEnumerable<ValidationResult> Validate(ValidationContext validationContext)
    {
        if (Kilo is { } kilo && !Ondalik.EnCokIkiHane(kilo))
            yield return new("Kilo en çok iki ondalıklı olabilir.", [nameof(Kilo)]);
    }
}

public class AntrenmanHareketiYazDto
{
    public Guid? Id { get; set; }

    [Required(ErrorMessage = "Hareket zorunlu.")]
    public Guid? HareketId { get; set; }

    [Range(1, SporSinirlari.EnCokSet, ErrorMessage = "Hedef set sayısı 1 ile 20 arasında olmalı.")]
    public int? HedefSet { get; set; }

    [Range(1, SporSinirlari.EnCokSaniye, ErrorMessage = "Hedef 1 ile 3600 arasında olmalı.")]
    public int? TekrarAlt { get; set; }

    [Range(1, SporSinirlari.EnCokSaniye, ErrorMessage = "Hedef 1 ile 3600 arasında olmalı.")]
    public int? TekrarUst { get; set; }

    // Skipped today: it stays in the planned day as it was.
    public bool Atlandi { get; set; }

    // Left out: the server fills the sets from the history.
    public List<SetYazDto>? Setler { get; set; }
}

public class AntrenmanBaslatDto
{
    public Guid? Id { get; set; }
    // The planned day; left out: a free workout.
    public Guid? GunId { get; set; }
    // Left out: today. An earlier day writes down a past workout.
    public DateOnly? Gun { get; set; }
    public DateTimeOffset? Baslangic { get; set; }

    [StringLength(500, ErrorMessage = "Not en çok 500 karakter olabilir.")]
    public string? Not { get; set; }

    // Given by a client that prepared the workout itself (offline), with its own ids; left out: the server prefills.
    public List<AntrenmanHareketiYazDto>? Hareketler { get; set; }

    // Done and finished without a connection: written whole and closed at once, whatever else is open. Only confirmed sets stay.
    public bool Bitti { get; set; }

    // With `Bitti`: when "finish" was pressed; left out: now.
    public DateTimeOffset? Bitis { get; set; }

    // With `Bitti`: as on finishing, write the changed exercises and set counts back to the planned day.
    public bool GunuGuncelle { get; set; }
}

public class AntrenmanGuncelleDto
{
    [Required(ErrorMessage = "Gün zorunlu.")]
    public DateOnly? Gun { get; set; }

    public DateTimeOffset? Baslangic { get; set; }
    public DateTimeOffset? Bitis { get; set; }

    [StringLength(500, ErrorMessage = "Not en çok 500 karakter olabilir.")]
    public string? Not { get; set; }
}

// Either may be left out.
public class AntrenmanHareketiGuncelleDto
{
    public Guid? HareketId { get; set; }
    public bool? Atlandi { get; set; }
}

public class KalanKiloDto : IValidatableObject
{
    [Required(ErrorMessage = "Kilo zorunlu.")]
    [Range(typeof(decimal), "0", "1000", ConvertValueInInvariantCulture = true, ErrorMessage = "Kilo 0 ile 1000 arasında olmalı.")]
    public decimal? Kilo { get; set; }

    public IEnumerable<ValidationResult> Validate(ValidationContext validationContext)
    {
        if (Kilo is { } kilo && !Ondalik.EnCokIkiHane(kilo))
            yield return new("Kilo en çok iki ondalıklı olabilir.", [nameof(Kilo)]);
    }
}

public class BitirDto
{
    // Write the changed exercises and set counts back to the planned day.
    public bool GunuGuncelle { get; set; }
    // When "finish" was pressed, for a client that writes later; left out: now.
    public DateTimeOffset? An { get; set; }
}

public class GunOlarakKaydetDto
{
    [Required(ErrorMessage = "Ad zorunlu.")]
    [StringLength(60, ErrorMessage = "Ad en çok 60 karakter olabilir.")]
    public string Ad { get; set; } = "";
}

public record SetDto(
    Guid Id, int Sira, bool Isinma, decimal? Kilo, int? Tekrar, int? Saniye, bool Onaylandi, DateTimeOffset? OnayAni);

public record GecenSetDto(bool Isinma, decimal? Kilo, int? Tekrar, int? Saniye);

public record GecenSeferDto(Guid AntrenmanId, DateOnly Gun, List<GecenSetDto> Setler);

public record AntrenmanHareketiDto(
    Guid Id, Guid HareketId, string Ad, KasGrubu KasGrubu, HareketTuru Tur, bool TekDambil, decimal ArtisAdimi, string? Not, int Sira,
    int? HedefSet, int? TekrarAlt, int? TekrarUst, bool Atlandi, GecenSeferDto? GecenSefer, Oneri? Oneri, List<SetDto> Setler);

// `SetSayisi` and `Hacim`: confirmed working sets only. `OnaysizSet`: what would be thrown away on finishing.
// `YapiDegisti`: the exercises or set counts differ from the planned day.
public record AntrenmanDto(
    Guid Id, DateOnly Gun, Guid? GunId, string? GunAdi, DateTimeOffset? Baslangic, DateTimeOffset? Bitis, bool Bitti, string? Not,
    DateTimeOffset Olusturulma, int SetSayisi, decimal Hacim, int OnaysizSet, bool YapiDegisti, List<AntrenmanHareketiDto> Hareketler);

public record AntrenmanOzetDto(
    Guid Id, DateOnly Gun, string? GunAdi, DateTimeOffset? Baslangic, DateTimeOffset? Bitis, bool Bitti, int HareketSayisi,
    int SetSayisi, decimal Hacim);

// `Kaydedildi` false: nothing was confirmed, so the workout was not kept.
public record BitirSonucuDto(bool Kaydedildi, int AtilanSet, bool GunGuncellendi, AntrenmanDto? Antrenman);

// `BuHafta`: finished workouts since Monday.
public record SporDurumDto(AntrenmanOzetDto? Acik, Guid? SiradakiGunId, AntrenmanOzetDto? Son, int BuHafta);

public record HareketGecmisiDto(Guid AntrenmanId, DateOnly Gun, string? GunAdi, List<GecenSetDto> Setler);

public record SporGrafikDto(
    string Aralik, DateOnly Baslangic, DateOnly Bitis, string Adim, Guid? HareketId, int AntrenmanSayisi, int SetSayisi, decimal Hacim,
    decimal? EnAgir, List<SporDilimi> Noktalar, List<KasGrubuSetleri> KasGruplari);
