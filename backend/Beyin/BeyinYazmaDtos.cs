namespace Kafamdakiler.Beyin;

// What the write endpoints of the brain's tasks take and return (K2.3a, K-0040/m02). The day plan is not the brain's any more.

// Requests

// Exactly one of Proje and Alan. Bitis is yyyy-MM-dd.
public record GorevEkleGirdi(string? Baslik, string? Proje, string? Alan, string? Bitis, string? SonrakiAdim, string? Olcut);

// Answers

public record GorevEklendiDto(string Kimlik);

public record GorevBitirildiDto(string Kimlik, bool PlanMaddesiYapildi);

// 202: the brain did not answer in time or answered badly after the command may have written. Look at the day before trying again.
public record BelirsizYazmaDto(bool Belirsiz, bool YazilmisOlabilir, string Baslik, string Ayrinti);
