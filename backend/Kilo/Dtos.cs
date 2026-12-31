using System.ComponentModel.DataAnnotations;
using Kafamdakiler.Olcum;

namespace Kafamdakiler.Kilo;

public class KiloYazDto : IValidatableObject
{
    public const decimal EnAzKg = 20;

    public const decimal EnCokKg = 400;

    public Guid? Id { get; set; }

    // Empty: today (the app's day, which turns at 05:00). On a PUT: the day is kept.
    public DateOnly? Gun { get; set; }

    [Required(ErrorMessage = "Kilo zorunlu.")]
    [Range(typeof(decimal), "20", "400", ConvertValueInInvariantCulture = true, ErrorMessage = "Kilo 20 ile 400 arasında olmalı.")]
    public decimal? Kg { get; set; }

    public IEnumerable<ValidationResult> Validate(ValidationContext validationContext)
    {
        if (Kg is { } kg && !Ondalik.EnCokIkiHane(kg))
            yield return new("Kilo en çok iki ondalıklı olabilir.", [nameof(Kg)]);
    }
}

public record KiloDto(Guid Id, DateOnly Gun, decimal Kg, DateTimeOffset Olusturulma);

// The answer of a POST: when the day already had a measurement it says so, and `Id` is that record's. `SapanOnceki` is filled when
// the number is more than 5% away from the measurement before it: the client asks "is that right?", the server has written it.
public record KiloYazildiDto(
    Guid Id, DateOnly Gun, decimal Kg, DateTimeOffset Olusturulma, bool UzerineYazildi, decimal? OncekiKg, decimal? SapanOnceki)
    : KiloDto(Id, Gun, Kg, Olusturulma);

// Empty `Kg` takes the target away.
public class KiloHedefDto : IValidatableObject
{
    [Range(typeof(decimal), "20", "400", ConvertValueInInvariantCulture = true, ErrorMessage = "Hedef 20 ile 400 arasında olmalı.")]
    public decimal? Kg { get; set; }

    public IEnumerable<ValidationResult> Validate(ValidationContext validationContext)
    {
        if (Kg is { } kg && !Ondalik.EnCokIkiHane(kg))
            yield return new("Hedef en çok iki ondalıklı olabilir.", [nameof(Kg)]);
    }
}

public record KiloHaftaDto(DateOnly Baslangic, DateOnly Bitis, int OlcumSayisi, decimal? Ortalama);

// The last four weeks, oldest first. Not `Yeterli`: fewer than two of them have a measurement ("yetersiz kayıt").
// `GuncelOrtalama` is the average of the seven days ending with the latest measurement of the four weeks (`GuncelGun`);
// `HaftalikHiz` is how much the weekly average moves per week ("haftada −0,3 kg").
public record KiloEgilimDto(
    bool Yeterli, decimal? Ortalama, decimal? Fark, decimal? GuncelOrtalama, DateOnly? GuncelGun, decimal? HaftalikHiz,
    List<KiloHaftaDto> Haftalar);

// One point of the chart. `Ortalama` is the line: the average of the seven days ending on the day (1a, 3a) or of the week (6a, 1y).
// `Kg` is the single weighing behind it (1a, 3a only; drawn as a faded dot). Both empty: a week nobody weighed in, a gap.
public record KiloNoktaDto(DateOnly Tarih, DateOnly Bitis, decimal? Kg, decimal? Ortalama, int OlcumSayisi);

// `Adim` is "olcum" (every measurement, 1a and 3a) or "hafta" (weekly averages, 6a and 1y). The five numbers are of the measurements
// themselves; `Fark` needs two of them.
public record KiloGrafikDto(
    string Aralik, DateOnly Baslangic, DateOnly Bitis, string Adim, int OlcumSayisi,
    decimal? Ilk, decimal? Son, decimal? Fark, decimal? EnDusuk, decimal? EnYuksek, decimal? HedefKg, List<KiloNoktaDto> Noktalar);
