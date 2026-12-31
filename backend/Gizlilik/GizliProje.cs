namespace Kafamdakiler.Gizlilik;

// A project the Sahip hid in the app (K-0046/m04). The row is all there is to it: nothing is deleted or changed, and unhiding removes the row.
public class GizliProje
{
    // The project's id in the brain (its folder name).
    public string Kimlik { get; set; } = "";

    // The name at the time of hiding: the "Gizlenenler" list shows it, and stored texts are matched against it.
    public string Ad { get; set; } = "";

    // The ids of the project's tasks, kept here so that what hangs on a task (a to-do, a reminder) stays hidden while the brain cannot
    // be read. A task added later is put in the first time the brain lists it (GizliBeyinSuzgeci).
    public List<string> Gorevler { get; set; } = [];

    public DateTimeOffset GizlenmeAni { get; set; }
}
