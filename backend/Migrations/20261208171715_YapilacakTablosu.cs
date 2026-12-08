using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace Kafamdakiler.Migrations
{
    /// <inheritdoc />
    public partial class YapilacakTablosu : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            // The day plan used to live in the brain (K-0040/m05) and is not carried over: what pointed at one of its items points at nothing now.
            // A reminder keeps its own rule and loses only that link (the task link stays); the dropped-item rows named plan item ids.
            migrationBuilder.Sql("UPDATE \"Hatirlaticilar\" SET \"MaddeId\" = NULL, \"MaddeTarihi\" = NULL WHERE \"MaddeId\" IS NOT NULL;");
            migrationBuilder.Sql("DELETE FROM \"BirakilanMaddeler\";");

            migrationBuilder.CreateTable(
                name: "Yapilacaklar",
                columns: table => new
                {
                    Id = table.Column<Guid>(type: "uuid", nullable: false),
                    Baslik = table.Column<string>(type: "character varying(200)", maxLength: 200, nullable: false),
                    Gun = table.Column<DateOnly>(type: "date", nullable: false),
                    Saat = table.Column<TimeOnly>(type: "time without time zone", nullable: true),
                    TahminDk = table.Column<int>(type: "integer", nullable: true),
                    TahminKimden = table.Column<string>(type: "character varying(20)", maxLength: 20, nullable: true),
                    GercekSureDk = table.Column<int>(type: "integer", nullable: true),
                    Durum = table.Column<string>(type: "character varying(20)", maxLength: 20, nullable: false),
                    YapilmaAni = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: true),
                    Sira = table.Column<int>(type: "integer", nullable: false),
                    GorevKimligi = table.Column<string>(type: "character varying(100)", maxLength: 100, nullable: true),
                    Proje = table.Column<string>(type: "character varying(100)", maxLength: 100, nullable: true),
                    CreatedAt = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false),
                    UpdatedAt = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_Yapilacaklar", x => x.Id);
                    table.CheckConstraint("CK_Yapilacaklar_GercekSureDk", "\"GercekSureDk\" IS NULL OR (\"GercekSureDk\" BETWEEN 1 AND 1440)");
                    table.CheckConstraint("CK_Yapilacaklar_TahminDk", "\"TahminDk\" IS NULL OR (\"TahminDk\" BETWEEN 1 AND 720)");
                    table.CheckConstraint("CK_Yapilacaklar_TahminKimden", "\"TahminKimden\" IS NULL OR \"TahminDk\" IS NOT NULL");
                });

            migrationBuilder.CreateIndex(
                name: "IX_Yapilacaklar_GorevKimligi",
                table: "Yapilacaklar",
                column: "GorevKimligi");

            migrationBuilder.CreateIndex(
                name: "IX_Yapilacaklar_Gun_Durum_Sira",
                table: "Yapilacaklar",
                columns: new[] { "Gun", "Durum", "Sira" });
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropTable(
                name: "Yapilacaklar");
        }
    }
}
