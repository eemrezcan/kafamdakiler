using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace Kafamdakiler.Migrations
{
    /// <inheritdoc />
    public partial class GelenSokumu : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            // K-0042: the inbox, the work cards and the project repos are gone, so the rows that
            // name them are deleted here and no reader has to know about removed kinds. The action
            // log (EylemGunlukleri) stays: it is history and nothing reads a kind back from it.
            migrationBuilder.Sql("""
                DELETE FROM "Eylemler" WHERE "Tur" IN ('yerlestir', 'is-ac');
                DELETE FROM "EylemIzinleri" WHERE "Tur" IN ('yerlestir', 'is-ac');
                DELETE FROM "Bildirimler" WHERE "KaynakTuru" = 'is';
                DELETE FROM "AspNetUserClaims"
                    WHERE "ClaimType" = 'izin' AND "ClaimValue" IN ('isler.oku', 'isler.yaz', 'gelen.oku', 'gelen.yaz');
                """);

            migrationBuilder.DropTable(
                name: "GelenKartlari");

            migrationBuilder.DropTable(
                name: "ProjeRepolari");
        }

        /// <inheritdoc />
        // Puts the two tables back, empty. The rows deleted above are not restored.
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.CreateTable(
                name: "GelenKartlari",
                columns: table => new
                {
                    Kart = table.Column<string>(type: "character varying(200)", maxLength: 200, nullable: false),
                    DenemeSayisi = table.Column<int>(type: "integer", nullable: false),
                    LaptopNotu = table.Column<string>(type: "character varying(1000)", maxLength: 1000, nullable: true),
                    LaptoptaIslenecek = table.Column<bool>(type: "boolean", nullable: false),
                    OneriAni = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: true),
                    SonDenemeAt = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: true),
                    SonHata = table.Column<string>(type: "character varying(500)", maxLength: 500, nullable: true)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_GelenKartlari", x => x.Kart);
                });

            migrationBuilder.CreateTable(
                name: "ProjeRepolari",
                columns: table => new
                {
                    ProjeKimligi = table.Column<string>(type: "character varying(100)", maxLength: 100, nullable: false),
                    Depo = table.Column<string>(type: "character varying(140)", maxLength: 140, nullable: false),
                    GuncellendiAt = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_ProjeRepolari", x => x.ProjeKimligi);
                });
        }
    }
}
