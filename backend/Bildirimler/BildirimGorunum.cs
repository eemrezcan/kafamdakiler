namespace Kafamdakiler.Bildirimler;

public static class BildirimGorunum
{
    /// <summary>What made the notification, in words; the stored value is a plain-letter key.</summary>
    public static string KaynakAdi(string kaynakTuru) => kaynakTuru switch
    {
        "hatirlatici" => "Hatırlatıcı",
        "gorev" => "Görev",
        "dogrulama" => "Doğrulama",
        "asistan" => "Asistan",
        "ozet" => "Haftalık özet",
        "test" => "Deneme",
        _ => kaynakTuru,
    };
}
