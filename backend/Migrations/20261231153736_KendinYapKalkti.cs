using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace Kafamdakiler.Migrations
{
    /// <inheritdoc />
    public partial class KendinYapKalkti : Migration
    {
        // The "apply by itself" mode is gone (K-0044/m03): a kind that had it asks first again. No row and no column is removed.
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.Sql("""UPDATE "EylemIzinleri" SET "Kip" = 'Sor' WHERE "Kip" = 'KendinYap';""");
        }

        // Which kinds had the old mode is not kept, and the older code reads "Sor" fine: nothing to undo.
        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
        }
    }
}
