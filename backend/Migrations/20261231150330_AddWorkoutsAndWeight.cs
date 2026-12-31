using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace Kafamdakiler.Migrations
{
    /// <inheritdoc />
    public partial class AddWorkoutsAndWeight : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.CreateTable(
                name: "AntrenmanGunleri",
                columns: table => new
                {
                    Id = table.Column<Guid>(type: "uuid", nullable: false),
                    Ad = table.Column<string>(type: "character varying(60)", maxLength: 60, nullable: false),
                    Sira = table.Column<int>(type: "integer", nullable: false),
                    Arsivlendi = table.Column<bool>(type: "boolean", nullable: false),
                    CreatedAt = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_AntrenmanGunleri", x => x.Id);
                });

            migrationBuilder.CreateTable(
                name: "Hareketler",
                columns: table => new
                {
                    Id = table.Column<Guid>(type: "uuid", nullable: false),
                    Ad = table.Column<string>(type: "character varying(100)", maxLength: 100, nullable: false),
                    AdAnahtari = table.Column<string>(type: "character varying(100)", maxLength: 100, nullable: false),
                    KasGrubu = table.Column<string>(type: "character varying(20)", maxLength: 20, nullable: false),
                    Tur = table.Column<string>(type: "character varying(20)", maxLength: 20, nullable: false),
                    TekDambil = table.Column<bool>(type: "boolean", nullable: false),
                    ArtisAdimi = table.Column<decimal>(type: "numeric(4,2)", precision: 4, scale: 2, nullable: false),
                    Not = table.Column<string>(type: "character varying(500)", maxLength: 500, nullable: true),
                    Arsivlendi = table.Column<bool>(type: "boolean", nullable: false),
                    CreatedAt = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_Hareketler", x => x.Id);
                });

            migrationBuilder.CreateTable(
                name: "KiloAyarlari",
                columns: table => new
                {
                    Id = table.Column<int>(type: "integer", nullable: false),
                    HedefKg = table.Column<decimal>(type: "numeric(5,2)", precision: 5, scale: 2, nullable: true)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_KiloAyarlari", x => x.Id);
                });

            migrationBuilder.CreateTable(
                name: "KiloOlcumleri",
                columns: table => new
                {
                    Id = table.Column<Guid>(type: "uuid", nullable: false),
                    Gun = table.Column<DateOnly>(type: "date", nullable: false),
                    Kg = table.Column<decimal>(type: "numeric(5,2)", precision: 5, scale: 2, nullable: false),
                    CreatedAt = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_KiloOlcumleri", x => x.Id);
                    table.CheckConstraint("CK_KiloOlcumleri_Kg", "\"Kg\" BETWEEN 20 AND 400");
                });

            migrationBuilder.CreateTable(
                name: "Antrenmanlar",
                columns: table => new
                {
                    Id = table.Column<Guid>(type: "uuid", nullable: false),
                    Gun = table.Column<DateOnly>(type: "date", nullable: false),
                    GunId = table.Column<Guid>(type: "uuid", nullable: true),
                    GunAdi = table.Column<string>(type: "character varying(60)", maxLength: 60, nullable: true),
                    Baslangic = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: true),
                    Bitis = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: true),
                    Bitti = table.Column<bool>(type: "boolean", nullable: false),
                    Not = table.Column<string>(type: "character varying(500)", maxLength: 500, nullable: true),
                    CreatedAt = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_Antrenmanlar", x => x.Id);
                    table.ForeignKey(
                        name: "FK_Antrenmanlar_AntrenmanGunleri_GunId",
                        column: x => x.GunId,
                        principalTable: "AntrenmanGunleri",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Restrict);
                });

            migrationBuilder.CreateTable(
                name: "GunHareketleri",
                columns: table => new
                {
                    Id = table.Column<Guid>(type: "uuid", nullable: false),
                    GunId = table.Column<Guid>(type: "uuid", nullable: false),
                    HareketId = table.Column<Guid>(type: "uuid", nullable: false),
                    Sira = table.Column<int>(type: "integer", nullable: false),
                    SetSayisi = table.Column<int>(type: "integer", nullable: false),
                    TekrarAlt = table.Column<int>(type: "integer", nullable: false),
                    TekrarUst = table.Column<int>(type: "integer", nullable: false),
                    IsinmaSayisi = table.Column<int>(type: "integer", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_GunHareketleri", x => x.Id);
                    table.ForeignKey(
                        name: "FK_GunHareketleri_AntrenmanGunleri_GunId",
                        column: x => x.GunId,
                        principalTable: "AntrenmanGunleri",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Cascade);
                    table.ForeignKey(
                        name: "FK_GunHareketleri_Hareketler_HareketId",
                        column: x => x.HareketId,
                        principalTable: "Hareketler",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Restrict);
                });

            migrationBuilder.CreateTable(
                name: "AntrenmanHareketleri",
                columns: table => new
                {
                    Id = table.Column<Guid>(type: "uuid", nullable: false),
                    AntrenmanId = table.Column<Guid>(type: "uuid", nullable: false),
                    HareketId = table.Column<Guid>(type: "uuid", nullable: false),
                    Sira = table.Column<int>(type: "integer", nullable: false),
                    HedefSet = table.Column<int>(type: "integer", nullable: true),
                    TekrarAlt = table.Column<int>(type: "integer", nullable: true),
                    TekrarUst = table.Column<int>(type: "integer", nullable: true),
                    Atlandi = table.Column<bool>(type: "boolean", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_AntrenmanHareketleri", x => x.Id);
                    table.ForeignKey(
                        name: "FK_AntrenmanHareketleri_Antrenmanlar_AntrenmanId",
                        column: x => x.AntrenmanId,
                        principalTable: "Antrenmanlar",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Cascade);
                    table.ForeignKey(
                        name: "FK_AntrenmanHareketleri_Hareketler_HareketId",
                        column: x => x.HareketId,
                        principalTable: "Hareketler",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Restrict);
                });

            migrationBuilder.CreateTable(
                name: "AntrenmanSetleri",
                columns: table => new
                {
                    Id = table.Column<Guid>(type: "uuid", nullable: false),
                    AntrenmanHareketiId = table.Column<Guid>(type: "uuid", nullable: false),
                    Sira = table.Column<int>(type: "integer", nullable: false),
                    Isinma = table.Column<bool>(type: "boolean", nullable: false),
                    Kilo = table.Column<decimal>(type: "numeric(6,2)", precision: 6, scale: 2, nullable: true),
                    Tekrar = table.Column<int>(type: "integer", nullable: true),
                    Saniye = table.Column<int>(type: "integer", nullable: true),
                    OnayAni = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: true),
                    CreatedAt = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_AntrenmanSetleri", x => x.Id);
                    table.ForeignKey(
                        name: "FK_AntrenmanSetleri_AntrenmanHareketleri_AntrenmanHareketiId",
                        column: x => x.AntrenmanHareketiId,
                        principalTable: "AntrenmanHareketleri",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Cascade);
                });

            migrationBuilder.CreateIndex(
                name: "IX_AntrenmanHareketleri_AntrenmanId",
                table: "AntrenmanHareketleri",
                column: "AntrenmanId");

            migrationBuilder.CreateIndex(
                name: "IX_AntrenmanHareketleri_HareketId",
                table: "AntrenmanHareketleri",
                column: "HareketId");

            migrationBuilder.CreateIndex(
                name: "IX_Antrenmanlar_Bitti",
                table: "Antrenmanlar",
                column: "Bitti",
                unique: true,
                filter: "\"Bitti\" = false");

            migrationBuilder.CreateIndex(
                name: "IX_Antrenmanlar_Gun",
                table: "Antrenmanlar",
                column: "Gun");

            migrationBuilder.CreateIndex(
                name: "IX_Antrenmanlar_GunId",
                table: "Antrenmanlar",
                column: "GunId");

            migrationBuilder.CreateIndex(
                name: "IX_AntrenmanSetleri_AntrenmanHareketiId",
                table: "AntrenmanSetleri",
                column: "AntrenmanHareketiId");

            migrationBuilder.CreateIndex(
                name: "IX_GunHareketleri_GunId",
                table: "GunHareketleri",
                column: "GunId");

            migrationBuilder.CreateIndex(
                name: "IX_GunHareketleri_HareketId",
                table: "GunHareketleri",
                column: "HareketId");

            migrationBuilder.CreateIndex(
                name: "IX_Hareketler_AdAnahtari",
                table: "Hareketler",
                column: "AdAnahtari",
                unique: true);

            migrationBuilder.CreateIndex(
                name: "IX_KiloOlcumleri_Gun",
                table: "KiloOlcumleri",
                column: "Gun",
                unique: true);
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropTable(
                name: "AntrenmanSetleri");

            migrationBuilder.DropTable(
                name: "GunHareketleri");

            migrationBuilder.DropTable(
                name: "KiloAyarlari");

            migrationBuilder.DropTable(
                name: "KiloOlcumleri");

            migrationBuilder.DropTable(
                name: "AntrenmanHareketleri");

            migrationBuilder.DropTable(
                name: "Antrenmanlar");

            migrationBuilder.DropTable(
                name: "Hareketler");

            migrationBuilder.DropTable(
                name: "AntrenmanGunleri");
        }
    }
}
