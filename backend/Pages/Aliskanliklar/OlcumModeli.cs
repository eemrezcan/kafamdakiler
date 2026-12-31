using Kafamdakiler.Kilo;
using Kafamdakiler.Spor;

namespace Kafamdakiler.Pages.Aliskanliklar;

// What the "Ölçüm" section under the habits shows: the state of the workouts, the latest weight and the quick entry (with what
// was refused or asked about). `SiradakiGun` is the planned day whose turn it is.
public record OlcumModeli(
    DateOnly Bugun, SporDurumDto Spor, GunDto? SiradakiGun, KiloDto? SonKilo, string? KiloHatasi, string? YazilanKilo, string? KiloSorusu);
