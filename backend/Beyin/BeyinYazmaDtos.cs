using System.Text.Json.Serialization;

namespace Kafamdakiler.Beyin;

// What the write endpoints of the brain's tasks take and return (K2.3a, K-0040/m02). The day plan is not the brain's any more.

// Requests

// Exactly one of Proje and Alan. Bitis is yyyy-MM-dd. Oncelik is yuksek, normal or dusuk. BugunAl is the day (yyyy-MM-dd) whose to-dos the new
// task also goes on: the phone may send it a day later than it was written.
public record GorevEkleGirdi(
    string? Baslik, string? Proje, string? Alan, string? Bitis, string? SonrakiAdim, string? Olcut, string? Oncelik = null, string? BugunAl = null);

// Answers

// BugunHatasi: the task was written but could not be put on the day; says why. Not sent when there is nothing to say.
public record GorevEklendiDto(string Kimlik, [property: JsonIgnore(Condition = JsonIgnoreCondition.WhenWritingNull)] string? BugunHatasi = null);

public record GorevBitirildiDto(string Kimlik, bool PlanMaddesiYapildi);

// 202: the brain did not answer in time or answered badly after the command may have written. Look at the day before trying again.
public record BelirsizYazmaDto(bool Belirsiz, bool YazilmisOlabilir, string Baslik, string Ayrinti);
