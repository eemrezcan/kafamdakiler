using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace Kafamdakiler.Migrations
{
    /// <inheritdoc />
    public partial class YakalamaOkuma : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.AddColumn<bool>(
                name: "ClaudeBaksin",
                table: "Yakalamalar",
                type: "boolean",
                nullable: false,
                defaultValue: false);

            migrationBuilder.AddColumn<DateTimeOffset>(
                name: "IslendiAt",
                table: "Yakalamalar",
                type: "timestamp with time zone",
                nullable: true);

            // The captures that are already there never go to Claude: the column's default fills them as Kapali, and
            // ClaudeBaksin above fills them as false. Nothing is deleted or rewritten.
            migrationBuilder.AddColumn<string>(
                name: "Okuma",
                table: "Yakalamalar",
                type: "character varying(20)",
                maxLength: 20,
                nullable: false,
                defaultValue: "Kapali");

            migrationBuilder.AddColumn<int>(
                name: "OkumaDenemesi",
                table: "Yakalamalar",
                type: "integer",
                nullable: false,
                defaultValue: 0);

            migrationBuilder.AddColumn<DateTimeOffset>(
                name: "SonrakiOkumaAni",
                table: "Yakalamalar",
                type: "timestamp with time zone",
                nullable: true);

            migrationBuilder.AddColumn<Guid>(
                name: "YakalamaId",
                table: "Eylemler",
                type: "uuid",
                nullable: true);

            migrationBuilder.CreateIndex(
                name: "IX_Yakalamalar_Okuma_SonrakiOkumaAni",
                table: "Yakalamalar",
                columns: new[] { "Okuma", "SonrakiOkumaAni" });

            migrationBuilder.CreateIndex(
                name: "IX_Eylemler_YakalamaId",
                table: "Eylemler",
                column: "YakalamaId");

            migrationBuilder.AddForeignKey(
                name: "FK_Eylemler_Yakalamalar_YakalamaId",
                table: "Eylemler",
                column: "YakalamaId",
                principalTable: "Yakalamalar",
                principalColumn: "Id",
                onDelete: ReferentialAction.SetNull);
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropForeignKey(
                name: "FK_Eylemler_Yakalamalar_YakalamaId",
                table: "Eylemler");

            migrationBuilder.DropIndex(
                name: "IX_Yakalamalar_Okuma_SonrakiOkumaAni",
                table: "Yakalamalar");

            migrationBuilder.DropIndex(
                name: "IX_Eylemler_YakalamaId",
                table: "Eylemler");

            migrationBuilder.DropColumn(
                name: "ClaudeBaksin",
                table: "Yakalamalar");

            migrationBuilder.DropColumn(
                name: "IslendiAt",
                table: "Yakalamalar");

            migrationBuilder.DropColumn(
                name: "Okuma",
                table: "Yakalamalar");

            migrationBuilder.DropColumn(
                name: "OkumaDenemesi",
                table: "Yakalamalar");

            migrationBuilder.DropColumn(
                name: "SonrakiOkumaAni",
                table: "Yakalamalar");

            migrationBuilder.DropColumn(
                name: "YakalamaId",
                table: "Eylemler");
        }
    }
}
