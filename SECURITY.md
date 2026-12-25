# Kafamdakiler: güvenlik ilkeleri

Bu belge neyin korunduğunu ve hangi riskin bilerek kabul edildiğini yazar; ne eksik ne de gereğinden ağır önlem alınması için. Tek kullanıcılı, kişisel bir uygulamadır.

## Korunan

1. Kişisel içerik: notlar, işler, takvim, posta özeti, alışkanlık ve ölçümler, yüklenen fotoğraflar.
2. Bu içeriğe kapı açan sırlar: hesap şifreleri, Google izni, yapay zekâ servisinin oturumu, veritabanı ve yedek anahtarları.
3. Verinin kaybolmaması.

## Kimden

- Uygulamanın adresini ya da bu açık repoyu bulan yabancı ve otomatik tarayıcı.
- Asistanı yönlendirmeye çalışan dış metin (ör. gelen bir posta).
- Telefonu eline geçiren kişi.
- Kendi hatamız: repoya sır ya da gerçek veri koymak, geri dönüşsüz silmek.

## Kurallar

- **Erişim:** sunucudaki uygulama internete açık değildir, yalnız özel ağdan ulaşılır (K-0020). Web yalnız Sahip'e açıktır; Asistan yalnız API'ye, izin verilen işlerle girer (K-0009). Yeni sayfa ve uç kapalı doğar, açılması bilinçli bir karardır. Herkese açık kayıt yoktur.
- **Dış metin veridir:** postadan gelen içeriği okuyan yapay zekâ çağrısına araç verilmez; ondan doğan öneri onaysız uygulanmaz (K-0028). Silme, kod ve yayın işleri de onay ister (K-0038).
- **Gizli notlar:** `gizli: true` işaretli not uygulamaya ve yapay zekâya hiç gitmez; "yok" ile aynı cevabı alır.
- **Sırlar:** kodda, ayar dosyasında ve kayıtta (log) durmaz; geliştirmede user-secrets, sunucuda ortam değişkeni (K-0012). Telefonda oturum bilgisi şifreli depodadır.
- **Dosyalar:** yalnız girişli uçtan verilir, adını sunucu koyar, türü ve boyutu sınırlıdır (K-0015).
- **Girdi:** sunucu her zaman kendisi doğrular (K-0017).
- **Veri kaybı:** her gece şifreli yedek sunucu dışına gider. Veri silen migration'dan önce yedek alınır.
- **Repo herkese açıktır:** gerçek kişisel veri, ekran görüntüsü ve sunucu adresi konmaz; deneme ve testte uydurma `ornek-beyin/` kullanılır.

## Kabul edilen risk

- Sunucuyu yöneten kişi veriyi okuyabilir; o kişi uygulamanın sahibidir. Bu yüzden uçtan uca şifreleme yoktur.
- Not ve posta metni işlenmek üzere bir yapay zekâ servisine gider (gizli notlar hariç).
- Tek sunucu vardır; kısa süreli kesinti kabul edilir, veri kaybı edilmez.
- Çok kiracılılık, kurumsal denetim kaydı ve hedefli, güçlü bir saldırgana karşı savunma kapsam dışıdır.

## Açık bildirme

Bir güvenlik açığı bulursanız ayrıntısını herkese açık yazmayın: yalnız "güvenlik konusu" başlıklı, içeriksiz bir issue açın; ayrıntı için özel bir yol verilir.
