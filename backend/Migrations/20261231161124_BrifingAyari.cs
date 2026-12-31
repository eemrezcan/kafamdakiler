using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace Kafamdakiler.Migrations
{
    /// <inheritdoc />
    public partial class BrifingAyari : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.AddColumn<DateTimeOffset>(
                name: "KapatmaAni",
                table: "Brifingler",
                type: "timestamp with time zone",
                nullable: true);

            migrationBuilder.CreateTable(
                name: "BrifingAyarlari",
                columns: table => new
                {
                    Id = table.Column<int>(type: "integer", nullable: false),
                    Acik = table.Column<bool>(type: "boolean", nullable: false),
                    Saat = table.Column<TimeOnly>(type: "time without time zone", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_BrifingAyarlari", x => x.Id);
                });
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropTable(
                name: "BrifingAyarlari");

            migrationBuilder.DropColumn(
                name: "KapatmaAni",
                table: "Brifingler");
        }
    }
}
