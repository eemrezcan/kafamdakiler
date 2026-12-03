using System.Net;
using Microsoft.AspNetCore.Mvc.Testing;

namespace Kafamdakiler.Tests;

// K-0011: the OpenAPI document and the Scalar page are open only in Development, or where ApiBelgesi:Acik is true (the server);
// the test environment is neither, so the default app must keep them shut. Swagger UI is never part of the app.
public class ApiBelgesiAcikligiTests(UygulamaFabrikasi uygulama) : IClassFixture<UygulamaFabrikasi>
{
    private CancellationToken Ct => TestContext.Current.CancellationToken;

    private WebApplicationFactory<Program> Acik => uygulama.WithWebHostBuilder(b => b.UseSetting("ApiBelgesi:Acik", "true"));

    [Fact]
    public async Task OutsideDevelopment_DocumentAndScalar_AreNotServed()
    {
        var istemci = uygulama.CreateClient();

        Assert.Equal(HttpStatusCode.NotFound, (await istemci.GetAsync("/openapi/v1.json", Ct)).StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, (await istemci.GetAsync("/scalar/v1", Ct)).StatusCode);
    }

    [Fact]
    public async Task WhenTheSettingIsTrue_DocumentAndScalar_AreServed_AsOnTheServer()
    {
        var istemci = Acik.CreateClient();

        var belge = await istemci.GetAsync("/openapi/v1.json", Ct);
        Assert.Equal(HttpStatusCode.OK, belge.StatusCode);
        Assert.Contains("\"openapi\"", await belge.Content.ReadAsStringAsync(Ct));
        Assert.Equal(HttpStatusCode.OK, (await istemci.GetAsync("/scalar/v1", Ct)).StatusCode);
    }

    [Fact]
    public async Task EvenWhenOpen_ThereIsNoSwaggerUi_AndTheEndpointsStillAskForAToken()
    {
        var istemci = Acik.CreateClient();

        Assert.Equal(HttpStatusCode.NotFound, (await istemci.GetAsync("/swagger", Ct)).StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, (await istemci.GetAsync("/swagger/index.html", Ct)).StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized, (await istemci.GetAsync("/api/yonetim/izinler", Ct)).StatusCode);
    }
}
