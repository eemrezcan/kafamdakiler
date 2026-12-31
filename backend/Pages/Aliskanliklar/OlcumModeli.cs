using Kafamdakiler.Kilo;

namespace Kafamdakiler.Pages.Aliskanliklar;

// What the "Ölçüm" section under the habits shows: the latest weight and the quick entry (with what was refused or asked about).
public record OlcumModeli(DateOnly Bugun, KiloDto? SonKilo, string? KiloHatasi, string? YazilanKilo, string? KiloSorusu);
