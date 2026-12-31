namespace Kafamdakiler.Isler;

// GET /api/isler (K-0046): every project with its tasks in three parts, the same for web and mobile.

// Yok: not on today's list. Yapilacak: by an open to-do of today, which `bugunden-cikar` takes off. Vakti: only because its day has come
// (due today or late), so there is nothing to take off.
public enum BugundeHali { Yok, Yapilacak, Vakti }

// `Durum` is the brain's word (gelen, aktif, bekliyor, engelli, bitti). `GecikmeGun` is how late an unfinished task is (null when it is not).
// `BeklemeKosulu` is the condition it waits for, `Bekledigi` the titles of the unfinished tasks it waits on. `Bugunde` says whether the day
// view has it open today, and why. The brain gives no day a task was finished, so there is none.
public record IslerGorevDto(
    string Kimlik, string Baslik, string Durum, string? Oncelik, DateOnly? Bitis, int? GecikmeGun, string? SonrakiAdim, string? BeklemeKosulu,
    List<string> Bekledigi, BugundeHali Bugunde);

// `Kimlik` is null for "Diğer", the tasks of no project. `AcikSayisi` counts what is not done (waiting included), `GecikenSayisi` those of
// them past their day. `Bekleyen` are the ones with a condition, a task they wait on, or the state bekliyor/engelli.
public record IslerProjeDto(
    string? Kimlik, string Ad, int AcikSayisi, int GecikenSayisi, List<IslerGorevDto> Acik, List<IslerGorevDto> Bekleyen, List<IslerGorevDto> Yapilan);

// `Tarih` is today by the 05:00 day turn: the day "Bugüne al" writes to.
public record IslerDto(DateOnly Tarih, List<IslerProjeDto> Projeler);

// A hidden project, for the Sahip's "Gizlenenler" list only.
public record GizliProjeDto(string Kimlik, string Ad, DateTimeOffset GizlenmeAni);
