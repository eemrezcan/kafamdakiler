using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace Kafamdakiler.Migrations
{
    /// <inheritdoc />
    public partial class HaftalikOzetEkrani : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.AddColumn<int>(
                name: "ErtelemeSayisi",
                table: "Yapilacaklar",
                type: "integer",
                nullable: false,
                defaultValue: 0);

            migrationBuilder.CreateTable(
                name: "HaftalikOzetAyarlari",
                columns: table => new
                {
                    Id = table.Column<int>(type: "integer", nullable: false),
                    Bildirim = table.Column<bool>(type: "boolean", nullable: false),
                    SonAcilanHafta = table.Column<DateOnly>(type: "date", nullable: true)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_HaftalikOzetAyarlari", x => x.Id);
                });
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropTable(
                name: "HaftalikOzetAyarlari");

            migrationBuilder.DropColumn(
                name: "ErtelemeSayisi",
                table: "Yapilacaklar");
        }
    }
}
