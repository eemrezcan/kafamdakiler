using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Text.Json;
using System.Text.RegularExpressions;
using Kafamdakiler.Dosyalar;
using Microsoft.AspNetCore.Hosting;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;

namespace Kafamdakiler.Tests;

// The file upload and download ends (K-0015): where the file lives, what the database keeps, who may reach it, what is refused.
public class DosyaApiTests(UygulamaFabrikasi uygulama) : IClassFixture<UygulamaFabrikasi>
{
    private static readonly byte[] Png = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 1, 2, 3, 4];

    private CancellationToken Ct => TestContext.Current.CancellationToken;

    private async Task<string> GirisAsync(string eposta)
    {
        var yanit = await uygulama.CreateClient().PostAsJsonAsync("/api/hesap/login", new { email = eposta, password = UygulamaFabrikasi.Parola }, Ct);
        yanit.EnsureSuccessStatusCode();
        using var json = JsonDocument.Parse(await yanit.Content.ReadAsStringAsync(Ct));
        return json.RootElement.GetProperty("accessToken").GetString()!;
    }

    private async Task<HttpResponseMessage> YukleAsync(byte[] icerik, string ad, string? token)
    {
        using var form = new MultipartFormDataContent();
        var parca = new ByteArrayContent(icerik);
        parca.Headers.ContentType = new MediaTypeHeaderValue("image/jpeg"); // the client's claim is not trusted
        form.Add(parca, "dosya", ad);
        using var istek = new HttpRequestMessage(HttpMethod.Post, "/api/dosyalar") { Content = form };
        if (token is not null)
            istek.Headers.Authorization = new AuthenticationHeaderValue("Bearer", token);
        return await uygulama.CreateClient().SendAsync(istek, Ct);
    }

    private async Task<Guid> IdOkuAsync(HttpResponseMessage yanit)
    {
        using var json = JsonDocument.Parse(await yanit.Content.ReadAsStringAsync(Ct));
        return json.RootElement.GetProperty("id").GetGuid();
    }

    [Fact]
    public async Task Upload_PutsTheFileInTheConfiguredFolderOutsideWwwroot_AndTheDatabaseKeepsOnlyItsInfo()
    {
        var sahip = await GirisAsync(UygulamaFabrikasi.SahipEposta);
        var yanit = await YukleAsync(Png, "../../etc/benim-adim.jpg", sahip);
        Assert.Equal(HttpStatusCode.Created, yanit.StatusCode);
        var id = await IdOkuAsync(yanit);

        using var kapsam = uygulama.Services.CreateScope();
        var depo = kapsam.ServiceProvider.GetRequiredService<DosyaDeposu>();
        var kayit = await kapsam.ServiceProvider.GetRequiredService<Kafamdakiler.Data.AppDbContext>().Dosyalar.SingleAsync(d => d.Id == id, Ct);

        // Only the info is in the database.
        Assert.Equal(7, kayit.Id.Version);
        Assert.Equal("image/png", kayit.IcerikTuru); // from the first bytes, not from what the client said
        Assert.Equal(Png.Length, kayit.Boyut);
        Assert.Equal(TimeSpan.Zero, kayit.YuklenmeAni.Offset);

        // The file itself is in the configured folder, not under wwwroot.
        var yol = depo.YolBul(kayit);
        Assert.Equal(Png, await File.ReadAllBytesAsync(yol, Ct));
        var ortam = kapsam.ServiceProvider.GetRequiredService<IWebHostEnvironment>();
        var wwwroot = Path.GetFullPath(Path.Combine(ortam.ContentRootPath, "wwwroot"));
        Assert.False(Path.GetFullPath(yol).StartsWith(wwwroot, StringComparison.Ordinal));

        // The disk name is the server's own Guid; nothing of the client's name reaches the disk.
        Assert.Matches(new Regex("^[0-9a-f]{32}\\.png$"), kayit.DiskAdi);
        Assert.Equal(Path.GetDirectoryName(depo.YolBul(new Dosya { DiskAdi = "x" })), Path.GetDirectoryName(yol));
        Assert.DoesNotContain("benim-adim", yol);
    }

    [Fact]
    public async Task TheFile_IsServedOnlyToASignedInUser()
    {
        var sahip = await GirisAsync(UygulamaFabrikasi.SahipEposta);
        var id = await IdOkuAsync(await YukleAsync(Png, "a.png", sahip));

        Assert.Equal(HttpStatusCode.Unauthorized, (await uygulama.CreateClient().GetAsync($"/api/dosyalar/{id}", Ct)).StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized, (await YukleAsync(Png, "a.png", null)).StatusCode);

        using var istek = new HttpRequestMessage(HttpMethod.Get, $"/api/dosyalar/{id}");
        istek.Headers.Authorization = new AuthenticationHeaderValue("Bearer", sahip);
        var yanit = await uygulama.CreateClient().SendAsync(istek, Ct);
        Assert.Equal(HttpStatusCode.OK, yanit.StatusCode);
        Assert.Equal("image/png", yanit.Content.Headers.ContentType?.MediaType);
        Assert.Equal(Png, await yanit.Content.ReadAsByteArrayAsync(Ct));
    }

    [Theory]
    [InlineData(new byte[] { 0xFF, 0xD8, 0xFF, 0xE0, 1, 2 }, "image/jpeg", ".jpg")]
    [InlineData(new byte[] { 0x89, 0x50, 0x4E, 0x47, 1, 2 }, "image/png", ".png")]
    [InlineData(new byte[] { 0x52, 0x49, 0x46, 0x46, 0, 0, 0, 0, 0x57, 0x45, 0x42, 0x50 }, "image/webp", ".webp")]
    public async Task Jpg_Png_AndWebp_AreAccepted(byte[] icerik, string tur, string uzanti)
    {
        var sahip = await GirisAsync(UygulamaFabrikasi.SahipEposta);
        var yanit = await YukleAsync(icerik, "x.bin", sahip);
        Assert.Equal(HttpStatusCode.Created, yanit.StatusCode);
        var id = await IdOkuAsync(yanit);

        await using var db = uygulama.YeniDb();
        var kayit = await db.Dosyalar.SingleAsync(d => d.Id == id, Ct);
        Assert.Equal(tur, kayit.IcerikTuru);
        Assert.EndsWith(uzanti, kayit.DiskAdi);
    }

    [Fact]
    public async Task OtherTypes_AreRefused_WhateverTheNameAndContentTypeSay()
    {
        var sahip = await GirisAsync(UygulamaFabrikasi.SahipEposta);
        foreach (var icerik in new[] { "GIF89a....."u8.ToArray(), "<script>alert(1)</script>"u8.ToArray(), "%PDF-1.7 ....."u8.ToArray() })
        {
            var yanit = await YukleAsync(icerik, "foto.jpg", sahip);
            Assert.Equal(HttpStatusCode.BadRequest, yanit.StatusCode);
            Assert.Contains("jpg, png ve webp", await yanit.Content.ReadAsStringAsync(Ct));
        }
    }

    [Fact]
    public async Task TheSizeLimit_Is10MB_ExactlyThatIsAccepted_OneByteMoreIsRefused()
    {
        var sahip = await GirisAsync(UygulamaFabrikasi.SahipEposta);

        var tam = new byte[10 * 1024 * 1024];
        Png.CopyTo(tam, 0);
        Assert.Equal(HttpStatusCode.Created, (await YukleAsync(tam, "tam.png", sahip)).StatusCode);

        var buyuk = new byte[tam.Length + 1];
        Png.CopyTo(buyuk, 0);
        var yanit = await YukleAsync(buyuk, "buyuk.png", sahip);
        Assert.Equal(HttpStatusCode.BadRequest, yanit.StatusCode);
        Assert.Contains("10 MB", await yanit.Content.ReadAsStringAsync(Ct));

        Assert.Equal(HttpStatusCode.BadRequest, (await YukleAsync([], "bos.png", sahip)).StatusCode);
    }
}
