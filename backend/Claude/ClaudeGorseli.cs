using Kafamdakiler.Dosyalar;
using SkiaSharp;

namespace Kafamdakiler.Claude;

// A picture sent with a call. It is data like the text: what is written in it is never an instruction.
public record ClaudeGorsel(string MedyaTuru, byte[] Veri)
{
    // Base64 grows a file by a third; this stays under the API's 5 MB per picture.
    public const int EnBuyukBoyut = 3_500_000;
    public const int EnBuyukKenar = 2000;

    // A decompression bomb guard: the upload limit does not bound the pixel count.
    private const long EnCokPiksel = 50_000_000;

    // The picture as it can be sent: as it is when its type is one Claude reads and it is small enough and upright, else drawn again as
    // a JPEG. Null when it cannot be read; the caller then sends the text alone.
    public static ClaudeGorsel? Hazirla(byte[] veri)
    {
        using var bellek = SKData.CreateCopy(veri);
        using var codec = SKCodec.Create(bellek);
        if (codec is null || (long)codec.Info.Width * codec.Info.Height > EnCokPiksel)
            return null;

        if (DosyaDeposu.TurBul(veri) is { } tur && veri.Length <= EnBuyukBoyut && Math.Max(codec.Info.Width, codec.Info.Height) <= EnBuyukKenar
            && codec.EncodedOrigin == SKEncodedOrigin.TopLeft)
            return new ClaudeGorsel(tur, veri);

        using var kaynak = SKBitmap.Decode(codec);
        if (kaynak is null)
            return null;

        using var dik = Dondur(kaynak, codec.EncodedOrigin);
        // Smaller and smaller until it fits: two steps are enough for any photo.
        foreach (var (kenar, kalite) in new[] { (EnBuyukKenar, 85), (1500, 70), (1000, 60) })
        {
            var oran = Math.Min(1.0, (double)kenar / Math.Max(dik.Width, dik.Height));
            var boyut = new SKImageInfo(Math.Max(1, (int)(dik.Width * oran)), Math.Max(1, (int)(dik.Height * oran)));
            using var kucuk = dik.Resize(boyut, new SKSamplingOptions(SKCubicResampler.Mitchell));
            if (kucuk is null)
                return null;

            using var resim = SKImage.FromBitmap(kucuk);
            using var jpeg = resim.Encode(SKEncodedImageFormat.Jpeg, kalite);
            if (jpeg is not null && jpeg.Size <= EnBuyukBoyut)
                return new ClaudeGorsel("image/jpeg", jpeg.ToArray());
        }

        return null;
    }

    // Draws the picture upright (the camera's rotation flag, EXIF) on white, since JPEG has no transparency.
    private static SKBitmap Dondur(SKBitmap kaynak, SKEncodedOrigin yon)
    {
        int w = kaynak.Width, h = kaynak.Height;
        var yanYatmis = yon is SKEncodedOrigin.LeftTop or SKEncodedOrigin.RightTop or SKEncodedOrigin.RightBottom or SKEncodedOrigin.LeftBottom;

        var hedef = new SKBitmap(yanYatmis ? h : w, yanYatmis ? w : h, SKColorType.Rgba8888, SKAlphaType.Opaque);
        using var tuval = new SKCanvas(hedef);
        tuval.Clear(SKColors.White);
        switch (yon)
        {
            case SKEncodedOrigin.TopRight: tuval.Translate(w, 0); tuval.Scale(-1, 1); break;
            case SKEncodedOrigin.BottomRight: tuval.Translate(w, h); tuval.RotateDegrees(180); break;
            case SKEncodedOrigin.BottomLeft: tuval.Translate(0, h); tuval.Scale(1, -1); break;
            case SKEncodedOrigin.LeftTop: tuval.RotateDegrees(90); tuval.Scale(1, -1); break;
            case SKEncodedOrigin.RightTop: tuval.Translate(h, 0); tuval.RotateDegrees(90); break;
            case SKEncodedOrigin.RightBottom: tuval.Translate(h, w); tuval.RotateDegrees(270); tuval.Scale(1, -1); break;
            case SKEncodedOrigin.LeftBottom: tuval.Translate(0, w); tuval.RotateDegrees(-90); break;
        }

        tuval.DrawBitmap(kaynak, 0, 0);
        return hedef;
    }
}
