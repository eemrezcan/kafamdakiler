using Kafamdakiler.Asistan;
using Kafamdakiler.Bildirimler;
using Kafamdakiler.Brifing;
using Kafamdakiler.Data;
using Kafamdakiler.Eylemler;
using Kafamdakiler.Hatirlaticilar;
using Kafamdakiler.Yapilacaklar;
using Microsoft.EntityFrameworkCore;

namespace Kafamdakiler.Gizlilik;

public static class GizliTur
{
    public const string Yapilacak = "yapilacak";
    public const string Hatirlatici = "hatirlatici";
    public const string Eylem = "eylem";
    public const string EylemGunlugu = "gunluk";
    public const string Mesaj = "mesaj";
    public const string Brifing = "brifing";
    public const string Bildirim = "bildirim";
}

// One stored row that belongs to a hidden project. A query, not a table: it is worked out each time from GizliProjeler and the rows
// themselves, so unhiding brings everything back and nothing has to be kept in step. `Gun` is the key of a briefing, `Kimlik` of the rest.
public class GizliKayit
{
    public string Tur { get; set; } = "";
    public string? Kimlik { get; set; }
    public DateOnly? Gun { get; set; }
}

// The one place that says which rows of the database are hidden (K-0046/m04). Every read of these tables goes through the global query
// filters below, so a new read cannot leave the filter out; when GizliProjeler cannot be read the query fails and nothing comes out.
//
// A to-do or a reminder is hidden by its link (project, task, or a hidden to-do). Stored texts (approval queue, assistant feed, briefing,
// notifications) may quote a hidden item, so they are hidden when they carry the project's name or one of the hidden ids. A queue
// row drawn from a capture is shown with that capture's text, so the text counts as the row's own. The name is
// found the way GizliAd finds it (`ad` and `desen` below): change them together.
public static class GizliKayitModeli
{
    private const string Sorgu = """
        WITH proje AS (SELECT "Kimlik", "Ad" FROM "GizliProjeler"),
        gorev AS (SELECT unnest("Gorevler") AS "Kimlik" FROM "GizliProjeler"),
        yapilacak AS (
            SELECT y."Id"::text AS "Kimlik" FROM "Yapilacaklar" y
            WHERE y."Proje" IN (SELECT "Kimlik" FROM proje) OR y."GorevKimligi" IN (SELECT "Kimlik" FROM gorev)),
        hatirlatici AS (
            SELECT h."Id"::text AS "Kimlik" FROM "Hatirlaticilar" h
            WHERE h."GorevKimligi" IN (SELECT "Kimlik" FROM gorev) OR h."MaddeId" IN (SELECT "Kimlik" FROM yapilacak)),
        ad AS (
            SELECT lower(translate(btrim("Ad"), 'İIÇĞÖŞÜ', 'iıçğöşü')) AS "Ad" FROM proje WHERE btrim("Ad") <> ''
            UNION SELECT lower(translate(btrim("Ad"), 'İÇĞÖŞÜ', 'içğöşü')) FROM proje WHERE btrim("Ad") <> ''),
        desen AS (
            SELECT '(^|[^[:alnum:]])' || CASE
                WHEN "Ad" ~ '[aeıioöuü][^ ]*[aeıioöuü][^ aeıioöuü]*[kptç]$'
                THEN regexp_replace(left("Ad", -1), '([^[:alnum:]])', '\\\1', 'g')
                    || '(' || right("Ad", 1) || '|' || translate(right("Ad", 1), 'kptç', 'ğbdc') || '[aeıioöuü])'
                ELSE regexp_replace("Ad", '([^[:alnum:]])', '\\\1', 'g') END AS "Desen"
            FROM ad),
        iz AS (
            SELECT '"' || "Kimlik" || '"' AS "Iz" FROM proje
            UNION SELECT 'projects/' || "Kimlik" || '/' FROM proje
            UNION SELECT '"' || "Kimlik" || '"' FROM gorev
            UNION SELECT 'g:' || "Kimlik" || '"' FROM gorev
            UNION SELECT 'görev: ' || "Kimlik" FROM gorev
            UNION SELECT '/gorevler/' || "Kimlik" || '.md' FROM gorev
            UNION SELECT "Kimlik" FROM yapilacak
            UNION SELECT "Kimlik" FROM hatirlatici),
        metin AS (
            SELECT 'eylem' AS "Tur", e."Id"::text AS "Kimlik", NULL::date AS "Gun",
                concat_ws(' ', e."Ozet", e."Gerekce", e."Yuk"::text, e."GeriAlmaBilgisi"::text, y."Metin") AS "Metin"
                FROM "Eylemler" e LEFT JOIN "Yakalamalar" y ON y."Id" = e."YakalamaId"
            UNION ALL SELECT 'gunluk', "Id"::text, NULL, "Aciklama" FROM "EylemGunlukleri"
            UNION ALL SELECT 'mesaj', "Id"::text, NULL, concat_ws(' ', "Metin", "SonuclarJson"::text, "SoruJson"::text) FROM "AsistanMesajlari"
            UNION ALL SELECT 'brifing', NULL, "Gun", "Kartlar"::text FROM "Brifingler"
            UNION ALL SELECT 'bildirim', "Id"::text, NULL,
                concat_ws(' ', "Baslik", "Metin", '"' || "HedefKimligi" || '"', "Anahtar", "Rota") FROM "Bildirimler"),
        -- A JSON column writes a line break as a backslash and a letter, which would glue the letter to the next word.
        satir AS (SELECT "Tur", "Kimlik", "Gun", regexp_replace("Metin", '\\[bfnrt]', ' ', 'g') AS "Metin" FROM metin),
        okunan AS (
            SELECT "Tur", "Kimlik", "Gun",
                lower(translate("Metin", 'İIÇĞÖŞÜ', 'iıçğöşü')) AS "Turkce",
                lower(translate("Metin", 'İÇĞÖŞÜ', 'içğöşü')) AS "Duz"
            FROM satir)
        SELECT 'yapilacak' AS "Tur", "Kimlik", NULL::date AS "Gun" FROM yapilacak
        UNION ALL SELECT 'hatirlatici', "Kimlik", NULL FROM hatirlatici
        UNION ALL SELECT m."Tur", m."Kimlik", m."Gun" FROM okunan m
            WHERE EXISTS (SELECT 1 FROM iz WHERE strpos(m."Duz", iz."Iz") > 0)
                OR EXISTS (SELECT 1 FROM desen d WHERE m."Turkce" ~ d."Desen" OR m."Duz" ~ d."Desen")
        """;

