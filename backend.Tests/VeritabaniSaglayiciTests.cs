using Kafamdakiler.Data;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;

namespace Kafamdakiler.Tests;

// K-0002: the app's one DbContext runs on PostgreSQL through EF Core and Npgsql.
public class VeritabaniSaglayiciTests(UygulamaFabrikasi uygulama) : IClassFixture<UygulamaFabrikasi>
{
    [Fact]
    public void TheAppsDbContext_RunsOnPostgreSql_ThroughNpgsql()
    {
        using var kapsam = uygulama.Services.CreateScope();

        var db = kapsam.ServiceProvider.GetRequiredService<AppDbContext>();

        Assert.Equal("Npgsql.EntityFrameworkCore.PostgreSQL", db.Database.ProviderName);
    }
}
