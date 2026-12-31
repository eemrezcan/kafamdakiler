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