    // `db` is the context that builds the model: EF puts the context of each query in its place.
    public static void Kur(ModelBuilder builder, AppDbContext db)
    {
        builder.Entity<GizliProje>(e =>
        {
            e.HasKey(x => x.Kimlik);
            e.Property(x => x.Kimlik).HasMaxLength(100);
            e.Property(x => x.Ad).HasMaxLength(200);
        });
        // No table of its own: ToTable(null) keeps the DbSet's name from becoming one in the migrations.
        builder.Entity<GizliKayit>().HasNoKey().ToTable((string?)null).ToSqlQuery(Sorgu);

        builder.Entity<Yapilacak>().HasQueryFilter(y => !db.GizliKayitlar.Any(g => g.Tur == GizliTur.Yapilacak && g.Kimlik == y.Id.ToString()));
        builder.Entity<Hatirlatici>().HasQueryFilter(h => !db.GizliKayitlar.Any(g => g.Tur == GizliTur.Hatirlatici && g.Kimlik == h.Id.ToString()));
        builder.Entity<HatirlaticiOlayi>().HasQueryFilter(o => !db.GizliKayitlar.Any(g => g.Tur == GizliTur.Hatirlatici && g.Kimlik == o.HatirlaticiId.ToString()));
        builder.Entity<Eylem>().HasQueryFilter(x => !db.GizliKayitlar.Any(g => g.Tur == GizliTur.Eylem && g.Kimlik == x.Id.ToString()));
        builder.Entity<EylemGunlugu>().HasQueryFilter(x => !db.GizliKayitlar.Any(g => g.Tur == GizliTur.EylemGunlugu && g.Kimlik == x.Id.ToString()));
        builder.Entity<AsistanMesaji>().HasQueryFilter(x => !db.GizliKayitlar.Any(g => g.Tur == GizliTur.Mesaj && g.Kimlik == x.Id.ToString()));
        builder.Entity<GunlukBrifing>().HasQueryFilter(x => !db.GizliKayitlar.Any(g => g.Tur == GizliTur.Brifing && g.Gun == x.Gun));
        builder.Entity<Bildirim>().HasQueryFilter(x => !db.GizliKayitlar.Any(g => g.Tur == GizliTur.Bildirim && g.Kimlik == x.Id.ToString()));
    }
}
