using System;
using System.Collections.Generic;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace Kafamdakiler.Migrations
{
    /// <inheritdoc />
    public partial class GizliProjeVeGunlukKapanis : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.AddColumn<string>(
                name: "GunlukKapanis",
                table: "Yapilacaklar",
                type: "jsonb",
                nullable: true);

            migrationBuilder.CreateTable(
                name: "GizliProjeler",
                columns: table => new
                {
                    Kimlik = table.Column<string>(type: "character varying(100)", maxLength: 100, nullable: false),
                    Ad = table.Column<string>(type: "character varying(200)", maxLength: 200, nullable: false),
                    Gorevler = table.Column<List<string>>(type: "text[]", nullable: false),
                    GizlenmeAni = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_GizliProjeler", x => x.Kimlik);
                });

            migrationBuilder.CreateIndex(
                name: "IX_Yapilacaklar_Gun_GorevKimligi",
                table: "Yapilacaklar",
                columns: new[] { "Gun", "GorevKimligi" },
                unique: true,
                filter: "\"GunlukKapanis\" ->> 'yeni' = 'true'");
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropTable(
                name: "GizliProjeler");

            migrationBuilder.DropIndex(
                name: "IX_Yapilacaklar_Gun_GorevKimligi",
                table: "Yapilacaklar");

            migrationBuilder.DropColumn(
                name: "GunlukKapanis",
                table: "Yapilacaklar");
        }
    }
}
