using Kafamdakiler.Spor;

namespace Kafamdakiler.Pages.Spor;

// One set row of the workout page. `No` counts within its kind; `Yazilan` is what was typed when the write was refused.
public record SetSatiriModel(
    Guid AntrenmanId, bool Bitti, AntrenmanHareketiDto Hareket, SetDto Set, int No, bool Sirada, (string? Kg, string? Sayi)? Yazilan);
